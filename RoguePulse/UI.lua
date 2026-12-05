local addonName, ns = ...

local UI = ns:NewModule("UI")

-- RoguePulse Command Plate HUD (Forever 16001):
--   * Main spell/reminder icon + Keybind pill + Cooldown swipe
--   * NEXT preview icon + Keybind pill
--   * 5 Combo Point pips + secret-safe Energy bar
--   * Compact mini-timers (SnD / Hemo / Rupture / Garrote / Death Mark)
--   * Zero-taint UIParent-anchored SecureActionButtonTemplate (Poisons / Stealth OOC)
--   * Optional Nameplate Mode + Masque + rising-edge SOUNDKIT alerts

local T = ns.UITheme
local ACCENT, ACCENT_DIM = T.ACCENT, T.ACCENT_DIM
local CRIMSON = T.CRIMSON
local IVORY, MUTED = T.IVORY, T.MUTED
local READY, WARN, OOR, OOE = T.READY, T.WARN, T.OOR, T.OOE
local ENERGY_COLOR = T.ENERGY
local PANEL_W, PANEL_H = T.PANEL_W, T.PANEL_H
local MAIN_SIZE, NEXT_SIZE, PIP_SIZE = T.MAIN_SIZE, T.NEXT_SIZE, T.PIP_SIZE
local FADE_SPEED, IDLE_ALPHA = T.FADE_SPEED, T.IDLE_ALPHA
local POP_DURATION = T.POP_DURATION

local SetPixelSize = T.SetPixelSize
local SetPixelHeight = T.SetPixelHeight

local POISON_FALLBACK_ICON = "Interface\\Icons\\Trade_BrewPoison"

local function Icon(spell)
	if not spell then return nil end
	if C_Spell and C_Spell.GetSpellTexture then
		local ok, texture = pcall(C_Spell.GetSpellTexture, spell)
		if ok and not ns.IsSecret(texture) and texture then return texture end
	end
	if C_Item and C_Item.GetItemIconByID then
		local okI, texture = pcall(C_Item.GetItemIconByID, spell)
		if okI and not ns.IsSecret(texture) and texture then return texture end
	end
	if spell:find("Poison", 1, true) then
		return POISON_FALLBACK_ICON
	end
	return nil
end

local function CreateKeybindPill(parent)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 2, 2)
	SetPixelSize(holder, 20, 13)
	holder:Hide()

	local bg = holder:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.02, 0.02, 0.04, 0.86)

	local edge = holder:CreateTexture(nil, "BORDER")
	edge:SetPoint("TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", 1, -1)
	edge:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.35)
	holder.edge = edge

	local text = holder:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
	text:SetPoint("CENTER", holder, "CENTER", 0, 0)
	text:SetJustifyH("CENTER")
	text:SetTextColor(1, 0.98, 0.92, 1)
	if text.SetShadowOffset then
		text:SetShadowOffset(1, -1)
		text:SetShadowColor(0, 0, 0, 1)
	end
	text:SetText("")

	return holder, text
end

