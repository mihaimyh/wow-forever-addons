local addonName, ns = ...

local PortraitRing = ns:NewModule("PortraitRing")

local T = ns.UITheme
local MEDIA = (T and T.MEDIA) or "Interface\\AddOns\\RetPulse\\Media\\"

local function IsUsableObject(obj)
	if not obj then return false end
	local t = type(obj)
	if t ~= "table" and t ~= "userdata" then return false end
	if type(obj.IsForbidden) == "function" then
		local ok, forbidden = pcall(obj.IsForbidden, obj)
		if not ok or forbidden then return false end
	end
	return true
end

local function SafeIsShown(obj)
	if not obj then return false end
	if type(obj.IsShown) ~= "function" then return true end
	local ok, shown = pcall(obj.IsShown, obj)
	if not ok or not ns.IsReadable(shown) then return false end
	return shown == true
end

local function HasColorChannel(v)
	return ns.IsSecret(v) or type(v) == "number"
end

local function ReadPortraitSize(portrait, fallback)
	if portrait and type(portrait.GetSize) == "function" then
		local ok, w, h = pcall(portrait.GetSize, portrait)
		if ok and ns.IsReadable(w) and type(w) == "number" and w > 0 then
			if ns.IsReadable(h) and type(h) == "number" and h > 0 then
				return w, h
			end
			return w, w
		end
	end
	return fallback, fallback
end

function PortraitRing:GetUnitClassColor(unit)
	if not unit or not UnitExists or (not UnitClassBase and not UnitClass) then return false end
	local okExists, exists = pcall(UnitExists, unit)
	if not okExists or not ns.IsReadable(exists) or not exists then
		return false
	end

	if unit ~= "player" then
		if not UnitIsPlayer then return false end
		local okPlayer, isPlayer = pcall(UnitIsPlayer, unit)
		if not okPlayer or not ns.IsReadable(isPlayer) or not isPlayer then
			return false
		end
	end

	local classToken
	if UnitClassBase then
		local okBase, baseToken = pcall(UnitClassBase, unit)
		if okBase then
			classToken = baseToken
		end
	end
	if classToken == nil and UnitClass then
		local okClass, _, token = pcall(UnitClass, unit)
		if okClass then
			classToken = token
		end
	end

	local isSecretToken = ns.IsSecret(classToken)
	if not isSecretToken and (type(classToken) ~= "string" or classToken == "") then
		return false
	end

	local r, g, b
	if C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
		local okColor, color = pcall(C_ClassColor.GetClassColor, classToken)
		if okColor and type(color) == "table" then
			if type(color.GetRGB) == "function" then
				local okRGB, cr, cg, cb = pcall(color.GetRGB, color)
				if okRGB then r, g, b = cr, cg, cb end
			end
			if not HasColorChannel(r) or not HasColorChannel(g) or not HasColorChannel(b) then
				r, g, b = color.r, color.g, color.b
			end
		end
	end

	if not isSecretToken and (not HasColorChannel(r) or not HasColorChannel(g) or not HasColorChannel(b)) and type(RAID_CLASS_COLORS) == "table" then
		local color = RAID_CLASS_COLORS[classToken]
		if type(color) == "table" then
			if type(color.GetRGB) == "function" then
				local okRGB, cr, cg, cb = pcall(color.GetRGB, color)
				if okRGB then r, g, b = cr, cg, cb end
			end
			if not HasColorChannel(r) or not HasColorChannel(g) or not HasColorChannel(b) then
				r, g, b = color.r, color.g, color.b
			end
		end
	end

	if not HasColorChannel(r) or not HasColorChannel(g) or not HasColorChannel(b) then
		return false
	end
	return true, r, g, b
end

