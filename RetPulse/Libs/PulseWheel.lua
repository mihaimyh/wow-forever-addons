local addonName, ns = ...

-------------------------------------------------------------------------------
-- PulseWheel — Shared WoW: Forever (Interface 16001) Dual Mouseover Radial Wheel
-- Embedded into any addon's private namespace (`ns.PulseWheel`).
-- Zero class- or addon-specific hardcoding; safe against secret values,
-- Masque skinning, and combat lockdown.
--
-- Usage in any *Pulse addon:
--   1. Add `Libs\PulseWheel.lua` to your .toc (after PulseCore.lua & PulseUI.lua).
--   2. Add `Bindings.xml` with:
--        <Binding name="CLICK MyAddonWheelTrigger:LeftButton" header="MYADDON" category="MyAddon" />
--   3. In your class module (e.g. CCWheel.lua):
--        local CCWheel = ns:NewModule("CCWheel")
--        ns.PulseWheel.Attach(CCWheel, {
--            addonTitle = "RoguePulse",
--            framePrefix = "RoguePulseWheel",
--            bindingHeader = "ROGUEPULSE",
--            bindingLabel = "Open CC Wheel (Mouseover)",
--            masqueGroup = "CC Wheel",
--            slashPrefix = "/rogue wheel",
--            hostileSpells = {
--                { dbKey = "ccWheelSap", spellKey = "SAP", onlyTypes = { 7 }, allowPlayers = true, reason = "Humanoid only", label = "Sap", tooltip = "..." },
--                ...
--            },
--            friendlySpells = {}, -- optional; omit or leave empty for hostile-only classes
--        })
--   4. In Config.lua:
--        local cat, lay = MakeSubcategory("CC Wheel")
--        CCWheel:RegisterSettings(cat, lay, self.settings)
-------------------------------------------------------------------------------
ns.PulseWheel = ns.PulseWheel or {}
local PulseWheel = ns.PulseWheel

PulseWheel.CREATURE_TYPES = {
	BEAST      = 1,
	DRAGONKIN  = 2,
	DEMON      = 3,
	ELEMENTAL  = 4,
	GIANT      = 5,
	UNDEAD     = 6,
	HUMANOID   = 7,
	CRITTER    = 8,
	MECHANICAL = 9,
}

local ENGLISH_CREATURE_NAMES = {
	[1] = "Beast",
	[2] = "Dragonkin",
	[3] = "Demon",
	[4] = "Elemental",
	[5] = "Giant",
	[6] = "Undead",
	[7] = "Humanoid",
	[8] = "Critter",
	[9] = "Mechanical",
}

local WHEEL_SIZE = 180
local CENTER_SIZE = 60
local PORTRAIT_SIZE = 52
local RADIUS = 58
local PETAL_HIT_SIZE = 34
local ICON_BASE = 32
local ICON_HOVER = 46
local SCALE_HOVER = ICON_HOVER / ICON_BASE

local DEFAULT_HOSTILE_RIM = { 0.92, 0.24, 0.22 }
local DEFAULT_FRIENDLY_RIM = { 0.35, 0.88, 0.55 }
local DEFAULT_GOLD = { 0.94, 0.78, 0.38 }
local DEFAULT_OOR = { 1.00, 0.42, 0.38 }
local DEFAULT_OOM = { 0.38, 0.68, 1.00 }

local POST_CLOSE = [[
	if not down then control:Hide() end
]]

local PETAL_PRE = [[
	if down then return nil, nil end
	if button == "RightButton" then
		return nil, "close"
	end
	local inCombat = SecureCmdOptionParse("[combat] 1; 0") == "1"
	if not inCombat and self:GetAttribute("oocBlocked") then
		return false
	end
	if control:GetAttribute("autoClose") then
		return nil, "close"
	end
	return nil, nil
]]

local PETAL_POST = [[
	if not down and message == "close" then
		control:Hide()
	end
]]

local TRIGGER_PRE = [[
	if down then return false end
	local hWheel = control:GetFrameRef("hostile")
	local fWheel = control:GetFrameRef("friendly")
	if not control:GetAttribute("enabled") then
		if hWheel then hWheel:Hide() end
		if fWheel then fWheel:Hide() end
		return false
	end
	local kind = SecureCmdOptionParse("[@mouseover,harm,nodead] hostile; [@mouseover,help,nodead] friendly; none")
	if kind == "hostile" then
		if not control:GetAttribute("hasHostileSlots") then
			if hWheel then hWheel:Hide() end
			if fWheel then fWheel:Hide() end
			return false
		end
		return nil, "hostile"
	elseif kind == "friendly" then
		if not control:GetAttribute("hasFriendlySlots") then
			if hWheel then hWheel:Hide() end
			if fWheel then fWheel:Hide() end
			return false
		end
		return nil, "friendly"
	end
	local wasOpen = (hWheel and hWheel:IsShown()) or (fWheel and fWheel:IsShown())
	if hWheel then hWheel:Hide() end
	if fWheel then fWheel:Hide() end
	if wasOpen and control:GetAttribute("clearOnClose") then
		return "clear", "close"
	end
	return false
]]

local TRIGGER_POST = [[
	local hWheel = control:GetFrameRef("hostile")
	local fWheel = control:GetFrameRef("friendly")
	if hWheel then hWheel:Hide() end
	if fWheel then fWheel:Hide() end
	if message ~= "hostile" and message ~= "friendly" then return end
	local unit = control:GetAttribute("unitMode") or "focus"
	if not UnitExists(unit) then return end
	local wheel = (message == "hostile") and hWheel or fWheel
	if not wheel then return end
	wheel:ClearAllPoints()
	wheel:SetPoint("CENTER", "$cursor", "BOTTOMLEFT", 0, 0)
	wheel:Show()
]]

local function SafeTexture(spell)
	if not spell or not C_Spell or not C_Spell.GetSpellTexture then return nil end
	local ok, tex = pcall(C_Spell.GetSpellTexture, spell)
	if ok and not ns.IsSecret(tex) then return tex end
	return nil
end

local function SafeSpellName(spell)
	if not spell then return "" end
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, spell)
		if ok and type(info) == "table" and type(info.name) == "string" and not ns.IsSecret(info.name) then
			return info.name
		end
	end
	return tostring(spell)
end

local function SafeUnitExists(unit)
	if not unit or not UnitExists then return false end
	local ok, exists = pcall(UnitExists, unit)
	return ok and ns.IsReadable(exists) and exists == true
end

local function ResolveCreatureTypeNames(allowedTypeIDs)
	local names = {}
	for _, typeID in ipairs(allowedTypeIDs) do
		local eng = ENGLISH_CREATURE_NAMES[typeID]
		if eng then names[eng] = true end
		if C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo then
			local okT, info = pcall(C_CreatureInfo.GetCreatureTypeInfo, typeID)
			if okT and type(info) == "table" and not ns.IsSecret(info) then
				local okN, nm = pcall(function() return info.name end)
				if okN and ns.IsReadable(nm) and type(nm) == "string" and nm ~= "" then
					names[nm] = true
				end
			end
		end
	end
	return names
end

-- Returns true if compatible, false if definitively incompatible, or nil if
-- unknown / secret (fail-open so combat secrecy never falsely dims valid spells).
function PulseWheel.IsUnitMatchingCreatureTypes(unit, allowedTypeIDs, allowPlayers)
	if not SafeUnitExists(unit) then return nil end
	if type(allowedTypeIDs) ~= "table" or #allowedTypeIDs == 0 then return true end

	local isPlayer = UnitIsPlayer and ns.SafeBool(UnitIsPlayer, unit)
	if isPlayer == true then
		return allowPlayers == true
	end
	if isPlayer == false and UnitCreatureType then
		local okT, ct, ctID = pcall(UnitCreatureType, unit)
		if not okT then return nil end
		if ns.IsReadable(ctID) and type(ctID) == "number" then
			for _, id in ipairs(allowedTypeIDs) do
				if ctID == id then return true end
			end
			return false
		end
		if ns.IsReadable(ct) and type(ct) == "string" and ct ~= "" then
			local allowedNames = ResolveCreatureTypeNames(allowedTypeIDs)
			return allowedNames[ct] == true
		end
	end
	return nil