local function UpdateKeybindPill(holder, textRegion, value)
	if not holder or not textRegion then return end
	if value and value ~= "" then
		textRegion:SetText(value)
		local width = math.max(14, (#value * 6) + 6)
		SetPixelSize(holder, width, 13)
		holder:Show()
	else
		textRegion:SetText("")
		holder:Hide()
	end
end

function UI:OnInitialize()
	self.consecutiveErrors = 0
	self.targetAlpha = 0
	self.currentAlpha = 0
	self.popTime = 0
	self.lastCP = 0
	self.lastAlertSoundKey = nil
end

function UI:OnLogin()
	local ok, err = pcall(function()
		self:Build()
		self:BuildNameplateWidget()
		self:InitMasque()
		self:ApplyScale()
		self:ApplyPosition()
		self:ApplyLock()
	end)
	if ns.db then ns.db.uiBuilt = ok end
	if not ok then ns:RecordError("UI:Build", err) end

	ns:On("PLAYER_REGEN_DISABLED", function()
		self.combatFlag = true
		self.consecutiveErrors = 0
		self:Refresh()
	end)
	ns:On("PLAYER_REGEN_ENABLED", function()
		self.combatFlag = false
		self.consecutiveErrors = 0
		self:Refresh()
		self:SyncClickBtnAnchor()
	end)
	ns:On("PLAYER_TARGET_CHANGED", function()
		self.consecutiveErrors = 0
		self:Refresh()
	end)
	ns:On("NAME_PLATE_UNIT_ADDED", function()
		if ns.db and ns.db.nameplateMode then self:Refresh() end
	end)
	ns:On("NAME_PLATE_UNIT_REMOVED", function()
		if ns.db and ns.db.nameplateMode then self:Refresh() end
	end)
	ns:On("UNIT_POWER_UPDATE", function(_, unit)
		if unit == "player" then self:UpdateEnergyBar() end
	end)
	ns:On("UNIT_AURA", function(_, unit)
		if not InCombatLockdown() and ns.IsReadable(unit) and (unit == "player" or unit == "target") then
			self:Refresh()
		end
	end)
	ns:On("UPDATE_STEALTH", function() self:Refresh() end)

	ns.ApplyScale = function() self:ApplyScale() end
	ns.ApplyPosition = function() self:ApplyPosition() end
	ns.SetLocked = function(locked) self:ApplyLock(locked) end
	ns.ToggleVisibility = function()
		if not ns.db then return end
		ns.db.enabled = not ns.db.enabled
		ns:NotifySetting("enabled", ns.db.enabled)
	end

	self:Refresh()
end

function UI:Build()
	local frame = CreateFrame("Frame", "RoguePulseFrame", UIParent, "BackdropTemplate")
	SetPixelSize(frame, PANEL_W, PANEL_H)
	T.ApplyPlateBackdrop(frame)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(f)
		if ns.db and not ns.db.locked then f:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		self:SavePosition()
	end)
	frame:SetScript("OnUpdate", function(_, elapsed)
		self:OnUpdate(elapsed)
	end)
	self.frame = frame

	-- 5 Combo Point pips along top rail
	self.pips = {}
	for i = 1, 5 do
		local pip = CreateFrame("Frame", nil, frame, "BackdropTemplate")
		SetPixelSize(pip, 18, 5)
		pip:SetPoint("TOPLEFT", frame, "TOPLEFT", T.INSET + (i - 1) * 21, -5)
		pip:SetBackdrop(T.BACKDROP)
		pip:SetBackdropColor(0.08, 0.08, 0.10, 0.9)
		pip:SetBackdropBorderColor(ACCENT_DIM[1], ACCENT_DIM[2], ACCENT_DIM[3], 0.35)
		local fill = pip:CreateTexture(nil, "ARTWORK")
		fill:SetAllPoints()
		fill:SetColorTexture(CRIMSON[1], CRIMSON[2], CRIMSON[3], 0.95)
		fill:Hide()
		pip.fill = fill
		self.pips[i] = pip
	end

	-- Mini timers text top-right
	local timerText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	timerText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -T.INSET, -4)
	timerText:SetJustifyH("RIGHT")
	timerText:SetTextColor(MUTED[1], MUTED[2], MUTED[3], 1)
	timerText:SetText("")
	self.timerText = timerText

	-- Main spell icon
	local main = CreateFrame("Button", nil, frame)
	SetPixelSize(main, MAIN_SIZE, MAIN_SIZE)
	main:SetPoint("LEFT", frame, "LEFT", T.INSET, -2)
	local mainTex = main:CreateTexture(nil, "ARTWORK")
	mainTex:SetAllPoints()
	self.main = main
	self.mainTex = mainTex

	local cooldown = CreateFrame("Cooldown", nil, main, "CooldownFrameTemplate")
	cooldown:SetAllPoints()
	cooldown:SetDrawEdge(false)
	cooldown:SetDrawBling(false)
	self.cooldown = cooldown

	self.mainBindHolder, self.mainBindText = CreateKeybindPill(main)

	local fx = ns:GetModule("FX")
	if fx and fx.Attach then
		fx:Attach(main, MAIN_SIZE)
	end

	-- Next preview icon
	local nextBtn = CreateFrame("Button", nil, frame)
	SetPixelSize(nextBtn, NEXT_SIZE, NEXT_SIZE)
	nextBtn:SetPoint("RIGHT", frame, "RIGHT", -T.INSET, -2)
	local nextTex = nextBtn:CreateTexture(nil, "ARTWORK")
	nextTex:SetAllPoints()
	nextTex:SetAlpha(0.78)
	self.nextIcon = nextBtn
	self.nextTex = nextTex
	self.nextBindHolder, self.nextBindText = CreateKeybindPill(nextBtn)

	-- Center spell name + status
	local spellText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	spellText:SetPoint("TOPLEFT", main, "TOPRIGHT", T.GAP, -4)
	spellText:SetPoint("RIGHT", nextBtn, "LEFT", -T.GAP, 0)
	spellText:SetJustifyH("LEFT")
	spellText:SetText("")
	self.spellText = spellText

	local statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	statusText:SetPoint("TOPLEFT", spellText, "BOTTOMLEFT", 0, -4)
	statusText:SetPoint("RIGHT", nextBtn, "LEFT", -T.GAP, 0)
	statusText:SetJustifyH("LEFT")
	statusText:SetText("")
	self.statusText = statusText

	-- Secret-safe Energy bar along bottom rail
	local energyBar = CreateFrame("StatusBar", nil, frame)
	SetPixelHeight(energyBar, T.ENERGY_H)
	energyBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", T.INSET, 5)
	energyBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -T.INSET, 5)
	energyBar:SetStatusBarTexture(T.SOLID)
	energyBar:SetStatusBarColor(ENERGY_COLOR[1], ENERGY_COLOR[2], ENERGY_COLOR[3], 0.95)
	energyBar:SetMinMaxValues(0, 100)
	energyBar:SetValue(100)
	self.energyBar = energyBar

	self:BuildClickCast(frame, main, cooldown)
