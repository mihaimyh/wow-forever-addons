local addonName, ns = ...

local FX = ns:NewModule("FX")

-- Light effects around the main icon, in the spirit of Lueur's layered look:
-- a soft aura, a breathing ring, a burst on SWAP NOW and sparks when an echo is
-- stored. Textures are generated for this addon (Media/*.tga), never borrowed.

local T = ns.UITheme
local MEDIA = (T and T.MEDIA) or "Interface\\AddOns\\RetPulse\\Media\\"
local GOLD = (T and T.GOLD) or { 0.91, 0.76, 0.39 }
local READY = (T and T.READY) or { 0.71, 1.0, 0.24 }
local WARN = (T and T.WARN) or { 1.0, 0.62, 0.18 }

local SPARK_COUNT = 6
local SPARK_LIFE = 0.7
local BURST_LIFE = 0.45
local DETONATE_LIFE = 0.85
local DETONATE_SPARKS = 12
local DETONATE_Y = 150
local HOLY_BRIGHT = { 1.00, 0.90, 0.52 }
local IVORY = (T and T.IVORY) or { 0.96, 0.95, 0.91 }

local DETONATE_STYLES = {
	radiant   = { glow = true,  rings = true,  sparks = true,  crest = true,  glowScale = 1.0 },
	shockwave = { glow = false, rings = true,  sparks = false, crest = true,  glowScale = 1.0 },
	sparks    = { glow = true,  rings = false, sparks = true,  crest = true,  glowScale = 0.85 },
	banner    = { glow = true,  rings = false, sparks = false, crest = true,  glowScale = 0.45 },
	flash     = { glow = true,  rings = true,  sparks = true,  crest = false, glowScale = 1.1 },
}
FX.DETONATE_STYLES = DETONATE_STYLES

local function Clamp(val, lo, hi, defaultVal)
	local n = tonumber(val)
	if not n then return defaultVal end
	if n < lo then return lo end
	if n > hi then return hi end
	return n
end

function FX:IsEnabled()
	return ns.db == nil or ns.db.effects ~= false
end

function FX:IsDetonateEnabled()
	return ns.db == nil or ns.db.echoDetonateFx ~= false
end

function FX:GetDetonateConfig()
	local db = ns.db or {}
	local style = (type(db.echoDetonateStyle) == "string" and DETONATE_STYLES[db.echoDetonateStyle])
		and db.echoDetonateStyle or "radiant"
	return {
		style = style,
		intensity = Clamp(db.echoDetonateIntensity, 0.3, 1.8, 1.0),
		x = Clamp(db.echoDetonateX, -400, 400, 0),
		y = Clamp(db.echoDetonateY, -350, 350, DETONATE_Y),
	}
end

function FX:ApplyDetonatePosition()
	if not self.detonateFrame then return end
	local cfg = self:GetDetonateConfig()
	local parent = UIParent or self.anchor
	self.detonateFrame:ClearAllPoints()
	self.detonateFrame:SetPoint("CENTER", parent, "CENTER", cfg.x, cfg.y)
end

local function ShortenSealName(sealName)
	if type(sealName) ~= "string" or sealName == "" then return "" end
	if ns.FormatShortSealName then
		return ns.FormatShortSealName(sealName)
	end
	return sealName:gsub("^Seal of%s+", "")
end

function FX:EnsureDetonateOverlay()
	if self.detonateFrame then return self.detonateFrame end

	local parent = UIParent or self.anchor
	local frame = CreateFrame("Frame", nil, parent)
	if frame.SetFrameStrata then frame:SetFrameStrata("MEDIUM") end
	frame:SetSize(260, 260)
	local cfg = self:GetDetonateConfig()
	frame:SetPoint("CENTER", parent, "CENTER", cfg.x, cfg.y)
	if frame.EnableMouse then frame:EnableMouse(false) end

	local glow = frame:CreateTexture(nil, "BACKGROUND", nil, 4)
	glow:SetTexture(MEDIA .. "glow")
	glow:SetPoint("CENTER", frame, "CENTER")
	glow:SetBlendMode("ADD")
	self.detonateGlow = glow

	local ring1 = frame:CreateTexture(nil, "OVERLAY", nil, 2)
	ring1:SetTexture(MEDIA .. "ring")
	ring1:SetPoint("CENTER", frame, "CENTER")
	ring1:SetBlendMode("ADD")
	self.detonateRing1 = ring1

	local ring2 = frame:CreateTexture(nil, "OVERLAY", nil, 3)
	ring2:SetTexture(MEDIA .. "ring")
	ring2:SetPoint("CENTER", frame, "CENTER")
	ring2:SetBlendMode("ADD")
	ring2:Hide()
	self.detonateRing2 = ring2

	self.detonateSparks = {}
	for i = 1, DETONATE_SPARKS do
		local spark = frame:CreateTexture(nil, "OVERLAY", nil, 4)
		spark:SetTexture(MEDIA .. "spark")
		spark:SetSize(18, 18)
		spark:SetBlendMode("ADD")
		spark:Hide()
		self.detonateSparks[i] = { tex = spark, active = false, angle = 0, dist = 60 }
	end

	local crest = CreateFrame("Frame", nil, frame)
	crest:SetSize(160, 38)
	crest:SetPoint("CENTER", frame, "CENTER", 0, 0)
	self.detonateCrest = crest

	local label = crest:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	label:SetPoint("TOP", crest, "TOP", 12, -3)
	if label.SetJustifyH then label:SetJustifyH("CENTER") end
	if label.SetShadowOffset then
		label:SetShadowOffset(1, -1)
		label:SetShadowColor(0, 0, 0, 1)
	end
	self.detonateLabel = label

	local iconFrame = CreateFrame("Frame", nil, crest, "BackdropTemplate")
	iconFrame:SetSize(22, 22)
	iconFrame:SetPoint("RIGHT", label, "LEFT", -6, 0)
	if iconFrame.SetBackdrop then
		iconFrame:SetBackdrop((T and T.BACKDROP) or {
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Buttons\\WHITE8X8",
			tile = false,
			edgeSize = 1,
		})
		iconFrame:SetBackdropColor(0.05, 0.05, 0.07, 0.90)
		iconFrame:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.90)
	end
	local icon = iconFrame:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 1, -1)
	icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -1, 1)
	if icon.SetTexCoord then
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	self.detonateIconFrame = iconFrame
	self.detonateIcon = icon

	local subLabel = crest:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	subLabel:SetPoint("TOP", label, "BOTTOM", -6, -2)
	if subLabel.SetJustifyH then subLabel:SetJustifyH("CENTER") end
	if subLabel.SetShadowOffset then
		subLabel:SetShadowOffset(1, -1)
		subLabel:SetShadowColor(0, 0, 0, 1)
	end
	self.detonateSubLabel = subLabel

	frame:SetScript("OnUpdate", function(_, elapsed)
		self:StepDetonate(elapsed)
	end)
	frame:Hide()
	self.detonateFrame = frame
	return frame
end

function FX:PlayEchoDetonate(stacks, consumedSeal, triggerSeal, forcePreview)
	if not forcePreview and not self:IsDetonateEnabled() then return end

	stacks = math.max(1, math.min(tonumber(stacks) or 1, 3))
	local pq = ns:GetModule("PriorityQueue")
	local cap = (pq and pq.GetEchoCap and pq:GetEchoCap()) or 3
	local isFull = stacks >= cap

	local cfg = self:GetDetonateConfig()
	local styleSpec = DETONATE_STYLES[cfg.style] or DETONATE_STYLES.radiant

	local frame = self:EnsureDetonateOverlay()
	self:ApplyDetonatePosition()
	if frame.SetFrameStrata then
		frame:SetFrameStrata(forcePreview and "TOOLTIP" or "MEDIUM")
	end

	local tex = nil
	if consumedSeal and C_Spell and C_Spell.GetSpellTexture then
		local okT, tVal = pcall(C_Spell.GetSpellTexture, consumedSeal)
		if okT and ns.IsReadable(tVal) and tVal ~= nil then
			tex = tVal
		end
	end

	self.detonateLabel:ClearAllPoints()
	if tex and self.detonateIcon and self.detonateIconFrame then
		self.detonateIcon:SetTexture(tex)
		self.detonateIconFrame:Show()
		self.detonateLabel:SetPoint("TOP", self.detonateCrest, "TOP", 12, -3)
		self.detonateSubLabel:ClearAllPoints()
		self.detonateSubLabel:SetPoint("TOP", self.detonateLabel, "BOTTOM", -12, -2)
	else
		if self.detonateIconFrame then self.detonateIconFrame:Hide() end
		self.detonateLabel:SetPoint("TOP", self.detonateCrest, "TOP", 0, -3)
		self.detonateSubLabel:ClearAllPoints()
		self.detonateSubLabel:SetPoint("TOP", self.detonateLabel, "BOTTOM", 0, -2)
	end

	self.detonateLabel:SetText(string.format("ECHO x%d", stacks))
	self.detonateSubLabel:SetText(ShortenSealName(consumedSeal))

	local accent = isFull and HOLY_BRIGHT or GOLD
	if self.detonateLabel.SetTextColor then
		self.detonateLabel:SetTextColor(accent[1], accent[2], accent[3])
	end
	if self.detonateSubLabel.SetTextColor then
		self.detonateSubLabel:SetTextColor(IVORY[1], IVORY[2], IVORY[3])
	end
	if self.detonateIconFrame and self.detonateIconFrame.SetBackdropBorderColor then
		self.detonateIconFrame:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.95)
	end

	self.detonateActive = true
	self.detonateStart = GetTime()
	self.detonateStacks = stacks
	self.detonateFull = isFull
	self.detonateConsumedSeal = consumedSeal
	self.detonateTriggerSeal = triggerSeal
	self.detonateStyle = cfg.style
	self.detonateStyleSpec = styleSpec
	self.detonateIntensity = cfg.intensity

	if self.detonateGlow then
		if styleSpec.glow then self.detonateGlow:Show() else self.detonateGlow:Hide() end
	end
	if self.detonateRing1 then
		if styleSpec.rings then self.detonateRing1:Show() else self.detonateRing1:Hide() end
	end
	if self.detonateRing2 and not styleSpec.rings then
		self.detonateRing2:Hide()
	end
	if self.detonateCrest then
		if styleSpec.crest then self.detonateCrest:Show() else self.detonateCrest:Hide() end
	end

	if styleSpec.sparks then
		local baseCount = isFull and 10 or 6
		local sparkCount = math.max(4, math.min(DETONATE_SPARKS, math.floor(baseCount * cfg.intensity + 0.5)))
		local sizeMult = 0.70 + 0.30 * cfg.intensity
		local baseDist = (isFull and 86 or 58) * sizeMult
		for i, spark in ipairs(self.detonateSparks or {}) do
			if i <= sparkCount then
				spark.active = true
				spark.angle = ((i - 1) / sparkCount) * math.pi * 2 + (math.random() - 0.5) * 0.25
				spark.dist = baseDist * (0.8 + math.random() * 0.4)
				local sz = (isFull and 18 or 14) * (0.75 + 0.25 * cfg.intensity)
				spark.tex:SetSize(sz, sz)
			else
				spark.active = false
				spark.tex:Hide()
			end
		end
	else
		for _, spark in ipairs(self.detonateSparks or {}) do
			spark.active = false
			spark.tex:Hide()
		end
	end

	frame:Show()
	self:StepDetonate(0)
end

function FX:StepDetonate(elapsed)
	if not self.detonateActive or not self.detonateFrame then return end

	local progress = (GetTime() - (self.detonateStart or GetTime())) / DETONATE_LIFE
	if progress >= 1 then
		self.detonateActive = false
		for _, spark in ipairs(self.detonateSparks or {}) do
			spark.active = false
			spark.tex:Hide()
		end
		if self.detonateRing2 then self.detonateRing2:Hide() end
		self.detonateFrame:Hide()
		return
	end

	local ease = 1 - (1 - progress) * (1 - progress)
	local fadeIn = math.min(progress / 0.14, 1)
	local fadeOut = math.max(0, 1 - math.max(0, (progress - 0.22) / 0.78))
	local alpha = fadeIn * fadeOut
	local isFull = self.detonateFull == true
	local intensity = self.detonateIntensity or 1.0
	local sizeMult = 0.70 + 0.30 * intensity
	local styleSpec = self.detonateStyleSpec or DETONATE_STYLES.radiant
	local color = isFull and HOLY_BRIGHT or GOLD

	if styleSpec.glow then
		local glowScale = styleSpec.glowScale or 1.0
		local glowSize = ((isFull and 120 or 90) + ease * (isFull and 115 or 70)) * sizeMult * glowScale
		self.detonateGlow:SetSize(glowSize, glowSize)
		self.detonateGlow:SetVertexColor(color[1], color[2], color[3],
			math.min(1, alpha * (isFull and 0.65 or 0.45) * intensity))
		self.detonateGlow:Show()
	else
		self.detonateGlow:Hide()
	end

	if styleSpec.rings then
		local r1End = (isFull and 210 or 135) * sizeMult
		local r1Start = 56 * sizeMult
		local r1Size = r1Start + ease * (r1End - r1Start)
		self.detonateRing1:SetSize(r1Size, r1Size)
		self.detonateRing1:SetVertexColor(color[1], color[2], color[3],
			math.min(1, alpha * (isFull and 0.90 or 0.65) * intensity))
		self.detonateRing1:Show()

		if self.detonateRing2 then
			if progress > 0.08 then
				local p2 = math.min((progress - 0.08) / 0.92, 1)
				local ease2 = 1 - (1 - p2) * (1 - p2)
				local r2End = (isFull and 245 or 160) * sizeMult
				local r2Start = 60 * sizeMult
				local r2Size = r2Start + ease2 * (r2End - r2Start)
				self.detonateRing2:SetSize(r2Size, r2Size)
				self.detonateRing2:SetVertexColor(GOLD[1], GOLD[2], GOLD[3],
					math.min(1, (1 - p2) * fadeIn * (isFull and 0.65 or 0.45) * intensity))
				self.detonateRing2:Show()
			else
				self.detonateRing2:Hide()
			end
		end
	else
		self.detonateRing1:Hide()
		if self.detonateRing2 then self.detonateRing2:Hide() end
	end

	for _, spark in ipairs(self.detonateSparks or {}) do
		if styleSpec.sparks and spark.active then
			local d = spark.dist * (0.28 + ease * 0.85)
			spark.tex:ClearAllPoints()
			spark.tex:SetPoint("CENTER", self.detonateFrame, "CENTER",
				math.cos(spark.angle) * d, math.sin(spark.angle) * d)
			spark.tex:SetVertexColor(color[1], color[2], color[3],
				math.min(1, (1 - progress) * fadeIn * 0.92 * intensity))
			spark.tex:Show()
		else
			spark.tex:Hide()
		end
	end

	if self.detonateCrest then
		if styleSpec.crest then
			self.detonateCrest:Show()
			self.detonateCrest:ClearAllPoints()
			self.detonateCrest:SetPoint("CENTER", self.detonateFrame, "CENTER", 0, 22 * ease)
			if self.detonateCrest.SetAlpha then
				self.detonateCrest:SetAlpha(math.min(1, alpha * (0.55 + 0.45 * math.min(intensity, 1.0))))
			end
			if self.detonateCrest.SetScale then
				local baseScale = 0.85 + 0.15 * intensity
				local pop = (progress < 0.14) and (0.90 + 0.22 * (progress / 0.14))
					or (1.12 - 0.12 * math.min((progress - 0.14) / 0.20, 1))
				self.detonateCrest:SetScale(pop * baseScale)
			end
		else
			self.detonateCrest:Hide()
		end
	end
end

function FX:Attach(anchor, size)
	self.anchor = anchor
	self.size = size
	self.state = "idle"
	self.angle = 0

	local aura = anchor:CreateTexture(nil, "BACKGROUND", nil, 3)
	aura:SetTexture(MEDIA .. "glow")
	aura:SetSize(size * 1.7, size * 1.7)
	aura:SetPoint("CENTER", anchor, "CENTER")
	aura:SetBlendMode("ADD")
	self.aura = aura

	local ring = anchor:CreateTexture(nil, "OVERLAY", nil, 2)
	ring:SetTexture(MEDIA .. "ring")
	ring:SetSize(size * 1.3, size * 1.3)
	ring:SetPoint("CENTER", anchor, "CENTER")
	ring:SetBlendMode("ADD")
	self.ring = ring

	local burst = anchor:CreateTexture(nil, "OVERLAY", nil, 3)
	burst:SetTexture(MEDIA .. "ring")
	burst:SetPoint("CENTER", anchor, "CENTER")
	burst:SetBlendMode("ADD")
	burst:Hide()
	self.burst = burst

	self.sparks = {}
	for i = 1, SPARK_COUNT do
		local spark = anchor:CreateTexture(nil, "OVERLAY", nil, 4)
		spark:SetTexture(MEDIA .. "spark")
		spark:SetSize(size * 0.35, size * 0.35)
		spark:SetBlendMode("ADD")
		spark:Hide()
		self.sparks[i] = { tex = spark, active = false }
	end
end

function FX:SetState(state)
	if self.state == state then return end
	if state == "ready" and self.anchor then
		self:Burst()
	end
	self.state = state
end

function FX:Burst()
	local burst = self.burst
	if not burst or not self.size or not self:IsEnabled() then return end
	burst:SetSize(self.size * 1.2, self.size * 1.2)
	burst:SetAlpha(0.85)
	burst:Show()
	self.burstStart = GetTime()
end

function FX:Spark(count)
	if not self:IsEnabled() or not self.sparks then return end
	local now = GetTime()
	for _ = 1, (count or 1) do
		for _, spark in ipairs(self.sparks) do
			if not spark.active then
				spark.active = true
				spark.start = now
				spark.angle = math.random() * math.pi * 2
				spark.dist = (0.35 + math.random() * 0.45) * (self.size or 40)
				break
			end
		end
	end
end

function FX:SetVisible(visible)
	self.visible = visible
end

function FX:DebugLine()
	local sparks = 0
	for _, spark in ipairs(self.sparks or {}) do
		if spark.active then sparks = sparks + 1 end
	end
	return string.format("fx state=%s visible=%s enabled=%s sparks=%d",
		tostring(self.state), tostring(self.visible), tostring(self:IsEnabled()), sparks)
end

function FX:Update(elapsed)
	if not self.anchor then return end
	local t = GetTime()

	if self.burst and self.burst:IsShown() then
		local progress = (t - (self.burstStart or t)) / BURST_LIFE
		if progress >= 1 then
			self.burst:Hide()
		else
			local scale = 1 + progress * 1.15
			self.burst:SetSize(self.size * 1.2 * scale, self.size * 1.2 * scale)
			self.burst:SetAlpha((1 - progress) * 0.8)
		end
	end

	if not self:IsEnabled() or self.visible == false then
		self.aura:SetAlpha(0)
		self.ring:SetAlpha(0)
		for _, spark in ipairs(self.sparks or {}) do
			spark.active = false
			spark.tex:Hide()
		end
		return
	end

	local color = GOLD
	if self.state == "ready" then
		color = READY
	elseif self.state == "warn" then
		color = WARN
	end

	-- Two breathing rhythms that do not line up, so it never looks like a loop.
	local pulse = 0.5 + 0.5 * math.sin(t * 2.1)
	local slow = 0.5 + 0.5 * math.sin(t * 0.7 + 1.3)

	self.aura:SetAlpha(1)
	self.ring:SetAlpha(1)
	self.aura:SetVertexColor(color[1], color[2], color[3], 0.10 + 0.10 * pulse + 0.06 * slow)
	self.ring:SetVertexColor(color[1], color[2], color[3], 0.09 + 0.09 * pulse)

	for _, spark in ipairs(self.sparks or {}) do
		if spark.active then
			local progress = (t - spark.start) / SPARK_LIFE
			if progress >= 1 then
				spark.active = false
				spark.tex:Hide()
			else
				local distance = spark.dist * (0.35 + progress * 0.9)
				spark.tex:SetPoint("CENTER", self.anchor, "CENTER",
					math.cos(spark.angle) * distance, math.sin(spark.angle) * distance)
				spark.tex:SetVertexColor(color[1], color[2], color[3], (1 - progress) * 0.85)
				spark.tex:Show()
			end
		end
	end
end