end

-- Parses a WoW binding string (e.g. "BUTTON3", "ALT-BUTTON1") into unit-frame
-- click-forwarding attributes, or nil for keyboard/scroll/unmodified LMB/RMB.
function PulseWheel.ParseMouseBinding(key)
	if type(key) ~= "string" or key == "" then return nil end
	local upper = key:upper()
	local tokens = {}
	for tok in upper:gmatch("[^-]+") do
		tokens[#tokens + 1] = tok
	end
	if #tokens == 0 then return nil end

	local hasAlt, hasCtrl, hasShift = false, false, false
	for i = 1, #tokens - 1 do
		local mod = tokens[i]
		if mod == "ALT" then
			hasAlt = true
		elseif mod == "CTRL" then
			hasCtrl = true
		elseif mod == "SHIFT" then
			hasShift = true
		else
			return nil
		end
	end

	local btnTok = tokens[#tokens]
	local btnNum
	if btnTok == "LEFTBUTTON" then
		btnNum = 1
	elseif btnTok == "RIGHTBUTTON" then
		btnNum = 2
	elseif btnTok == "MIDDLEBUTTON" then
		btnNum = 3
	else
		local n = btnTok:match("^BUTTON(%d+)$")
		if n then
			btnNum = tonumber(n)
		end
	end

	if not btnNum or btnNum < 1 or btnNum > 31 then
		return nil
	end

	local prefix = (hasAlt and "alt-" or "")
		.. (hasCtrl and "ctrl-" or "")
		.. (hasShift and "shift-" or "")

	-- Never hijack unmodified LeftButton (target) or RightButton (unit menu) on unit frames.
	if (btnNum == 1 or btnNum == 2) and prefix == "" then
		return nil
	end

	local suffix = tostring(btnNum)
	return {
		prefix = prefix,
		suffix = suffix,
		typeAttr = prefix .. "type" .. suffix,
		clickAttr = prefix .. "clickbutton" .. suffix,
	}
end

local function IsEligibleUnitFrame(frame)
	if type(frame) ~= "table" then return false end
	if frame.IsForbidden and frame:IsForbidden() then return false end
	if frame.disableMouse then return false end
	if type(frame.SetAttribute) ~= "function" or type(frame.GetAttribute) ~= "function" then
		return false
	end
	local okN, fname = pcall(function() return frame.GetName and frame:GetName() end)
	if okN and type(fname) == "string" and fname:find("^NamePlate") then
		return false
	end
	local okU, u = pcall(function() return frame.unit or frame:GetAttribute("unit") end)
	if okU and type(u) == "string" and u:find("^nameplate") then
		return false
	end
	return true
end

function PulseWheel.Attach(mod, cfg)
	assert(type(mod) == "table", "PulseWheel.Attach expects a module table")
	assert(type(cfg) == "table", "PulseWheel.Attach expects a config table")

	local T = ns.UITheme or {}
	local GOLD = T.GOLD or DEFAULT_GOLD
	local OOR = T.OOR or DEFAULT_OOR
	local OOM = T.OOM or DEFAULT_OOM
	local MEDIA = cfg.mediaPath or T.MEDIA or ("Interface\\AddOns\\" .. tostring(ns.addonName or addonName) .. "\\Media\\")
	local RING_TEX = MEDIA .. (cfg.ringTexture or "ring")
	local RIM_TEX = MEDIA .. (cfg.portraitRimTexture or "portrait_ring")

	local addonTitle = cfg.addonTitle or tostring(ns.addonName or addonName)
	local framePrefix = cfg.framePrefix or (addonTitle .. "Wheel")
	local triggerName = cfg.triggerName or (framePrefix .. "Trigger")
	local controllerName = cfg.controllerName or (framePrefix .. "Controller")
	local hostileFrameName = cfg.hostileFrameName or (framePrefix .. "Hostile")
	local friendlyFrameName = cfg.friendlyFrameName or (framePrefix .. "Friendly")
	local masqueGroupName = cfg.masqueGroup or "CC Wheel"
	local slashPrefix = cfg.slashPrefix or "/wheel"
	local hostileRim = cfg.hostileRimColor or DEFAULT_HOSTILE_RIM
	local friendlyRim = cfg.friendlyRimColor or DEFAULT_FRIENDLY_RIM

	local dbKeys = cfg.dbKeys or {}
	local KEY_ENABLED = dbKeys.enabled or "ccWheelEnabled"
	local KEY_MODE = dbKeys.mode or "ccWheelMode"
	local KEY_CLEAR = dbKeys.clearFocus or "ccWheelClearFocus"
	local KEY_AUTOCLOSE = dbKeys.autoClose or "ccWheelAutoClose"
	local KEY_SCALE = dbKeys.scale or "ccWheelScale"

	local hostileDefs = cfg.hostileSpells or {}
	local friendlyDefs = cfg.friendlySpells or {}
	local maxHostileSlots = (#hostileDefs > 0) and (cfg.maxSlots or math.max(1, #hostileDefs)) or 0
	local maxFriendlySlots = (#friendlyDefs > 0) and (cfg.maxSlots or math.max(1, #friendlyDefs)) or 0

	if cfg.bindingHeader then
		_G["BINDING_HEADER_" .. cfg.bindingHeader] = addonTitle
	end
	if cfg.bindingLabel then
		_G["BINDING_NAME_CLICK " .. triggerName .. ":LeftButton"] = cfg.bindingLabel
	end

	local function IsAddonAllowed()
		if type(cfg.isAllowed) == "function" then
			return cfg.isAllowed() == true
		end
		return true
	end

	local function ResolveSpellByKey(spellKey)
		if type(cfg.resolveSpellName) == "function" then
			return cfg.resolveSpellName(spellKey)
		end
		return ns.SPELLS and ns.SPELLS[spellKey]
	end

	local defByKey = {}
	for _, list in ipairs({ hostileDefs, friendlyDefs }) do
		for _, def in ipairs(list) do
			if def.spellKey then defByKey[def.spellKey] = def end
			if def.fallbackKey then defByKey[def.fallbackKey] = def end
		end
	end

	local function ResetWheelIcons(wheel)
		if not wheel or not wheel.slots then return end
		wheel.animating = false
		for _, slot in ipairs(wheel.slots) do
			slot.visualScale = 1.0
			slot.desiredScale = 1.0
			if slot.visual then
				slot.visual:SetScale(1.0)
				slot.visual:SetAlpha(1.0)
			end
			if slot.holder and slot.holder.SetFrameLevel and wheel.artwork and wheel.artwork.GetFrameLevel then
				slot.holder:SetFrameLevel(wheel.artwork:GetFrameLevel())
			end
			if slot.border and not wheel.masqueEnabled then
				slot.border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.55)
			end
		end
		if wheel.hoverLabel then
			wheel.hoverLabel:SetText("")
			wheel.hoverLabel:Hide()
		end
	end

	local function AnimateWheelIcons(wheel, elapsed)
		if not wheel or not wheel.animating or not wheel.slots then return end
		local dt = elapsed or 0
		local moving = false
		local rate = math.min(1, dt * 24)
		for _, slot in ipairs(wheel.slots) do
			if slot.active and slot.visual then
				local cur = slot.visualScale or 1.0
				local wanted = slot.desiredScale or 1.0
				if math.abs(cur - wanted) > 0.005 then
					cur = cur + (wanted - cur) * rate
					moving = true
				else
					cur = wanted
				end
				slot.visualScale = cur
				slot.visual:SetScale(cur)
			end
		end
		wheel.animating = moving
	end

	mod._pulseWheelConfig = cfg
	mod._pulseWheelKeys = {
		enabled = KEY_ENABLED,
		mode = KEY_MODE,
		clearFocus = KEY_CLEAR,
		autoClose = KEY_AUTOCLOSE,
		scale = KEY_SCALE,
	}

	-- Weak-keyed maps avoid mutating Blizzard frames directly (prevents taint).
	local trackedUnitFrames = setmetatable({}, { __mode = "k" })
	local appliedFrameAttrs = setmetatable({}, { __mode = "k" })

	function mod:GetDesiredMouseBindings()
		local desired = {}
		if not self.built or not self.trigger then return desired end
		local db = ns.db or {}
		if db.enabled == false or db[KEY_ENABLED] == false then
			return desired
		end
		if type(GetBindingKey) ~= "function" then return desired end
		local res = { pcall(GetBindingKey, "CLICK " .. triggerName .. ":LeftButton") }
		if not res[1] then return desired end
		for i = 2, #res do
			local k = res[i]
			if ns.IsReadable(k) and type(k) == "string" and k ~= "" then
				local info = PulseWheel.ParseMouseBinding(k)
				if info then
					desired[info.typeAttr] = info.clickAttr
				end
			end
		end
		return desired
	end

	function mod:RegisterUnitFrame(frame)
		if not IsEligibleUnitFrame(frame) then return false end
		trackedUnitFrames[frame] = true
		if self.built then
			if InCombatLockdown and InCombatLockdown() then
				self.pendingFrameSync = true
			else
				self:SyncSingleUnitFrame(frame)
			end
		end
		return true
	end

	function mod:CollectUnitFrames()
		local function Track(f)
			if IsEligibleUnitFrame(f) then
				trackedUnitFrames[f] = true
			end
		end

		local unitGlobals = {
			"PlayerFrame",
			"PetFrame",
			"TargetFrame",
			"TargetFrameToT",
			"FocusFrame",
			"FocusFrameToT",
		}
		for i = 1, 5 do
			unitGlobals[#unitGlobals + 1] = "Boss" .. i .. "TargetFrame"
		end
		for _, gName in ipairs(unitGlobals) do
			Track(_G[gName])
		end

		local pf = _G.PartyFrame
		if type(pf) == "table" then
			for i = 1, 4 do
				local mf = pf["MemberFrame" .. i]
				Track(mf)
				if type(mf) == "table" then
					Track(mf.PetFrame)
				end
			end
			if pf.PartyMemberFramePool and type(pf.PartyMemberFramePool.EnumerateActive) == "function" then
				local okPool, iter, inv, init = pcall(pf.PartyMemberFramePool.EnumerateActive, pf.PartyMemberFramePool)
				if okPool and type(iter) == "function" then
					for mf in iter, inv, init do
						Track(mf)
						if type(mf) == "table" then
							Track(mf.PetFrame)
						end
					end
				end
			end
		end

		for i = 1, 4 do
			Track(_G["PartyMemberFrame" .. i])
			Track(_G["PartyMemberFrame" .. i .. "PetFrame"])
		end

		for i = 1, 5 do
			Track(_G["CompactPartyFrameMember" .. i])
			Track(_G["CompactPartyFramePet" .. i])
		end

		for i = 1, 40 do
			Track(_G["CompactRaidFrame" .. i])
		end

		for g = 1, 8 do
			for m = 1, 5 do
				Track(_G["CompactRaidGroup" .. g .. "Member" .. m])
			end
		end

		if type(_G.ClickCastFrames) == "table" then
			for frame, active in pairs(_G.ClickCastFrames) do
				if active then
					Track(frame)
				end
			end
		end
	end

	function mod:SyncSingleUnitFrame(frame, desired)
		if not self.built or not self.trigger then return end
		if InCombatLockdown and InCombatLockdown() then
			self.pendingFrameSync = true
			return
		end
		if not IsEligibleUnitFrame(frame) then return end

		desired = desired or self:GetDesiredMouseBindings()
		local applied = appliedFrameAttrs[frame]

		-- Clear stale attributes owned by this wheel
		if applied then
			local toClear = {}
			for typeAttr, clickAttr in pairs(applied) do
				if not desired[typeAttr] then
					toClear[#toClear + 1] = { typeAttr, clickAttr }
				end
			end
			for _, pair in ipairs(toClear) do
				local typeAttr, clickAttr = pair[1], pair[2]
				local okG, curBtn = pcall(frame.GetAttribute, frame, clickAttr)
				if okG and curBtn == self.trigger then
					pcall(frame.SetAttribute, frame, typeAttr, nil)
					pcall(frame.SetAttribute, frame, clickAttr, nil)
				end
				applied[typeAttr] = nil
			end
		end

		-- Apply desired attributes without clobbering existing third-party bindings
		for typeAttr, clickAttr in pairs(desired) do
			local okT, curType = pcall(frame.GetAttribute, frame, typeAttr)
			local okB, curBtn = pcall(frame.GetAttribute, frame, clickAttr)
			if (applied and applied[typeAttr])
				or (okT and (curType == nil or curType == ""))
				or (okB and curBtn == self.trigger) then
				pcall(frame.SetAttribute, frame, typeAttr, "click")
				pcall(frame.SetAttribute, frame, clickAttr, self.trigger)
				if not applied then
					applied = {}
					appliedFrameAttrs[frame] = applied
				end
				applied[typeAttr] = clickAttr
			end
		end

		if applied and next(applied) == nil then
			appliedFrameAttrs[frame] = nil
		end
	end

	function mod:SyncUnitFrameBindings()
		if not self.built or not self.trigger then return end
		if InCombatLockdown and InCombatLockdown() then
			self.pendingFrameSync = true
			return
		end
		self.pendingFrameSync = false
		self:CollectUnitFrames()
		local desired = self:GetDesiredMouseBindings()
		for frame in pairs(trackedUnitFrames) do
			self:SyncSingleUnitFrame(frame, desired)
		end
	end

	function mod:GetUnitMode()
		if ns.db and ns.db[KEY_MODE] == "target" then
			return "target"
		end
		return "focus"
	end

	function mod:ShouldClearFocus()
		if self:GetUnitMode() ~= "focus" then return false end
		return not ns.db or ns.db[KEY_CLEAR] ~= false
	end

	function mod:ShouldAutoClose()
		return not ns.db or ns.db[KEY_AUTOCLOSE] ~= false
	end

	function mod:ResolveActiveSpells(kind)
		local defs = (kind == "hostile") and hostileDefs or friendlyDefs
		local db = ns.db or {}
		local list = {}

		for _, def in ipairs(defs) do
			if not def.dbKey or db[def.dbKey] ~= false then
				local primary = ResolveSpellByKey(def.spellKey)
				if primary and ns.IsSpellKnownByName(primary) then
					list[#list + 1] = {
						spell = primary,
						key = def.spellKey,
						dbKey = def.dbKey,
						def = def,
					}
				elseif def.fallbackKey then
					local fallback = ResolveSpellByKey(def.fallbackKey)
					if fallback and ns.IsSpellKnownByName(fallback) then
						list[#list + 1] = {
							spell = fallback,
							key = def.fallbackKey,
							dbKey = def.dbKey,
							def = def,
						}
					end
				end
			end
		end

		return list
	end

	function mod:BuildCastMacro(kind, spellName)
		local unit = self:GetUnitMode()
		local cond = (kind == "hostile") and "harm,nodead" or "help,nodead"
		local macro = string.format("/cast [@%s,%s] %s", unit, cond, spellName)
		if self:ShouldClearFocus() and self:ShouldAutoClose() then
			macro = macro .. "\n/clearfocus"
		end
		return macro
	end

	function mod:BuildClearMacro()
		if self:ShouldClearFocus() then
			return "/clearfocus"
		end
		return nil
	end

	function mod:BuildTriggerMacro()
		local cmd = (self:GetUnitMode() == "target") and "/target" or "/focus"
		return cmd .. " [@mouseover,harm,nodead][@mouseover,help,nodead]"
	end

	function mod:GetTargetIncompatibilityReason(spellKey, unit)
		local def = spellKey and defByKey[spellKey]
		if not def or not def.onlyTypes then return nil end
		local ok = PulseWheel.IsUnitMatchingCreatureTypes(unit, def.onlyTypes, def.allowPlayers)
		if ok == false then
			return def.reason or "Invalid target"
		end
		return nil
	end

	function mod:RefreshPortrait(wheel)
		if not wheel then return end
		local unit = self:GetUnitMode()
		local exists = SafeUnitExists(unit)

		if wheel.portrait then
			if exists and SetPortraitTexture then
				local ok = pcall(SetPortraitTexture, wheel.portrait, unit)
				if not ok then
					wheel.portrait:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
				end
			else
				wheel.portrait:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
			end
		end

		if wheel.unitLabel then
			local display = exists and ns.SafeUnitName and ns.SafeUnitName(unit) or nil
			if not display or display == "" then
				display = (wheel.kind == "hostile") and "Hostile" or "Friendly"
			end
			wheel.unitLabel:SetText(display)
			local r, g, b = wheel.rimColor[1], wheel.rimColor[2], wheel.rimColor[3]
			if wheel.kind == "friendly" and exists then
				local cls = ns.SafeUnitClass and ns.SafeUnitClass(unit)
				if cls and ns.GetClassColorRGB then
					local okC, cr, cg, cb = ns.GetClassColorRGB(cls, false)
					if okC then
						r, g, b = cr, cg, cb
					end
				end
			end
			wheel.unitLabel:SetTextColor(r, g, b, 1)
		end
	end

	function mod:UpdateSlotVisual(slot, unit)
		if not slot or not slot.active or not slot.spell or not slot.visual then return end
		local spell = slot.spell
		local now = GetTime()

		-- Live cooldown swipe (secret-safe pass-through first, then callbacks / readable fallback)
		local cdApplied = false
		local cooldown = slot.cooldown
		if cooldown then
			if C_Spell and C_Spell.GetSpellCooldownDuration and cooldown.SetCooldownFromDurationObject then
				local okD, durObj = pcall(C_Spell.GetSpellCooldownDuration, spell, false)
				if okD and durObj ~= nil then
					local okS = pcall(cooldown.SetCooldownFromDurationObject, cooldown, durObj, true)
					if okS then
						cdApplied = true
						cooldown:Show()
					end
				end
			end
			if not cdApplied and type(cfg.getCooldownWindow) == "function" then
				local start, dur = cfg.getCooldownWindow(spell)
				if start and dur and dur > 0 then
					cooldown:SetCooldown(start, dur)
					cooldown:Show()
					cdApplied = true
				end
			end
			if not cdApplied and not InCombatLockdown() and C_Spell and C_Spell.GetSpellCooldown then
				local okC, info = pcall(C_Spell.GetSpellCooldown, spell)
				if okC and type(info) == "table" and ns.IsReadable(info.startTime) and ns.IsReadable(info.duration) then
					if info.duration > 0 and (info.startTime + info.duration) > now then
						cooldown:SetCooldown(info.startTime, info.duration)
						cooldown:Show()
						cdApplied = true
					end
				end
			end
			if not cdApplied then
				cooldown:Clear()
				cooldown:Hide()
			end
		end

		-- Target creature-type compatibility check (secret-safe, fail-open)
		local incompatibleReason = self:GetTargetIncompatibilityReason(slot.spellKey, unit)
		slot.incompatibleReason = incompatibleReason
		if incompatibleReason then
			slot.outOfRange = false
			slot.onCooldown = false
			slot.desiredScale = 1.0
			slot.visual:SetAlpha(0.35)
			if slot.icon then
				slot.icon:SetDesaturated(true)
				slot.icon:SetAlpha(0.30)
				slot.icon:SetVertexColor(0.55, 0.55, 0.55, 1)
			end
			if slot.button and not (InCombatLockdown and InCombatLockdown()) then
				slot.button:SetAttribute("oocBlocked", true)
			end
			return
		end
		slot.visual:SetAlpha(1.0)

		-- On-cooldown dim state from readable sources
		local onCooldown = false
		if type(cfg.isSpellReady) == "function" then
			local ready, rem = cfg.isSpellReady(spell)
			if ready == false and (rem == nil or rem > 1.5) then
				onCooldown = true
			end
		elseif not InCombatLockdown() and C_Spell and C_Spell.GetSpellCooldown then
			local okC, info = pcall(C_Spell.GetSpellCooldown, spell)
			if okC and type(info) == "table" and ns.IsReadable(info.startTime) and ns.IsReadable(info.duration) then
				if info.duration > 1.5 and (info.startTime + info.duration) > now then
					onCooldown = true
				end
			end
		end

		-- Range check on locked unit (secret-safe)
		local outOfRange = false
		if SafeUnitExists(unit) and C_Spell and C_Spell.IsSpellInRange then
			local okR, inRange = pcall(C_Spell.IsSpellInRange, spell, unit)
			if okR and ns.IsReadable(inRange) then
				if inRange == false or inRange == 0 then
					outOfRange = true
				end
			end
		end

		-- Usability / resource check
		local noMana = false
		if C_Spell and C_Spell.IsSpellUsable then
			local okU, _, insufficientPower = pcall(C_Spell.IsSpellUsable, spell)
			if okU and ns.IsReadable(insufficientPower) and insufficientPower == true then
				noMana = true
			end
		end

		slot.outOfRange = outOfRange
		slot.onCooldown = onCooldown
		if slot.button and not (InCombatLockdown and InCombatLockdown()) then
			slot.button:SetAttribute("oocBlocked", (outOfRange or onCooldown) and true or false)
		end

		local icon = slot.icon
		if icon then
			if onCooldown then
				icon:SetDesaturated(true)
				icon:SetAlpha(0.55)
			elseif outOfRange then
				slot.visual:SetAlpha(0.75)
				icon:SetDesaturated(false)
				icon:SetAlpha(0.60)
			elseif noMana then
				icon:SetDesaturated(false)
				icon:SetAlpha(0.82)
			else
				icon:SetDesaturated(false)
				icon:SetAlpha(1.0)
			end

			if outOfRange then
				icon:SetVertexColor(OOR[1], OOR[2] * 0.65, OOR[3] * 0.65, 1)
			elseif noMana then
				icon:SetVertexColor(OOM[1], OOM[2], OOM[3], 1)
			else
				icon:SetVertexColor(1, 1, 1, 1)
			end
		end
	end

	function mod:UpdateWheelVisuals(wheel)
		if not wheel or not wheel.slots then return end
		local unit = self:GetUnitMode()
		for _, slot in ipairs(wheel.slots) do
			if slot.active then
				self:UpdateSlotVisual(slot, unit)
			end
		end
	end

	function mod:CreateWheel(frameName, kind, rimColor, slotCount)
		if not slotCount or slotCount <= 0 then return nil end
		local ok, wheel = pcall(CreateFrame, "Frame", frameName, UIParent, "SecureHandlerStateTemplate")
		if not ok or not wheel then return nil end

		wheel:Hide()
		wheel:SetSize(WHEEL_SIZE, WHEEL_SIZE)
		wheel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		wheel:SetFrameStrata("DIALOG")
		wheel:SetClampedToScreen(true)
		wheel:EnableMouse(true)
		wheel.kind = kind
		wheel.rimColor = rimColor
		wheel.slots = {}

		local artwork = CreateFrame("Frame", nil, wheel)
		artwork:SetAllPoints(wheel)
		artwork:SetFrameLevel(wheel:GetFrameLevel() + 4)
		if artwork.EnableMouse then artwork:EnableMouse(false) end
		wheel.artwork = artwork

		local closeBtn = CreateFrame("Button", frameName .. "Close", wheel, "SecureActionButtonTemplate")
		closeBtn:SetAllPoints(wheel)
		closeBtn:SetFrameLevel(wheel:GetFrameLevel())
		closeBtn:RegisterForClicks("RightButtonUp")
		closeBtn:SetAttribute("useOnKeyDown", false)
		wheel:WrapScript(closeBtn, "OnClick", "return nil, true", POST_CLOSE)
		wheel.closeBtn = closeBtn

		local centerBtn = CreateFrame("Button", frameName .. "Center", wheel, "SecureActionButtonTemplate")
		centerBtn:SetSize(CENTER_SIZE, CENTER_SIZE)
		centerBtn:SetPoint("CENTER", wheel, "CENTER", 0, 0)
		centerBtn:SetFrameLevel(wheel:GetFrameLevel() + 2)
		centerBtn:RegisterForClicks("AnyUp")
		centerBtn:SetAttribute("useOnKeyDown", false)
		wheel:WrapScript(centerBtn, "OnClick", "return nil, true", POST_CLOSE)
		wheel.centerBtn = centerBtn

		local glow = centerBtn:CreateTexture(nil, "BACKGROUND")
		glow:SetPoint("CENTER", centerBtn, "CENTER", 0, 0)
		glow:SetSize(84, 84)
		glow:SetTexture(RING_TEX)
		glow:SetBlendMode("ADD")
		glow:SetVertexColor(rimColor[1], rimColor[2], rimColor[3], 0.30)

		local portrait = centerBtn:CreateTexture(nil, "ARTWORK")
		portrait:SetPoint("CENTER", centerBtn, "CENTER", 0, 0)
		portrait:SetSize(PORTRAIT_SIZE, PORTRAIT_SIZE)
		portrait:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		if centerBtn.CreateMaskTexture and portrait.AddMaskTexture then
			local okM, mask = pcall(centerBtn.CreateMaskTexture, centerBtn, nil, "ARTWORK")
			if okM and mask then
				mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
				mask:SetAllPoints(portrait)
				pcall(portrait.AddMaskTexture, portrait, mask)
			end
		end
		wheel.portrait = portrait

		local rim = centerBtn:CreateTexture(nil, "OVERLAY")
		rim:SetPoint("CENTER", centerBtn, "CENTER", 0, 0)
		rim:SetSize(74, 74)
		rim:SetTexture(RIM_TEX)
		rim:SetVertexColor(rimColor[1], rimColor[2], rimColor[3], 0.95)
		wheel.rim = rim

		local unitLabel = artwork:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		unitLabel:SetPoint("BOTTOM", wheel, "TOP", 0, 4)
		unitLabel:SetJustifyH("CENTER")
		if unitLabel.SetShadowOffset then
			unitLabel:SetShadowOffset(1, -1)
			unitLabel:SetShadowColor(0, 0, 0, 1)
		end
		unitLabel:SetText("")
		wheel.unitLabel = unitLabel

		local hoverLabel = artwork:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		hoverLabel:SetPoint("TOP", wheel, "BOTTOM", 0, -4)
		hoverLabel:SetJustifyH("CENTER")
		hoverLabel:SetTextColor(1, 0.96, 0.85, 1)
		if hoverLabel.SetShadowOffset then
			hoverLabel:SetShadowOffset(1, -1)
			hoverLabel:SetShadowColor(0, 0, 0, 1)
		end
		hoverLabel:SetText("")
		hoverLabel:Hide()
		wheel.hoverLabel = hoverLabel

		for i = 1, slotCount do
			local btn = CreateFrame("Button", frameName .. "Slot" .. i, wheel, "SecureActionButtonTemplate")
			btn:SetSize(PETAL_HIT_SIZE, PETAL_HIT_SIZE)
			btn:SetFrameLevel(wheel:GetFrameLevel() + 2)
			btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			btn:SetAttribute("useOnKeyDown", false)
			btn:SetAttribute("checkselfcast", false)
			btn:SetAttribute("checkfocuscast", false)
			btn:Hide()
			wheel:WrapScript(btn, "OnClick", PETAL_PRE, PETAL_POST)

			local holder = CreateFrame("Frame", nil, artwork)
			holder:SetSize(ICON_BASE, ICON_BASE)
			holder:SetPoint("CENTER", artwork, "CENTER", 0, 0)
			if holder.EnableMouse then holder:EnableMouse(false) end
			holder:Hide()

			local visual = CreateFrame("Button", nil, holder)
			visual:SetSize(ICON_BASE, ICON_BASE)
			visual:SetPoint("CENTER", holder, "CENTER", 0, 0)
			if visual.EnableMouse then visual:EnableMouse(false) end
			if visual.SetNormalTexture then
				pcall(visual.SetNormalTexture, visual, "Interface\\Buttons\\UI-Quickslot2")
				local nt = visual.GetNormalTexture and visual:GetNormalTexture()
				if nt and nt.SetAlpha then nt:SetAlpha(0) end
			end

			local border = visual:CreateTexture(nil, "BACKGROUND")
			border:SetPoint("TOPLEFT", -1, 1)
			border:SetPoint("BOTTOMRIGHT", 1, -1)
			border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.55)

			local icon = visual:CreateTexture(nil, "ARTWORK")
			icon:SetAllPoints()
			icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

			local cooldown = CreateFrame("Cooldown", nil, visual, "CooldownFrameTemplate")
			cooldown:SetAllPoints(visual)
			cooldown:SetDrawEdge(true)
			cooldown:SetDrawBling(false)
			cooldown:SetHideCountdownNumbers(false)
			cooldown:SetSwipeColor(0, 0, 0, 0.65)
			cooldown:Hide()

			local slot = {
				index = i,
				button = btn,
				holder = holder,
				visual = visual,
				border = border,
				icon = icon,
				cooldown = cooldown,
				visualScale = 1.0,
				desiredScale = 1.0,
				active = false,
				spell = nil,
				spellKey = nil,
				incompatibleReason = nil,
				outOfRange = false,
				onCooldown = false,
			}

			btn:SetScript("OnEnter", function()
				if not slot.active then return end
				if slot.incompatibleReason then
					slot.desiredScale = 1.0
					if wheel.hoverLabel and slot.spell then
						wheel.hoverLabel:SetText(SafeSpellName(slot.spell) .. " (" .. slot.incompatibleReason .. ")")
						wheel.hoverLabel:SetTextColor(0.90, 0.45, 0.45, 1)
						wheel.hoverLabel:Show()
					end
					return
				end
				slot.desiredScale = SCALE_HOVER
				if slot.holder.SetFrameLevel and wheel.artwork.GetFrameLevel then
					slot.holder:SetFrameLevel(wheel.artwork:GetFrameLevel() + 4)
				end
				if slot.border and not wheel.masqueEnabled then
					slot.border:SetColorTexture(rimColor[1], rimColor[2], rimColor[3], 0.95)
				end
				if wheel.hoverLabel and slot.spell then
					if slot.outOfRange then
						wheel.hoverLabel:SetText(SafeSpellName(slot.spell) .. " (Out of range)")
						wheel.hoverLabel:SetTextColor(1.0, 0.35, 0.32, 1)
					else
						wheel.hoverLabel:SetText(SafeSpellName(slot.spell))
						wheel.hoverLabel:SetTextColor(1, 0.96, 0.85, 1)
					end
					wheel.hoverLabel:Show()
				end
				wheel.animating = true
			end)

			btn:SetScript("OnLeave", function()
				slot.desiredScale = 1.0
				if slot.holder.SetFrameLevel and wheel.artwork.GetFrameLevel then
					slot.holder:SetFrameLevel(wheel.artwork:GetFrameLevel())
				end
				if slot.border and not wheel.masqueEnabled then
					slot.border:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.55)
				end
				if wheel.hoverLabel then
					wheel.hoverLabel:SetText("")
					wheel.hoverLabel:Hide()
				end
				wheel.animating = true
			end)

			wheel.slots[i] = slot
		end

		wheel.visualElapsed = 0
		wheel:SetScript("OnShow", function(w)
			ResetWheelIcons(w)
			self:RefreshPortrait(w)
			self:UpdateWheelVisuals(w)
		end)
		wheel:SetScript("OnHide", function(w)
			ResetWheelIcons(w)
		end)
		wheel:SetScript("OnUpdate", function(w, elapsed)
			AnimateWheelIcons(w, elapsed)
			w.visualElapsed = (w.visualElapsed or 0) + (elapsed or 0)
			if w.visualElapsed >= 0.10 then
				w.visualElapsed = 0
				self:UpdateWheelVisuals(w)
				if not InCombatLockdown() and not SafeUnitExists(self:GetUnitMode()) then
					w:Hide()
				end
			end
		end)

		return wheel
	end

	function mod:BuildWheels()
		if self.built then return true end
		if InCombatLockdown and InCombatLockdown() then
			self.pendingInit = true
			return false
		end

		local hostileWheel = self:CreateWheel(hostileFrameName, "hostile", hostileRim, maxHostileSlots)
		local friendlyWheel = self:CreateWheel(friendlyFrameName, "friendly", friendlyRim, maxFriendlySlots)
		local okC, controller = pcall(CreateFrame, "Frame", controllerName, UIParent, "SecureHandlerStateTemplate")
		local okT, trigger = pcall(CreateFrame, "Button", triggerName, UIParent, "SecureActionButtonTemplate")

		if (maxHostileSlots > 0 and not hostileWheel)
			or (maxFriendlySlots > 0 and not friendlyWheel)
			or not okC or not controller or not okT or not trigger then
			return false
		end

		if hostileWheel then controller:SetFrameRef("hostile", hostileWheel) end
		if friendlyWheel then controller:SetFrameRef("friendly", friendlyWheel) end

		trigger:SetSize(0, 0)
		trigger:RegisterForClicks("AnyUp")
		trigger:SetAttribute("useOnKeyDown", false)
		controller:WrapScript(trigger, "OnClick", TRIGGER_PRE, TRIGGER_POST)

		self.hostileWheel = hostileWheel
		self.friendlyWheel = friendlyWheel
		self.controller = controller
		self.trigger = trigger
		self.built = true
		self.pendingInit = false

		pcall(self.InitMasque, self)
		self:RebuildLayout()
		return true
	end

	function mod:IsMasqueEnabled()
		local group = self.masqueGroup
		if not group then return false end
		if type(group.db) == "table" and group.db.Disabled then
			return false
		end
		return true
	end

	function mod:SyncMasqueBorders()
		local active = self:IsMasqueEnabled()
		for _, wheel in ipairs({ self.hostileWheel, self.friendlyWheel }) do
			if wheel and wheel.slots then
				wheel.masqueEnabled = active
				for _, slot in ipairs(wheel.slots) do
					if slot.border then
						slot.border:SetAlpha(active and 0 or 1)
					end
					if slot.visual and slot.visual.GetNormalTexture then
						local nt = slot.visual:GetNormalTexture()
						if nt and nt.SetAlpha then
							nt:SetAlpha(active and 1 or 0)
						end
					end
				end
			end
		end
	end

	function mod:InitMasque()
		if self.masqueInitialized then return end
		local MSQ = ns.PulseUI and ns.PulseUI.GetMasque and ns.PulseUI.GetMasque()
		if not MSQ then return end

		local okG, group = pcall(MSQ.Group, MSQ, addonTitle, masqueGroupName)
		if not okG or not group or type(group.AddButton) ~= "function" then return end

		self.msq = MSQ
		self.masqueGroup = group
		self.masqueInitialized = true

		for _, wheel in ipairs({ self.hostileWheel, self.friendlyWheel }) do
			if wheel and wheel.slots then
				for _, slot in ipairs(wheel.slots) do
					if slot.visual.SetNormalTexture then
						pcall(slot.visual.SetNormalTexture, slot.visual, "Interface\\Buttons\\UI-Quickslot2")
					end
					pcall(group.AddButton, group, slot.visual, {
						Icon = slot.icon,
						Cooldown = slot.cooldown,
					})
				end
			end
		end

		if type(group.RegisterCallback) == "function" then
			pcall(group.RegisterCallback, group, function()
				self:SyncMasqueBorders()
			end)
		end

		self:SyncMasqueBorders()
	end

	function mod:ApplyWheelLayout(wheel, kind, clearMacro)
		if not wheel then return 0 end
		local active = self:ResolveActiveSpells(kind)
		local slotCap = #wheel.slots
		local count = math.min(#active, slotCap)

		if wheel.closeBtn then
			wheel.closeBtn:SetAttribute("type", clearMacro and "macro" or nil)
			wheel.closeBtn:SetAttribute("type2", clearMacro and "macro" or nil)
			wheel.closeBtn:SetAttribute("*type2", clearMacro and "macro" or nil)
			wheel.closeBtn:SetAttribute("macrotext", clearMacro)
			wheel.closeBtn:SetAttribute("macrotext2", clearMacro)
			wheel.closeBtn:SetAttribute("*macrotext2", clearMacro)
		end
		if wheel.centerBtn then
			wheel.centerBtn:SetAttribute("type", clearMacro and "macro" or nil)
			wheel.centerBtn:SetAttribute("type1", clearMacro and "macro" or nil)
			wheel.centerBtn:SetAttribute("*type1", clearMacro and "macro" or nil)
			wheel.centerBtn:SetAttribute("type2", clearMacro and "macro" or nil)
			wheel.centerBtn:SetAttribute("*type2", clearMacro and "macro" or nil)
			wheel.centerBtn:SetAttribute("macrotext", clearMacro)
			wheel.centerBtn:SetAttribute("macrotext1", clearMacro)
			wheel.centerBtn:SetAttribute("*macrotext1", clearMacro)
			wheel.centerBtn:SetAttribute("macrotext2", clearMacro)
			wheel.centerBtn:SetAttribute("*macrotext2", clearMacro)
		end

		for i = 1, slotCap do
			local slot = wheel.slots[i]
			local btn = slot.button
			if i <= count then
				local entry = active[i]
				local angle = math.rad(90 - (i - 1) * (360 / count))
				local x = RADIUS * math.cos(angle)
				local y = RADIUS * math.sin(angle)

				slot.active = true
				slot.spell = entry.spell
				slot.spellKey = entry.key
				slot.incompatibleReason = nil
				slot.outOfRange = false
				slot.onCooldown = false
				slot.visualScale = 1.0
				slot.desiredScale = 1.0
				btn:SetAttribute("oocBlocked", false)

				btn:ClearAllPoints()
				btn:SetPoint("CENTER", wheel, "CENTER", x, y)
				btn:SetAttribute("type1", "macro")
				btn:SetAttribute("*type1", "macro")
				btn:SetAttribute("macrotext1", self:BuildCastMacro(kind, entry.spell))
				btn:SetAttribute("*macrotext1", self:BuildCastMacro(kind, entry.spell))
				btn:SetAttribute("type2", clearMacro and "macro" or nil)
				btn:SetAttribute("*type2", clearMacro and "macro" or nil)
				btn:SetAttribute("macrotext2", clearMacro)
				btn:SetAttribute("*macrotext2", clearMacro)
				btn:Show()

				if slot.holder then
					slot.holder:ClearAllPoints()
					slot.holder:SetPoint("CENTER", wheel.artwork, "CENTER", x, y)
					slot.holder:Show()
				end
				local tex = SafeTexture(entry.spell)
				if slot.icon then
					slot.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
				end
				slot.visual:SetScale(1.0)
				slot.visual:Show()
			else
				slot.active = false
				slot.spell = nil
				slot.spellKey = nil
				slot.incompatibleReason = nil
				slot.outOfRange = false
				slot.onCooldown = false
				btn:SetAttribute("oocBlocked", false)
				btn:SetAttribute("type1", nil)
				btn:SetAttribute("*type1", nil)
				btn:SetAttribute("macrotext1", nil)
				btn:SetAttribute("*macrotext1", nil)
				btn:SetAttribute("type2", nil)
				btn:SetAttribute("*type2", nil)
				btn:SetAttribute("macrotext2", nil)
				btn:SetAttribute("*macrotext2", nil)
				btn:Hide()
				if slot.holder then slot.holder:Hide() end
				slot.visual:Hide()
			end
		end

		local scale = ns.ClampScale(ns.db and tonumber(ns.db[KEY_SCALE]) or 1.0, 0.6, 1.8) or 1.0
		wheel:SetScale(scale)

		return count
	end

	function mod:RebuildLayout()
		if not self.built then return end
		if InCombatLockdown and InCombatLockdown() then
			self.pendingRebuild = true
			return
		end

		self.pendingRebuild = false
		local db = ns.db or {}
		local enabled = (db.enabled ~= false) and (db[KEY_ENABLED] ~= false)
		local mode = self:GetUnitMode()
		local clearMacro = self:BuildClearMacro()
		local clearOnClose = self:ShouldClearFocus()
		local autoClose = self:ShouldAutoClose()

		local hostileCount = self:ApplyWheelLayout(self.hostileWheel, "hostile", clearMacro)
		local friendlyCount = self:ApplyWheelLayout(self.friendlyWheel, "friendly", clearMacro)

		if self.hostileWheel then self.hostileWheel:SetAttribute("autoClose", autoClose) end
		if self.friendlyWheel then self.friendlyWheel:SetAttribute("autoClose", autoClose) end

		if not enabled then
			if self.hostileWheel then self.hostileWheel:Hide() end
			if self.friendlyWheel then self.friendlyWheel:Hide() end
		end

		if self.trigger then
			local trigMacro = self:BuildTriggerMacro()
			self.trigger:SetAttribute("type", "macro")
			self.trigger:SetAttribute("macrotext", trigMacro)
			self.trigger:SetAttribute("type1", "macro")
			self.trigger:SetAttribute("*type1", "macro")
			self.trigger:SetAttribute("macrotext1", trigMacro)
			self.trigger:SetAttribute("*macrotext1", trigMacro)
			self.trigger:SetAttribute("type-clear", clearMacro and "macro" or "")
			self.trigger:SetAttribute("*type-clear", clearMacro and "macro" or "")
			self.trigger:SetAttribute("macrotext-clear", clearMacro)
			self.trigger:SetAttribute("*macrotext-clear", clearMacro)
		end

		if self.controller then
			self.controller:SetAttribute("enabled", enabled)
			self.controller:SetAttribute("unitMode", mode)
			self.controller:SetAttribute("clearOnClose", clearOnClose)
			self.controller:SetAttribute("hasHostileSlots", hostileCount > 0)
			self.controller:SetAttribute("hasFriendlySlots", friendlyCount > 0)
		end

		self:SyncUnitFrameBindings()
	end

	function mod:RefreshConfig()
		if not IsAddonAllowed() then return end
		if not self.built then
			self:BuildWheels()
			return
		end
		self:RebuildLayout()
	end

	function mod:GetBoundKeyLabel()
		if not GetBindingKey then return nil end
		local ok, key1, key2 = pcall(GetBindingKey, "CLICK " .. triggerName .. ":LeftButton")
		if ok and ns.IsReadable(key1) and type(key1) == "string" and key1 ~= "" then
			if ns.IsReadable(key2) and type(key2) == "string" and key2 ~= "" then
				return key1 .. ", " .. key2
			end
			return key1
		end
		return nil
	end

	function mod:PrintStatus()
		local db = ns.db or {}
		local enabled = (db.enabled ~= false) and (db[KEY_ENABLED] ~= false)
		local key = self:GetBoundKeyLabel() or ("Unbound (set under Options > Keybindings > " .. addonTitle .. ")")
		local hostile = self:ResolveActiveSpells("hostile")
		local friendly = self:ResolveActiveSpells("friendly")
		ns:Print(string.format("CCWheel: %s | key=%s | mode=%s | clearFocus=%s | autoClose=%s | scale=%.2f | hostile=%d | friendly=%d",
			enabled and "on" or "off",
			key,
			self:GetUnitMode(),
			tostring(self:ShouldClearFocus()),
			tostring(self:ShouldAutoClose()),
			tonumber(db[KEY_SCALE]) or 1.0,
			#hostile,
			#friendly))
	end

	function mod:HandleSlash(rest)
		if not ns.db then return end
		local msg = strtrim and strtrim(rest or "") or (rest or "")
		local sub, arg = msg:match("^(%S*)%s*(.-)$")
		sub = (sub or ""):lower()
		arg = (arg or ""):lower()

		local function Notify(k, v)
			if type(ns.NotifySetting) == "function" then
				ns:NotifySetting(k, v)
			else
				self:RefreshConfig()
			end
		end

		if sub == "" or sub == "status" then
			self:PrintStatus()
			return
		elseif sub == "on" then
			ns.db[KEY_ENABLED] = true
			Notify(KEY_ENABLED, true)
			ns:Print("CCWheel: on")
			return
		elseif sub == "off" then
			ns.db[KEY_ENABLED] = false
			Notify(KEY_ENABLED, false)
			ns:Print("CCWheel: off")
			return
		elseif sub == "mode" then
			if arg == "focus" or arg == "target" then
				ns.db[KEY_MODE] = arg
				Notify(KEY_MODE, arg)
				ns:Print("CCWheel mode:", arg)
			else
				ns:Print("usage: " .. slashPrefix .. " mode focus | target")
			end
			return
		elseif sub == "clearfocus" then
			ns.db[KEY_CLEAR] = not (ns.db[KEY_CLEAR] ~= false)
			Notify(KEY_CLEAR, ns.db[KEY_CLEAR])
			ns:Print("CCWheel clear focus:", ns.db[KEY_CLEAR] and "on" or "off")
			return
		elseif sub == "autoclose" then
			ns.db[KEY_AUTOCLOSE] = not (ns.db[KEY_AUTOCLOSE] ~= false)
			Notify(KEY_AUTOCLOSE, ns.db[KEY_AUTOCLOSE])
			ns:Print("CCWheel auto-close on click:", ns.db[KEY_AUTOCLOSE] and "on" or "off")
			return
		elseif sub == "scale" then
			local val = ns.ClampScale(tonumber(arg), 0.6, 1.8)
			if not val then
				ns:Print("usage: " .. slashPrefix .. " scale 0.6 - 1.8")
				return
			end
			ns.db[KEY_SCALE] = val
			Notify(KEY_SCALE, val)
			ns:Print("CCWheel scale set to", val)
			return
		elseif sub == "bind" then
			if InCombatLockdown and InCombatLockdown() then
				ns:Print("cannot change keybinds in combat")
				return
			end
			local key = (arg or ""):upper()
			if key == "" then
				ns:Print("usage: " .. slashPrefix .. " bind <KEY>  (e.g. BUTTON3, BUTTON4, ALT-Q)")
				return
			end
			if type(SetBinding) == "function" then
				local ok, bound = pcall(SetBinding, key, "CLICK " .. triggerName .. ":LeftButton")
				if ok and bound then
					if type(SaveBindings) == "function" and type(GetCurrentBindingSet) == "function" then
						local okS, setID = pcall(GetCurrentBindingSet)
						if okS and setID then pcall(SaveBindings, setID) end
					end
					self:SyncUnitFrameBindings()
					ns:Print("CCWheel bound to:", key)
				else
					ns:Print("failed to bind key:", key)
				end
			else
				ns:Print("SetBinding unavailable")
			end
			return
		elseif sub == "unbind" then
			if InCombatLockdown and InCombatLockdown() then
				ns:Print("cannot change keybinds in combat")
				return
			end
			if type(GetBindingKey) == "function" and type(SetBinding) == "function" then
				local keys = { GetBindingKey("CLICK " .. triggerName .. ":LeftButton") }
				local cleared = 0
				for _, k in ipairs(keys) do
					if type(k) == "string" and k ~= "" then
						local ok = pcall(SetBinding, k)
						if ok then cleared = cleared + 1 end
					end
				end
				if cleared > 0 and type(SaveBindings) == "function" and type(GetCurrentBindingSet) == "function" then
					local okS, setID = pcall(GetCurrentBindingSet)
					if okS and setID then pcall(SaveBindings, setID) end
				end
				self:SyncUnitFrameBindings()
				ns:Print(cleared > 0 and "CCWheel keybinds cleared." or "CCWheel was not bound.")
			end
			return
		end

		ns:Print("usage: " .. slashPrefix .. " [status | on | off | mode focus|target | clearfocus | autoclose | scale 0.6-1.8 | bind <key> | unbind]")
	end

	function mod:RegisterSettings(category, layout, settingsMap)
		local PUI = ns.PulseUI
		if not PUI or not category then return end

		local function Refresh()
			self:RefreshConfig()
		end

		PUI.AddSectionHeader(layout, "General")

		PUI.AddCheckbox(category, settingsMap, framePrefix .. "_Enabled", KEY_ENABLED,
			"Enable CC & Support Wheel",
			"Open a radial wheel at cursor when pressing your keybind while hovering a unit.",
			Refresh)

		PUI.AddDropdown(category, settingsMap, framePrefix .. "_Mode", KEY_MODE,
			"Target locking mode",
			"Choose how the wheel holds the hovered unit when you move the cursor onto a spell.",
			function()
				local container = Settings.CreateControlTextContainer()
				container:Add("focus", "Focus (keep current target)", "Lock the hovered unit onto Focus so your current target stays untouched.")
				container:Add("target", "Target (switch to hovered unit)", "Switch your target to the hovered unit instead of using Focus.")
				return container:GetData()
			end,
			Refresh)

		PUI.AddCheckbox(category, settingsMap, framePrefix .. "_ClearFocus", KEY_CLEAR,
			"Clear focus after cast / cancel",
			"Automatically run /clearfocus after casting a wheel spell or canceling the wheel in Focus mode.",
			Refresh)

		PUI.AddCheckbox(category, settingsMap, framePrefix .. "_AutoClose", KEY_AUTOCLOSE,
			"Auto-close on click (in combat)",
			"Close the wheel immediately after clicking a spell in combat. Turn off to keep the wheel open when out of range or to chain spells (close with Right-Click, Center, or keybind).",
			Refresh)

		PUI.AddSlider(category, settingsMap, framePrefix .. "_Scale", KEY_SCALE,
			"Wheel scale", 0.6, 1.8, 0.05,
			"Scale of the radial wheel.",
			Refresh)

		if PUI.AddActionButton then
			local bindHint = "Options -> Keybindings -> " .. addonTitle .. " -> " .. (cfg.bindingLabel or triggerName)
			PUI.AddActionButton(layout, "Keybinding", "Show Bound Key", function()
				local key = self:GetBoundKeyLabel()
				ns:Print("CCWheel keybind:", key or "Unbound", "| Set it in", bindHint)
			end, "Bind a key or mouse button under " .. bindHint .. ".")
		end

		if #hostileDefs > 0 then
			PUI.AddSectionHeader(layout, "Hostile CC Wheel (Enemies)")
			for _, def in ipairs(hostileDefs) do
				if def.dbKey then
					PUI.AddCheckbox(category, settingsMap, framePrefix .. "_" .. def.dbKey, def.dbKey,
						def.label or def.spellKey, def.tooltip or "", Refresh)
				end
			end
		end

		if #friendlyDefs > 0 then
			PUI.AddSectionHeader(layout, "Friendly Support Wheel (Allies)")
			for _, def in ipairs(friendlyDefs) do
				if def.dbKey then
					PUI.AddCheckbox(category, settingsMap, framePrefix .. "_" .. def.dbKey, def.dbKey,
						def.label or def.spellKey, def.tooltip or "", Refresh)
				end
			end
		end
	end

	function mod:OnLogin()
		if not IsAddonAllowed() then return end

		self:BuildWheels()

		if not self.unitFrameHooked and type(hooksecurefunc) == "function" and type(_G.CompactUnitFrame_SetUpFrame) == "function" then
			self.unitFrameHooked = true
			hooksecurefunc("CompactUnitFrame_SetUpFrame", function(frame)
				if not IsEligibleUnitFrame(frame) then return end
				trackedUnitFrames[frame] = true
				if self.built then
					if InCombatLockdown and InCombatLockdown() then
						self.pendingFrameSync = true
					else
						self:SyncSingleUnitFrame(frame)
					end
				end
			end)
		end

		ns:On("PLAYER_REGEN_ENABLED", function()
			if self.pendingInit then
				self:BuildWheels()
			elseif self.pendingRebuild then
				self:RebuildLayout()
			elseif self.pendingFrameSync then
				self:SyncUnitFrameBindings()
			end
		end)

		ns:On("UPDATE_BINDINGS", function()
			self:SyncUnitFrameBindings()
		end)
		ns:On("GROUP_ROSTER_UPDATE", function()
			self:SyncUnitFrameBindings()
		end)

		local function OnSpellBookChanged()
			self:RefreshConfig()
		end
		ns:On("SPELLS_CHANGED", OnSpellBookChanged)
		ns:On("LEARNED_SPELL_IN_SKILL_LINE", OnSpellBookChanged)
		ns:On("TRAIT_CONFIG_UPDATED", OnSpellBookChanged)
		ns:On("PLAYER_ENTERING_WORLD", OnSpellBookChanged)

		local function OnUnitChanged()
			if self.hostileWheel and self.hostileWheel:IsShown() then
				self:RefreshPortrait(self.hostileWheel)
				self:UpdateWheelVisuals(self.hostileWheel)
			end
			if self.friendlyWheel and self.friendlyWheel:IsShown() then
				self:RefreshPortrait(self.friendlyWheel)
				self:UpdateWheelVisuals(self.friendlyWheel)
			end
		end
		ns:On("PLAYER_FOCUS_CHANGED", OnUnitChanged)
		ns:On("PLAYER_TARGET_CHANGED", OnUnitChanged)

		ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
			if unit ~= "player" or self:ShouldAutoClose() then return end
			if InCombatLockdown and InCombatLockdown() then return end
			local castName = ns.GetSpellNameByID and ns.GetSpellNameByID(spellID)
			if not castName then return end
			for _, w in ipairs({ self.hostileWheel, self.friendlyWheel }) do
				if w and w:IsShown() and w.slots then
					for _, slot in ipairs(w.slots) do
						if slot.active and slot.spell == castName then
							w:Hide()
							if self:ShouldClearFocus() and type(ClearFocus) == "function" then
								pcall(ClearFocus)
							end
							return
						end
					end
				end
			end
		end)
	end

	return mod
end