end

function UI:SyncClickBtnAnchor()
	if ns.PulseUI and ns.PulseUI.SyncSecureAnchor then
		ns.PulseUI.SyncSecureAnchor(self.clickBtn, self.main, self.frame)
	end
end

function UI:BuildClickCast(frame, main, cooldown)
	local ok, btn = pcall(CreateFrame, "Button", nil, UIParent, "SecureActionButtonTemplate")
	if not ok or not btn then return end
	SetPixelSize(btn, MAIN_SIZE, MAIN_SIZE)
	btn:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	if frame.GetFrameStrata then btn:SetFrameStrata(frame:GetFrameStrata()) end
	btn:SetFrameLevel((cooldown:GetFrameLevel() or 2) + 4)
	btn:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
	btn:RegisterForDrag("LeftButton")
	btn:EnableMouse(false)
	btn:HookScript("OnDragStart", function()
		if ns.db and not ns.db.locked then frame:StartMoving() end
	end)
	btn:HookScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		self:SavePosition()
	end)
	if RegisterStateDriver then
		pcall(RegisterStateDriver, btn, "visibility", "[combat] hide; show")
	end
	self.clickBtn = btn
	self:SyncClickBtnAnchor()
end

function UI:UpdateClickCast(pq)
	local btn = self.clickBtn
	if not btn or InCombatLockdown() then return end

	local db = ns.db or {}
	local canArm = (db.enabled ~= false)
		and (db.clickToCast ~= false)
		and (db.locked ~= false)
		and (pq and pq.currentClickKind ~= nil)

	if not canArm then
		if btn.EnableMouse then btn:EnableMouse(false) end
		if self.clickType ~= nil then
			self.clickType = nil
			self.clickVal = nil
			btn:SetAttribute("type", nil)
			btn:SetAttribute("spell", nil)
			btn:SetAttribute("macrotext", nil)
			btn:SetAttribute("unit", nil)
		end
		return
	end

	self:SyncClickBtnAnchor()
	if btn.EnableMouse then btn:EnableMouse(true) end

	if pq.currentClickKind == "poison" and pq.currentClickSpell and pq.currentClickSlot then
		local macro = string.format("/use %s\n/use %d", pq.currentClickSpell, pq.currentClickSlot)
		if self.clickType ~= "macro" or self.clickVal ~= macro then
			self.clickType = "macro"
			self.clickVal = macro
			btn:SetAttribute("type", "macro")
			btn:SetAttribute("macrotext", macro)
			btn:SetAttribute("spell", nil)
			btn:SetAttribute("unit", nil)
		end
	elseif pq.currentClickKind == "stealth" and pq.currentClickSpell then
		if self.clickType ~= "spell" or self.clickVal ~= pq.currentClickSpell then
			self.clickType = "spell"
			self.clickVal = pq.currentClickSpell
			btn:SetAttribute("type", "spell")
			btn:SetAttribute("spell", pq.currentClickSpell)
			btn:SetAttribute("macrotext", nil)
			btn:SetAttribute("unit", pq.currentClickUnit or "player")
		end
	end
end

