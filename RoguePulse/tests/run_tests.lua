-- Offline unit & integration test suite for RoguePulse (WoW: Forever 16001)
-- Not listed in RoguePulse.toc, so WoW never loads this file.

local passed = 0
local failed = 0

local function Assert(cond, msg)
	if not cond then
		error("ASSERTION FAILED: " .. tostring(msg), 2)
	end
end

local function AssertEq(actual, expected, msg)
	if actual ~= expected then
		error(string.format("ASSERTION FAILED: %s (expected=%s, actual=%s)",
			tostring(msg), tostring(expected), tostring(actual)), 2)
	end
end

-------------------------------------------------------------------------------
-- Mock WoW: Forever (Mainline 12.x / Camelot 16001) runtime
-------------------------------------------------------------------------------
local function CreateEnv(opts)
	opts = opts or {}
	local now = opts.now or 1000.0
	local inCombat = opts.inCombat or false
	local playerClass = opts.playerClass or "ROGUE"
	local comboPoints = opts.comboPoints or 0
	local comboPointsSecret = opts.comboPointsSecret or false
	local energy = opts.energy or 100
	local maxEnergy = opts.maxEnergy or 100
	local energySecret = opts.energySecret or false
	local stealthed = opts.stealthed or false
	local mounted = opts.mounted or false
	local mhItemID = opts.mhItemID or 19019
	local ohItemID = opts.ohItemID or 19019
	local mhIsDagger = opts.mhIsDagger == true
	local mhEnchant = opts.mhEnchant -- { has = bool, expMs = number, charges = number }
	local ohEnchant = opts.ohEnchant
	local bagItems = opts.bagItems or {}
	local targetExists = opts.targetExists ~= false
	local targetHostile = opts.targetHostile ~= false
	local targetDead = opts.targetDead or false
	local targetType = opts.targetType or "Humanoid"
	local targetClassification = opts.targetClassification or "normal"
	local targetClass = opts.targetClass
	local targetIsPlayer = opts.targetIsPlayer == true
	local targetName = opts.targetName or "Test Mob"
	local swingInRange = opts.swingInRange
	if swingInRange == nil then swingInRange = true end
	local inGroup = opts.inGroup or false
	local inRaid = opts.inRaid or false
	local inBG = opts.inBG or false
	local threatSituation = opts.threatSituation
	local lossOfControl = opts.lossOfControl or {}
	local creatureTypeSecret = opts.creatureTypeSecret or false

	local knownSpells = opts.knownSpells or {
		["Sinister Strike"] = 1752,
		["Hemorrhage"] = 16511,
		["Shank"] = 1310801,
		["Slice and Dice"] = 5171,
		["Eviscerate"] = 2098,
		["Rupture"] = 1943,
		["Garrote"] = 703,
		["Cheap Shot"] = 1833,
		["Kidney Shot"] = 408,
		["Kick"] = 1766,
		["Stealth"] = 1784,
	}
	local usableSpells = opts.usableSpells
	if not usableSpells then
		usableSpells = {}
		for k in pairs(knownSpells) do usableSpells[k] = true end
	end
	local inRangeSpells = opts.inRangeSpells or {
		["Sinister Strike"] = true,
		["Hemorrhage"] = true,
		["Shank"] = true,
		["Ghostly Strike"] = true,
		["Backstab"] = true,
		["Ambush"] = true,
		["Garrote"] = true,
		["Cheap Shot"] = true,
		["Kidney Shot"] = true,
		["Eviscerate"] = true,
		["Rupture"] = true,
		["Death Mark"] = true,
		["Kick"] = true,
		["Gouge"] = true,
		["Blind"] = true,
		["Expose Armor"] = true,
		["Feint"] = true,
		["Throw"] = true,
		["Deadly Throw"] = true,
	}
	local actionSlots = opts.actionSlots or {}
	local bindings = opts.bindings or {}
	local nameplates = opts.nameplates or {}

	local function MakeSecret(v)
		return setmetatable({ __secret = true, val = v }, {
			__tostring = function() error("secret value converted to string") end,
		})
	end

	local function IsSecretValue(v)
		return type(v) == "table" and rawget(v, "__secret") == true
	end

	local spellById = {}
	for name, id in pairs(knownSpells) do
		spellById[id] = name
	end
	local defaultSpellIds = {
		["Sinister Strike"] = 1752,
		["Hemorrhage"] = 16511,
		["Shank"] = 1310801,
		["Backstab"] = 53,
		["Ambush"] = 8676,
		["Garrote"] = 703,
		["Cheap Shot"] = 1833,
		["Ghostly Strike"] = 14278,
		["Slice and Dice"] = 5171,
		["Rupture"] = 1943,
		["Eviscerate"] = 2098,
		["Death Mark"] = 1310802,
		["Expose Armor"] = 8647,
		["Kidney Shot"] = 408,
		["Gouge"] = 1776,
		["Kick"] = 1766,
		["Blind"] = 2094,
		["Sap"] = 6770,
		["Stealth"] = 1784,
		["Vanish"] = 1856,
		["Evasion"] = 5277,
		["Sprint"] = 2983,
		["Feint"] = 1966,
		["Cold Blood"] = 14177,
		["Preparation"] = 14185,
		["Premeditation"] = 14183,
		["Blade Flurry"] = 13877,
		["Adrenaline Rush"] = 13750,
		["Throw"] = 2764,
		["Deadly Throw"] = 26679,
		["Boot Knife"] = 1310803,
		["Blood Fury"] = 20572,
		["Berserking"] = 26297,
		["Will of the Forsaken"] = 7744,
		["Escape Artist"] = 20589,
		["Every Man for Himself"] = 59752,
		["Blink"] = 1953,
		["Flash Heal"] = 2061,
	}
	for nm, id in pairs(defaultSpellIds) do
		if not spellById[id] then spellById[id] = nm end
	end

	local registeredFrames = {}
	local timers = {}
	local playedSounds = {}

	local function MakeRegion()
		local r = { _shown = true, _alpha = 1, _text = "", _points = {} }
		function r:SetPoint(...) self._points[1] = { ... } end
		function r:ClearAllPoints() self._points = {} end
		function r:GetPoint(i)
			local p = self._points[i or 1]
			if not p then return nil end
			return p[1], p[2], p[3], p[4], p[5]
		end
		function r:SetAllPoints() end
		function r:SetSize(w, h) self._w, self._h = w, h end
		function r:GetSize() return self._w or 0, self._h or 0 end
		function r:SetWidth(w) self._w = w end
		function r:SetHeight(h) self._h = h end
		function r:GetWidth() return self._w or 0 end
		function r:GetHeight() return self._h or 0 end
		function r:SetColorTexture() end
		function r:SetTexture(t) self._tex = t end
		function r:SetTexCoord() end
		function r:SetRotation() end
		function r:SetBlendMode() end
		function r:SetVertexColor(vr, vg, vb, va) self._vc = { vr, vg, vb, va } end
		function r:SetDesaturated() end
		function r:SetAlpha(a) self._alpha = a end
		function r:GetAlpha() return self._alpha end
		function r:Show() self._shown = true end
		function r:Hide() self._shown = false end
		function r:SetShown(v) self._shown = v and true or false end
		function r:IsShown() return self._shown end
		function r:SetText(t) self._text = t end
		function r:GetText() return self._text end
		function r:SetTextColor() end
		function r:SetJustifyH() end
		function r:SetWordWrap() end
		function r:SetShadowOffset() end
		function r:SetShadowColor() end
		return r
	end

	local function MakeFrame(frameType)
		local f = MakeRegion()
		f._events = {}
		f._scripts = {}
		f._children = {}
		f._level = 1
		f._scale = 1
		function f:RegisterEvent(ev) self._events[ev] = true end
		function f:UnregisterEvent(ev) self._events[ev] = nil end
		function f:UnregisterAllEvents() self._events = {} end
		function f:SetScript(name, fn) self._scripts[name] = fn end
		function f:GetScript(name) return self._scripts[name] end
		function f:CreateTexture() return MakeRegion() end
		function f:CreateFontString() return MakeRegion() end
		function f:SetBackdrop() end
		function f:SetBackdropColor() end
		function f:SetBackdropBorderColor() end
		function f:SetMovable() end
		function f:EnableMouse() end
		function f:RegisterForDrag() end
		function f:SetClampedToScreen() end
		function f:SetClipsChildren() end
		function f:StartMoving() end
		function f:StopMovingOrSizing() end
		function f:SetScale(s) self._scale = s end
		function f:GetScale() return self._scale end
		function f:GetFrameLevel() return self._level end
		function f:SetFrameLevel(l) self._level = l end
		function f:SetStatusBarTexture() end
		function f:SetStatusBarColor() end
		function f:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi end
		function f:SetValue(v) self._val = v end
		function f:SetDrawEdge() end
		function f:SetDrawBling() end
		function f:SetHideCountdownNumbers() end
		function f:SetSwipeColor() end
		function f:SetReverse() end
		function f:SetCooldown(start, dur) self._cdStart, self._cdDur = start, dur end
		function f:SetCooldownFromDurationObject(durObj, clearIfZero)
			self._cdDurObj, self._clearIfZero = durObj, clearIfZero
		end
		function f:Clear() self._cdStart, self._cdDur, self._cdDurObj = nil, nil, nil end
		function f:IsForbidden() return false end
		function f:RegisterForClicks() end
		function f:HookScript(name, fn) self._scripts["hook_" .. name] = fn end
		function f:SetAttribute(k, v) self._attrs = self._attrs or {}; self._attrs[k] = v end
		function f:GetAttribute(k) return self._attrs and self._attrs[k] end
		function f:SetParent(p) self._parent = p end
		function f:GetParent() return self._parent end
		function f:GetFrameStrata() return self._strata or "MEDIUM" end
		function f:SetFrameStrata(s) self._strata = s end
		function f:GetChildren() return table.unpack(self._children) end
		registeredFrames[#registeredFrames + 1] = f
		return f
	end

	local env = {
		WOW_PROJECT_ID = 18,
		WOW_PROJECT_CAMELOT = 18,
		Enum = {
			PlayerSwingType = { MainHand = 0, OffHand = 1 },
			PowerType = { ComboPoints = 4, Energy = 3 },
			ItemClass = { Weapon = 2 },
			ItemWeaponSubclass = { Dagger = 15, Sword1H = 7 },
		},
		SOUNDKIT = {
			IG_MAINMENU_OPTION_CHECKBOX_ON = 856,
			RAID_WARNING = 8959,
			READY_CHECK = 8960,
			UI_BNET_TOAST = 18019,
		},
		SlashCmdList = {},
		UIParent = MakeFrame("Frame"),
		GameTooltip = MakeFrame("GameTooltip"),
		RoguePulseDB = opts.savedDB,
		BuffIconCooldownViewer = nil,
		BuffBarCooldownViewer = nil,
		EssentialCooldownViewer = nil,
		UtilityCooldownViewer = nil,
	}

	function env.GameTooltip:SetOwner() end
	function env.GameTooltip:AddLine() end

	function env.strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	function env.date() return "2026-11-30 01:50:00" end
	function env.GetTime() return now end
	function env.time() return math.floor(now) end
	function env.GetBuildInfo() return "1.60.1", "70938", "Nov 12 2026", 16001 end
	function env.InCombatLockdown() return inCombat end
	function env.IsInInstance()
		if inBG then return true, "pvp" end
		return false, "none"
	end
	function env.IsInGroup() return inGroup or inRaid end
	function env.IsInRaid() return inRaid end
	function env.GetNumGroupMembers() return inGroup and 5 or (inRaid and 20 or 0) end
	function env.issecretvalue(v) return IsSecretValue(v) end
	function env.issecrettable(v) return IsSecretValue(v) end
	function env.CreateFrame(ft, _name, parent, _template)
		local f = MakeFrame(ft)
		f._parent = parent
		if parent and parent._children then
			parent._children[#parent._children + 1] = f
		end
		return f
	end
	function env.PlaySound(kit)
		playedSounds[#playedSounds + 1] = kit
	end

	function env.UnitClass(u)
		if u == "target" and targetClass ~= nil then
			return targetClass, targetClass, 1
		end
		return playerClass, playerClass, 4
	end
	function env.UnitClassBase(u)
		if u == "target" and targetClass ~= nil then
			return targetClass, 1
		end
		return playerClass, 4
	end
	function env.UnitIsPlayer(u)
		if u == "player" then return true end
		if u == "target" then return targetIsPlayer end
		for _, np in ipairs(nameplates) do
			if np.unit == u then return np.isPlayer == true end
		end
		return false
	end
	function env.IsStealthed() return stealthed end
	function env.IsMounted() return mounted end
	function env.GetComboPoints(u, t)
		if comboPointsSecret then return MakeSecret(comboPoints) end
		return comboPoints
	end
	function env.UnitPower(u, pt)
		if pt == 4 then
			if comboPointsSecret then return MakeSecret(comboPoints) end
			return comboPoints
		end
		if energySecret then return MakeSecret(energy) end
		return energy
	end
	function env.UnitPowerMax(u, pt)
		if pt == 4 then
			if comboPointsSecret then return MakeSecret(5) end
			return 5
		end
		if energySecret then return MakeSecret(maxEnergy) end
		return maxEnergy
	end
	function env.GetWeaponEnchantInfo()
		local mh = mhEnchant or {}
		local oh = ohEnchant or {}
		return mh.has == true, mh.expMs or 0, mh.charges or 0, mh.id or 0,
			oh.has == true, oh.expMs or 0, oh.charges or 0, oh.id or 0
	end
	function env.GetInventoryItemID(unit, slot)
		if slot == 16 then return mhItemID end
		if slot == 17 then return ohItemID end
		return nil
	end
	function env.GetInventoryItemCooldown() return 0, 0, 0 end
	function env.UnitThreatSituation(unit, target) return threatSituation end
	function env.UnitGroupRolesAssigned() return "DAMAGER" end

	env.RAID_CLASS_COLORS = {
		WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
		PALADIN = { r = 0.96, g = 0.55, b = 0.73 },
		HUNTER = { r = 0.67, g = 0.83, b = 0.45 },
		ROGUE = { r = 1.00, g = 0.96, b = 0.41 },
		PRIEST = { r = 1.00, g = 1.00, b = 1.00 },
		DEATHKNIGHT = { r = 0.77, g = 0.12, b = 0.23 },
		SHAMAN = { r = 0.00, g = 0.44, b = 0.87 },
		MAGE = { r = 0.25, g = 0.78, b = 0.92 },
		WARLOCK = { r = 0.53, g = 0.53, b = 0.93 },
		DRUID = { r = 1.00, g = 0.49, b = 0.04 },
	}
	env.C_ClassColor = {
		GetClassColor = function(tok)
			if IsSecretValue(tok) then
				local c = env.RAID_CLASS_COLORS[tok.val]
				if not c then return nil end
				local sr, sg, sb = MakeSecret(c.r), MakeSecret(c.g), MakeSecret(c.b)
				return { r = sr, g = sg, b = sb, GetRGB = function(self) return self.r, self.g, self.b end }
			end
			local c = env.RAID_CLASS_COLORS[tok]
			if not c then return nil end
			return { r = c.r, g = c.g, b = c.b, GetRGB = function(self) return self.r, self.g, self.b end }
		end,
	}

	if opts.withUnitFrames then
		local pf = MakeFrame("Button")
		pf._level = 10
		local pfc = MakeFrame("Frame")
		pfc._level = 11
		local pp = pfc:CreateTexture()
		pp:SetSize(60, 60)
		pfc.PlayerPortrait = pp
		pf.PlayerFrameContainer = pfc
		env.PlayerFrame = pf

		local tf = MakeFrame("Button")
		tf._level = 500
		local tfc = MakeFrame("Frame")
		tfc._level = 501
		local tp = tfc:CreateTexture()
		tp:SetSize(58, 58)
		tfc.Portrait = tp
		tf.TargetFrameContainer = tfc
		env.TargetFrame = tf
	end
	if opts.withTooltip then
		env.Enum.TooltipDataType = { Unit = 2 }
		local postCalls = {}
		env.TooltipDataProcessor = {
			AddTooltipPostCall = function(kind, fn)
				postCalls[kind] = postCalls[kind] or {}
				postCalls[kind][#postCalls[kind] + 1] = fn
			end,
		}
		env._tooltipPostCalls = postCalls
		local borderColor = { 1, 1, 1, 1 }
		env.GameTooltip.NineSlice = {
			SetBorderColor = function(_, r, g, b, a)
				borderColor = { r, g, b, a }
			end,
			GetBorderColor = function()
				return table.unpack(borderColor)
			end,
		}
		env._tooltipUnit = nil
		env.GameTooltip.GetUnit = function()
			return env._tooltipUnitName, env._tooltipUnit
		end
	end
	if opts.masqueProvider then
		env.LibStub = function(name)
			if name == "Masque" then return opts.masqueProvider end
			return nil
		end
	end

	env.C_Item = {
		GetItemInfoInstant = function(itemID)
			if itemID == mhItemID and mhIsDagger then
				return itemID, "Weapon", "Daggers", "", nil, 2, 15
			end
			return itemID, "Weapon", "One-Handed Swords", "", nil, 2, 7
		end,
		GetItemCount = function(itemName)
			return bagItems[itemName] or 0
		end,
		IsUsableItem = function() return false end,
		GetItemSpell = function() return nil end,
	}

	env.C_Container = {
		GetContainerNumSlots = function(bag) return 0 end,
		GetContainerItemInfo = function() return nil end,
	}

	env.C_LossOfControl = {
		GetActiveLossOfControlDataCount = function() return #lossOfControl end,
		GetActiveLossOfControlData = function(i) return lossOfControl[i] end,
	}

	function env.UnitLevel() return opts.playerLevel or 60 end
	function env.UnitName(u)
		if u == "player" then return "Valeera" end
		if u == "target" then return targetExists and targetName or nil end
		return u
	end
	function env.UnitGUID(u)
		if u == "player" then return "Player-1" end
		if u == "target" and targetExists then return opts.targetGuid or "Target-1" end
		return nil
	end
	function env.UnitIsDeadOrGhost() return false end
	function env.UnitExists(u)
		if u == "target" then return targetExists end
		return true
	end
	function env.UnitCanAttack(_, u)
		if u == "target" then return targetExists and targetHostile end
		for _, np in ipairs(nameplates) do
			if np.unit == u then return np.hostile ~= false end
		end
		return false
	end
	function env.UnitIsFriend(_, u)
		if u == "target" then return targetExists and not targetHostile end
		return false
	end
	function env.UnitIsUnit(a, b) return a == b end
	function env.UnitIsDead(u)
		if u == "target" then return targetDead end
		for _, np in ipairs(nameplates) do
			if np.unit == u then return np.dead == true end
		end
		return false
	end
	function env.UnitAffectingCombat(u)
		if u == "player" then return inCombat end
		for _, np in ipairs(nameplates) do
			if np.unit == u then return np.inCombat ~= false end
		end
		return false
	end
	env.C_NamePlate = {
		GetNamePlates = function()
			local list = {}
			for _, np in ipairs(nameplates) do
				list[#list + 1] = { namePlateUnitToken = np.unit }
			end
			return list
		end,
	}
	local targetCastName, targetCastNotInt = nil, false
	function env.UnitCreatureType()
		if not targetExists then return nil end
		if creatureTypeSecret then return MakeSecret(targetType) end
		return targetType
	end
	function env.UnitClassification() return targetClassification end
	function env.UnitCastingInfo(u)
		if u == "target" and targetCastName then
			return targetCastName, targetCastName, 0, now * 1000, (now + 2) * 1000, false, "cast1", targetCastNotInt
		end
		for _, np in ipairs(nameplates) do
			if np.unit == u and np.castName then
				return np.castName, np.castName, 0, now * 1000, (now + 2) * 1000, false, "cast1", np.notInterruptible == true
			end
		end
		return nil
	end
	function env.UnitChannelInfo() return nil end
	function env.GetActionInfo(slot)
		local entry = actionSlots[slot]
		if not entry then return nil end
		return entry.type, entry.id
	end
	function env.GetBindingKey(cmd) return bindings[cmd] end
	function env.print() end

	env.C_Spell = {
		GetSpellIDForSpellIdentifier = function(name)
			return knownSpells[name]
		end,
		GetSpellInfo = function(idOrName)
			if type(idOrName) == "number" then
				local nm = spellById[idOrName]
				if nm then return { name = nm, spellID = idOrName } end
				return nil
			elseif type(idOrName) == "string" then
				return { name = idOrName, spellID = knownSpells[idOrName] or 0 }
			end
		end,
		GetSpellTexture = function(name) return name and ("tex:" .. name) or nil end,
		IsSpellUsable = function(name)
			local noEnergy = opts.noEnergySpells and opts.noEnergySpells[name] == true or false
			if noEnergy then return false, true end
			return usableSpells[name] == true, false
		end,
		IsSpellInRange = function(name, unit)
			if unit and unit ~= "target" then
				for _, np in ipairs(nameplates) do
					if np.unit == unit then return np.inRange ~= false end
				end
				return false
			end
			return inRangeSpells[name] == true
		end,
		GetSpellCooldown = function(name)
			if inCombat then
				return { startTime = MakeSecret(0), duration = MakeSecret(0), isEnabled = true }
			end
			return { startTime = 0, duration = 0, isEnabled = true }
		end,
		GetSpellCooldownDuration = function(name)
			if opts.cooldownDurations then
				return opts.cooldownDurations[name]
			end
			return nil
		end,
	}

	env.C_SpellBook = {
		IsSpellKnown = function(id)
			for _, knownId in pairs(knownSpells) do
				if knownId == id then return true end
			end
			return false
		end,
	}

	local playerAuras = opts.playerAuras or {}
	local targetAuras = opts.targetAuras or {}
	env.C_UnitAuras = {
		GetAuraDataByIndex = function(unit, idx, filter)
			if inCombat then error("Auras cannot be accessed when secret") end
			if unit == "player" then return playerAuras[idx] end
			if unit == "target" then return targetAuras[idx] end
			return nil
		end,
		GetPlayerAuraBySpellID = function()
			if inCombat then error("Auras cannot be accessed when secret") end
			return nil
		end,
	}

	env.C_SwingTimer = {
		EnableRangeCheck = function() end,
		IsTargetWithinSwingRange = function() return swingInRange end,
	}

	env.C_Timer = {
		After = function(delay, fn)
			timers[#timers + 1] = { at = now + delay, fn = fn, cancelled = false }
		end,
		NewTicker = function()
			local t = { cancelled = false }
			function t:Cancel() self.cancelled = true end
			return t
		end,
	}

	env.Settings = {
		VarType = { Boolean = "boolean", String = "string", Number = "number" },
		RegisterVerticalLayoutCategory = function(name)
			local cat = { _id = 1, _isCategory = true, GetID = function(self) return self._id end }
			local layout = { AddInitializer = function() end }
			return cat, layout
		end,
		RegisterVerticalLayoutSubcategory = function(parent, name)
			local sub = { _id = 2, _name = name, _isCategory = true, GetID = function(self) return self._id end }
			local layout = { AddInitializer = function() end }
			return sub, layout
		end,
		RegisterAddOnSetting = function(cat, name, var, tbl, varType, label, default)
			assert(type(cat) == "table" and cat._isCategory, "RegisterAddOnSetting requires Settings category")
			assert(type(name) == "string" and type(var) == "string", "RegisterAddOnSetting requires string variable keys")
			local s = { _var = var, _tbl = tbl }
			function s:SetValueChangedCallback(cb) self._cb = cb end
			function s:SetValue(v) self._tbl[self._var] = v end
			return s
		end,
		CreateCheckbox = function(cat, setting, tooltip)
			assert(type(cat) == "table" and cat._isCategory, "CreateCheckbox requires Settings category")
		end,
		CreateDropdown = function(cat, setting, buildOptionsFn, tooltip)
			assert(type(cat) == "table" and cat._isCategory, "CreateDropdown requires Settings category")
			assert(type(buildOptionsFn) == "function", "CreateDropdown requires options builder function")
			buildOptionsFn()
		end,
		CreateControlTextContainer = function()
			return { Add = function() end, GetData = function() return {} end }
		end,
		CreateSliderOptions = function()
			return { SetLabelFormatter = function() end }
		end,
		CreateSlider = function(cat, setting, options, tooltip)
			assert(type(cat) == "table" and cat._isCategory, "CreateSlider requires Settings category")
		end,
		RegisterAddOnCategory = function() end,
		OpenToCategory = function() end,
	}

	setmetatable(env, { __index = _G })
	env._G = env

	local ns = {}
	local files = {
		"Libs/PulseCore.lua",
		"Libs/PulseUI.lua",
		"Core.lua",
		"Keybinds.lua",
		"CombatTracker.lua",
		"PvPEngine.lua",
		"PriorityQueue.lua",
		"Talents.lua",
		"Diag.lua",
		"Trace.lua",
		"UITheme.lua",
		"FX.lua",
		"UI.lua",
		"PortraitRing.lua",
		"Config.lua",
	}

	for _, file in ipairs(files) do
		local chunk, err = loadfile(file, "t", env)
		if chunk then
			chunk("RoguePulse", ns)
		elseif file ~= "Core.lua" and err and (err:find("No such file") or err:find("ENOENT") or err:find("cannot open")) then
			-- Later TDD slices not yet implemented
		else
			error("Failed to load " .. file .. ": " .. tostring(err))
		end
	end

	local ctrl
	ctrl = {
		env = env,
		ns = ns,
		Fire = function(event, ...)
			for _, f in ipairs(registeredFrames) do
				if f._events[event] and f._scripts.OnEvent then
					f._scripts.OnEvent(f, event, ...)
				end
			end
		end,
		Advance = function(dt)
			now = now + dt
			local due = {}
			local keep = {}
			for _, t in ipairs(timers) do
				if not t.cancelled and t.at <= now then
					due[#due + 1] = t
				elseif not t.cancelled then
					keep[#keep + 1] = t
				end
			end
			timers = keep
			for _, t in ipairs(due) do t.fn() end
		end,
		SetCombat = function(v)
			inCombat = v
			ctrl.Fire(v and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
		end,
		SetComboPoints = function(v, isSec) comboPoints = v; if isSec ~= nil then comboPointsSecret = isSec end end,
		SetEnergy = function(v, isSec) energy = v; if isSec ~= nil then energySecret = isSec end end,
		SetStealthed = function(v) stealthed = v end,
		SetMounted = function(v) mounted = v end,
		SetWeaponEnchants = function(mh, oh) mhEnchant = mh; ohEnchant = oh end,
		SetSwingInRange = function(v) swingInRange = v end,
		SetTargetType = function(t) targetType = t end,
		SetTargetExists = function(v) targetExists = v end,
		SetTargetHostile = function(v) targetHostile = v end,
		SetTargetDead = function(v) targetDead = v end,
		SetTargetClass = function(cls, isPlayer) targetClass = cls; targetIsPlayer = isPlayer == true end,
		SetTargetClassification = function(cls) targetClassification = cls end,
		SetTargetCasting = function(name, notInt) targetCastName = name; targetCastNotInt = notInt == true end,
		SetNameplates = function(list) nameplates = list end,
		SetThreatSituation = function(v) threatSituation = v end,
		SetLossOfControl = function(list) lossOfControl = list or {} end,
		SetPlayerAuras = function(list) playerAuras = list end,
		SetTargetAuras = function(list) targetAuras = list end,
		GetPlayedSounds = function() return playedSounds end,
		MakeSecret = MakeSecret,
		MakeFrame = MakeFrame,
	}

	ctrl.Fire("ADDON_LOADED", "RoguePulse")
	ctrl.Fire("PLAYER_LOGIN")
	return ctrl
end

local function Test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
		print("[PASS] " .. name)
	else
		failed = failed + 1
		print("[FAIL] " .. name .. "\n       " .. tostring(err))
	end
end

-------------------------------------------------------------------------------
-- Slice 1: Core.lua
-------------------------------------------------------------------------------

Test("1. Non-Rogue class gating skips initialization", function()
	local c = CreateEnv({ playerClass = "PALADIN" })
	AssertEq(c.ns.IsRogue, false, "IsRogue should be false for Paladin")
	AssertEq(c.ns.db, nil, "db should not be initialized for Paladin")
end)

Test("2. Rogue initializes defaults, slash commands (/rgp), and Addon Compartment", function()
	local c = CreateEnv({ playerClass = "ROGUE" })
	AssertEq(c.ns.IsRogue, true, "IsRogue should be true")
	Assert(c.ns.db ~= nil, "RoguePulseDB should initialize")
	AssertEq(c.ns.db.enabled, true, "enabled defaults to true")
	AssertEq(c.ns.db.visibility, "combat", "visibility defaults to combat")
	AssertEq(c.ns.db.pvpEnabled, true, "pvpEnabled defaults to true")
	AssertEq(c.ns.db.remindPoisons, true, "remindPoisons defaults to true")

	c.ns:HandleSlash("unlock")
	AssertEq(c.ns.db.locked, false, "/rgp unlock unlocks frames")
	c.ns:HandleSlash("visibility always")
	AssertEq(c.ns.db.visibility, "always", "/rgp visibility always sets visibility")
	AssertEq(c.ns.db.showOutOfCombat, true, "showOutOfCombat mirrors visibility=always")
	c.ns:HandleSlash("scale 1.4")
	AssertEq(c.ns.db.scale, 1.4, "/rgp scale sets scale")
	c.ns:HandleSlash("pvp")
	AssertEq(c.ns.db.pvpEnabled, false, "/rgp pvp toggles pvpEnabled")

	AssertEq(type(c.env.RoguePulse_OnCompartmentClick), "function", "Compartment click global exists")
	c.env.RoguePulse_OnCompartmentClick(nil, "LeftButton")
	AssertEq(c.ns.db.enabled, false, "Left-click compartment toggles enabled")
end)

Test("3. /roguepulse debug captures client, spell IDs, poison enchants, and handles secret values safely", function()
	local c = CreateEnv({
		mhEnchant = { has = true, expMs = 900000, charges = 45, id = 2823 },
		ohEnchant = { has = false, expMs = 0, charges = 0, id = 0 },
	})
	c.ns:HandleSlash("debug")
	Assert(type(c.ns.db.debugLog) == "table" and #c.ns.db.debugLog >= 4, "debugLog saved")
	local joined = table.concat(c.ns.db.debugLog, "\n")
	Assert(joined:find("Hemorrhage") ~= nil, "debugLog lists Rogue spell IDs")
	Assert(joined:find("poisons:") ~= nil, "debugLog includes weapon poison enchant probe")
end)

-------------------------------------------------------------------------------
-- Slice 2: CombatTracker.lua
-------------------------------------------------------------------------------

Test("4. Secret-safe Combo Points: readable GetComboPoints vs cast-tracked fallback and Forever target-switch behavior", function()
	local c = CreateEnv({
		knownSpells = {
			["Cheap Shot"] = 1833,
			["Premeditation"] = 14183,
			["Hemorrhage"] = 16511,
			["Shank"] = 1310801,
			["Boot Knife"] = 1310803,
			["Eviscerate"] = 2098,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	Assert(tracker ~= nil, "CombatTracker module exists")

	-- Readable GetComboPoints takes priority
	c.SetComboPoints(4, false)
	AssertEq(tracker:GetComboPoints(), 4, "Uses readable GetComboPoints")
	c.SetComboPoints(0, false)
	AssertEq(tracker:GetComboPoints(), 0, "Resets to 0 when readable GetComboPoints is 0")

	-- When GetComboPoints is secret in combat, tracks via casts
	c.SetCombat(true)
	c.SetComboPoints(0, true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 1833) -- Cheap Shot (+2)
	AssertEq(tracker:GetComboPoints(), 2, "Cheap Shot awards 2 CP")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 14183) -- Premeditation (+2)
	AssertEq(tracker:GetComboPoints(), 4, "Premeditation awards 2 CP -> 4")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c3", 16511) -- Hemorrhage (+1)
	AssertEq(tracker:GetComboPoints(), 5, "Hemorrhage caps at 5 CP")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c4", 2098) -- Eviscerate (spender -> 0)
	AssertEq(tracker:GetComboPoints(), 0, "Eviscerate spends CP to 0")

	-- Shank with Boot Knife (+2) vs target switch retention until builder on new target
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c5", 1310801) -- Shank + Boot Knife (+2)
	AssertEq(tracker:GetComboPoints(), 2, "Shank with Boot Knife awards 2 CP")

	c.env.UnitGUID = function(u)
		if u == "player" then return "Player-1" end
		if u == "target" then return "Target-2" end
	end
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tracker:GetComboPoints(), 2, "Forever keeps CP when switching target before building on new target")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c6", 16511) -- Builder on Target-2 resets old 2 CP, adds 1
	AssertEq(tracker:GetComboPoints(), 1, "First builder on new target starts fresh CP count (1)")
end)

Test("5. Buff & Debuff timers: Slice and Dice, Hemorrhage, Rupture, Garrote (+Ghostly Strike refresh), Death Mark, and OOC aura sync", function()
	local c = CreateEnv({
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Slice and Dice"] = 5171,
			["Rupture"] = 1943,
			["Garrote"] = 703,
			["Ghostly Strike"] = 14278,
			["Death Mark"] = 1310802,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	c.SetCombat(true)
	c.SetComboPoints(5, true)

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 703) -- Garrote (18s)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s2", 16511) -- Hemo (15s)
	Assert(tracker:GetGarroteRemaining() > 17.0, "Garrote timer starts ~18s")
	Assert(tracker:GetHemoRemaining() > 14.0, "Hemo debuff timer starts ~15s")

	-- Garrote (+1 CP) + Hemo (+1 CP) = 2 CP -> SnD = 12s
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s3", 5171) -- SnD (12s)
	local snd = tracker:GetSliceAndDiceRemaining()
	Assert(snd > 11.0 and snd <= 12.1, "SnD 2 CP timer should be ~12s, got " .. tostring(snd))

	-- Build 5 CP for Rupture then Death Mark
	for i = 1, 5 do c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b" .. i, 16511) end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s4", 1943) -- Rupture 5 CP (~16s)
	Assert(tracker:GetRuptureRemaining() > 15.0, "5 CP Rupture timer ~16s")

	c.Advance(10.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s5", 14278) -- Ghostly Strike refreshes Garrote out of stealth
	Assert(tracker:GetGarroteRemaining() > 17.0, "Ghostly Strike refreshes Garrote timer")

	for i = 1, 5 do c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "bm" .. i, 16511) end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s6", 1310802) -- Death Mark (6s)
	AssertEq(tracker:IsDeathMarkActive(), true, "Death Mark active for 6s")
	c.Advance(6.5)
	AssertEq(tracker:IsDeathMarkActive(), false, "Death Mark expires after 6s")

	-- OOC aura sync reads SnD without error and preserves combat safety
	c.SetCombat(false)
	c.SetPlayerAuras({ { name = "Slice and Dice", spellId = 5171, expirationTime = 1045.0 } })
	c.Fire("UNIT_AURA", "player")
	Assert(tracker:GetSliceAndDiceRemaining() > 20.0, "OOC aura sync updates SnD remaining")
end)

Test("6. Proc filtering prevents unrecognized proc IDs from faking CP/timers/facing, and routes GLOW_SHOW", function()
	local c = CreateEnv({
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Shank"] = 1310801,
		},
	})
	local origGetSpellInfo = c.env.C_Spell.GetSpellInfo
	c.env.C_Spell.GetSpellInfo = function(idOrName)
		if idOrName == 1399911 then return { name = "Shank", spellID = 1399911 } end
		return origGetSpellInfo(idOrName)
	end

	local tracker = c.ns:GetModule("CombatTracker")
	local glowedSpell = nil
	tracker:OnGlowShow(function(name) glowedSpell = name end)

	c.SetCombat(true)
	c.SetComboPoints(0, true)
	c.Fire("UI_ERROR_MESSAGE", 1, "Target needs to be in front of you.")
	AssertEq(tracker:IsNotFacing(), true, "Facing error activates")

	-- Triggered proc ID using Shank's name must NOT award CP or clear facing
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p1", 1399911)
	AssertEq(tracker:GetComboPoints(), 0, "Proc ID must not award CP")
	AssertEq(tracker:IsNotFacing(), true, "Proc ID must not clear facing alert")

	c.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 1310801)
	AssertEq(glowedSpell, "Shank", "OnGlowShow notifies listener with spell name")
end)

Test("7. Facing alert sets on UI_ERROR_MESSAGE and clears on cast, swing, target change, or timeout", function()
	local c = CreateEnv()
	local tracker = c.ns:GetModule("CombatTracker")
	c.SetCombat(true)

	c.Fire("UI_ERROR_MESSAGE", 1, "You are facing the wrong way!")
	AssertEq(tracker:IsNotFacing(), true, "Facing error activates alert")
	c.Fire("PLAYER_SWING", 2.0, 0)
	AssertEq(tracker:IsNotFacing(), false, "PLAYER_SWING clears facing alert")

	c.Fire("UI_ERROR_MESSAGE", 1, "Target needs to be in front of you.")
	AssertEq(tracker:IsNotFacing(), true, "Facing error re-activates")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 16511)
	AssertEq(tracker:IsNotFacing(), false, "Player cast clears facing alert")

	c.Fire("UI_ERROR_MESSAGE", 1, "Target needs to be in front of you.")
	c.Advance(3.0)
	AssertEq(tracker:IsNotFacing(), false, "Facing alert times out after 2.5s")
end)

Test("8. OOC Poison detection (MH/OH missing or expiring, PvE vs PvP preset, bag inventory check, slot 16/17)", function()
	local c = CreateEnv({
		playerLevel = 60,
		inBG = false,
		mhEnchant = { has = false, expMs = 0, charges = 0 },
		ohEnchant = { has = true, expMs = 120000, charges = 5 }, -- <5 min & <10 charges -> expiring!
		bagItems = {
			["Instant Poison VI"] = 2,
			["Deadly Poison V"] = 2,
			["Wound Poison IV"] = 1,
			["Crippling Poison II"] = 1,
		},
	})
	-- Mock GetItemCount matching base poison prefix
	local origGetCount = c.env.C_Item.GetItemCount
	c.env.C_Item.GetItemCount = function(name)
		if name == "Instant Poison" then return 2 end
		if name == "Deadly Poison" then return 2 end
		if name == "Wound Poison" then return 1 end
		if name == "Crippling Poison" then return 1 end
		return origGetCount(name)
	end

	local tracker = c.ns:GetModule("CombatTracker")
	local item, slot, label = tracker:GetMissingPoison()
	AssertEq(item, "Instant Poison", "Missing MH poison suggests Instant Poison (PvE)")
	AssertEq(slot, 16, "MH slot is 16")
	AssertEq(label, "MH Poison", "Label identifies MH")

	-- Apply MH poison -> now OH expires (<5 min / <10 charges) -> suggests Deadly Poison on slot 17
	c.SetWeaponEnchants(
		{ has = true, expMs = 1800000, charges = 90 },
		{ has = true, expMs = 120000, charges = 5 }
	)
	item, slot, label = tracker:GetMissingPoison()
	AssertEq(item, "Deadly Poison", "Expiring OH poison suggests Deadly Poison (PvE)")
	AssertEq(slot, 17, "OH slot is 17")

	-- Switch to PvP target -> preset switches to Wound + Crippling
	c.SetWeaponEnchants({ has = false }, { has = false })
	c.SetTargetClass("PRIEST", true)
	item, slot = tracker:GetMissingPoison()
	AssertEq(item, "Wound Poison", "PvP auto preset picks Wound Poison for MH")
	AssertEq(slot, 16, "MH slot 16")
end)

Test("9. OOC Stealth reminder triggers when hostile target or BG, suppressed when stealthed or mounted", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = true,
		targetHostile = true,
		stealthed = false,
		mounted = false,
	})
	local tracker = c.ns:GetModule("CombatTracker")
	AssertEq(tracker:GetMissingStealth(), "Stealth", "Recommends Stealth OOC with hostile target")

	c.SetMounted(true)
	AssertEq(tracker:GetMissingStealth(), nil, "No Stealth prompt while mounted")
	c.SetMounted(false)
	c.SetStealthed(true)
	AssertEq(tracker:GetMissingStealth(), nil, "No Stealth prompt when already stealthed")
end)

Test("10. Threat/Feint warning in group and pre-combat Bleed-Immune cache when UnitCreatureType is secret", function()
	local c = CreateEnv({
		inCombat = false,
		inGroup = true,
		targetType = "Elemental",
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Feint"] = 1966,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")

	-- Observe Elemental out of combat before entering secret dungeon combat
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tracker:IsTargetBleedImmune(), true, "Elemental detected as bleed-immune OOC")

	-- Now CreatureType becomes secret in combat -> cache preserves bleed-immune flag
	c.env.UnitCreatureType = function() return c.MakeSecret("Elemental") end
	c.SetCombat(true)
	AssertEq(tracker:IsTargetBleedImmune(), true, "Cached bleed-immune survives secret UnitCreatureType in combat")

	-- High threat in group recommends Feint
	c.SetThreatSituation(2)
	AssertEq(tracker:GetThreatWarning(), "Feint", "Group threat >= 2 recommends Feint")
	c.SetThreatSituation(0)
	AssertEq(tracker:GetThreatWarning(), nil, "Low threat clears Feint")
end)

-------------------------------------------------------------------------------
-- Slice 3: PriorityQueue.lua
-------------------------------------------------------------------------------

Test("11. Leveling fallback (lvl 1-29 without Hemo/Death Mark) uses Sinister Strike, Shank, SnD, Eviscerate, and Kick", function()
	local c = CreateEnv({
		playerLevel = 24,
		knownSpells = {
			["Sinister Strike"] = 1752,
			["Shank"] = 1310801,
			["Slice and Dice"] = 5171,
			["Eviscerate"] = 2098,
			["Kick"] = 1766,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")
	Assert(pq ~= nil, "PriorityQueue module exists")
	c.SetCombat(true)
	c.SetComboPoints(0, false)
	AssertEq(pq:Evaluate(), "Shank", "Shank prioritized on CD at lvl 24+")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sh1", 1310801) -- Shank on 10s CD
	c.Advance(1.1)
	AssertEq(pq:Evaluate(), "Sinister Strike", "Falls back to Sinister Strike when Hemorrhage not learned")

	-- Build 2 CP -> Slice and Dice if missing
	c.SetComboPoints(2, false)
	AssertEq(pq:Evaluate(), "Slice and Dice", "Suggests Slice and Dice when missing at 2+ CP")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sn1", 5171)
	c.Advance(1.1)

	-- Build 5 CP -> Eviscerate
	c.SetComboPoints(5, false)
	AssertEq(pq:Evaluate(), "Eviscerate", "5 CP with SnD up recommends Eviscerate")

	-- Interruptible target cast surfaces Kick
	c.SetTargetCasting("Heal", false)
	AssertEq(pq:Evaluate(), "Kick", "Interruptible target cast prioritizes Kick")
	Assert(pq.status and pq.status:find("INTERRUPT") ~= nil, "Kick flags INTERRUPT status")
end)

Test("12. Elite/Boss Forever Subtlety Hemo rotation: Stealth opener, Hemo debuff, SnD, Shank, Rupture, Death Mark, Ghostly Strike, Eviscerate, and Burst", function()
	local c = CreateEnv({
		playerLevel = 60,
		targetClassification = "worldboss",
		knownSpells = {
			["Premeditation"] = 14183,
			["Garrote"] = 703,
			["Ambush"] = 8676,
			["Hemorrhage"] = 16511,
			["Shank"] = 1310801,
			["Boot Knife"] = 1310803,
			["Ghostly Strike"] = 14278,
			["Slice and Dice"] = 5171,
			["Rupture"] = 1943,
			["Death Mark"] = 1310802,
			["Eviscerate"] = 2098,
			["Cold Blood"] = 14177,
			["Adrenaline Rush"] = 13750,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")

	-- 1. Stealthed Boss opener: Premeditation -> Garrote
	c.SetCombat(false)
	c.SetStealthed(true)
	c.SetComboPoints(0, false)
	AssertEq(pq:Evaluate(), "Premeditation", "Stealthed boss opener fires Premeditation first")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "pr1", 14183)
	c.SetComboPoints(2, false)
	AssertEq(pq:Evaluate(), "Garrote", "After Premeditation, non-dagger opens with Garrote on Boss")

	-- 2. In combat out of stealth: Hemo debuff first if missing
	c.SetStealthed(false)
	c.SetCombat(true)
	c.SetComboPoints(2, false)
	AssertEq(pq:Evaluate(), "Hemorrhage", "Applies Hemorrhage debuff first when missing on Boss")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 16511)
	c.Advance(1.1)

	-- 3. Next maintain Slice and Dice -> Shank -> 4-5 CP Rupture -> 5 CP Death Mark
	c.SetComboPoints(3, false)
	AssertEq(pq:Evaluate(), "Slice and Dice", "Applies Slice and Dice once Hemo debuff is active")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 5171)
	c.Advance(1.1)

	c.SetComboPoints(1, false)
	AssertEq(pq:Evaluate(), "Shank", "Uses Shank on CD to feed Boot Knife CP & Energy")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sh1", 1310801)
	c.Advance(1.1)

	c.SetComboPoints(5, false)
	AssertEq(pq:Evaluate(), "Rupture", "At 5 CP with SnD+Hemo up and no Rupture, prioritizes Rupture")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "r1", 1943)
	c.Advance(1.1)

	-- With Rupture & SnD & Hemo rolling, 5 CP + high energy recommends Death Mark
	c.SetComboPoints(5, false)
	c.SetEnergy(85, false)
	AssertEq(pq:Evaluate(), "Death Mark", "At 5 CP with bleeds active and high energy, recommends Death Mark")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "dm1", 1310802)
	c.Advance(1.1)

	-- Boss burst prompt available when Death Mark is active and Cold Blood / Adrenaline Rush are ready
	AssertEq(pq:Evaluate(), "Cold Blood", "Suggests Cold Blood burst on Boss once Death Mark / setup is active")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cb1", 14177)
	AssertEq(pq:Evaluate(), "Adrenaline Rush", "Suggests Adrenaline Rush burst on Boss once Cold Blood is used")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "ar1", 13750)
	c.SetComboPoints(2, false)
	AssertEq(pq:Evaluate(), "Ghostly Strike", "Uses Ghostly Strike on CD")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "gs1", 14278)
	c.Advance(1.1)

	c.SetComboPoints(5, false)
	AssertEq(pq:Evaluate(), "Eviscerate", "Excess 5 CP when SnD/Rupture/Death Mark on CD goes into Eviscerate")
end)

Test("13. Normal mobs skip long Death Mark/Rupture ramp, and Bleed-Immune mobs skip Garrote/Rupture even on Bosses", function()
	local c = CreateEnv({
		playerLevel = 60,
		targetClassification = "normal",
		targetType = "Humanoid",
		knownSpells = {
			["Cheap Shot"] = 1833,
			["Ambush"] = 8676,
			["Garrote"] = 703,
			["Hemorrhage"] = 16511,
			["Shank"] = 1310801,
			["Slice and Dice"] = 5171,
			["Rupture"] = 1943,
			["Death Mark"] = 1310802,
			["Eviscerate"] = 2098,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")

	-- Stealthed normal mob opener prefers Ambush/Cheap Shot instead of Garrote
	c.SetStealthed(true)
	local open = pq:Evaluate()
	Assert(open == "Cheap Shot" or open == "Ambush", "Normal mob stealth opener picks Cheap Shot or Ambush, got " .. tostring(open))

	-- Combat on normal mob at 5 CP with SnD up goes straight to Eviscerate (skips Rupture/Death Mark ramp)
	c.SetStealthed(false)
	c.SetCombat(true)
	c.SetComboPoints(2, false)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sn1", 5171) -- SnD active
	c.Advance(1.1)
	c.SetComboPoints(5, false)
	AssertEq(pq:Evaluate(), "Eviscerate", "Normal mob dumps 5 CP straight into Eviscerate")

	-- Elemental Boss: bleed-immune -> skips Rupture completely
	c.SetTargetClassification("worldboss")
	c.SetTargetType("Elemental")
	c.Fire("PLAYER_TARGET_CHANGED")
	c.SetComboPoints(5, false)
	local b1 = pq:Evaluate()
	Assert(b1 ~= "Rupture", "Bleed-immune Boss must NEVER suggest Rupture, got " .. tostring(b1))
	if b1 == "Death Mark" then
		c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "dm_el", 1310802)
		c.Advance(1.1)
		c.SetComboPoints(5, false)
		AssertEq(pq:Evaluate(), "Eviscerate", "After Death Mark on bleed-immune Boss, 5 CP goes to Eviscerate")
	else
		AssertEq(b1, "Eviscerate", "Bleed-immune Boss spends CP on Eviscerate")
	end
end)

Test("14. Auto-AoE senses >= 2 melee enemies for Blade Flurry and respects manual /rgp aoe", function()
	local c = CreateEnv({
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Blade Flurry"] = 13877,
			["Eviscerate"] = 2098,
		},
		nameplates = {
			{ unit = "nameplate1", hostile = true, inCombat = true, inRange = true },
			{ unit = "nameplate2", hostile = true, inCombat = true, inRange = true },
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetCombat(true)
	c.SetComboPoints(0, false)
	AssertEq(pq:Evaluate(), "Blade Flurry", "Auto-AoE with 2 melee enemies recommends Blade Flurry")
	AssertEq(pq:GetMeleeEnemyCount(), 2, "Counts 2 hostile melee nameplates")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "bf1", 13877)
	AssertEq(pq:Evaluate(), "Hemorrhage", "After Blade Flurry is on CD, continues rotation")
end)

Test("15. Cooldowns, GCD, NEXT preview, range/low-energy flags, and GLOW_SHOW proc reset without corrupting learnedCooldowns", function()
	local c = CreateEnv({
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Shank"] = 1310801,
			["Ghostly Strike"] = 14278,
			["Eviscerate"] = 2098,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetCombat(true)
	c.SetComboPoints(0, false)

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sh1", 1310801) -- Shank 10s CD
	c.Advance(3.0)
	Assert(pq:GetRemaining("Shank") > 6.5 and pq:GetRemaining("Shank") < 7.5, "Shank tracks 10s local CD")

	-- GLOW_SHOW >= 0.25s after cast resets local CD and marks proc without learning fake 3s CD
	c.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 1310801)
	AssertEq(pq:IsReady("Shank"), true, "GLOW_SHOW resets Shank local CD")
	AssertEq(pq:Evaluate(), "Shank", "Procced Shank bumped to top")
	AssertEq(pq.currentIsProc, true, "currentIsProc flagged")
	c.Advance(0.5)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sh2", 1310801)
	AssertEq(pq.learned["Shank"], nil, "Recasting after GLOW_SHOW does not corrupt learnedCooldowns")

	-- Same-tick echo <= 0.25s does NOT wipe CD
	c.Advance(0.1)
	c.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 1310801)
	Assert(pq:GetRemaining("Shank") > 9.0, "Same-tick echo must not wipe fresh Shank CD")

	-- Low energy sets currentOutOfEnergy
	c.env.C_Spell.IsSpellUsable = function(name)
		if name == "Hemorrhage" then return false, true end
		return true, false
	end
	pq:Evaluate()
	AssertEq(pq.currentOutOfEnergy, true, "Low energy sets currentOutOfEnergy=true")
end)

Test("16. OOC priority: MH Poison -> OH Poison -> Stealth -> passive idle; threat warning triggers Feint", function()
	local c = CreateEnv({
		inCombat = false,
		inGroup = true,
		mhEnchant = { has = false },
		ohEnchant = { has = false },
		stealthed = false,
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Stealth"] = 1784,
			["Feint"] = 1966,
		},
	})
	c.env.C_Item.GetItemCount = function(name)
		if name == "Instant Poison" or name == "Deadly Poison" then return 2 end
		return 0
	end
	local pq = c.ns:GetModule("PriorityQueue")

	pq:Evaluate()
	AssertEq(pq.currentClickKind, "poison", "OOC missing MH poison surfaces click-to-apply poison")
	AssertEq(pq.currentClickSlot, 16, "MH slot 16 prioritized first")

	c.SetWeaponEnchants({ has = true, expMs = 1800000, charges = 90 }, { has = false })
	pq:Evaluate()
	AssertEq(pq.currentClickKind, "poison", "OOC missing OH poison surfaces next")
	AssertEq(pq.currentClickSlot, 17, "OH slot 17 next")

	c.SetWeaponEnchants(
		{ has = true, expMs = 1800000, charges = 90 },
		{ has = true, expMs = 1800000, charges = 90 }
	)
	local act = pq:Evaluate()
	AssertEq(act, "Stealth", "OOC with poisons up & hostile target suggests Stealth")
	AssertEq(pq.currentClickKind, "stealth", "Stealth arms click-to-cast")

	c.SetStealthed(false)
	c.SetCombat(true)
	c.SetThreatSituation(3)
	AssertEq(pq:Evaluate(), "Feint", "High group threat in combat prioritizes Feint")
end)

Test("17. Secret combat safety: secret Energy, Combo Points, Cooldowns, and CreatureType never throw", function()
	local c = CreateEnv({
		inCombat = true,
		comboPointsSecret = true,
		energySecret = true,
		creatureTypeSecret = true,
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Shank"] = 1310801,
			["Slice and Dice"] = 5171,
			["Eviscerate"] = 2098,
			["Death Mark"] = 1310802,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetComboPoints(0, true)
	c.SetEnergy(90, true)

	local cur = pq:Evaluate()
	Assert(cur == "Shank" or cur == "Hemorrhage", "Produces deterministic action under full secrecy, got " .. tostring(cur))
	for i = 1, 5 do c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h" .. i, 16511) end
	c.Advance(1.1)
	local fin = pq:Evaluate()
	Assert(fin == "Slice and Dice" or fin == "Eviscerate", "Deterministic finisher under secret values, got " .. tostring(fin))
end)

-------------------------------------------------------------------------------
-- Slice 4: PvPEngine.lua
-------------------------------------------------------------------------------

Test("18. Strict PvE and BG Boss isolation: NPC targets never trigger PvP stun-lock, Anti-Immunity, or PvP openers", function()
	local c = CreateEnv({
		inCombat = true,
		inBG = true,
		targetIsPlayer = false,
		targetClass = "WARRIOR",
		targetClassification = "worldboss",
		knownSpells = {
			["Cheap Shot"] = 1833,
			["Kidney Shot"] = 408,
			["Hemorrhage"] = 16511,
			["Eviscerate"] = 2098,
			["Kick"] = 1766,
		},
	})
	local pvp = c.ns:GetModule("PvPEngine")
	local pq = c.ns:GetModule("PriorityQueue")
	Assert(pvp ~= nil, "PvPEngine module exists")
	AssertEq(pvp:IsPvpTarget(), false, "AV Boss NPC in BG is not a PvP target")

	c.Fire("UNIT_COMBAT", "target", "IMMUNE")
	AssertEq(pvp:IsTargetImmune(), false, "NPC target never activates PvP Anti-Immunity")

	c.SetComboPoints(5, false)
	local act = pq:Evaluate()
	Assert(act ~= "Kidney Shot", "NPC target in BG must use PvE rotation, not Kidney Shot, got " .. tostring(act))
end)

Test("19. PvP Stun-Lock and Diminishing Returns: Premed -> Cheap Shot -> Hemo -> Kidney Shot, skipping Kidney on DR-immune", function()
	local c = CreateEnv({
		targetIsPlayer = true,
		targetClass = "PRIEST",
		knownSpells = {
			["Premeditation"] = 14183,
			["Cheap Shot"] = 1833,
			["Kidney Shot"] = 408,
			["Hemorrhage"] = 16511,
			["Shank"] = 1310801,
			["Eviscerate"] = 2098,
		},
	})
	local pvp = c.ns:GetModule("PvPEngine")
	local pq = c.ns:GetModule("PriorityQueue")

	-- Stealthed PvP opener prefers Premeditation -> Cheap Shot
	c.SetStealthed(true)
	c.SetComboPoints(0, false)
	AssertEq(pq:Evaluate(), "Premeditation", "PvP stealth opener casts Premeditation")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p1", 14183)
	c.SetComboPoints(2, false)
	AssertEq(pq:Evaluate(), "Cheap Shot", "PvP stealth opener casts Cheap Shot after Premeditation")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cs1", 1833)

	-- In combat at 4-5 CP with Hemo debuff up -> holds Kidney Shot during Cheap Shot stun, then chains as Cheap Shot ends
	c.SetStealthed(false)
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 16511)
	c.Advance(1.1)
	c.SetComboPoints(5, false)
	Assert(pq:Evaluate() ~= "Kidney Shot", "Must not overlap Kidney Shot while Cheap Shot still has >2s left")
	c.Advance(3.0)
	AssertEq(pq:Evaluate(), "Kidney Shot", "PvP stun-lock casts Kidney Shot at 4-5 CP when Cheap Shot ends and not DR-immune")

	-- Simulate 2 more stuns hitting full DR (level >= 3 -> DR-immune)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "ks1", 408)
	c.Advance(1.1)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "ks2", 408)
	c.Advance(1.1)
	c.SetComboPoints(5, false)
	local actOnDR = pq:Evaluate()
	Assert(actOnDR ~= "Kidney Shot", "Must skip Kidney Shot when target stun DR is immune, got " .. tostring(actOnDR))
end)

Test("20. PvP Interrupt fallback (Kick -> Gouge -> Kidney -> Blind) and OFF-KICK! 360 nameplate radar", function()
	local c = CreateEnv({
		inCombat = true,
		targetIsPlayer = true,
		targetClass = "MAGE",
		knownSpells = {
			["Kick"] = 1766,
			["Gouge"] = 1776,
			["Kidney Shot"] = 408,
			["Blind"] = 2094,
			["Hemorrhage"] = 16511,
		},
	})
	local pvp = c.ns:GetModule("PvPEngine")
	local pq = c.ns:GetModule("PriorityQueue")

	c.SetTargetCasting("Polymorph", false)
	AssertEq(pq:Evaluate(), "Kick", "Primary interrupt on casting enemy player is Kick")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "k1", 1766) -- Kick on 10s CD

	AssertEq(pq:Evaluate(), "Gouge", "When Kick on CD, falls back to Gouge")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g1", 1776) -- Gouge on 10s CD
	c.Advance(1.1)

	c.SetComboPoints(3, false)
	AssertEq(pq:Evaluate(), "Kidney Shot", "When Kick and Gouge on CD, falls back to Kidney Shot")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "ks1", 408)
	c.Advance(1.1)

	AssertEq(pq:Evaluate(), "Blind", "When Kick, Gouge, Kidney on CD, falls back to Blind")

	-- Clear target cast -> nearby nameplate casting Polymorph triggers OFF-KICK! alert
	c.SetTargetCasting(nil)
	c.SetNameplates({
		{ unit = "nameplate1", isPlayer = true, hostile = true, inCombat = true, inRange = true, castName = "Polymorph", notInterruptible = false },
	})
	c.Advance(0.2)
	-- Ensure Kick ready for off-target check
	c.Advance(20.0)
	pq:Evaluate()
	Assert(pvp.offTargetAlert ~= nil or (pq.status and pq.status:find("OFF%-KICK") ~= nil), "Nearby casting enemy player triggers OFF-KICK! alert")
end)

Test("21. PvP Anti-Immunity holds Burst/Finishers/CC on IMMUNE! until WOUND or target change", function()
	local c = CreateEnv({
		inCombat = true,
		targetIsPlayer = true,
		targetClass = "PALADIN",
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Death Mark"] = 1310802,
			["Cold Blood"] = 14177,
			["Eviscerate"] = 2098,
			["Kidney Shot"] = 408,
			["Blind"] = 2094,
		},
	})
	local pvp = c.ns:GetModule("PvPEngine")
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetComboPoints(5, false)

	c.Fire("UNIT_COMBAT", "target", "IMMUNE")
	AssertEq(pvp:IsTargetImmune(), true, "Target marked immune")
	local act = pq:Evaluate()
	Assert(pq.status and pq.status:find("IMMUNE") ~= nil, "Status warns IMMUNE!")
	Assert(act ~= "Eviscerate" and act ~= "Kidney Shot" and act ~= "Death Mark" and act ~= "Blind",
		"Must hold offensive finishers/CC while target is immune, got " .. tostring(act))

	c.Fire("UNIT_COMBAT", "target", "WOUND")
	AssertEq(pvp:IsTargetImmune(), false, "WOUND clears immunity state")
end)

Test("22. PvP Anti-Stealth Bleed prioritizes Rupture against enemy Rogue/Druid players", function()
	local c = CreateEnv({
		inCombat = true,
		targetIsPlayer = true,
		targetClass = "ROGUE",
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Rupture"] = 1943,
			["Eviscerate"] = 2098,
			["Kidney Shot"] = 408,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 16511) -- Hemo up
	c.Advance(1.1)
	c.SetComboPoints(4, false)

	local act = pq:Evaluate()
	AssertEq(act, "Rupture", "Prioritizes Rupture vs enemy Rogue without active bleed to prevent Vanish")
end)

Test("23. PvP Gap-closer (Sprint / Deadly Throw) and Mage Blink reaction", function()
	local c = CreateEnv({
		inCombat = true,
		targetIsPlayer = true,
		targetClass = "MAGE",
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Sprint"] = 2983,
			["Deadly Throw"] = 26679,
			["Throw"] = 2764,
		},
		inRangeSpells = {
			["Hemorrhage"] = false,
			["Deadly Throw"] = true,
			["Throw"] = true,
		},
		swingInRange = false,
	})
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetComboPoints(3, false)

	AssertEq(pq:Evaluate(), "Sprint", "Out of melee range vs enemy player suggests Sprint gap closer")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sp1", 2983)
	AssertEq(pq:Evaluate(), "Deadly Throw", "With Sprint on CD and CP >= 1, suggests Deadly Throw at range")
end)

Test("24. PvP CC Breaker (WotF / Escape Artist / Trinket / Every Man) and Defensives (Evasion / Vanish / Prep)", function()
	local c = CreateEnv({
		inCombat = true,
		inBG = true,
		targetIsPlayer = true,
		targetClass = "WARLOCK",
		knownSpells = {
			["Will of the Forsaken"] = 7744,
			["Escape Artist"] = 20589,
			["Evasion"] = 5277,
			["Vanish"] = 1856,
			["Preparation"] = 14185,
			["Hemorrhage"] = 16511,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")

	-- 1. Fear -> Will of the Forsaken
	c.SetLossOfControl({ { locType = "FEAR", timeRemaining = 4.0 } })
	AssertEq(pq:Evaluate(), "Will of the Forsaken", "Fear CC triggers Will of the Forsaken")

	-- 2. Root -> Escape Artist
	c.SetLossOfControl({ { locType = "ROOT", timeRemaining = 3.0 } })
	AssertEq(pq:Evaluate(), "Escape Artist", "Root triggers Escape Artist")
	c.SetLossOfControl({})

	-- 3. 2+ nearby hostile players targeting player -> Evasion
	c.SetNameplates({
		{ unit = "nameplate1", isPlayer = true, hostile = true, inCombat = true, targetingPlayer = true, inRange = true },
		{ unit = "nameplate2", isPlayer = true, hostile = true, inCombat = true, targetingPlayer = true, inRange = true },
	})
	-- Mock nameplate1target == player
	local origUnitIsUnit = c.env.UnitIsUnit
	c.env.UnitIsUnit = function(a, b)
		if (a == "nameplate1target" or a == "nameplate2target") and b == "player" then return true end
		return origUnitIsUnit(a, b)
	end
	AssertEq(pq:Evaluate(), "Evasion", "Focused by 2+ enemy players recommends Evasion")

	-- 4. Vanish + Evasion on CD -> Preparation
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "ev1", 5277)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "va1", 1856)
	AssertEq(pq:Evaluate(), "Preparation", "When Vanish + Evasion are on CD in PvP, recommends Preparation")
end)

Test("25. PvP Smart Matchup (Healer detection) and Teammate Peel (Blind / Kidney)", function()
	local c = CreateEnv({
		inCombat = true,
		targetIsPlayer = true,
		targetClass = "PALADIN",
		knownSpells = {
			["Kick"] = 1766,
			["Kidney Shot"] = 408,
			["Blind"] = 2094,
			["Hemorrhage"] = 16511,
		},
	})
	local pvp = c.ns:GetModule("PvPEngine")
	local pq = c.ns:GetModule("PriorityQueue")

	-- Target casts Flash Heal -> learned as Healer
	c.SetTargetCasting("Flash Heal", false)
	c.Fire("UNIT_SPELLCAST_START", "target", "heal1", 2061)
	AssertEq(pvp:IsTargetHealer(), true, "Enemy casting Flash Heal marked as healer")
	c.SetTargetCasting(nil)

	-- Enemy player attacking friendly healer teammate triggers Peel (Blind)
	c.env.UnitIsPlayer = function(u) return u == "player" or u == "target" or u == "targettarget" or u == "party1" end
	c.env.UnitIsFriend = function(a, b) return b == "targettarget" or b == "party1" end
	c.env.UnitCanAttack = function(a, b) return b == "target" end
	c.env.UnitIsUnit = function(a, b) return (a == "targettarget" and b == "party1") or a == b end
	c.env.UnitClass = function(u)
		if u == "target" then return "WARRIOR", "WARRIOR" end
		if u == "targettarget" or u == "party1" then return "PRIEST", "PRIEST" end
		return "ROGUE", "ROGUE"
	end
	c.SetTargetClass("WARRIOR", true)
	c.SetComboPoints(1, false)
	AssertEq(pq:Evaluate(), "Blind", "Enemy Warrior attacking friendly Priest healer recommends Blind peel")
	Assert(pq.status and pq.status:find("PEEL") ~= nil, "Peel flags PEEL status")
end)

Test("26. Individual PvP toggles cleanly disable each PvP rule", function()
	local c = CreateEnv({
		inCombat = true,
		targetIsPlayer = true,
		targetClass = "ROGUE",
		knownSpells = {
			["Kidney Shot"] = 408,
			["Rupture"] = 1943,
			["Hemorrhage"] = 16511,
			["Eviscerate"] = 2098,
		},
	})
	local pvp = c.ns:GetModule("PvPEngine")
	local pq = c.ns:GetModule("PriorityQueue")

	c.ns.db.pvpEnabled = false
	AssertEq(pvp:IsPvpTarget(), false, "pvpEnabled=false disables PvP firewall")
	c.SetComboPoints(5, false)
	local act = pq:Evaluate()
	Assert(act ~= "Kidney Shot", "With pvpEnabled=false, skips PvP Kidney Shot, got " .. tostring(act))
end)

-------------------------------------------------------------------------------
-- Slice 5: Keybinds.lua, Talents.lua, Trace.lua, Diag.lua
-------------------------------------------------------------------------------

Test("27. Keybinds scans action bars and macros and formats short labels", function()
	local c = CreateEnv({
		actionSlots = {
			[1] = { type = "spell", id = 16511 }, -- Hemorrhage
			[2] = { type = "macro", id = 99 },    -- Eviscerate macro
			[61] = { type = "spell", id = 1310801 }, -- Shank
		},
		bindings = {
			ACTIONBUTTON1 = "SHIFT-1",
			ACTIONBUTTON2 = "ALT-2",
			MULTIACTIONBAR1BUTTON1 = "BUTTON4",
		},
	})
	c.env.GetMacroSpell = function(id)
		if id == 99 then return 2098 end
		return nil
	end
	local kb = c.ns:GetModule("Keybinds")
	Assert(kb ~= nil, "Keybinds module exists")
	kb:Rebuild()
	AssertEq(kb:GetForSpell("Hemorrhage"), "S1", "SHIFT-1 formats to S1")
	AssertEq(kb:GetForSpell("Eviscerate"), "A2", "Macro spell resolves to A2")
	AssertEq(kb:GetForSpell("Shank"), "M4", "BUTTON4 formats to M4")
end)

Test("28. Talents computes PvE/PvP/Leveling builds and parents RGP badges under TalentsFrame", function()
	local c = CreateEnv({
		knownSpells = {
			["Hemorrhage"] = 16511,
		},
	})
	local tal = c.ns:GetModule("Talents")
	Assert(tal ~= nil, "Talents module exists")

	-- ComputePlan seam across all 3 builds
	local planPve = tal:ComputePlan({}, "pve")
	AssertEq(planPve.totalPoints, 51, "PvE 12/8/31 plan totals 51 points")
	Assert(planPve.nextTalent ~= nil, "PvE plan returns first recommended talent")
	AssertEq(planPve.targets["Death Mark"], 1, "PvE plan includes Death Mark")

	local planPvp = tal:ComputePlan({}, "pvp")
	AssertEq(planPvp.totalPoints, 51, "PvP 21/3/27 plan totals 51 points")
	AssertEq(planPvp.targets["Preparation"], 1, "PvP plan includes Preparation")
	AssertEq(planPvp.targets["Cold Blood"], 1, "PvP plan includes Cold Blood")

	local planLvl = tal:ComputePlan({}, "leveling")
	AssertEq(planLvl.totalPoints, 51, "Leveling plan totals 51 points")

	-- Overlay attachment seam under PlayerSpellsFrame.TalentsFrame
	local tf = c.MakeFrame("Frame")
	tf.IsVisible = function() return true end
	tf._level = 20
	local btn1 = c.MakeFrame("Button")
	btn1._level = 25
	btn1.nodeInfo = { entryIDs = { 101 }, ranksPurchased = 0 }
	tf.nodeIDToButton = { [1] = btn1 }
	c.env.PlayerSpellsFrame = { TalentsFrame = tf }
	c.env.C_Traits = {
		GetEntryInfo = function(_, eid) return eid == 101 and { definitionID = 201 } or nil end,
		GetDefinitionInfo = function(did) return did == 201 and { overrideName = planPve.nextTalent } or nil end,
	}

	tal:RefreshOverlay()
	Assert(tal.overlayRoot ~= nil and tal.overlayRoot:GetParent() == tf, "overlayRoot must stay parented under TalentsFrame")
	local ov = tal.activeOverlays[planPve.nextTalent]
	Assert(ov ~= nil and ov:IsShown(), "Next talent overlay shown")
	AssertEq(ov.badgeText:GetText(), "RGP NEXT", "Next talent badge reads RGP NEXT")
end)

Test("29. Trace defaults off, records events/dumps when enabled, and flushes on PLAYER_LOGOUT", function()
	local c = CreateEnv()
	local trace = c.ns:GetModule("Trace")
	Assert(trace ~= nil, "Trace module exists")
	AssertEq(trace.enabled, false, "Trace defaults off")

	c.ns:HandleSlash("trace on")
	AssertEq(trace.enabled, true, "/rgp trace on enables trace")
	c.Fire("PLAYER_REGEN_DISABLED")
	c.Fire("PLAYER_LOGOUT")
	Assert(type(c.ns.db.traceLog) == "table" and #c.ns.db.traceLog >= 1, "Trace flushes lines to RoguePulseDB.traceLog")

	c.ns:HandleSlash("trace dump")
	Assert(type(c.ns.db.dump) == "table" and #c.ns.db.dump > 5, "/rgp trace dump writes RoguePulseDB.dump")
end)

Test("30. Diag records combat pull, casts, and flushes to RoguePulseDB.combatLog when enabled", function()
	local c = CreateEnv()
	local diag = c.ns:GetModule("Diag")
	Assert(diag ~= nil, "Diag module exists")

	c.ns:HandleSlash("log")
	AssertEq(c.ns.db.logEnabled, true, "/rgp log enables combat log")
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "d1", 16511)
	c.SetCombat(false)
	Assert(type(c.ns.db.combatLog) == "table" and #c.ns.db.combatLog >= 2, "Diag flushes session to RoguePulseDB.combatLog")
end)

-------------------------------------------------------------------------------
-- Slice 6: UITheme.lua, FX.lua, UI.lua, PortraitRing.lua, Config.lua
-------------------------------------------------------------------------------

Test("31. UI builds Rogue HUD with 5 CP pips, secret-safe Energy bar, mini-timers, visibility modes, and lock/unlock", function()
	local c = CreateEnv({
		inCombat = true,
		energySecret = true,
		energy = 75,
		maxEnergy = 100,
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Shank"] = 1310801,
			["Slice and Dice"] = 5171,
			["Rupture"] = 1943,
			["Death Mark"] = 1310802,
			["Eviscerate"] = 2098,
		},
	})
	local ui = c.ns:GetModule("UI")
	Assert(ui ~= nil and ui.frame ~= nil, "UI frame built for Rogue")
	Assert(ui.pips ~= nil and #ui.pips == 5, "5 Combo Point pips built")
	Assert(ui.energyBar ~= nil, "Energy StatusBar built")
	Assert(c.ns.IsSecret(ui.energyBar._val), "Raw secret Energy passed straight to StatusBar:SetValue")
	Assert(ui.timerText ~= nil, "Mini-timer FontString built for SnD / Hemo / Rupture / DM")

	-- Mini-timer renders remaining seconds when buffs/debuffs are active
	c.SetComboPoints(5, true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 16511)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 5171)
	ui:Refresh()
	local timerStr = ui.timerText:GetText()
	Assert(timerStr and timerStr:find("H") ~= nil, "Mini-timer displays active Hemo/SnD timers: " .. tostring(timerStr))

	-- Visibility modes
	c.SetCombat(false)
	c.SetTargetExists(false)
	ui:Refresh()
	AssertEq(ui.targetAlpha, 0, "Combat-only hides out of combat")

	c.ns:HandleSlash("visibility always")
	Assert(ui.targetAlpha > 0 and ui.targetAlpha < 1, "Always mode softly fades HUD OOC")
	c.SetCombat(true)
	AssertEq(ui.targetAlpha, 1, "Always mode restores alpha=1 on combat start")
end)

Test("32. Click-to-cast secure button anchors to UIParent, arms Poison macros and Stealth OOC, and disarms in combat/unlocked", function()
	local c = CreateEnv({
		inCombat = false,
		mhEnchant = { has = false },
		ohEnchant = { has = false },
		knownSpells = {
			["Stealth"] = 1784,
			["Hemorrhage"] = 16511,
		},
	})
	c.env.C_Item.GetItemCount = function(name)
		if name == "Instant Poison" then return 2 end
		return 0
	end
	local ui = c.ns:GetModule("UI")
	Assert(ui.clickBtn ~= nil, "clickBtn created")
	AssertEq(ui.clickBtn:GetParent(), c.env.UIParent, "clickBtn must parent directly to UIParent")

	ui:Refresh()
	AssertEq(ui.clickBtn:GetAttribute("type"), "macro", "Missing MH poison arms secure macro button")
	local macro = ui.clickBtn:GetAttribute("macrotext")
	Assert(macro and macro:find("/use Instant Poison") and macro:find("/use 16"), "Macro uses Instant Poison on slot 16")

	-- Clear poison -> Stealth arms spell attribute
	c.SetWeaponEnchants({ has = true, expMs = 1800000, charges = 90 }, { has = true, expMs = 1800000, charges = 90 })
	ui:Refresh()
	AssertEq(ui.clickBtn:GetAttribute("type"), "spell", "OOC Stealth reminder arms spell click-to-cast")
	AssertEq(ui.clickBtn:GetAttribute("spell"), "Stealth", "clickBtn armed for Stealth")

	-- Unlock disarms click-to-cast
	c.ns:HandleSlash("unlock")
	ui:Refresh()
	AssertEq(ui.clickBtn:GetAttribute("spell"), nil, "Unlocked HUD disarms clickBtn")
	AssertEq(ui.clickBtn:GetAttribute("macrotext"), nil, "Unlocked HUD clears macrotext")
end)

Test("33. Nameplate mode attaches compact icons + CP pips + Energy bar to target nameplate and falls back cleanly", function()
	local c = CreateEnv({
		inCombat = true,
		knownSpells = {
			["Hemorrhage"] = 16511,
			["Eviscerate"] = 2098,
		},
	})
	local plateFrame = c.MakeFrame("Frame")
	plateFrame._shown = true
	c.env.C_NamePlate.GetNamePlateForUnit = function(u)
		return u == "target" and plateFrame or nil
	end
	local ui = c.ns:GetModule("UI")
	c.ns.db.nameplateMode = true
	ui:Refresh()
	Assert(ui.npFrame ~= nil and ui.npFrame:IsShown(), "Nameplate frame shown when target nameplate is visible")
	Assert(ui.npPips ~= nil and #ui.npPips == 5, "Nameplate frame renders 5 mini CP pips")

	c.env.C_NamePlate.GetNamePlateForUnit = function() return nil end
	ui:Refresh()
	AssertEq(ui.npFrame:IsShown(), false, "Nameplate frame hides when nameplate disappears")
	Assert(ui.frame:IsShown(), "HUD fallback shown when nameplate unavailable")
end)

Test("34. Alert sounds fire once per rising edge for FACE!, INTERRUPT!, OFF-KICK!, and PROC!, and respect alertSounds=false", function()
	local c = CreateEnv({
		inCombat = true,
		knownSpells = {
			["Kick"] = 1766,
			["Hemorrhage"] = 16511,
		},
	})
	local ui = c.ns:GetModule("UI")
	c.SetTargetCasting("Heal", false)
	ui:Refresh()
	local n1 = #c.GetPlayedSounds()
	Assert(n1 >= 1, "INTERRUPT! fires sound on rising edge")
	ui:Refresh()
	AssertEq(#c.GetPlayedSounds(), n1, "Holding INTERRUPT! does not spam sound on every Refresh")

	c.ns.db.alertSounds = false
	c.SetTargetCasting(nil)
	ui:Refresh()
	c.Fire("UI_ERROR_MESSAGE", 1, "You are facing the wrong way!")
	ui:Refresh()
	AssertEq(#c.GetPlayedSounds(), n1, "alertSounds=false suppresses alert sound cues")
end)

Test("35. Masque registers HUD/Nameplate/PortraitRing groups and PortraitRing colors players + mouseover tooltip border safely", function()
	local masqueGroups = {}
	local mockMasque = {
		Group = function(_, addon, groupName)
			local g = {
				db = { SkinID = "CircleSkin", Disabled = false },
				buttons = {},
				AddButton = function(self, btn, regions) self.buttons[#self.buttons + 1] = { btn = btn, regions = regions } end,
				RegisterCallback = function(self, cb) self._cb = cb end,
			}
			masqueGroups[groupName] = g
			return g
		end,
		GetSkin = function(_, skinID)
			return { Shape = "Circle" }
		end,
	}

	local c = CreateEnv({
		withUnitFrames = true,
		withTooltip = true,
		masqueProvider = mockMasque,
		targetIsPlayer = true,
		targetClass = "MAGE",
	})
	Assert(masqueGroups["HUD Icons"] ~= nil, "Masque HUD Icons group registered")
	Assert(masqueGroups["Nameplate Icons"] ~= nil, "Masque Nameplate Icons group registered")
	Assert(masqueGroups["Portrait Rings"] ~= nil, "Masque Portrait Rings group registered")

	local pr = c.ns:GetModule("PortraitRing")
	Assert(pr ~= nil and pr.slots ~= nil and pr.slots.player ~= nil and pr.slots.target ~= nil, "Player & target portrait slots created")
	Assert(pr.slots.player.frame:IsShown(), "Player class ring shown")
	Assert(pr.slots.target.frame:IsShown(), "Player target class ring shown")

	-- NPC target hides target ring
	c.SetTargetClass("MAGE", false)
	pr:Refresh("target")
	AssertEq(pr.slots.target.frame:IsShown(), false, "NPC target hides PortraitRing")

	-- Tooltip border colors on mouseover player even with secret class token
	c.env._tooltipUnit = "mouseover"
	local origUnitClass = c.env.UnitClass
	c.env.UnitClass = function(u)
		if u == "mouseover" then return "Mage", c.MakeSecret("MAGE"), 8 end
		return origUnitClass(u)
	end
	local origUnitIsPlayer = c.env.UnitIsPlayer
	c.env.UnitIsPlayer = function(u) return u == "mouseover" or origUnitIsPlayer(u) end
	c.env.UnitClassBase = nil
	c.env._tooltipPostCalls[2][1](c.env.GameTooltip)
	local r, g, b = c.env.GameTooltip.NineSlice:GetBorderColor()
	Assert(c.ns.IsSecret(b) and b.val > r.val, "Tooltip NineSlice border tinted Mage blue from secret C_ClassColor passthrough")
end)

Test("36. Config registers native Settings categories without error and Talents:DumpLiveTree walks C_Traits when closed", function()
	local openedID = nil
	local c = CreateEnv({ savedDB = nil })
	AssertEq(c.ns.db.lastError, nil, "Config:OnInitialize must complete with zero errors")
	Assert(type(c.ns.OpenOptions) == "function", "ns.OpenOptions registered")
	local cfg = c.ns:GetModule("Config")
	Assert(cfg ~= nil and cfg.category ~= nil, "Config vertical layout category registered")
	Assert(cfg.subcategories["PvP"] ~= nil, "PvP subcategory registered")
	Assert(cfg.subcategories["Poisons & Reminders"] ~= nil, "Poisons & Reminders subcategory registered")
	Assert(cfg.settings and cfg.settings["visibility"] ~= nil, "Dropdown setting stored in cfg.settings")
	Assert(cfg.settings["scale"] ~= nil, "Slider setting stored in cfg.settings")

	c.env.Settings.OpenToCategory = function(id) openedID = id end
	c.ns:HandleSlash("config")
	AssertEq(openedID, cfg.category:GetID(), "/rgp config opens RoguePulse Settings category")

	-- Talents:DumpLiveTree via C_Traits.GetTreeNodes when PlayerSpellsFrame is nil
	c.env.C_ClassTalents = {
		GetActiveConfigID = function() return 42 end,
	}
	c.env.C_Traits = {
		GetConfigInfo = function(cid) return cid == 42 and { treeIDs = { 7 } } or nil end,
		GetTreeNodes = function(tid) return tid == 7 and { 10, 11 } or {} end,
		GetNodeInfo = function(cid, nid)
			if nid == 10 then return { entryIDs = { 100 }, ranksPurchased = 1, activeRank = 1 } end
			if nid == 11 then return { entryIDs = { 101 }, ranksPurchased = 0, activeRank = 0 } end
			return nil
		end,
		GetEntryInfo = function(cid, eid)
			return { definitionID = eid + 1000 }
		end,
		GetDefinitionInfo = function(did)
			if did == 1100 then return { overrideName = "Hemorrhage" } end
			if did == 1101 then return { overrideName = "Death Mark" } end
			return nil
		end,
	}
	local tal = c.ns:GetModule("Talents")
	local dump = table.concat(tal:DumpLiveTree(), "\n")
	Assert(dump:find("Hemorrhage=1") ~= nil and dump:find("Death Mark=0") ~= nil,
		"DumpLiveTree walks C_Traits.GetTreeNodes when TalentsFrame is closed, got: " .. dump)
end)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
	os.exit(1)
end
