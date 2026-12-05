-- Offline unit & integration test suite for ThankPulse (WoW: Forever 16001)
-- Not listed in ThankPulse.toc; executed automatically by wow-forever-mcp validate_addon.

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

local function CreateEnv(opts)
	opts = opts or {}
	local now = opts.now or 1000.0
	local locale = opts.locale or "enUS"
	local playerName = opts.playerName or "Merlin"
	local playerRealm = opts.playerRealm or "ForeverRealm"
	local inCombat = opts.inCombat or false
	local inGroup = opts.inGroup or false
	local inRaid = opts.inRaid or false
	local inInstance = opts.inInstance or false
	local instType = opts.instType or (inInstance and "party" or "none")
	local isResting = opts.isResting or false
	local isDead = opts.isDead or false
	local playerAuras = opts.playerAuras or {}
	local units = opts.units or {}
	local spellNames = opts.spellNames or {}
	local spellLinks = opts.spellLinks or {}
	local sentWhispers = {}
	local printed = {}
	local timers = {}
	local frames = {}

	local function MakeSecret(v)
		return setmetatable({ __secret = true, val = v }, {
			__tostring = function() error("secret value converted to string") end,
		})
	end
	local function IsSecretValue(v)
		return type(v) == "table" and rawget(v, "__secret") == true
	end

	local function MakeFrame()
		local f = { _events = {}, _scripts = {} }
		function f:RegisterEvent(ev) self._events[ev] = true end
		function f:UnregisterEvent(ev) self._events[ev] = nil end
		function f:SetScript(k, fn) self._scripts[k] = fn end
		frames[#frames + 1] = f
		return f
	end

	local env = {
		WOW_PROJECT_ID = 18,
		WOW_PROJECT_CAMELOT = 18,
		SlashCmdList = {},
		StaticPopupDialogs = {},
		ThankPulseDB = opts.savedDB,
		ChatFrame2 = {
			AddMessage = function() end,
		},
		GameTooltip = {
			lines = {},
			SetOwner = function(self) self.lines = {} end,
			AddLine = function(self, txt) self.lines[#self.lines + 1] = txt end,
			Show = function() end,
			Hide = function() end,
		},
	}

	function env.strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	function env.date() return "2026-12-04 05:30:00" end
	function env.GetTime() return now end
	function env.GetLocale() return locale end
	function env.GetNormalizedRealmName() return playerRealm end
	function env.InCombatLockdown() return inCombat end
	function env.issecretvalue(v) return IsSecretValue(v) end
	function env.issecrettable(v) return IsSecretValue(v) end
	function env.print(...)
		local parts = {}
		for i = 1, select("#", ...) do
			parts[i] = tostring(select(i, ...))
		end
		printed[#printed + 1] = table.concat(parts, " ")
	end
	function env.CreateFrame() return MakeFrame() end
	function env.hooksecurefunc(tbl, key, hookFn)
		if type(tbl) == "string" then
			hookFn = key; key = tbl; tbl = env
		end
		local orig = tbl[key]
		tbl[key] = function(...)
			if orig then orig(...) end
			hookFn(...)
		end
	end

	function env.IsInGroup() return inGroup end
	function env.IsInRaid() return inRaid end
	function env.IsInInstance() return inInstance, instType end
	function env.IsResting() return isResting end
	function env.UnitIsDeadOrGhost() return isDead end

	function env.UnitExists(unit)
		if unit == "player" then return true end
		return units[unit] ~= nil
	end
	function env.UnitIsPlayer(unit)
		if unit == "player" then return true end
		local u = units[unit]
		return u and (u.isPlayer ~= false) or false
	end
	function env.UnitIsUnit(a, b)
		if a == b then return true end
		local ua = (a == "player") and { name = playerName } or units[a]
		local ub = (b == "player") and { name = playerName } or units[b]
		return ua ~= nil and ub ~= nil and ua.name == ub.name
	end
	function env.UnitIsFriend(a, b)
		if a == "player" then
			if b == "player" then return true end
			local u = units[b]
			return u and (u.isFriend ~= false) or false
		end
		return false
	end
	function env.UnitName(unit)
		if unit == "player" then return playerName, playerRealm end
		local u = units[unit]
		if not u then return nil end
		return u.name, u.realm
	end
	function env.UnitGUID(unit)
		if unit == "player" then return "Player-0-SELF" end
		local u = units[unit]
		return u and u.guid or nil
	end
	function env.UnitIsInMyGuild(unit)
		local u = units[unit]
		return u and u.inGuild == true or false
	end

	env.C_FriendList = {
		IsFriend = function(guid)
			for _, u in pairs(units) do
				if u.guid == guid and u.isFriendListed == true then return true end
			end
			return false
		end,
	}
	env.C_BattleNet = {
		GetGameAccountInfoByGUID = function(guid)
			for _, u in pairs(units) do
				if u.guid == guid and u.isBNetFriend == true then return { bnetAccountID = 1 } end
			end
			return nil
		end,
	}

	env.C_Spell = {
		GetSpellInfo = function(id)
			local n = spellNames[id]
			return n and { name = n, spellID = id } or nil
		end,
		GetSpellName = function(id) return spellNames[id] end,
		GetSpellLink = function(id)
			if spellLinks[id] then return spellLinks[id] end
			local n = spellNames[id]
			return n and ("[" .. n .. "]") or nil
		end,
	}

	env.C_UnitAuras = {
		GetAuraDataByIndex = function(unit, idx, filter)
			if inCombat then error("Auras cannot be accessed when secret") end
			if unit ~= "player" then return nil end
			return playerAuras[idx]
		end,
		GetAuraDataByAuraInstanceID = function(unit, instID)
			if inCombat then error("Auras cannot be accessed when secret") end
			if unit ~= "player" then return nil end
			for _, a in ipairs(playerAuras) do
				if type(a) == "table" and not IsSecretValue(a) and a.auraInstanceID == instID then
					return a
				end
			end
			return nil
		end,
	}

	env.C_ChatInfo = {
		SendChatMessage = function(msg, chatType, languageID, target)
			sentWhispers[#sentWhispers + 1] = {
				msg = msg,
				chatType = chatType,
				languageID = languageID,
				target = target,
				at = now,
			}
		end,
	}

	env.C_Timer = {
		After = function(delay, fn)
			timers[#timers + 1] = { runAt = now + delay, fn = fn, fired = false }
		end,
	}

	local syncedSettings = {}
	env.Settings = {
		VarType = { Boolean = "boolean", String = "string", Number = "number" },
		RegisterVerticalLayoutCategory = function()
			return { _id = 1, GetID = function() return 1 end }, { AddInitializer = function() end }
		end,
		RegisterAddOnSetting = function(_, _, var, tbl, _, _, default)
			if tbl[var] == nil then tbl[var] = default end
			local obj = {
				SetValue = function(_, v) tbl[var] = v; syncedSettings[var] = v end,
			}
			function obj:SetValueChangedCallback() end
			return obj
		end,
		CreateCheckbox = function() end,
		CreateDropdown = function() end,
		CreateSliderOptions = function() return { SetLabelFormatter = function() end } end,
		CreateSlider = function() end,
		RegisterAddOnCategory = function() end,
		OpenToCategory = function() end,
	}

	setmetatable(env, { __index = _G })
	env._G = env

	local ns = {}
	local files = {
		"Libs/PulseCore.lua",
		"Libs/PulseUI.lua",
		"Locales.lua",
		"Core.lua",
		"Detector.lua",
		"Whisper.lua",
		"Config.lua",
	}
	for _, file in ipairs(files) do
		local chunk, err = loadfile(file, "t", env)
		if not chunk then error("Load failed " .. file .. ": " .. tostring(err)) end
		chunk("ThankPulse", ns)
	end

	local ctrl
	ctrl = {
		env = env,
		ns = ns,
		whispers = sentWhispers,
		printed = printed,
		units = units,
		MakeSecret = MakeSecret,
		Fire = function(ev, ...)
			for _, f in ipairs(frames) do
				if f._events[ev] and f._scripts.OnEvent then
					f._scripts.OnEvent(f, ev, ...)
				end
			end
		end,
		Advance = function(dt)
			now = now + dt
			-- Drain due timers in order (loop handles nested timers)
			local progressed = true
			while progressed do
				progressed = false
				for _, t in ipairs(timers) do
					if not t.fired and t.runAt <= now + 1e-9 then
						t.fired = true
						progressed = true
						t.fn()
					end
				end
			end
		end,
		SetLocale = function(l) locale = l end,
		SetGroup = function(g, r)
			inGroup = g or false
			inRaid = r or false
			ctrl.Fire("GROUP_ROSTER_UPDATE")
		end,
		SetInstance = function(v, t)
			inInstance = v or false
			instType = t or (v and "party" or "none")
		end,
		SetResting = function(v) isResting = v end,
		SetDead = function(v) isDead = v end,
		SetCombat = function(v)
			inCombat = v
			ctrl.Fire(v and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
		end,
		SetAuras = function(list, updateInfo)
			playerAuras = list
			ctrl.Fire("UNIT_AURA", "player", updateInfo)
		end,
		AddBuff = function(aura)
			playerAuras[#playerAuras + 1] = aura
			ctrl.Fire("UNIT_AURA", "player", { addedAuras = { aura } })
		end,
	}

	ctrl.Fire("ADDON_LOADED", "ThankPulse")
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
-- Test Suite
-------------------------------------------------------------------------------

Test("1. Core defaults, /tp slash commands, self-test whisper, and Addon Compartment toggle", function()
	local c = CreateEnv({
		spellNames = { [1126] = "Mark of the Wild" },
		spellLinks = { [1126] = "|cff71d5ff|Hspell:1126|h[Mark of the Wild]|h|r" },
	})
	AssertEq(c.ns.db.enabled, true, "Addon starts enabled")
	AssertEq(c.ns.db.cooldownSeconds, 300, "Default cooldown is 300s")
	AssertEq(c.ns.db.batchSeconds, 2.0, "Default batch window is 2.0s")

	c.env.SlashCmdList.THANKPULSE("off")
	AssertEq(c.ns.db.enabled, false, "/tp off disables addon")
	c.env.SlashCmdList.THANKPULSE("on")
	AssertEq(c.ns.db.enabled, true, "/tp on enables addon")

	c.env.SlashCmdList.THANKPULSE("msg Tyvm for {buff} <3")
	AssertEq(c.ns.db.customMessage, "Tyvm for {buff} <3", "/tp msg sets custom template")

	local beforePrint = #c.printed
	c.env.SlashCmdList.THANKPULSE("test")
	Assert(#c.printed > beforePrint, "/tp test prints preview line")
	Assert(c.printed[#c.printed]:find("Tyvm for ", 1, true) ~= nil, "/tp test renders active custom template")

	c.env.SlashCmdList.THANKPULSE("test whisper")
	AssertEq(#c.whispers, 1, "/tp test whisper sends live WHISPER test to self")
	AssertEq(c.whispers[1].target, "Merlin", "Self-test targets player name")
	AssertEq(c.ns:GetModule("Whisper"):IsOnCooldown("__self_test__", 1000), false, "Self-test does not consume cooldown")

	c.env.SlashCmdList.THANKPULSE("msg reset")
	AssertEq(c.ns.db.customMessage, "", "/tp msg reset clears custom message")

	c.env.SlashCmdList.THANKPULSE("status")
	Assert(c.printed[#c.printed]:find("enabled=true", 1, true) ~= nil, "/tp status reports state")

	c.env.ThankPulse_OnCompartmentClick(nil, "LeftButton")
	AssertEq(c.ns.db.enabled, false, "Compartment Left-Click toggles addon off")
	c.env.ThankPulse_OnCompartmentClick(nil, "LeftButton")
	AssertEq(c.ns.db.enabled, true, "Compartment Left-Click toggles addon back on")
end)

Test("2. Localization templates (enUS, ruRU, deDE, frFR, esES, koKR, zhCN), % safety, and 255-byte limit", function()
	local c = CreateEnv()
	local cases = {
		{ "enUS", "Thanks for [Mark of the Wild]!" },
		{ "ruRU", "Спасибо за [Mark of the Wild]!" },
		{ "deDE", "Danke für [Mark of the Wild]!" },
		{ "frFR", "Merci pour [Mark of the Wild] !" },
		{ "esES", "¡Gracias por [Mark of the Wild]!" },
		{ "koKR", "[Mark of the Wild] 감사합니다!" },
		{ "zhCN", "谢谢你的[Mark of the Wild]！" },
	}
	for _, tc in ipairs(cases) do
		local msg = c.ns.FormatThankMessage({ "[Mark of the Wild]" }, nil, tc[1])
		AssertEq(msg, tc[2], "Locale template matches for " .. tc[1])
	end

	-- %s placeholder and '%' inside buff label must never throw invalid capture/escape error
	local pctMsg = c.ns.FormatThankMessage({ "[100% Buff]" }, "Ty %s!", "enUS")
	AssertEq(pctMsg, "Ty [100% Buff]!", "%s override + '%' literal renders safely")

	-- Player-name placeholders ({player}, {name}, {first}) with Forever surname
	local namedMsg = c.ns.FormatThankMessage({ "[Mark of the Wild]" }, "Thanks {first} ({player}) / {name} for {buff}!", "enUS", "Alden Stormwind")
	AssertEq(namedMsg, "Thanks Alden (Alden Stormwind) / Alden Stormwind for [Mark of the Wild]!", "{player}/{name}/{first} expand with Forever surnames")

	-- Chinese separator uses full-width comma
	local zhMulti = c.ns.FormatThankMessage({ "[A]", "[B]" }, nil, "zhCN")
	AssertEq(zhMulti, "谢谢你的[A]、[B]！", "zhCN joins multiple buffs with '、'")

	-- Very long multi-buff list stays within 255 bytes without cutting a label mid-link
	local huge = {}
	for i = 1, 20 do
		huge[i] = string.format("[Very Long Buff Spell Name #%02d]", i)
	end
	local capped = c.ns.FormatThankMessage(huge, nil, "enUS")
	Assert(#capped <= 255, "Formatted whisper never exceeds 255 bytes (got " .. #capped .. ")")
	Assert(capped:sub(-1) == "!", "Truncating extra buffs keeps template intact")
end)

Test("3. Open-world stranger buff whispers localized [Buff]; ignores self, NPCs, debuffs, and passives", function()
	local c = CreateEnv({
		units = {
			target = { name = "Alden", guid = "Player-1-101" },
			party1 = { name = "ThrallNPC", isPlayer = false, guid = "Creature-0-99" },
			focus = { name = "OrcEnemy", isPlayer = true, isFriend = false, guid = "Player-1-999" },
		},
		spellLinks = { [1126] = "|cff71d5ff|Hspell:1126|h[Mark of the Wild]|h|r" },
	})

	-- Ignored: self buff, debuff, passive (duration=0,exp=0), NPC, hostile
	c.AddBuff({ auraInstanceID = 1, spellId = 1126, name = "Mark of the Wild", isHelpful = true, isFromPlayerOrPlayerPet = true, duration = 1800, expirationTime = 2800, sourceUnit = "player" })
	c.AddBuff({ auraInstanceID = 2, spellId = 999, name = "Weakened Soul", isHarmful = true, isHelpful = false, duration = 15, expirationTime = 1015, sourceUnit = "target" })
	c.AddBuff({ auraInstanceID = 3, spellId = 888, name = "Guild Aura", isHelpful = true, duration = 0, expirationTime = 0, sourceUnit = "target" })
	c.AddBuff({ auraInstanceID = 4, spellId = 777, name = "NPC Blessing", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "party1" })
	c.AddBuff({ auraInstanceID = 5, spellId = 666, name = "Enemy Thing", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "focus" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "Self, debuff, timeless passive, NPC, and hostile auras must not trigger whispers")

	-- Valid open-world friendly player buff
	c.AddBuff({ auraInstanceID = 10, spellId = 1126, name = "Mark of the Wild", isHelpful = true, isFromPlayerOrPlayerPet = false, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	AssertEq(#c.whispers, 0, "Batch timer waits 2.0s before sending")
	c.Advance(2.0)
	AssertEq(#c.whispers, 1, "Whisper fires after 2.0s batch window")
	AssertEq(c.whispers[1].chatType, "WHISPER", "Sends WHISPER chat type")
	AssertEq(c.whispers[1].target, "Alden", "Targets caster Alden")
	AssertEq(c.whispers[1].msg, "Thanks for Mark of the Wild!", "Sends clean localized buff name")
end)

Test("4. Suppresses in party, raid, instances, and optional city filter; leaving party does not back-thank", function()
	local c = CreateEnv({
		units = { target = { name = "Healer", guid = "Player-1-202" } },
		spellLinks = { [1243] = "[Power Word: Fortitude]", [1459] = "[Arcane Intellect]" },
	})

	-- In party -> buff must be suppressed
	c.SetGroup(true, false)
	c.AddBuff({ auraInstanceID = 20, spellId = 1243, name = "Power Word: Fortitude", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "No whisper sent while in a party")

	-- Leave party -> snapshot prevents back-thanking pre-existing party buff!
	c.SetGroup(false, false)
	c.SetAuras(c.env.C_UnitAuras.GetAuraDataByIndex("player", 1) and { c.env.C_UnitAuras.GetAuraDataByIndex("player", 1) } or {}, { isFullUpdate = true })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "Leaving a party does not whisper for buffs received while grouped")

	-- In raid -> suppressed
	c.SetGroup(true, true)
	c.AddBuff({ auraInstanceID = 21, spellId = 1459, name = "Arcane Intellect", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "No whisper sent while in a raid")
	c.SetGroup(false, false)

	-- In instance -> suppressed
	c.SetInstance(true, "party")
	c.AddBuff({ auraInstanceID = 22, spellId = 1459, name = "Arcane Intellect", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "No whisper sent inside instance")
	c.SetInstance(false, "none")

	-- City filter: allowInCities=true allows resting; allowInCities=false blocks resting
	c.SetResting(true)
	c.ns.db.allowInCities = false
	c.AddBuff({ auraInstanceID = 23, spellId = 1459, name = "Arcane Intellect", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "allowInCities=false suppresses whispers in cities/inns")

	c.ns.db.allowInCities = true
	c.AddBuff({ auraInstanceID = 24, spellId = 1243, name = "Power Word: Fortitude", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "allowInCities=true sends whisper while solo in city")
end)

Test("5. Batches rapid multi-buffs from same caster into 1 whisper and enforces 5-minute cooldown", function()
	local c = CreateEnv({
		units = { target = { name = "Priestess", guid = "Player-1-303" } },
		spellLinks = { [1243] = "[Power Word: Fortitude]", [14752] = "[Divine Spirit]", [976] = "[Shadow Protection]" },
	})

	c.AddBuff({ auraInstanceID = 30, spellId = 1243, name = "Power Word: Fortitude", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.Advance(0.5)
	c.AddBuff({ auraInstanceID = 31, spellId = 14752, name = "Divine Spirit", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.Advance(2.0)
	AssertEq(#c.whispers, 1, "Two buffs within 2s batch into a single whisper")
	AssertEq(c.whispers[1].msg, "Thanks for Power Word: Fortitude, Divine Spirit!", "Combined whisper lists both buffs")

	-- Same caster buffs again 10s later -> blocked by 300s cooldown
	c.Advance(10.0)
	c.AddBuff({ auraInstanceID = 32, spellId = 976, name = "Shadow Protection", isHelpful = true, duration = 600, expirationTime = 1612, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "5-minute cooldown prevents repeat whispers to same caster")

	-- After 300s passes, same caster can be thanked again
	c.Advance(300.0)
	c.AddBuff({ auraInstanceID = 33, spellId = 1243, name = "Power Word: Fortitude", isHelpful = true, duration = 1800, expirationTime = 3115, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 2, "Whisper resumes after 300s cooldown expires")
end)

Test("6. Short HoTs/shields (<60s) obey includeShortBuffs toggle", function()
	local c = CreateEnv({
		units = { target = { name = "Druid", guid = "Player-1-404" } },
		spellLinks = { [774] = "[Rejuvenation]", [17] = "[Power Word: Shield]" },
	})
	c.ns.db.includeShortBuffs = false
	c.AddBuff({ auraInstanceID = 40, spellId = 774, name = "Rejuvenation", isHelpful = true, duration = 12, expirationTime = 1012, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "includeShortBuffs=false ignores <60s HoT")

	c.ns.db.includeShortBuffs = true
	c.AddBuff({ auraInstanceID = 41, spellId = 17, name = "Power Word: Shield", isHelpful = true, duration = 30, expirationTime = 1033, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "includeShortBuffs=true thanks for short shield")
end)

Test("7. Guildmates & friends respect thankGuildAndFriends toggle", function()
	local c = CreateEnv({
		units = {
			target = { name = "GuildPal", guid = "Player-1-505", inGuild = true },
			focus = { name = "FriendMage", guid = "Player-1-506", isFriendListed = true },
		},
		spellLinks = { [20217] = "[Blessing of Kings]", [1459] = "[Arcane Intellect]" },
	})
	c.ns.db.thankGuildAndFriends = false
	c.AddBuff({ auraInstanceID = 50, spellId = 20217, name = "Blessing of Kings", isHelpful = true, duration = 600, expirationTime = 1600, sourceUnit = "target" })
	c.AddBuff({ auraInstanceID = 51, spellId = 1459, name = "Arcane Intellect", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "focus" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "thankGuildAndFriends=false skips guildmates and friends")

	c.ns.db.thankGuildAndFriends = true
	c.AddBuff({ auraInstanceID = 52, spellId = 20217, name = "Blessing of Kings", isHelpful = true, duration = 600, expirationTime = 1605, sourceUnit = "target" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "thankGuildAndFriends=true whispers guildmates when solo")
end)

Test("8. Combat secret-value safety & mid-combat buff caught on PLAYER_REGEN_ENABLED", function()
	local c = CreateEnv({
		units = { target = { name = "CombatHelper", guid = "Player-1-606" } },
		spellLinks = { [1126] = "[Mark of the Wild]" },
	})

	-- Secret aura out of combat never throws
	c.AddBuff(c.MakeSecret({}))
	c.AddBuff({
		auraInstanceID = 60,
		spellId = c.MakeSecret(1126),
		name = c.MakeSecret("Mark of the Wild"),
		isHelpful = true,
		duration = 1800,
		expirationTime = 2800,
		sourceUnit = "target",
	})
	AssertEq(c.ns.db.lastError, nil, "Secret auras produce zero Lua errors")

	-- Enter combat -> friendly casts Mark of the Wild -> combat ends -> caught on PLAYER_REGEN_ENABLED
	c.SetCombat(true)
	table.insert(c.env.C_UnitAuras.GetAuraDataByIndex and {} or {}, 1) -- no-op
	c.Fire("UNIT_AURA", "player", c.MakeSecret({}))
	c.Advance(2.0)
	AssertEq(#c.whispers, 0, "Nothing processed during combat while auras are secret")

	-- Simulate aura present once combat ends (PLAYER_REGEN_ENABLED fires in SetCombat(false))
	local midCombatBuff = {
		auraInstanceID = 61,
		spellId = 1126,
		name = "Mark of the Wild",
		isHelpful = true,
		isFromPlayerOrPlayerPet = false,
		duration = 1800,
		expirationTime = 1002 + 1798,
		sourceUnit = "target",
	}
	-- Update playerAuras silently before leaving combat
	c.SetAuras({ midCombatBuff }, nil) -- inside combat, Detector skips UNIT_AURA safely!
	c.SetCombat(false)
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "Buff applied mid-combat triggers thank-you whisper on combat exit")
	AssertEq(c.whispers[1].target, "CombatHelper", "Post-combat whisper targets mid-combat buffer")
end)

Test("9. Fallback cast witness via UNIT_SPELLCAST_SUCCEEDED on nameplate when sourceUnit is nil", function()
	local c = CreateEnv({
		units = {
			nameplate1 = { name = "KindStranger", guid = "Player-1-707" },
			nameplate2 = { name = "OtherMage", guid = "Player-1-708" },
		},
		spellLinks = { [1459] = "[Arcane Intellect]", [1243] = "[Power Word: Fortitude]" },
	})

	-- Unambiguous cast witness: nameplate1 casts Arcane Intellect, then aura lands with sourceUnit=nil
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "nameplate1", "Cast-1", 1459)
	c.Advance(0.1)
	c.AddBuff({ auraInstanceID = 70, spellId = 1459, name = "Arcane Intellect", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = nil })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "Unambiguous cast witness identifies caster when sourceUnit is nil")
	AssertEq(c.whispers[1].target, "KindStranger", "Targets nameplate1 witness")

	-- Ambiguous: two different players cast the same spell within 1.5s -> must NOT guess
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "nameplate1", "Cast-2", 1243)
	c.Fire("UNIT_SPELLCAST_SUCCEEDED", "nameplate2", "Cast-3", 1243)
	c.Advance(0.1)
	c.AddBuff({ auraInstanceID = 71, spellId = 1243, name = "Power Word: Fortitude", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = nil })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "Ambiguous cast witnesses skip whispering rather than thanking the wrong person")
end)

Test("10. Forever surnames, cross-realm targets, and end-to-end Russian (ruRU) client flow", function()
	local c = CreateEnv({
		locale = "ruRU",
		playerName = "Артас Менетил",
		playerRealm = "Plaguewood",
		units = {
			target = { name = "Алден Штормградский", realm = "Plaguewood", guid = "Player-1-808" },
			focus = { name = "Джайна Праудмур", realm = "Shadowsong", guid = "Player-2-809" },
		},
		spellNames = { [1126] = "Знак дикой природы", [1459] = "Чародейский интеллект" },
		spellLinks = {
			[1126] = "|cff71d5ff|Hspell:1126|h[Знак дикой природы]|h|r",
			[1459] = "|cff71d5ff|Hspell:1459|h[Чародейский интеллект]|h|r",
		},
	})

	-- Same-realm Forever surname (space preserved, no redundant realm suffix)
	c.AddBuff({ auraInstanceID = 80, spellId = 1126, name = "Знак дикой природы", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.Advance(2.5)
	AssertEq(c.whispers[1].target, "Алден Штормградский", "Preserves Forever full surname on same realm")
	AssertEq(c.whispers[1].msg, "Спасибо за Знак дикой природы!", "Sends full Russian thank-you + localized buff name")

	-- Cross-realm player includes Name-Realm target + custom {first} placeholder in Russian
	c.ns.db.customMessage = "Спасибо, {first}, за {buff}!"
	c.AddBuff({ auraInstanceID = 81, spellId = 1459, name = "Чародейский интеллект", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "focus" })
	c.Advance(2.5)
	AssertEq(c.whispers[2].target, "Джайна Праудмур-Shadowsong", "Appends -Realm for cross-realm caster")
	AssertEq(c.whispers[2].msg, "Спасибо, Джайна, за Чародейский интеллект!", "Cross-realm whisper uses {first} and localized Russian buff name")
end)

Test("11. Forever 16001 quirk: accepts stranger buffs even with isFromPlayerOrPlayerPet=true + ChatFrame2 witness", function()
	local c = CreateEnv({
		units = {
			target = { name = "Druidfriend", guid = "Player-1-900" },
		},
		spellLinks = {
			[8907] = "[Mark of the Wild]",
			[9756] = "[Thorns]",
			[1243] = "[Power Word: Fortitude]",
		},
	})

	-- Mirror live Thunder Bluff capture: stranger Mark of the Wild (8907) & Thorns (9756) BOTH report isFromPlayerOrPlayerPet=true!
	-- Meanwhile self Blessing of Kings (20217) has sourceUnit="player" -> must be ignored.
	c.AddBuff({ auraInstanceID = 90, spellId = 20217, name = "Blessing of Kings", isHelpful = true, isFromPlayerOrPlayerPet = true, duration = 600, expirationTime = 1600, sourceUnit = "player" })
	c.AddBuff({ auraInstanceID = 91, spellId = 8907, name = "Mark of the Wild", isHelpful = true, isFromPlayerOrPlayerPet = true, duration = 1800, expirationTime = 2800, sourceUnit = "target" })
	c.AddBuff({ auraInstanceID = 92, spellId = 9756, name = "Thorns", isHelpful = true, isFromPlayerOrPlayerPet = true, duration = 600, expirationTime = 1600, sourceUnit = "target" })
	c.Advance(2.5)
	AssertEq(#c.whispers, 1, "Forever 16001 stranger buffs batch into 1 whisper despite isFromPlayerOrPlayerPet=true")
	AssertEq(c.whispers[1].target, "Druidfriend", "Targets Druidfriend")
	AssertEq(c.whispers[1].msg, "Thanks for Mark of the Wild, Thorns!", "Combines Mark of the Wild and Thorns; ignores self Kings")

	-- ChatFrame2 Combat Log hyperlink witness when untargeted stranger buffs with sourceUnit=nil
	c.env.ChatFrame2:AddMessage("|Hunit:Player-1-999:Alden Stormwind|hAlden Stormwind|h casts |Hspell:1243:0|h[Power Word: Fortitude]|h on you.")
	c.Advance(0.1)
	c.AddBuff({ auraInstanceID = 93, spellId = 1243, name = "Power Word: Fortitude", isHelpful = true, isFromPlayerOrPlayerPet = true, duration = 1800, expirationTime = 2800, sourceUnit = nil })
	c.Advance(2.5)
	AssertEq(#c.whispers, 2, "ChatFrame2 hyperlink witness resolves untargeted stranger when sourceUnit is nil")
	AssertEq(c.whispers[2].target, "Alden Stormwind", "Targets ChatFrame2 caster Alden Stormwind")
	AssertEq(c.whispers[2].msg, "Thanks for Power Word: Fortitude!", "Sends Fortitude thank-you to untargeted stranger")
end)

Test("12. Optional allowInGroups toggle enables thanking in party, raid, and dungeons while excluding Battlegrounds/Arenas", function()
	local c = CreateEnv({
		playerRealm = "ForeverRealm",
		units = {
			party1 = { name = "DungeonPriest", realm = "ForeverRealm", guid = "Player-1-950" },
			raid5 = { name = "BgDruid", realm = "OtherRealm", guid = "Player-2-951" },
		},
		spellLinks = {
			[1243] = "[Power Word: Fortitude]",
			[1126] = "[Mark of the Wild]",
		},
	})

	-- Default: allowInGroups=false -> suppressed in party, dungeon, and BG
	c.SetGroup(true, false)
	c.SetInstance(true, "party")
	c.AddBuff({ auraInstanceID = 100, spellId = 1243, name = "Power Word: Fortitude", isHelpful = true, duration = 1800, expirationTime = 2800, sourceUnit = "party1" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "Suppressed in party/dungeon by default")

	-- Enable allowInGroups -> dungeon party1 buff triggers whisper; passive still ignored
	c.ns.db.allowInGroups = true
	c.AddBuff({ auraInstanceID = 101, spellId = 9999, name = "Party Passive", isHelpful = true, duration = 0, expirationTime = 0, sourceUnit = "party1" })
	c.AddBuff({ auraInstanceID = 102, spellId = 1243, name = "Power Word: Fortitude", isHelpful = true, duration = 1800, expirationTime = 2805, sourceUnit = "party1" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "allowInGroups=true enables whisper in dungeon party")
	AssertEq(c.whispers[1].target, "DungeonPriest", "Targets party1 inside dungeon")

	-- Battlegrounds/Arenas stay blocked even with allowInGroups=true (PvPMatch secret aura lockdown)
	c.SetGroup(true, true)
	c.SetInstance(true, "pvp")
	c.AddBuff({ auraInstanceID = 103, spellId = 1126, name = "Mark of the Wild", isHelpful = true, duration = 1800, expirationTime = 2810, sourceUnit = "raid5" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "Battlegrounds remain excluded even with allowInGroups=true")

	c.SetInstance(true, "arena")
	c.AddBuff({ auraInstanceID = 104, spellId = 1126, name = "Mark of the Wild", isHelpful = true, duration = 1800, expirationTime = 2815, sourceUnit = "raid5" })
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "Arenas remain excluded even with allowInGroups=true")
end)

Test("13. Deferred resolution: buff arriving with sourceUnit=nil resolves on mouseover/target/nameplate within 15s, expires after 15s, and clears on group disband", function()
	local c = CreateEnv({
		units = {
			mouseover = { name = "KindPaladin", guid = "Player-1-960" },
			target = { name = "LateTarget", guid = "Player-1-961" },
		},
		spellLinks = {
			[19742] = "[Blessing of Wisdom]",
			[1126] = "[Mark of the Wild]",
			[467] = "[Thorns]",
		},
	})

	-- 1. Fresh Blessing of Wisdom arrives with sourceUnit=nil -> stored as pendingUnknown, no whisper yet
	local wisdom = { auraInstanceID = 110, spellId = 19742, name = "Blessing of Wisdom", isHelpful = true, duration = 300, expirationTime = 1300, sourceUnit = nil }
	c.AddBuff(wisdom)
	c.Advance(3.0)
	AssertEq(#c.whispers, 0, "Pending buff does not whisper before caster token appears")

	-- Player mouses over KindPaladin within 15s -> aura.sourceUnit becomes "mouseover" -> resolves & whispers!
	wisdom.sourceUnit = "mouseover"
	c.Fire("UPDATE_MOUSEOVER_UNIT")
	c.Advance(2.0)
	AssertEq(#c.whispers, 1, "Mouseover within 15s resolves pending buff and sends whisper")
	AssertEq(c.whispers[1].target, "KindPaladin", "Targets mouseover KindPaladin")
	AssertEq(c.whispers[1].msg, "Thanks for Blessing of Wisdom!", "Sends Blessing of Wisdom thank-you")

	-- 2. Pending buff that ages > 15s expires and does NOT whisper later
	local motw = { auraInstanceID = 111, spellId = 1126, name = "Mark of the Wild", isHelpful = true, duration = 1800, expirationTime = 1005 + 1800, sourceUnit = nil }
	c.AddBuff(motw)
	c.Advance(16.0)
	motw.sourceUnit = "target"
	c.Fire("PLAYER_TARGET_CHANGED")
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "Pending buff older than 15s expires cleanly without whispering")

	-- 3. Group change (disband) clears pendingUnknown so old group/BG buffs aren't thanked later
	local thorns = { auraInstanceID = 112, spellId = 467, name = "Thorns", isHelpful = true, duration = 600, expirationTime = 1021 + 600, sourceUnit = nil }
	c.AddBuff(thorns)
	c.SetGroup(false, false)
	thorns.sourceUnit = "target"
	c.Fire("PLAYER_TARGET_CHANGED")
	c.Advance(3.0)
	AssertEq(#c.whispers, 1, "GROUP_ROSTER_UPDATE clears pendingUnknown so disbanded group buffs never resolve later")
end)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
	os.exit(1)
end