function UI:BuildNameplateWidget()
	local np = CreateFrame("Frame", nil, UIParent)
	SetPixelSize(np, 64, 44)
	np:Hide()
	self.npFrame = np

	local npMain = CreateFrame("Button", nil, np)
	SetPixelSize(npMain, 32, 32)
	npMain:SetPoint("TOPLEFT", np, "TOPLEFT", 0, 0)
	local npMainTex = npMain:CreateTexture(nil, "ARTWORK")
	npMainTex:SetAllPoints()
	self.npMain = npMain
	self.npMainTex = npMainTex

	local npNext = CreateFrame("Button", nil, np)
	SetPixelSize(npNext, 22, 22)
	npNext:SetPoint("BOTTOMLEFT", npMain, "BOTTOMRIGHT", 3, 0)
	local npNextTex = npNext:CreateTexture(nil, "ARTWORK")
	npNextTex:SetAllPoints()
	npNextTex:SetAlpha(0.75)
	self.npNext = npNext
	self.npNextTex = npNextTex

	self.npPips = {}
	for i = 1, 5 do
		local pip = CreateFrame("Frame", nil, np, "BackdropTemplate")
		SetPixelSize(pip, 9, 3)
		pip:SetPoint("TOPLEFT", npMain, "BOTTOMLEFT", (i - 1) * 11, -3)
		local fill = pip:CreateTexture(nil, "ARTWORK")
		fill:SetAllPoints()
		fill:SetColorTexture(CRIMSON[1], CRIMSON[2], CRIMSON[3], 0.95)
		fill:Hide()
		pip.fill = fill
		self.npPips[i] = pip
	end

	local npEnergy = CreateFrame("StatusBar", nil, np)
	SetPixelHeight(npEnergy, 2)
	npEnergy:SetPoint("TOPLEFT", self.npPips[1], "BOTTOMLEFT", 0, -2)
	npEnergy:SetWidth(54)
	npEnergy:SetStatusBarTexture(T.SOLID)
	npEnergy:SetStatusBarColor(ENERGY_COLOR[1], ENERGY_COLOR[2], ENERGY_COLOR[3], 0.95)
	npEnergy:SetMinMaxValues(0, 100)
	npEnergy:SetValue(100)
	self.npEnergyBar = npEnergy
end

function UI:InitMasque()
	if self.masqueInitialized then return end
	local MSQ = ns.PulseUI and ns.PulseUI.GetMasque and ns.PulseUI.GetMasque()
	if not MSQ then return end

	local okHud, hudGroup = pcall(MSQ.Group, MSQ, addonName, "HUD Icons")
	if okHud and hudGroup and type(hudGroup.AddButton) == "function" then
		pcall(hudGroup.AddButton, hudGroup, self.main, { Icon = self.mainTex, Cooldown = self.cooldown })
		pcall(hudGroup.AddButton, hudGroup, self.nextIcon, { Icon = self.nextTex })
		self.masqueHudGroup = hudGroup
	end

	local okNp, npGroup = pcall(MSQ.Group, MSQ, addonName, "Nameplate Icons")
	if okNp and npGroup and type(npGroup.AddButton) == "function" and self.npMain and self.npNext then
		pcall(npGroup.AddButton, npGroup, self.npMain, { Icon = self.npMainTex })
		pcall(npGroup.AddButton, npGroup, self.npNext, { Icon = self.npNextTex })
		self.masqueNpGroup = npGroup
	end

	self.masqueInitialized = true
end

function UI:UpdateEnergyBar()
	if not UnitPower or not UnitPowerMax then return end
	local pt = Enum and Enum.PowerType and Enum.PowerType.Energy or 3
	local okE, val = pcall(UnitPower, "player", pt)
	local okM, maxV = pcall(UnitPowerMax, "player", pt)
	if not okE or not okM then return end

	if self.energyBar then
		pcall(self.energyBar.SetMinMaxValues, self.energyBar, 0, maxV)
		pcall(self.energyBar.SetValue, self.energyBar, val)
	end
	if self.npEnergyBar then
		pcall(self.npEnergyBar.SetMinMaxValues, self.npEnergyBar, 0, maxV)
		pcall(self.npEnergyBar.SetValue, self.npEnergyBar, val)
	end
end

function UI:ShouldShow()
	local db = ns.db
	if not db or not db.enabled then return false end
	if not db.locked then return true end
	local inCombat = self.combatFlag == true or InCombatLockdown()
	local hasHostile = ns.SafeBool(UnitExists, "target") == true and ns.SafeBool(UnitCanAttack, "player", "target") == true
	local vis = db.visibility or "combat"
	if vis == "always" then return true end
	if vis == "target" then return inCombat or hasHostile end
	return inCombat