function PortraitRing:CreateSlot(unit, unitFrame, container, portrait, defaultSize)
	if not IsUsableObject(unitFrame) or not IsUsableObject(container) or not IsUsableObject(portrait) then
		return nil
	end

	local w, h = ReadPortraitSize(portrait, defaultSize)
	local portraitSize = math.min(w, h)

	local frame = CreateFrame("Frame", nil, container)
	if frame.EnableMouse then frame:EnableMouse(false) end
	if type(container.GetFrameLevel) == "function" and type(frame.SetFrameLevel) == "function" then
		local okL, lvl = pcall(container.GetFrameLevel, container)
		if okL and ns.IsReadable(lvl) and type(lvl) == "number" then
			frame:SetFrameLevel(lvl)
		end
	end
	frame:SetPoint("CENTER", portrait, "CENTER")
	frame:SetSize(portraitSize, portraitSize)

	local glow = frame:CreateTexture(nil, "ARTWORK", nil, 6)
	glow:SetTexture(MEDIA .. "ring")
	glow:SetBlendMode("ADD")
	glow:SetPoint("CENTER", frame, "CENTER")
	glow:SetSize(portraitSize * 1.38, portraitSize * 1.38)
	glow:Hide()

	local ring = frame:CreateTexture(nil, "ARTWORK", nil, 7)
	ring:SetTexture(MEDIA .. "portrait_ring")
	ring:SetBlendMode("BLEND")
	ring:SetPoint("CENTER", frame, "CENTER")
	ring:SetSize(portraitSize * 1.35, portraitSize * 1.35)
	ring:Hide()

	-- Dedicated child frame for optional Masque circle skins so Masque never
	-- touches the native circular fallback ring texture.
	local masqueFrame = CreateFrame("Frame", nil, frame)
	if masqueFrame.EnableMouse then masqueFrame:EnableMouse(false) end
	masqueFrame:SetAllPoints(frame)
	if type(frame.GetFrameLevel) == "function" and type(masqueFrame.SetFrameLevel) == "function" then
		local okL, lvl = pcall(frame.GetFrameLevel, frame)
		if okL and ns.IsReadable(lvl) and type(lvl) == "number" then
			masqueFrame:SetFrameLevel(lvl)
		end
	end
	masqueFrame:Hide()

	local masqueBorder = masqueFrame:CreateTexture(nil, "OVERLAY", nil, 0)
	masqueBorder:SetSize(portraitSize * 1.15, portraitSize * 1.15)
	masqueBorder:SetPoint("CENTER", masqueFrame, "CENTER")

	frame:Hide()

	return {
		unit = unit,
		unitFrame = unitFrame,
		container = container,
		portrait = portrait,
		frame = frame,
		glow = glow,
		ring = ring,
		masqueFrame = masqueFrame,
		masqueBorder = masqueBorder,
	}
end

function PortraitRing:BuildSlots()
	self.slots = self.slots or {}

	if not self.slots.player and PlayerFrame and PlayerFrame.PlayerFrameContainer then
		self.slots.player = self:CreateSlot(
			"player",
			PlayerFrame,
			PlayerFrame.PlayerFrameContainer,
			PlayerFrame.PlayerFrameContainer.PlayerPortrait,
			60
		)
	end

	if not self.slots.target and TargetFrame and TargetFrame.TargetFrameContainer then
		self.slots.target = self:CreateSlot(
			"target",
			TargetFrame,
			TargetFrame.TargetFrameContainer,
			TargetFrame.TargetFrameContainer.Portrait,
			58
		)
	end
end

function PortraitRing:InitMasque()
	if self.masqueInitialized then return end
	if not LibStub then return end
	local ok, MSQ = pcall(LibStub, "Masque", true)
	if not ok or not MSQ or type(MSQ.Group) ~= "function" then return end

	local okG, group = pcall(MSQ.Group, MSQ, "RetPulse", "Portrait Rings")
	if not okG or not group or type(group.AddButton) ~= "function" then return end

	self.msq = MSQ
	self.masqueGroup = group
	self.masqueInitialized = true

	for _, slot in pairs(self.slots or {}) do
		if slot and slot.masqueFrame and slot.masqueBorder then
			pcall(group.AddButton, group, slot.masqueFrame, {
				IconBorder = slot.masqueBorder,
				Normal = false,
				Backdrop = false,
				Gloss = false,
				Shadow = false,
				Highlight = false,
				Pushed = false,
			}, nil, true)
		end
	end

	if type(group.RegisterCallback) == "function" then
		pcall(group.RegisterCallback, group, function()
			self:Refresh()
		end)
	end
