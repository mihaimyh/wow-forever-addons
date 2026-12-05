local addonName, ns = ...

local FX = ns:NewModule("FX")

-- Shadow / Rogue Yellow / Crimson glow, ring, burst, and CP gain sparks.

local T = ns.UITheme
local MEDIA = (T and T.MEDIA) or "Interface\\AddOns\\RoguePulse\\Media\\"
local ACCENT = (T and T.ACCENT) or { 1.00, 0.96, 0.41 }
local CRIMSON = (T and T.CRIMSON) or { 0.92, 0.22, 0.28 }
local READY = (T and T.READY) or { 0.62, 1.00, 0.32 }

local SPARK_COUNT = 6
local SPARK_LIFE = 0.7
local BURST_LIFE = 0.45

function FX:IsEnabled()
	return ns.db == nil or ns.db.effects ~= false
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
	if state == "burst" or state == "ready" then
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

	for _, spark in ipairs(self.sparks or {}) do
		if spark.active then
			local p = (t - (spark.start or t)) / SPARK_LIFE
			if p >= 1 then
				spark.active = false
				spark.tex:Hide()
			else
				local d = spark.dist * p
				spark.tex:SetPoint("CENTER", self.anchor, "CENTER", math.cos(spark.angle) * d, math.sin(spark.angle) * d)
				spark.tex:SetAlpha(1 - p)
				spark.tex:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])
				spark.tex:Show()
			end
		end
	end

	if not self.visible or not self:IsEnabled() then
		if self.aura then self.aura:Hide() end
		if self.ring then self.ring:Hide() end
		return
	end

	self.angle = (self.angle + (elapsed or 0) * 0.8) % (math.pi * 2)
	local col = (self.state == "burst") and CRIMSON or ((self.state == "ready") and READY or ACCENT)
	if self.aura then
		self.aura:SetVertexColor(col[1], col[2], col[3])
		self.aura:SetAlpha(0.22 + 0.08 * math.sin(t * 3.0))
		self.aura:Show()
	end
	if self.ring then
		self.ring:SetVertexColor(col[1], col[2], col[3])
		self.ring:SetRotation(self.angle)
		self.ring:SetAlpha(0.55)
		self.ring:Show()
	end
end