end

function UI:ComputeTargetAlpha()
	if not self:ShouldShow() then return 0 end
	local db = ns.db or {}
	if not db.locked then return 1 end
	local inCombat = self.combatFlag == true or InCombatLockdown()
	local hasHostile = ns.SafeBool(UnitExists, "target") == true and ns.SafeBool(UnitCanAttack, "player", "target") == true
	if db.visibility == "always" and not inCombat and not hasHostile then
		return IDLE_ALPHA
	end
	return 1
end

function UI:CheckAlertSound(status, isProc)
	local db = ns.db
	if not db or db.sound == false or db.alertSounds == false or not PlaySound or not SOUNDKIT then
		self.lastAlertSoundKey = nil
		return
	end

	local key = nil
	if status and status:find("FACE", 1, true) then
		key = "FACE"
	elseif status and status:find("OFF-KICK", 1, true) then
		key = "OFF-KICK"
	elseif status and status:find("INTERRUPT", 1, true) then
		key = "INTERRUPT"
	elseif isProc or (status and status:find("PROC", 1, true)) then
		key = "PROC"
	end

	if key and key ~= self.lastAlertSoundKey then
		self.lastAlertSoundKey = key
		local kit = SOUNDKIT.RAID_WARNING or SOUNDKIT.READY_CHECK or 856
		pcall(PlaySound, kit, "SFX")
	elseif not key then
		self.lastAlertSoundKey = nil
	end
end