end

function PortraitRing:IsMasqueCircleActive()
	local group = self.masqueGroup
	local msq = self.msq
	if not group or not msq or type(group.db) ~= "table" or group.db.Disabled then
		return false
	end
	if type(msq.GetSkin) ~= "function" then
		return false
	end
	local okS, skin = pcall(msq.GetSkin, msq, group.db.SkinID)
	if not okS or type(skin) ~= "table" then
		return false
	end
	return skin.Shape == "Circle"
end

function PortraitRing:UpdateSlot(slot)
	if not slot or not slot.frame then return end

	local db = ns.db
	if not db or not db.enabled or db.portraitRings == false then
		slot.frame:Hide()
		return
	end

	if not SafeIsShown(slot.portrait) then
		slot.frame:Hide()
		return
	end

	local hasColor, r, g, b = self:GetUnitClassColor(slot.unit)
	if not hasColor then
		slot.frame:Hide()
		return
	end

	if self:IsMasqueCircleActive() then
		slot.ring:Hide()
		slot.masqueFrame:Show()
		slot.masqueBorder:Show()
		pcall(slot.masqueBorder.SetVertexColor, slot.masqueBorder, r, g, b, 0.95)
	else
		slot.masqueFrame:Hide()
		slot.ring:Show()
		pcall(slot.ring.SetVertexColor, slot.ring, r, g, b, 0.95)
	end

	if db.portraitRingGlow ~= false then
		pcall(slot.glow.SetVertexColor, slot.glow, r, g, b, 0.28)
		slot.glow:Show()
	else
		slot.glow:Hide()
	end

	slot.frame:Show()
end

function PortraitRing:Refresh(unitFilter)
	if not ns.IsPaladin then return end
	if not self.slots then return end

	for unit, slot in pairs(self.slots) do
		if not unitFilter or unitFilter == unit then
			self:UpdateSlot(slot)
		end
	end
end

function PortraitRing:RegisterHooks()
	if self.hooksRegistered then return end
	self.hooksRegistered = true

	if type(hooksecurefunc) ~= "function" then return end

	if TargetFrame and type(TargetFrame.Update) == "function" then
		pcall(hooksecurefunc, TargetFrame, "Update", function()
			self:Refresh("target")
		end)
	end

	if TargetFrame and type(TargetFrame.HookScript) == "function" then
		pcall(TargetFrame.HookScript, TargetFrame, "OnShow", function()
			self:Refresh("target")
		end)
	end

	if type(PlayerFrame_Update) == "function" then
		pcall(hooksecurefunc, "PlayerFrame_Update", function()
			self:Refresh("player")
		end)
	end
end

function PortraitRing:OnLogin()
	if not ns.IsPaladin then return end

	self:BuildSlots()
	local okMsq, errMsq = pcall(self.InitMasque, self)
	if not okMsq then ns:RecordError("PortraitRing:InitMasque", errMsq) end

	self:RegisterHooks()

	ns:On("PLAYER_ENTERING_WORLD", function()
		self:Refresh()
	end)
	ns:On("PLAYER_TARGET_CHANGED", function()
		self:Refresh("target")
	end)
	ns:On("UNIT_PORTRAIT_UPDATE", function(_, unit)
		if unit == "player" or unit == "target" then
			self:Refresh(unit)
		end
	end)
	ns:On("UNIT_CLASSIFICATION_CHANGED", function(_, unit)
		if unit == "player" or unit == "target" then
			self:Refresh(unit)
		end
	end)
	ns:On("UNIT_FACTION", function(_, unit)
		if unit == "player" or unit == "target" then
			self:Refresh(unit)
		end
	end)

	self:Refresh()
end
