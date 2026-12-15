-- Offline unit & integration test suite for RetPulse (WoW: Forever 16001)
-- Not listed in RetPulse.toc, so WoW never loads this file.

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
	local playerClass = opts.playerClass or "PALADIN"
	local weaponSpeed = opts.weaponSpeed or 2.87
	local meleeHaste = opts.meleeHaste or 0
	local weaponSpeedSecret = opts.weaponSpeedSecret or false
	local weaponItemID = opts.weaponItemID or 279864
	local targetExists = opts.targetExists ~= false
	local targetHostile = opts.targetHostile ~= false
	local targetDead = opts.targetDead or false
	local targetType = opts.targetType or "Humanoid"
	local swingInRange = opts.swingInRange
	if swingInRange == nil then swingInRange = true end

	local knownSpells = opts.knownSpells or {
		["Judgement"] = 20271,
		["Holy Strike"] = 678,
		["Seal of Righteousness"] = 20288,
		["Seal of Fury"] = 1311656,
	}
	local usableSpells = opts.usableSpells or {
		["Judgement"] = true,
		["Holy Strike"] = true,
		["Seal of Righteousness"] = true,
		["Seal of Fury"] = true,
	}
	local inRangeSpells = opts.inRangeSpells or {
		["Judgement"] = true,
		["Holy Strike"] = true,
		["Exorcism"] = true,
		["Hammer of Wrath"] = true,
	}
	local actionSlots = opts.actionSlots or {}
	local bindings = opts.bindings or {}

	local SECRET_TAG = {}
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
	spellById[1310735] = "Unsealed Wrath"
	spellById[20375] = "Seal of Command"
	spellById[20271] = "Judgement"
	spellById[678] = "Holy Strike"
	spellById[20288] = "Seal of Righteousness"
	spellById[1311656] = "Seal of Fury"
	spellById[26573] = "Consecration"
	spellById[879] = "Exorcism"
	spellById[24275] = "Hammer of Wrath"
	spellById[20473] = "Holy Shock"
	spellById[2812] = "Holy Wrath"
	spellById[853] = "Hammer of Justice"
	spellById[21082] = "Seal of the Crusader"
	spellById[20217] = "Blessing of Kings"
	spellById[19834] = "Blessing of Might"
	spellById[19850] = "Blessing of Wisdom"
	spellById[7294] = "Retribution Aura"
	spellById[465] = "Devotion Aura"
	spellById[19746] = "Concentration Aura"
	spellById[1953] = "Blink"
	spellById[2061] = "Flash Heal"
	spellById[20066] = "Repentance"
	spellById[1044] = "Blessing of Freedom"
	spellById[642] = "Divine Shield"
	spellById[498] = "Divine Protection"
	spellById[1022] = "Blessing of Protection"
	spellById[7744] = "Will of the Forsaken"
	spellById[59752] = "Every Man for Himself"
	spellById[31884] = "Avenging Wrath"
	spellById[20164] = "Seal of Justice"
	spellById[2878] = "Turn Undead"
	spellById[633] = "Lay on Hands"
	spellById[1152] = "Purify"
	spellById[4987] = "Cleanse"
	spellById[6940] = "Blessing of Sacrifice"
	if opts.spellById then
		for id, nm in pairs(opts.spellById) do
			spellById[id] = nm
		end
	end

	local registeredFrames = {}
	local timers = {}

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
		function r:SetDrawLayer(layer, sub) self._drawLayer = { layer, sub } end
		function r:AddMaskTexture(mask) self._mask = mask end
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
		function f:SetStatusBarColor(r, g, b, a) self._sbColor = { r, g, b, a } end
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
		function f:SetNormalTexture(tex)
			self._normalTex = self._normalTex or MakeRegion()
			self._normalTex:SetTexture(tex)
		end
		function f:GetNormalTexture() return self._normalTex end
		function f:GetFrameStrata() return self._strata or "MEDIUM" end
		function f:SetFrameStrata(s) self._strata = s end
		function f:GetEffectiveScale() return self._scale or 1 end
		function f:CreateMaskTexture() return MakeRegion() end
		function f:EnableKeyboard(v) self._keyboard = v and true or false end
		function f:SetPropagateKeyboardInput(v) self._propKeyboard = v and true or false end
		function f:EnableMouseWheel(v) self._mouseWheel = v and true or false end
		function f:Enable() self._enabled = true end
		function f:Disable() self._enabled = false end
		function f:IsEnabled() return self._enabled ~= false end
		function f:HighlightText() self._highlighted = true end
		function f:SetFocus() self._focused = true end
		function f:ClearFocus() self._focused = false end
		function f:SetAutoFocus() end
		function f:SetMultiLine() end
		function f:SetFontObject() end
		function f:SetTextInsets() end
		function f:SetCursorPosition() end
		function f:SetScrollChild(ch) self._scrollChild = ch end
		function f:SetVerticalScroll(v) self._vScroll = v end
		function f:GetVerticalScroll() return self._vScroll or 0 end
		function f:GetVerticalScrollRange() return 100 end
		function f:Hide()
			local wasShown = self._shown
			self._shown = false
			if wasShown and self._scripts and self._scripts.OnHide then
				self._scripts.OnHide(self)
			end
		end
		function f:SetFrameRef(k, v)
			self._frameRefs = self._frameRefs or {}
			self._frameRefs[k] = v
		end
		function f:WrapScript(target, script, pre, post)
			self._wrappedScripts = self._wrappedScripts or {}
			self._wrappedScripts[#self._wrappedScripts + 1] = {
				target = target, script = script, pre = pre, post = post,
			}
		end
		function f:GetChildren() return table.unpack(self._children) end
		registeredFrames[#registeredFrames + 1] = f
		return f
	end

	local env = {
		WOW_PROJECT_ID = 18,
		WOW_PROJECT_CAMELOT = 18,
		Enum = { PlayerSwingType = { MainHand = 0, OffHand = 1 } },
		SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 856 },
		SlashCmdList = {},
		UISpecialFrames = {},
		UIParent = MakeFrame("Frame"),
		GameTooltip = MakeFrame("GameTooltip"),
		RetPulseDB = opts.savedDB,
		BuffIconCooldownViewer = nil,
		BuffBarCooldownViewer = nil,
		EssentialCooldownViewer = nil,
		UtilityCooldownViewer = nil,
	}

	function env.strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	function env.date() return "2026-11-22 02:00:00" end
	function env.GetTime() return now end
	function env.GetLocale() return opts.locale or "enUS" end
	function env.UnitFullName() return "Testpal", "Forever" end
	function env.GetRealmName() return "Forever" end
	function env.IsAltKeyDown() return false end
	function env.IsControlKeyDown() return false end
	function env.IsShiftKeyDown() return false end
	function env.time() return math.floor(now) end
	function env.GetBuildInfo() return "1.60.1", "70938", "Nov 12 2026", 16001 end
	function env.InCombatLockdown() return inCombat end
	function env.IsInInstance() return false end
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
	function env.PlaySound() end
	function env.SetPortraitTexture(tex, unit)
		if tex then tex._portraitUnit = unit end
	end
	local targetClass = opts.targetClass
	local targetIsPlayer = opts.targetIsPlayer == true
	function env.UnitClass(u)
		if u == "target" and targetClass ~= nil then
			return targetClass, targetClass, 1
		end
		return "Paladin", playerClass, 2
	end
	function env.UnitClassBase(u)
		if u == "target" and targetClass ~= nil then
			return targetClass, 1
		end
		return playerClass, 2
	end
	function env.UnitIsPlayer(u)
		if u == "player" then return true end
		if u == "target" then return targetIsPlayer end
		return false
	end
	-- Classic/Mainline class colors used by HUD BUFF:/DISPEL: name tinting.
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
		MONK = { r = 0.00, g = 1.00, b = 0.59 },
		DRUID = { r = 1.00, g = 0.49, b = 0.04 },
		DEMONHUNTER = { r = 0.64, g = 0.19, b = 0.79 },
		EVOKER = { r = 0.20, g = 0.58, b = 0.50 },
	}
	env.C_ClassColor = {
		GetClassColor = function(tok)
			if IsSecretValue(tok) then
				local c = env.RAID_CLASS_COLORS[tok.val]
				if not c then return nil end
				local sr, sg, sb = MakeSecret(c.r), MakeSecret(c.g), MakeSecret(c.b)
				return {
					r = sr, g = sg, b = sb,
					GetRGB = function(self) return self.r, self.g, self.b end,
				}
			end
			local c = env.RAID_CLASS_COLORS[tok]
			if not c then return nil end
			return {
				r = c.r, g = c.g, b = c.b,
				GetRGB = function(self) return self.r, self.g, self.b end,
			}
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
	if opts.withClickFrames then
		local function MakeUnitBtn(name, unit)
			local u = MakeFrame("Button")
			u._name = name
			u.unit = unit
			u:SetAttribute("unit", unit)
			u:SetAttribute("*type1", "target")
			function u:GetName() return self._name end
			return u
		end
		env.PlayerFrame = env.PlayerFrame or MakeUnitBtn("PlayerFrame", "player")
		env.TargetFrame = env.TargetFrame or MakeUnitBtn("TargetFrame", "target")
		env.PartyFrame = {
			MemberFrame1 = MakeUnitBtn("PartyMember1", "party1"),
			MemberFrame2 = MakeUnitBtn("PartyMember2", "party2"),
			MemberFrame3 = MakeUnitBtn("PartyMember3", "party3"),
			MemberFrame4 = MakeUnitBtn("PartyMember4", "party4"),
		}
		env.CompactPartyFrameMember1 = MakeUnitBtn("CompactPartyFrameMember1", "player")
		env.CompactPartyFrameMember2 = MakeUnitBtn("CompactPartyFrameMember2", "party1")
		env.CompactRaidFrame1 = MakeUnitBtn("CompactRaidFrame1", "raid1")
		env.NamePlate1 = MakeUnitBtn("NamePlate1", "nameplate1")

		local forbidden = MakeUnitBtn("ForbiddenUnitFrame", "party1")
		function forbidden:IsForbidden() return true end
		env.ForbiddenUnitFrame = forbidden

		local custom = MakeUnitBtn("CustomClickFrame", "party2")
		env.CustomClickFrame = custom
		env.ClickCastFrames = { [custom] = true }

		function env.CompactUnitFrame_SetUpFrame(_frame) end
		function env.hooksecurefunc(tblOrName, nameOrFn, maybeFn)
			if type(tblOrName) == "string" and type(nameOrFn) == "function" then
				local orig = env[tblOrName]
				local cb = nameOrFn
				if type(orig) == "function" then
					env[tblOrName] = function(...)
						orig(...)
						cb(...)
					end
				end
			elseif type(tblOrName) == "table" and type(nameOrFn) == "string" and type(maybeFn) == "function" then
				local orig = tblOrName[nameOrFn]
				if type(orig) == "function" then
					tblOrName[nameOrFn] = function(...)
						orig(...)
						maybeFn(...)
					end
				end
			end
		end
	end
	if opts.withTooltip then
		env.Enum.TooltipDataType = { Item = 0, Unit = 2 }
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
		env.GameTooltip._doubleLines = {}
		env.GameTooltip.AddDoubleLine = function(self, left, right, lr, lg, lb, rr, rg, rb)
			self._doubleLines[#self._doubleLines + 1] = {
				left = left, right = right,
				lr = lr, lg = lg, lb = lb,
				rr = rr, rg = rg, rb = rb,
			}
		end
		env.GameTooltip.ClearDoubleLines = function(self)
			self._doubleLines = {}
		end
		env.C_Item = env.C_Item or {}
		local itemsById = opts.itemsById or {}
		env.C_Item.GetItemInfoInstant = function(itemInfo)
			local id = tonumber(itemInfo)
			local item = id and itemsById[id]
			if not item then return nil end
			return id, item.itemType, item.itemSubType, item.equipLoc or "", nil, item.classID, item.subClassID
		end
	end
	if opts.masqueProvider then
		env.LibStub = function(name, silent)
			if name == "Masque" then return opts.masqueProvider end
			return nil
		end
	end
	function env.UnitLevel() return opts.playerLevel or 20 end
	function env.UnitName() return targetExists and "Test Mob" or nil end
	function env.UnitIsDeadOrGhost() return false end
	function env.UnitExists(u)
		if u == "target" then return targetExists end
		return true
	end
	local nameplates = opts.nameplates or {}
	function env.UnitCanAttack(_, u)
		if u == "target" then return targetExists and targetHostile end
		for _, np in ipairs(nameplates) do
			if np.unit == u then return np.hostile ~= false end
		end
		return false
	end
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
	local targetClassification = opts.targetClassification or "normal"
	local targetCastName, targetCastNotInt = nil, false
	function env.UnitCreatureType()
		if not targetExists then return nil end
		if opts.targetTypeID ~= nil then return targetType, opts.targetTypeID end
		return targetType
	end
	if opts.creatureTypes then
		env.C_CreatureInfo = {
			GetCreatureTypeInfo = function(id)
				local nm = opts.creatureTypes[id]
				if nm then return { id = id, name = nm } end
				return nil
			end,
		}
	end
	function env.UnitClassification() return targetClassification end
	function env.UnitCastingInfo(u)
		if u == "target" and targetCastName then
			return targetCastName, targetCastName, 0, now * 1000, (now + 2) * 1000, false, "cast1", targetCastNotInt
		end
		return nil
	end
	function env.UnitChannelInfo() return nil end
	function env.UnitPower() return MakeSecret(500) end
	function env.UnitPowerMax() return MakeSecret(1000) end
	function env.UnitHealth() return MakeSecret(1000) end
	function env.GetInventoryItemID() return weaponItemID end
	function env.UnitAttackSpeed()
		if weaponSpeedSecret then return MakeSecret(weaponSpeed) end
		return weaponSpeed
	end
	function env.GetMeleeHaste()
		if weaponSpeedSecret then return MakeSecret(meleeHaste) end
		return meleeHaste
	end
	function env.GetActionInfo(slot)
		local entry = actionSlots[slot]
		if not entry then return nil end
		return entry.type, entry.id
	end
	function env.GetBindingKey(cmd) return bindings[cmd] end
	function env.GetCurrentBindingSet() return 1 end
	function env.SaveBindings() end
	function env.SetBinding(key, cmd)
		if not key or key == "" then return false end
		for k, v in pairs(bindings) do
			if v == key then bindings[k] = nil end
		end
		if cmd then
			bindings[cmd] = key
		end
		return true
	end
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
		GetSpellName = function(id) return spellById[id] end,
		GetSpellTexture = function(name) return name and ("tex:" .. name) or nil end,
		IsSpellUsable = function(name)
			local noMana = opts.noManaSpells and opts.noManaSpells[name] == true or false
			if noMana then return false, true end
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
	env.C_UnitAuras = {
		GetAuraDataByIndex = function(unit, idx)
			if inCombat then error("Auras cannot be accessed when secret") end
			if unit == "player" then return playerAuras[idx] end
			return nil
		end,
		GetPlayerAuraBySpellID = function()
			if inCombat then error("Auras cannot be accessed when secret") end
			return nil
		end,
	}

	local rangeCheckEnabled = {}
	env.C_SwingTimer = {
		EnableRangeCheck = function(swingType, enabled)
			rangeCheckEnabled[swingType] = enabled
		end,
		IsTargetWithinSwingRange = function() return swingInRange end,
	}

	env.C_CooldownViewer = opts.cdmAPI or {
		GetCooldownViewerCategorySet = function() return {} end,
		GetCooldownViewerCooldownInfo = function() return nil end,
	}

	env.C_Timer = {
		After = function(delay, fn)
			timers[#timers + 1] = { at = now + delay, fn = fn, cancelled = false }
		end,
		NewTicker = function(interval, fn)
			local t = { cancelled = false }
			function t:Cancel() self.cancelled = true end
			return t
		end,
	}

	env.Settings = {
		VarType = { Boolean = "boolean", String = "string", Number = "number" },
		RegisterVerticalLayoutCategory = function(name)
			local cat = { _id = 1, GetID = function(self) return self._id end }
			local layout = { AddInitializer = function() end }
			return cat, layout
		end,
		RegisterAddOnSetting = function(cat, name, var, tbl, varType, label, default)
			local s = { _var = var, _tbl = tbl }
			function s:SetValueChangedCallback(cb) self._cb = cb end
			function s:SetValue(v) self._tbl[self._var] = v end
			return s
		end,
		CreateCheckbox = function() end,
		CreateDropdown = function() end,
		CreateControlTextContainer = function()
			return { Add = function() end, GetData = function() return {} end }
		end,
		CreateSliderOptions = function()
			return { SetLabelFormatter = function() end }
		end,
		CreateSlider = function() end,
		RegisterAddOnCategory = function() end,
		OpenToCategory = function() end,
	}

	-- Populate globals onto _G for the loaded chunks
	setmetatable(env, { __index = _G })
	env._G = env

	local ns = {}
	local files = {
		"Libs/PulseCore.lua",
		"Libs/PulseUI.lua",
		"Libs/PulseWheel.lua",
		"Libs/PulseWizard.lua",
		"Core.lua",
		"Keybinds.lua",
		"WeaponEngine.lua",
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
		"CCWheel.lua",
		"SetupWizard.lua",
		"Config.lua",
	}

	for _, file in ipairs(files) do
		local chunk, err = loadfile(file, "t", env)
		if not chunk then
			error("Failed to load " .. file .. ": " .. tostring(err))
		end
		chunk("RetPulse", ns)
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
		SetWeaponSpeedSecret = function(v) weaponSpeedSecret = v end,
		SetSwingInRange = function(v) swingInRange = v end,
		SetTargetType = function(t) targetType = t end,
		SetTargetExists = function(v) targetExists = v end,
		SetTargetClass = function(cls, isPlayer)
			targetClass = cls
			targetIsPlayer = isPlayer == true
		end,
		SetWeaponItemID = function(id) weaponItemID = id end,
		SetNameplates = function(list) nameplates = list end,
		SetTargetClassification = function(cls) targetClassification = cls end,
		SetTargetCasting = function(name, notInt)
			targetCastName = name
			targetCastNotInt = notInt == true
		end,
		SetPlayerAuras = function(list) playerAuras = list end,
		GetRangeCheckEnabled = function(st) return rangeCheckEnabled[st] end,
		MakeFrame = MakeFrame,
		MakeSecret = MakeSecret,
	}

	ctrl.Fire("ADDON_LOADED", "RetPulse")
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
-- Test cases
-------------------------------------------------------------------------------

Test("1. Non-Paladin class gating skips initialization", function()
	local c = CreateEnv({ playerClass = "WARRIOR" })
	AssertEq(c.ns.IsPaladin, false, "IsPaladin should be false for Warrior")
	AssertEq(c.ns.db, nil, "db should not be initialized for Warrior")
	local ui = c.ns:GetModule("UI")
	AssertEq(ui.frame, nil, "UI frame should not be created for Warrior")
end)

Test("2. Level 20 Ret vs Humanoid never recommends unlearned Exorcism or HoW", function()
	local c = CreateEnv({
		playerLevel = 20,
		targetType = "Humanoid",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
			["Seal of Fury"] = 1311656,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
			["Seal of Fury"] = true,
		},
	})
	c.SetCombat(true)
	-- Cast Seal of Righteousness, Judgement, Holy Strike so both are on CD and GCD is active
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast1", 20288)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast2", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast3", 678)

	local pq = c.ns:GetModule("PriorityQueue")
	local cur = pq:Evaluate()
	Assert(cur ~= "Exorcism", "Must NEVER recommend unlearned Exorcism on Humanoid, got: " .. tostring(cur))
	Assert(cur ~= "Hammer of Wrath", "Must NEVER recommend unlearned Hammer of Wrath, got: " .. tostring(cur))
	Assert(cur == "Judgement" or cur == "Holy Strike", "Fallback countdown should be Judgement or Holy Strike, got: " .. tostring(cur))
end)

Test("3. Exorcism recommended on Undead when known", function()
	local c = CreateEnv({
		playerLevel = 40,
		targetType = "Undead",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Exorcism"] = 879,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Exorcism"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 20288)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c3", 678)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	local cur = pq:Evaluate()
	AssertEq(cur, "Exorcism", "Exorcism should be recommended on Undead when J & HS are on CD")
end)

Test("4. Safety: Judgement is NEVER recommended while Seal of Fury is up", function()
	local c = CreateEnv({
		playerLevel = 20,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Fury"] = 1311656,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Fury"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 1311656) -- Seal of Fury
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	local cur = pq:Evaluate()
	Assert(cur ~= "Judgement", "Judgement must NEVER be recommended while Seal of Fury is active")
	AssertEq(cur, "Holy Strike", "Should recommend Holy Strike instead of Judgement")

	-- Put Holy Strike on CD too: fallback countdown must STILL not recommend Judgement!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 678)
	local cur2 = pq:Evaluate()
	Assert(cur2 ~= "Judgement", "Judgement must NEVER appear in countdown fallback while Seal of Fury is active")
end)

Test("5. WeaponEngine keeps last readable weaponSpeed when secret in combat", function()
	local c = CreateEnv({ weaponSpeed = 3.5 })
	local engine = c.ns:GetModule("WeaponEngine")
	AssertEq(engine.weaponSpeed, 3.5, "Initial weaponSpeed should be 3.5")
	AssertEq(engine:GetBracket(), "slow", "Initial bracket should be slow")

	c.SetCombat(true)
	c.SetWeaponSpeedSecret(true)
	c.Fire("UNIT_ATTACK_SPEED", "player")
	AssertEq(engine.weaponSpeed, 3.5, "weaponSpeed must not be wiped to nil when secret in combat")
	AssertEq(engine:GetBracket(), "slow", "Bracket must remain slow in combat")
end)

Test("6. RefreshCdm survives forbidden frames and finds BuffIconCooldownViewer child", function()
	local forbiddenFrame = {
		IsForbidden = function() return true end,
		GetChildren = function() error("forbidden!") end,
	}
	setmetatable(forbiddenFrame, {
		__index = function(_, k)
			if k == "IsForbidden" then return function() return true end end
			error("attempt to index forbidden frame: " .. tostring(k))
		end,
	})

	local cdmChild = {
		cooldownID = 42,
		IsForbidden = function() return false end,
		itemData = {
			cooldownID = 42,
			auraDataCached = { applications = 2, expirationTime = 1015 },
		},
	}

	local c = CreateEnv({
		cdmAPI = {
			GetCooldownViewerCategorySet = function(cat)
				if cat == 0 then return { 42 } end
				return {}
			end,
			GetCooldownViewerCooldownInfo = function(id)
				if id == 42 then return { spellID = 1310735 } end
				return nil
			end,
		},
	})

	local viewer = c.MakeFrame("Frame")
	viewer._children = { forbiddenFrame, cdmChild }
	c.env.BuffIconCooldownViewer = viewer

	local tracker = c.ns:GetModule("CombatTracker")
	tracker:RefreshCdm()
	Assert(tracker.cdmReport:find("ok=true") ~= nil, "cdmReport should be ok=true, got: " .. tostring(tracker.cdmReport))
	AssertEq(#tracker.cdmFrames, 1, "Should find the 1 Cooldown Manager frame")
	AssertEq(tracker:ReadCdmEchoes(), 2, "Should read 2 echoes from Cooldown Manager frame")
end)

Test("7. IsInSwingRange updates dynamically without changing targets", function()
	local c = CreateEnv({ swingInRange = false })
	local tracker = c.ns:GetModule("CombatTracker")
	AssertEq(tracker:IsInSwingRange(), false, "Initially out of melee range")

	c.SetSwingInRange(true)
	c.Advance(0.2)
	AssertEq(tracker:IsInSwingRange(), true, "Should update to in-range once player closes distance")
end)

Test("8. Unsealed Wrath echoes: miss ignored, weapon swap clears, 3 stacks triggers twist", function()
	local c = CreateEnv({
		playerLevel = 60,
		weaponSpeed = 3.6,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetCombat(true)

	-- Cast primary seal (Seal of Command for slow 3.6 weapon)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20375)
	c.Advance(1.6)

	-- Swing 1: lands -> 1 echo
	c.Fire("PLAYER_SWING", 3.6, 0)
	-- Duplicate mid-cycle swing must be rejected
	c.Advance(0.5)
	c.Fire("PLAYER_SWING", 3.6, 0)
	AssertEq(tracker.swingRejected, 1, "Mid-cycle duplicate swing should be rejected")
	c.Advance(0.5) -- > MISS_WINDOW
	AssertEq(tracker:GetEchoes(), 1, "1st landed swing -> 1 echo")

	-- Swing 2: missed (DODGE) -> still 1 echo
	c.Advance(3.0)
	c.Fire("PLAYER_SWING", 3.6, 0)
	c.Advance(0.1)
	c.Fire("UNIT_COMBAT", "target", "DODGE")
	c.Advance(1.0)
	AssertEq(tracker:GetEchoes(), 1, "Dodged swing must not add an echo")

	-- Swings 3 & 4: land -> 3 echoes
	c.Advance(3.0)
	c.Fire("PLAYER_SWING", 3.6, 0)
	c.Advance(1.0)
	AssertEq(tracker:GetEchoes(), 2, "2 echoes")

	c.Advance(3.0)
	c.Fire("PLAYER_SWING", 3.6, 0)
	c.Advance(1.0)
	AssertEq(tracker:GetEchoes(), 3, "3 echoes")

	-- Remaining swing time is 2.6s (> 1.75s): Judgement (off-GCD) & Holy Strike fire first,
	-- with the Seal Swap queued right behind them; once they are on CD, secondary seal fires!
	AssertEq(pq:Evaluate(), "Judgement", "Off-GCD Judgement must fire before Seal Swap")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	local curBeforeSwap, nxtBeforeSwap = pq:Evaluate()
	AssertEq(curBeforeSwap, "Holy Strike", "With 2.6s swing window left, Holy Strike fires before non-imminent Seal Swap")
	AssertEq(nxtBeforeSwap, "Seal of Righteousness", "NEXT slot previews the upcoming Seal Swap right after Holy Strike")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	-- During the 1.5s GCD after Holy Strike, HUD previews the pending Seal Swap (not 10s HS CD)
	AssertEq(pq:Evaluate(), "Seal of Righteousness", "During GCD at 3 echoes, upcoming preview shows pending Seal Swap")
	c.Advance(1.6) -- GCD done, 1.0s left before swing (imminent!) -> SWAP NOW!
	local cur = pq:Evaluate()
	AssertEq(cur, "Seal of Righteousness", "At 3 echoes when ready, must recommend secondary seal even with <1.5s to swing")

	-- Weapon swap wipes echoes
	c.SetWeaponItemID(999999)
	c.Fire("UNIT_INVENTORY_CHANGED", "player")
	AssertEq(tracker:GetEchoes(), 0, "Main-hand weapon swap must clear all echoes")
end)

Test("9. Keybinds module scans action bars and formats short labels", function()
	local c = CreateEnv({
		actionSlots = {
			[1] = { type = "spell", id = 20271 }, -- Judgement
			[2] = { type = "spell", id = 678 },   -- Holy Strike
			[61] = { type = "spell", id = 20288 }, -- Seal of Righteousness
		},
		bindings = {
			ACTIONBUTTON1 = "SHIFT-1",
			ACTIONBUTTON2 = "MOUSEWHEELDOWN",
			MULTIACTIONBAR1BUTTON1 = "CTRL-R",
		},
	})
	local kb = c.ns:GetModule("Keybinds")
	AssertEq(kb:GetForSpell("Judgement"), "S1", "SHIFT-1 -> S1")
	AssertEq(kb:GetForSpell("Holy Strike"), "MWD", "MOUSEWHEELDOWN -> MWD")
	AssertEq(kb:GetForSpell("Seal of Righteousness"), "CR", "CTRL-R -> CR")
end)

Test("10. UI visibility modes, unlock reveal, and single enabled state", function()
	local c = CreateEnv({ inCombat = false, targetExists = false })
	local ui = c.ns:GetModule("UI")
	AssertEq(c.ns.db.visibility, "combat", "Default visibility is combat")
	AssertEq(ui.frame:IsShown(), false, "Hidden out of combat by default")

	-- Combat starts -> HUD shows immediately
	c.SetCombat(true)
	AssertEq(ui.frame:IsShown(), true, "HUD must show immediately on PLAYER_REGEN_DISABLED")

	-- Combat ends -> fades out and hides
	c.SetCombat(false)
	ui:StepFade(1.0)
	AssertEq(ui.frame:IsShown(), false, "HUD hides after fade-out")

	-- Slash /rp unlock reveals HUD even out of combat
	c.ns:HandleSlash("unlock")
	AssertEq(ui.frame:IsShown(), true, "Unlocking must reveal HUD for placement")

	-- Addon compartment toggle disables cleanly via ns.db.enabled
	c.ns.ToggleVisibility()
	AssertEq(c.ns.db.enabled, false, "ToggleVisibility toggles ns.db.enabled")
	AssertEq(ui.frame:IsShown(), false, "Disabling hides HUD immediately")
end)

Test("11. Trace defaults off and flushes on PLAYER_LOGOUT", function()
	local c = CreateEnv({})
	AssertEq(c.ns.db.traceEnabled, false, "traceEnabled should default to false")
	AssertEq(c.ns.db.logEnabled, false, "logEnabled should default to false")

	c.ns:HandleSlash("trace on")
	local trace = c.ns:GetModule("Trace")
	AssertEq(trace.enabled, true, "trace should start on /rp trace on")
	c.Fire("PLAYER_LOGOUT")
	Assert(c.ns.db.traceLog and #c.ns.db.traceLog > 0, "PLAYER_LOGOUT must flush traceLog to SavedVariables")
end)

Test("12. Cooldown swipe matches spell cooldown (10s), never weapon swing speed (2.87s)", function()
	local c = CreateEnv({
		playerLevel = 20,
		weaponSpeed = 2.87,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288) -- Seal of Righteousness
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 2.87, 0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 20271) -- Judgement (10s CD)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 678)   -- Holy Strike (10s CD)

	local ui = c.ns:GetModule("UI")
	ui:Refresh()

	AssertEq(ui.cooldown:IsShown(), true, "Cooldown swipe should be shown while waiting on spell CD")
	AssertEq(ui.cooldown._cdDur, 10, "Cooldown swipe duration must match spell cooldown (10s), not swing (2.87s)")
	AssertEq(ui.swingBar:IsShown(), true, "Swing timer bar should be shown on the Command Plate")
	Assert(ui.dial ~= nil, "Main icon hub frame should exist")
	Assert(ui.swingRing ~= nil, "Swing bar alias should exist")
end)

Test("13. NEXT spell preview populates when current is ready or on cooldown", function()
	local c = CreateEnv({
		playerLevel = 20,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = false, -- not usable until seal is cast
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetCombat(true)

	-- No seal up: current = Seal of Righteousness, next = Judgement (or Holy Strike)
	local cur, nxt = pq:Evaluate()
	AssertEq(cur, "Seal of Righteousness", "Missing seal should be current")
	Assert(nxt == "Judgement" or nxt == "Holy Strike", "Next should preview upcoming combat spell, got: " .. tostring(nxt))

	-- Cast Seal, then Judgement (10s CD), advance 2s, cast Holy Strike (10s CD):
	-- Judgement comes up first (8s left), Holy Strike is second (10s left)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 20271)
	c.Advance(2.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 678)

	local cur2, nxt2 = pq:Evaluate()
	AssertEq(cur2, "Judgement", "Judgement should be soonest off CD")
	AssertEq(nxt2, "Holy Strike", "Holy Strike should be shown in NEXT slot")
end)

Test("14. Execute (HoW) > AoE (Consecration/Holy Wrath) > Holy Strike > Holy Shock", function()
	local c = CreateEnv({
		playerLevel = 60,
		targetType = "Undead",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Wrath"] = 24275,
			["Consecration"] = 26573,
			["Holy Wrath"] = 2812,
			["Holy Shock"] = 20473,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Wrath"] = true,
			["Consecration"] = true,
			["Holy Wrath"] = true,
			["Holy Shock"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288) -- Seal
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271) -- Judgement on CD

	-- Hammer of Wrath must beat Holy Strike in execute range
	local cur1 = pq:Evaluate()
	AssertEq(cur1, "Hammer of Wrath", "Hammer of Wrath should outrank Holy Strike when usable")

	-- Put HoW on CD, enable AoE -> Consecration must beat Holy Strike
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 24275)
	c.Advance(1.6)
	c.ns.db.aoe = true
	local cur2 = pq:Evaluate()
	AssertEq(cur2, "Consecration", "Consecration should outrank Holy Strike when AoE is enabled")

	-- Put Consecration on CD -> Holy Wrath on Undead should beat Holy Strike
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 26573)
	c.Advance(1.6)
	local cur3 = pq:Evaluate()
	AssertEq(cur3, "Holy Wrath", "Holy Wrath should be recommended on Undead packs in AoE")

	-- Put Holy Wrath & Holy Strike on CD (and refresh HoW CD) -> Holy Shock fills when known
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "w1", 2812)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h2", 24275)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Advance(1.6)
	local cur4 = pq:Evaluate()
	AssertEq(cur4, "Holy Shock", "Holy Shock should fill when talented and other spells are on CD")
end)

Test("15. Swing range uses C_SwingTimer.EnableRangeCheck and PLAYER_SWING_RANGE_UPDATE", function()
	local c = CreateEnv({ swingInRange = true })
	local tracker = c.ns:GetModule("CombatTracker")

	AssertEq(c.GetRangeCheckEnabled(0), true, "MainHand range check should be enabled on login")

	-- Event pushes out-of-range immediately without waiting for TTL
	c.Fire("PLAYER_SWING_RANGE_UPDATE", 0, false, true)
	AssertEq(tracker:IsInSwingRange(), false, "PLAYER_SWING_RANGE_UPDATE(false, true) sets out of range")

	-- Event pushes back in-range immediately
	c.Fire("PLAYER_SWING_RANGE_UPDATE", 0, true, true)
	AssertEq(tracker:IsInSwingRange(), true, "PLAYER_SWING_RANGE_UPDATE(true, true) sets in range")

	-- checksRange == false must NOT overwrite range with false (per SwingTimerDocumentation.lua)
	c.Fire("PLAYER_SWING_RANGE_UPDATE", 0, false, false)
	AssertEq(tracker:IsInSwingRange(), true, "checksRange=false must not mark target out of range")
end)

Test("16. Cooldown swipe uses C_Spell.GetSpellCooldownDuration via SetCooldownFromDurationObject", function()
	local fakeDurationObj = { __durationObject = true, id = "judgement_cd" }
	local c = CreateEnv({
		playerLevel = 20,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
		},
		cooldownDurations = {
			["Judgement"] = fakeDurationObj,
		},
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)

	local ui = c.ns:GetModule("UI")
	ui:Refresh()

	AssertEq(ui.cooldown:IsShown(), true, "Cooldown frame should be shown")
	AssertEq(ui.cooldown._cdDurObj, fakeDurationObj, "Should pass server LuaDurationObject directly to SetCooldownFromDurationObject")
	AssertEq(ui.cooldown._clearIfZero, true, "Should pass clearIfZero=true")
end)

Test("17. Low mana detection uses insufficientPower from C_Spell.IsSpellUsable", function()
	local c = CreateEnv({
		playerLevel = 20,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
		},
		noManaSpells = {
			["Holy Strike"] = true,
		},
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271) -- Judgement on CD, Holy Strike OOM

	local pq = c.ns:GetModule("PriorityQueue")
	local cur = pq:Evaluate()
	AssertEq(cur, "Holy Strike", "OOM ready spell should still surface as current when nothing else is ready")
	AssertEq(pq.currentNoMana, true, "PriorityQueue should flag currentNoMana=true")

	local ui = c.ns:GetModule("UI")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "Low mana", "HUD status line should display 'Low mana'")
end)

Test("18. Secret-safe mana bar passes raw UnitPower/UnitPowerMax straight to StatusBar", function()
	local c = CreateEnv({ inCombat = true })
	local ui = c.ns:GetModule("UI")
	c.SetCombat(true)
	ui:Refresh()

	Assert(ui.manaBar ~= nil, "UI should create a manaBar StatusBar")
	AssertEq(ui.manaBar:IsShown(), true, "manaBar should be shown in combat")
	Assert(c.env.issecretvalue(ui.manaBar._val), "manaBar should accept raw secret UnitPower without Lua arithmetic")
	Assert(c.env.issecretvalue(ui.manaBar._max), "manaBar should accept raw secret UnitPowerMax without Lua arithmetic")
	AssertEq(c.ns.db.lastError, nil, "Secret-safe mana bar must produce zero errors")
end)

Test("19. Proc detection via SPELL_ACTIVATION_OVERLAY_GLOW_SHOW bumps spell to top with PROC! status", function()
	local c = CreateEnv({
		playerLevel = 40,
		targetType = "Humanoid",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Exorcism"] = 879,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Exorcism"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271) -- Judgement on CD

	-- Exorcism procs via Blizzard SpellActivationOverlay glow
	c.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 879)

	local tracker = c.ns:GetModule("CombatTracker")
	AssertEq(tracker:IsSpellGlowing("Exorcism"), true, "Exorcism should be tracked as glowing")

	local pq = c.ns:GetModule("PriorityQueue")
	local cur = pq:Evaluate()
	AssertEq(cur, "Exorcism", "Glowing proc spell should take priority over Holy Strike")
	AssertEq(pq.currentIsProc, true, "PriorityQueue should flag currentIsProc=true")

	local ui = c.ns:GetModule("UI")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "PROC!", "HUD status should show PROC!")

	c.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 879)
	AssertEq(tracker:IsSpellGlowing("Exorcism"), false, "Glow hide should clear proc state")
end)

Test("20. Auto-AoE senses >= 2 hostile melee nameplates and switches to Consecration automatically", function()
	local c = CreateEnv({
		playerLevel = 30,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Consecration"] = 26573,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Consecration"] = true,
			["Seal of Righteousness"] = true,
		},
		nameplates = {
			{ unit = "nameplate1", hostile = true, inCombat = true, inRange = true },
			{ unit = "nameplate2", hostile = true, inCombat = true, inRange = true },
		},
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271) -- Judgement on CD

	local tracker = c.ns:GetModule("CombatTracker")
	AssertEq(tracker:GetMeleeEnemyCount(), 2, "Should count 2 hostile in-combat melee nameplates")

	-- Manual aoe is OFF, but autoAoe is ON by default -> Consecration should outrank Holy Strike
	AssertEq(c.ns.db.aoe, false, "Manual aoe flag is off")
	local pq = c.ns:GetModule("PriorityQueue")
	AssertEq(pq:Evaluate(), "Consecration", "Auto-AoE should recommend Consecration with 2+ melee enemies")

	-- Drop down to 1 enemy -> returns to single-target Holy Strike
	c.SetNameplates({ { unit = "nameplate1", hostile = true, inCombat = true, inRange = true } })
	c.Advance(0.3)
	AssertEq(tracker:GetMeleeEnemyCount(), 1, "Should update to 1 melee enemy")
	AssertEq(pq:Evaluate(), "Holy Strike", "Should return to Holy Strike with 1 enemy")
end)

Test("21. Interrupt sensing recommends Hammer of Justice when target casts an interruptible spell", function()
	local c = CreateEnv({
		playerLevel = 20,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Seal of Righteousness"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)

	-- Target starts casting an interruptible spell
	c.SetTargetCasting("Fireball", false)
	c.Fire("UNIT_SPELLCAST_START", "target", "e1", 133)

	local pq = c.ns:GetModule("PriorityQueue")
	local cur = pq:Evaluate()
	AssertEq(cur, "Hammer of Justice", "Should recommend Hammer of Justice to interrupt enemy cast")
	AssertEq(pq.currentIsInterrupt, true, "PriorityQueue should flag currentIsInterrupt=true")

	local ui = c.ns:GetModule("UI")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "INTERRUPT", "HUD status should show INTERRUPT")

	-- Cast stops -> returns to normal rotation (Judgement)
	c.SetTargetCasting(nil, false)
	c.Fire("UNIT_SPELLCAST_STOP", "target", "e1", 133)
	AssertEq(pq:Evaluate(), "Judgement", "Should return to Judgement once enemy cast stops")
end)

Test("22. Boss/Elite opener recommends Seal of the Crusader -> Judgement once per target, skipped on normal mobs", function()
	local c = CreateEnv({
		playerLevel = 60,
		targetClassification = "worldboss",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
			["Seal of the Crusader"] = 21082,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
			["Seal of the Crusader"] = true,
		},
	})
	c.SetCombat(true)
	c.ns.db.crusaderBossOnly = false
	local pq = c.ns:GetModule("PriorityQueue")

	-- On worldboss with no Crusader judged yet: recommend Seal of the Crusader
	AssertEq(pq:Evaluate(), "Seal of the Crusader", "Should open with Seal of the Crusader on boss")

	-- Cast Seal of the Crusader -> next recommend Judgement
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 21082)
	c.Advance(1.6)
	AssertEq(pq:Evaluate(), "Judgement", "Should Judge Seal of the Crusader on boss")

	-- Cast Judgement -> Crusader debuff is now tracked as active on this boss; swap to normal primary seal!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	AssertEq(pq:Evaluate(), "Seal of Righteousness", "After judging Crusader, should switch to primary DPS seal")

	-- Normal mob: never recommends Seal of the Crusader
	c.SetTargetClassification("normal")
	c.Fire("PLAYER_TARGET_CHANGED")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "clear", 20288)
	c.Advance(1.6)
	local curNormal = pq:Evaluate()
	Assert(curNormal ~= "Seal of the Crusader", "Must not recommend Seal of the Crusader on normal mobs")
end)

Test("23. Missing seal during active GCD previews primary seal instead of flashing long spell CD", function()
	local c = CreateEnv({
		playerLevel = 21,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = false, -- no seal up
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	c.SetCombat(true)
	-- Cast Holy Strike while no seal is active -> GCD is active (~1.5s), HS is on 10s CD
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Advance(0.5) -- 1.0s left on GCD

	local pq = c.ns:GetModule("PriorityQueue")
	local cur = pq:Evaluate()
	AssertEq(cur, "Seal of Righteousness", "During GCD with no seal up, must preview primary seal instead of Holy Strike")
	Assert(pq.countdown and pq.countdown <= 1.1, "Countdown should reflect remaining GCD (~1.0s), got: " .. tostring(pq.countdown))
end)

Test("24. TalentAdvisor computes exact next talent and 51-point targets for DPS and Leveling presets", function()
	local c = CreateEnv({})
	local talents = c.ns:GetModule("Talents")
	Assert(talents ~= nil, "Talents module should exist")

	-- Fresh character (0 points): DPS preset starts with Benediction, Leveling starts with Deflection
	local planDps = talents:ComputePlan({}, "dps")
	AssertEq(planDps.totalPoints, 51, "DPS build should have exactly 51 points")
	AssertEq(planDps.nextTalent, "Benediction", "DPS build starts with Benediction")
	AssertEq(planDps.targets["Unsealed Wrath"], 1, "DPS build includes Unsealed Wrath (1/1)")
	AssertEq(planDps.targets["Seal of Command"], 1, "DPS build includes Seal of Command (1/1)")
	AssertEq(planDps.targets["Improved Seals"], 5, "DPS build includes Improved Seals (5/5)")
	AssertEq(planDps.targets["Divine Intellect"], 5, "DPS build includes Divine Intellect (5/5)")
	AssertEq(planDps.targets["Precision"], 3, "DPS build includes Precision (3/3)")
	AssertEq(planDps.targets["Deflection"], 1, "DPS build includes Deflection filler (1/5)")
	AssertEq(planDps.targets["Vindication"], nil, "DPS build omits nerfed Vindication")

	-- After 5/5 Benediction and 1/3 Conviction -> next must be Conviction
	local planMid = talents:ComputePlan({ ["Benediction"] = 5, ["Conviction"] = 1 }, "dps")
	AssertEq(planMid.nextTalent, "Conviction", "Should recommend 2nd rank of Conviction")
	AssertEq(planMid.investedInBuild, 6, "Should count 6 invested points")

	-- Leveling preset starts with Deflection
	local planLvl = talents:ComputePlan({}, "leveling")
	AssertEq(planLvl.totalPoints, 51, "Leveling build should have exactly 51 points")
	AssertEq(planLvl.nextTalent, "Deflection", "Leveling build starts with Deflection")
	AssertEq(planLvl.targets["Benediction"], 1, "Leveling build includes Benediction filler (1/5)")
	AssertEq(planLvl.targets["Divine Intellect"], 5, "Leveling build includes Divine Intellect (5/5)")
	AssertEq(planLvl.targets["Precision"], 3, "Leveling build includes Precision (3/3)")
	AssertEq(planLvl.targets["Vindication"], nil, "Leveling build omits nerfed Vindication")

	-- Verified Forever 16001 IDs for Protection 12/8/31 talents
	AssertEq(talents.TALENT_IDS["Divine Intellect"].spellID, 20257, "Divine Intellect spellID")
	AssertEq(talents.TALENT_IDS["Divine Intellect"].defID, 134827, "Divine Intellect defID")
	AssertEq(talents.TALENT_IDS["Divine Intellect"].nodeID, 105332, "Divine Intellect nodeID")
	AssertEq(talents.TALENT_IDS["Precision"].spellID, 20189, "Precision spellID")
	AssertEq(talents.TALENT_IDS["Precision"].defID, 135163, "Precision defID")
	AssertEq(talents.TALENT_IDS["Precision"].nodeID, 105638, "Precision nodeID")
end)

Test("25. TalentAdvisor attaches RP NEXT badge on PlayerSpellsFrame.TalentsFrame without overlapping Zygor", function()
	local c = CreateEnv({})
	local talents = c.ns:GetModule("Talents")

	local btnBenediction = c.MakeFrame("Button")
	btnBenediction.nodeInfo = { ranksPurchased = 0, maxRanks = 5, entryIDs = { 101 } }
	btnBenediction.CanAfford = function() return true end

	local btnJudgement = c.MakeFrame("Button")
	btnJudgement.nodeInfo = { ranksPurchased = 0, maxRanks = 2, entryIDs = { 102 } }
	btnJudgement.CanAfford = function() return false end

	local btnPursuit = c.MakeFrame("Button")
	btnPursuit.nodeInfo = { ranksPurchased = 2, maxRanks = 2, entryIDs = { 103 } }
	btnPursuit.CanAfford = function() return false end

	local talentsFrame = c.MakeFrame("Frame")
	talentsFrame._shown = true
	talentsFrame.IsVisible = function() return true end
	talentsFrame.configurationInfo = { ID = 1 }
	talentsFrame.nodeIDToButton = { [1] = btnBenediction, [2] = btnJudgement, [3] = btnPursuit }
	c.env.PlayerSpellsFrame = { TalentsFrame = talentsFrame }

	c.env.C_Traits = {
		GetEntryInfo = function(_, entryID) return { definitionID = entryID } end,
		GetDefinitionInfo = function(defID)
			if defID == 101 then return { spellID = 9001 } end
			if defID == 102 then return { spellID = 9002 } end
			return { spellID = 9003 }
		end,
	}
	local origGetSpellInfo = c.env.C_Spell.GetSpellInfo
	c.env.C_Spell.GetSpellInfo = function(id)
		if id == 9001 then return { name = "Benediction" } end
		if id == 9002 then return { name = "Improved Judgement" } end
		if id == 9003 then return { name = "Pursuit of Justice" } end
		return origGetSpellInfo(id)
	end

	talents:RefreshOverlay()
	local overlayNext = talents.activeOverlays["Benediction"]
	local overlayPlanned = talents.activeOverlays["Improved Judgement"]
	local overlayDone = talents.activeOverlays["Pursuit of Justice"]

	Assert(overlayNext ~= nil, "Should attach RP overlay to next recommended talent")
	AssertEq(overlayNext.badgeText:GetText(), "RP NEXT", "Next talent badge must be clearly branded 'RP NEXT'")
	Assert(overlayPlanned ~= nil, "Should attach RP overlay to future planned talent")
	AssertEq(overlayPlanned.badgeText:GetText(), "RP 0/2", "Planned talent badge must show 'RP 0/2'")
	Assert(overlayDone ~= nil, "Should attach RP checkmark overlay to completed talent in build")
	Assert(overlayDone.badgeText:GetText():find("ReadyCheck%-Ready") ~= nil, "Completed badge must render WoW native checkmark icon")
end)

Test("25b. TalentAdvisor overlays stay parented under TalentsFrame (not UIParent) so badges stay visible", function()
	-- Regression guard for 3681140: parenting badges to UIParent puts them behind
	-- PlayerSpellsFrame, so leveling/DPS recommendations vanish even though the plan
	-- still computes correctly.
	local c = CreateEnv({})
	local talents = c.ns:GetModule("Talents")

	local btnBenediction = c.MakeFrame("Button")
	btnBenediction.nodeInfo = { ranksPurchased = 0, maxRanks = 5, entryIDs = { 101 } }
	btnBenediction._level = 120

	local talentsFrame = c.MakeFrame("Frame")
	talentsFrame._shown = true
	talentsFrame._level = 100
	talentsFrame.IsVisible = function() return true end
	talentsFrame.configurationInfo = { ID = 1 }
	talentsFrame.nodeIDToButton = { [1] = btnBenediction }
	c.env.PlayerSpellsFrame = { TalentsFrame = talentsFrame }

	c.env.C_Traits = {
		GetEntryInfo = function(_, entryID) return { definitionID = entryID } end,
		GetDefinitionInfo = function() return { spellID = 9001 } end,
	}
	c.env.C_Spell.GetSpellInfo = function(id)
		if id == 9001 then return { name = "Benediction" } end
		return nil
	end

	talents:RefreshOverlay()
	Assert(talents.overlayRoot ~= nil, "Overlay root must exist after refresh")
	AssertEq(talents.overlayRoot:GetParent(), talentsFrame, "Overlay root must be parented to TalentsFrame, not UIParent")
	Assert(talents.overlayRoot ~= c.env.UIParent, "Overlay root must not be UIParent itself")
	Assert(talents.activeOverlays["Benediction"] ~= nil, "RP NEXT badge must still attach")
	AssertEq(talents.activeOverlays["Benediction"]:GetParent(), talents.overlayRoot, "Badge frames live under the TalentsFrame overlay root")
end)

Test("26. Passive out-of-combat seal display dims icon and shows 'Active' status", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	c.ns.db.visibility = "always"
	c.SetPlayerAuras({ { name = "Seal of Righteousness", spellId = 20288, sourceUnit = "player", expirationTime = 1000 + 30 * 60 } })
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(5.0)

	local ui = c.ns:GetModule("UI")
	ui:Refresh()

	Assert(ui.status:GetText():find("^Active") ~= nil, "Passive seal status should start with 'Active', got: " .. tostring(ui.status:GetText()))
	Assert(ui.mainIcon:GetAlpha() < 0.7, "Passive seal icon should be dimmed to distinguish from cast prompts")
end)

Test("27. Missing Blessing reminder surfaces Blessing of Kings out of combat and clears when buffed", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19834,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Blessing of Might"] = true,
			["Seal of Righteousness"] = true,
		},
		playerAuras = {},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local ui = c.ns:GetModule("UI")

	-- No blessing active out of combat -> suggests Blessing of Kings and shows HUD
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Kings", "Auto mode should prefer Blessing of Kings over Might")
	ui:Refresh()
	AssertEq(ui.frame:IsShown(), true, "HUD should reveal out of combat when a Blessing is missing")
	AssertEq(ui.label:GetText(), "Blessing of Kings", "HUD should show Blessing of Kings")
	AssertEq(ui.status:GetText(), "BUFF MISSING", "HUD status should show BUFF MISSING")

	-- Buff applied by player -> reminder clears and HUD fades out
	c.SetPlayerAuras({ { name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 } })
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetMissingBlessing(), nil, "Missing blessing should clear once Blessing of Kings is active")
	ui:Refresh()
	ui:StepFade(1.0)
	AssertEq(ui.frame:IsShown(), false, "HUD should hide again once Blessing is active in combat-only mode")
end)

Test("28. Missing Paladin Aura reminder surfaces Retribution Aura out of combat and clears when any Aura is up", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Retribution Aura"] = 7294,
			["Devotion Aura"] = 465,
			["Blessing of Kings"] = 20217,
		},
		usableSpells = {
			["Retribution Aura"] = true,
			["Devotion Aura"] = true,
			["Blessing of Kings"] = true,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local ui = c.ns:GetModule("UI")

	-- Blessing is up, but NO Aura -> suggests Retribution Aura with AURA MISSING
	AssertEq(tracker:GetMissingAura(), "Retribution Aura", "Should recommend Retribution Aura when no Aura is active")
	ui:Refresh()
	AssertEq(ui.frame:IsShown(), true, "HUD should reveal out of combat when Paladin Aura is missing")
	AssertEq(ui.label:GetText(), "Retribution Aura", "HUD should show Retribution Aura")
	AssertEq(ui.status:GetText(), "AURA MISSING", "HUD status should show AURA MISSING")

	-- Any Aura active (e.g. Devotion Aura) -> reminder clears
	c.SetPlayerAuras({
		{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
		{ name = "Devotion Aura", spellId = 465, sourceUnit = "player", expirationTime = 0 },
	})
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetMissingAura(), nil, "Any active Paladin Aura should satisfy the reminder")
	ui:Refresh()
	ui:StepFade(1.0)
	AssertEq(ui.frame:IsShown(), false, "HUD should hide once both Blessing and Aura are active")
end)

Test("29. Another Paladin's Blessing of Wisdom does not suppress your own Blessing reminder", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19834,
			["Blessing of Wisdom"] = 19850,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Blessing of Might"] = true,
			["Blessing of Wisdom"] = true,
		},
		playerAuras = {
			-- Buffed by another Paladin, NOT by player!
			{ name = "Blessing of Wisdom", spellId = 19850, sourceUnit = "party1", expirationTime = 4600 },
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Kings", "Should still suggest your own Blessing (Kings) when only another Paladin's Wisdom is up")

	-- If another Paladin gave Kings, suggest Might instead (don't overwrite Kings!)
	c.SetPlayerAuras({
		{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "party1", expirationTime = 4600 },
	})
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Might", "Should skip Kings from another Paladin and suggest Might")

	-- Once player casts their own Might -> reminder clears
	c.SetPlayerAuras({
		{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "party1", expirationTime = 4600 },
		{ name = "Blessing of Might", spellId = 19834, sourceUnit = "player", expirationTime = 4600 },
	})
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetMissingBlessing(), nil, "Reminder clears once player has their own Blessing active")
end)

Test("30. Another Paladin's Devotion Aura does not suppress your own Aura reminder", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Retribution Aura"] = 7294,
			["Devotion Aura"] = 465,
			["Blessing of Kings"] = 20217,
		},
		usableSpells = {
			["Retribution Aura"] = true,
			["Devotion Aura"] = true,
			["Blessing of Kings"] = true,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
			-- Devotion Aura from another Paladin, player has NO Aura of their own!
			{ name = "Devotion Aura", spellId = 465, sourceUnit = "party1", expirationTime = 0 },
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	AssertEq(tracker:GetMissingAura(), "Retribution Aura", "Another Paladin's Devotion Aura must not suppress your own Retribution Aura")

	-- If another Paladin already runs Retribution Aura, suggest Devotion Aura instead of duplicating
	c.SetPlayerAuras({
		{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
		{ name = "Retribution Aura", spellId = 7294, sourceUnit = "party1", expirationTime = 0 },
	})
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetMissingAura(), "Devotion Aura", "Should skip Retribution Aura from another Paladin and suggest Devotion Aura")

	-- Once player activates their own Aura -> reminder clears
	c.SetPlayerAuras({
		{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
		{ name = "Retribution Aura", spellId = 7294, sourceUnit = "party1", expirationTime = 0 },
		{ name = "Devotion Aura", spellId = 465, sourceUnit = "player", expirationTime = 0 },
	})
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetMissingAura(), nil, "Reminder clears once player has their own Aura active")
end)

Test("31. Always-visible mode softly fades HUD out of combat and restores full alpha on combat start", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Retribution Aura"] = 7294,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Retribution Aura"] = true,
			["Seal of Righteousness"] = true,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 },
		},
	})
	c.ns.db.visibility = "always"
	local ui = c.ns:GetModule("UI")
	ui:Refresh()
	ui:StepFade(1.0)

	AssertEq(ui.frame:IsShown(), true, "HUD stays shown in always mode")
	Assert(ui.frame:GetAlpha() <= 0.45 and ui.frame:GetAlpha() >= 0.25,
		"Out-of-combat always-mode HUD should be softly faded (~0.38), got: " .. tostring(ui.frame:GetAlpha()))

	-- Entering combat immediately targets full opacity (1.0)
	c.SetCombat(true)
	ui:StepFade(1.0)
	AssertEq(ui.frame:GetAlpha(), 1, "HUD must return to full alpha (1.0) in combat")
end)

Test("32. Learned cooldowns persist in RetPulseDB and reset on talent or gear changes", function()
	local c1 = CreateEnv({
		knownSpells = { ["Judgement"] = 20271, ["Seal of Righteousness"] = 20288 },
		usableSpells = { ["Judgement"] = true, ["Seal of Righteousness"] = true },
	})
	c1.SetCombat(true)
	c1.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c1.Advance(8.0) -- Improved Judgement 2/2 -> 8s cooldown
	c1.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j2", 20271)

	AssertEq(c1.ns.db.learnedCooldowns["Judgement"], 8.0, "Learned 8s Judgement CD should be stored in RetPulseDB")

	-- Simulate /reload with the same SavedVariables
	local c2 = CreateEnv({
		savedDB = c1.ns.db,
		knownSpells = { ["Judgement"] = 20271, ["Seal of Righteousness"] = 20288 },
		usableSpells = { ["Judgement"] = true, ["Seal of Righteousness"] = true },
	})
	local pq2 = c2.ns:GetModule("PriorityQueue")
	c2.SetCombat(true)
	c2.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j3", 20271)
	AssertEq(pq2.cdDuration["Judgement"], 8.0, "Persisted 8s CD should apply immediately on first cast after /reload")

	-- Gear swap (e.g. unequipping a set bonus) resets learned cooldowns
	c2.Fire("PLAYER_EQUIPMENT_CHANGED")
	AssertEq(c2.ns.db.learnedCooldowns["Judgement"], nil, "Equipment change should clear learned cooldowns")
end)

Test("33. WeaponEngine strips melee haste to classify base weapon speed (e.g. 3.30s sword under 15% Warchief's Blessing)", function()
	local c = CreateEnv({
		weaponSpeed = 3.30 / 1.15, -- ~2.8696s hasted attack speed
		meleeHaste = 15,
		knownSpells = {
			["Judgement"] = 20271,
			["Seal of Righteousness"] = 20288,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Seal of Righteousness"] = true,
			["Seal of Command"] = true,
		},
	})
	local engine = c.ns:GetModule("WeaponEngine")
	AssertEq(engine.weaponSpeed, 3.3, "Base weapon speed should be restored to 3.30s despite 15% melee haste")
	AssertEq(engine:GetBracket(), "slow", "3.30s weapon under Warchief's Blessing must stay in slow bracket")
	local rot = engine:GetRotation()
	AssertEq(rot.primary, "Seal of Command", "Slow 3.30s weapon with SoC talent must recommend Seal of Command")
end)

Test("34. Seal swap makes the first swing the detonation swing (swingsWithSeal 3+1, not 3+2)", function()
	local c = CreateEnv({})
	c.ns.db.twistWithoutTalent = true
	local tracker = c.ns:GetModule("CombatTracker")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 20288) -- Righteousness
	tracker:CountEcho()
	tracker:CountEcho()
	tracker:CountEcho()
	AssertEq(tracker.swingsWithSeal, 3, "Three swings in the primary seal")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b", 1311656) -- Fury
	AssertEq(tracker.swingsWithSeal, 0, "Casting a new seal resets the swing count before the detonation")

	tracker:CountEcho()
	AssertEq(tracker.swingsWithSeal, 1, "The detonation swing is the first swing with the new seal")
	AssertEq(tracker.echoes, 1, "Detonation consumes the old echoes; the swing itself starts a new one")
end)

Test("35. ConfirmSwing credits the seal that was active when the swing happened", function()
	local c = CreateEnv({})
	c.ns.db.twistWithoutTalent = true
	local tracker = c.ns:GetModule("CombatTracker")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a", 1311656) -- Fury
	tracker:CountEcho()
	tracker:CountEcho()
	AssertEq(tracker.echoes, 2, "Two echoes built under Fury")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b", 20288) -- back to Righteousness
	tracker:CountEcho("Seal of Fury") -- late confirmation of a swing made under Fury
	AssertEq(tracker.echoes, 3, "A late swing under Fury must not be judged against the new seal")
	AssertEq(tracker:GetSwingsWithSeal(), 0, "A late confirmation from the previous seal must not count as a detonation swing for the newly cast seal")
end)

Test("36. Learned cooldown never inflates from a delayed cast", function()
	local c = CreateEnv({
		knownSpells = { ["Judgement"] = 20271, ["Seal of Righteousness"] = 20288 },
		usableSpells = { ["Judgement"] = true, ["Seal of Righteousness"] = true },
	})
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Advance(8.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j2", 20271)
	c.Advance(9.5)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j3", 20271)
	AssertEq(c.ns.db.learnedCooldowns["Judgement"], 8.0, "A 9.5s delayed cast must not raise the learned 8s cooldown")
end)

Test("37. Off-GCD casts do not start a false global cooldown", function()
	local c = CreateEnv({
		knownSpells = { ["Holy Strike"] = 678, ["Avenging Wrath"] = 31884, ["Seal of Righteousness"] = 20288 },
	})
	local pq = c.ns:GetModule("PriorityQueue")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "w", 31884)
	AssertEq(pq.gcdUntil, nil, "Avenging Wrath is off the global cooldown")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h", 678)
	Assert(pq.gcdUntil ~= nil, "Holy Strike spends the global cooldown")
end)

Test("38. Click-to-cast arms the secure button out of combat only, and not while unlocked", function()
	local c = CreateEnv({ inCombat = false, targetExists = false })
	local ui = c.ns:GetModule("UI")
	AssertEq(ui.clickBtn ~= nil, true, "Secure click button must exist")

	local attrs = {}
	ui.clickBtn.SetAttribute = function(_, k, v) attrs[k] = v end

	c.ns.db.locked = true
	ui:UpdateClickCast("Blessing of Kings")
	AssertEq(attrs.type, "spell", "Out of combat the button casts a spell")
	AssertEq(attrs.spell, "Blessing of Kings", "Out of combat the button targets the recommended spell")

	c.SetCombat(true)
	ui:UpdateClickCast("Holy Strike")
	AssertEq(attrs.spell, "Blessing of Kings", "Attributes must never change in combat")

	c.SetCombat(false)
	c.ns.db.locked = false
	ui:UpdateClickCast("Holy Strike")
	AssertEq(attrs.spell, "Holy Strike", "A click casts even while unlocked; dragging still moves the HUD")

	c.ns.db.locked = true
	c.ns.db.clickToCast = false
	ui:UpdateClickCast("Holy Strike")
	AssertEq(attrs.type, nil, "Disabled option must clear the button")
end)

Test("39. Auto-AoE detects 2+ melee enemies via Blizzard unitToken and NAME_PLATE_UNIT_ADDED", function()
	local plates = {
		{ unitToken = "nameplate1", IsForbidden = function() return false end },
		{ unitToken = "nameplate2", IsForbidden = function() return false end },
	}
	local c = CreateEnv({
		inCombat = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Consecration"] = 26573,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Consecration"] = true,
			["Seal of Righteousness"] = true,
		},
		nameplates = {
			{ unit = "nameplate1", hostile = true, inCombat = true, inRange = true },
			{ unit = "nameplate2", hostile = true, inCombat = true, inRange = true },
			{ unit = "nameplate3", hostile = true, inCombat = true, inRange = true },
			{ unit = "nameplate4", hostile = true, inCombat = true, inRange = true },
		},
	})
	c.env.C_NamePlate.GetNamePlates = function() return plates end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(2.0)

	local pq = c.ns:GetModule("PriorityQueue")
	pq.cdUntil["Judgement"] = c.env.GetTime() + 5.0
	local cur = pq:Evaluate()
	AssertEq(cur, "Consecration", "2+ enemies on plate.unitToken must trigger Consecration")

	-- Also works via NAME_PLATE_UNIT_ADDED/REMOVED even if GetNamePlates is empty
	plates = {}
	c.Advance(0.5)
	c.Fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
	c.Fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
	cur = pq:Evaluate()
	AssertEq(cur, "Consecration", "NAME_PLATE_UNIT_ADDED must trigger Consecration")

	c.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate4")
	c.Advance(0.5)
	cur = pq:Evaluate()
	AssertEq(cur, "Holy Strike", "Removing a nameplate below 2 enemies must return to Holy Strike")
end)

Test("40. WeaponEngine ignores Seal of the Crusader +40% swing speed distortion", function()
	local c = CreateEnv({
		weaponSpeed = 3.30,
		knownSpells = {
			["Judgement"] = 20271,
			["Seal of Righteousness"] = 20288,
			["Seal of Command"] = 20375,
			["Seal of the Crusader"] = 21082,
		},
		usableSpells = {
			["Judgement"] = true,
			["Seal of Righteousness"] = true,
			["Seal of Command"] = true,
			["Seal of the Crusader"] = true,
		},
	})
	local engine = c.ns:GetModule("WeaponEngine")
	AssertEq(engine.weaponSpeed, 3.3, "Initial base speed is 3.30s")

	-- Casting Seal of the Crusader speeds swings by 40% (3.30 / 1.40 = 2.36s),
	-- which must NOT downgrade the slow 3.30s weapon into the fast bracket.
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 21082)
	c.env.UnitAttackSpeed = function() return 3.30 / 1.40 end
	c.Fire("UNIT_ATTACK_SPEED", "player")
	AssertEq(engine.weaponSpeed, 3.3, "Known weaponSpeed must stay 3.30s while Seal of the Crusader is active")
	AssertEq(engine:GetBracket(), "slow", "3.30s weapon must remain slow under Seal of the Crusader")
end)

Test("41. Crusader opener fires once per pull in combat (not on every tab-target between elites)", function()
	local c = CreateEnv({
		targetClassification = "elite",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
			["Seal of the Crusader"] = 21082,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
			["Seal of the Crusader"] = true,
		},
	})
	c.SetCombat(true)
	c.ns.db.crusaderBossOnly = false
	local pq = c.ns:GetModule("PriorityQueue")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 21082)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr1", 20288)
	c.Advance(1.6)
	pq.cdUntil["Judgement"] = c.env.GetTime() + 5.0

	-- Tab-target to a second elite in the same dungeon pack: must NOT re-prompt Crusader
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(pq:Evaluate(), "Holy Strike", "Tab-targeting another elite in the same pull must not re-trigger Crusader opener")

	-- Combat ends -> next pull resets judgedCrusader
	c.SetCombat(false)
	c.Fire("PLAYER_REGEN_ENABLED")
	c.SetCombat(true)
	AssertEq(pq:Evaluate(), "Seal of the Crusader", "New pull after leaving combat resets Crusader opener")
end)

Test("42. Group buff advisor detects missing party/raid blessings by class and arms click-to-cast on unit", function()
	local partyAuras = {
		party1 = {}, -- Warrior with no buffs
		party2 = { { name = "Greater Blessing of Kings", spellId = 25898, sourceUnit = "party3", expirationTime = 4000 } }, -- Mage with Kings from another paladin
	}
	local partyClasses = { party1 = "WARRIOR", party2 = "MAGE" }
	local partyNames = { party1 = "Grom", party2 = "Jaina" }

	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19740,
			["Blessing of Wisdom"] = 19742,
			["Retribution Aura"] = 7294,
			["Seal of Righteousness"] = 20288,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 },
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 },
		},
	})
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return false end
	c.env.GetNumGroupMembers = function() return 3 end
	c.env.UnitExists = function(u)
		if u == "target" then return false end
		return partyAuras[u] ~= nil
	end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitClass = function(u)
		local cls = partyClasses[u] or "PALADIN"
		return cls, cls
	end
	c.env.UnitName = function(u) return partyNames[u] or u end
	c.env.UnitPowerType = function(u) return (partyClasses[u] == "MAGE") and 0 or 1 end
	c.env.C_Spell.IsSpellInRange = function(_, u) return u == "party1" or u == "party2" end
	c.env.C_UnitAuras.GetAuraDataByIndex = function(u, idx)
		if u == "player" then
			return (idx == 1 and { name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 })
				or (idx == 2 and { name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 })
				or nil
		end
		return partyAuras[u] and partyAuras[u][idx] or nil
	end

	local tracker = c.ns:GetModule("CombatTracker")
	tracker:RefreshSeal()

	local spell, unit, unitName = tracker:GetMissingGroupBlessing()
	AssertEq(spell, "Blessing of Kings", "Unbuffed party warrior should get Blessing of Kings")
	AssertEq(unit, "party1", "Target unit should be party1")
	AssertEq(unitName, "Grom", "Target name should be Grom")

	local ui = c.ns:GetModule("UI")
	local attrs = {}
	ui.clickBtn.SetAttribute = function(_, k, v) attrs[k] = v end
	ui:Refresh()
	AssertEq(attrs.spell, "Blessing of Kings", "Click-to-cast must arm Blessing of Kings")
	AssertEq(attrs.unit, "party1", "Click-to-cast must target party1")
	AssertEq(ui.status:GetText(), "BUFF: |cffc79c6eGrom|r", "HUD status must show class-colored buff target name")

	-- Buff party1 -> now party2 (Mage with Kings) should get Blessing of Wisdom
	partyAuras.party1 = { { name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 } }
	spell, unit, unitName = tracker:GetMissingGroupBlessing()
	AssertEq(spell, "Blessing of Wisdom", "Mage with Kings from another paladin should get Blessing of Wisdom")
	AssertEq(unit, "party2", "Target unit should be party2")

	-- Buff party2 -> all party members covered, unit attribute clears
	partyAuras.party2[2] = { name = "Blessing of Wisdom", spellId = 19742, sourceUnit = "player", expirationTime = 4000 }
	spell = tracker:GetMissingGroupBlessing()
	AssertEq(spell, nil, "No missing group blessings once all members are buffed")
	ui:Refresh()
	AssertEq(attrs.unit, nil, "Click-to-cast unit attribute must clear when no group buff is pending")
end)

Test("43. Click-to-cast button is not parented under main/frame so StepAnimations SetScale never taints in combat", function()
	local c = CreateEnv({ inCombat = false, targetExists = false })
	local ui = c.ns:GetModule("UI")
	Assert(ui.clickBtn ~= nil, "clickBtn must exist")
	Assert(ui.clickBtn:GetParent() == c.env.UIParent, "clickBtn must parent to UIParent so main:SetScale and frame:Show/Hide never become protected in combat")

	local mouseEnabled = true
	ui.clickBtn.EnableMouse = function(_, v) mouseEnabled = v end
	ui:UpdateClickCast(nil)
	AssertEq(mouseEnabled, false, "clickBtn must be click-through when no spell is armed")

	ui.frame:Show()
	ui:UpdateClickCast("Blessing of Kings")
	AssertEq(mouseEnabled, true, "clickBtn must accept clicks when HUD is shown and spell is armed out of combat")

	-- Spell pop animation must never call main:SetScale() in combat
	local scaled = false
	ui.main.SetScale = function() scaled = true end
	ui:TriggerSpellPop()
	ui:StepAnimations(0.05)
	AssertEq(scaled, false, "StepAnimations must not call main:SetScale() (uses SetTexCoord zoom)")
end)

Test("44. Mana-saving options: Auto-AoE threshold, Boss-only Crusader opener, and low-mana fallback", function()
	local c = CreateEnv({
		targetClassification = "elite",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Consecration"] = 26573,
			["Seal of Righteousness"] = 20288,
			["Seal of the Crusader"] = 21082,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Consecration"] = true,
			["Seal of Righteousness"] = true,
			["Seal of the Crusader"] = true,
		},
		nameplates = {
			{ unit = "nameplate1", hostile = true, inCombat = true, inRange = true },
			{ unit = "nameplate2", hostile = true, inCombat = true, inRange = true },
			{ unit = "nameplate3", hostile = true, inCombat = true, inRange = true },
		},
	})
	c.SetCombat(true)
	c.ns.db.crusaderBossOnly = false
	local pq = c.ns:GetModule("PriorityQueue")

	-- 1. Boss-only Crusader opener skips dungeon trash elites
	c.ns.db.crusaderBossOnly = true
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	pq.cdUntil["Judgement"] = c.env.GetTime() + 5.0
	c.ns.db.autoAoeThreshold = 3
	AssertEq(pq:Evaluate(), "Consecration", "3+ enemies meets threshold=3 and skips elite Crusader opener")

	-- 2. Raising threshold to 4 keeps Holy Strike on 3-mob pack
	c.ns.db.autoAoeThreshold = 4
	AssertEq(pq:Evaluate(), "Holy Strike", "3 enemies below threshold=4 must stay on Holy Strike to save mana")

	-- 3. Low-mana guard (insufficientPower on Consecration) skips expensive Crusader opener even on worldboss
	c.SetTargetClassification("worldboss")
	c.ns.db.crusaderBossOnly = false
	c.env.C_Spell.IsSpellUsable = function(name)
		if name == "Consecration" then return false, true end
		return (name == "Holy Strike" or name == "Judgement" or name == "Seal of Righteousness" or name == "Seal of the Crusader"), false
	end
	AssertEq(pq:Evaluate(), "Holy Strike", "When Consecration hits insufficientPower, skip Crusader opener and stay on core DPS")
end)

Test("45. /rp config opens the Settings panel via ns:OpenOptions", function()
	local openedCategoryID
	local c = CreateEnv({})
	c.env.Settings = {
		VarType = { Boolean = "boolean", String = "string", Number = "number" },
		RegisterVerticalLayoutCategory = function(name)
			local cat = { _id = 777, GetID = function(self) return self._id end }
			local layout = { AddInitializer = function() end }
			return cat, layout
		end,
		RegisterVerticalLayoutSubcategory = function(parent, name)
			local cat = { _id = 778, GetID = function(self) return self._id end }
			local layout = { AddInitializer = function() end }
			return cat, layout
		end,
		RegisterAddOnSetting = function()
			return { SetValueChangedCallback = function() end }
		end,
		CreateCheckbox = function() end,
		CreateDropdown = function() end,
		CreateControlTextContainer = function()
			return { Add = function() end, GetData = function() return {} end }
		end,
		CreateSliderOptions = function()
			return { SetLabelFormatter = function() end }
		end,
		CreateSlider = function() end,
		RegisterAddOnCategory = function() end,
		OpenToCategory = function(id) openedCategoryID = id end,
	}
	c.ns:GetModule("Config"):OnInitialize()
	Assert(c.ns.OpenOptions ~= nil, "Config must define ns:OpenOptions for /rp config")
	c.env.SlashCmdList.RETPULSE("config")
	AssertEq(openedCategoryID, 777, "/rp config must open the RetPulse Settings category")
end)

Test("46. Nameplate mode attaches compact icons to target nameplate, follows target switches, and falls back to HUD", function()
	local plateA = {
		IsForbidden = function() return false end,
		IsVisible = function() return true end,
		_points = {},
		SetPoint = function() end,
	}
	local plateB = {
		IsForbidden = function() return false end,
		IsVisible = function() return true end,
		_points = {},
		SetPoint = function() end,
	}
	local currentPlate = plateA

	local c = CreateEnv({
		inCombat = true,
		targetExists = true,
		targetHostile = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	c.env.C_NamePlate.GetNamePlateForUnit = function(unit)
		if unit == "target" then return currentPlate end
		return nil
	end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)

	local ui = c.ns:GetModule("UI")
	c.ns.db.nameplateMode = true
	ui:Refresh()

	Assert(ui.npFrame ~= nil, "Compact nameplate frame must be created")
	AssertEq(ui.npFrame:IsShown(), true, "Compact nameplate frame must show when target nameplate is visible")
	AssertEq(ui.frame:IsShown(), false, "Classic HUD must hide while compact nameplate frame is active")
	AssertEq(ui.lastNpPlate, plateA, "Compact widget must attach to target plateA")

	-- Switching target moves compact widget automatically to plateB
	currentPlate = plateB
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(ui.lastNpPlate, plateB, "Switching target must move compact widget to new target nameplate")
	AssertEq(ui.npFrame:IsShown(), true, "Compact widget stays shown on new target")

	-- Adjusting nameplateOffsetX / Y updates the stored offsets immediately
	c.ns.db.nameplateOffsetX = 12
	c.ns.db.nameplateOffsetY = -6
	ui:Refresh()
	AssertEq(ui.lastNpOffsetX, 12, "Nameplate X offset slider value must apply immediately")
	AssertEq(ui.lastNpOffsetY, -6, "Nameplate Y offset slider value must apply immediately")

	-- No visible nameplate (e.g. off-screen or out of combat) -> falls back to classic HUD
	currentPlate = nil
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(ui.npFrame:IsShown(), false, "Compact widget hides when target has no visible nameplate")
	AssertEq(ui.frame:IsShown(), true, "Classic HUD returns as fallback in combat when nameplate is missing")
end)

Test("47. Optional Masque integration registers Nameplate Icons and HUD Icons groups when LibStub Masque is present", function()
	local added = {}
	local groups = {}
	local c = CreateEnv({})
	c.env.LibStub = function(name, silent)
		if name == "Masque" then
			return {
				Group = function(_, addon, groupName)
					local g = {
						AddButton = function(_, btn, data)
							added[groupName] = added[groupName] or {}
							added[groupName][#added[groupName] + 1] = { btn = btn, data = data }
						end,
					}
					groups[groupName] = g
					return g
				end,
			}
		end
		return nil
	end

	local ui = c.ns:GetModule("UI")
	ui:InitMasque()
	Assert(groups["Nameplate Icons"] ~= nil, "Masque must register 'Nameplate Icons' group")
	Assert(groups["HUD Icons"] ~= nil, "Masque must register 'HUD Icons' group")
	AssertEq(#added["Nameplate Icons"], 2, "Nameplate Icons group must register npMain and npNext")
	AssertEq(added["Nameplate Icons"][1].data.Icon, ui.npMainIcon, "npMainIcon passed to Masque")
	AssertEq(added["Nameplate Icons"][1].data.Cooldown, ui.npCooldown, "npCooldown passed to Masque")
	AssertEq(#added["HUD Icons"], 2, "HUD Icons group must register main and nextFrame")
end)

Test("48. Friendly non-party target gets optimal missing Blessing (skipping other Paladin buffs) and arms click-to-cast on target", function()
	local targetAuras = {
		{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "other", expirationTime = 4000 },
	}
	local c = CreateEnv({
		inCombat = false,
		targetExists = true,
		targetHostile = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19740,
			["Blessing of Wisdom"] = 19742,
			["Retribution Aura"] = 7294,
			["Seal of Righteousness"] = 20288,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 },
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 },
		},
	})
	c.env.IsInGroup = function() return false end
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.env.UnitIsFriend = function(_, u) return u == "target" end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitClass = function() return "Warrior", "WARRIOR" end
	c.env.UnitPowerType = function() return 1 end
	c.env.UnitName = function(u) return u == "target" and "Garrosh" or u end
	c.env.C_Spell.IsSpellInRange = function(_, u) return u == "target" end
	c.env.C_UnitAuras.GetAuraDataByIndex = function(u, idx)
		if u == "player" then
			return (idx == 1 and { name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 })
				or (idx == 2 and { name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 })
				or nil
		end
		if u == "target" then return targetAuras[idx] end
		return nil
	end

	local tracker = c.ns:GetModule("CombatTracker")
	tracker:RefreshSeal()

	-- Warrior already has Kings from another Paladin -> must suggest next best (Blessing of Might)
	local spell, unit, unitName = tracker:GetMissingTargetBlessing()
	AssertEq(spell, "Blessing of Might", "Friendly warrior with another Paladin's Kings must get Blessing of Might")
	AssertEq(unit, "target", "Target unit must be 'target'")
	AssertEq(unitName, "Garrosh", "Target name must be Garrosh")

	local ui = c.ns:GetModule("UI")
	local attrs = {}
	ui.clickBtn.SetAttribute = function(_, k, v) attrs[k] = v end
	ui:Refresh()
	AssertEq(attrs.spell, "Blessing of Might", "Click-to-cast must arm Blessing of Might")
	AssertEq(attrs.unit, "target", "Click-to-cast must target 'target'")
	AssertEq(ui.status:GetText(), "BUFF: |cffc79c6eGarrosh|r", "HUD status must show class-colored BUFF: Garrosh")

	-- Once player casts their own Blessing on target, no further buff is suggested
	targetAuras[2] = { name = "Blessing of Might", spellId = 19740, sourceUnit = "player", expirationTime = 4000 }
	AssertEq(tracker:GetMissingTargetBlessing(), nil, "Target with player's own Blessing must not be prompted again")
end)

Test("49. Facing alert triggers on UI_ERROR_MESSAGE and clears on swing, cast, target change, or timeout", function()
	local c = CreateEnv({
		inCombat = true,
		knownSpells = { ["Judgement"] = 20271, ["Holy Strike"] = 678, ["Seal of Righteousness"] = 20288 },
		usableSpells = { ["Judgement"] = true, ["Holy Strike"] = true, ["Seal of Righteousness"] = true },
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local ui = c.ns:GetModule("UI")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	AssertEq(tracker:IsNotFacing(), false, "Facing alert starts false")

	c.Fire("UI_ERROR_MESSAGE", 1, "You are facing the wrong way!")
	AssertEq(tracker:IsNotFacing(), true, "UI_ERROR_MESSAGE facing error activates alert")

	ui:Refresh()
	AssertEq(ui.status:GetText(), "FACE TARGET", "HUD status must show FACE TARGET")

	-- Also works on Nameplate mode (shows npFaceTag)
	local plate = { IsForbidden = function() return false end, IsVisible = function() return true end, SetPoint = function() end }
	c.env.C_NamePlate.GetNamePlateForUnit = function() return plate end
	c.ns.db.nameplateMode = true
	ui:Refresh()
	AssertEq(ui.npFaceTag:IsShown(), true, "Nameplate FACE! badge must show when not facing")

	-- A landed swing or successful cast clears the alert immediately
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	AssertEq(tracker:IsNotFacing(), false, "Successful cast clears facing alert")
	ui:Refresh()
	AssertEq(ui.npFaceTag:IsShown(), false, "Nameplate FACE! badge hides once facing is fixed")

	-- Timeout after 2s clears it too
	c.Fire("UI_ERROR_MESSAGE", 1, "Target needs to be in front of you.")
	AssertEq(tracker:IsNotFacing(), true, "Second facing error activates alert")
	c.Advance(2.1)
	AssertEq(tracker:IsNotFacing(), false, "Facing alert expires after 2 seconds")
end)

Test("50. Nameplate mode renders mini swing bar and 3 Echo pips when enabled", function()
	local plate = { IsForbidden = function() return false end, IsVisible = function() return true end, SetPoint = function() end }
	local c = CreateEnv({
		inCombat = true,
		knownSpells = { ["Judgement"] = 20271, ["Holy Strike"] = 678, ["Seal of Righteousness"] = 20288 },
		usableSpells = { ["Judgement"] = true, ["Holy Strike"] = true, ["Seal of Righteousness"] = true },
	})
	c.env.C_NamePlate.GetNamePlateForUnit = function() return plate end
	c.ns.db.nameplateMode = true
	c.ns.db.nameplateBars = true
	c.ns.db.twistWithoutTalent = true

	local tracker = c.ns:GetModule("CombatTracker")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Fire("PLAYER_SWING", 3.0, 0)
	tracker.echoes = 2
	c.Advance(1.5)

	local ui = c.ns:GetModule("UI")
	ui:Refresh()
	Assert(ui.npSwingBar ~= nil, "Nameplate swing bar must exist")
	AssertEq(ui.npSwingBar:IsShown(), true, "Nameplate swing bar must show in combat")
	Assert(ui.npPips ~= nil and #ui.npPips == 3, "Nameplate must have 3 echo pips")
	AssertEq(ui.npPips[1]:IsShown(), true, "Echo pips must show when Unsealed Wrath / twist is active")

	c.ns.db.nameplateBars = false
	ui:Refresh()
	AssertEq(ui.npSwingBar:IsShown(), false, "Disabling nameplateBars must hide nameplate swing bar")
	AssertEq(ui.npPips[1]:IsShown(), false, "Disabling nameplateBars must hide nameplate echo pips")
end)

Test("51. Early Blessing refresh (<60s) and Greater Blessing preference in raid", function()
	local now = 1000
	local c = CreateEnv({
		now = now,
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Greater Blessing of Kings"] = 25898,
			["Retribution Aura"] = 7294,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Greater Blessing of Kings"] = true,
			["Retribution Aura"] = true,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = now + 45 },
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 },
		},
	})
	c.env.IsInRaid = function() return true end
	local tracker = c.ns:GetModule("CombatTracker")
	tracker:RefreshSeal()

	AssertEq(tracker:GetMissingBlessing(), "Greater Blessing of Kings", "Expiring blessing (<60s) in raid should suggest Greater Blessing")

	c.env.C_Spell.IsSpellUsable = function(name)
		if name == "Greater Blessing of Kings" then return false, false end
		return true, false
	end
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Kings", "Unusable Greater Blessing falls back to regular Blessing")

	c.ns.db.buffRefreshEarly = false
	AssertEq(tracker:GetMissingBlessing(), nil, "Disabling buffRefreshEarly suppresses reminder while buff is still active")
end)

Test("52. Alert sounds fire once per rising edge for FACE!, INTERRUPT, and PROC!, and respect alertSounds=false", function()
	local played = {}
	local c = CreateEnv({
		inCombat = true,
		knownSpells = { ["Judgement"] = 20271, ["Holy Strike"] = 678, ["Hammer of Justice"] = 853, ["Seal of Righteousness"] = 20288 },
		usableSpells = { ["Judgement"] = true, ["Holy Strike"] = true, ["Hammer of Justice"] = true, ["Seal of Righteousness"] = true },
	})
	c.env.PlaySound = function(kit) played[#played + 1] = kit end
	c.env.SOUNDKIT.RAID_WARNING = 8959
	c.env.SOUNDKIT.READY_CHECK = 8960
	c.env.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF = 857

	local ui = c.ns:GetModule("UI")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	ui:Refresh()
	local before = #played

	c.Fire("UI_ERROR_MESSAGE", 1, "You are facing the wrong way!")
	ui:Refresh()
	ui:Refresh()
	AssertEq(#played, before + 1, "Facing alert sound must fire once per rising edge")

	c.ns.db.alertSounds = false
	c.SetTargetCasting("Fireball", false)
	c.Fire("UNIT_SPELLCAST_START", "target", "e1", 133)
	ui:Refresh()
	AssertEq(#played, before + 1, "alertSounds=false must suppress interrupt alert sound")
end)

Test("53. Out-of-combat Dispel reminder surfaces Cleanse/Purify for harmful debuffs and arms click-to-cast", function()
	local partyHarmful = {
		party1 = { { name = "Venom Spit", spellId = 6917, dispelName = "Poison" } },
	}
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Purify"] = 1152,
			["Blessing of Kings"] = 20217,
			["Retribution Aura"] = 7294,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 },
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 },
		},
	})
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return false end
	c.env.GetNumGroupMembers = function() return 2 end
	c.env.UnitExists = function(u) return u == "party1" end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitName = function(u) return u == "party1" and "Thrall" or u end
	c.env.UnitClass = function(u)
		if u == "party1" then return "Shaman", "SHAMAN" end
		return "Paladin", "PALADIN"
	end
	c.env.C_Spell.IsSpellInRange = function(_, u) return u == "party1" end
	c.env.C_UnitAuras.GetAuraDataByIndex = function(u, idx, filter)
		if filter == "HARMFUL" then
			return partyHarmful[u] and partyHarmful[u][idx] or nil
		end
		if u == "player" then
			return (idx == 1 and { name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 })
				or (idx == 2 and { name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 })
				or nil
		end
		return nil
	end

	local tracker = c.ns:GetModule("CombatTracker")
	tracker:RefreshSeal()
	local spell, unit, unitName = tracker:GetMissingDispel()
	AssertEq(spell, "Purify", "Poison on party1 should suggest Purify")
	AssertEq(unit, "party1", "Dispel target must be party1")
	AssertEq(unitName, "Thrall", "Dispel target name must be Thrall")

	local ui = c.ns:GetModule("UI")
	local attrs = {}
	ui.clickBtn.SetAttribute = function(_, k, v) attrs[k] = v end
	ui:Refresh()
	AssertEq(attrs.spell, "Purify", "Click-to-cast must arm Purify")
	AssertEq(attrs.unit, "party1", "Click-to-cast must target party1")
	AssertEq(ui.status:GetText(), "DISPEL: |cff0070deThrall|r", "HUD status must show class-colored DISPEL: Thrall")

	partyHarmful.party1 = { { name = "Polymorph", spellId = 118, dispelName = "Magic" } }
	AssertEq(tracker:GetMissingDispel(), nil, "Purify alone must not suggest dispelling Magic")
end)

Test("54. Righteous Fury anti-aggro warning triggers in group for DPS and stays silent for Tanks", function()
	local role = "DAMAGER"
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = { ["Blessing of Kings"] = 20217, ["Retribution Aura"] = 7294 },
		playerAuras = {
			{ name = "Righteous Fury", spellId = 25780, sourceUnit = "player", expirationTime = 4000 },
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 },
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 },
		},
	})
	c.env.IsInGroup = function() return true end
	c.env.UnitGroupRolesAssigned = function() return role end

	local tracker = c.ns:GetModule("CombatTracker")
	tracker:RefreshSeal()
	AssertEq(tracker:GetThreatBuffWarning(), "Righteous Fury", "DPS in group with Righteous Fury must be warned")

	local ui = c.ns:GetModule("UI")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "THREAT BUFF ON!", "HUD status must show THREAT BUFF ON!")

	role = "TANK"
	AssertEq(tracker:GetThreatBuffWarning(), nil, "Assigned Tank must not be warned about Righteous Fury")
end)

Test("55. Boss burst prompt recommends Avenging Wrath or ready on-use trinket on worldboss only", function()
	local c = CreateEnv({
		inCombat = true,
		targetClassification = "worldboss",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
			["Avenging Wrath"] = 31884,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
			["Avenging Wrath"] = true,
		},
	})
	c.ns.db.crusaderOnBoss = false
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	AssertEq(pq:Evaluate(), "Avenging Wrath", "Ready Avenging Wrath should surface as BURST! on worldboss")
	AssertEq(pq.currentIsBurst, true, "PriorityQueue must set currentIsBurst=true")

	c.SetTargetClassification("normal")
	AssertEq(pq:Evaluate(), "Judgement", "Burst cooldown must not be recommended on normal mobs")

	c.SetTargetClassification("worldboss")
	c.ns.db.suggestBurst = false
	AssertEq(pq:Evaluate(), "Judgement", "suggestBurst=false must disable Boss burst prompt")
end)

Test("56. PvE isolation: NPC targets never trigger PvP stun combo, Freedom, Repentance gap-close, or Seal of Justice", function()
	local c = CreateEnv({
		inCombat = true,
		targetClassification = "normal",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Blessing of Freedom"] = 1044,
			["Repentance"] = 20066,
			["Seal of Justice"] = 20164,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Blessing of Freedom"] = true,
			["Repentance"] = true,
			["Seal of Justice"] = true,
		},
	})
	c.env.UnitIsPlayer = function() return false end
	c.env.GetUnitSpeed = function() return 3.5 end
	c.env.UnitClass = function(u) return u == "target" and "Druid" or "Paladin", u == "target" and "DRUID" or "PALADIN" end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	AssertEq(pq:Evaluate(), "Judgement", "PvE target must go straight to Judgement, never HoJ stun combo or Freedom")
	AssertEq(pq.currentIsPvp, false, "PvE evaluation must keep currentIsPvp=false")
end)

Test("57. Low-level PvP: hostile player triggers Seal of Command, Stun Combo, and Blessing of Freedom", function()
	local swingRange = true
	local speed = 7.0
	local c = CreateEnv({
		playerLevel = 24,
		inCombat = true,
		swingInRange = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Blessing of Freedom"] = 1044,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Blessing of Freedom"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.env.GetUnitSpeed = function() return speed end
	c.env.C_SwingTimer.IsTargetWithinSwingRange = function() return swingRange end

	local pq = c.ns:GetModule("PriorityQueue")
	local cur, nxt = pq:Evaluate()
	AssertEq(cur, "Seal of Command", "PvP target with no seal must open with Seal of Command (skipping Crusader)")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)
	cur, nxt = pq:Evaluate()
	AssertEq(cur, "Hammer of Justice", "HoJ + Judgement + SoC ready on hostile player must recommend STUN COMBO!")
	AssertEq(nxt, "Judgement", "NEXT must preview Judgement right after Hammer of Justice")
	AssertEq(pq.currentPvpLabel, "STUN COMBO!", "Status label must be STUN COMBO!")

	-- Slowed out of melee -> Blessing of Freedom!
	swingRange = false
	speed = 3.5
	c.Advance(0.2)
	cur = pq:Evaluate()
	AssertEq(cur, "Blessing of Freedom", "Slowed out of melee in PvP must prioritize Blessing of Freedom")
	AssertEq(pq.currentPvpLabel, "FREEDOM!", "Status label must be FREEDOM!")
end)

Test("58. Will of the Forsaken triggers BREAK CC! when C_LossOfControl reports active CC in PvP", function()
	local ccCount = 0
	local c = CreateEnv({
		inCombat = true,
		knownSpells = {
			["Will of the Forsaken"] = 7744,
			["Judgement"] = 20271,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Will of the Forsaken"] = true,
			["Judgement"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.env.C_LossOfControl = {
		GetActiveLossOfControlDataCount = function() return ccCount end,
	}
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr", 20288)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	AssertEq(pq:Evaluate(), "Judgement", "Without CC, Judgement runs normally")

	ccCount = 1
	AssertEq(pq:Evaluate(), "Will of the Forsaken", "Active CC in PvP must surface Will of the Forsaken")
	AssertEq(pq.currentPvpLabel, "BREAK CC!", "Status label must be BREAK CC!")
end)

Test("59. Repentance acts as GAP CLOSE out of melee and 2nd INTERRUPT when HoJ is on CD", function()
	local swingRange = false
	local c = CreateEnv({
		inCombat = true,
		swingInRange = false,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Repentance"] = 20066,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Repentance"] = true,
			["Seal of Command"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.env.C_SwingTimer.IsTargetWithinSwingRange = function() return swingRange end
	c.env.C_Spell.IsSpellInRange = function(name)
		if name == "Holy Strike" or name == "Hammer of Justice" then return false end
		if name == "Repentance" then return true end
		return false
	end

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	AssertEq(pq:Evaluate(), "Repentance", "Out of melee/HoJ range on hostile player must recommend Repentance GAP CLOSE")
	AssertEq(pq.currentPvpLabel, "GAP CLOSE", "Status label must be GAP CLOSE")

	-- Casting player when HoJ is on CD/out of range -> Repentance acts as INTERRUPT
	c.SetTargetCasting("Polymorph", false)
	c.Fire("UNIT_SPELLCAST_START", "target", "e1", 118)
	AssertEq(pq:Evaluate(), "Repentance", "Repentance must act as secondary interrupt when HoJ is unavailable")
	AssertEq(pq.currentIsInterrupt, true, "Secondary Repentance interrupt must set currentIsInterrupt=true")
end)

Test("60. Seal of Justice anti-runner triggers when mobile enemy player escapes melee range", function()
	local swingRange = true
	local c = CreateEnv({
		inCombat = true,
		swingInRange = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Command"] = 20375,
			["Seal of Justice"] = 20164,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Command"] = true,
			["Seal of Justice"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.env.UnitClass = function(u) return u == "target" and "Druid" or "Paladin", u == "target" and "DRUID" or "PALADIN" end
	c.env.C_SwingTimer.IsTargetWithinSwingRange = function() return swingRange end
	c.env.C_Spell.IsSpellInRange = function(name)
		if name == "Judgement" then return true end
		return false
	end

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)
	local tracker = c.ns:GetModule("CombatTracker")
	tracker:IsInSwingRange() -- records hadMeleeWithTarget=true while in melee

	-- Druid shifts and runs out of melee (still in Judgement 10yd range)
	swingRange = false
	c.Advance(0.2)
	local pq = c.ns:GetModule("PriorityQueue")
	AssertEq(pq:Evaluate(), "Seal of Justice", "Escaping Druid must trigger Seal of Justice")
	AssertEq(pq.currentPvpLabel, "STOP RUNNER", "Status label must be STOP RUNNER")
end)

Test("61. BG secret auras suppress false BUFF/AURA MISSING spam, remind once after death, and BG secret CDs use cast model", function()
	local dead = false
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Judgement"] = 20271,
			["Blessing of Kings"] = 20217,
			["Retribution Aura"] = 7294,
		},
		usableSpells = {
			["Judgement"] = true,
			["Blessing of Kings"] = true,
			["Retribution Aura"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.C_UnitAuras.GetAuraDataByIndex = function()
		error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'RetPulse'")
	end
	c.env.UnitIsDeadOrGhost = function() return dead end
	c.env.C_Spell.GetSpellCooldown = function()
		return { startTime = setmetatable({ __secret = true }, {}), duration = setmetatable({ __secret = true }, {}), isEnabled = true }
	end

	local tracker = c.ns:GetModule("CombatTracker")
	tracker:RefreshSeal()
	AssertEq(tracker:GetMissingBlessing(), nil, "Secret BG auras must NOT trigger false BUFF MISSING when player entered with buffs")
	AssertEq(tracker:GetMissingAura(), nil, "Secret BG auras must NOT trigger false AURA MISSING before dying")

	-- Player dies in BG and resurrects -> buffs were wiped by death, remind once!
	dead = true
	c.Fire("PLAYER_DEAD")
	dead = false
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Kings", "After dying in BG and resurrecting, must remind Blessing")
	AssertEq(tracker:GetMissingAura(), "Retribution Aura", "After dying in BG and resurrecting, must remind Aura")

	-- Casting Blessing of Kings satisfies Blessing reminder while Aura reminder stays until Aura is cast
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b1", 20217)
	AssertEq(tracker:GetMissingBlessing(), nil, "Casting Blessing in BG clears post-death Blessing reminder")
	AssertEq(tracker:GetMissingAura(), "Retribution Aura", "Casting Blessing alone does not prematurely clear missing Aura")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a1", 7294)
	AssertEq(tracker:GetMissingAura(), nil, "Casting Aura in BG clears post-death Aura reminder")

	-- Secret BG cooldowns out of combat fall back to cast-tracked model
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	local pq = c.ns:GetModule("PriorityQueue")
	local rem, src = pq:GetRemainingInfo("Judgement")
	AssertEq(src, "model", "Secret BG cooldown out of combat must fall back to cast model")
	Assert(rem > 9.0, "Judgement cooldown must still read >9s from cast model")
end)

Test("62. PvP anti-immunity holds Burst, HoJ, and Judgement with IMMUNE! status until wound or target change", function()
	local c = CreateEnv({
		inCombat = true,
		swingInRange = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Seal of Command"] = 20375,
			["Avenging Wrath"] = 31884,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Seal of Command"] = true,
			["Avenging Wrath"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	local ui = c.ns:GetModule("UI")
	c.Fire("UNIT_COMBAT", "target", "IMMUNE")
	local cur = pq:Evaluate()
	AssertEq(pq.currentTargetImmune, true, "IMMUNE event must mark currentTargetImmune=true")
	AssertEq(cur, nil, "Must hold all offensive abilities while target is immune")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "IMMUNE!", "HUD status must display IMMUNE!")

	c.Fire("UNIT_COMBAT", "target", "WOUND")
	cur = pq:Evaluate()
	AssertEq(pq.currentTargetImmune, false, "WOUND event clears immunity hold")
	AssertEq(cur, "Avenging Wrath", "Burst/offense resumes once immunity fades")
end)

Test("63. PvP Stun Combo holds Judgement during Seal GCD, triggers JUDGE STUN! #1 after HoJ, respects Repentance overlap and Stun DR", function()
	local c = CreateEnv({
		inCombat = true,
		swingInRange = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Repentance"] = 20066,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Repentance"] = true,
			["Seal of Command"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Repentance"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.env.UnitGUID = function(u) return "Player-1234" end
	c.ns.db.suggestBurst = false

	-- Right after casting Seal of Command (1.5s GCD active): must wait for HoJ instead of burning Judgement first.
	-- Preview polish: show HoJ (STUN COMBO!) waiting on GCD with NEXT = Judgement, never Holy Strike.
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	local pq = c.ns:GetModule("PriorityQueue")
	local cur, nxt = pq:Evaluate()
	Assert(cur ~= "Judgement", "Must hold Judgement during Seal of Command GCD when HoJ Stun Combo is ready")
	AssertEq(cur, "Hammer of Justice", "During SoC GCD, HUD must preview Hammer of Justice for STUN COMBO!")
	AssertEq(nxt, "Judgement", "During SoC GCD, NEXT must preview Judgement after HoJ")
	AssertEq(pq.currentPvpLabel, "STUN COMBO!", "During SoC GCD, label must stay STUN COMBO!")
	Assert(type(pq.countdown) == "number" and pq.countdown > 0.5 and pq.countdown <= 1.5,
		"During SoC GCD, countdown must reflect remaining GCD (~1.2s), not Holy Strike CD")

	-- Once GCD ends: HoJ (STUN COMBO!) -> cast HoJ -> Judgement (JUDGE STUN!)
	c.Advance(1.6)
	AssertEq(pq:Evaluate(), "Hammer of Justice", "Ready HoJ must open STUN COMBO!")
	AssertEq(pq.currentPvpLabel, "STUN COMBO!", "Label must be STUN COMBO!")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hoj1", 853)
	c.Advance(1.6)
	AssertEq(pq:Evaluate(), "Judgement", "After HoJ lands with SoC, Judgement must fire as JUDGE STUN!")
	AssertEq(pq.currentPvpLabel, "JUDGE STUN!", "Label must be JUDGE STUN!")

	-- Cast Judgement + advance past HoJ DR window? Wait: reset HoJ CD manually without advancing 18s DR -> STUN DR suppresses 2nd HoJ!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Advance(10.5)
	pq.cdUntil["Hammer of Justice"] = nil
	AssertEq(pq:Evaluate(), "Judgement", "Second HoJ within 18s DR window must be suppressed in favor of Judgement")

	-- On fresh target, Repentance active prevents HoJ overlap
	c.env.UnitGUID = function() return "Player-9999" end
	c.Fire("PLAYER_TARGET_CHANGED")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "rep1", 20066)
	c.Advance(1.6)
	AssertEq(pq:Evaluate(), "Judgement", "Active Repentance must prevent HoJ stun overlap")
end)

Test("64. PvP Smart Matchup: saves HoJ vs Healers, catches Mage Blink with Repentance, and gates Burst to melee", function()
	local swingRange = false
	local targetClass = "PRIEST"
	local c = CreateEnv({
		inCombat = true,
		swingInRange = false,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Repentance"] = 20066,
			["Seal of Command"] = 20375,
			["Avenging Wrath"] = 31884,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Repentance"] = true,
			["Seal of Command"] = true,
			["Avenging Wrath"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = false,
			["Hammer of Justice"] = true,
			["Repentance"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.env.UnitClass = function(u)
		if u == "target" then return targetClass, targetClass end
		return "Paladin", "PALADIN"
	end
	c.env.C_SwingTimer.IsTargetWithinSwingRange = function() return swingRange end

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	-- Out of melee: Burst must wait (don't waste Avenging Wrath at range)
	swingRange = true
	-- Target is a Priest (Healer) at full HP with no Burst: save HoJ instead of cold stun!
	c.ns.db.suggestBurst = false
	AssertEq(pq:Evaluate(), "Judgement", "Must save HoJ vs Healer instead of blowing cold stun combo")

	-- Re-enable Burst: in melee with Judgement ready, Avenging Wrath fires
	c.ns.db.suggestBurst = true
	AssertEq(pq:Evaluate(), "Avenging Wrath", "Burst fires once in melee range with SoC & Judgement ready")

	-- Switch to Mage who Blinks out of melee -> Repentance CATCH BLINK!
	targetClass = "MAGE"
	swingRange = false
	c.Fire("PLAYER_TARGET_CHANGED")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "target", "b1", 1953)
	AssertEq(pq:Evaluate(), "Repentance", "Mage Blink out of melee must trigger Repentance CATCH BLINK!")
	AssertEq(pq.currentPvpLabel, "CATCH BLINK!", "Label must be CATCH BLINK!")
end)

Test("65. PvP 30yd Execute Snipe prioritizes Hammer of Wrath (FINISH!) when usable at range", function()
	local c = CreateEnv({
		inCombat = true,
		swingInRange = false,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Wrath"] = 24275,
			["Repentance"] = 20066,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Wrath"] = true,
			["Repentance"] = true,
			["Seal of Command"] = true,
		},
		inRangeSpells = {
			["Judgement"] = false,
			["Holy Strike"] = false,
			["Hammer of Wrath"] = true,
			["Repentance"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	AssertEq(pq:Evaluate(), "Hammer of Wrath", "Usable HoW at 30yd on escaping player must trigger FINISH!")
	AssertEq(pq.currentPvpLabel, "FINISH!", "Label must be FINISH!")
end)

Test("66. PvP targeted CC Breaker: Stun skips WotF -> uses PvP Trinket, and 2+ attackers + Stun prompts Bubble / low-level Divine Protection", function()
	local locList = { { locType = "STUN", timeRemaining = 4.0 } }
	local attackers = { "nameplate1" }
	local c = CreateEnv({
		inCombat = true,
		swingInRange = true,
		knownSpells = {
			["Will of the Forsaken"] = 7744,
			["Divine Shield"] = 642,
			["Judgement"] = 20271,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Will of the Forsaken"] = true,
			["Divine Shield"] = true,
			["Judgement"] = true,
			["Seal of Command"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" or u:find("^nameplate") ~= nil end
	c.env.UnitExists = function(u) return true end
	c.env.UnitCanAttack = function(_, u) return true end
	c.env.UnitIsDead = function() return false end
	c.env.UnitIsUnit = function(a, b)
		return b == "player" and a:find("target$") ~= nil
	end
	c.env.C_NamePlate.GetNamePlates = function()
		local r = {}
		for _, u in ipairs(attackers) do r[#r + 1] = { unitToken = u } end
		return r
	end
	c.env.C_LossOfControl = {
		GetActiveLossOfControlDataCount = function() return #locList end,
		GetActiveLossOfControlData = function(i) return locList[i] end,
	}
	c.env.GetInventoryItemID = function(_, slot) return slot == 13 and 18854 or 5322 end
	c.env.C_Item = {
		GetItemSpell = function(id) return id == 18854 and "PvP Trinket" or nil end,
		GetItemCooldown = function() return 0, 0, 1 end,
	}

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	-- 1 attacker + 4s Stun: WotF cannot break Stun, so equipped PvP Trinket triggers!
	AssertEq(pq:Evaluate(), "PvP Trinket", "4s Stun with WotF only must skip WotF and trigger PvP Trinket")
	AssertEq(pq.currentPvpLabel, "TRINKET!", "Label must be TRINKET!")

	-- Put PvP Trinket on CD and add a 2nd attacker -> Divine Shield (BUBBLE!)
	c.env.C_Item.GetItemCooldown = function() return c.env.GetTime() - 5, 120, 1 end
	attackers = { "nameplate1", "nameplate2" }
	c.Advance(0.25)
	AssertEq(pq:Evaluate(), "Divine Shield", "2+ attackers while hard-CC'd must prompt Divine Shield BUBBLE!")
	AssertEq(pq.currentPvpLabel, "BUBBLE!", "Label must be BUBBLE!")
end)

Test("67. PvP 360 nameplate radar alerts OFF-KICK! when another nearby player casts an interruptible spell", function()
	local c = CreateEnv({
		inCombat = true,
		swingInRange = true,
		nameplates = {
			{ unit = "nameplate1", hostile = true, dead = false, inRange = true },
			{ unit = "nameplate2", hostile = true, dead = false, inRange = true },
		},
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Seal of Command"] = true,
		},
	})
	c.env.UnitIsPlayer = function() return true end
	c.env.UnitIsUnit = function(a, b) return a == b or (a == "nameplate1" and b == "target") end
	c.env.UnitName = function(u) return u == "nameplate2" and "EnemyPriest" or "EnemyWarrior" end
	c.env.UnitCastingInfo = function(u)
		if u == "nameplate2" then
			return "Flash Heal", "Flash Heal", 0, 1000, 1002, false, "c2", false
		end
		return nil
	end

	local pq = c.ns:GetModule("PriorityQueue")
	local ui = c.ns:GetModule("UI")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	pq:Evaluate()
	Assert(pq.currentOffTargetAlert ~= nil, "Off-target cast on nameplate2 must populate currentOffTargetAlert")
	AssertEq(pq.currentOffTargetAlert.caster, "EnemyPriest", "Off-target alert must identify caster name")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "OFF-KICK: EnemyPriest", "HUD status must show OFF-KICK: EnemyPriest")
end)

Test("68. PvP Teammate Peel and Anti-Stealth Vanish Consecration reflex", function()
	local targetExists = true
	local targetClass = "WARRIOR"
	local c = CreateEnv({
		inCombat = true,
		swingInRange = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Consecration"] = 26573,
			["Blessing of Protection"] = 1022,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Consecration"] = true,
			["Blessing of Protection"] = true,
			["Seal of Command"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
	})
	c.env.IsInGroup = function() return true end
	c.env.UnitIsPlayer = function() return true end
	c.env.UnitExists = function(u) return targetExists end
	c.env.UnitIsFriend = function(_, u) return u == "targettarget" end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitClass = function(u)
		if u == "targettarget" then return "Priest", "PRIEST" end
		return targetClass, targetClass
	end

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)
	local pq = c.ns:GetModule("PriorityQueue")
	c.ns.db.suggestBurst = false

	-- Warrior targeting our Priest -> PEEL!
	AssertEq(pq:Evaluate(), "Hammer of Justice", "Warrior on friendly Priest must trigger Hammer of Justice PEEL!")
	AssertEq(pq.currentPvpLabel, "PEEL!", "Label must be PEEL!")

	-- Switch to Rogue in melee, then Rogue Vanishes (target cleared without dying) -> UNSTEALTH!
	targetClass = "ROGUE"
	c.Fire("PLAYER_TARGET_CHANGED")
	c.env.UnitIsFriend = function() return false end
	pq:Evaluate()
	targetExists = false
	c.Fire("PLAYER_TARGET_CHANGED")
	c.Advance(0.1)
	AssertEq(pq:Evaluate(), "Consecration", "Vanishing melee Rogue must trigger Consecration UNSTEALTH!")
	AssertEq(pq.currentPvpLabel, "UNSTEALTH!", "Label must be UNSTEALTH!")
end)

Test("69. Strict PvE and AV Boss isolation: NPC target inside Battleground uses pure PvE rotation", function()
	local c = CreateEnv({
		inCombat = true,
		swingInRange = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.UnitIsPlayer = function() return false end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr", 20288)
	c.Advance(1.6)

	local pq = c.ns:GetModule("PriorityQueue")
	AssertEq(pq:Evaluate(), "Judgement", "NPC boss in AV must stay on pure PvE Judgement, never HoJ stun combo")
	AssertEq(pq.currentIsPvp, false, "NPC target inside BG must keep currentIsPvp=false")
end)

Test("70. Secret booleans from UnitIsUnit / UnitIsFriend / UnitExists on targettarget & nameplates never throw or lock HUD", function()
	local secretTrue = setmetatable({ __secret = true, val = true }, {})
	local secretFalse = setmetatable({ __secret = true, val = false }, {})
	local c = CreateEnv({
		inCombat = true,
		swingInRange = true,
		nameplates = {
			{ unit = "nameplate1", hostile = true, dead = false, inRange = true },
		},
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Seal of Command"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
	})
	c.env.IsInGroup = function() return true end
	c.env.UnitIsPlayer = function(u)
		if u == "nameplate1" then return secretTrue end
		return u == "target"
	end
	c.env.UnitExists = function(u)
		if u == "targettarget" then return true end
		return true
	end
	c.env.UnitIsUnit = function() return secretTrue end
	c.env.UnitIsFriend = function() return secretFalse end
	c.env.UnitClass = function(u)
		if u == "targettarget" then return "Priest", "PRIEST" end
		return "Warrior", "WARRIOR"
	end

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	local ui = c.ns:GetModule("UI")
	local pq = c.ns:GetModule("PriorityQueue")
	local cur = pq:Evaluate()
	Assert(cur ~= nil, "Evaluation with secret unit booleans must succeed")
	Assert(pq.currentPvpLabel ~= "PEEL!", "Secret UnitIsUnit/UnitIsFriend must never trigger false PEEL!")
	ui:Refresh()
	AssertEq(ui.consecutiveErrors, 0, "HUD Refresh must stay at 0 consecutive errors")
	AssertEq(ui.frame:IsShown(), true, "HUD must remain visible when targettarget booleans are secret")
end)

Test("71. Battleground teammate click-to-buff works with secret auras via cast tracking and death reset", function()
	local deadUnits = {}
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19834,
			["Retribution Aura"] = 7294,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Blessing of Might"] = true,
			["Retribution Aura"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.C_UnitAuras.GetAuraDataByIndex = function()
		error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'RetPulse'")
	end
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 2 end
	c.env.UnitExists = function(u) return u == "raid1" or u == "raid2" end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsDeadOrGhost = function(u) return deadUnits[u] == true end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitName = function(u)
		if u == "raid1" then return "Grom" end
		if u == "raid2" then return "Jaina" end
		return "MyPaladin"
	end
	c.env.UnitClass = function(u)
		if u == "raid1" then return "Warrior", "WARRIOR" end
		if u == "raid2" then return "Mage", "MAGE" end
		return "Paladin", "PALADIN"
	end
	c.env.C_Spell.IsSpellInRange = function(_, u) return u == "raid1" or u == "raid2" end

	local tracker = c.ns:GetModule("CombatTracker")
	c.Fire("PLAYER_ENTERING_WORLD")

	-- 1st missing teammate: raid1 (Grom) -> Blessing of Kings
	local spell, unit, uname = tracker:GetMissingGroupBlessing()
	AssertEq(spell, "Blessing of Kings", "BG teammate raid1 should get Blessing of Kings")
	AssertEq(unit, "raid1", "First unit should be raid1")
	AssertEq(uname, "Grom", "First unit name should be Grom")

	-- Cast Blessing of Kings on Grom -> moves automatically to raid2 (Jaina)
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Grom-Realm", "cast-1", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 20217)
	spell, unit, uname = tracker:GetMissingGroupBlessing()
	AssertEq(spell, "Blessing of Kings", "BG teammate raid2 should now be suggested")
	AssertEq(unit, "raid2", "Second unit should be raid2")
	AssertEq(uname, "Jaina", "Second unit name should be Jaina")

	-- Cast Blessing of Kings on Jaina -> all teammates covered, goes silent
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Jaina", "cast-2", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 20217)
	AssertEq(tracker:GetMissingGroupBlessing(), nil, "All buffed BG teammates should stop suggesting")

	-- Grom dies and resurrects -> cast-tracker forgets his old buff and suggests Grom again
	deadUnits["raid1"] = true
	tracker:GetMissingGroupBlessing()
	deadUnits["raid1"] = false
	spell, unit, uname = tracker:GetMissingGroupBlessing()
	AssertEq(spell, "Blessing of Kings", "Resurrected BG teammate should be re-suggested")
	AssertEq(unit, "raid1", "Resurrected unit must be raid1")
	AssertEq(uname, "Grom", "Resurrected unit name must be Grom")
end)

Test("72. BG buff filter skips invisible/dead/unreadable-range teammates, handles secret castGUID & UnitName, and skips failed casts", function()
	local secretVal = setmetatable({ __secret = true }, {
		__tostring = function() error("secret") end,
	})
	local deadMap = { raid1 = true } -- raid1 is dead (UnitIsDead=true even if UnitIsDeadOrGhost=false)
	local visibleMap = { raid1 = true, raid2 = false, raid3 = true, raid4 = true, raid5 = true }
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 5 end
	c.env.UnitExists = function(u) return u == "raid1" or u == "raid2" or u == "raid3" or u == "raid4" or u == "raid5" end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsVisible = function(u) return visibleMap[u] == true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsDead = function(u) return deadMap[u] == true end
	c.env.UnitIsGhost = function() return false end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitName = function(u)
		if u == "raid4" then return secretVal end
		if u == "raid5" then return "Thrall" end
		return u
	end
	c.env.UnitClass = function() return "Warrior", "WARRIOR" end
	c.env.C_Spell.IsSpellInRange = function(_, u)
		if u == "raid3" then return nil end -- unknown/nil range must NOT default to inRange=true!
		if u == "raid4" or u == "raid5" then return true end
		return false
	end

	local tracker = c.ns:GetModule("CombatTracker")
	c.Fire("PLAYER_ENTERING_WORLD")

	-- raid1 (dead), raid2 (invisible/far), raid3 (nil range) must ALL be skipped -> goes straight to raid4!
	local spell, unit = tracker:GetMissingGroupBlessing()
	AssertEq(unit, "raid4", "Dead (raid1), invisible (raid2), and unknown-range (raid3) must be skipped -> raid4")
	AssertEq(spell, "Blessing of Kings", "raid4 gets Blessing of Kings")

	-- Secret castGUID + secret targetName must NOT crash and must mark raid4 buffed via lastSuggestedBuffUnit
	c.Fire("UNIT_SPELLCAST_SENT", "player", secretVal, secretVal, 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", secretVal, 20217)

	spell, unit = tracker:GetMissingGroupBlessing()
	AssertEq(unit, "raid5", "After casting on raid4 with secret castGUID/name, must advance to raid5 (never repeat raid4)")

	-- If raid5 returns Out of range error, immediately skip raid5 for 10s
	c.Fire("UI_ERROR_MESSAGE", 1, "Out of range.")
	AssertEq(tracker:GetMissingGroupBlessing(), nil, "Failed Out of range cast must skip raid5 immediately")
end)

Test("73. HUD click-to-buff PreClick marks exact teammate even when UNIT_SPELLCAST_SENT says Unknown or cross-realm (*)", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 2 end
	c.env.UnitExists = function(u) return u == "raid1" or u == "raid2" end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitName = function(u)
		if u == "raid1" then return "Иван" end
		if u == "raid2" then return "Morthor (*)" end
		return "MyPaladin"
	end
	c.env.UnitGUID = function(u) return "Guid-" .. tostring(u) end
	c.env.UnitClass = function() return "Warrior", "WARRIOR" end
	c.env.C_Spell.IsSpellInRange = function(_, u) return u == "raid1" or u == "raid2" end

	local ui = c.ns:GetModule("UI")
	local tracker = c.ns:GetModule("CombatTracker")
	c.ns.db.lastOwnBlessing = { name = "Blessing of Kings", expiresAt = c.env.time() + 300 }
	tracker.ownBlessings = { ["Blessing of Kings"] = true }
	tracker.ownBlessingExpiry = { ["Blessing of Kings"] = c.env.GetTime() + 300 }
	c.Fire("PLAYER_ENTERING_WORLD")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "BUFF: |cffc79c6eИван|r", "Initial HUD must suggest class-colored Иван")
	AssertEq(ui.clickUnit, "raid1", "clickUnit must be raid1")

	-- Simulate clicking HUD (PreClick) + Blizzard reporting "Unknown" in UNIT_SPELLCAST_SENT
	tracker:NoteBuffClick(ui.clickUnit, ui.clickUnitName, ui.clickSpell)
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Unknown", "c1", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 20217)

	AssertEq(ui.status:GetText(), "BUFF: |cffc79c6eMorthor (*)|r", "After buffing Иван, HUD must immediately advance to class-colored Morthor (*)")
	AssertEq(ui.clickUnit, "raid2", "clickUnit must now be raid2")

	-- Second click with cross-realm "Morthor-Icecrown" in SENT -> advances to no remaining buffs
	tracker:NoteBuffClick(ui.clickUnit, ui.clickUnitName, ui.clickSpell)
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Morthor-Icecrown", "c2", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 20217)
	AssertEq(tracker:GetMissingGroupBlessing(), nil, "Both Иван and Morthor must stay marked buffed")
end)

Test("74. BG self-buff reminder, self Freedom overwrite, currentInRange=false propagation, and persisted weapon speed", function()
	local savedDB = {}
	local speedSecret = false
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		weaponSpeed = 3.50,
		weaponItemID = 19854,
		savedDB = savedDB,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Freedom"] = 1044,
			["Retribution Aura"] = 7294,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Blessing of Freedom"] = true,
			["Retribution Aura"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Command"] = true,
		},
		inRangeSpells = {
			["Judgement"] = false,
			["Holy Strike"] = false,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.UnitAttackSpeed = function()
		if speedSecret then return setmetatable({ __secret = true }, {}) end
		return 3.50
	end

	local tracker = c.ns:GetModule("CombatTracker")
	local ui = c.ns:GetModule("UI")
	local engine = c.ns:GetModule("WeaponEngine")
	AssertEq(savedDB.weaponSpeedCache[19854], 3.5, "Readable weapon speed must persist in weaponSpeedCache")

	-- Entering BG unbuffed -> immediately suggests player's own Blessing of Kings on unit="player"
	c.Fire("PLAYER_ENTERING_WORLD")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "BUFF MISSING", "Unbuffed BG entry must prompt BUFF MISSING")
	AssertEq(ui.clickUnit, "player", "Self-buff click-to-cast must force unit='player'")

	-- Clicking BUFF MISSING on HUD (PreClick passes unit="player", unitName="You") clears reminder
	tracker:NoteBuffClick(ui.clickUnit, ui.clickUnitName, ui.clickSpell)
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Unknown", "b1", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b1", 20217)
	AssertEq(tracker:GetMissingBlessing(), nil, "Clicking BUFF MISSING on HUD in BG must clear self-buff reminder")
	Assert(ui.status:GetText() ~= "BUFF MISSING", "HUD must immediately clear BUFF MISSING after self click-to-cast")
	Assert(savedDB.lastOwnBlessing and savedDB.lastOwnBlessing.name == "Blessing of Kings", "Self-buff must persist in DB")

	-- Advancing 245s (< 60s left on 300s Blessing) triggers early refresh even in BG!
	c.Advance(245)
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Kings", "Own Blessing with <60s left in BG must trigger refresh")

	-- Re-buff, then cast Blessing of Freedom on self -> overwrites own stat Blessing and prompts Kings again!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "b2", 20217)
	AssertEq(tracker:GetMissingBlessing(), nil, "Fresh self-blessing clears reminder")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "bf1", 1044)
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Kings", "Self Blessing of Freedom must invalidate stat blessing and re-prompt Kings")

	-- Out-of-range spell in PriorityQueue must preserve false (not convert false -> nil)
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)
	local pq = c.ns:GetModule("PriorityQueue")
	c.env.UnitExists = function(u) return u == "target" end
	c.env.UnitCanAttack = function(_, u) return u == "target" end
	pq:Evaluate()
	AssertEq(pq.currentInRange, false, "Out-of-range ability must set currentInRange=false, never nil")

	-- Simulate /reload inside BG where UnitAttackSpeed is secret -> weaponSpeed restores from weaponSpeedCache
	speedSecret = true
	local c2 = CreateEnv({
		inCombat = false,
		weaponItemID = 19854,
		weaponSpeedSecret = true,
		savedDB = savedDB,
	})
	AssertEq(c2.ns:GetModule("WeaponEngine").weaponSpeed, 3.5, "BG reload with secret weapon speed must restore from cache")
end)

Test("75. Fast weapon (<=2.5s) Judgement fires BEFORE Seal of Fury twist, and imminent swing jumps twist ahead of Holy Strike", function()
	local c = CreateEnv({
		playerLevel = 60,
		weaponSpeed = 2.40,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Seal of Fury"] = 1311656,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Seal of Fury"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	local pq = c.ns:GetModule("PriorityQueue")
	local ui = c.ns:GetModule("UI")
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr", 20288)
	c.Advance(1.6)

	-- Build 3 Righteousness echoes; leave 0.9s until next swing (imminent!)
	for _ = 1, 3 do
		c.Fire("PLAYER_SWING", 2.40, 0)
		c.Advance(2.40)
	end
	AssertEq(c.ns:GetModule("CombatTracker"):GetEchoes(), 3, "3 echoes built on fast weapon")
	c.Fire("PLAYER_SWING", 2.40, 0)
	c.Advance(1.5) -- 0.9s remaining on 2.40s swing, echoes = 3, BOTH Judgement and Holy Strike ready!

	-- 1. Off-GCD Judgement MUST come before Seal of Fury (otherwise Fury blocks Judgement!)
	local cur1 = pq:Evaluate()
	AssertEq(cur1, "Judgement", "Judgement must ALWAYS fire before twisting into Seal of Fury")
	ui:Refresh()
	Assert(ui.status:GetText() ~= "SWAP NOW", "SWAP NOW must NOT show while icon is Judgement")

	-- 2. Cast off-GCD Judgement -> 0.9s left on swing (imminent <= 1.75s), so Seal of Fury jumps AHEAD of Holy Strike!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	local cur2, nxt2 = pq:Evaluate()
	AssertEq(cur2, "Seal of Fury", "Imminent swing (0.9s left) must jump Seal of Fury ahead of Holy Strike")
	AssertEq(nxt2, "Holy Strike", "Holy Strike sits right behind imminent Seal Swap")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "SWAP NOW", "SWAP NOW lights up when the recommended icon IS the Seal Swap")
end)

Test("76. Medium bracket (2.6-3.2s) 2+1 twist survives Windfury double-echo in Command and displays X/2 echo cap", function()
	local c = CreateEnv({
		playerLevel = 60,
		weaponSpeed = 3.00, -- Bladewind (3.00s -> medium: 2x SoR + 1x SoC)
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	local ui = c.ns:GetModule("UI")
	c.SetCombat(true)

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr", 20288)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Advance(1.6)

	-- 1 swing -> 1/2 echoes
	c.Fire("PLAYER_SWING", 3.00, 0)
	c.Advance(1.0)
	pq:Evaluate()
	ui:Refresh()
	Assert(ui.echoText:GetText():find("^1/2") ~= nil, "Medium bracket must display 1/2 echo target, got: " .. tostring(ui.echoText:GetText()))
	AssertEq(ui.pips[3]:IsShown(), false, "3rd pip stays hidden when target cap is 2")

	-- 2nd swing -> 2/2 echoes -> twist to Seal of Command!
	c.Advance(2.1)
	c.Fire("PLAYER_SWING", 3.00, 0)
	c.Advance(1.0)
	AssertEq(pq:Evaluate(), "Seal of Command", "At 2/2 echoes in medium bracket, must swap to Seal of Command")

	-- Cast Seal of Command, then simulate detonation swing + Windfury proc (2 swings under SoC -> echoes = 2 == primaryStacks!)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)
	tracker:CountEcho("Seal of Command") -- detonation swing (echoes = 1, swingsWithSeal = 1)
	tracker:CountEcho("Seal of Command") -- Windfury extra hit (echoes = 2, swingsWithSeal = 2)
	AssertEq(tracker:GetEchoes(), 2, "Windfury stores a 2nd Command echo")

	pq.cdUntil["Judgement"] = c.env.GetTime() + 5.0
	pq.cdUntil["Holy Strike"] = c.env.GetTime() + 5.0
	AssertEq(pq:Evaluate(), "Seal of Righteousness", "Must return to Seal of Righteousness even when echoes == primaryStacks (2)")
end)

Test("77. Leveling (lvl 20-39 without Unsealed Wrath) uses Seal of Command on 2.6-3.2s 2H weapons and activates 3 brackets at lvl 40+", function()
	local known = {
		["Seal of Command"] = 20375,
		["Seal of Righteousness"] = 20288,
		["Seal of Fury"] = 1311656,
		["Judgement"] = 20271,
		["Holy Strike"] = 678,
	}
	-- 1. Level 26 Paladin with Verigan's Fist (3.20s) or Mograine's Might (2.80s), NO Unsealed Wrath
	local cLvl = CreateEnv({
		playerLevel = 26,
		weaponSpeed = 3.20,
		knownSpells = known,
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Seal of Fury"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	local engLvl = cLvl.ns:GetModule("WeaponEngine")
	local pqLvl = cLvl.ns:GetModule("PriorityQueue")
	AssertEq(engLvl.hasUnsealedWrath, false, "Level 26 Paladin does not have Unsealed Wrath")
	AssertEq(engLvl:GetRotation().primary, "Seal of Command", "3.20s 2H while leveling without UW must use Seal of Command")
	AssertEq(engLvl:GetRotation().secondary, nil, "Without UW, no secondary seal twist")
	cLvl.SetCombat(true)
	AssertEq(pqLvl:Evaluate(), "Seal of Command", "Opener seal at lvl 26 with 3.20s 2H must be Seal of Command")

	-- Fast 1H weapon (2.30s) at lvl 26 still uses Seal of Righteousness
	local cFast = CreateEnv({
		playerLevel = 26,
		weaponSpeed = 2.30,
		knownSpells = known,
		usableSpells = { ["Seal of Command"] = true, ["Seal of Righteousness"] = true, ["Judgement"] = true, ["Holy Strike"] = true },
	})
	AssertEq(cFast.ns:GetModule("WeaponEngine"):GetRotation().primary, "Seal of Righteousness", "Fast 2.30s 1H at lvl 26 uses Seal of Righteousness")

	-- Learn Unsealed Wrath at lvl 40+ with 3.00s weapon -> switches to video medium bracket (2x SoR -> 1x SoC)
	known["Unsealed Wrath"] = 1310735
	local c40 = CreateEnv({
		playerLevel = 42,
		weaponSpeed = 3.00,
		knownSpells = known,
		usableSpells = { ["Seal of Command"] = true, ["Seal of Righteousness"] = true, ["Judgement"] = true, ["Holy Strike"] = true },
	})
	local rot40 = c40.ns:GetModule("WeaponEngine"):GetRotation()
	AssertEq(rot40.primary, "Seal of Righteousness", "With Unsealed Wrath on 3.00s weapon, primary becomes Seal of Righteousness")
	AssertEq(rot40.primaryStacks, 2, "Medium UW bracket builds 2 stacks")
	AssertEq(rot40.secondary, "Seal of Command", "Medium UW bracket detonates with 1x Seal of Command")
end)

Test("78. Dynamic Hammer of Wrath castTime: 1.0s at lvl 44 requires swing window, 0s with 5/5 Champion of the Light fires anytime", function()
	local howCastMs = 1000
	local c = CreateEnv({
		playerLevel = 60,
		weaponSpeed = 3.50,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Wrath"] = 24275,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Wrath"] = true,
			["Seal of Command"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Wrath"] = true,
		},
	})
	local origInfo = c.env.C_Spell.GetSpellInfo
	c.env.C_Spell.GetSpellInfo = function(idOrName)
		local info = origInfo(idOrName)
		if info and info.name == "Hammer of Wrath" then
			info.castTime = howCastMs
		end
		return info
	end

	local pq = c.ns:GetModule("PriorityQueue")
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)

	-- Swing has only 0.6s remaining:
	c.Fire("PLAYER_SWING", 3.50, 0)
	c.Advance(2.9)

	-- 1. At lvl 44 (castTime = 1000ms): 0.6s < 1.15s, so HoW waits to avoid clipping white swing -> Holy Strike fires
	AssertEq(pq:Evaluate(), "Holy Strike", "1.0s castTime Hammer of Wrath must not clip imminent white swing (0.6s left)")

	-- 2. At lvl 60 with 5/5 Champion of the Light (castTime = 0ms instant): fires immediately even with 0.6s left!
	howCastMs = 0
	AssertEq(pq:Evaluate(), "Hammer of Wrath", "Instant-cast Hammer of Wrath (castTime=0) must fire freely without swingOpen block")
end)

Test("79. Seal of the Crusader on login/reload never corrupts weaponSpeedCache (TOC order + Tooltip speed + schema 6 migration)", function()
	-- 1. Schema 5 -> 6 migration wipes pre-existing corrupted cache ([5322] = 1.64)
	local preCorruptedDB = {
		schema = 5,
		weaponSpeedCache = { [5322] = 1.64 },
	}
	-- Simulate login while Seal of the Crusader (+40% speed -> 2.30 / 1.40 = 1.6428) is ALREADY active on player!
	local c = CreateEnv({
		inCombat = false,
		weaponItemID = 5322,
		weaponSpeed = 2.30 / 1.40,
		savedDB = preCorruptedDB,
		playerAuras = {
			{ name = "Seal of the Crusader", spellId = 20305, sourceUnit = "player", expirationTime = 1020 },
		},
	})
	local engine = c.ns:GetModule("WeaponEngine")
	AssertEq(c.ns.db.schema, 7, "DB schema must migrate to 7")
	AssertEq(engine.weaponSpeed, 2.3, "WeaponEngine must detect Seal of the Crusader on login before CombatTracker:OnLogin and restore 2.30s")
	AssertEq(c.ns.db.weaponSpeedCache[5322], nil, "Crusader-estimated speed must not overwrite clean cache")

	-- 2. Tooltip printed weapon speed overrides any haste/buff distortion and caches exact printed speed
	c.env.C_TooltipInfo = {
		GetInventoryItem = function(_, slot)
			if slot == 16 then
				return { lines = { { leftText = "Two-Hand", rightText = "Speed 3.50" } } }
			end
			return nil
		end,
	}
	c.SetWeaponItemID(19854)
	c.Fire("PLAYER_EQUIPMENT_CHANGED")
	AssertEq(engine.weaponSpeed, 3.5, "Tooltip speed reader must extract exact 3.50s base speed despite Crusader aura")
	AssertEq(c.ns.db.weaponSpeedCache[19854], 3.5, "Tooltip speed must persist cleanly to weaponSpeedCache")
end)

Test("80. Secret UnitCreatureType in dungeon combat preserves Exorcism via pre-combat observation & manual cast confirmation", function()
	local secretStr = setmetatable({ __secret = true }, { __tostring = function() error("secret") end })
	local creatureSecret = false
	local c = CreateEnv({
		playerLevel = 30,
		targetType = "Undead",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Exorcism"] = 879,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Exorcism"] = true,
			["Seal of Command"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Exorcism"] = true,
		},
	})
	c.env.UnitCreatureType = function()
		if creatureSecret then return secretStr end
		return "Undead"
	end

	-- 1. Select Undead target out of combat (readable), then enter combat where UnitCreatureType turns secret
	c.Fire("PLAYER_TARGET_CHANGED")
	creatureSecret = true
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)
	local pq = c.ns:GetModule("PriorityQueue")
	pq.cdUntil["Judgement"] = c.env.GetTime() + 6.0
	pq.cdUntil["Holy Strike"] = c.env.GetTime() + 6.0
	AssertEq(pq:Evaluate(), "Exorcism", "Pre-combat Undead observation must keep Exorcism working when UnitCreatureType turns secret")

	-- 2. Fresh pull starting with secret target: stays conservative (nil), until player casts Exorcism once -> unlocks pull!
	c.SetCombat(false)
	c.Fire("PLAYER_TARGET_CHANGED") -- secret on target select too!
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc2", 20375)
	c.Advance(1.6)
	pq.cdUntil["Judgement"] = c.env.GetTime() + 6.0
	pq.cdUntil["Holy Strike"] = c.env.GetTime() + 6.0
	Assert(pq:Evaluate() ~= "Exorcism", "Unknown secret target must not guess Exorcism blindly")

	-- Player manually casts Exorcism on an Undead mob in the pull -> next tab-target in same pull allows Exorcism!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "exo1", 879)
	c.Advance(15.5)
	c.Fire("PLAYER_TARGET_CHANGED")
	pq.cdUntil["Judgement"] = c.env.GetTime() + 6.0
	pq.cdUntil["Holy Strike"] = c.env.GetTime() + 6.0
	AssertEq(pq:Evaluate(), "Exorcism", "Confirmed Undead pull must keep Exorcism active across tab-targets in same pull")

	-- Invalid target error immediately suppresses Exorcism on non-Undead mob in mixed pack
	c.Fire("UI_ERROR_MESSAGE", 1, "Target is not Undead or Demon.")
	Assert(pq:Evaluate() ~= "Exorcism", "Invalid target error must immediately suppress Exorcism")
end)

Test("81. PvP firewall: Level 60 Unsealed Wrath Paladin with fast weapon never leaks Seal of Fury twist onto player targets", function()
	local c = CreateEnv({
		playerLevel = 60,
		inCombat = true,
		weaponSpeed = 2.30,
		swingInRange = true,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Seal of Fury"] = 1311656,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Seal of Fury"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc", 20375)
	c.Advance(1.6)

	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	for _ = 1, 3 do
		tracker:CountEcho("Seal of Command")
	end
	AssertEq(tracker:GetEchoes(), 3, "3 echoes accumulated against enemy player")

	local cur = pq:Evaluate()
	Assert(cur ~= "Seal of Fury" and cur ~= "Seal of Righteousness", "PvP rotation must NEVER twist into PvE secondary seals, got: " .. tostring(cur))
	AssertEq(cur, "Hammer of Justice", "PvP Stun Combo remains 100% intact")
end)

local function CreateFriendlyTargetTestEnv(opts)
	opts = opts or {}
	local state = {
		targetExists = opts.targetExists ~= false,
		targetHostile = opts.targetHostile == true,
		targetFriend = opts.targetFriend,
		targetIsSelf = opts.targetIsSelf == true,
		targetIsPlayer = opts.targetIsPlayer,
		targetName = opts.targetName or "Dahl",
		targetGuid = opts.targetGuid or "Player-1-AAAA",
		targetClass = opts.targetClass or "WARRIOR",
		targetClassName = opts.targetClassName or "Warrior",
		targetPowerType = opts.targetPowerType,
		playerName = opts.playerName or "Mormant Sfintit",
		playerAuras = opts.playerAuras or {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 },
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 },
		},
		targetAuras = opts.targetAuras or {},
	}
	if state.targetPowerType == nil then
		state.targetPowerType = (state.targetClass == "MAGE") and 0 or 1
	end
	if state.targetFriend == nil then
		state.targetFriend = not state.targetHostile
	end
	if state.targetIsPlayer == nil then
		state.targetIsPlayer = not state.targetHostile
	end

	local c = CreateEnv({
		inCombat = false,
		weaponSpeed = opts.weaponSpeed or 3.40,
		knownSpells = opts.knownSpells or {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19834,
			["Blessing of Wisdom"] = 19850,
			["Retribution Aura"] = 7294,
			["Seal of Command"] = 20375,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = opts.usableSpells or {
			["Blessing of Kings"] = true,
			["Blessing of Might"] = true,
			["Blessing of Wisdom"] = true,
			["Retribution Aura"] = true,
			["Seal of Command"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	if opts.visibility then c.ns.db.visibility = opts.visibility end
	c.env.IsInGroup = function() return false end
	c.env.UnitExists = function(u)
		if u == "target" then return state.targetExists end
		return true
	end
	c.env.UnitCanAttack = function(_, u)
		return u == "target" and state.targetExists and state.targetHostile
	end
	c.env.UnitIsPlayer = function(u)
		return u == "target" and state.targetIsPlayer
	end
	c.env.UnitIsFriend = function(_, u)
		if u == "target" then return state.targetFriend end
		return true
	end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b)
		if state.targetIsSelf and ((a == "target" and b == "player") or (a == "player" and b == "target")) then
			return true
		end
		return a == b
	end
	c.env.UnitClass = function(u)
		if u == "target" and not state.targetIsSelf then
			return state.targetClassName, state.targetClass
		end
		return "Paladin", "PALADIN"
	end
	c.env.UnitPowerType = function() return state.targetPowerType end
	c.env.UnitName = function(u)
		if u == "target" and not state.targetIsSelf then return state.targetName end
		return state.playerName
	end
	c.env.UnitGUID = function(u)
		if u == "target" and not state.targetIsSelf then return state.targetGuid end
		return "Player-1-SELF"
	end
	c.env.C_Spell.IsSpellInRange = function() return true end
	c.env.C_UnitAuras.GetAuraDataByIndex = function(u, idx)
		if u == "player" then return state.playerAuras[idx] end
		if u == "target" then return state.targetAuras[idx] end
		return nil
	end
	return c, state
end

Test("82. Buffing friendly target A does not skip friendly target B via volatile 'target' unit token and handles Forever surnames", function()
	local c, s = CreateFriendlyTargetTestEnv({
		targetName = "Dahl",
		targetGuid = "Player-1-AAAA",
	})

	local tracker = c.ns:GetModule("CombatTracker")
	local ui = c.ns:GetModule("UI")
	tracker:RefreshSeal()
	ui:Refresh()

	local spell, unit, unitName = tracker:GetMissingTargetBlessing()
	AssertEq(spell, "Blessing of Kings", "Friendly target Dahl missing Kings gets Blessing of Kings")
	AssertEq(unit, "target", "Unit is target")
	AssertEq(unitName, "Dahl", "Name is Dahl")

	-- Simulate clicking HUD & casting with Forever surname in UNIT_SPELLCAST_SENT
	tracker:NoteBuffClick("target", "Dahl", "Blessing of Kings")
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Dahl Licious", "c1", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 20217)
	AssertEq(tracker.castBuffedByUnit["target"], nil, "Volatile 'target' token must never be stored in castBuffedByUnit")

	-- Switch immediately (< 10s) to friendly target B (Anjoyek) with no buffs -> must prompt Blessing of Kings!
	c.Advance(2.0)
	s.targetName = "Anjoyek"
	s.targetGuid = "Player-1-BBBB"
	s.targetAuras = {}
	c.Fire("PLAYER_TARGET_CHANGED")

	local spellB, _, nameB = tracker:GetMissingTargetBlessing()
	AssertEq(spellB, "Blessing of Kings", "Switching to unbuffed Anjoyek within 10s must still suggest Blessing of Kings")
	AssertEq(nameB, "Anjoyek", "Suggested target name must be Anjoyek")

	-- Switch back to Dahl (even before aura sync) -> recognized as buffed via castBuffedByName ("Dahl")
	s.targetName = "Dahl"
	s.targetGuid = "Player-1-AAAA"
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tracker:GetMissingTargetBlessing(), nil, "Switching back to Dahl must recognize him as already buffed via castBuffedByName")
	AssertEq(tracker:IsTargetBuffCovered(), true, "Dahl must be marked targetBuffCovered")
end)

Test("83. Friendly target with other Paladins' blessings never recommends Seal of Command, shows Target buffed, and disarms clickBtn", function()
	local c, s = CreateFriendlyTargetTestEnv({
		visibility = "always",
		targetName = "Nukerizer",
		targetClass = "MAGE",
		targetClassName = "Mage",
		targetAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "other", expirationTime = 4000 },
			{ name = "Blessing of Wisdom", spellId = 19850, sourceUnit = "other", expirationTime = 4000 },
			{ name = "Blessing of Might", spellId = 19834, sourceUnit = "other", expirationTime = 4000 },
		},
	})

	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	local ui = c.ns:GetModule("UI")
	local attrs = {}
	ui.clickBtn.SetAttribute = function(_, k, v) attrs[k] = v end

	-- 1. Friendly Mage already buffed by other Paladins, player has NO seal -> must NOT recommend Seal of Command
	tracker:RefreshSeal()
	AssertEq(pq:Evaluate(), nil, "Friendly target out of combat must not recommend Seal of Command")
	ui:Refresh()
	AssertEq(ui.label:GetText(), "Target buffed", "HUD label must show Target buffed")
	AssertEq(ui.status:GetText(), "Blessings active", "HUD status must show Blessings active")
	AssertEq(attrs.spell, nil, "clickBtn must be disarmed when targeting already-buffed friendly player")

	-- 2. Player has Seal of Command active (5.4s left, then 2.0s left) while targeting friendly Mage -> must NOT show Active 5.4s or SEAL 2.0s
	s.playerAuras[3] = { name = "Seal of Command", spellId = 20375, sourceUnit = "player", expirationTime = c.env.GetTime() + 5.4 }
	tracker:RefreshSeal()
	ui:Refresh()
	AssertEq(ui.label:GetText(), "Target buffed", "Friendly target with active Seal on player must still show Target buffed, not Seal of Command")
	AssertEq(ui.status:GetText(), "Blessings active", "Status must stay Blessings active, not Active 5.4s")

	c.Advance(3.4) -- 2.0s left on Seal
	tracker:RefreshSeal()
	ui:Refresh()
	Assert(ui.status:GetText() ~= "SEAL 2.0s", "Must not flash SEAL 2.0s warning on friendly target")

	-- 3. Idle out of combat with no target and no Seal -> must NOT recommend Seal of Command
	s.targetExists = false
	s.playerAuras[3] = nil
	tracker:RefreshSeal()
	AssertEq(pq:Evaluate(), nil, "Idle out of combat with no target and no Seal must not recommend Seal of Command")

	-- 4. Targeting a hostile mob out of combat still recommends the opener Seal
	s.targetExists = true
	s.targetHostile = true
	s.targetFriend = false
	s.targetIsPlayer = false
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(pq:Evaluate(), "Seal of Command", "Targeting a hostile mob out of combat must still recommend Seal of Command opener")
end)

Test("84. clickBtn anchors strictly to UIParent (never main/frame) and SyncClickBtnAnchor tracks position/scale out of combat", function()
	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Retribution Aura"] = 7294,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Retribution Aura"] = true,
		},
		playerAuras = {},
	})
	local ui = c.ns:GetModule("UI")
	ui.main.GetCenter = function() return 420, 310 end
	ui.main.GetSize = function() return 44, 44 end

	c.ns.db.scale = 1.25
	ui:ApplyScale()
	ui:Refresh()

	local point, relTo, relPoint, x, y = ui.clickBtn:GetPoint(1)
	AssertEq(point, "CENTER", "clickBtn anchor point must be CENTER")
	AssertEq(relTo, c.env.UIParent, "clickBtn must anchor to UIParent, never to main or frame")
	AssertEq(relPoint, "BOTTOMLEFT", "clickBtn relativePoint must be BOTTOMLEFT")
	AssertEq(x, 420, "clickBtn X coordinate must match main center")
	AssertEq(y, 310, "clickBtn Y coordinate must match main center")
	AssertEq(ui.clickBtn:GetScale(), 1.25, "clickBtn scale must match frame scale")
	Assert(relTo ~= ui.main and relTo ~= ui.frame, "clickBtn must never anchor to main or frame")
end)

Test("85. Manual Forever-surname Blessing casts, stale click rejection, and non-friendly/self target HUD classification", function()
	-- 1. Manual keybind cast (no HUD click, no suggestion) with Forever surname in UNIT_SPELLCAST_SENT
	local c, s = CreateFriendlyTargetTestEnv({
		visibility = "always",
		targetName = "Dahl",
		targetGuid = "Player-1-AAAA",
		playerName = "Mormant",
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local ui = c.ns:GetModule("UI")
	tracker:RefreshSeal()

	c.Fire("UNIT_SPELLCAST_SENT", "player", "Dahl Licious", "m1", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "m1", 20217)
	AssertEq(tracker:GetMissingTargetBlessing(), nil, "Manual keybind cast with Forever surname must mark Dahl buffed")
	AssertEq(tracker:ResolveClassForTargetName("Dahl Licious"), "WARRIOR", "ResolveClassForTargetName must match Forever surname")

	-- Forever surname on self-cast marks player's own blessing active
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Mormant Sfintit", "m2", 19834)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "m2", 19834)
	Assert(tracker.ownBlessings and tracker.ownBlessings["Blessing of Might"] == true, "Self-cast with Forever surname must update ownBlessings")

	-- 2. Stale lastClickedBuff on Player A (failed click) followed by manual cast on Player B must NOT mark Player A buffed
	s.targetName = "Anjoyek"
	s.targetGuid = "Player-1-BBBB"
	c.Fire("PLAYER_TARGET_CHANGED")
	tracker:NoteBuffClick("target", "Anjoyek", "Blessing of Kings")
	c.Advance(0.5)
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Thrall Doomhammer", "m3", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "m3", 20217)
	local spellA, _, nameA = tracker:GetMissingTargetBlessing()
	AssertEq(spellA, "Blessing of Kings", "Failed click on Anjoyek followed by cast on Thrall must NOT mark Anjoyek buffed")
	AssertEq(nameA, "Anjoyek", "Anjoyek must still be suggested")

	-- 3. Dead enemy corpse / neutral unattackable NPC / self target must NOT show 'Friendly target' and keeps passive seal display
	s.playerAuras[3] = { name = "Seal of Command", spellId = 20375, sourceUnit = "player", expirationTime = c.env.GetTime() + 12.0 }
	tracker:RefreshSeal()

	-- Dead enemy corpse / neutral unattackable NPC (UnitIsFriend == false, UnitCanAttack == false)
	s.targetExists = true
	s.targetHostile = false
	s.targetFriend = false
	s.targetIsPlayer = false
	c.Fire("PLAYER_TARGET_CHANGED")
	ui:Refresh()
	Assert(ui.label:GetText() ~= "Friendly target", "Non-friendly/corpse target must not show Friendly target")
	Assert(ui.status:GetText():find("^Active") ~= nil, "Non-friendly out-of-combat target must keep passive seal Active status, got: " .. tostring(ui.status:GetText()))

	-- Self target (UnitIsUnit("target", "player") == true)
	s.targetFriend = true
	s.targetIsSelf = true
	c.Fire("PLAYER_TARGET_CHANGED")
	ui:Refresh()
	Assert(ui.label:GetText() ~= "Friendly target", "Targeting self must not show Friendly target")
	Assert(ui.status:GetText():find("^Active") ~= nil, "Targeting self must keep passive seal Active status, got: " .. tostring(ui.status:GetText()))
end)

Test("86. PortraitRing: Paladin-only class-colored circular ring on player & player target, NPC/secret safe", function()
	local c = CreateEnv({
		withUnitFrames = true,
		targetExists = false,
	})
	local pr = c.ns:GetModule("PortraitRing")
	Assert(pr.slots and pr.slots.player, "Player portrait ring slot must be created")
	Assert(pr.slots.target, "Target portrait ring slot must be created")

	local pSlot = pr.slots.player
	local tSlot = pr.slots.target
	AssertEq(pSlot.frame:IsShown(), true, "Player portrait ring must be shown for Paladin")
	AssertEq(pSlot.ring:IsShown(), true, "Native circular ring must be shown by default")
	AssertEq(pSlot.glow:IsShown(), true, "Portrait glow must be shown by default")
	AssertEq(pSlot.ring._vc[1], 0.96, "Player ring red channel must match Paladin class color")
	AssertEq(pSlot.ring._vc[2], 0.55, "Player ring green channel must match Paladin class color")
	AssertEq(pSlot.ring._vc[3], 0.73, "Player ring blue channel must match Paladin class color")
	AssertEq(tSlot.frame:IsShown(), false, "Target ring must be hidden when there is no target")

	-- NPC target: ring must stay hidden
	c.SetTargetExists(true)
	c.SetTargetClass("WARRIOR", false)
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tSlot.frame:IsShown(), false, "Target ring must stay hidden on NPC targets")

	-- Player target (Mage): ring must show in Mage class color
	c.SetTargetClass("MAGE", true)
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tSlot.frame:IsShown(), true, "Target ring must appear for player target")
	AssertEq(tSlot.ring:IsShown(), true, "Target native circular ring must be visible")
	AssertEq(tSlot.ring._vc[1], 0.25, "Target ring red channel must match Mage class color")
	AssertEq(tSlot.ring._vc[2], 0.78, "Target ring green channel must match Mage class color")
	AssertEq(tSlot.ring._vc[3], 0.92, "Target ring blue channel must match Mage class color")

	-- Switch to Druid target
	c.SetTargetClass("DRUID", true)
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tSlot.ring._vc[1], 1.00, "Target ring must update to Druid color on target change")
	AssertEq(tSlot.ring._vc[2], 0.49, "Target ring green channel must update to Druid")

	-- Enemy player whose UnitClass / UnitClassBase returns a secret class token
	local secretWarrior = setmetatable({ __secret = true, val = "WARRIOR" }, {
		__tostring = function() error("secret") end,
	})
	c.SetTargetClass(secretWarrior, true)
	-- Also verify TargetFrame being momentarily hidden during PLAYER_TARGET_CHANGED does not block ring prep
	c.env.TargetFrame:Hide()
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tSlot.frame:IsShown(), true, "Enemy player with secret class token must still show target ring")
	AssertEq(tSlot.ring:IsShown(), true, "Enemy player native circular ring must be visible")
	AssertEq(tSlot.ring._vc[1].val, 0.78, "Secret red channel must pass straight through to SetVertexColor")
	AssertEq(tSlot.ring._vc[2].val, 0.61, "Secret green channel must pass straight through to SetVertexColor")
	AssertEq(tSlot.ring._vc[3].val, 0.43, "Secret blue channel must pass straight through to SetVertexColor")
	c.env.TargetFrame:Show()

	-- Secret UnitIsPlayer in combat must not throw and safely hides target ring
	local secretTag = setmetatable({ __secret = true }, {
		__tostring = function() error("secret") end,
	})
	local origUnitIsPlayer = c.env.UnitIsPlayer
	c.env.UnitIsPlayer = function(u)
		if u == "target" then return secretTag end
		return origUnitIsPlayer(u)
	end
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tSlot.frame:IsShown(), false, "Target ring must hide safely when UnitIsPlayer returns secret")
	c.env.UnitIsPlayer = origUnitIsPlayer

	-- Clear target
	c.SetTargetExists(false)
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tSlot.frame:IsShown(), false, "Target ring must hide when target is cleared")

	-- Non-Paladin must not initialize PortraitRing
	local w = CreateEnv({ playerClass = "WARRIOR", withUnitFrames = true })
	local wpr = w.ns:GetModule("PortraitRing")
	AssertEq(wpr.slots, nil, "Non-Paladin must not initialize PortraitRing slots")
end)

Test("87. PortraitRing: Settings toggles and /rp rings slash command", function()
	local c = CreateEnv({
		withUnitFrames = true,
		targetExists = true,
		targetClass = "SHAMAN",
		targetIsPlayer = true,
	})
	local pr = c.ns:GetModule("PortraitRing")
	local pSlot = pr.slots.player
	local tSlot = pr.slots.target

	AssertEq(pSlot.frame:IsShown(), true, "Player ring initially visible")
	AssertEq(tSlot.frame:IsShown(), true, "Player-target ring initially visible")
	AssertEq(pSlot.glow:IsShown(), true, "Glow initially visible")

	-- Toggle glow off
	c.ns.db.portraitRingGlow = false
	pr:Refresh()
	AssertEq(pSlot.frame:IsShown(), true, "Ring remains visible with glow disabled")
	AssertEq(pSlot.glow:IsShown(), false, "Glow hides when portraitRingGlow=false")
	AssertEq(tSlot.glow:IsShown(), false, "Target glow hides when portraitRingGlow=false")

	-- Toggle /rp rings off and back on
	c.ns:HandleSlash("rings")
	AssertEq(c.ns.db.portraitRings, false, "/rp rings must toggle portraitRings to false")
	AssertEq(pSlot.frame:IsShown(), false, "Player ring must hide when portraitRings=false")
	AssertEq(tSlot.frame:IsShown(), false, "Target ring must hide when portraitRings=false")

	c.ns:HandleSlash("rings")
	AssertEq(c.ns.db.portraitRings, true, "/rp rings must toggle portraitRings back to true")
	AssertEq(pSlot.frame:IsShown(), true, "Player ring must reappear")
	AssertEq(tSlot.frame:IsShown(), true, "Target ring must reappear")

	-- Master enabled=false hides rings
	c.ns.db.enabled = false
	c.ns:NotifySetting("enabled", false)
	AssertEq(pSlot.frame:IsShown(), false, "Player ring must hide when addon enabled=false")
	AssertEq(tSlot.frame:IsShown(), false, "Target ring must hide when addon enabled=false")
end)

Test("88. PortraitRing: Shape-aware Masque integration (Square fallback vs Circle skin & callback)", function()
	local currentSkin = { Shape = "Square", SkinID = "Modern Enhanced" }
	local registeredButtons = {}
	local groupCb
	local fakeGroup = {
		db = { Disabled = false, SkinID = "Modern Enhanced" },
		AddButton = function(_, btn, regions, btnType, strict)
			registeredButtons[#registeredButtons + 1] = {
				btn = btn,
				regions = regions,
				btnType = btnType,
				strict = strict,
			}
		end,
		RegisterCallback = function(_, fn)
			groupCb = fn
		end,
	}
	local fakeMasque = {
		Group = function(_, addon, groupName)
			if addon == "RetPulse" and groupName == "Portrait Rings" then
				return fakeGroup
			end
			return { AddButton = function() end }
		end,
		GetSkin = function(_, skinID)
			return currentSkin
		end,
	}

	local c = CreateEnv({
		withUnitFrames = true,
		targetExists = true,
		targetClass = "ROGUE",
		targetIsPlayer = true,
		masqueProvider = fakeMasque,
	})
	local pr = c.ns:GetModule("PortraitRing")
	local pSlot = pr.slots.player
	local tSlot = pr.slots.target

	AssertEq(#registeredButtons, 2, "Masque Portrait Rings group must register both player and target slots")
	AssertEq(registeredButtons[1].strict, true, "Portrait Rings must use Strict=true in Masque AddButton")
	Assert(registeredButtons[1].regions.IconBorder ~= nil, "Masque AddButton must supply IconBorder region")
	AssertEq(registeredButtons[1].regions.Normal, false, "Masque AddButton must suppress Normal region")

	-- Non-circle skin: must keep native circular ring and hide Masque frame
	AssertEq(pSlot.ring:IsShown(), true, "Non-Circle Masque skin must fall back to native circular ring")
	AssertEq(pSlot.masqueFrame:IsShown(), false, "Masque frame must stay hidden for Square/Blizzard skins")

	-- Switch to Circle skin and fire Masque callback
	currentSkin = { Shape = "Circle", SkinID = "ElvUI Circle" }
	fakeGroup.db.SkinID = "ElvUI Circle"
	Assert(type(groupCb) == "function", "PortraitRing must register a Masque group callback")
	groupCb()

	AssertEq(pSlot.ring:IsShown(), false, "Circle Masque skin must hide native ring")
	AssertEq(pSlot.masqueFrame:IsShown(), true, "Circle Masque skin must show masqueFrame")
	AssertEq(pSlot.masqueBorder._vc[1], 0.96, "Player Masque IconBorder must be tinted Paladin class color")
	AssertEq(tSlot.masqueFrame:IsShown(), true, "Target Circle Masque skin must show masqueFrame")
	AssertEq(tSlot.masqueBorder._vc[1], 1.00, "Target Masque IconBorder must be tinted Rogue class color")
	AssertEq(tSlot.masqueBorder._vc[2], 0.96, "Target Masque IconBorder green must match Rogue")

	-- Disable Masque group -> reverts to native circular ring
	fakeGroup.db.Disabled = true
	groupCb()
	AssertEq(pSlot.ring:IsShown(), true, "Disabling Masque group must revert to native circular ring")
	AssertEq(pSlot.masqueFrame:IsShown(), false, "Disabling Masque group must hide masqueFrame")
end)

Test("89. PortraitRing: Mouseover GameTooltip border class-colored on players (including secret enemy) & cleanly reset", function()
	local c = CreateEnv({
		withTooltip = true,
	})
	local pr = c.ns:GetModule("PortraitRing")
	local unitPost = c.env._tooltipPostCalls[c.env.Enum.TooltipDataType.Unit]
	Assert(unitPost and #unitPost >= 1, "TooltipDataProcessor.AddTooltipPostCall(Unit) must be registered")

	local mouseoverExists = false
	local mouseoverIsPlayer = false
	local mouseoverClass = nil
	local origExists = c.env.UnitExists
	local origIsPlayer = c.env.UnitIsPlayer
	local origClass = c.env.UnitClass
	local origClassBase = c.env.UnitClassBase

	c.env.UnitExists = function(u)
		if u == "mouseover" then return mouseoverExists end
		return origExists(u)
	end
	c.env.UnitIsPlayer = function(u)
		if u == "mouseover" then return mouseoverIsPlayer end
		return origIsPlayer(u)
	end
	c.env.UnitClass = function(u)
		if u == "mouseover" then return mouseoverClass, mouseoverClass, 1 end
		return origClass(u)
	end
	c.env.UnitClassBase = function(u)
		if u == "mouseover" then return mouseoverClass, 1 end
		return origClassBase(u)
	end

	local function FireUnitTooltip(unitToken)
		c.env._tooltipUnit = unitToken
		for _, fn in ipairs(unitPost) do
			fn(c.env.GameTooltip)
		end
	end

	-- 1. Friendly/readable Warrior player
	mouseoverExists = true
	mouseoverIsPlayer = true
	mouseoverClass = "WARRIOR"
	FireUnitTooltip("mouseover")
	local r, g, b, a = c.env.GameTooltip.NineSlice:GetBorderColor()
	AssertEq(r, 0.78, "Warrior tooltip border red channel")
	AssertEq(g, 0.61, "Warrior tooltip border green channel")
	AssertEq(b, 0.43, "Warrior tooltip border blue channel")
	AssertEq(a, 1, "Warrior tooltip border alpha")

	-- 2. Enemy player with secret class token
	local secretMage = setmetatable({ __secret = true, val = "MAGE" }, {
		__tostring = function() error("secret") end,
	})
	mouseoverClass = secretMage
	FireUnitTooltip("mouseover")
	r, g, b, a = c.env.GameTooltip.NineSlice:GetBorderColor()
	AssertEq(r.val, 0.25, "Secret enemy Mage tooltip border red channel must pass through")
	AssertEq(g.val, 0.78, "Secret enemy Mage tooltip border green channel must pass through")
	AssertEq(b.val, 0.92, "Secret enemy Mage tooltip border blue channel must pass through")

	-- 3. Hovering an NPC resets border back to white (1, 1, 1, 1)
	mouseoverIsPlayer = false
	mouseoverClass = "WARRIOR"
	FireUnitTooltip("mouseover")
	r, g, b, a = c.env.GameTooltip.NineSlice:GetBorderColor()
	AssertEq(r, 1, "NPC tooltip must reset border red to 1")
	AssertEq(g, 1, "NPC tooltip must reset border green to 1")
	AssertEq(b, 1, "NPC tooltip must reset border blue to 1")

	-- 4. When RetPulse did NOT tint (e.g. item tooltip border), OnTooltipCleared / OnHide must leave it untouched
	c.env.GameTooltip.NineSlice:SetBorderColor(0.64, 0.21, 0.93, 1)
	local clearedHook = c.env.GameTooltip:GetScript("hook_OnTooltipCleared")
	local hideHook = c.env.GameTooltip:GetScript("hook_OnHide")
	Assert(type(clearedHook) == "function", "OnTooltipCleared hook must be registered")
	Assert(type(hideHook) == "function", "OnHide hook must be registered")
	clearedHook(c.env.GameTooltip)
	r, g, b = c.env.GameTooltip.NineSlice:GetBorderColor()
	AssertEq(r, 0.64, "Non-player item tooltip border must not be overwritten on OnTooltipCleared")

	-- Tint for player then clear on OnHide
	mouseoverIsPlayer = true
	mouseoverClass = "DRUID"
	FireUnitTooltip("mouseover")
	hideHook(c.env.GameTooltip)
	r, g, b, a = c.env.GameTooltip.NineSlice:GetBorderColor()
	AssertEq(r, 1, "OnHide must reset player-tinted tooltip border back to 1")

	-- 5. Disabling tooltipClassBorder skips tinting and resets active tint
	FireUnitTooltip("mouseover")
	c.ns.db.tooltipClassBorder = false
	pr:Refresh()
	r = c.env.GameTooltip.NineSlice:GetBorderColor()
	AssertEq(r, 1, "Disabling tooltipClassBorder must reset active tooltip border")
	FireUnitTooltip("mouseover")
	r = c.env.GameTooltip.NineSlice:GetBorderColor()
	AssertEq(r, 1, "Disabled tooltipClassBorder must not tint new unit tooltips")
end)

Test("90. Multi-Paladin BG with unreadable/secret sourceUnit & secret UnitIsUnit suggests second blessing (Wisdom)", function()
	local unitAuras = {
		player = { { name = "Blessing of Might", spellId = 19834, sourceUnit = nil, expirationTime = 4600 } },
		raid1  = { { name = "Blessing of Might", spellId = 19834, sourceUnit = "raid3", expirationTime = 4600 } },
		raid2  = { { name = "Blessing of Might", spellId = 19834, sourceUnit = nil, expirationTime = 4600 } },
		raid3  = { { name = "Blessing of Might", spellId = 19834, sourceUnit = "raid3", expirationTime = 4600 } },
	}
	local c = CreateEnv({
		playerLevel = 29,
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Might"] = 19834,
			["Blessing of Wisdom"] = 19850,
		},
		usableSpells = {
			["Blessing of Might"] = true,
			["Blessing of Wisdom"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 4 end
	c.env.UnitExists = function(u) return u == "player" or u == "raid1" or u == "raid2" or u == "raid3" or u == "raid4" end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsVisible = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	local secretBool = setmetatable({ __secret = true }, { __tostring = function() error("secret") end })
	c.env.UnitIsUnit = function(a, b)
		if a == "raid4" and b == "player" then return true end
		if a == "raid3" and b == "player" then return secretBool end
		return a == b
	end
	c.env.UnitName = function(u)
		if u == "player" or u == "raid4" then return "Mormant Sfintit" end
		if u == "raid1" then return "Eo Hawk" end
		if u == "raid2" then return "Khyra Shadow" end
		if u == "raid3" then return "Pala Kill" end
		return nil
	end
	c.env.UnitGUID = function(u)
		if u == "player" or u == "raid4" then return "Player-1-SELF" end
		if u == "raid1" then return "Player-1-R1" end
		if u == "raid2" then return "Player-1-R2" end
		if u == "raid3" then return "Player-1-R3" end
		return nil
	end
	c.env.UnitClass = function(u)
		if u == "player" or u == "raid4" or u == "raid3" then return "Paladin", "PALADIN", 2 end
		if u == "raid1" then return "Hunter", "HUNTER", 3 end
		if u == "raid2" then return "Druid", "DRUID", 11 end
		return "Paladin", "PALADIN", 2
	end
	c.env.UnitPowerType = function(u)
		if u == "raid2" then return 1 end -- Bear Druid
		return 0
	end
	c.env.C_UnitAuras.GetAuraDataByIndex = function(unit, idx)
		local list = unitAuras[unit]
		return list and list[idx] or nil
	end
	c.env.C_Spell.IsSpellInRange = function() return true end

	local tracker = c.ns:GetModule("CombatTracker")
	tracker:RefreshSeal()

	-- 1. Self has another Paladin's Might with unreadable sourceUnit -> must suggest Blessing of Wisdom
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Wisdom", "Self with other Paladin's Might (sourceUnit=nil) must suggest Wisdom")

	-- Player casts Blessing of Wisdom on self -> reminder clears even if sourceUnit stays nil
	unitAuras.player[2] = { name = "Blessing of Wisdom", spellId = 19850, sourceUnit = nil, expirationTime = 4600 }
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Mormant Sfintit", "s1", 19850)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 19850)
	tracker:RefreshSeal()
	AssertEq(tracker:GetMissingBlessing(), nil, "Self blessing reminder clears once player cast Wisdom")

	-- 2. Hunter (raid1) has Might from raid3 (secret UnitIsUnit) -> must suggest Wisdom, NOT skip!
	local sp1, u1 = tracker:GetMissingGroupBlessing()
	AssertEq(sp1, "Blessing of Wisdom", "Hunter raid1 with other Paladin's Might must be offered Blessing of Wisdom")
	AssertEq(u1, "raid1", "First unbuffed teammate is raid1")

	-- Buff raid1 -> next is Bear Druid (raid2) with sourceUnit=nil Might -> must still offer Wisdom!
	tracker:NoteBuffClick("raid1", "Eo Hawk", "Blessing of Wisdom")
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Eo Hawk", "s2", 19850)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s2", 19850)
	unitAuras.raid1[2] = { name = "Blessing of Wisdom", spellId = 19850, sourceUnit = "player", expirationTime = 4600 }

	local sp2, u2 = tracker:GetMissingGroupBlessing()
	AssertEq(sp2, "Blessing of Wisdom", "Bear Druid raid2 with other Paladin's Might must be offered Blessing of Wisdom")
	AssertEq(u2, "raid2", "Next teammate is Bear Druid raid2")

	-- Buff raid2 & raid3 (other Paladin) -> group blessing clears
	tracker:NoteBuffClick("raid2", "Khyra Shadow", "Blessing of Wisdom")
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Khyra Shadow", "s3", 19850)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s3", 19850)
	unitAuras.raid2[2] = { name = "Blessing of Wisdom", spellId = 19850, sourceUnit = "player", expirationTime = 4600 }

	local sp3, u3 = tracker:GetMissingGroupBlessing()
	AssertEq(sp3, "Blessing of Wisdom", "Other Paladin raid3 with Might must also be offered Wisdom")
	AssertEq(u3, "raid3", "Next teammate is Paladin raid3")
end)

Test("91. Multi-Paladin secret-aura BG: group Kings duty deprioritization & overwrite recovery", function()
	local unitTargets = {}
	local c = CreateEnv({
		playerLevel = 40,
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19834,
			["Blessing of Wisdom"] = 19850,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Blessing of Might"] = true,
			["Blessing of Wisdom"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.C_UnitAuras.GetAuraDataByIndex = function()
		error("Auras secret")
	end
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 4 end
	c.env.UnitExists = function(u)
		if u == "player" or u == "raid1" or u == "raid2" or u == "raid3" or u == "raid4" then return true end
		return unitTargets[u] ~= nil
	end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsVisible = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsFriend = function() return true end
	c.env.UnitIsUnit = function(a, b)
		if unitTargets[a] then a = unitTargets[a] end
		if unitTargets[b] then b = unitTargets[b] end
		if a == "raid4" then a = "player" end
		if b == "raid4" then b = "player" end
		return a == b
	end
	c.env.UnitName = function(u)
		if unitTargets[u] then u = unitTargets[u] end
		if u == "player" or u == "raid4" then return "Mormant Sfintit" end
		if u == "raid1" then return "Pala Kill" end
		if u == "raid2" then return "Nukerizer" end
		if u == "raid3" then return "Dahl" end
		return nil
	end
	c.env.UnitGUID = function(u)
		if unitTargets[u] then u = unitTargets[u] end
		return "Player-1-" .. tostring(u)
	end
	c.env.UnitClass = function(u)
		if unitTargets[u] then u = unitTargets[u] end
		if u == "player" or u == "raid4" or u == "raid1" then return "Paladin", "PALADIN", 2 end
		if u == "raid2" then return "Mage", "MAGE", 8 end
		if u == "raid3" then return "Warrior", "WARRIOR", 1 end
		return "Paladin", "PALADIN", 2
	end
	c.env.UnitPowerType = function(u)
		if unitTargets[u] then u = unitTargets[u] end
		if u == "raid3" then return 1 end
		return 0
	end
	c.env.C_Spell.IsSpellInRange = function() return true end

	local tracker = c.ns:GetModule("CombatTracker")
	c.Fire("PLAYER_ENTERING_WORLD")

	-- Case A: raid1 (other Paladin) casts Blessing of Kings with NO target (mouseover/click-to-cast).
	-- RetPulse must deprioritize Kings so we buff Might on self & Paladin/Warrior and Wisdom on Mage!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "raid1", "g1", 20217)
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Might", "When another Paladin is on Kings duty in BG, self must prefer Might over Kings")

	-- Self casts Might -> raid1 (Paladin) gets Might, raid2 (Mage) gets Wisdom, raid3 (Warrior) gets Might
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Mormant Sfintit", "p1", 19834)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p1", 19834)

	local spR1, uR1 = tracker:GetMissingGroupBlessing()
	AssertEq(spR1, "Blessing of Wisdom", "raid1 Paladin (mana) gets Wisdom instead of overwriting Kings")
	AssertEq(uR1, "raid1", "raid1 checked")
	tracker:NoteBuffClick("raid1", "Pala Kill", "Blessing of Wisdom")
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Pala Kill", "p2", 19850)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p2", 19850)

	local spR2, uR2 = tracker:GetMissingGroupBlessing()
	AssertEq(spR2, "Blessing of Wisdom", "Mage raid2 must get Wisdom instead of overwriting Kings")
	AssertEq(uR2, "raid2", "raid2 is Mage")

	-- Case B: Player manually cast Kings on raid2, then raid1 casts Kings targeting raid2 (overwrites player's Kings!).
	-- RetPulse must detect overwrite on raid2 and immediately offer Wisdom on raid2!
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Nukerizer", "p3", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p3", 20217)
	local spBefore, uBefore = tracker:GetMissingGroupBlessing()
	AssertEq(uBefore, "raid3", "After buffing raid2 with Kings, raid2 is skipped and raid3 (Warrior) is next")
	AssertEq(spBefore, "Blessing of Might", "Warrior raid3 gets Might instead of Kings")

	unitTargets["raid1target"] = "raid2"
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "raid1", "g2", 20217)
	local spAfterOverwrite, uAfterOverwrite = tracker:GetMissingGroupBlessing()
	AssertEq(uAfterOverwrite, "raid2", "After raid1 overwrote player's Kings on raid2, raid2 needs another blessing again")
	AssertEq(spAfterOverwrite, "Blessing of Wisdom", "raid2 must be offered Wisdom instead of re-overwriting Kings")
end)

Test("92. Multi-Paladin secret-aura BG: 'more powerful spell' bounce immediately pivots to next blessing", function()
	local c = CreateEnv({
		playerLevel = 29,
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Blessing of Might"] = 19834,
			["Blessing of Wisdom"] = 19850,
		},
		usableSpells = {
			["Blessing of Might"] = true,
			["Blessing of Wisdom"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.C_UnitAuras.GetAuraDataByIndex = function()
		error("Auras secret")
	end
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 2 end
	c.env.UnitExists = function(u) return u == "player" or u == "raid1" or u == "raid2" end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsVisible = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b)
		if a == "raid1" then a = "player" end
		if b == "raid1" then b = "player" end
		return a == b
	end
	c.env.UnitName = function(u)
		if u == "player" or u == "raid1" then return "Mormant Sfintit" end
		if u == "raid2" then return "Eo Hawk" end
		return nil
	end
	c.env.UnitGUID = function(u) return "Player-1-" .. tostring(u) end
	c.env.UnitClass = function(u)
		if u == "raid2" then return "Hunter", "HUNTER", 3 end
		return "Paladin", "PALADIN", 2
	end
	c.env.C_Spell.IsSpellInRange = function() return true end

	local tracker = c.ns:GetModule("CombatTracker")
	c.Fire("PLAYER_ENTERING_WORLD")

	-- 1. Self blessing bounces with "A more powerful spell is already active" -> pivots to Wisdom
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Might", "Self starts with Might")
	c.Fire("UI_ERROR_MESSAGE", 1, "A more powerful spell is already active")
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Wisdom", "Self bounce must pivot immediately to Wisdom")
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Mormant Sfintit", "s1", 19850)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 19850)

	-- 2. Group teammate (Hunter raid2) bounces Might -> pivots immediately to Wisdom on raid2!
	local sp1, u1 = tracker:GetMissingGroupBlessing()
	AssertEq(sp1, "Blessing of Might", "Hunter raid2 starts with Might")
	AssertEq(u1, "raid2", "Target is raid2")
	c.Fire("UI_ERROR_MESSAGE", 1, "A more powerful spell is already active")
	local sp2, u2 = tracker:GetMissingGroupBlessing()
	AssertEq(u2, "raid2", "Hunter raid2 must NOT be skipped after bounce")
	AssertEq(sp2, "Blessing of Wisdom", "Hunter raid2 must pivot immediately to Wisdom")
end)

Test("93. Multi-Paladin Aura override & Concentration Aura fallback even when GetShapeshiftForm > 0", function()
	local activeForm = 2
	local formSpells = { [1] = 465, [2] = 7294, [3] = 19746 }
	local c = CreateEnv({
		playerLevel = 29,
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Retribution Aura"] = 7294,
			["Devotion Aura"] = 465,
			["Concentration Aura"] = 19746,
			["Blessing of Kings"] = 20217,
		},
		usableSpells = {
			["Retribution Aura"] = true,
			["Devotion Aura"] = true,
			["Concentration Aura"] = true,
			["Blessing of Kings"] = true,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
			-- Another Paladin's Retribution Aura overrides player's Retribution Aura!
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "party1", expirationTime = 0 },
		},
	})
	c.env.GetShapeshiftForm = function() return activeForm end
	c.env.GetShapeshiftFormInfo = function(idx) return "tex", true, true, formSpells[idx] end

	local tracker = c.ns:GetModule("CombatTracker")
	-- 1. Stance bar has Retribution Aura active (form=2), but party1's Retribution Aura is the one on player
	AssertEq(tracker:GetMissingAura(), "Devotion Aura", "Overridden Retribution Aura must suggest Devotion Aura even when GetShapeshiftForm > 0")

	-- 2. Other Paladins cover BOTH Retribution Aura & Devotion Aura -> suggests Concentration Aura
	c.SetPlayerAuras({
		{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
		{ name = "Retribution Aura", spellId = 7294, sourceUnit = "party1", expirationTime = 0 },
		{ name = "Devotion Aura", spellId = 465, sourceUnit = "party2", expirationTime = 0 },
	})
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetMissingAura(), "Concentration Aura", "When Retribution and Devotion are covered by party Paladins, suggest Concentration Aura")

	-- 3. Player switches stance to Concentration Aura -> clears
	activeForm = 3
	c.SetPlayerAuras({
		{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4600 },
		{ name = "Retribution Aura", spellId = 7294, sourceUnit = "party1", expirationTime = 0 },
		{ name = "Devotion Aura", spellId = 465, sourceUnit = "party2", expirationTime = 0 },
		{ name = "Concentration Aura", spellId = 19746, sourceUnit = "player", expirationTime = 0 },
	})
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetMissingAura(), nil, "Once player activates own Concentration Aura, reminder clears")
end)

Test("94. Subgroup-aware secret-aura BG Aura coordination ignores other raid subgroups & catches same-subgroup duplicate", function()
	local activeForm = 2
	local formSpells = { [1] = 465, [2] = 7294, [3] = 19746 }
	local roster = {
		[3] = { name = "OtherGroupPala", subgroup = 1 },
		[7] = { name = "Pala Kill", subgroup = 2 },
		[10] = { name = "Mormant Sfintit", subgroup = 2 },
	}
	local c = CreateEnv({
		playerLevel = 29,
		inCombat = false,
		targetExists = false,
		knownSpells = {
			["Retribution Aura"] = 7294,
			["Devotion Aura"] = 465,
			["Concentration Aura"] = 19746,
		},
		usableSpells = {
			["Retribution Aura"] = true,
			["Devotion Aura"] = true,
			["Concentration Aura"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.C_UnitAuras.GetAuraDataByIndex = function()
		error("Auras secret")
	end
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 10 end
	c.env.UnitName = function(u)
		if u == "player" or u == "raid10" then return "Mormant Sfintit" end
		if u == "raid3" then return "OtherGroupPala" end
		if u == "raid7" then return "Pala Kill" end
		return nil
	end
	c.env.UnitGUID = function(u) return "Player-1-" .. tostring(u) end
	c.env.UnitIsUnit = function(a, b)
		if a == "raid10" then a = "player" end
		if b == "raid10" then b = "player" end
		return a == b
	end
	c.env.GetRaidRosterInfo = function(idx)
		local r = roster[idx]
		if not r then return nil end
		return r.name, 0, r.subgroup, 29, "Paladin", "PALADIN"
	end
	c.env.GetShapeshiftForm = function() return activeForm end
	c.env.GetShapeshiftFormInfo = function(idx) return "tex", true, true, formSpells[idx] end

	local tracker = c.ns:GetModule("CombatTracker")
	c.Fire("PLAYER_ENTERING_WORLD")
	AssertEq(tracker:GetMissingAura(), nil, "With Retribution Aura active and no subgroup duplicate, no reminder shown")

	-- Paladin in Subgroup 1 casts Retribution Aura -> ignored!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "raid3", "a1", 7294)
	AssertEq(tracker:GetMissingAura(), nil, "Paladin in a different raid subgroup must NOT trigger duplicate Aura warning")

	-- Paladin in Subgroup 2 casts Retribution Aura -> duplicate detected!
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "raid7", "a2", 7294)
	AssertEq(tracker:GetMissingAura(), "Devotion Aura", "Same-subgroup Paladin casting Retribution Aura must prompt switching to Devotion Aura")

	-- Player switches to Devotion Aura -> reminder clears
	activeForm = 1
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "a3", 465)
	AssertEq(tracker:GetMissingAura(), nil, "Switching to Devotion Aura clears duplicate Aura warning")
end)

Test("95. BG NeverSecret blessing query via GetAuraDataBySpellName & mixed secret/readable index scans", function()
	local secretVal = setmetatable({ __secret = true }, {
		__tostring = function() error("secret") end,
	})
	local globalSecret = true
	local c = CreateEnv({
		playerLevel = 29,
		inCombat = false,
		targetExists = true,
		targetHostile = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19834,
			["Blessing of Wisdom"] = 19850,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Blessing of Might"] = true,
			["Blessing of Wisdom"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 2 end
	c.env.UnitExists = function(u) return u == "player" or u == "target" or u == "raid1" or u == "raid2" end
	c.env.UnitIsPlayer = function(u) return u == "player" or u == "target" or u == "raid1" or u == "raid2" end
	c.env.UnitCanAttack = function() return false end
	c.env.UnitIsFriend = function() return true end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsVisible = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitName = function(u)
		if u == "player" or u == "raid1" then return "Mormant Sfintit" end
		if u == "target" or u == "raid2" then return "Oathbreaker Reanimator" end
		return nil
	end
	c.env.UnitGUID = function(u) return "Player-1-" .. tostring(u) end
	c.env.UnitClass = function(u)
		if u == "target" or u == "raid2" then return "Warlock", "WARLOCK", 9 end
		return "Paladin", "PALADIN", 2
	end
	c.env.C_Spell.IsSpellInRange = function() return true end
	c.env.C_Secrets = {
		ShouldAurasBeSecret = function() return globalSecret end,
		ShouldSpellAuraBeSecret = function() return false end,
	}
	local namedAuras = {
		player = {
			["Blessing of Kings"] = { name = "Blessing of Kings", spellId = 20217, isFromPlayerOrPlayerPet = false, sourceUnit = "raid3", expirationTime = 1280 },
		},
		target = {
			["Blessing of Kings"] = { name = "Blessing of Kings", spellId = 20217, isFromPlayerOrPlayerPet = false, sourceUnit = "raid3", expirationTime = 1280 },
		},
	}
	local allowNamed = true
	c.env.C_UnitAuras.GetAuraDataByIndex = function(u, idx)
		if globalSecret then
			error("GetAuraDataByIndex(): Auras secret in BG")
		end
		if u == "target" then
			if idx == 1 then return secretVal end
			if idx == 2 then return namedAuras.target["Blessing of Kings"] end
		end
		return nil
	end
	c.env.C_UnitAuras.GetAuraDataBySpellName = function(u, spellName)
		if not allowNamed then return nil end
		local tbl = namedAuras[u]
		return tbl and tbl[spellName] or nil
	end

	local tracker = c.ns:GetModule("CombatTracker")
	c.Fire("PLAYER_ENTERING_WORLD")
	tracker.needsBlessingAfterDeath = true
	tracker:RefreshSeal()

	-- Self has another Paladin's Blessing of Kings via GetAuraDataBySpellName -> suggests Might, not Kings
	AssertEq(tracker:GetMissingBlessing(), "Blessing of Might", "Named player blessing query must skip another Paladin's Kings and suggest Might")

	-- Warlock target Oathbreaker Reanimator has Kings via GetAuraDataBySpellName -> suggests Wisdom, not Kings!
	local spTarget = tracker:GetMissingTargetBlessing()
	AssertEq(spTarget, "Blessing of Wisdom", "Named target blessing query in BG must see Kings on Oathbreaker and suggest Wisdom")

	-- Mixed readable + secret index scan outside strict BG lock: index 1 secret, index 2 readable Kings -> still skips Kings!
	globalSecret = false
	allowNamed = false
	c.Fire("PLAYER_ENTERING_WORLD")
	local spMixed = tracker:GetMissingTargetBlessing()
	AssertEq(spMixed, "Blessing of Wisdom", "Single secret aura at index 1 must not abort target blessing scan when Kings is readable at index 2")
end)

Test("96. Forever surname castBuffedByName fallback & secret-aura BG manual non-Kings duty inference", function()
	local secretVal = setmetatable({ __secret = true }, {
		__tostring = function() error("secret") end,
	})
	local targetGuidVal = nil
	local c = CreateEnv({
		playerLevel = 29,
		inCombat = false,
		targetExists = true,
		targetHostile = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19834,
			["Blessing of Wisdom"] = 19850,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Blessing of Might"] = true,
			["Blessing of Wisdom"] = true,
		},
	})
	c.env.IsInInstance = function() return true, "pvp" end
	c.env.C_Secrets = { ShouldAurasBeSecret = function() return true end }
	c.env.C_UnitAuras.GetAuraDataByIndex = function() error("Auras secret") end
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 2 end
	c.env.UnitExists = function(u) return u == "player" or u == "target" or u == "raid1" or u == "raid2" end
	c.env.UnitIsPlayer = function(u) return u == "player" or u == "target" or u == "raid1" or u == "raid2" end
	c.env.UnitCanAttack = function() return false end
	c.env.UnitIsFriend = function() return true end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsVisible = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitName = function(u)
		if u == "player" then return "Mormant Sfintit" end
		if u == "raid1" then return "Pala Khil" end
		if u == "target" or u == "raid2" then return "Oathbreaker Reanimator" end
		return nil
	end
	c.env.UnitGUID = function(u)
		if u == "target" then return targetGuidVal end
		return "Player-1-" .. tostring(u)
	end
	c.env.UnitClass = function(u)
		if u == "target" or u == "raid2" then return "Warlock", "WARLOCK", 9 end
		return "Paladin", "PALADIN", 2
	end
	c.env.C_Spell.IsSpellInRange = function() return true end

	local tracker = c.ns:GetModule("CombatTracker")
	c.Fire("PLAYER_ENTERING_WORLD")

	-- Case A: Forever surname first-name lookup in castBuffedByName when GUID is secret/nil
	tracker.castBuffedByName["Oathbreaker"] = c.env.GetTime() + 280
	AssertEq(tracker:GetMissingTargetBlessing(), nil, "Target with first-name cast record must not be re-suggested Kings")

	-- Case B: Manual non-Kings cast in multi-Paladin secret BG infers another Paladin covers Kings
	c.Fire("PLAYER_ENTERING_WORLD")
	-- Secret raid cast yields nothing for other Paladin, so manually casting Might on self infers Kings is covered
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "raid1", "g1", secretVal)
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Mormant Sfintit", "m1", 19834)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "m1", 19834)
	AssertEq(tracker.inferredOtherKingsDuty, true, "Casting Might in multi-Paladin secret BG infers another Paladin handles Kings")
	AssertEq(tracker:GetMissingTargetBlessing(), "Blessing of Wisdom", "Warlock target Oathbreaker gets Wisdom instead of Kings after manual Might")

	-- Case C: Explicitly casting Kings clears the inferred Kings duty override
	c.Fire("UNIT_SPELLCAST_SENT", "player", "Mormant Sfintit", "k1", 20217)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "k1", 20217)
	AssertEq(tracker.inferredOtherKingsDuty, false, "Manually casting Kings clears inferred Kings duty deferral")
end)

Test("97. Shared Core player-name helpers: NormalizePlayerName, SplitPlayerName, GetPlayerNameKeys, SamePlayerName, SafeNormalizedUnitName", function()
	local secretVal = setmetatable({ __secret = true }, {
		__tostring = function() error("secret") end,
	})
	local unitNameVal = "Oathbreaker Reanimator-Realm (*)"
	local c = CreateEnv({
		playerLevel = 29,
		inCombat = false,
		targetExists = true,
	})
	c.env.UnitName = function() return unitNameVal end

	local ns = c.ns
	AssertEq(ns.NormalizePlayerName("  Oathbreaker Reanimator-Camelot (*)  "), "Oathbreaker Reanimator", "Strips realm & (*) and trims")
	AssertEq(ns.NormalizePlayerName("Grom-Realm"), "Grom", "Strips realm from single-word name")
	AssertEq(ns.NormalizePlayerName(""), nil, "Empty string normalizes to nil")
	AssertEq(ns.NormalizePlayerName("Unknown"), nil, "Unknown normalizes to nil")
	AssertEq(ns.NormalizePlayerName(nil), nil, "nil normalizes to nil")
	AssertEq(ns.NormalizePlayerName(secretVal), nil, "Secret value normalizes to nil")

	local full2, first2, last2 = ns.SplitPlayerName("Oathbreaker Reanimator-Realm (*)")
	AssertEq(full2, "Oathbreaker Reanimator", "Two-word full name")
	AssertEq(first2, "Oathbreaker", "Two-word first name")
	AssertEq(last2, "Reanimator", "Two-word last name")

	local full1, first1, last1 = ns.SplitPlayerName("Grom-Realm")
	AssertEq(full1, "Grom", "Single-word full name")
	AssertEq(first1, "Grom", "Single-word first name matches full")
	AssertEq(last1, nil, "Single-word last name is nil")

	local keys2 = ns.GetPlayerNameKeys("Oathbreaker Reanimator-Realm (*)")
	AssertEq(#keys2, 2, "Two-word player yields 2 keys")
	AssertEq(keys2[1], "Oathbreaker Reanimator", "Key 1 is full name")
	AssertEq(keys2[2], "Oathbreaker", "Key 2 is first name")

	local keys1 = ns.GetPlayerNameKeys("Grom")
	AssertEq(#keys1, 1, "Single-word player yields 1 key")
	AssertEq(keys1[1], "Grom", "Single key is name")
	AssertEq(#ns.GetPlayerNameKeys(secretVal), 0, "Secret value yields 0 keys")

	AssertEq(ns.SamePlayerName("Oathbreaker Reanimator-Realm", "Oathbreaker"), true, "Matches full name vs first name")
	AssertEq(ns.SamePlayerName("Oath", "Oathbreaker Reanimator"), false, "Rejects partial non-word prefix")
	AssertEq(ns.SamePlayerName(secretVal, "Oathbreaker"), false, "Secret comparison returns false safely")

	AssertEq(ns.SafeNormalizedUnitName("target"), "Oathbreaker Reanimator", "SafeNormalizedUnitName normalizes UnitName")
	unitNameVal = secretVal
	AssertEq(ns.SafeNormalizedUnitName("target"), nil, "SafeNormalizedUnitName returns nil on secret UnitName")
end)

Test("98. Seal melee procs (e.g. Seal of Command 20424) do not reset seal expiry, GCD, or active twist", function()
	local auras = {}
	local c = CreateEnv({
		playerLevel = 29,
		weaponSpeed = 3.40,
		playerAuras = auras,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Consecration"] = 26573,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Consecration"] = true,
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
		},
	})
	-- Map Seal of Command proc spell ID (20424) and an unlisted custom proc ID (1399999)
	local origGetSpellInfo = c.env.C_Spell.GetSpellInfo
	c.env.C_Spell.GetSpellInfo = function(idOrName)
		if idOrName == 20424 or idOrName == 1399999 then
			return { name = "Seal of Command", spellID = idOrName }
		end
		return origGetSpellInfo(idOrName)
	end

	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")

	-- 1. Real Seal of Command cast (20375) starts a 30s seal timer and 1.5s GCD
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20375)
	AssertEq(tracker:GetActiveSeal(), "Seal of Command", "Real cast sets activeSeal")
	AssertEq(tracker.sealCasts, 1, "Real cast increments sealCasts to 1")
	AssertEq(tracker:GetSealRemaining(), 30, "Real cast sets 30s seal duration")

	-- Advance 15s into combat: GCD is 0, 15s remain on Seal of Command
	c.Advance(15.0)
	AssertEq(pq:GetGcdRemaining(), 0, "GCD is 0 after 15s")
	AssertEq(tracker:GetSealRemaining(), 15, "15s remain on Seal of Command")

	-- Seal of Command melee proc (20424) fires UNIT_SPELLCAST_SUCCEEDED with name "Seal of Command"
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p1", 20424)
	AssertEq(tracker.sealCasts, 1, "Proc 20424 must not increment sealCasts")
	AssertEq(tracker:GetSealRemaining(), 15, "Proc 20424 must not reset sealExpiresAt to +30s")
	AssertEq(pq:GetGcdRemaining(), 0, "Proc 20424 must not start a fake 1.5s GCD")

	-- 2. Advance past the real 30s expiry (total 30.5s): seal must expire and queue must recommend renewing it
	c.Advance(15.5)
	AssertEq(tracker:GetActiveSeal(), nil, "Seal of Command expires at 30s despite earlier proc")
	AssertEq(pq:Evaluate(), "Seal of Command", "PriorityQueue recommends renewing expired Seal of Command in combat")

	-- 3. Unlisted custom proc ID (1399999) when Seal of Righteousness is active must not clobber activeSeal
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s2", 20288)
	c.Advance(2.0)
	AssertEq(tracker:GetActiveSeal(), "Seal of Righteousness", "Seal of Righteousness active")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p2", 1399999)
	AssertEq(tracker:GetActiveSeal(), "Seal of Righteousness", "Unlearned Seal of Command proc ID must not clobber Seal of Righteousness")
	AssertEq(pq:GetGcdRemaining(), 0, "Unlearned Seal proc ID must not trigger GCD")

	-- 4. Out-of-combat RefreshSeal with missing/0 expirationTime preserves existing timer for same seal
	auras[1] = { name = "Seal of Righteousness", spellId = 20288, expirationTime = 0 }
	c.SetCombat(false)
	c.Advance(10.0) -- 18s left on Seal of Righteousness (cast at +30.5, now +42.5 -> 18s remaining)
	local remBeforeScan = tracker:GetSealRemaining()
	AssertEq(remBeforeScan, 18, "18s remain before RefreshSeal scan")
	tracker:RefreshSeal()
	AssertEq(tracker:GetSealRemaining(), remBeforeScan, "RefreshSeal with 0 expirationTime preserves cast-tracked timer for same seal")

	-- 5. Missing seal during active GCD alongside off-CD Consecration deterministically previews primary seal
	auras[1] = nil
	c.ns.db.aoe = true
	c.SetCombat(true)
	c.Advance(25.0) -- Seal of Righteousness expired
	AssertEq(tracker:GetActiveSeal(), nil, "Seal expired before GCD check")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271) -- Judgement on 10s CD
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678) -- Holy Strike starts 1.5s GCD
	AssertEq(pq:Evaluate(), "Seal of Command", "During active GCD with no seal, PriorityQueue deterministically previews primary seal")
end)

Test("99. Rotational proc IDs do not pollute GCD/CD/learnedCooldowns, and GLOW_SHOW resets local CD without corrupting learnedCooldowns", function()
	local c = CreateEnv({
		playerLevel = 45,
		targetType = "Undead",
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Exorcism"] = 879,
			["Hammer of Wrath"] = 24275,
			["Seal of Command"] = 20375,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Exorcism"] = true,
			["Hammer of Wrath"] = true,
			["Seal of Command"] = true,
		},
	})
	local origGetSpellInfo = c.env.C_Spell.GetSpellInfo
	c.env.C_Spell.GetSpellInfo = function(idOrName)
		if idOrName == 1399901 then return { name = "Holy Strike", spellID = 1399901 } end
		if idOrName == 1399902 then return { name = "Judgement", spellID = 1399902 } end
		return origGetSpellInfo(idOrName)
	end

	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	c.SetCombat(true)

	-- 1. Cast Seal of Command and Judgement, then fire proc IDs with rotational spell names
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20375)
	c.Advance(2.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Advance(4.0) -- Judgement has 6s remaining
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p1", 1399902) -- Judgement proc ID
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p2", 1399901) -- Holy Strike proc ID

	AssertEq(pq:GetGcdRemaining(), 0, "Rotational proc IDs must not trigger a fake GCD")
	AssertEq(pq:GetRemaining("Holy Strike"), 0, "Holy Strike proc ID must not put Holy Strike on CD")
	local jRem = pq:GetRemaining("Judgement")
	Assert(jRem and jRem > 5.5 and jRem < 6.5, "Judgement proc ID must not reset Judgement CD (~6s), got " .. tostring(jRem))
	AssertEq(pq.learned["Judgement"], nil, "Judgement proc ID must not corrupt learnedCooldowns")

	-- 2. Proc cast must not clear facing alert, while real cast does
	c.Fire("UI_ERROR_MESSAGE", 1, "Target needs to be in front of you.")
	AssertEq(tracker:IsNotFacing(), true, "Facing alert active")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p3", 1399901)
	AssertEq(tracker:IsNotFacing(), true, "Proc ID must not clear facing alert")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	AssertEq(tracker:IsNotFacing(), false, "Real Holy Strike cast clears facing alert")
	c.Advance(2.0)

	-- 3. GLOW_SHOW resets local CD so proc is immediately recommended without corrupting learnedCooldowns
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "e1", 879) -- Exorcism 15s CD
	c.Advance(4.0)
	AssertEq(pq:IsReady("Exorcism"), false, "Exorcism is on local CD 4s after cast")
	c.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 879)
	AssertEq(pq:IsReady("Exorcism"), true, "GLOW_SHOW resets Exorcism local CD")
	AssertEq(pq:Evaluate(), "Exorcism", "Glowing Exorcism proc is immediately recommended")
	AssertEq(pq.currentIsProc, true, "Exorcism flagged as PROC!")
	c.Advance(0.5)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "e2", 879)
	AssertEq(pq.learned["Exorcism"], nil, "Recasting after GLOW_SHOW reset must not learn a bogus 4.5s cooldown")
	local eRem = pq:GetRemaining("Exorcism")
	Assert(eRem and eRem > 14.0, "Exorcism returns to full 15s CD after proc cast, got " .. tostring(eRem))

	-- 4. Same-tick GLOW_SHOW echo (<= 0.25s after own cast) must not wipe fresh cooldown
	c.Advance(2.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 24275) -- Hammer of Wrath 6s CD
	c.Advance(0.1)
	c.Fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 24275)
	local howRem = pq:GetRemaining("Hammer of Wrath")
	Assert(howRem and howRem > 5.0, "Same-tick GLOW_SHOW echo must not wipe Hammer of Wrath CD, got " .. tostring(howRem))
end)

Test("100. /rp buffdebug logs player, target, all party members, secrecy, decisions, and buffEvents ring buffer", function()
	local partyAuras = {
		party1 = { { name = "Devotion Aura", spellId = 465, sourceUnit = "party1", expirationTime = 0 } },
		party2 = { { name = "Blessing of Kings", spellId = 20217, sourceUnit = "party1", expirationTime = 4600 } },
	}
	local partyClasses = { party1 = "PALADIN", party2 = "MAGE" }
	local partyNames = { party1 = "Uther", party2 = "Jaina" }
	local partyGuids = { player = "Player-1", party1 = "Player-2", party2 = "Player-3" }

	local c = CreateEnv({
		inCombat = false,
		targetExists = true,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19740,
			["Blessing of Wisdom"] = 19742,
			["Retribution Aura"] = 7294,
			["Devotion Aura"] = 465,
			["Seal of Righteousness"] = 20288,
		},
		playerAuras = {
			{ name = "Blessing of Kings", spellId = 20217, sourceUnit = "party1", isFromPlayerOrPlayerPet = false, expirationTime = 4600 },
			{ name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 },
		},
	})
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return false end
	c.env.GetNumGroupMembers = function() return 3 end
	c.env.UnitExists = function(u)
		if u == "player" then return true end
		if u == "target" or u == "party1target" then return true end
		return partyAuras[u] ~= nil
	end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsVisible = function() return true end
	c.env.UnitInPhase = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsPlayer = function() return true end
	c.env.UnitCanAttack = function() return false end
	c.env.UnitIsFriend = function() return true end
	c.env.UnitIsUnit = function(a, b)
		if (a == "target" or a == "party1target") and b == "party2" then return true end
		if a == "party2" and (b == "target" or b == "party1target") then return true end
		return a == b
	end
	c.env.UnitClass = function(u)
		if u == "target" or u == "party1target" then return "MAGE", "MAGE" end
		if u == "player" then return "PALADIN", "PALADIN" end
		local cls = partyClasses[u] or "PALADIN"
		return cls, cls
	end
	c.env.UnitName = function(u)
		if u == "player" then return "Arthas" end
		if u == "target" or u == "party1target" then return "Jaina" end
		return partyNames[u] or u
	end
	c.env.UnitGUID = function(u)
		if u == "target" or u == "party1target" then return partyGuids.party2 end
		return partyGuids[u]
	end
	c.env.UnitPowerType = function(u) return (u == "party2" or u == "target") and 0 or 0 end
	c.env.C_Spell.IsSpellInRange = function(_, u) return u == "party1" or u == "party2" or u == "target" end
	c.env.C_UnitAuras.GetAuraDataByIndex = function(u, idx)
		if u == "player" then
			return (idx == 1 and { name = "Blessing of Kings", spellId = 20217, sourceUnit = "party1", isFromPlayerOrPlayerPet = false, expirationTime = 4600 })
				or (idx == 2 and { name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 })
				or nil
		end
		if u == "target" then u = "party2" end
		return partyAuras[u] and partyAuras[u][idx] or nil
	end
	c.env.C_Secrets = {
		ShouldAurasBeSecret = function() return false end,
		ShouldSpellAuraBeSecret = function() return false end,
		GetSpellAuraSecrecy = function() return 0 end,
	}

	local tracker = c.ns:GetModule("CombatTracker")
	tracker.lastSuggestedBuffUnit = "party99"
	tracker.lastSuggestedBuffSpell = "Blessing of Sanctuary"
	tracker.targetBuffCovered = false

	c.Advance(1.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "oc1", 20217) -- Uther casts Kings on party1target (Jaina)
	c.Advance(0.5)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 19742) -- Player casts Wisdom on target (Jaina)

	local preEventCount = #tracker.buffEvents
	Assert(preEventCount >= 3, "Expected GROUPCAST, OTHERBLESS, and SELFCAST in buffEvents, got " .. tostring(preEventCount))

	c.ns:HandleSlash("buffdebug")

	Assert(type(c.ns.db.buffDebugLog) == "table" and #c.ns.db.buffDebugLog > 10, "buffDebugLog should contain structured dump lines")
	AssertEq(c.ns.db.debugLog, c.ns.db.buffDebugLog, "debugLog mirrors buffDebugLog")
	AssertEq(tracker.lastSuggestedBuffUnit, "party99", "buffdebug must not mutate lastSuggestedBuffUnit")
	AssertEq(tracker.lastSuggestedBuffSpell, "Blessing of Sanctuary", "buffdebug must not mutate lastSuggestedBuffSpell")
	AssertEq(tracker.targetBuffCovered, false, "buffdebug must not mutate targetBuffCovered")
	AssertEq(#tracker.buffEvents, preEventCount, "buffdebug must not append inspection suggestions to buffEvents")

	local joined = table.concat(c.ns.db.buffDebugLog, "\n")
	for _, needle in ipairs({
		"%[STATE%]",
		"%[DECISIONS%]",
		"%[SECRECY%]",
		"%[TRACKER%]",
		"%[PLAYER%]",
		"%[TARGET%]",
		"%[GROUP%]",
		"%[EVENTS%]",
		"party1:",
		"party2:",
		"Uther",
		"Jaina",
		"GROUPCAST",
		"OTHERBLESS",
		"SELFCAST",
	}) do
		Assert(joined:find(needle) ~= nil, "buffDebugLog missing expected section/token: " .. needle)
	end

	c.ns:HandleSlash("buffdebug clear")
	AssertEq(#tracker.buffEvents, 0, "buffdebug clear empties buffEvents")
	AssertEq(c.ns.db.buffDebugLog, nil, "buffdebug clear clears RetPulseDB.buffDebugLog")
	AssertEq(c.ns.db.buffDebugAt, nil, "buffdebug clear clears RetPulseDB.buffDebugAt")
end)

Test("101. Out-of-range alert: spell OOR, melee swing OOR, UI_ERROR_MESSAGE, fallback, PvP snipe, and settings toggle", function()
	-- 1. Recommended spell out of range (currentInRange == false)
	local c = CreateEnv({
		inCombat = true,
		swingInRange = false,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
			["Hammer of Wrath"] = 24275,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
		},
		inRangeSpells = {
			["Judgement"] = false,
			["Holy Strike"] = false,
			["Hammer of Wrath"] = true,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	local ui = c.ns:GetModule("UI")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	c.Advance(1.6)
	pq:Evaluate()
	AssertEq(pq.currentInRange, false, "Spell OOR test expects currentInRange=false")
	local isOor, reason = tracker:IsOutOfRange(pq.currentInRange, true)
	AssertEq(isOor, true, "IsOutOfRange returns true when currentInRange is false")
	AssertEq(reason, "spell", "IsOutOfRange reason must be 'spell'")

	ui:Refresh()
	AssertEq(ui.status:GetText(), "OUT OF RANGE", "Classic HUD must show OUT OF RANGE when spell is out of range")
	AssertEq(ui.lastVisualState, "alert", "Classic HUD visualState must switch to alert")
	Assert(ui.mainIcon._vc ~= nil and ui.mainIcon._vc[1] == 1.0 and ui.mainIcon._vc[2] == 0.45,
		"Classic HUD icon must be red-tinted when spell is out of range")

	-- Nameplate mode shows RANGE! and tints npMainIcon
	local plate = { IsForbidden = function() return false end, IsVisible = function() return true end, SetPoint = function() end }
	c.env.C_NamePlate.GetNamePlateForUnit = function() return plate end
	c.ns.db.nameplateMode = true
	ui:Refresh()
	AssertEq(ui.npFaceTag:IsShown(), true, "Nameplate badge must show when spell is out of range")
	AssertEq(ui.npFaceTag:GetText(), "RANGE!", "Nameplate badge must show RANGE!")
	Assert(ui.npMainIcon._vc ~= nil and ui.npMainIcon._vc[1] == 1.0 and ui.npMainIcon._vc[2] == 0.45,
		"Nameplate icon must be red-tinted when spell is out of range")

	-- 2. Melee swing out of range while recommended spell IS in range (Judgement at ~8yd)
	c.ns.db.nameplateMode = false
	c.env.C_Spell.IsSpellInRange = function(name)
		if name == "Judgement" or name == "Hammer of Wrath" then return true end
		return false
	end
	c.Fire("PLAYER_SWING_RANGE_UPDATE", 0, false, true)
	pq:Evaluate()
	local isMeleeOor, meleeReason = tracker:IsOutOfRange(pq.currentInRange, true)
	AssertEq(isMeleeOor, true, "Melee swing OOR while spell in range must flag IsOutOfRange")
	AssertEq(meleeReason, "melee", "Melee swing OOR reason must be 'melee'")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "MOVE CLOSER", "Classic HUD must show MOVE CLOSER when out of melee range")
	Assert(ui.mainIcon._vc ~= nil and ui.mainIcon._vc[1] == 1 and ui.mainIcon._vc[2] == 1 and ui.mainIcon._vc[3] == 1,
		"Castable ranged spell must keep white icon tint during MOVE CLOSER")

	c.ns.db.nameplateMode = true
	ui:Refresh()
	AssertEq(ui.npFaceTag:IsShown(), true, "Nameplate badge must show MOVE IN when out of melee range")
	AssertEq(ui.npFaceTag:GetText(), "MOVE IN", "Nameplate badge must show MOVE IN")

	c.Fire("PLAYER_SWING_RANGE_UPDATE", 0, true, true)
	AssertEq(ui.npFaceTag:IsShown(), false, "PLAYER_SWING_RANGE_UPDATE(true, true) must clear MOVE IN immediately")

	-- 3. UI_ERROR_MESSAGE range error activates OUT OF RANGE / RANGE! and clears on cast / target change / 2s timeout
	c.ns.db.nameplateMode = false
	c.env.C_Spell.IsSpellInRange = function() return true end
	c.Fire("UI_ERROR_MESSAGE", 1, "You are too far away!")
	local errOor, errReason = tracker:IsOutOfRange(true, true)
	AssertEq(errOor, true, "UI_ERROR_MESSAGE range error must activate IsOutOfRange")
	AssertEq(errReason, "spell", "UI_ERROR_MESSAGE range error reason must be 'spell'")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "OUT OF RANGE", "UI_ERROR_MESSAGE range error must show OUT OF RANGE on HUD")

	-- FACE TARGET takes priority over OUT OF RANGE when both are active
	c.Fire("UI_ERROR_MESSAGE", 1, "You are facing the wrong way!")
	ui:Refresh()
	AssertEq(ui.status:GetText(), "FACE TARGET", "FACE TARGET must take priority over OUT OF RANGE")
	c.ns.db.nameplateMode = true
	ui:Refresh()
	AssertEq(ui.npFaceTag:GetText(), "FACE!", "Nameplate FACE! must take priority over RANGE!")

	-- Successful cast clears both facing and range alerts
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	ui:Refresh()
	AssertEq(ui.npFaceTag:IsShown(), false, "Successful cast must clear both FACE! and RANGE! alerts")

	-- 2s timeout clears UI_ERROR_MESSAGE range alert
	c.Fire("UI_ERROR_MESSAGE", 1, "Out of range.")
	AssertEq(tracker:IsOutOfRange(true, true), true, "Range error alert active before 2s timeout")
	c.Advance(2.1)
	AssertEq(tracker:IsOutOfRange(true, true), false, "Range error alert must expire after 2 seconds")

	-- Friendly/dead target must not trigger UI_ERROR_MESSAGE range alert
	local origCanAttack = c.env.UnitCanAttack
	c.env.UnitCanAttack = function() return false end
	c.Fire("UI_ERROR_MESSAGE", 1, "Out of range.")
	AssertEq(tracker:IsOutOfRange(true, true), false, "Friendly target must not trigger range alert")
	c.env.UnitCanAttack = origCanAttack

	-- 4. IsInSwingRange falls back to Holy Strike range when C_SwingTimer returns nil
	local c2 = CreateEnv({
		inCombat = true,
		inRangeSpells = { ["Holy Strike"] = false, ["Judgement"] = true },
	})
	c2.env.C_SwingTimer.IsTargetWithinSwingRange = function() return nil end
	local t2 = c2.ns:GetModule("CombatTracker")
	c2.Advance(0.2)
	AssertEq(t2:IsInSwingRange(), false, "Nil C_SwingTimer must fall back to C_Spell.IsSpellInRange('Holy Strike')")

	-- 5. rangeAlert=false disables range alert and hides nameplate RANGE! / MOVE IN badge
	c.Fire("PLAYER_SWING_RANGE_UPDATE", 0, false, true)
	c.ns.db.rangeAlert = false
	AssertEq(tracker:IsOutOfRange(false, true), false, "rangeAlert=false must disable IsOutOfRange")
	c.ns.db.nameplateMode = true
	ui:Refresh()
	AssertEq(ui.npFaceTag:IsShown(), false, "rangeAlert=false must hide nameplate RANGE! / MOVE IN badge")

	-- 6. PvP FINISH! (Hammer of Wrath at 30yd) suppresses MOVE CLOSER / MOVE IN melee warning
	c.ns.db.rangeAlert = true
	c.ns.db.nameplateMode = false
	c.env.UnitIsPlayer = function(u) return u == "player" or u == "target" end
	c.env.C_Spell.IsSpellUsable = function(name)
		return name == "Hammer of Wrath" or name == "Judgement" or name == "Holy Strike" or name == "Seal of Righteousness", false
	end
	c.env.C_Spell.IsSpellInRange = function(name)
		return name == "Hammer of Wrath"
	end
	c.Fire("PLAYER_SWING_RANGE_UPDATE", 0, false, true)
	ui:Refresh()
	AssertEq(ui.status:GetText(), "FINISH!", "PvP 30yd FINISH! must not be overridden by MOVE CLOSER")
end)

local RU_SPELL_BY_ID = {
	[20271]   = "Правосудие",
	[678]     = "Удар воина Света",
	[879]     = "Экзорцизм",
	[26573]   = "Освящение",
	[24275]   = "Молот гнева",
	[853]     = "Молот правосудия",
	[20473]   = "Шок небес",
	[2812]    = "Гнев небес",
	[20375]   = "Печать повиновения",
	[21084]   = "Печать праведности",
	[20288]   = "Печать праведности",
	[1311656] = "Печать ярости",
	[21082]   = "Печать воина Света",
	[20305]   = "Печать воина Света",
	[20164]   = "Печать справедливости",
	[20165]   = "Печать Света",
	[20166]   = "Печать мудрости",
	[20217]   = "Благословение королей",
	[25898]   = "Великое благословение королей",
	[19740]   = "Благословение могущества",
	[19834]   = "Благословение могущества",
	[25782]   = "Великое благословение могущества",
	[19742]   = "Благословение мудрости",
	[19850]   = "Благословение мудрости",
	[25894]   = "Великое благословение мудрости",
	[1044]    = "Благословение свободы",
	[1022]    = "Благословение защиты",
	[6940]    = "Благословение жертвенности",
	[1038]    = "Благословение спасения",
	[25895]   = "Великое благословение спасения",
	[20911]   = "Благословение неприкосновенности",
	[25899]   = "Великое благословение неприкосновенности",
	[19977]   = "Благословение Света",
	[25890]   = "Великое благословение Света",
	[7294]    = "Аура воздаяния",
	[20218]   = "Аура святости",
	[465]     = "Аура благочестия",
	[19746]   = "Аура сосредоточенности",
	[19876]   = "Аура защиты от темной магии",
	[19888]   = "Аура защиты от магии льда",
	[19891]   = "Аура защиты от огня",
	[1310735] = "Освобожденный гнев",
	[1152]    = "Очищение",
	[4987]    = "Омовение",
	[25780]   = "Праведное неистовство",
	[31884]   = "Гнев карателя",
	[20572]   = "Кровавое неистовство",
	[26297]   = "Берсерк",
	[20066]   = "Покаяние",
	[7744]    = "Воля Отрекшихся",
	[642]     = "Божественный щит",
	[498]     = "Божественная защита",
	[59752]   = "Каждый за себя",
	[1953]    = "Скачок",
	[2061]    = "Быстрое исцеление",
	[23276]   = "Невосприимчивость к страху, превращению и оглушению",
	[20424]   = "Печать повиновения",
}

Test("102. Russian (ruRU) core rotation, seal tracking, proc filtering, twists, keybinds, and HUD short seal", function()
	local c = CreateEnv({
		locale = "ruRU",
		inCombat = true,
		playerLevel = 60,
		weaponSpeed = 3.50,
		spellById = RU_SPELL_BY_ID,
		knownSpells = {
			["Правосудие"] = 20271,
			["Удар воина Света"] = 678,
			["Печать повиновения"] = 20375,
			["Печать праведности"] = 21084,
			["Печать ярости"] = 1311656,
			["Освобожденный гнев"] = 1310735,
		},
		usableSpells = {
			["Правосудие"] = true,
			["Удар воина Света"] = true,
			["Печать повиновения"] = true,
			["Печать праведности"] = true,
			["Печать ярости"] = true,
		},
		inRangeSpells = {
			["Правосудие"] = true,
			["Удар воина Света"] = true,
		},
		actionSlots = {
			[1] = { type = "spell", id = 20271 },
			[2] = { type = "spell", id = 20375 },
		},
		bindings = {
			["ACTIONBUTTON1"] = "1",
			["ACTIONBUTTON2"] = "Q",
		},
	})

	AssertEq(c.ns.SPELLS.JUDGEMENT, "Правосудие", "SPELLS.JUDGEMENT resolves to Russian")
	AssertEq(c.ns.SPELLS.SEAL_COMMAND, "Печать повиновения", "SPELLS.SEAL_COMMAND resolves to Russian")
	AssertEq(c.ns.SEAL_PREFIX, "Печать ", "SEAL_PREFIX detects shared Russian seal prefix")

	local pq = c.ns:GetModule("PriorityQueue")
	local tracker = c.ns:GetModule("CombatTracker")
	local ui = c.ns:GetModule("UI")
	local kb = c.ns:GetModule("Keybinds")

	-- Keybind resolves Russian action bar spell & UTF-8-safe truncation
	AssertEq(kb:GetForSpell("Правосудие"), "1", "Keybind matches Russian Judgement")
	AssertEq(kb:GetForSpell("Печать повиновения"), "Q", "Keybind matches Russian Seal of Command")
	AssertEq(kb.FormatKey("SHIFT-Ф"), "SФ", "FormatKey preserves single Cyrillic character after modifier")
	AssertEq(kb.FormatKey("АБВГД"), "АБВГ", "FormatKey truncates multi-byte UTF-8 keybinds to 4 characters without splitting")

	-- Tooltip weapon speed parsing handles Russian comma decimal and CJK fullwidth colon (out of combat)
	local engine = c.ns:GetModule("WeaponEngine")
	c.SetCombat(false)
	c.env.SPEED = "Скорость"
	c.env.C_TooltipInfo = {
		GetInventoryItem = function()
			return { lines = { { rightText = "Скорость 3,40" } } }
		end,
	}
	engine:ReadWeapon()
	AssertEq(engine.weaponSpeed, 3.4, "WeaponEngine parses Russian 'Скорость 3,40' tooltip speed")
	c.env.SPEED = "速度"
	c.env.C_TooltipInfo = {
		GetInventoryItem = function()
			return { lines = { { rightText = "速度：2.80" } } }
		end,
	}
	engine:ReadWeapon()
	AssertEq(engine.weaponSpeed, 2.8, "WeaponEngine parses CJK '速度：2.80' tooltip speed")
	c.env.SPEED = nil
	c.env.C_TooltipInfo = nil
	engine.weaponSpeed = 3.50
	c.SetCombat(true)

	-- Missing seal recommends Russian Seal of Command
	local cur = pq:Evaluate()
	AssertEq(cur, "Печать повиновения", "Should recommend Russian Seal of Command when unsealed")

	-- Real cast of Seal of Command tracks seal and triggers GCD
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20375)
	AssertEq(tracker:GetActiveSeal(), "Печать повиновения", "Active seal must be Russian Seal of Command")
	Assert(pq:GetGcdRemaining() > 1.0, "Real Seal cast must trigger GCD")

	-- Wait out GCD, then Judgement fires off-GCD
	c.Advance(1.6)
	ui:Refresh()
	AssertEq(pq:Evaluate(), "Правосудие", "Should recommend Russian Judgement")
	AssertEq(ui.status:GetText(), "повиновения  28s", "HUD status must strip Russian 'Печать ' prefix")

	-- Cast Judgement (off-GCD) and verify cooldown tracked
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	AssertEq(pq:GetGcdRemaining(), 0, "Russian Judgement must be off-GCD")
	Assert(pq:GetRemaining("Правосудие") > 9.0, "Russian Judgement cooldown must be tracked")

	-- Trigger melee proc (20424) -> must NOT reset seal timer or GCD
	c.Advance(3.0)
	local remBeforeProc = tracker:GetSealRemaining()
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "p1", 20424)
	AssertEq(pq:GetGcdRemaining(), 0, "Russian Seal melee proc 20424 must not trigger GCD")
	Assert(math.abs(tracker:GetSealRemaining() - remBeforeProc) < 0.05, "Russian Seal proc must not reset 30s expiry")

	-- Build 3 Unsealed Wrath echoes -> should recommend Russian Seal of Righteousness twist
	for i = 1, 3 do
		c.Fire("PLAYER_SWING", 3.50, 0)
		c.Advance(3.6)
	end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j2", 20271)  -- put Judgement on CD
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)   -- put Holy Strike on CD
	c.Advance(1.6)
	AssertEq(pq:Evaluate(), "Печать праведности", "3 echoes on slow weapon must twist to Russian Seal of Righteousness")

	-- Safety: Seal of Fury never recommends Judgement
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sf1", 1311656)
	c.Advance(12.0) -- Judgement ready again
	AssertEq(tracker:GetActiveSeal(), "Печать ярости", "Seal of Fury tracked in Russian")
	local curFury = pq:Evaluate()
	Assert(curFury ~= "Правосудие", "Judgement must NEVER be recommended while Russian Seal of Fury is active")
end)

Test("103. Russian (ruRU) Blessings, Greater Blessings, Auras, Exorcism creatureTypeID, and UI error globals", function()
	local c = CreateEnv({
		locale = "ruRU",
		inCombat = false,
		playerLevel = 60,
		spellById = RU_SPELL_BY_ID,
		creatureTypes = { [3] = "Демон", [6] = "Нежить" },
		targetType = "Нежить",
		targetTypeID = 6,
		knownSpells = {
			["Правосудие"] = 20271,
			["Удар воина Света"] = 678,
			["Печать повиновения"] = 20375,
			["Печать праведности"] = 21084,
			["Экзорцизм"] = 879,
			["Благословение королей"] = 20217,
			["Великое благословение королей"] = 25898,
			["Аура воздаяния"] = 7294,
			["Аура сосредоточенности"] = 19746,
		},
		usableSpells = {
			["Правосудие"] = true,
			["Удар воина Света"] = true,
			["Печать повиновения"] = true,
			["Печать праведности"] = true,
			["Экзорцизм"] = true,
			["Благословение королей"] = true,
			["Великое благословение королей"] = true,
		},
		inRangeSpells = {
			["Правосудие"] = true,
			["Удар воина Света"] = true,
			["Экзорцизм"] = true,
		},
	})
	c.env.IsInRaid = function() return true end
	c.env.GetNumGroupMembers = function() return 10 end
	c.env.SPELL_FAILED_BAD_TARGETS = "Неверная цель"

	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")

	AssertEq(tracker:IsSealName("Печать повиновения"), true, "IsSealName matches Russian Seal")
	AssertEq(tracker:IsStatBlessingName("Благословение королей"), true, "IsStatBlessingName matches Russian Blessing")
	AssertEq(tracker:IsStatBlessingName("Великое благословение королей"), true, "IsStatBlessingName matches Russian Greater Blessing")
	AssertEq(tracker:IsStatBlessingName("Благословение спасения"), false, "IsStatBlessingName excludes Russian Salvation")
	AssertEq(tracker:IsAuraName("Аура воздаяния"), true, "IsAuraName matches Russian Aura")

	-- Raid prefers Greater Blessing of Kings in Russian
	AssertEq(tracker:GetMissingBlessing(), "Великое благословение королей", "Raid self-blessing prefers Russian Greater Blessing of Kings")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "gbk", 25898)
	AssertEq(tracker:GetMissingBlessing(), nil, "Casting Russian Greater Blessing of Kings clears missing blessing reminder")

	-- Missing Aura recommends Russian Retribution Aura
	AssertEq(tracker:GetMissingAura(), "Аура воздаяния", "Missing aura recommends Russian Retribution Aura")

	-- Exorcism detects Undead via creatureTypeID=6 even with Russian name "Нежить"
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(tracker:IsTargetUndeadOrDemon(), true, "creatureTypeID=6 ('Нежить') must enable Exorcism")

	-- Localized SPELL_FAILED_BAD_TARGETS clears Exorcism eligibility in combat
	c.SetCombat(true)
	c.Fire("UI_ERROR_MESSAGE", 1, "Неверная цель")
	c.env.UnitCreatureType = function() return nil end
	AssertEq(tracker:IsTargetUndeadOrDemon(), false, "Localized SPELL_FAILED_BAD_TARGETS must reject Exorcism in combat")

	-- Put Exorcism eligible again via ID and verify PriorityQueue picks Russian Exorcism when J/HS on CD
	c.SetCombat(false)
	c.env.UnitCreatureType = function() return "Демон", 3 end
	c.Fire("PLAYER_TARGET_CHANGED")
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20375)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Advance(1.6)
	AssertEq(pq:Evaluate(), "Экзорцизм", "creatureTypeID=3 ('Демон') must recommend Russian Exorcism")
end)

Test("104. Russian (ruRU) PvP Engine, Talent Advisor IDs, and Schema 7 SavedVariables migration", function()
	local preMigrationDB = {
		schema = 6,
		locale = "enUS",
		auto = false,
		manual = {
			sealA = "Seal of Command",
			stacksA = 3,
			sealB = "Seal of Righteousness",
			stacksB = 1,
		},
		learnedCooldowns = {
			["Judgement"] = 8.0,
		},
		lastOwnBlessing = {
			name = "Blessing of Kings",
			expiresAt = 1300,
		},
	}

	local c = CreateEnv({
		locale = "ruRU",
		inCombat = true,
		playerLevel = 60,
		targetIsPlayer = true,
		targetClass = "MAGE",
		savedDB = preMigrationDB,
		spellById = RU_SPELL_BY_ID,
		knownSpells = {
			["Правосудие"] = 20271,
			["Удар воина Света"] = 678,
			["Печать повиновения"] = 20375,
			["Печать праведности"] = 21084,
			["Молот правосудия"] = 853,
			["Покаяние"] = 20066,
		},
		usableSpells = {
			["Правосудие"] = true,
			["Удар воина Света"] = true,
			["Печать повиновения"] = true,
			["Печать праведности"] = true,
			["Молот правосудия"] = true,
			["Покаяние"] = true,
		},
		inRangeSpells = {
			["Правосудие"] = true,
			["Удар воина Света"] = true,
			["Молот правосудия"] = true,
			["Покаяние"] = true,
		},
	})

	-- 1. Schema 6 -> 7 & locale migration checks
	AssertEq(c.ns.db.schema, 7, "DB schema must migrate to 7")
	AssertEq(c.ns.db.locale, "ruRU", "DB locale must update to ruRU")
	AssertEq(c.ns.db.manual.sealA, "SEAL_COMMAND", "Legacy English sealA migrates to canonical key SEAL_COMMAND")
	AssertEq(c.ns.db.manual.sealB, "SEAL_RIGHT", "Legacy English sealB migrates to canonical key SEAL_RIGHT")
	AssertEq(c.ns.db.learnedCooldowns["Правосудие"], 8.0, "Learned Judgement cooldown remaps to Russian spell name")
	AssertEq(c.ns.db.lastOwnBlessing.name, "Благословение королей", "lastOwnBlessing remaps to Russian name")

	local pq = c.ns:GetModule("PriorityQueue")
	local pSeal, _, sSeal = pq:GetSealPair()
	AssertEq(pSeal, "Печать повиновения", "Manual SEAL_COMMAND resolves to Russian Seal of Command")
	AssertEq(sSeal, "Печать праведности", "Manual SEAL_RIGHT resolves to Russian Seal of Righteousness")

	-- 2. PvP Engine: Blink (1953) & Heal (2061) & Trinket (23276) work in Russian
	local pvp = c.ns:GetModule("PvPEngine")
	c.Fire("UNIT_SPELLCAST_START", "target", "h1", 2061)
	AssertEq(pvp:IsTargetHealer(), true, "Enemy casting heal spellID 2061 ('Быстрое исцеление') must mark healer")

	c.env.C_SwingTimer.IsTargetWithinSwingRange = function() return false end
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 20375)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "target", "b1", 1953)
	AssertEq(pvp:IsTargetBlinked(), true, "Enemy Blink spellID 1953 ('Скачок') must trigger IsTargetBlinked")
	AssertEq(pq:Evaluate(), "Покаяние", "Russian Blink catch must recommend Repentance ('Покаяние')")
	AssertEq(pq.currentPvpLabel, "CATCH BLINK!", "Blink catch label must be CATCH BLINK!")

	c.env.C_Item = {
		GetItemSpell = function(itemID)
			if itemID == 18850 then return "Невосприимчивость к страху, превращению и оглушению", 23276 end
			return nil
		end,
		GetItemCooldown = function() return 0, 0, 1 end,
	}
	c.env.GetInventoryItemID = function(_, slot) return slot == 13 and 18850 or nil end
	AssertEq(pvp:FindReadyPvpTrinket(), "Невосприимчивость к страху, превращению и оглушению",
		"PvP trinket spellID 23276 must be detected regardless of Russian spell name")

	-- 3. Talent Advisor matches Forever talent IDs even when overrideName is Russian
	c.SetCombat(false)
	local talents = c.ns:GetModule("Talents")
	local btnBen = c.MakeFrame("Button")
	btnBen.nodeInfo = { ID = 105706, ranksPurchased = 0, maxRanks = 5, entryIDs = { 101 } }
	local btnUw = c.MakeFrame("Button")
	btnUw.nodeInfo = { ID = 105692, ranksPurchased = 0, maxRanks = 1, entryIDs = { 102 } }
	local btnChamp = c.MakeFrame("Button")
	btnChamp.nodeInfo = { ID = 110882, ranksPurchased = 5, maxRanks = 5, entryIDs = { 103 } }

	local tf = c.MakeFrame("Frame")
	tf._shown = true
	tf.IsVisible = function() return true end
	tf.configurationInfo = { ID = 1 }
	tf.nodeIDToButton = { [105706] = btnBen, [105692] = btnUw, [110882] = btnChamp }
	c.env.PlayerSpellsFrame = { TalentsFrame = tf }
	c.env.C_Traits = {
		GetEntryInfo = function(_, entryID)
			if entryID == 101 then return { definitionID = 135236 } end
			if entryID == 102 then return { definitionID = 135222 } end
			return { definitionID = 142634 }
		end,
		GetDefinitionInfo = function(defID)
			if defID == 135236 then return { spellID = 20101, overrideName = "Благодарение" } end
			if defID == 135222 then return { spellID = 1310735, overrideName = "Освобожденный гнев" } end
			return { spellID = 1311084, overrideName = "Защитник Света" }
		end,
	}

	talents:RefreshOverlay()
	Assert(talents.activeOverlays["Benediction"] ~= nil, "Russian Benediction must match by Forever ID")
	AssertEq(talents.activeOverlays["Benediction"].badgeText:GetText(), "RP NEXT", "First DPS talent must show RP NEXT")
	Assert(talents.activeOverlays["Unsealed Wrath"] ~= nil, "Russian Unsealed Wrath must match by Forever ID")
	AssertEq(talents.activeOverlays["Unsealed Wrath"].badgeText:GetText(), "RP 0/1", "Planned UW must show RP 0/1")
	Assert(talents.activeOverlays["Champion of the Light"] ~= nil, "Russian Champion of the Light must match by Forever ID")
end)

Test("105. CCWheel: Paladin-only gating & zero-friendly-spell startup safety", function()
	local warriorCtrl = CreateEnv({ playerClass = "WARRIOR" })
	local wWheel = warriorCtrl.ns:GetModule("CCWheel")
	AssertEq(wWheel.built, nil, "Non-Paladin must not build CCWheel secure frames")

	local palaCtrl = CreateEnv({
		knownSpells = {
			["Judgement"] = 20271,
			["Hammer of Justice"] = 853,
		},
	})
	local pWheel = palaCtrl.ns:GetModule("CCWheel")
	AssertEq(pWheel.built, true, "Paladin must build CCWheel frames")
	AssertEq(pWheel.controller:GetAttribute("enabled"), true, "Controller enabled by default")
	AssertEq(pWheel.controller:GetAttribute("hasHostileSlots"), true, "Hostile wheel has slots")
	AssertEq(pWheel.controller:GetAttribute("hasFriendlySlots"), false, "Friendly wheel safely reports 0 slots when unlearned")
	Assert(pWheel.trigger ~= nil and pWheel.trigger._wrappedScripts == nil, "Trigger exists as secure button")
	AssertEq(#pWheel.controller._wrappedScripts, 1, "Controller wraps trigger OnClick")
	AssertEq(pWheel.controller._wrappedScripts[1].target, pWheel.trigger, "Wrapped target is RetPulseCCWheelTrigger")
end)

Test("106. CCWheel: learned spell filtering & Cleanse -> Purify fallback", function()
	local c = CreateEnv({
		knownSpells = {
			["Hammer of Justice"] = 853,
			["Judgement"] = 20271,
			["Blessing of Protection"] = 1022,
			["Blessing of Freedom"] = 1044,
			["Purify"] = 1152,
			["Lay on Hands"] = 633,
		},
	})
	local wheel = c.ns:GetModule("CCWheel")
	local hostile = wheel:ResolveActiveSpells("hostile")
	AssertEq(#hostile, 2, "Only learned hostile CC/tactical spells appear")
	AssertEq(hostile[1].spell, "Hammer of Justice", "First hostile spell is HoJ")
	AssertEq(hostile[2].spell, "Judgement", "Second hostile spell is Judgement")

	local friendly = wheel:ResolveActiveSpells("friendly")
	AssertEq(#friendly, 4, "Friendly wheel includes Purify fallback when Cleanse is unlearned")
	AssertEq(friendly[3].spell, "Purify", "Purify fills Cleanse slot at low level")

	-- Learn Cleanse -> replaces Purify
	c.env.C_Spell.GetSpellIDForSpellIdentifier = function(name)
		local map = {
			["Hammer of Justice"] = 853,
			["Judgement"] = 20271,
			["Blessing of Protection"] = 1022,
			["Blessing of Freedom"] = 1044,
			["Cleanse"] = 4987,
			["Purify"] = 1152,
			["Lay on Hands"] = 633,
		}
		return map[name]
	end
	c.env.C_SpellBook.IsSpellKnown = function(id)
		return id == 853 or id == 20271 or id == 1022 or id == 1044 or id == 4987 or id == 633
	end
	wheel:RefreshConfig()
	local friendlyUpgraded = wheel:ResolveActiveSpells("friendly")
	AssertEq(#friendlyUpgraded, 4, "Friendly count remains 4 with Cleanse")
	AssertEq(friendlyUpgraded[3].spell, "Cleanse", "Cleanse replaces Purify once learned")
end)

Test("107. CCWheel: focus/clearfocus vs target mode macro generation", function()
	local c = CreateEnv({
		knownSpells = {
			["Hammer of Justice"] = 853,
			["Repentance"] = 20066,
			["Blessing of Protection"] = 1022,
		},
	})
	local wheel = c.ns:GetModule("CCWheel")

	-- Default: focus + auto-clearfocus
	AssertEq(wheel.trigger:GetAttribute("macrotext1"),
		"/focus [@mouseover,harm,nodead][@mouseover,help,nodead]",
		"Trigger sets @focus on mouseover")
	AssertEq(wheel.trigger:GetAttribute("macrotext-clear"), "/clearfocus",
		"Trigger clear action clears focus")

	local hSlot1 = wheel.hostileWheel.slots[1].button
	AssertEq(hSlot1:GetAttribute("macrotext1"),
		"/cast [@focus,harm,nodead] Hammer of Justice\n/clearfocus",
		"Hostile petal casts on @focus harm,nodead and clears focus")
	AssertEq(hSlot1:GetAttribute("macrotext2"), "/clearfocus",
		"Right-click on petal cancels and clears focus")
	AssertEq(wheel.hostileWheel.centerBtn:GetAttribute("macrotext1"), "/clearfocus",
		"Center button click cancels and clears focus")
	AssertEq(wheel.hostileWheel.closeBtn:GetAttribute("macrotext2"), "/clearfocus",
		"Panel right-click cancels and clears focus")

	local fSlot1 = wheel.friendlyWheel.slots[1].button
	AssertEq(fSlot1:GetAttribute("macrotext1"),
		"/cast [@focus,help,nodead] Blessing of Protection\n/clearfocus",
		"Friendly petal casts on @focus help,nodead and clears focus")

	-- Disable auto-clear focus
	c.ns.db.ccWheelClearFocus = false
	wheel:RefreshConfig()
	AssertEq(hSlot1:GetAttribute("macrotext1"),
		"/cast [@focus,harm,nodead] Hammer of Justice",
		"Disabling clearfocus omits /clearfocus from petal macro")
	AssertEq(wheel.trigger:GetAttribute("macrotext-clear"), nil,
		"Disabling clearfocus clears trigger clear macro")
	AssertEq(wheel.controller:GetAttribute("clearOnClose"), false,
		"Controller clearOnClose reflects setting")

	-- Switch to target mode
	c.ns.db.ccWheelMode = "target"
	wheel:RefreshConfig()
	AssertEq(wheel.trigger:GetAttribute("macrotext1"),
		"/target [@mouseover,harm,nodead][@mouseover,help,nodead]",
		"Target mode trigger switches target to mouseover")
	AssertEq(hSlot1:GetAttribute("macrotext1"),
		"/cast [@target,harm,nodead] Hammer of Justice",
		"Target mode petal casts on @target")
	AssertEq(fSlot1:GetAttribute("macrotext1"),
		"/cast [@target,help,nodead] Blessing of Protection",
		"Target mode friendly petal casts on @target")
	AssertEq(wheel.controller:GetAttribute("unitMode"), "target",
		"Controller unitMode updates to target")
end)

Test("108. CCWheel: spell toggles hide unused slots and update radial layout", function()
	local c = CreateEnv({
		knownSpells = {
			["Hammer of Justice"] = 853,
			["Repentance"] = 20066,
			["Judgement"] = 20271,
		},
	})
	local wheel = c.ns:GetModule("CCWheel")
	AssertEq(wheel.hostileWheel.slots[1].active, true, "Slot 1 active")
	AssertEq(wheel.hostileWheel.slots[2].active, true, "Slot 2 active")
	AssertEq(wheel.hostileWheel.slots[3].active, true, "Slot 3 active")
	AssertEq(wheel.hostileWheel.slots[4].active, false, "Slot 4 inactive")

	c.ns.db.ccWheelSpellRepentance = false
	wheel:RefreshConfig()
	AssertEq(wheel.hostileWheel.slots[1].spell, "Hammer of Justice", "Slot 1 HoJ")
	AssertEq(wheel.hostileWheel.slots[2].spell, "Judgement", "Slot 2 shifts to Judgement")
	AssertEq(wheel.hostileWheel.slots[3].active, false, "Slot 3 deactivated")
	AssertEq(wheel.hostileWheel.slots[3].button:GetAttribute("macrotext1"), nil, "Unused slot clears macrotext1")

	-- Two active petals sit at 12 o'clock (y = +58) and 6 o'clock (y = -58)
	local p1 = { wheel.hostileWheel.slots[1].button:GetPoint(1) }
	local p2 = { wheel.hostileWheel.slots[2].button:GetPoint(1) }
	Assert(math.abs(p1[4]) < 0.01 and p1[5] > 57, "First of 2 petals at 12 o'clock")
	Assert(math.abs(p2[4]) < 0.01 and p2[5] < -57, "Second of 2 petals at 6 o'clock")

	-- Disable remaining hostile spells -> controller marks hasHostileSlots = false
	c.ns.db.ccWheelSpellHoJ = false
	c.ns.db.ccWheelSpellJudgement = false
	wheel:RefreshConfig()
	AssertEq(wheel.controller:GetAttribute("hasHostileSlots"), false, "All hostile disabled sets hasHostileSlots=false")
end)

Test("109. CCWheel: combat lockdown defers rebuild until PLAYER_REGEN_ENABLED", function()
	local c = CreateEnv({
		knownSpells = {
			["Hammer of Justice"] = 853,
			["Repentance"] = 20066,
		},
	})
	local wheel = c.ns:GetModule("CCWheel")
	c.SetCombat(true)
	c.ns.db.ccWheelMode = "target"
	wheel:RefreshConfig()

	AssertEq(wheel.pendingRebuild, true, "Rebuild deferred during combat")
	AssertEq(wheel.controller:GetAttribute("unitMode"), "focus", "Protected attribute untouched in combat")

	c.SetCombat(false)
	AssertEq(wheel.pendingRebuild, false, "Pending rebuild cleared after combat")
	AssertEq(wheel.controller:GetAttribute("unitMode"), "target", "Protected attribute updated after combat")
end)

Test("110. CCWheel: cooldown swipe, OOR red tint, OOM blue tint, hover zoom & secret name safety", function()
	local hojDur = { __dur = true }
	local c = CreateEnv({
		knownSpells = {
			["Hammer of Justice"] = 853,
			["Judgement"] = 20271,
		},
		cooldownDurations = {
			["Hammer of Justice"] = hojDur,
		},
	})
	c.env.C_Spell.IsSpellInRange = function(spell, unit)
		if spell == "Hammer of Justice" and unit == "focus" then return false end
		return true
	end
	c.env.C_Spell.IsSpellUsable = function(spell)
		if spell == "Judgement" then return false, true end
		return true, false
	end
	c.env.UnitName = function(u)
		if u == "focus" then
			return setmetatable({ __secret = true }, { __tostring = function() error("secret") end })
		end
		return "Mob"
	end

	local wheel = c.ns:GetModule("CCWheel")
	local hw = wheel.hostileWheel
	hw:Show()
	local onShow = hw:GetScript("OnShow")
	onShow(hw)

	AssertEq(hw.unitLabel:GetText(), "Hostile", "Secret unit name falls back cleanly to Hostile")
	AssertEq(hw.slots[1].cooldown._cdDurObj, hojDur, "HoJ cooldown uses secret-safe duration object")
	AssertEq(hw.slots[1].icon._vc[1], c.ns.UITheme.OOR[1], "OOR spell gets red vertex tint")
	AssertEq(hw.slots[2].icon._vc[3], c.ns.UITheme.OOM[3], "OOM spell gets blue vertex tint")

	-- Hover zoom scales artwork visual without changing protected button size
	local btn1 = hw.slots[1].button
	local origW, origH = btn1:GetSize()
	AssertEq(btn1:GetAttribute("oocBlocked"), true, "OOR HoJ sets oocBlocked out of combat")
	AssertEq(hw.slots[2].button:GetAttribute("oocBlocked"), false, "In-range Judgement is not oocBlocked")
	btn1:GetScript("OnEnter")(btn1)
	AssertEq(hw.hoverLabel:GetText(), "Hammer of Justice (Out of range)", "OOR hover displays Out of range caption")
	Assert(hw.slots[1].desiredScale > 1.0, "Hover sets desired artwork scale > 1.0")
	hw:GetScript("OnUpdate")(hw, 0.2)
	local newBtnW, newBtnH = btn1:GetSize()
	AssertEq(newBtnW, origW, "Protected button width untouched on hover")
	AssertEq(newBtnH, origH, "Protected button height untouched on hover")
	AssertEq(hw.slots[1].visual:GetParent(), hw.slots[1].holder, "Visual sits under non-protected holder")
	Assert(hw.slots[1].visual:GetScale() > 1.0, "Non-protected artwork visual scales up on hover")

	btn1:GetScript("OnLeave")(btn1)
	AssertEq(hw.slots[1].desiredScale, 1.0, "Leave restores desired artwork scale to 1.0")
end)

Test("111. CCWheel: slash commands, scale clamping, and optional Masque group", function()
	local registered = {}
	local c = CreateEnv({
		knownSpells = {
			["Hammer of Justice"] = 853,
		},
		bindings = {
			["CLICK RetPulseCCWheelTrigger:LeftButton"] = "BUTTON3",
		},
		masqueProvider = {
			Group = function(_, addon, groupName)
				local g = { addon = addon, name = groupName, buttons = {}, db = { Disabled = false } }
				function g:AddButton(btn, regions)
					self.buttons[#self.buttons + 1] = { btn = btn, regions = regions }
				end
				function g:RegisterCallback(cb)
					self.cb = cb
				end
				registered[groupName] = g
				return g
			end,
		},
	})
	local wheel = c.ns:GetModule("CCWheel")
	Assert(registered["CC Wheel"] ~= nil, "Masque CC Wheel group registered")
	AssertEq(#registered["CC Wheel"].buttons, 12, "All 12 pooled petal visuals registered with Masque")
	AssertEq(registered["CC Wheel"].buttons[1].regions.Normal, nil, "Masque Normal skinning is not suppressed")
	Assert(registered["CC Wheel"].buttons[1].btn:GetNormalTexture() ~= nil, "Registered visual button provides NormalTexture for Masque")
	AssertEq(wheel.hostileWheel.slots[1].border:GetAlpha(), 0, "Fallback border hidden while Masque is active")
	registered["CC Wheel"].db.Disabled = true
	registered["CC Wheel"].cb()
	AssertEq(wheel.hostileWheel.slots[1].border:GetAlpha(), 1, "Fallback border restored when Masque group is disabled")
	AssertEq(wheel:GetBoundKeyLabel(), "BUTTON3", "Reads bound key via GetBindingKey")

	c.ns:HandleSlash("wheel off")
	AssertEq(c.ns.db.ccWheelEnabled, false, "/rp wheel off disables wheel")
	AssertEq(wheel.controller:GetAttribute("enabled"), false, "Controller disabled after /rp wheel off")

	c.ns:HandleSlash("wheel on")
	AssertEq(c.ns.db.ccWheelEnabled, true, "/rp wheel on re-enables wheel")

	c.ns:HandleSlash("wheel scale 5.0")
	AssertEq(c.ns.db.ccWheelScale, 1.8, "/rp wheel scale clamps to max 1.8")
	AssertEq(wheel.hostileWheel:GetScale(), 1.8, "Wheel scale applies to frame")

	c.ns:HandleSlash("wheel bind BUTTON4")
	AssertEq(wheel:GetBoundKeyLabel(), "BUTTON4", "/rp wheel bind BUTTON4 updates keybind")

	c.ns:HandleSlash("wheel unbind")
	AssertEq(wheel:GetBoundKeyLabel(), nil, "/rp wheel unbind clears keybind")
end)

Test("112. CCWheel: Russian (ruRU) localized Turn Undead & Lay on Hands macros", function()
	local c = CreateEnv({
		locale = "ruRU",
		knownSpells = {
			["Изгнание нежити"] = 2878,
			["Возложение рук"] = 633,
		},
		spellById = {
			[2878] = "Изгнание нежити",
			[633] = "Возложение рук",
		},
	})
	local wheel = c.ns:GetModule("CCWheel")
	AssertEq(wheel.hostileWheel.slots[1].spell, "Изгнание нежити", "Russian Turn Undead resolved")
	AssertEq(wheel.hostileWheel.slots[1].button:GetAttribute("macrotext1"),
		"/cast [@focus,harm,nodead] Изгнание нежити\n/clearfocus",
		"Russian Turn Undead macrotext uses localized name")
	AssertEq(wheel.friendlyWheel.slots[1].spell, "Возложение рук", "Russian Lay on Hands resolved")
	AssertEq(wheel.friendlyWheel.slots[1].button:GetAttribute("macrotext1"),
		"/cast [@focus,help,nodead] Возложение рук\n/clearfocus",
		"Russian Lay on Hands macrotext uses localized name")
end)

Test("113. CCWheel: target creature-type compatibility dims restricted spells & disables hover zoom", function()
	local c = CreateEnv({
		knownSpells = {
			["Hammer of Justice"] = 853,
			["Repentance"] = 20066,
			["Turn Undead"] = 2878,
			["Exorcism"] = 879,
		},
	})
	local curType, curTypeID, curIsPlayer = "Beast", 1, false
	c.env.UnitIsPlayer = function(u)
		if u == "focus" then return curIsPlayer end
		return u == "player"
	end
	c.env.UnitCreatureType = function(u)
		if u == "focus" then return curType, curTypeID end
		return "Humanoid", 7
	end
	c.env.C_Spell.IsSpellInRange = function() return true end

	local wheel = c.ns:GetModule("CCWheel")
	local hw = wheel.hostileWheel
	local hojSlot, repSlot, turnSlot, exoSlot = hw.slots[1], hw.slots[2], hw.slots[3], hw.slots[4]

	-- 1. Beast: HoJ ok; Repentance (Humanoid only), Turn Undead (Undead only), Exorcism (Undead/Demon) dimmed
	hw:Show()
	hw:GetScript("OnShow")(hw)
	AssertEq(hojSlot.incompatibleReason, nil, "Beast: HoJ compatible")
	AssertEq(hojSlot.visual:GetAlpha(), 1.0, "Beast: HoJ full alpha")
	AssertEq(repSlot.incompatibleReason, "Humanoid only", "Beast: Repentance incompatible")
	AssertEq(turnSlot.incompatibleReason, "Undead only", "Beast: Turn Undead incompatible")
	AssertEq(exoSlot.incompatibleReason, "Undead / Demon only", "Beast: Exorcism incompatible")
	Assert(turnSlot.visual:GetAlpha() < 0.5, "Beast: Turn Undead visual dimmed")

	-- Incompatible petal does not zoom and displays reason on hover
	turnSlot.button:GetScript("OnEnter")(turnSlot.button)
	AssertEq(turnSlot.desiredScale, 1.0, "Incompatible spell does not zoom on hover")
	AssertEq(hw.hoverLabel:GetText(), "Turn Undead (Undead only)", "Incompatible hover caption explains restriction")

	-- 2. Undead (DB2 typeID 6): Turn Undead & Exorcism enabled, Repentance dimmed
	curType, curTypeID, curIsPlayer = "Undead", 6, false
	AssertEq(c.ns.IsUndeadCreatureType("Undead", 6), true, "Core helper treats typeID 6 as Undead")
	AssertEq(c.ns.IsUndeadCreatureType("Demon", 3), false, "Core helper treats typeID 3 as non-Undead")
	wheel:UpdateWheelVisuals(hw)
	AssertEq(turnSlot.incompatibleReason, nil, "Undead: Turn Undead compatible")
	AssertEq(exoSlot.incompatibleReason, nil, "Undead: Exorcism compatible")
	AssertEq(repSlot.incompatibleReason, "Humanoid only", "Undead: Repentance incompatible")

	-- 3. Demon (DB2 typeID 3): Exorcism enabled, Turn Undead & Repentance dimmed
	curType, curTypeID, curIsPlayer = "Demon", 3, false
	wheel:UpdateWheelVisuals(hw)
	AssertEq(exoSlot.incompatibleReason, nil, "Demon: Exorcism compatible")
	AssertEq(turnSlot.incompatibleReason, "Undead only", "Demon: Turn Undead incompatible")
	AssertEq(repSlot.incompatibleReason, "Humanoid only", "Demon: Repentance incompatible")

	-- 4. Enemy Player: Repentance enabled, Turn Undead & Exorcism dimmed
	curType, curTypeID, curIsPlayer = "Humanoid", 7, true
	wheel:UpdateWheelVisuals(hw)
	AssertEq(repSlot.incompatibleReason, nil, "Player: Repentance compatible")
	AssertEq(turnSlot.incompatibleReason, "Undead only", "Player: Turn Undead incompatible")
	AssertEq(exoSlot.incompatibleReason, "Undead / Demon only", "Player: Exorcism incompatible")

	-- 5. Secret creature type fails open (never falsely dims)
	curIsPlayer = false
	c.env.UnitCreatureType = function()
		local sec = setmetatable({ __secret = true }, { __tostring = function() error("secret") end })
		return sec, sec
	end
	wheel:UpdateWheelVisuals(hw)
	AssertEq(turnSlot.incompatibleReason, nil, "Secret creature type fails open for Turn Undead")
	AssertEq(exoSlot.incompatibleReason, nil, "Secret creature type fails open for Exorcism")
	AssertEq(repSlot.incompatibleReason, nil, "Secret creature type fails open for Repentance")
end)

Test("114. PulseWheel: class-agnostic reuse for another class (e.g. Rogue hostile-only wheel)", function()
	local c = CreateEnv({
		knownSpells = {
			["Sap"] = 6770,
			["Blind"] = 2094,
			["Kick"] = 1766,
		},
		spellById = {
			[6770] = "Sap",
			[2094] = "Blind",
			[1766] = "Kick",
		},
	})
	c.ns.SPELLS.SAP = "Sap"
	c.ns.SPELLS.BLIND = "Blind"
	c.ns.SPELLS.KICK = "Kick"

	local rogueWheel = {}
	c.ns.PulseWheel.Attach(rogueWheel, {
		addonTitle = "RoguePulse",
		framePrefix = "RoguePulseCCWheel",
		bindingHeader = "ROGUEPULSE",
		bindingLabel = "Open Rogue CC Wheel",
		slashPrefix = "/rogue wheel",
		dbKeys = {
			enabled = "rogueWheelEnabled",
			mode = "rogueWheelMode",
			clearFocus = "rogueWheelClearFocus",
			scale = "rogueWheelScale",
		},
		hostileSpells = {
			{
				dbKey = "rogueWheelSap",
				spellKey = "SAP",
				onlyTypes = { c.ns.PulseWheel.CREATURE_TYPES.HUMANOID },
				allowPlayers = true,
				reason = "Humanoid only",
				label = "Sap",
			},
			{ dbKey = "rogueWheelBlind", spellKey = "BLIND", label = "Blind" },
			{ dbKey = "rogueWheelKick", spellKey = "KICK", label = "Kick" },
		},
		friendlySpells = {},
	})

	rogueWheel:BuildWheels()
	AssertEq(rogueWheel.built, true, "Rogue wheel builds via shared PulseWheel.Attach")
	AssertEq(rogueWheel.friendlyWheel, nil, "Hostile-only class omits friendly wheel frame")
	AssertEq(rogueWheel.controller:GetAttribute("hasHostileSlots"), true, "Rogue wheel has hostile slots")
	AssertEq(rogueWheel.controller:GetAttribute("hasFriendlySlots"), false, "Rogue wheel has no friendly slots")
	AssertEq(rogueWheel.hostileWheel.slots[1].spell, "Sap", "First slot is Sap")
	AssertEq(rogueWheel.hostileWheel.slots[1].button:GetAttribute("macrotext1"),
		"/cast [@focus,harm,nodead] Sap\n/clearfocus",
		"Rogue Sap macro targets @focus and clears focus")

	-- Check creature type restriction for Sap (Humanoid + Player allowed, Beast/Undead dimmed)
	local curType, curTypeID, curIsPlayer = "Beast", 1, false
	c.env.UnitIsPlayer = function(u)
		if u == "focus" then return curIsPlayer end
		return u == "player"
	end
	c.env.UnitCreatureType = function(u)
		if u == "focus" then return curType, curTypeID end
		return "Humanoid", 7
	end
	c.env.C_Spell.IsSpellInRange = function() return true end

	rogueWheel:UpdateWheelVisuals(rogueWheel.hostileWheel)
	AssertEq(rogueWheel.hostileWheel.slots[1].incompatibleReason, "Humanoid only", "Sap dimmed on Beast")
	AssertEq(rogueWheel.hostileWheel.slots[2].incompatibleReason, nil, "Blind compatible on Beast")

	curType, curTypeID, curIsPlayer = "Humanoid", 7, false
	rogueWheel:UpdateWheelVisuals(rogueWheel.hostileWheel)
	AssertEq(rogueWheel.hostileWheel.slots[1].incompatibleReason, nil, "Sap enabled on Humanoid")

	curType, curTypeID, curIsPlayer = "Undead", 6, true
	rogueWheel:UpdateWheelVisuals(rogueWheel.hostileWheel)
	AssertEq(rogueWheel.hostileWheel.slots[1].incompatibleReason, nil, "Sap enabled on enemy Player")

	-- Does not leak into RetPulse CCWheel DB or frames
	local retWheel = c.ns:GetModule("CCWheel")
	Assert(retWheel.trigger ~= rogueWheel.trigger, "Rogue wheel uses its own trigger button")
	rogueWheel:HandleSlash("off")
	AssertEq(c.ns.db.rogueWheelEnabled, false, "Rogue slash updates rogueWheelEnabled")
	AssertEq(c.ns.db.ccWheelEnabled, true, "RetPulse ccWheelEnabled remains untouched")
end)

Test("115. PulseWheel: OOR blocking out of combat, autoClose=false keep-open mode, and OOC cast-success auto-close", function()
	local clearFocusCalls = 0
	local inRange = false
	local c = CreateEnv({
		knownSpells = {
			["Hammer of Justice"] = 853,
			["Judgement"] = 20271,
		},
	})
	c.env.ClearFocus = function()
		clearFocusCalls = clearFocusCalls + 1
	end
	c.env.C_Spell.IsSpellInRange = function(spell)
		if spell == "Hammer of Justice" then return inRange end
		return true
	end

	local wheel = c.ns:GetModule("CCWheel")
	local hw = wheel.hostileWheel
	local hojBtn = hw.slots[1].button

	-- 1. Default autoClose=true sets wheel attribute & includes /clearfocus in petal macro
	AssertEq(c.ns.db.ccWheelAutoClose, true, "ccWheelAutoClose defaults to true")
	AssertEq(hw:GetAttribute("autoClose"), true, "Hostile wheel autoClose attribute is true")
	AssertEq(hojBtn:GetAttribute("macrotext1"),
		"/cast [@focus,harm,nodead] Hammer of Justice\n/clearfocus",
		"Petal macro includes /clearfocus when autoClose=true")

	-- 2. OOC OOR sets oocBlocked=true; moving into range clears oocBlocked=false
	hw:Show()
	hw:GetScript("OnShow")(hw)
	AssertEq(hojBtn:GetAttribute("oocBlocked"), true, "OOC OOR sets oocBlocked=true")

	inRange = true
	wheel:UpdateWheelVisuals(hw)
	AssertEq(hojBtn:GetAttribute("oocBlocked"), false, "Moving in range clears oocBlocked=false")

	-- In combat, UpdateSlotVisual must never mutate oocBlocked
	inRange = false
	c.SetCombat(true)
	wheel:UpdateWheelVisuals(hw)
	AssertEq(hojBtn:GetAttribute("oocBlocked"), false, "Combat UpdateSlotVisual never mutates oocBlocked")
	c.SetCombat(false)

	-- 3. /rp wheel autoclose toggles to keep-open mode
	c.ns:HandleSlash("wheel autoclose")
	AssertEq(c.ns.db.ccWheelAutoClose, false, "/rp wheel autoclose toggles ccWheelAutoClose to false")
	AssertEq(hw:GetAttribute("autoClose"), false, "Hostile wheel autoClose attribute updates to false")
	AssertEq(hojBtn:GetAttribute("macrotext1"),
		"/cast [@focus,harm,nodead] Hammer of Justice",
		"Keep-open mode omits /clearfocus from left-click petal macro")
	AssertEq(hojBtn:GetAttribute("macrotext2"), "/clearfocus",
		"Right-click still clears focus in keep-open mode")
	AssertEq(hw.centerBtn:GetAttribute("macrotext1"), "/clearfocus",
		"Center cancel still clears focus in keep-open mode")
	AssertEq(wheel.trigger:GetAttribute("macrotext-clear"), "/clearfocus",
		"Trigger close still clears focus in keep-open mode")

	-- 4. OOC cast success in keep-open mode auto-closes the wheel and clears focus
	hw:Show()
	AssertEq(hw:IsShown(), true, "Wheel is open before OOC cast")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 20271)
	AssertEq(hw:IsShown(), false, "OOC UNIT_SPELLCAST_SUCCEEDED for wheel spell closes wheel")
	AssertEq(clearFocusCalls, 1, "OOC UNIT_SPELLCAST_SUCCEEDED calls ClearFocus")
end)

Test("116. SetupWizard: Paladin gating, first-run per-char auto-open, combat & cinematic pause/resume", function()
	-- Non-Paladin skips wizard
	local wCtrl = CreateEnv({ playerClass = "WARRIOR" })
	local wWiz = wCtrl.ns:GetModule("SetupWizard")
	wCtrl.Advance(2.5)
	AssertEq(wWiz.frame, nil, "Non-Paladin never builds or opens SetupWizard")

	-- Unseen Paladin character auto-opens after 2s delay
	local c = CreateEnv()
	local wiz = c.ns:GetModule("SetupWizard")
	AssertEq(wiz:IsSeen(), false, "New character starts unseen")
	AssertEq(wiz.frame, nil, "Wizard waits for 2s delay before building/opening")
	c.Advance(2.1)
	Assert(wiz.frame ~= nil and wiz.frame:IsShown(), "Wizard auto-opens after 2s login delay")
	AssertEq(wiz:IsSeen(), false, "Auto-open does not mark seen until finished/closed")

	-- Combat hides without marking seen, and resumes on PLAYER_REGEN_ENABLED
	wiz:GoToPage(2)
	c.SetCombat(true)
	AssertEq(wiz.frame:IsShown(), false, "Wizard hides when entering combat")
	AssertEq(wiz:IsSeen(), false, "Combat pause must not mark character seen")
	c.SetCombat(false)
	AssertEq(wiz.frame:IsShown(), true, "Wizard resumes after combat ends")
	AssertEq(wiz.currentPage, 2, "Wizard resumes on the same page (2)")

	-- Cinematic hides without marking seen, and resumes on CINEMATIC_STOP
	c.Fire("CINEMATIC_START")
	AssertEq(wiz.frame:IsShown(), false, "Wizard hides during cinematic")
	AssertEq(wiz:IsSeen(), false, "Cinematic pause must not mark character seen")
	c.Fire("CINEMATIC_STOP")
	AssertEq(wiz.frame:IsShown(), true, "Wizard resumes after cinematic ends")
	AssertEq(wiz.currentPage, 2, "Wizard resumes on page 2 after cinematic")

	-- Closing marks this character seen; next session does not auto-open
	wiz:Close(true)
	AssertEq(wiz:IsSeen(), true, "Close(true) marks character as seen")
	local savedDB = c.ns.db
	local c2 = CreateEnv({ savedDB = savedDB })
	local wiz2 = c2.ns:GetModule("SetupWizard")
	AssertEq(wiz2:IsSeen(), true, "Reloaded character stays marked seen")
	c2.Advance(3.0)
	AssertEq(wiz2.frame, nil, "Seen character never auto-opens wizard again")
end)

Test("117. SetupWizard: navigation, /rp setup reopen, live settings writes & Step 4 summary", function()
	local c = CreateEnv({
		savedDB = {
			wizardSeenByChar = { ["Testpal-Forever"] = 1 },
		},
		bindings = {
			["CLICK RetPulseCCWheelTrigger:LeftButton"] = "BUTTON3",
		},
	})
	local wiz = c.ns:GetModule("SetupWizard")
	AssertEq(wiz.frame, nil, "Already-seen character starts closed")

	c.ns:HandleSlash("setup")
	Assert(wiz.frame ~= nil and wiz.frame:IsShown(), "/rp setup opens wizard manually")
	AssertEq(wiz.currentPage, 1, "Starts on Step 1")
	AssertEq(wiz.stepLabel:GetText(), "Step 1 of 4", "Footer displays Step 1 of 4")
	AssertEq(wiz.nextBtn.label:GetText(), "Next", "Step 1 shows Next button")

	-- Step 1: pick Nameplate Mode & Always visibility & Unlock HUD
	local p1 = wiz.pageFrames[1]
	local p1Children = p1._children
	-- Card order: [1]=Classic, [2]=Nameplate, [3]=In combat, [4]=On target, [5]=Always, [6]=Placement row
	p1Children[2]:GetScript("OnClick")(p1Children[2])
	p1Children[5]:GetScript("OnClick")(p1Children[5])
	AssertEq(c.ns.db.nameplateMode, true, "Step 1 Nameplate card sets nameplateMode=true")
	AssertEq(c.ns.db.visibility, "always", "Step 1 Always card sets visibility='always'")
	AssertEq(c.ns.db.combatOnly, false, "Step 1 syncs legacy combatOnly field")

	-- Step 2: Wheel Mode Target + Auto-close OFF
	wiz.nextBtn:GetScript("OnClick")(wiz.nextBtn)
	AssertEq(wiz.currentPage, 2, "Next advances to Step 2")
	local p2 = wiz.pageFrames[2]
	-- p2Children: [1]=keybind box, [2]=Focus card, [3]=Target card, [4]=Auto-close toggle
	p2._children[3]:GetScript("OnClick")(p2._children[3])
	p2._children[4]:GetScript("OnClick")(p2._children[4])
	AssertEq(c.ns.db.ccWheelMode, "target", "Step 2 Target card sets ccWheelMode='target'")
	AssertEq(c.ns.db.ccWheelAutoClose, false, "Step 2 toggle sets ccWheelAutoClose=false")

	-- Step 3: Leveling build + toggle PvP off
	wiz:NextPage()
	AssertEq(wiz.currentPage, 3, "Next advances to Step 3")
	local p3 = wiz.pageFrames[3]
	-- p3Children: [1]=DPS card, [2]=Leveling card, [3]=PvP toggle, [4]=Auto-AoE toggle, [5]=Reminders toggle
	p3._children[2]:GetScript("OnClick")(p3._children[2])
	p3._children[3]:GetScript("OnClick")(p3._children[3])
	AssertEq(c.ns.db.talentBuild, "leveling", "Step 3 Leveling card sets talentBuild='leveling'")
	AssertEq(c.ns.db.pvpEnabled, false, "Step 3 PvP toggle sets pvpEnabled=false")

	-- Back & Next to Step 4 summary
	wiz.backBtn:GetScript("OnClick")(wiz.backBtn)
	AssertEq(wiz.currentPage, 2, "Back returns to Step 2")
	wiz:GoToPage(4)
	AssertEq(wiz.stepLabel:GetText(), "Step 4 of 4", "Footer displays Step 4 of 4")
	AssertEq(wiz.nextBtn.label:GetText(), "Finish", "Last page shows Finish button")

	local sumRows = wiz.pageFrames[4]._children[1]._children
	AssertEq(sumRows[1].vFs:GetText(), "Nameplate Mode", "Summary reflects Nameplate Mode")
	AssertEq(sumRows[2].vFs:GetText(), "Always", "Summary reflects Always visibility")
	AssertEq(sumRows[3].vFs:GetText(), "BUTTON3", "Summary reflects bound CC Wheel key")
	AssertEq(sumRows[4].vFs:GetText(), "Target", "Summary reflects Target wheel mode")
	AssertEq(sumRows[5].vFs:GetText(), "Retribution (Leveling)", "Summary reflects Leveling build")
	AssertEq(sumRows[6].vFs:GetText(), "Disabled", "Summary reflects PvP Disabled")

	-- Finish closes wizard
	wiz.nextBtn:GetScript("OnClick")(wiz.nextBtn)
	AssertEq(wiz.frame:IsShown(), false, "Finish closes wizard")
end)

Test("118. SetupWizard: interactive keybind capture (mouse, modifier combo, ESC cancel, clear)", function()
	local altDown = false
	local c = CreateEnv()
	c.env.IsAltKeyDown = function() return altDown end
	local wiz = c.ns:GetModule("SetupWizard")
	wiz:Open(true, 2)

	local slot = wiz.pageFrames[2]._keybindSlot
	Assert(slot ~= nil, "Step 2 exposes keybind capture slot")
	local capBtn = slot.captureBtn
	local clearBtn = slot.clearBtn

	-- Start capture -> ignore bare LSHIFT -> bind MiddleButton -> BUTTON3
	capBtn:GetScript("OnClick")(capBtn)
	AssertEq(wiz.capturingSlot, slot, "Click enters keybind capture mode")
	AssertEq(capBtn._keyboard, true, "Capture enables keyboard listening")

	capBtn:GetScript("OnKeyDown")(capBtn, "LSHIFT")
	AssertEq(wiz.capturingSlot, slot, "Bare modifier key stays in capture mode")

	capBtn:GetScript("OnMouseDown")(capBtn, "MiddleButton")
	AssertEq(wiz.capturingSlot, nil, "MiddleButton finishes capture")
	AssertEq(c.ns:GetModule("CCWheel"):GetBoundKeyLabel(), "BUTTON3", "MiddleButton bound as BUTTON3")

	-- Bind ALT+Q
	capBtn:GetScript("OnClick")(capBtn)
	altDown = true
	capBtn:GetScript("OnKeyDown")(capBtn, "q")
	altDown = false
	AssertEq(c.ns:GetModule("CCWheel"):GetBoundKeyLabel(), "ALT-Q", "ALT+q bound as ALT-Q")

	-- ESC cancels capture without overwriting ALT-Q
	capBtn:GetScript("OnClick")(capBtn)
	AssertEq(wiz.capturingSlot, slot, "Re-entered capture mode")
	capBtn:GetScript("OnKeyDown")(capBtn, "ESCAPE")
	AssertEq(wiz.capturingSlot, nil, "ESCAPE exits capture mode")
	AssertEq(c.ns:GetModule("CCWheel"):GetBoundKeyLabel(), "ALT-Q", "ESCAPE preserves existing ALT-Q binding")

	-- Clear button removes binding
	clearBtn:GetScript("OnClick")(clearBtn)
	AssertEq(c.ns:GetModule("CCWheel"):GetBoundKeyLabel(), nil, "Clear button removes binding")
end)

Test("119. CCWheel: forwards bound mouse keybind onto Party, CompactParty, CompactRaid, ClickCastFrames, and dynamic frames", function()
	local c = CreateEnv({
		withClickFrames = true,
		bindings = { ["CLICK RetPulseCCWheelTrigger:LeftButton"] = "BUTTON3" },
	})
	local cw = c.ns:GetModule("CCWheel")
	Assert(cw ~= nil and cw.built, "CCWheel built on login")

	-- Trigger supports any forwarded mouse button via wildcard type/macrotext
	AssertEq(cw.trigger:GetAttribute("type"), "macro", "Trigger sets wildcard type=macro")
	AssertEq(cw.trigger:GetAttribute("macrotext"), cw:BuildTriggerMacro(), "Trigger sets wildcard macrotext")

	local checkFrames = {
		c.env.PlayerFrame,
		c.env.TargetFrame,
		c.env.PartyFrame.MemberFrame1,
		c.env.PartyFrame.MemberFrame4,
		c.env.CompactPartyFrameMember1,
		c.env.CompactPartyFrameMember2,
		c.env.CompactRaidFrame1,
		c.env.CustomClickFrame,
	}
	for _, f in ipairs(checkFrames) do
		AssertEq(f:GetAttribute("type3"), "click", "Applies type3='click' on " .. f:GetName())
		AssertEq(f:GetAttribute("clickbutton3"), cw.trigger, "Applies clickbutton3=trigger on " .. f:GetName())
		AssertEq(f:GetAttribute("*type1"), "target", "Preserves normal left-click targeting on " .. f:GetName())
	end

	AssertEq(c.env.NamePlate1:GetAttribute("type3"), nil, "Does not touch NamePlate frames")
	AssertEq(c.env.ForbiddenUnitFrame:GetAttribute("type3"), nil, "Does not touch forbidden frames")

	-- Pre-existing third-party click binding on a frame is never clobbered
	local busy = c.MakeFrame("Button")
	busy.unit = "party3"
	function busy:GetName() return "BusyRaidFrame" end
	busy:SetAttribute("type3", "spell")
	busy:SetAttribute("spell3", "Flash of Light")
	cw:RegisterUnitFrame(busy)
	AssertEq(busy:GetAttribute("type3"), "spell", "Does not overwrite existing third-party type3 attribute")
	AssertEq(busy:GetAttribute("clickbutton3"), nil, "Does not set clickbutton3 over existing type3")

	-- Rebinding to ALT-BUTTON1 clears type3 and applies alt-type1 while keeping unmodified *type1
	c.ns:HandleSlash("wheel bind ALT-BUTTON1")
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("type3"), nil, "Old type3 cleared on rebind")
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("clickbutton3"), nil, "Old clickbutton3 cleared on rebind")
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("alt-type1"), "click", "alt-type1 applied after rebind")
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("alt-clickbutton1"), cw.trigger, "alt-clickbutton1 points to trigger")
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("*type1"), "target", "Unmodified left-click target still intact")

	-- Combat deferral: disabling in combat defers clearing until PLAYER_REGEN_ENABLED
	c.SetCombat(true)
	c.ns.db.ccWheelEnabled = false
	cw:RefreshConfig()
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("alt-type1"), "click", "Does not mutate unit frames during combat")
	c.SetCombat(false)
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("alt-type1"), nil, "Clears unit-frame binding after leaving combat")
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("alt-clickbutton1"), nil, "Clears clickbutton after leaving combat")

	-- Re-enable and verify dynamic CompactUnitFrame_SetUpFrame hook + slash unbind
	c.ns.db.ccWheelEnabled = true
	cw:RefreshConfig()
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("alt-type1"), "click", "Re-enables unit-frame binding")

	local lateFrame = c.MakeFrame("Button")
	lateFrame.unit = "raid25"
	function lateFrame:GetName() return "CompactRaidFrame25" end
	c.env.CompactUnitFrame_SetUpFrame(lateFrame)
	AssertEq(lateFrame:GetAttribute("alt-type1"), "click", "CompactUnitFrame_SetUpFrame hook binds late raid frame")
	AssertEq(lateFrame:GetAttribute("alt-clickbutton1"), cw.trigger, "Late raid frame clickbutton points to trigger")

	c.ns:HandleSlash("wheel unbind")
	AssertEq(c.env.PartyFrame.MemberFrame1:GetAttribute("alt-type1"), nil, "Unbind clears party frame attribute")
	AssertEq(lateFrame:GetAttribute("alt-type1"), nil, "Unbind clears late raid frame attribute")
end)

Test("120. WeaponEngine: 1-line weapon tooltip seal hint for Paladin melee weapons, brackets, UW twists, non-melee filtering, toggle, and secret safety", function()
	local items = {
		[1001] = { classID = 2, subClassID = 8, equipLoc = "INVTYPE_2HWEAPON" },      -- Wolfsbane (2H Sword)
		[9449] = { classID = 2, subClassID = 5, equipLoc = "INVTYPE_2HWEAPON" },      -- Manual Crowd Pummeler (2H Mace)
		[1002] = { classID = 2, subClassID = 1, equipLoc = "INVTYPE_2HWEAPON" },      -- Medium 2H Axe
		[1003] = { classID = 2, subClassID = 15, equipLoc = "INVTYPE_WEAPON" },       -- Dagger
		[1004] = { classID = 2, subClassID = 10, equipLoc = "INVTYPE_2HWEAPON" },     -- Staff
		[1005] = { classID = 2, subClassID = 2, equipLoc = "INVTYPE_RANGED" },        -- Bow
		[1006] = { classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPONOFFHAND" }, -- Off-hand 1H Sword
		[1007] = { classID = 4, subClassID = 4, equipLoc = "INVTYPE_CHEST" },         -- Plate Armor
	}

	local function MakeEnvWithItems(extraOpts)
		local o = {
			withTooltip = true,
			itemsById = items,
			knownSpells = {
				["Judgement"] = 20271,
				["Holy Strike"] = 678,
				["Seal of Righteousness"] = 20288,
				["Seal of Command"] = 20375,
				["Seal of Fury"] = 1311656,
			},
		}
		if extraOpts then
			for k, v in pairs(extraOpts) do o[k] = v end
		end
		return CreateEnv(o)
	end

	local c = MakeEnvWithItems()
	local engine = c.ns:GetModule("WeaponEngine")
	local itemPost = c.env._tooltipPostCalls[c.env.Enum.TooltipDataType.Item]
	Assert(itemPost and #itemPost >= 1, "TooltipDataProcessor.AddTooltipPostCall(Item) must be registered")

	local function FireItemTooltip(itemId, speedText)
		c.env.GameTooltip:ClearDoubleLines()
		local data = {
			id = itemId,
			lines = {
				{ leftText = "69 - 105 Damage", rightText = speedText },
			},
		}
		for _, fn in ipairs(itemPost) do
			fn(c.env.GameTooltip, data)
		end
		return c.env.GameTooltip._doubleLines
	end

	-- 1. Without Unsealed Wrath (leveling with Seal of Command)
	local lines = FireItemTooltip(1001, "Speed 3.40")
	AssertEq(#lines, 1, "Wolfsbane adds 1 line")
	AssertEq(lines[1].left, "RetPulse", "Left label is RetPulse")
	AssertEq(lines[1].right, "Slow (3.40) - Seal of Command", "Wolfsbane without UW suggests Seal of Command")

	lines = FireItemTooltip(9449, "Speed 2.00")
	AssertEq(#lines, 1, "MCP adds 1 line")
	AssertEq(lines[1].right, "Fast (2.00) - Seal of Righteousness", "MCP without UW suggests Seal of Righteousness")

	lines = FireItemTooltip(1002, "Speed 2.90")
	AssertEq(#lines, 1, "Medium 2H Axe adds 1 line")
	AssertEq(lines[1].right, "Medium (2.90) - Seal of Command", "Medium 2H without UW suggests Seal of Command")

	-- 2. Icy Veins 2-bracket mode shifts 2.90 into Fast
	c.ns.db.bracketMode = "icy"
	lines = FireItemTooltip(1002, "Speed 2.90")
	AssertEq(#lines, 1, "Medium 2H Axe in icy mode adds 1 line")
	AssertEq(lines[1].right, "Fast (2.90) - Seal of Righteousness", "2.90 in icy mode becomes Fast -> Seal of Righteousness")
	c.ns.db.bracketMode = "video"

	-- 3. With Unsealed Wrath enabled
	c.ns.db.forceUnsealedWrath = true
	engine:RefreshTalents()

	lines = FireItemTooltip(1001, "Speed 3.40")
	AssertEq(lines[1].right, "Slow (3.40) - 3x Command -> 1x Righteousness", "Wolfsbane with UW shows 3x Command -> 1x Righteousness")

	lines = FireItemTooltip(9449, "Speed 2.00")
	AssertEq(lines[1].right, "Fast (2.00) - 3x Righteousness -> 1x Fury", "MCP with UW shows 3x Righteousness -> 1x Fury")

	lines = FireItemTooltip(1002, "Speed 2.90")
	AssertEq(lines[1].right, "Medium (2.90) - 2x Righteousness -> 1x Command", "Medium 2H with UW shows 2x Righteousness -> 1x Command")

	-- 4. Non-Paladin weapons, off-hand, and armor add 0 lines
	AssertEq(#FireItemTooltip(1003, "Speed 1.60"), 0, "Dagger ignored")
	AssertEq(#FireItemTooltip(1004, "Speed 3.10"), 0, "Staff ignored")
	AssertEq(#FireItemTooltip(1005, "Speed 2.80"), 0, "Bow ignored")
	AssertEq(#FireItemTooltip(1006, "Speed 1.80"), 0, "Off-hand sword ignored")
	AssertEq(#FireItemTooltip(1007, "Speed 3.00"), 0, "Armor ignored")

	-- 5. Toggles off suppress hint
	c.ns.db.weaponTooltipHint = false
	AssertEq(#FireItemTooltip(1001, "Speed 3.40"), 0, "weaponTooltipHint=false suppresses hint")
	c.ns.db.weaponTooltipHint = true

	c.ns.db.enabled = false
	AssertEq(#FireItemTooltip(1001, "Speed 3.40"), 0, "enabled=false suppresses hint")
	c.ns.db.enabled = true

	-- 6. Secret data.id and secret rightText never throw and add 0 lines
	c.env.GameTooltip:ClearDoubleLines()
	for _, fn in ipairs(itemPost) do
		fn(c.env.GameTooltip, { id = c.MakeSecret(1001), lines = { { rightText = "Speed 3.40" } } })
	end
	AssertEq(#c.env.GameTooltip._doubleLines, 0, "Secret data.id safely ignored")

	c.env.GameTooltip:ClearDoubleLines()
	for _, fn in ipairs(itemPost) do
		fn(c.env.GameTooltip, { id = 1001, lines = { { rightText = c.MakeSecret("Speed 3.40") } } })
	end
	AssertEq(#c.env.GameTooltip._doubleLines, 0, "Secret rightText safely ignored")

	-- 7. Non-Paladin character never registers item tooltip hook
	local warriorEnv = MakeEnvWithItems({ playerClass = "WARRIOR" })
	local wItemPost = warriorEnv.env._tooltipPostCalls[warriorEnv.env.Enum.TooltipDataType.Item]
	AssertEq(wItemPost, nil, "Non-Paladin does not register Item tooltip post-call")
end)

Test("121. UI: Nameplate seal expiration bar drains 30s -> 0s, shifts color at <=5s / <=3s, shows SEAL tag, re-anchors without swing bar, and respects nameplateBars", function()
	local plate = { IsForbidden = function() return false end, IsVisible = function() return true end, SetPoint = function() end }
	local c = CreateEnv({
		inCombat = true,
		knownSpells = { ["Judgement"] = 20271, ["Holy Strike"] = 678, ["Seal of Righteousness"] = 20288 },
		usableSpells = { ["Judgement"] = true, ["Holy Strike"] = true, ["Seal of Righteousness"] = true },
	})
	c.env.C_NamePlate.GetNamePlateForUnit = function() return plate end
	c.ns.db.nameplateMode = true
	c.ns.db.nameplateBars = true

	local ui = c.ns:GetModule("UI")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s1", 20288)
	ui:Refresh()

	Assert(ui.npSealBar ~= nil, "Nameplate seal bar must exist")
	AssertEq(ui.npSealBar:IsShown(), true, "Nameplate seal bar shows when seal is active")
	Assert(math.abs((ui.npSealBar._val or 0) - 1.0) < 0.02, "Initial seal bar fill is ~1.0")
	AssertEq(ui.npSealBar._sbColor[1], 0.40, "Healthy seal bar uses holy sky-blue color")
	AssertEq(ui.npSwingBar:IsShown(), false, "Swing bar hidden before first swing")
	local _, anchorNoSwing = ui.npSealBar:GetPoint(1)
	AssertEq(anchorNoSwing, ui.npMain, "Without swing bar, seal bar anchors directly under npMain")

	-- Trigger swing so npSwingBar appears and npSealBar re-anchors under it
	c.Fire("PLAYER_SWING", 3.0, 0)
	c.Advance(1.5)
	ui:Refresh()
	AssertEq(ui.npSwingBar:IsShown(), true, "Swing bar shows after PLAYER_SWING")
	local _, anchorWithSwing = ui.npSealBar:GetPoint(1)
	AssertEq(anchorWithSwing, ui.npSwingBar, "With swing bar visible, seal bar anchors under npSwingBar")

	-- Advance to 4.5s remaining (25.5s total elapsed since seal cast)
	c.Advance(24.0)
	ui:Refresh()
	Assert(math.abs((ui.npSealBar._val or 0) - 0.15) < 0.02, "Seal bar drains to 0.15 at 4.5s remaining")
	AssertEq(ui.npSealBar._sbColor[1], c.ns.UITheme.WARN[1], "At <=5s remaining, seal bar shifts to amber WARN color")
	AssertEq(ui.npSealBar._sbColor[2], c.ns.UITheme.WARN[2], "At <=5s remaining, seal bar green channel matches WARN")
	AssertEq(ui.npFaceTag:IsShown(), false, "SEAL tag does not show above 3s remaining")

	-- Advance to 2.0s remaining (28.0s total elapsed)
	c.Advance(2.5)
	ui:Refresh()
	AssertEq(ui.npSealBar._sbColor[1], 1.0, "At <=3s remaining, seal bar shifts to urgent red-orange")
	AssertEq(ui.npSealBar._sbColor[2], 0.30, "At <=3s remaining, seal bar green channel is 0.30")
	AssertEq(ui.npFaceTag:IsShown(), true, "SEAL tag shows at <=3s remaining")
	AssertEq(ui.npFaceTag:GetText(), "SEAL 2.0s", "SEAL tag shows remaining time")

	-- Higher-priority alert (FACE!) overrides SEAL tag
	c.Fire("UI_ERROR_MESSAGE", 1, "You are facing the wrong way!")
	ui:Refresh()
	AssertEq(ui.npFaceTag:GetText(), "FACE!", "FACE! alert takes priority over SEAL tag")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s2", 678) -- clear facing alert

	-- Advance past 30s expiration -> bar hides
	c.Advance(2.5)
	ui:Refresh()
	AssertEq(ui.npSealBar:IsShown(), false, "Seal bar hides once seal expires")

	-- Recast seal, then disable nameplateBars -> bar hides
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "s3", 20288)
	ui:Refresh()
	AssertEq(ui.npSealBar:IsShown(), true, "Seal bar shows again after recast")
	c.ns.db.nameplateBars = false
	ui:Refresh()
	AssertEq(ui.npSealBar:IsShown(), false, "Disabling nameplateBars hides nameplate seal bar")
end)

Test("122. Righteous Fury warning does not block missing buffs, aura, group blessings, or pre-combat rotation", function()
	local role = "DAMAGER"
	local targetExists = false
	local targetHostile = false
	local playerAuras = {
		{ name = "Righteous Fury", spellId = 25780, sourceUnit = "player", expirationTime = 4000 },
	}
	local partyAuras = {
		party1 = {},
	}
	local currentPlate = nil

	local c = CreateEnv({
		inCombat = false,
		targetExists = false,
		targetHostile = false,
		knownSpells = {
			["Blessing of Kings"] = 20217,
			["Blessing of Might"] = 19740,
			["Blessing of Wisdom"] = 19742,
			["Retribution Aura"] = 7294,
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Blessing of Kings"] = true,
			["Blessing of Might"] = true,
			["Blessing of Wisdom"] = true,
			["Retribution Aura"] = true,
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return false end
	c.env.GetNumGroupMembers = function() return 2 end
	c.env.UnitGroupRolesAssigned = function() return role end
	c.env.UnitExists = function(u)
		if u == "target" then return targetExists end
		return partyAuras[u] ~= nil
	end
	c.env.UnitCanAttack = function(_, u)
		if u == "target" then return targetHostile end
		return false
	end
	c.env.UnitIsFriend = function(_, u)
		if u == "target" then return not targetHostile end
		return true
	end
	c.env.UnitIsConnected = function() return true end
	c.env.UnitIsDeadOrGhost = function() return false end
	c.env.UnitIsUnit = function(a, b) return a == b end
	c.env.UnitClass = function(u)
		if u == "party1" then return "WARRIOR", "WARRIOR" end
		return "PALADIN", "PALADIN"
	end
	c.env.UnitName = function(u)
		if u == "party1" then return "Grom" end
		return "Paladin"
	end
	c.env.UnitPowerType = function(u)
		if u == "party1" then return 1 end
		return 0
	end
	c.env.C_Spell.IsSpellInRange = function(_, u)
		if u == "party1" then return true end
		return true
	end
	c.env.C_UnitAuras.GetAuraDataByIndex = function(u, idx)
		if u == "player" then return playerAuras[idx] end
		return partyAuras[u] and partyAuras[u][idx] or nil
	end
	c.env.C_NamePlate.GetNamePlateForUnit = function(unit)
		if unit == "target" then return currentPlate end
		return nil
	end

	local tracker = c.ns:GetModule("CombatTracker")
	local ui = c.ns:GetModule("UI")
	local attrs = {}
	ui.clickBtn.SetAttribute = function(_, k, v) attrs[k] = v end
	ui.clickSpell = nil
	ui.clickUnit = nil

	-- 1. Missing self Blessing surfaces ahead of RF, arms click-to-cast, and shows non-blocking RF badge
	tracker:RefreshSeal()
	ui:Refresh()
	AssertEq(ui.status:GetText(), "BUFF MISSING", "Missing self Blessing must surface even when Righteous Fury is on")
	AssertEq(ui.clickSpell, "Blessing of Kings", "Click-to-cast must track missing Blessing of Kings")
	AssertEq(ui.clickUnit, "player", "Click-to-cast must track player for self Blessing")
	AssertEq(attrs.spell, "Blessing of Kings", "Click-to-cast must arm missing Blessing of Kings")
	AssertEq(attrs.unit, "player", "Click-to-cast must target player for self Blessing")
	AssertEq(ui.threatBadge:IsShown(), true, "Non-blocking RF ON! badge must show while Blessing reminder is active")
	AssertEq(ui.threatBadgeText:GetText(), "RF ON!", "Threat badge must read RF ON!")

	-- 2. Self Blessing active -> missing Aura surfaces with RF ON! badge
	playerAuras[2] = { name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 }
	tracker:RefreshSeal()
	ui:Refresh()
	AssertEq(ui.status:GetText(), "AURA MISSING", "Missing Aura must surface even when Righteous Fury is on")
	AssertEq(attrs.spell, "Retribution Aura", "Click-to-cast must arm missing Retribution Aura")
	AssertEq(ui.threatBadge:IsShown(), true, "RF ON! badge stays shown while Aura reminder is active")

	-- 3. Aura active -> missing group Blessing surfaces with RF ON! badge
	playerAuras[3] = { name = "Retribution Aura", spellId = 7294, sourceUnit = "player", expirationTime = 0 }
	tracker:RefreshSeal()
	ui:Refresh()
	AssertEq(ui.status:GetText(), "BUFF: |cffc79c6eGrom|r", "Missing group Blessing must surface even when Righteous Fury is on")
	AssertEq(attrs.spell, "Blessing of Kings", "Click-to-cast must arm group Blessing of Kings")
	AssertEq(attrs.unit, "party1", "Click-to-cast must target party1")
	AssertEq(ui.threatBadge:IsShown(), true, "RF ON! badge stays shown while group Blessing reminder is active")

	-- 4. Party buffed + hostile target out of combat -> rotation spell surfaces, RF badge shown, nameplate mode works
	partyAuras.party1 = { { name = "Blessing of Kings", spellId = 20217, sourceUnit = "player", expirationTime = 4000 } }
	targetExists = true
	targetHostile = true
	tracker:RefreshSeal()
	ui:Refresh()
	AssertEq(ui.label:GetText(), "Seal of Righteousness", "Pre-combat rotation must surface on hostile target with RF on")
	AssertEq(ui.threatBadge:IsShown(), true, "RF ON! badge stays shown alongside pre-combat rotation")

	currentPlate = {
		IsForbidden = function() return false end,
		IsVisible = function() return true end,
		_points = {},
		SetPoint = function() end,
	}
	c.ns.db.nameplateMode = true
	ui:Refresh()
	AssertEq(ui.npFrame:IsShown(), true, "Nameplate mode must not be blocked by passive RF warning when targeting enemy")
	AssertEq(ui.npFaceTag:IsShown(), true, "Nameplate tag must display RF ON! when no higher-priority alert is active")
	AssertEq(ui.npFaceTag:GetText(), "RF ON!", "Nameplate tag text must be RF ON!")

	-- 5. Idle (no hostile target, all buffs active) -> main slot falls back to Righteous Fury and hides redundant badge
	c.ns.db.nameplateMode = false
	currentPlate = nil
	targetExists = false
	targetHostile = false
	ui:Refresh()
	AssertEq(ui.status:GetText(), "THREAT BUFF ON!", "Idle HUD with all buffs up falls back to THREAT BUFF ON!")
	AssertEq(attrs.spell, nil, "Click-to-cast disarms when THREAT BUFF ON! is in main slot")
	AssertEq(ui.threatBadge:IsShown(), false, "Redundant RF ON! badge hides when main slot already shows THREAT BUFF ON!")

	-- 6. Role becomes TANK or warnRighteousFury disabled -> RF badge stays hidden
	role = "TANK"
	targetExists = true
	targetHostile = true
	ui:Refresh()
	AssertEq(ui.threatBadge:IsShown(), false, "Assigned Tank must not see RF ON! badge")
	role = "DAMAGER"
	c.ns.db.warnRighteousFury = false
	ui:Refresh()
	AssertEq(ui.threatBadge:IsShown(), false, "Disabling warnRighteousFury must hide RF ON! badge")

	-- 7. Russian (ruRU) locale: localized Righteous Fury does not block localized Blessing
	local ruAuras = {
		{ name = "Праведное неистовство", spellId = 25780, sourceUnit = "player", expirationTime = 4000 },
	}
	local cRu = CreateEnv({
		locale = "ruRU",
		inCombat = false,
		targetExists = false,
		spellById = RU_SPELL_BY_ID,
		knownSpells = {
			["Благословение королей"] = 20217,
			["Аура воздаяния"] = 7294,
			["Печать праведности"] = 20288,
			["Правосудие"] = 20271,
			["Удар воина Света"] = 678,
		},
		usableSpells = {
			["Благословение королей"] = true,
			["Аура воздаяния"] = true,
			["Печать праведности"] = true,
			["Правосудие"] = true,
			["Удар воина Света"] = true,
		},
	})
	cRu.env.IsInGroup = function() return true end
	cRu.env.UnitGroupRolesAssigned = function() return "DAMAGER" end
	cRu.env.C_UnitAuras.GetAuraDataByIndex = function(u, idx)
		if u == "player" then return ruAuras[idx] end
		return nil
	end

	local ruTracker = cRu.ns:GetModule("CombatTracker")
	local ruUi = cRu.ns:GetModule("UI")
	ruTracker:RefreshSeal()
	ruUi:Refresh()
	AssertEq(ruUi.status:GetText(), "BUFF MISSING", "ruRU: Missing localized Blessing must surface with Righteous Fury active")
	AssertEq(ruUi.threatBadge:IsShown(), true, "ruRU: Non-blocking RF ON! badge must show alongside BUFF MISSING")

	ruAuras[2] = { name = "Благословение королей", spellId = 20217, sourceUnit = "player", expirationTime = 4000 }
	ruAuras[3] = { name = "Аура воздаяния", spellId = 7294, sourceUnit = "player", expirationTime = 0 }
	ruTracker:RefreshSeal()
	ruUi:Refresh()
	AssertEq(ruUi.status:GetText(), "THREAT BUFF ON!", "ruRU: Idle HUD with all buffs active falls back to THREAT BUFF ON!")
	AssertEq(ruUi.threatBadge:IsShown(), false, "ruRU: Redundant RF ON! badge hides when main slot shows THREAT BUFF ON!")
end)

Test("123. TalentAdvisor handles off-build Retribution filler points without recommending Benediction over Unsealed Wrath or overspending 31 Ret", function()
	local c = CreateEnv({})
	local talents = c.ns:GetModule("Talents")

	local baseRet = {
		["Deflection"] = 5,
		["Conviction"] = 3,
		["Sanctified Judgement"] = 3,
		["Improved Judgement"] = 2,
		["Pursuit of Justice"] = 2,
		["Seal of Command"] = 1,
		["Sacred Arbiter"] = 1,
		["Two-Handed Weapon Specialization"] = 3,
		["Vengeance"] = 3,
		["Repentance"] = 1,
	}

	local function copyRanks(extra)
		local r = {}
		for k, v in pairs(baseRet) do r[k] = v end
		for k, v in pairs(extra or {}) do r[k] = v end
		return r
	end

	-- 1. Level 40 (30 pts in Ret) with 1/3 Vindication instead of 1/5 Benediction filler -> recommends Unsealed Wrath, drops Benediction
	local plan40 = talents:ComputePlan(copyRanks({ ["Vindication"] = 1, ["Champion of the Light"] = 5 }), "leveling")
	AssertEq(plan40.nextTalent, "Unsealed Wrath", "At 30 Ret pts with off-build Vindication, level 40 must recommend Unsealed Wrath")
	AssertEq(plan40.targets["Benediction"], nil, "Replaced Benediction filler must be omitted from targets")

	-- 2. Level 41 / after picking Unsealed Wrath (31 pts in Ret, matching user screenshot) -> moves into Divine Strength (Holy)
	local ranks31 = copyRanks({ ["Vindication"] = 1, ["Champion of the Light"] = 5, ["Unsealed Wrath"] = 1 })
	local plan41 = talents:ComputePlan(ranks31, "leveling")
	AssertEq(plan41.nextTalent, "Divine Strength", "With 31 Ret pts + Unsealed Wrath, next talent must move to Divine Strength")
	AssertEq(plan41.targets["Benediction"], nil, "Benediction filler remains omitted at 31 Ret pts")

	-- Verify RefreshOverlay reflects no badge on Benediction and RP NEXT on Divine Strength
	local function makeTalentBtn(defID, ranksPurchased)
		local btn = c.MakeFrame("Button")
		btn.nodeInfo = { ranksPurchased = ranksPurchased, entryIDs = { defID } }
		return btn
	end
	local nodeMap = {}
	local defToRanks = {}
	local idx = 1
	for name, ids in pairs(talents.TALENT_IDS) do
		local r = ranks31[name] or 0
		nodeMap[idx] = makeTalentBtn(ids.defID, r)
		defToRanks[ids.defID] = ids.defID
		idx = idx + 1
	end
	local talentsFrame = c.MakeFrame("Frame")
	talentsFrame._shown = true
	talentsFrame.IsVisible = function() return true end
	talentsFrame.configurationInfo = { ID = 1 }
	talentsFrame.nodeIDToButton = nodeMap
	c.env.PlayerSpellsFrame = { TalentsFrame = talentsFrame }
	c.env.C_Traits = {
		GetEntryInfo = function(_, entryID) return { definitionID = entryID } end,
		GetDefinitionInfo = function(defID) return { spellID = nil } end,
	}
	-- Resolve via defID directly through nodeInfo/GetEntryInfo
	for _, b in pairs(nodeMap) do
		local did = b.nodeInfo.entryIDs[1]
		b.nodeInfo.ID = nil
		b.nodeInfo.entryIDs[1] = did
	end
	c.ns.db.talentBuild = "leveling"
	talents:RefreshOverlay()
	AssertEq(talents.activeOverlays["Benediction"], nil, "RefreshOverlay must not badge replaced Benediction filler")
	Assert(talents.activeOverlays["Divine Strength"] ~= nil, "RefreshOverlay must badge Divine Strength")
	AssertEq(talents.activeOverlays["Divine Strength"].badgeText:GetText(), "RP NEXT", "Divine Strength must show RP NEXT")

	-- 3. Level 35 (25 pts in Ret) with 1/3 Vindication -> recommends Champion of the Light
	local plan35 = talents:ComputePlan(copyRanks({ ["Vindication"] = 1 }), "leveling")
	AssertEq(plan35.nextTalent, "Champion of the Light", "At 25 Ret pts with Vindication, next must be Champion of the Light")

	-- 4. Level 34 (24 pts in Ret) with NO off-build Ret points -> still recommends Benediction filler
	local plan34 = talents:ComputePlan(copyRanks({}), "leveling")
	AssertEq(plan34.nextTalent, "Benediction", "At 24 Ret pts with no off-build points, next must still be Benediction")
	AssertEq(plan34.targets["Benediction"], 1, "Benediction filler stays in targets when no off-build point replaced it")

	-- 5. Switched preset without respec: dps preset with 5/5 Deflection, 0/5 Benediction, 1/3 Vindication, 5/5 Champion of the Light
	local planDps30 = talents:ComputePlan(copyRanks({ ["Vindication"] = 1, ["Champion of the Light"] = 5 }), "dps")
	AssertEq(planDps30.nextTalent, "Unsealed Wrath", "DPS preset with 30 Ret pts (5/5 Deflection + 1/3 Vindication) must recommend Unsealed Wrath")
	local planDps31 = talents:ComputePlan(ranks31, "dps")
	AssertEq(planDps31.nextTalent, "Divine Strength", "DPS preset with 31 Ret pts + Unsealed Wrath must advance to Divine Strength")

	-- 6. DPS preset with 1/2 Eye for an Eye and 0/5 Deflection at 30 Ret pts -> omits Deflection filler, recommends Unsealed Wrath
	local eyeRanks = copyRanks({ ["Deflection"] = 0, ["Benediction"] = 5, ["Eye for an Eye"] = 1, ["Champion of the Light"] = 5 })
	local planEye = talents:ComputePlan(eyeRanks, "dps")
	AssertEq(planEye.targets["Deflection"], nil, "DPS preset with Eye for an Eye must omit Deflection filler")
	AssertEq(planEye.nextTalent, "Unsealed Wrath", "DPS preset with Eye for an Eye at 30 Ret pts must recommend Unsealed Wrath")
end)

Test("124. Unsealed Wrath: killing blow keeps echo, real Echo of Command (1311703) syncs OOC, and group misses are filtered", function()
	local c = CreateEnv({
		playerLevel = 40,
		weaponSpeed = 3.3,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")

	-- 1. Killing blow: swing lands in melee, target dies 0.02s later (targetExists=false, swingInRange=false)
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 20375)
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.02)
	c.SetTargetExists(false)
	c.SetSwingInRange(false)
	c.Advance(0.30) -- > MISS_WINDOW (0.25s)
	AssertEq(tracker:GetEchoes(), 1, "Killing blow must still award 1 echo after target dies")

	-- 2. Group UNIT_COMBAT filtering:
	-- 2a. In a party, a teammate's MISS at +0.15s (> GROUP_MISS_WINDOW 0.08s) must NOT cancel our echo
	c.SetTargetExists(true)
	c.SetSwingInRange(true)
	c.env.IsInGroup = function() return true end
	c.Advance(3.2)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.15)
	c.Fire("UNIT_COMBAT", "target", "MISS")
	c.Advance(0.20)
	AssertEq(tracker:GetEchoes(), 2, "Teammate MISS at +0.15s in group must not cancel Paladin echo")

	-- 2b. Even a teammate MISS at +0.01s is overridden when UNIT_AURA player fires at +0.02s
	c.Advance(3.2)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.01)
	c.Fire("UNIT_COMBAT", "target", "PARRY")
	c.Advance(0.02)
	c.Fire("UNIT_AURA", "player")
	c.Advance(0.30)
	AssertEq(tracker:GetEchoes(), 3, "UNIT_AURA player within 0.12s confirms echo hit over teammate PARRY")

	-- 2c. A player's own spell cast UNIT_AURA within 0.04s must NOT falsely confirm a miss
	tracker.echoes = 1
	c.Advance(3.2)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.01)
	c.Fire("UNIT_COMBAT", "target", "MISS")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Fire("UNIT_AURA", "player")
	c.Advance(0.30)
	AssertEq(tracker:GetEchoes(), 1, "Own cast UNIT_AURA must not confirm a missed swing at +0.01s")

	-- 2d. Solo: real DODGE at +0.10s (<= MISS_WINDOW 0.25s) with no UNIT_AURA still cancels the echo
	c.env.IsInGroup = function() return false end
	c.Advance(3.2)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.10)
	c.Fire("UNIT_COMBAT", "target", "DODGE")
	c.Advance(0.25)
	AssertEq(tracker:GetEchoes(), 1, "Solo DODGE at +0.10s must cancel the echo")

	-- 3. Real Echo of Command (1311703) & dynamic Echo of Righteousness aura reading OOC
	local oocAuras = {
		{ name = "Seal of Command", spellId = 20918, expirationTime = c.env.GetTime() + 20, duration = 30, sourceUnit = "player" },
		{ name = "Echo of Command", spellId = 1311703, applications = 2, expirationTime = c.env.GetTime() + 12, duration = 15, sourceUnit = "player" },
	}
	c.env.C_UnitAuras.GetAuraDataByIndex = function(unit, idx)
		if unit == "player" then return oocAuras[idx] end
		return nil
	end
	c.env.C_UnitAuras.GetPlayerAuraBySpellID = function(spellId)
		for _, a in ipairs(oocAuras) do
			if a.spellId == spellId then return a end
		end
		return nil
	end

	-- Leaving combat calls RefreshSeal and resyncs real Echo of Command stacks (2) + seal + timer
	c.SetCombat(false)
	AssertEq(tracker:GetEchoes(), 2, "OOC PLAYER_REGEN_ENABLED syncs real Echo of Command stacks (2)")
	AssertEq(tracker.auraReadable, true, "Real Echo of Command aura marks auraReadable = true")
	AssertEq(tracker.lastSealAtSwing, "Seal of Command", "Echo of Command sets lastSealAtSwing = Seal of Command")
	Assert(math.abs((tracker:GetEchoRemaining() or 0) - 12) < 0.1, "Echo remaining time syncs from Echo of Command expirationTime")
	AssertEq(tracker:ReadAuraEchoes(), 2, "ReadAuraEchoes reads Echo of Command 1311703 directly")

	-- Dynamic discovery of another Echo aura by name ("Echo of Righteousness", new spellId 1311704)
	oocAuras = {
		{ name = "Seal of Righteousness", spellId = 20290, expirationTime = c.env.GetTime() + 25, duration = 30, sourceUnit = "player" },
		{ name = "Echo of Righteousness", spellId = 1311704, applications = 1, expirationTime = c.env.GetTime() + 14, duration = 15, sourceUnit = "player" },
	}
	tracker:RefreshSeal()
	AssertEq(tracker:GetEchoes(), 1, "OOC RefreshSeal syncs dynamically discovered Echo of Righteousness stacks")
	AssertEq(tracker.lastSealAtSwing, "Seal of Righteousness", "Echo of Righteousness resolves lastSealAtSwing")
	AssertEq(tracker:ReadAuraEchoes(), 1, "ReadAuraEchoes caches and reads newly discovered Echo ID 1311704")

	-- Clean OOC scan with no Echo aura clears stale echoes to 0
	oocAuras = {
		{ name = "Seal of Command", spellId = 20918, expirationTime = c.env.GetTime() + 25, duration = 30, sourceUnit = "player" },
	}
	tracker:RefreshSeal()
	AssertEq(tracker:GetEchoes(), 0, "Clean OOC scan with no Echo buff clears stale echoes to 0")

	-- 4. Late confirmation of a Seal of Command swing after swapping to Seal of Righteousness
	-- must NOT increment swingsWithSeal for Righteousness or prematurely recommend swapping back
	c.SetCombat(true)
	local pq = c.ns:GetModule("PriorityQueue")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc2", 20375)
	c.Advance(1.6)
	for _ = 1, 3 do
		c.Fire("PLAYER_SWING", 2.87, 0)
		c.Advance(2.9)
	end
	AssertEq(tracker:GetEchoes(), 3, "3 echoes built under Seal of Command")
	c.Fire("PLAYER_SWING", 2.87, 0) -- 4th swing under Command
	c.Advance(0.20)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr2", 20288) -- twist into Seal of Righteousness before 0.25s confirm
	c.Advance(0.10) -- ConfirmSwing fires for the old Seal of Command swing
	AssertEq(tracker:GetSwingsWithSeal(), 0, "Late Command confirmation must leave Righteousness swingsWithSeal at 0")
	c.Advance(1.3) -- GCD ends
	Assert(pq:Evaluate() ~= "Seal of Command", "Must not recommend swapping back to Command before Righteousness has swung")
end)

Test("125. Unsealed Wrath: expired echoes on secondary return to primary, IMMUNE phases block echoes, and live CDM syncs on UNIT_AURA", function()
	local cdmStacks = 0
	local c = CreateEnv({
		playerLevel = 40,
		weaponSpeed = 3.3,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
		cdmAPI = {
			GetCooldownViewerCategorySet = function(cat)
				if cat == 0 then return { 42 } end
				return {}
			end,
			GetCooldownViewerCooldownInfo = function(id)
				if id == 42 then return { spellID = 1310735 } end
				return nil
			end,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")

	-- 1. Echoes expire (>15s) while on secondary seal (e.g. stunned before landing detonation swing) -> return to primary
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 20375)
	c.Advance(1.6)
	for _ = 1, 3 do
		c.Fire("PLAYER_SWING", 3.3, 0)
		c.Advance(3.3)
	end
	AssertEq(tracker:GetEchoes(), 3, "Built 3 echoes under Seal of Command")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr1", 20288) -- twist to Seal of Righteousness
	c.Advance(16.0) -- stunned/kited 16s; echoes expire to 0 with swingsWithSeal = 0 and no pendingSwing
	AssertEq(tracker:GetEchoes(), 0, "Echoes expired after 16s")
	AssertEq(tracker:GetSwingsWithSeal(), 0, "No detonation swing happened")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Advance(1.6)
	AssertEq(pq:Evaluate(), "Seal of Command", "Must return to primary Seal of Command once echoes expire on secondary seal")

	-- 2. Target IMMUNE phase: pre-swing IMMUNE + healer UNIT_AURA must NOT award echo; post-swing IMMUNE in group overrides
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc2", 20375)
	c.Advance(1.6)
	c.env.IsInGroup = function() return true end
	c.Fire("UNIT_COMBAT", "target", "IMMUNE")
	c.Advance(0.01)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.02)
	c.Fire("UNIT_AURA", "player") -- e.g. healer HoT/buff during boss immune phase
	c.Advance(0.30)
	AssertEq(tracker:GetEchoes(), 0, "Target IMMUNE before swing must block echo even if UNIT_AURA fires")

	c.Advance(3.1)
	c.Fire("UNIT_COMBAT", "target", "WOUND") -- clear prior immune window
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.15)
	c.Fire("UNIT_COMBAT", "target", "IMMUNE") -- post-swing IMMUNE in group (> 0.08s GROUP_MISS_WINDOW)
	c.Advance(0.20)
	AssertEq(tracker:GetEchoes(), 0, "Post-swing IMMUNE in group must cancel echo")

	-- WOUND clears targetImmuneUntil so the next swing lands normally
	c.Advance(3.1)
	c.Fire("UNIT_COMBAT", "target", "WOUND")
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30)
	AssertEq(tracker:GetEchoes(), 1, "UNIT_COMBAT WOUND clears immune window and next swing earns 1 echo")

	-- 3. Live CDM sync on UNIT_AURA player (e.g. Windfury / extra attacks in combat)
	local cdmChild = c.MakeFrame("Frame")
	cdmChild.itemData = {
		cooldownID = 42,
		auraDataCached = { applications = 3, expirationTime = c.env.GetTime() + 15 },
	}
	local viewer = c.MakeFrame("Frame")
	viewer._children = { cdmChild }
	c.env.BuffIconCooldownViewer = viewer
	tracker:RefreshCdm()
	AssertEq(#tracker.cdmFrames, 1, "CDM viewer discovered")

	cdmStacks = 3
	cdmChild.itemData.auraDataCached.applications = cdmStacks
	c.Fire("UNIT_AURA", "player")
	AssertEq(tracker:GetEchoes(), 3, "UNIT_AURA player in combat syncs live CDM stack count (3) immediately")
end)

Test("126. FX: optional Echo detonation screen burst plays on seal twist consumption, fades cleanly, and respects toggle + /rp detonate test", function()
	local c = CreateEnv({
		playerLevel = 40,
		weaponSpeed = 3.3,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	local fx = c.ns:GetModule("FX")
	local tracker = c.ns:GetModule("CombatTracker")

	-- 1. Enabled by default
	AssertEq(c.ns.db.echoDetonateFx, true, "echoDetonateFx defaults to true")
	AssertEq(fx:IsDetonateEnabled(), true, "IsDetonateEnabled returns true by default")

	-- 2. Build 3 echoes under Seal of Command, twist to Seal of Righteousness, land swing -> ECHO x3 burst
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 20375)
	c.Advance(1.6)
	for _ = 1, 3 do
		c.Fire("PLAYER_SWING", 3.3, 0)
		c.Advance(3.3)
	end
	AssertEq(tracker:GetEchoes(), 3, "3 echoes built under Seal of Command")
	Assert(not fx.detonateActive, "Detonation effect must not fire while building stacks")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr1", 20288) -- swap to Seal of Righteousness
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30) -- ConfirmSwing lands -> consumes 3 echoes of Seal of Command
	AssertEq(fx.detonateActive, true, "Landing swing on new seal triggers detonation effect")
	AssertEq(fx.detonateFrame:IsShown(), true, "Detonation frame is shown")
	AssertEq(fx.detonateStacks, 3, "Detonation captures 3 consumed stacks")
	AssertEq(fx.detonateFull, true, "3 stacks on slow weapon marks full-stack detonation")
	AssertEq(fx.detonateLabel:GetText(), "ECHO x3", "Detonation label shows ECHO x3")
	AssertEq(fx.detonateConsumedSeal, "Seal of Command", "Detonation records consumed Seal of Command")

	-- 3. Fades out cleanly after 0.9s (> DETONATE_LIFE 0.85s)
	c.Advance(0.90)
	fx:StepDetonate(0.90)
	AssertEq(fx.detonateActive, false, "Detonation finishes after 0.9s")
	AssertEq(fx.detonateFrame:IsShown(), false, "Detonation frame hides after animation completes")

	-- 4. Return swing under Seal of Command consumes 1 echo of Seal of Righteousness -> compact ECHO x1
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc2", 20375)
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30)
	AssertEq(fx.detonateActive, true, "Return detonation triggers compact effect")
	AssertEq(fx.detonateStacks, 1, "Return detonation captures 1 stack")
	AssertEq(fx.detonateFull, false, "1 stack is not full-stack intensity")
	AssertEq(fx.detonateLabel:GetText(), "ECHO x1", "Detonation label shows ECHO x1")

	c.Advance(0.90)
	fx:StepDetonate(0.90)
	AssertEq(fx.detonateActive, false, "Second detonation completes cleanly")

	-- 5. Missed swing (DODGE) on secondary seal must NOT trigger detonation
	c.Advance(2.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr2", 20288)
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.10)
	c.Fire("UNIT_COMBAT", "target", "DODGE")
	c.Advance(0.25)
	AssertEq(fx.detonateActive, false, "Dodged swing must not trigger detonation effect")

	-- Expired echoes (>15s) on secondary seal must NOT trigger detonation even when swing lands
	c.Advance(16.0)
	AssertEq(tracker:GetEchoes(), 0, "Echoes expired after 16s")
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30)
	AssertEq(fx.detonateActive, false, "Expired echoes must not trigger detonation effect")

	-- 6. Toggle off via /rp detonate suppresses combat detonation, while /rp detonate test still previews
	c.ns:HandleSlash("detonate")
	AssertEq(c.ns.db.echoDetonateFx, false, "/rp detonate toggles echoDetonateFx off")
	c.Advance(2.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc3", 20375)
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr3", 20288)
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30)
	AssertEq(fx.detonateActive, false, "Combat detonation suppressed when echoDetonateFx is false")

	c.ns:HandleSlash("detonate test")
	AssertEq(fx.detonateActive, true, "/rp detonate test previews even when combat setting is off")
	AssertEq(fx.detonateLabel:GetText(), "ECHO x3", "/rp detonate test previews ECHO x3")
end)

Test("127. FX: Echo detonation position (X/Y), intensity scaling/clamping, all 5 styles, preview strata, and slash commands", function()
	local c = CreateEnv({})
	local fx = c.ns:GetModule("FX")

	-- 1. Defaults
	AssertEq(c.ns.db.echoDetonateStyle, "radiant", "Default style is radiant")
	AssertEq(c.ns.db.echoDetonateIntensity, 1.0, "Default intensity is 1.0")
	AssertEq(c.ns.db.echoDetonateX, 0, "Default X offset is 0")
	AssertEq(c.ns.db.echoDetonateY, 150, "Default Y offset is 150")

	-- 2. Position X/Y anchoring
	c.ns.db.echoDetonateX = -120
	c.ns.db.echoDetonateY = 220
	fx:PlayEchoDetonate(3, "Seal of Command", "Seal of Righteousness", true)
	local pt, relTo, relPt, xOff, yOff = fx.detonateFrame:GetPoint(1)
	AssertEq(pt, "CENTER", "Detonate frame anchor point")
	AssertEq(relTo, c.env.UIParent, "Detonate frame anchored to UIParent")
	AssertEq(relPt, "CENTER", "Detonate frame relative point")
	AssertEq(xOff, -120, "Detonate frame X offset matches echoDetonateX")
	AssertEq(yOff, 220, "Detonate frame Y offset matches echoDetonateY")
	AssertEq(fx.detonateFrame:GetFrameStrata(), "TOOLTIP", "Preview mode places detonation frame on TOOLTIP strata above SettingsPanel")

	-- Combat trigger uses MEDIUM strata
	fx:PlayEchoDetonate(3, "Seal of Command", "Seal of Righteousness", false)
	AssertEq(fx.detonateFrame:GetFrameStrata(), "MEDIUM", "Combat trigger uses MEDIUM strata")

	-- 3. Intensity scaling & clamping
	c.ns.db.echoDetonateIntensity = 0.4
	fx:PlayEchoDetonate(3, "Seal of Command", "Seal of Righteousness", true)
	c.Advance(0.35)
	fx:StepDetonate(0.35)
	local smallRingW = fx.detonateRing1:GetWidth()
	local smallGlowW = fx.detonateGlow:GetWidth()

	c.ns.db.echoDetonateIntensity = 1.6
	fx:PlayEchoDetonate(3, "Seal of Command", "Seal of Righteousness", true)
	c.Advance(0.35)
	fx:StepDetonate(0.35)
	local bigRingW = fx.detonateRing1:GetWidth()
	local bigGlowW = fx.detonateGlow:GetWidth()
	Assert(bigRingW > smallRingW, "Higher intensity (1.6) must produce larger ring than 0.4")
	Assert(bigGlowW > smallGlowW, "Higher intensity (1.6) must produce larger glow than 0.4")

	c.ns.db.echoDetonateIntensity = 5.0
	AssertEq(fx:GetDetonateConfig().intensity, 1.8, "Intensity clamps upper bound to 1.8")
	c.ns.db.echoDetonateIntensity = -2.0
	AssertEq(fx:GetDetonateConfig().intensity, 0.3, "Intensity clamps lower bound to 0.3")
	c.ns.db.echoDetonateIntensity = 1.0

	-- 4. All 5 effect styles toggle the exact layers
	local function activeSparkCount()
		local n = 0
		for _, s in ipairs(fx.detonateSparks or {}) do
			if s.active and s.tex:IsShown() then n = n + 1 end
		end
		return n
	end

	c.ns.db.echoDetonateStyle = "shockwave"
	fx:PlayEchoDetonate(3, "Seal of Command", "Seal of Righteousness", true)
	AssertEq(fx.detonateRing1:IsShown(), true, "shockwave shows ring")
	AssertEq(fx.detonateGlow:IsShown(), false, "shockwave hides glow")
	AssertEq(activeSparkCount(), 0, "shockwave has 0 active sparks")
	AssertEq(fx.detonateCrest:IsShown(), true, "shockwave shows crest")

	c.ns.db.echoDetonateStyle = "sparks"
	fx:PlayEchoDetonate(3, "Seal of Command", "Seal of Righteousness", true)
	AssertEq(fx.detonateRing1:IsShown(), false, "sparks hides ring")
	AssertEq(fx.detonateGlow:IsShown(), true, "sparks shows glow")
	Assert(activeSparkCount() > 0, "sparks has active sparks")
	AssertEq(fx.detonateCrest:IsShown(), true, "sparks shows crest")

	c.ns.db.echoDetonateStyle = "banner"
	fx:PlayEchoDetonate(3, "Seal of Command", "Seal of Righteousness", true)
	AssertEq(fx.detonateRing1:IsShown(), false, "banner hides ring")
	AssertEq(fx.detonateGlow:IsShown(), true, "banner shows subtle glow")
	AssertEq(activeSparkCount(), 0, "banner has 0 active sparks")
	AssertEq(fx.detonateCrest:IsShown(), true, "banner shows crest")

	c.ns.db.echoDetonateStyle = "flash"
	fx:PlayEchoDetonate(3, "Seal of Command", "Seal of Righteousness", true)
	AssertEq(fx.detonateRing1:IsShown(), true, "flash shows ring")
	AssertEq(fx.detonateGlow:IsShown(), true, "flash shows glow")
	Assert(activeSparkCount() > 0, "flash has active sparks")
	AssertEq(fx.detonateCrest:IsShown(), false, "flash hides text/icon crest")

	-- 5. Slash commands /rp detonate style & /rp detonate reset
	c.ns:HandleSlash("detonate style banner")
	AssertEq(c.ns.db.echoDetonateStyle, "banner", "/rp detonate style banner sets echoDetonateStyle")
	c.ns.db.echoDetonateX = 200
	c.ns.db.echoDetonateY = -100
	c.ns.db.echoDetonateIntensity = 1.5
	c.ns:HandleSlash("detonate reset")
	AssertEq(c.ns.db.echoDetonateStyle, "radiant", "/rp detonate reset restores radiant style")
	AssertEq(c.ns.db.echoDetonateIntensity, 1.0, "/rp detonate reset restores 1.0 intensity")
	AssertEq(c.ns.db.echoDetonateX, 0, "/rp detonate reset restores X=0")
	AssertEq(c.ns.db.echoDetonateY, 150, "/rp detonate reset restores Y=150")
end)

Test("128. PriorityQueue does not ping-pong back to secondary seal when stored echoes belong to secondary seal", function()
	local c = CreateEnv({
		playerLevel = 40,
		weaponSpeed = 3.3,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	local fx = c.ns:GetModule("FX")

	c.SetCombat(true)

	-- 1. Build 3 echoes under the secondary seal (Seal of Righteousness)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr1", 20288)
	c.Advance(1.6)
	for _ = 1, 3 do
		c.Fire("PLAYER_SWING", 3.3, 0)
		c.Advance(3.3)
	end
	AssertEq(tracker:GetEchoes(), 3, "3 echoes built under Seal of Righteousness")
	AssertEq(tracker:GetEchoSeal(), "Seal of Righteousness", "GetEchoSeal reports Seal of Righteousness")

	-- 2. Swap back to primary (Seal of Command) to detonate those 3 Righteousness echoes
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 20375)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Advance(1.6)

	local cur = pq:Evaluate()
	Assert(cur ~= "Seal of Righteousness", "Must NOT ping-pong back to Seal of Righteousness while holding Righteousness echoes, got: " .. tostring(cur))
	AssertEq(pq:IsTwistReady(true), false, "IsTwistReady must be false while holding secondary echoes on primary seal")

	-- 3. Land 1 swing under Seal of Command -> detonates 3 Righteousness echoes and leaves 1 Command echo
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30)
	AssertEq(fx.detonateActive, true, "Swinging under Seal of Command detonates the 3 Righteousness echoes")
	AssertEq(fx.detonateStacks, 3, "Detonated 3 stacks")
	AssertEq(fx.detonateConsumedSeal, "Seal of Righteousness", "Detonated Righteousness echoes")
	AssertEq(tracker:GetEchoes(), 1, "Detonation swing leaves 1 Command echo")
	AssertEq(tracker:GetEchoSeal(), "Seal of Command", "Echo seal is now Seal of Command")

	-- 4. Build 2 more swings under Seal of Command -> 3 Command echoes -> NOW twist to Seal of Righteousness
	for _ = 1, 2 do
		c.Advance(3.0)
		c.Fire("PLAYER_SWING", 3.3, 0)
		c.Advance(0.30)
	end
	AssertEq(tracker:GetEchoes(), 3, "3 echoes built under Seal of Command")
	AssertEq(tracker:GetEchoSeal(), "Seal of Command", "Echo seal is Seal of Command")
	AssertEq(pq:Evaluate(), "Seal of Righteousness", "With 3 Command echoes on Command, twists cleanly to Seal of Righteousness")
end)

Test("129. Russian (ruRU) verified Echo spell IDs (1311701/1311703/1311704/1311705), boundary-safe prefix, FX, and anti-ping-pong", function()
	local ruSpells = {}
	for k, v in pairs(RU_SPELL_BY_ID) do ruSpells[k] = v end
	ruSpells[1311701] = "Эхо ярости"
	ruSpells[1311703] = "Эхо повиновения"
	ruSpells[1311704] = "Эхо праведности"
	ruSpells[1311705] = "Эхо справедливости"

	local c = CreateEnv({
		locale = "ruRU",
		playerLevel = 40,
		weaponSpeed = 3.3,
		spellById = ruSpells,
		knownSpells = {
			["Освобожденный гнев"] = 1310735,
			["Печать повиновения"] = 20375,
			["Печать праведности"] = 20288,
			["Печать ярости"] = 1311656,
			["Печать справедливости"] = 20164,
			["Правосудие"] = 20271,
			["Удар воина Света"] = 678,
		},
		usableSpells = {
			["Печать повиновения"] = true,
			["Печать праведности"] = true,
			["Печать ярости"] = true,
			["Печать справедливости"] = true,
			["Правосудие"] = true,
			["Удар воина Света"] = true,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	local fx = c.ns:GetModule("FX")

	-- 1. All 4 verified Echo spell IDs sync stacks & resolve directly by ID to Russian seals
	local oocAuras = {}
	c.env.C_UnitAuras.GetAuraDataByIndex = function(unit, idx)
		if unit == "player" then return oocAuras[idx] end
		return nil
	end
	c.env.C_UnitAuras.GetPlayerAuraBySpellID = function(spellId)
		for _, a in ipairs(oocAuras) do
			if a.spellId == spellId then return a end
		end
		return nil
	end

	local cases = {
		{ id = 1311701, name = "Эхо ярости",         stacks = 2, seal = "Печать ярости" },
		{ id = 1311703, name = "Эхо повиновения",    stacks = 3, seal = "Печать повиновения" },
		{ id = 1311704, name = "Эхо праведности",    stacks = 1, seal = "Печать праведности" },
		{ id = 1311705, name = "Эхо справедливости", stacks = 2, seal = "Печать справедливости" },
	}
	for _, item in ipairs(cases) do
		oocAuras = {
			{ name = item.seal, spellId = 20918, expirationTime = c.env.GetTime() + 25, duration = 30, sourceUnit = "player" },
			{ name = item.name, spellId = item.id, applications = item.stacks, expirationTime = c.env.GetTime() + 12, duration = 15, sourceUnit = "player" },
		}
		tracker:RefreshSeal()
		AssertEq(tracker:GetEchoes(), item.stacks, "ruRU OOC RefreshSeal syncs stacks for Echo ID " .. tostring(item.id))
		AssertEq(tracker:GetEchoSeal(), item.seal, "ruRU Echo ID " .. tostring(item.id) .. " resolves to " .. item.seal)
		AssertEq(tracker:ReadAuraEchoes(), item.stacks, "ruRU ReadAuraEchoes reads Echo ID " .. tostring(item.id))
	end

	-- 2. Unrelated Russian aura without space boundary ("Эхолокация") is NOT treated as an Echo buff
	oocAuras = {
		{ name = "Печать повиновения", spellId = 20918, expirationTime = c.env.GetTime() + 25, duration = 30, sourceUnit = "player" },
		{ name = "Эхолокация", spellId = 999999, applications = 3, expirationTime = c.env.GetTime() + 12, duration = 15, sourceUnit = "player" },
	}
	tracker:RefreshSeal()
	AssertEq(tracker:GetEchoes(), 0, "Unrelated 'Эхолокация' without space boundary must not be misread as an Echo aura")

	-- 3. Full Russian twist + FX detonation + anti-ping-pong
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 20375) -- Печать повиновения
	c.Advance(1.6)
	for _ = 1, 3 do
		c.Fire("PLAYER_SWING", 3.3, 0)
		c.Advance(3.3)
	end
	AssertEq(tracker:GetEchoes(), 3, "ruRU built 3 echoes under Печать повиновения")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr1", 20288) -- Печать праведности
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30)
	AssertEq(fx.detonateActive, true, "ruRU detonation triggers FX burst")
	AssertEq(fx.detonateStacks, 3, "ruRU FX captures 3 stacks")
	AssertEq(fx.detonateConsumedSeal, "Печать повиновения", "ruRU FX records consumed Печать повиновения")
	AssertEq(fx.detonateSubLabel:GetText(), "повиновения", "ruRU FX shortens localized seal sublabel cleanly")

	-- Build 3 echoes under Печать праведности, then swap back to Печать повиновения -> no ping-pong
	for _ = 1, 2 do
		c.Advance(3.0)
		c.Fire("PLAYER_SWING", 3.3, 0)
		c.Advance(0.30)
	end
	AssertEq(tracker:GetEchoes(), 3, "ruRU built 3 echoes under Печать праведности")
	AssertEq(tracker:GetEchoSeal(), "Печать праведности", "ruRU GetEchoSeal is Печать праведности")
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc2", 20375) -- Печать повиновения
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Advance(1.6)
	Assert(pq:Evaluate() ~= "Печать праведности", "ruRU must not ping-pong back to Печать праведности before detonating")
end)

Test("130. Unsealed Wrath: Parry Haste accepted, late solo misses roll back, same-frame cast+WOUND confirms, target switch clears rollback, and 3/3 refreshes duration", function()
	local c = CreateEnv({
		playerLevel = 40,
		weaponSpeed = 3.3,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
		},
	})
	local tracker = c.ns:GetModule("CombatTracker")
	c.SetCombat(true)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 20375)
	c.Advance(1.6)

	-- 1. Parry Haste swing accepted (+1.93s on 3.3s weapon) while true duplicate (+0.30s) is rejected
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30)
	c.Fire("PLAYER_SWING", 3.3, 0)
	AssertEq(tracker.swingRejected, 1, "True duplicate swing at +0.30s must still be rejected")
	AssertEq(tracker:GetEchoes(), 1, "1st swing -> 1 echo")

	c.Advance(1.63) -- total +1.93s from 1st swing (Parry Haste: remaining = 1.37s > 0.25s)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Fire("UNIT_AURA", "player")
	c.Advance(0.30)
	AssertEq(tracker.swingRejected, 1, "Parry-Hasted swing at +1.93s must NOT be rejected")
	AssertEq(tracker:GetEchoes(), 2, "Parry-Hasted swing adds 2nd echo")

	-- 2. Delayed solo DODGE at +0.43s rolls back unconfirmed speculative echo
	c.Advance(3.0)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Advance(0.30) -- ConfirmSwing fires speculatively without UNIT_AURA
	AssertEq(tracker:GetEchoes(), 3, "Speculatively shows 3 before late DODGE arrives")
	c.Advance(0.13) -- +0.43s from swing
	c.Fire("UNIT_COMBAT", "target", "DODGE")
	AssertEq(tracker:GetEchoes(), 2, "Late solo DODGE at +0.43s rolls back speculative echo to 2")
	local missedAfterDodge = tracker.swingsMissed

	-- 3. Delayed solo MISS at +0.99s on detonation swing restores 3 Echo of Command stacks
	c.Advance(3.0)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Fire("UNIT_AURA", "player")
	c.Advance(0.30)
	AssertEq(tracker:GetEchoes(), 3, "3 echoes built under Seal of Command")

	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr1", 20288) -- swap to Seal of Righteousness
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0) -- detonation swing (no UNIT_AURA -> missed)
	c.Advance(0.30) -- speculative ConfirmSwing transitions to 1 Righteousness echo
	AssertEq(tracker:GetEchoes(), 1, "Speculative detonation shows 1 echo before late MISS arrives")
	c.Advance(0.69) -- +0.99s from swing
	c.Fire("UNIT_COMBAT", "target", "MISS")
	AssertEq(tracker:GetEchoes(), 3, "Late solo MISS at +0.99s restores 3 Echo of Command stacks")
	AssertEq(tracker:GetEchoSeal(), "Seal of Command", "Late MISS restores GetEchoSeal to Seal of Command")
	AssertEq(tracker:GetSwingsWithSeal(), 0, "Late MISS restores Righteousness swingsWithSeal to 0")
	AssertEq(tracker.swingsMissed, missedAfterDodge + 1, "Late MISS increments swingsMissed")

	-- 4a. Swing confirmed by UNIT_AURA is shielded from late miss
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc2", 20375)
	c.Advance(1.6)
	tracker.echoes = 1
	tracker.lastSealAtSwing = "Seal of Command"
	tracker.lastEchoAt = c.env.GetTime()
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Fire("UNIT_AURA", "player")
	c.Advance(0.45)
	c.Fire("UNIT_COMBAT", "target", "DODGE")
	AssertEq(tracker:GetEchoes(), 2, "UNIT_AURA-confirmed swing must NOT roll back on late DODGE")

	-- 4b. Same-frame Seal cast + PLAYER_SWING + PARRY + WOUND + UNIT_AURA confirms detonation
	tracker.echoes = 3
	tracker.lastSealAtSwing = "Seal of Command"
	tracker.lastEchoAt = c.env.GetTime()
	c.Advance(3.0)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sr2", 20288)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Fire("UNIT_COMBAT", "target", "PARRY")
	c.Fire("UNIT_COMBAT", "target", "WOUND")
	c.Fire("UNIT_AURA", "player")
	c.Advance(0.30)
	AssertEq(tracker:GetEchoes(), 1, "Same-frame Seal cast + WOUND + UNIT_AURA confirms detonation despite PARRY")
	AssertEq(tracker:GetEchoSeal(), "Seal of Righteousness", "Confirmed detonation sets Echo seal to Seal of Righteousness")

	-- 4c. Target switch clears lastUnconfirmedSwing so miss on new target does not roll back old swing
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc3", 20375)
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.3, 0) -- no UNIT_AURA
	c.Advance(0.30) -- speculative detonation -> 1 Command echo, lastUnconfirmedSwing set
	AssertEq(tracker:GetEchoes(), 1, "Speculative Command echo = 1")
	c.Fire("PLAYER_TARGET_CHANGED")
	c.Advance(0.20)
	c.Fire("UNIT_COMBAT", "target", "DODGE")
	AssertEq(tracker:GetEchoes(), 1, "DODGE on newly selected target must not roll back previous target's swing")

	-- 5. Landing a swing at 3/3 echoes refreshes the 15s duration
	c.Advance(3.0)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Fire("UNIT_AURA", "player")
	c.Advance(3.3)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Fire("UNIT_AURA", "player")
	c.Advance(0.30)
	AssertEq(tracker:GetEchoes(), 3, "Built 3 echoes")
	c.Advance(10.0)
	c.Fire("PLAYER_SWING", 3.3, 0)
	c.Fire("UNIT_AURA", "player")
	c.Advance(0.30) -- ConfirmSwing fires at +0.25s (10.55s since 3rd swing)
	c.Advance(10.0) -- 20.55s since 3rd swing, 10.30s since 4th swing
	AssertEq(tracker:GetEchoes(), 3, "4th swing at 3/3 cap refreshes 15s echo duration")
end)

Test("131. HUD visibility 'never' (Nameplate-only), tail-combat flash fix, disabled npFrame cleanup, and SetupWizard", function()
	local currentPlate = { IsForbidden = function() return false end, IsVisible = function() return true end, SetPoint = function() end }
	local dead = false
	local c = CreateEnv({
		inCombat = false,
		targetExists = true,
		targetHostile = true,
		knownSpells = {
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Seal of Righteousness"] = 20288,
			["Blessing of Kings"] = 20217,
			["Retribution Aura"] = 7294,
		},
		usableSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Seal of Righteousness"] = true,
			["Blessing of Kings"] = true,
			["Retribution Aura"] = true,
		},
	})
	c.env.UnitIsDeadOrGhost = function() return dead end
	c.env.UnitIsDead = function(u)
		if u == "target" then return dead end
		return false
	end
	c.env.C_NamePlate.GetNamePlateForUnit = function(unit)
		if unit == "target" then return currentPlate end
		return nil
	end

	local ui = c.ns:GetModule("UI")
	local mouseEnabled = nil
	ui.clickBtn.EnableMouse = function(_, v) mouseEnabled = v end

	-- 1. Slash aliases for "never" + SyncVisibilityFields
	c.ns:HandleSlash("vis off")
	AssertEq(c.ns.db.visibility, "never", "/rp vis off maps to visibility='never'")
	AssertEq(c.ns.db.combatOnly, false, "visibility='never' syncs combatOnly=false")
	AssertEq(c.ns.db.showOutOfCombat, false, "visibility='never' syncs showOutOfCombat=false")

	c.ns:HandleSlash("visibility always")
	AssertEq(c.ns.db.visibility, "always", "/rp visibility always switches back")
	c.ns:HandleSlash("visibility hide")
	AssertEq(c.ns.db.visibility, "never", "/rp visibility hide maps to visibility='never'")
	c.ns:HandleSlash("visibility never")
	AssertEq(c.ns.db.visibility, "never", "/rp visibility never sets visibility='never'")

	-- 2. HUD box stays hidden in all conditions when visibility='never' (even with missing buff reminders or /rp unlock)
	c.ns.db.nameplateMode = false
	ui:Refresh()
	AssertEq(ui.frame:IsShown(), false, "Classic HUD stays hidden out of combat with missing buff/aura reminders when visibility='never'")
	AssertEq(mouseEnabled, false, "clickBtn stays click-through when HUD is hidden")

	c.SetCombat(true)
	AssertEq(ui.frame:IsShown(), false, "Classic HUD stays hidden in combat when visibility='never'")
	c.ns:HandleSlash("unlock")
	AssertEq(ui.frame:IsShown(), false, "Classic HUD stays hidden even on /rp unlock when visibility='never'")
	c.ns:HandleSlash("lock")

	-- 3. Nameplate-only mode: npFrame shows even when out-of-combat missing Blessing/Aura reminder exists,
	--    and hides cleanly without flashing Classic HUD when target dies or nameplate disappears.
	c.SetCombat(false)
	c.ns.db.nameplateMode = true
	ui:Refresh()
	AssertEq(ui.npFrame:IsShown(), true, "Nameplate widget shows on live hostile target even with OOC reminders when visibility='never'")
	AssertEq(ui.frame:IsShown(), false, "Classic HUD remains hidden while nameplate widget is active")

	dead = true
	ui:Refresh()
	AssertEq(ui.npFrame:IsShown(), false, "Nameplate widget hides when target is dead")
	AssertEq(ui.frame:IsShown(), false, "Classic HUD stays hidden on dead target in visibility='never'")
	AssertEq(mouseEnabled, false, "clickBtn remains disabled on dead target in visibility='never'")

	dead = false
	currentPlate = nil
	c.SetCombat(true)
	AssertEq(ui.npFrame:IsShown(), false, "Nameplate widget hides when no nameplate is visible")
	AssertEq(ui.frame:IsShown(), false, "Classic HUD never flashes as fallback in combat when visibility='never'")

	-- 4. Nameplate + combat-only fallback mode: no 1s post-kill flash when target dies or clears in tail combat
	c.ns:HandleSlash("visibility combat")
	currentPlate = { IsForbidden = function() return false end, IsVisible = function() return true end, SetPoint = function() end }
	ui:Refresh()
	AssertEq(ui.npFrame:IsShown(), true, "Nameplate widget active in combat mode")

	-- Mob dies before PLAYER_REGEN_ENABLED -> nameplate vanishes while inCombat is still true
	dead = true
	currentPlate = nil
	ui:Refresh()
	AssertEq(ui.npFrame:IsShown(), false, "Nameplate hides when mob dies")
	AssertEq(ui.frame:IsShown(), false, "Classic HUD does not flash for 1s after mob dies in Nameplate + combat mode")

	-- Target cleared before PLAYER_REGEN_ENABLED -> still no flash
	dead = false
	c.SetTargetExists(false)
	c.Fire("PLAYER_TARGET_CHANGED")
	AssertEq(ui.frame:IsShown(), false, "Classic HUD does not flash when target is cleared before combat ends")

	-- 5. Disabling addon (db.enabled=false) hides npFrame as well as classic HUD
	c.SetTargetExists(true)
	currentPlate = { IsForbidden = function() return false end, IsVisible = function() return true end, SetPoint = function() end }
	c.ns:HandleSlash("visibility never")
	ui:Refresh()
	AssertEq(ui.npFrame:IsShown(), true, "Nameplate widget shown before disabling addon")
	c.ns.ToggleVisibility()
	AssertEq(c.ns.db.enabled, false, "Addon disabled")
	AssertEq(ui.npFrame:IsShown(), false, "Disabling addon immediately hides npFrame")
	AssertEq(ui.frame:IsShown(), false, "Disabling addon keeps Classic HUD hidden")
	c.ns.ToggleVisibility()

	-- 6. SetupWizard Step 1 'Never (Hide HUD)' card & Step 4 summary
	local wiz = c.ns:GetModule("SetupWizard")
	c.ns:HandleSlash("setup")
	local p1 = wiz.pageFrames[1]
	-- Card order: [1]=Classic, [2]=Nameplate, [3]=In combat, [4]=On target, [5]=Always, [6]=Never (Hide HUD)
	p1._children[6]:GetScript("OnClick")(p1._children[6])
	AssertEq(c.ns.db.visibility, "never", "SetupWizard Step 1 Never card sets visibility='never'")
	wiz:GoToPage(4)
	local sumRows = wiz.pageFrames[4]._children[1]._children
	AssertEq(sumRows[2].vFs:GetText(), "Never (Nameplate / FX only)", "Summary reflects Never (Nameplate / FX only)")
end)

Test("132. Feedback & Bug Report dialog: CurseForge + GitHub links, secret-safe snapshot, /rp feedback & /rp bug, and 1x error hint", function()
	local prints = {}
	local c = CreateEnv({
		inCombat = true,
		weaponSpeed = 3.3,
		weaponSpeedSecret = true,
		knownSpells = { ["Judgement"] = 20271, ["Seal of Command"] = 20375 },
	})
	c.env.C_AddOns = { GetAddOnMetadata = function() return "2.7.4" end }
	c.env.GetBuildInfo = function() return "1.60.1", "70938", "Dec 2026", 16001 end
	c.env.GetLocale = function() return "enUS" end
	c.env.UnitLevel = function() return c.MakeSecret(60) end
	c.ns._onPrintLine = function(line) prints[#prints + 1] = line end

	c.ns.db.visibility = "never"
	c.ns.db.nameplateMode = true

	-- RecordError fires the /rp bug hint once per session
	c.ns:RecordError("UI:Refresh", "test error")
	c.ns:RecordError("UI:Refresh", "second error")
	local hintCount = 0
	for _, line in ipairs(prints) do
		if line:find("/rp bug", 1, true) then hintCount = hintCount + 1 end
	end
	AssertEq(hintCount, 1, "RecordError prints /rp bug hint exactly once per session")

	-- Snapshot stays secret-safe even with secret UnitAttackSpeed & UnitLevel
	local snap = c.ns:BuildBugReportSnapshot()
	Assert(snap:find("RetPulse Bug Report", 1, true) ~= nil, "Snapshot header present")
	Assert(snap:find("Version: 2.7.4", 1, true) ~= nil, "Snapshot includes addon version")
	Assert(snap:find("Locale: enUS", 1, true) ~= nil, "Snapshot includes locale")
	Assert(snap:find("vis=never nameplate=true", 1, true) ~= nil, "Snapshot includes visibility and nameplate settings")
	Assert(snap:find("UI:Refresh: second error", 1, true) ~= nil, "Snapshot includes latest recorded error")

	-- /rp feedback opens dialog focusing the first link (CurseForge)
	c.ns:HandleSlash("feedback")
	local dlg = c.ns.PulseUI._feedbackFrames["RetPulseFeedbackDialog"]
	Assert(dlg ~= nil and dlg:IsShown(), "/rp feedback opens RetPulseFeedbackDialog")
	AssertEq(dlg._linkBoxes[1].editBox:GetText(), c.ns.CURSEFORGE_URL, "CurseForge Comments URL shown")
	AssertEq(dlg._linkBoxes[2].editBox:GetText(), c.ns.GITHUB_ISSUES_URL, "GitHub Issues URL shown")
	AssertEq(dlg._linkBoxes[1].editBox._focused, true, "/rp feedback focuses CurseForge link box")

	-- /rp bug focuses & highlights the Diagnostic Snapshot box
	dlg:Hide()
	c.ns:HandleSlash("bug")
	AssertEq(dlg:IsShown(), true, "/rp bug reopens dialog")
	AssertEq(dlg._snapshotBox._focused, true, "/rp bug focuses diagnostic snapshot box")
	AssertEq(dlg._snapshotBox._highlighted, true, "/rp bug highlights diagnostic snapshot box")
	AssertEq(dlg._snapshotBox:GetText(), snap, "Dialog displays live snapshot")
end)

Test("133. Level 42+ Unsealed Wrath PvP rotation: 3x Command -> 1x Righteousness -> Command, Stun Combo protection, runner return, and HS > Consecration", function()
	local c = CreateEnv({
		playerLevel = 42,
		inCombat = true,
		weaponSpeed = 3.00, -- Medium bracket in PvE (2x SoR), but PvP forces SoC 3/3
		swingInRange = true,
		knownSpells = {
			["Unsealed Wrath"] = 1310735,
			["Seal of Command"] = 20375,
			["Seal of Righteousness"] = 20288,
			["Seal of Justice"] = 20164,
			["Seal of Fury"] = 1311656,
			["Judgement"] = 20271,
			["Holy Strike"] = 678,
			["Hammer of Justice"] = 853,
			["Consecration"] = 26573,
		},
		usableSpells = {
			["Seal of Command"] = true,
			["Seal of Righteousness"] = true,
			["Seal of Justice"] = true,
			["Seal of Fury"] = true,
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
			["Consecration"] = true,
		},
		inRangeSpells = {
			["Judgement"] = true,
			["Holy Strike"] = true,
			["Hammer of Justice"] = true,
		},
	})
	c.env.UnitIsPlayer = function(u) return u == "target" end

	local tracker = c.ns:GetModule("CombatTracker")
	local pq = c.ns:GetModule("PriorityQueue")
	local engine = c.ns:GetModule("WeaponEngine")

	-- 1. Medium weapon in PvP still targets 3 Echoes (not 2)
	AssertEq(pq:GetEchoTarget(), 3, "PvP GetEchoTarget must always be 3 even on medium 3.0s weapon")

	-- Cast Seal of Command and put HoJ, Judgement, Holy Strike on cooldown
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc1", 20375)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hoj1", 853)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j1", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs1", 678)
	c.Advance(1.6)

	-- 2. At 3/3 Echo of Command in melee with HoJ/J/HS on CD -> twist to Seal of Righteousness
	for _ = 1, 3 do
		tracker:CountEcho("Seal of Command")
	end
	AssertEq(tracker:GetEchoes(), 3, "Built 3 Command echoes")
	local cur = pq:Evaluate()
	AssertEq(cur, "Seal of Righteousness", "3/3 Echo of Command detonates with Seal of Righteousness in PvP")
	AssertEq(pq.currentIsTwist, true, "PvP Echo detonation sets currentIsTwist=true (SWAP NOW)")

	-- Even on a fast 2.30s weapon in PvP, secondary seal is Righteousness (NEVER Seal of Fury)
	engine.weaponSpeed = 2.30
	cur = pq:Evaluate()
	AssertEq(cur, "Seal of Righteousness", "Fast weapon in PvP detonates with Seal of Righteousness, never Seal of Fury")
	engine.weaponSpeed = 3.00

	-- 3. At 2/3 Echo of Command with <= 4s remaining -> detonate before expiry
	tracker.echoes = 2
	tracker.lastEchoAt = c.env.GetTime() - 12.0 -- 3.0s remaining out of 15s
	AssertEq(pq:Evaluate(), "Seal of Righteousness", "2+ Echo of Command with <=4s left detonates before expiring")

	-- 4. Stun Combo protection: when HoJ + Judgement are ready, NEVER twist ahead of STUN COMBO!
	c.Advance(61.0) -- HoJ, Judgement, Holy Strike all ready again (and 30s Seal expired -> recast SoC)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc_refresh", 20375)
	c.Advance(1.6)
	tracker.echoes = 3
	tracker.lastSealAtSwing = "Seal of Command"
	tracker.lastEchoAt = c.env.GetTime()
	AssertEq(pq:Evaluate(), "Hammer of Justice", "HoJ + Judgement ready blocks SoR twist and recommends STUN COMBO!")
	AssertEq(pq.currentPvpLabel, "STUN COMBO!", "Label must be STUN COMBO!")

	-- Right after HoJ lands -> JUDGE STUN! (do not twist out of Command while target is stunned!)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hoj2", 853)
	c.Advance(1.6)
	AssertEq(pq:Evaluate(), "Judgement", "After HoJ, JUDGE STUN! takes priority over Echo twist")
	AssertEq(pq.currentPvpLabel, "JUDGE STUN!", "Label must be JUDGE STUN!")

	-- 5. Detonate with Seal of Righteousness -> after 1 swing, returns to Seal of Command
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j2", 20271)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "hs2", 678)
	c.Advance(1.6)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sor1", 20288)
	c.Advance(1.6)
	c.Fire("PLAYER_SWING", 3.0, 0)
	c.Advance(0.30)
	AssertEq(pq:Evaluate(), "Seal of Command", "After 1 detonation swing on Righteousness, returns to Seal of Command")

	-- 6. STOP RUNNER Seal of Justice -> once back in melee, returns to Seal of Command
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "soj1", 20164)
	c.Advance(1.6)
	c.SetSwingInRange(true)
	AssertEq(pq:Evaluate(), "Seal of Command", "Seal of Justice active in melee returns to Seal of Command")

	-- 7. pvpEchoTwist = false disables PvP Seal of Righteousness detonation
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "sc2", 20375)
	c.Advance(1.6)
	tracker.echoes = 3
	tracker.lastSealAtSwing = "Seal of Command"
	tracker.lastEchoAt = c.env.GetTime()
	c.ns.db.pvpEchoTwist = false
	Assert(pq:Evaluate() ~= "Seal of Righteousness", "pvpEchoTwist=false disables PvP SoR detonation")
	c.ns.db.pvpEchoTwist = true

	-- 8. In PvP with 2+ melee players (Auto-AoE active), Holy Strike beats Consecration (while UNSTEALTH! still prioritizes Consecration)
	tracker.echoes = 0
	c.SetNameplates({
		{ unit = "nameplate1", hostile = true, inCombat = true, inRange = true },
		{ unit = "nameplate2", hostile = true, inCombat = true, inRange = true },
	})
	c.Advance(11.0) -- Holy Strike off CD; put Judgement on CD to compare Holy Strike vs Consecration
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "j3", 20271)
	AssertEq(pq:Evaluate(), "Holy Strike", "PvP single-target Holy Strike outranks Auto-AoE Consecration")

	local pvp = c.ns:GetModule("PvPEngine")
	pvp.stealthVanishUntil = c.env.GetTime() + 2.0
	AssertEq(pq:Evaluate(), "Consecration", "Stealth vanish UNSTEALTH! still prioritizes Consecration")
	AssertEq(pq.currentPvpLabel, "UNSTEALTH!", "Label must be UNSTEALTH!")
end)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
	os.exit(1)
end