function UI:FormatTimers(tracker)
	if not tracker then return "" end
	local parts = {}
	local snd = tracker:GetSliceAndDiceRemaining()
	if snd > 0 then parts[#parts + 1] = string.format("SnD:%.0f", snd) end
	local hemo = tracker:GetHemoRemaining()
	if hemo > 0 then parts[#parts + 1] = string.format("H:%.0f", hemo) end
	local rup = tracker:GetRuptureRemaining()
	if rup > 0 then parts[#parts + 1] = string.format("R:%.0f", rup) end
	local gar = tracker:GetGarroteRemaining()
	if gar > 0 then parts[#parts + 1] = string.format("G:%.0f", gar) end
	local dm = tracker:GetDeathMarkRemaining()
	if dm > 0 then parts[#parts + 1] = string.format("DM:%.1f", dm) end
	return table.concat(parts, " ")
end

function UI:GetTargetNameplate(db, hasHostile)
	if not db or not db.nameplateMode or not hasHostile then return nil end
	if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit then return nil end
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
	if not ok or not plate or ns.IsSecret(plate) then return nil end
	if type(plate.IsShown) == "function" then
		local okS, shown = pcall(plate.IsShown, plate)
		if not okS or not shown then return nil end
	end
	return plate
end

function UI:Refresh()
	if not self.frame then return end

	local tracker = ns:GetModule("CombatTracker")
	local pq = ns:GetModule("PriorityQueue")
	local keybinds = ns:GetModule("Keybinds")
	local fx = ns:GetModule("FX")
	local db = ns.db or {}

	self.targetAlpha = self:ComputeTargetAlpha()
	self.currentAlpha = self.targetAlpha
	if self.targetAlpha > 0 then
		self.frame:SetAlpha(self.targetAlpha)
		self.frame:Show()
	else
		self.frame:Hide()
	end

	local cp = tracker and tracker:GetComboPoints() or 0
	if cp > (self.lastCP or 0) and fx and fx.Spark then
		fx:Spark(cp - self.lastCP)
	end
	self.lastCP = cp

	for i = 1, 5 do
		local filled = i <= cp
		if self.pips and self.pips[i] and self.pips[i].fill then
			self.pips[i].fill:SetShown(filled)
		end
		if self.npPips and self.npPips[i] and self.npPips[i].fill then
			self.npPips[i].fill:SetShown(filled)
		end
	end

	self:UpdateEnergyBar()
	if self.timerText then
		self.timerText:SetText(self:FormatTimers(tracker))
	end

	local cur, nxt, status
	if pq and pq.Evaluate then
		cur, nxt, status = pq:Evaluate()
	end

	if self.spellText then
		self.spellText:SetText(cur or "")
	end
	if self.statusText then
		self.statusText:SetText(status or "")
	end

	if self.mainTex then
		local tex = Icon(cur)
		self.mainTex:SetTexture(tex or "")
		self.mainTex:SetShown(tex ~= nil)
		if self.mainTex.SetVertexColor then
			if pq and pq.currentInRange == false then
				self.mainTex:SetVertexColor(OOR[1], OOR[2], OOR[3], 1)
			elseif pq and pq.currentOutOfEnergy then
				self.mainTex:SetVertexColor(OOE[1], OOE[2], OOE[3], 1)
			else
				self.mainTex:SetVertexColor(1, 1, 1, 1)
			end
		end
	end

	if self.nextTex then
		local nTex = Icon(nxt)
		self.nextTex:SetTexture(nTex or "")
		self.nextTex:SetShown(nTex ~= nil)
	end

	if db.showKeybinds ~= false and keybinds then
		UpdateKeybindPill(self.mainBindHolder, self.mainBindText, keybinds:GetForSpell(cur))
		UpdateKeybindPill(self.nextBindHolder, self.nextBindText, keybinds:GetForSpell(nxt))
	else
		UpdateKeybindPill(self.mainBindHolder, self.mainBindText, nil)
		UpdateKeybindPill(self.nextBindHolder, self.nextBindText, nil)
	end

	if self.cooldown and cur and C_Spell and C_Spell.GetSpellCooldownDuration and self.cooldown.SetCooldownFromDurationObject then
		local okD, durObj = pcall(C_Spell.GetSpellCooldownDuration, cur)
		if okD and durObj then
			pcall(self.cooldown.SetCooldownFromDurationObject, self.cooldown, durObj, true)
		end
	end

	if fx and fx.SetVisible then
		fx:SetVisible(self.targetAlpha > 0 and cur ~= nil)
		if pq and pq.currentIsProc then
			fx:SetState("ready")
		elseif tracker and tracker:IsDeathMarkActive() then
			fx:SetState("burst")
		else
			fx:SetState("idle")
		end
	end

	self:CheckAlertSound(status, pq and pq.currentIsProc)
	self:UpdateClickCast(pq)

	-- Nameplate Mode
	local hasHostile = ns.SafeBool(UnitExists, "target") == true and ns.SafeBool(UnitCanAttack, "player", "target") == true
	local plate = self:GetTargetNameplate(db, hasHostile)
	if plate and self.npFrame and self.targetAlpha > 0 and cur then
		self.npFrame:ClearAllPoints()
		self.npFrame:SetPoint("RIGHT", plate, "LEFT", db.nameplateOffsetX or -4, db.nameplateOffsetY or 0)
		self.npMainTex:SetTexture(Icon(cur) or "")
		self.npNextTex:SetTexture(Icon(nxt) or "")
		self.npNext:SetShown(nxt ~= nil)
		self.npFrame:Show()
	elseif self.npFrame then
		self.npFrame:Hide()
	end
end

function UI:OnUpdate(elapsed)
	local fx = ns:GetModule("FX")
	if fx and fx.Update then
		fx:Update(elapsed)
	end
end

function UI:ApplyScale()
	if not self.frame then return end
	local s = (ns.db and ns.db.scale) or 1.0
	self.frame:SetScale(s)
	if not InCombatLockdown() then self:SyncClickBtnAnchor() end
end

function UI:ApplyPosition()
	if not self.frame then return end
	local pos = (ns.db and ns.db.position) or ns.DefaultPosition()
	self.frame:ClearAllPoints()
	self.frame:SetPoint(pos.point or "BOTTOM", UIParent, pos.relativePoint or "BOTTOM", pos.x or 0, pos.y or 220)
	if not InCombatLockdown() then self:SyncClickBtnAnchor() end
end

function UI:SavePosition()
	if not self.frame or not ns.db then return end
	local point, _, relativePoint, x, y = self.frame:GetPoint(1)
	if point then
		ns.db.position = { point = point, relativePoint = relativePoint, x = x or 0, y = y or 0 }
	end
end

function UI:ApplyLock(locked)
	if not self.frame then return end
	if locked == nil then locked = not ns.db or ns.db.locked ~= false end
	self.frame:EnableMouse(not locked)
	self:Refresh()
end

function UI:DebugLine()
	return string.format("ui shown=%s alpha=%.2f cp=%d",
		tostring(self.frame and self.frame:IsShown()),
		self.currentAlpha or 0,
		self.lastCP or 0)
end
