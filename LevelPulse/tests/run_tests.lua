-- Offline unit & integration test suite for LevelPulse (WoW: Forever 16001)
-- Not listed in LevelPulse.toc; executed automatically by wow-forever-mcp validate_addon.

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
	local wallNow = math.floor(now)
	local inCombat = opts.inCombat or false
	local playerLevel = opts.playerLevel or 26
	local curXP = opts.xp or 5000
	local maxXP = opts.maxXP or 20000
	local restedXP = opts.restedXP or 2000
	local isResting = opts.isResting or false
	local isMounted = opts.isMounted or false
	local onTaxi = opts.onTaxi or false
	local isAFK = opts.isAFK or false
	local outdoors = opts.outdoors ~= false
	local inInstance = opts.inInstance or false
	local dead = opts.dead or false
	local playerAuras = opts.playerAuras or {}
	local bagItems = opts.bagItems or {} -- { [bag] = { [slot] = { itemID=..., count=..., name=..., minLevel=..., itemLevel=..., sellPrice=..., tooltip=... } } }
	local knownSpells = opts.knownSpells or {}
	local hasWeaponEnchant = opts.hasWeaponEnchant or false
	local weaponEnchantMs = opts.weaponEnchantMs or 0
	local mainHandID = opts.mainHandID or 268484
	local playerClass = opts.playerClass or "PALADIN"
	local playerClassName = opts.playerClassName or "Paladin"

	local function MakeSecret(v)
		return setmetatable({ __secret = true, val = v }, {
			__tostring = function() error("secret value converted to string") end,
		})
	end
	local function IsSecretValue(v)
		return type(v) == "table" and rawget(v, "__secret") == true
	end

	local itemCatalog = {}
	if opts.itemCatalog then
		for id, item in pairs(opts.itemCatalog) do
			itemCatalog[id] = item
		end
	end
	for b, slots in pairs(bagItems) do
		for s, item in pairs(slots) do
			itemCatalog[item.itemID] = item
		end
	end

	local frames = {}
	local soundsPlayed = {}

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
		function r:SetWidth(w) self._w = w end
		function r:SetHeight(h) self._h = h end
		function r:GetWidth() return self._w or 0 end
		function r:GetHeight() return self._h or 0 end
		function r:SetColorTexture() end
		function r:SetGradient() end
		function r:SetTexture(t) self._tex = t end
		function r:GetTexture() return self._tex end
		function r:SetTexCoord() end
		function r:SetVertexColor() end
		function r:SetBlendMode() end
		function r:SetAlpha(a) self._alpha = a end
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

	local function MakeFrame()
		local f = MakeRegion()
		f._events = {}
		f._scripts = {}
		f._hooks = {}
		f._attrs = {}
		f._level = 5
		function f:RegisterEvent(ev) self._events[ev] = true end
		function f:UnregisterEvent(ev) self._events[ev] = nil end
		function f:SetScript(k, fn) self._scripts[k] = fn end
		function f:HookScript(k, fn)
			self._hooks[k] = self._hooks[k] or {}
			table.insert(self._hooks[k], fn)
		end
		function f:FireHook(k, ...)
			for _, fn in ipairs(self._hooks[k] or {}) do fn(self, ...) end
		end
		function f:CreateTexture() return MakeRegion() end
		function f:CreateFontString(_, _, inherits)
			if inherits ~= nil and type(inherits) ~= "string" then
				error("bad argument #3 to 'CreateFontString' (string expected, got " .. type(inherits) .. ")")
			end
			local fs = MakeRegion()
			function fs:SetFontObject() end
			return fs
		end
		function f:SetBackdrop() end
		function f:SetBackdropColor() end
		function f:SetBackdropBorderColor() end
		function f:SetMovable() end
		function f:EnableMouse(v) self._mouse = v end
		function f:IsMouseEnabled() return self._mouse == true end
		function f:RegisterForDrag() end
		function f:RegisterForClicks(...) self._clicks = { ... } end
		function f:SetClampedToScreen() end
		function f:SetFrameStrata(s) self._strata = s end
		function f:GetFrameStrata() return self._strata or "MEDIUM" end
		function f:SetFrameLevel(l) self._level = l end
		function f:GetFrameLevel() return self._level end
		function f:SetScale(s) self._scale = s end
		function f:GetScale() return self._scale or 1 end
		function f:StartMoving() end
		function f:StopMovingOrSizing() end
		function f:SetStatusBarTexture() end
		function f:SetStatusBarColor() end
		function f:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi end
		function f:SetValue(v) self._val = v end
		function f:SetAutoFocus() end
		function f:SetFontObject() end
		function f:SetTextInsets() end
		function f:HighlightText() self._highlighted = true end
		function f:SetFocus() self._focused = true end
		function f:ClearFocus() self._focused = false end
		function f:Insert(t) self._text = (self._text or "") .. tostring(t) end
		function f:SetNormalTexture() end
		function f:SetPushedTexture() end
		function f:SetDisabledTexture() end
		function f:SetHighlightTexture() end
		function f:Click(btn)
			if self._scripts.OnClick then self._scripts.OnClick(self, btn or "LeftButton") end
		end
		function f:SetAttribute(k, v)
			if inCombat then error("SetAttribute blocked in combat lockdown!") end
			self._attrs[k] = v
		end
		function f:GetAttribute(k) return self._attrs[k] end
		function f:GetParent() return self._parent end
		frames[#frames + 1] = f
		return f
	end

	local env = {
		WOW_PROJECT_ID = 18,
		WOW_PROJECT_CAMELOT = 18,
		NUM_BAG_SLOTS = 4,
		SOUNDKIT = { READY_CHECK = 8960, IG_MAINMENU_OPTION_CHECKBOX_ON = 856, ALARM_CLOCK_WARNING_3 = 12867 },
		SlashCmdList = {},
		UIParent = MakeFrame(),
		GameTooltip = {
			SetOwner = function() end,
			AddLine = function() end,
			Show = function() end,
			Hide = function() end,
		},
		LevelPulseDB = opts.savedDB,
		LevelPulseCharDB = opts.savedCharDB,
	}
	if opts.globals then
		for k, v in pairs(opts.globals) do
			env[k] = v
		end
	end

	function env.strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	function env.date() return "2026-11-26 23:30:00" end
	function env.GetTime() return now end
	function env.time() return wallNow end
	function env.InCombatLockdown() return inCombat end
	function env.issecretvalue(v) return IsSecretValue(v) end
	function env.issecrettable(v) return IsSecretValue(v) end
	function env.print() end
	function env.PlaySound(kit) soundsPlayed[#soundsPlayed + 1] = kit end
	function env.RegisterStateDriver() end
	function env.CreateFont(name)
		local fo = {
			_name = name,
			SetFont = function() end,
			SetTextColor = function() end,
			SetShadowOffset = function() end,
			SetShadowColor = function() end,
		}
		if name then env[name] = fo end
		return fo
	end
	function env.CreateFrame(_, _, parent)
		local f = MakeFrame()
		f._parent = parent
		return f
	end

	function env.UnitLevel() return playerLevel end
	function env.UnitClass() return playerClassName, playerClass, 2 end
	function env.UnitXP() return curXP end
	function env.UnitXPMax() return maxXP end
	function env.GetXPExhaustion() return restedXP end
	function env.IsResting() return isResting end
	function env.IsMounted() return isMounted end
	function env.UnitOnTaxi() return onTaxi end
	function env.UnitIsAFK() return isAFK end
	function env.IsOutdoors() return outdoors end
	function env.UnitIsDeadOrGhost() return dead end
	function env.IsInInstance() return inInstance, inInstance and "party" or "none" end
	function env.GetInventoryItemID(_, slot) return slot == 16 and mainHandID or nil end
	function env.GetWeaponEnchantInfo() return hasWeaponEnchant, weaponEnchantMs end

	env.C_UnitAuras = {
		GetAuraDataByIndex = function(unit, idx)
			if inCombat then error("Auras cannot be accessed when secret") end
			if unit == "player" then return playerAuras[idx] end
			return nil
		end,
	}

	env.C_Container = {
		GetContainerNumSlots = function(bag)
			return bag == 0 and 16 or 0
		end,
		GetContainerItemInfo = function(bag, slot)
			local it = bagItems[bag] and bagItems[bag][slot]
			if not it then return nil end
			return {
				itemID = it.itemID,
				stackCount = it.count or 1,
				iconFileID = it.icon or "tex:item",
				hyperlink = "item:" .. tostring(it.itemID),
			}
		end,
	}

	env.C_Item = {
		GetItemInfo = function(itemID)
			local it = itemCatalog[itemID]
			if not it then return nil end
			return it.name, it.link or "link", 1, it.itemLevel or 10, it.minLevel or 0, "Consumable", "Food & Drink", 20, "", it.icon or "tex:food", it.sellPrice or 10, it.classID or 0, it.subClassID or 0
		end,
		GetItemSpell = function(itemID)
			local it = itemCatalog[itemID]
			if not it or not it.itemSpellID then return nil end
			return it.itemSpellName or "Spell", it.itemSpellID
		end,
		GetItemCooldown = function(itemID)
			local it = itemCatalog[itemID]
			if it and it.cdRemaining and it.cdRemaining > 0 then
				return now - 5, it.cdRemaining + 5, 1
			end
			return 0, 0, 1
		end,
	}

	env.C_TooltipInfo = {
		GetBagItem = function(bag, slot)
			local it = bagItems[bag] and bagItems[bag][slot]
			if not it or not it.tooltip then return nil end
			local lines = {}
			for _, l in ipairs(it.tooltip) do lines[#lines + 1] = { leftText = l } end
			return { lines = lines }
		end,
		GetUnitBuff = function(unit, idx)
			if inCombat then error("Tooltips cannot be accessed when secret") end
			if unit ~= "player" then return nil end
			local aura = playerAuras[idx]
			if not aura or not aura.tooltip then return nil end
			local lines = {}
			for _, l in ipairs(aura.tooltip) do lines[#lines + 1] = { leftText = l } end
			return { lines = lines }
		end,
	}

	local spellById = opts.spellById or {}
	env.C_Spell = {
		GetSpellIDForSpellIdentifier = function(name) return knownSpells[name] end,
		GetSpellInfo = function(id) return spellById[id] and { name = spellById[id] } or nil end,
		GetSpellName = function(id) return spellById[id] end,
		GetSpellTexture = function(name) return "tex:" .. tostring(name) end,
		IsSpellUsable = function(name) return knownSpells[name] ~= nil end,
		GetSpellCooldown = function() return { startTime = 0, duration = 0 } end,
	}
	env.C_SpellBook = {
		IsSpellKnown = function(id)
			for _, kid in pairs(knownSpells) do
				if kid == id then return true end
			end
			return false
		end,
	}

	env.Settings = {
		VarType = { Boolean = "boolean", String = "string", Number = "number" },
		RegisterVerticalLayoutCategory = function()
			return { _id = 1, GetID = function() return 1 end }, { AddInitializer = function() end }
		end,
		RegisterAddOnSetting = function(_, _, var, tbl, _, _, default)
			if tbl[var] == nil then tbl[var] = default end
			return { SetValueChangedCallback = function() end }
		end,
		CreateCheckbox = function() end,
		CreateDropdown = function() end,
		CreateControlTextContainer = function()
			return { Add = function() end, GetData = function() return {} end }
		end,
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
		"Core.lua",
		"UITheme.lua",
		"Telemetry.lua",
		"FoodGuide.lua",
		"Scanner.lua",
		"Advisor.lua",
		"UI.lua",
		"Config.lua",
	}
	for _, file in ipairs(files) do
		local chunk, err = loadfile(file, "t", env)
		if not chunk then error("Load failed " .. file .. ": " .. tostring(err)) end
		chunk("LevelPulse", ns)
	end

	local ctrl
	ctrl = {
		env = env,
		ns = ns,
		sounds = soundsPlayed,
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
			wallNow = wallNow + math.floor(dt)
		end,
		SetCombat = function(v)
			inCombat = v
			ctrl.Fire(v and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
		end,
		SetAuras = function(list, silent)
			playerAuras = list
			if not inCombat and not silent then ctrl.Fire("UNIT_AURA", "player") end
		end,
		SetResting = function(v) isResting = v; ctrl.Fire("PLAYER_UPDATE_RESTING") end,
		SetMounted = function(v) isMounted = v; ctrl.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") end,
		SetTaxi = function(v) onTaxi = v end,
		SetAFK = function(v) isAFK = v; ctrl.Fire("PLAYER_FLAGS_CHANGED") end,
		SetInstance = function(v) inInstance = v end,
		SetXP = function(x, m, r)
			curXP = x
			if m then maxXP = m end
			if r then restedXP = r end
			ctrl.Fire("PLAYER_XP_UPDATE")
		end,
	}

	ctrl.Fire("ADDON_LOADED", "LevelPulse")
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

Test("1. Food scanner skips plain bread, picks best usable Well Fed food, and supports cheapest mode", function()
	local c = CreateEnv({
		playerLevel = 26,
		bagItems = {
			[0] = {
				[1] = { itemID = 4541, name = "Tough Hunk of Bread", minLevel = 1, itemLevel = 5, sellPrice = 1, count = 10,
					tooltip = { "Use: Restores 61 health over 18 sec. Must remain seated while eating." } },
				[2] = { itemID = 5476, name = "Brilliant Smallfish", minLevel = 1, itemLevel = 5, sellPrice = 2, count = 18,
					tooltip = { "Use: Restores 61 health over 18 sec. Grants 5% increased experience from killing monsters (Well Fed)." } },
				[3] = { itemID = 12210, name = "Roast Raptor", minLevel = 25, itemLevel = 35, sellPrice = 50, count = 6,
					tooltip = { "Use: Restores 874 health over 27 sec. If you spend at least 10 seconds eating you will become well fed." } },
				[4] = { itemID = 13928, name = "Grilled Squid", minLevel = 35, itemLevel = 45, sellPrice = 80, count = 5,
					tooltip = { "Use: Restores 874 health. If you spend at least 10 seconds eating you will become well fed." } },
			},
		},
	})
	local ui = c.ns:GetModule("UI")
	local adv = c.ns:GetModule("Advisor")

	-- Default mode = "best": skips lvl 35 Grilled Squid (player is lvl 26) & skips plain bread -> picks Roast Raptor!
	local act = adv:Evaluate()
	AssertEq(act.key, "food", "Should prompt Well Fed food")
	AssertEq(act.title, "Roast Raptor", "Best mode must select highest usable Well Fed food (Roast Raptor)")
	ui:Refresh()
	AssertEq(ui.isExpanded, true, "HUD must expand to show 1-Click food icon")
	AssertEq(ui.clickBtn:GetAttribute("type1"), "item", "Secure button must bind type1='item'")
	AssertEq(ui.clickBtn:GetAttribute("item1"), "0 3", "Secure button must target Roast Raptor bag=0 slot=3 for C_Container.UseContainerItem")

	-- Switch to "cheapest" mode -> selects Brilliant Smallfish (sellPrice=2, x18)
	c.ns.db.foodMode = "cheapest"
	local actCheap = adv:Evaluate()
	AssertEq(actCheap.title, "Brilliant Smallfish", "Cheapest mode must select lowest sellPrice Well Fed food")
end)

Test("2. Smart Context suppresses food/bag nags in Inns, Mounted, and Taxi, EXCEPT opportunistic Campfire Nearby!", function()
	local c = CreateEnv({
		isResting = true,
		bagItems = {
			[0] = {
				[1] = { itemID = 5476, name = "Brilliant Smallfish", minLevel = 1, itemLevel = 5, sellPrice = 2, count = 5,
					tooltip = { "Well Fed: +5% experience" } },
				[2] = { itemID = 216645, name = "Cozy Sleeping Bag", minLevel = 14, itemLevel = 20, count = 1 },
			},
		},
	})
	local adv = c.ns:GetModule("Advisor")
	AssertEq(adv:Evaluate(), nil, "In a Resting Inn/City, Smart Context must suppress consumable prompts")

	-- Leave Inn, mount up -> still suppressed while mounted
	c.SetResting(false)
	c.SetMounted(true)
	AssertEq(adv:Evaluate(), nil, "While mounted, Smart Context must suppress consumable prompts")

	-- Dismount outdoors near an active Campfire Nearby (1283391) -> Campfire /sit takes #1 priority even over missing food!
	c.SetMounted(false)
	c.SetAuras({ { name = "Campfire Nearby", spellId = 1283391, expirationTime = 0 } })
	local act = adv:Evaluate()
	AssertEq(act.key, "campfire_sit", "Campfire Nearby must take #1 priority when unmounted")
	AssertEq(act.kind, "macro", "Campfire Nearby binds a macro action")
	AssertEq(act.macrotext, "/sit", "Campfire Nearby 1-Click macro must execute /sit")

	-- Flight path (Taxi) suppresses everything including Campfire
	c.SetTaxi(true)
	AssertEq(adv:Evaluate(), nil, "Taxi flight path must suppress all prompts")
end)

Test("3. Priority Queue & Dungeon Isolation: Dungeons suggest Well Fed food, never Sleeping Bag or Place Campfire", function()
	local c = CreateEnv({
		inInstance = true,
		knownSpells = { ["Basic Campfire"] = 818 },
		bagItems = {
			[0] = {
				[1] = { itemID = 5476, name = "Brilliant Smallfish", minLevel = 1, itemLevel = 5, sellPrice = 2, count = 5,
					tooltip = { "Well Fed: +5% experience" } },
				[2] = { itemID = 216645, name = "Cozy Sleeping Bag", minLevel = 14, itemLevel = 20, count = 1 },
			},
		},
	})
	local adv = c.ns:GetModule("Advisor")
	-- 1. Without Well Fed inside dungeon -> suggests Food!
	AssertEq(adv:Evaluate().key, "food", "Inside dungeon, Well Fed food (+5% XP) must still be suggested")

	-- 2. Gain Well Fed inside dungeon -> must NOT suggest Cozy Sleeping Bag or Basic Campfire inside instance!
	c.SetAuras({ { name = "Well Fed", spellId = 19705, expirationTime = c.env.GetTime() + 900 } })
	AssertEq(adv:Evaluate(), nil, "Inside dungeon with Well Fed up, must NOT suggest Sleeping Bag or placing Campfire")

	-- 3. Step outside into Open World -> now suggests Cozy Sleeping Bag (3) -> then Basic Campfire (4)!
	c.SetInstance(false)
	AssertEq(adv:Evaluate().key, "sleeping_bag", "In Open World, Cozy Sleeping Bag prompts when < 3/3")

	c.SetAuras({
		{ name = "Well Fed", spellId = 19705, expirationTime = c.env.GetTime() + 900 },
		{ name = "Well-Rested", spellId = 436586, applications = 3, expirationTime = c.env.GetTime() + 7200 },
	})
	local campAct = adv:Evaluate()
	AssertEq(campAct.key, "campfire_place", "With Food & 3/3 Bag active outdoors, suggests placing Basic Campfire")
	AssertEq(campAct.spellName, "Basic Campfire", "Uses known Basic Campfire spell")
end)

Test("4. Eating, Camping, and 3/3 Sleeping Bag completion chimes + Adaptive Pill collapse", function()
	local c = CreateEnv({
		bagItems = {
			[0] = {
				[1] = { itemID = 5476, name = "Brilliant Smallfish", minLevel = 1, itemLevel = 5, sellPrice = 2, count = 5,
					tooltip = { "Well Fed: +5% experience" } },
				[2] = { itemID = 216645, name = "Cozy Sleeping Bag", minLevel = 14, itemLevel = 20, count = 1 },
			},
		},
	})
	local ui = c.ns:GetModule("UI")
	local adv = c.ns:GetModule("Advisor")
	ui:Refresh()

	-- Click to eat food -> enters live 10s eating channel
	ui.clickBtn:FireHook("PreClick", "LeftButton")
	c.Advance(4.0)
	local ch = adv:Evaluate()
	AssertEq(ch.kind, "channel", "Clicking food starts live eating countdown")
	Assert(ch.progress > 0.35 and ch.progress < 0.45, "Eating progress bar reflects 4/10s")

	-- Well Fed lands -> fires Ready Chime!
	local beforeSounds = #c.sounds
	c.SetAuras({ { name = "Well Fed", spellId = 19705, expirationTime = c.env.GetTime() + 900 } })
	ui:Refresh()
	AssertEq(#c.sounds, beforeSounds + 1, "Ready chime must play once when Well Fed lands")

	-- Advance past 3s celebration flash, build Sleeping Bag 2/3 -> 3/3 -> chime, then advance 4s -> Compact Pill (+8% XP)!
	c.Advance(4.0)
	c.SetAuras({
		{ name = "Well Fed", spellId = 19705, expirationTime = c.env.GetTime() + 900 },
		{ name = "Well-Rested", spellId = 436586, applications = 2, expirationTime = c.env.GetTime() + 7200 },
	})
	ui:Refresh()
	local beforeBagSound = #c.sounds
	c.SetAuras({
		{ name = "Well Fed", spellId = 19705, expirationTime = c.env.GetTime() + 900 },
		{ name = "Well-Rested", spellId = 436586, applications = 3, expirationTime = c.env.GetTime() + 7200 },
		{ name = "Camp Chair", spellId = 1290001, expirationTime = c.env.GetTime() + 3600 },
	})
	ui:Refresh()
	AssertEq(#c.sounds, beforeBagSound + 1, "Reaching 3/3 Well-Rested from 2/3 must play completion chime")
	c.Advance(4.0)
	ui:Refresh()
	AssertEq(c.ns:GetModule("Scanner"):GetActiveXPBonusPercent(), 8, "5% Well Fed + 3% Well-Rested = +8% XP")
	AssertEq(ui.isExpanded, false, "When fully buffed, HUD must collapse into Compact Telemetry Pill")
	Assert(ui.topLine:GetText():find("%+8%% XP") ~= nil, "Compact Pill top line must display +8% XP")
end)

Test("5. Right-click Snooze skips current reminder once (debounced) and advances to next buff", function()
	local c = CreateEnv({
		bagItems = {
			[0] = {
				[1] = { itemID = 5476, name = "Brilliant Smallfish", minLevel = 1, itemLevel = 5, sellPrice = 2, count = 5,
					tooltip = { "Well Fed: +5% experience" } },
				[2] = { itemID = 216645, name = "Cozy Sleeping Bag", minLevel = 14, itemLevel = 20, count = 1 },
			},
		},
	})
	local ui = c.ns:GetModule("UI")
	local adv = c.ns:GetModule("Advisor")
	ui:Refresh()
	AssertEq(adv.current.key, "food", "Starts on food")

	-- Simulate AnyDown + AnyUp firing PostClick twice rapidly on RightButton: must only snooze food ( NOT sleeping_bag too! )
	ui.clickBtn:FireHook("PostClick", "RightButton")
	ui.clickBtn:FireHook("PostClick", "RightButton")
	AssertEq(adv:IsSnoozed("food"), true, "Food must be snoozed for 15m")
	AssertEq(adv:IsSnoozed("sleeping_bag"), false, "Debounce must prevent double-snoozing Sleeping Bag")
	AssertEq(adv.current.key, "sleeping_bag", "HUD immediately advances to Cozy Sleeping Bag")

	-- Slash /lp unsnooze restores food
	c.env.SlashCmdList.LEVELPULSE("unsnooze")
	AssertEq(adv:Evaluate().key, "food", "/lp unsnooze restores snoozed food reminder")
end)

Test("6. Combat Lockdown & Secret Auras safety: zero taint, clickBtn parented to UIParent, XP/hr & ETA accurate", function()
	local c = CreateEnv({
		xp = 5000,
		maxXP = 20000,
		restedXP = 5000,
		bagItems = {
			[0] = {
				[1] = { itemID = 5476, name = "Brilliant Smallfish", minLevel = 1, itemLevel = 5, sellPrice = 2, count = 5,
					tooltip = { "Well Fed: +5% experience" } },
			},
		},
	})
	local ui = c.ns:GetModule("UI")
	local tel = c.ns:GetModule("Telemetry")
	AssertEq(ui.clickBtn:GetParent(), c.env.UIParent, "clickBtn must parent to UIParent to prevent combat taint")

	-- Gain 3000 XP over 300 active seconds (5 minutes, 2 events past 60s warmup) -> 36,000 XP/hr, remaining 12,000 XP -> ETA 1200s (20m)
	c.Fire("PLAYER_STARTED_MOVING")
	c.Advance(150)
	c.SetXP(6500, 20000, 3500)
	c.Advance(150)
	c.SetXP(8000, 20000, 2000)
	AssertEq(tel:GetXPPerHour(), 36000, "3000 XP in 300s = 36,000 XP/hr")
	AssertEq(tel:GetETASeconds(), 1200, "12,000 remaining XP at 36k/hr = 1200s (20m)")

	-- Enter combat -> HUD fades to 0 alpha without calling Hide() or SetAttribute in combat
	c.SetCombat(true)
	AssertEq(ui.frame._alpha, 0, "HUD must fade to 0 alpha in combat without calling Hide()")
	AssertEq(c.ns.db.lastError, nil, "Zero Lua/taint errors in combat")

	-- Secret aura values out of combat never throw
	c.SetCombat(false)
	c.SetAuras({ { name = c.MakeSecret("SecretBuff"), spellId = c.MakeSecret(123) } })
	ui:Refresh()
	AssertEq(c.ns.db.lastError, nil, "Secret auras must be handled with zero errors")
end)

Test("7. Optional Weapon Stone & Elixir tracking generates 1-click apply macro", function()
	local c = CreateEnv({
		bagItems = {
			[0] = {
				[2] = { itemID = 2871, name = "Heavy Sharpening Stone", minLevel = 15, itemLevel = 25, count = 3 },
				[4] = { itemID = 3389, name = "Elixir of Defense", minLevel = 10, itemLevel = 20, count = 2 },
			},
		},
	})
	c.ns.db.trackElixirs = true
	c.ns.db.trackWeaponStones = true
	local ui = c.ns:GetModule("UI")
	local adv = c.ns:GetModule("Advisor")

	AssertEq(adv:Evaluate().key, "elixir", "Elixir prompts when trackElixirs=true")
	adv:Snooze("elixir")

	local stoneAct = adv:Evaluate()
	AssertEq(stoneAct.key, "weapon_stone", "Weapon stone prompts when main hand lacks temporary enchant")
	ui:Refresh()
	AssertEq(ui.clickBtn:GetAttribute("type1"), "macro", "Weapon stone uses 1-click apply macro")
	AssertEq(ui.clickBtn:GetAttribute("macrotext1"), "/use 0 2\n/use 16", "Macro uses bag 0 slot 2 onto main-hand slot 16")
end)

Test("8. Interactive bar tooltip, Shift+Drag, and clickable 1-Click icon even while UNLOCKED", function()
	local c = CreateEnv({
		bagItems = {
			[0] = {
				[1] = { itemID = 5476, name = "Brilliant Smallfish", minLevel = 1, itemLevel = 5, sellPrice = 2, count = 5,
					tooltip = { "Well Fed: +5% experience" } },
			},
		},
	})
	local ui = c.ns:GetModule("UI")
	ui:Refresh()
	AssertEq(c.ns.db.locked, true, "HUD starts locked by default")
	AssertEq(ui.frame:IsMouseEnabled(), true, "HUD bar keeps mouse enabled out of combat for hover tooltip & Shift+Drag")
	AssertEq(ui.clickBtn:IsMouseEnabled(), true, "Locked HUD action icon accepts 1-Click")
	AssertEq(ui.clickBtn:GetAttribute("type1"), "item", "Food action binds type1=item")
	AssertEq(ui.clickBtn:GetAttribute("item1"), "0 1", "Food action binds exact 'bag slot' for C_Container.UseContainerItem")
	-- Verify clickBtn is anchored directly to UIParent (zero anchor link to ui.frame/iconHolder!)
	local _, relTo = ui.clickBtn:GetPoint(1)
	AssertEq(relTo, c.env.UIParent, "clickBtn must anchor directly to UIParent so frame never taints in combat")

	-- Unlock via /lp unlock: clickBtn MUST stay clickable so Roast Raptor / Bag / /sit always work!
	c.env.SlashCmdList.LEVELPULSE("unlock")
	AssertEq(c.ns.db.locked, false, "/lp unlock sets locked=false")
	AssertEq(ui.clickBtn:IsMouseEnabled(), true, "Unlocked HUD keeps clickBtn clickable so eating/bag/sit always works")
	AssertEq(ui.tagRight:GetText(), "UNLOCKED", "HUD displays UNLOCKED badge while unlocked")

	-- Clicking statusChip locks HUD back in 1 click
	ui.statusChip._scripts.OnMouseUp(ui.statusChip, "LeftButton")
	AssertEq(c.ns.db.locked, true, "Clicking UNLOCKED status badge locks HUD immediately")
end)

Test("9. Tooltip-driven XP% aura detection, unloaded tooltip retry safety, and explicit checklist/pause tags", function()
	-- Start with an unlisted custom food whose tooltip is nil + a 82m Cozy Fire buff whose tooltip grants +3% XP!
	local bagSlot = { itemID = 991234, name = "Forever Custom Stew", minLevel = 20, itemLevel = 30, sellPrice = 50, count = 6, tooltip = nil }
	local c = CreateEnv({
		isResting = true,
		playerAuras = {
			{
				name = "Cozy Fire",
				spellId = 436586,
				applications = 0,
				expirationTime = 1000 + 4950, -- 82m30s (1h22m)
				tooltip = { "Cozy Fire", "Experience gained from killing monsters and completing quests increased by 3%." },
			},
		},
		bagItems = { [0] = { [1] = bagSlot } },
	})
	local ui = c.ns:GetModule("UI")
	local scan = c.ns:GetModule("Scanner")
	ui:Refresh()

	-- 1. Tooltip-driven aura parser catches +3% XP even when buff is named "Cozy Fire" with 0 applications!
	AssertEq(scan.auras.wellRested, true, "Tooltip +3% XP must classify 82m Cozy Fire as wellRested")
	AssertEq(scan.auras.wellRestedStacks, 3, "Tooltip '3%' sets wellRestedStacks = 3")
	AssertEq(scan:GetActiveXPBonusPercent(), 3, "Active XP bonus must report +3% XP (not +0%)")

	-- 2. In Inn, HUD shows explicit "IN INN" badge + full 3-slot checklist (Food 0 · Bag 3/3 · Camp —)
	AssertEq(ui.tagRight:GetText(), "IN INN", "Paused in Inn must show IN INN badge on HUD")
	Assert(ui.subLine:GetText():find("Food") ~= nil and ui.subLine:GetText():find("Bag 3/3") ~= nil, "Compact checklist must show Food and Bag 3/3")

	-- 3. Unloaded tooltip did NOT poison itemMetaCache: once tooltip streams in, Forever Custom Stew is detected!
	AssertEq(scan:GetSelectedFood(), nil, "Unlisted food with nil tooltip waits for tooltip load")
	bagSlot.tooltip = { "Use: Restores 874 health. If you spend at least 10 seconds eating you will become well fed." }
	scan:ScanBagsAndSpells()
	Assert(scan:GetSelectedFood() ~= nil and scan:GetSelectedFood().name == "Forever Custom Stew",
		"Food must be detected as soon as streamed tooltip loads (no cache poisoning)")
end)

Test("10. Dynamic FoodGuide scales automatically with player level, adapts to class, and updates on PLAYER_LEVEL_UP", function()
	local printed = {}
	local c = CreateEnv({
		playerLevel = 8,
		playerClass = "PALADIN",
		playerClassName = "Paladin",
		bagItems = {
			[0] = {
				[1] = { itemID = 12210, name = "Roast Raptor", minLevel = 25, itemLevel = 35, sellPrice = 50, count = 7 },
			},
		},
	})
	c.env.print = function(...)
		local parts = {}
		for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
		printed[#printed + 1] = table.concat(parts, " ")
	end

	local fg = c.ns:GetModule("FoodGuide")
	local scan = c.ns:GetModule("Scanner")

	-- Level 8 -> Bracket 1 (Lvl 1-9 Apprentice)
	local rec8 = fg:GetRecommendations()
	AssertEq(rec8.bracketID, 1, "Level 8 must map to Bracket 1 (Lvl 1-9)")
	AssertEq(rec8.nextPreview.unlockLevel, 10, "Level 8 previews Level 10 Journeyman unlock")

	-- Level up to 15 -> Bracket 3 (Lvl 15-24), triggers new tier alert in chat!
	local beforePrints = #printed
	c.Fire("PLAYER_LEVEL_UP", 15)
	Assert(#printed > beforePrints, "Crossing into a new food bracket on PLAYER_LEVEL_UP prints tier unlock alert")
	local rec15 = fg:GetRecommendations()
	AssertEq(rec15.bracketID, 3, "Level 15 automatically updates to Bracket 3 (Lvl 15-24)")

	-- Level up to 26 -> Bracket 4 (Lvl 25-34), Roast Raptor now usable & marked inBags=7!
	c.Fire("PLAYER_LEVEL_UP", 26)
	scan:ScanBagsAndSpells()
	local rec26 = fg:GetRecommendations()
	AssertEq(rec26.bracketID, 4, "Level 26 updates to Bracket 4 (Lvl 25-34)")
	AssertEq(rec26.picks[1].name, "Roast Raptor", "Paladin Lvl 26 #1 pick is Roast Raptor")
	AssertEq(rec26.picks[1].inBags, 7, "Roast Raptor shows x7 in bags")
	AssertEq(rec26.nextPreview.unlockLevel, 35, "Level 26 previews Level 35 Artisan unlock")

	-- Level up to 46 -> Bracket 6 (Lvl 45-59 Endgame Leveling)
	c.Fire("PLAYER_LEVEL_UP", 46)
	local rec46 = fg:GetRecommendations()
	AssertEq(rec46.bracketID, 6, "Level 46 updates to Bracket 6 (Lvl 45-59)")
	AssertEq(rec46.picks[1].name, "Smoked Desert Dumplings", "Paladin Lvl 46 #1 pick is Smoked Desert Dumplings")

	-- Caster class (Mage at Lvl 36) -> prioritizes Spell Power / MP5 (Spotted Yellowtail / Smoked Sagefish)
	local cMage = CreateEnv({ playerLevel = 36, playerClass = "MAGE", playerClassName = "Mage" })
	local recMage = cMage.ns:GetModule("FoodGuide"):GetRecommendations()
	AssertEq(recMage.picks[1].name, "Spotted Yellowtail", "Mage Lvl 36 #1 pick is Spotted Yellowtail (+Spell Power)")

	-- Slash command /lp food runs cleanly and opens the interactive Food Drawer
	local beforeCmd = #printed
	c.env.SlashCmdList.LEVELPULSE("food")
	Assert(#printed > beforeCmd, "/lp food prints the recommended food guide")
	AssertEq(c.ns:GetModule("UI").foodDrawer:IsShown(), true, "/lp food opens the interactive Food Drawer")
end)

Test("11. Interactive Food Drawer supports Ctrl+C Copy Box, Auction House search, Cooking filter, and Chat Shift-Click", function()
	local c = CreateEnv({
		playerLevel = 26,
		playerClass = "PALADIN",
		playerClassName = "Paladin",
		knownSpells = { ["Roast Raptor"] = 15856 },
		bagItems = {
			[0] = {
				[1] = { itemID = 12210, name = "Roast Raptor", minLevel = 25, itemLevel = 35, sellPrice = 50, count = 4 },
			},
		},
	})
	local ui = c.ns:GetModule("UI")
	ui:ToggleFoodDrawer(true)
	AssertEq(ui.foodDrawer:IsShown(), true, "Food Drawer opens cleanly")
	AssertEq(ui.drawerRows[1].food.name, "Roast Raptor", "Row 1 is Roast Raptor for Lvl 26 Paladin")

	-- 1. Plain click with no AH/Cooking open -> selects & highlights "Roast Raptor" in Copy Box for Ctrl+C!
	ui.drawerRows[1]:Click()
	AssertEq(ui.drawerCopyBox:GetText(), "Roast Raptor", "Copy Box filled with exact food name")
	AssertEq(ui.drawerCopyBox._focused, true, "Copy Box auto-focused for Ctrl+C")
	AssertEq(ui.drawerCopyBox._highlighted, true, "Copy Box text auto-highlighted for Ctrl+C")

	-- 2. Open AuctionHouseFrame -> clicking row fills AH SearchBox & triggers StartSearch()!
	local ahSearched = false
	local ahBox = { SetText = function(self, t) self._text = t end, ClearFocus = function() end }
	c.env.AuctionHouseFrame = {
		IsShown = function() return true end,
		SearchBar = {
			SearchBox = ahBox,
			StartSearch = function() ahSearched = true end,
		},
	}
	ui.drawerRows[1]:Click()
	AssertEq(ahBox._text, "Roast Raptor", "Auction House SearchBox filled with 'Roast Raptor'")
	AssertEq(ahSearched, true, "Auction House StartSearch() triggered immediately")
	c.env.AuctionHouseFrame = nil

	-- 3. Open ProfessionsFrame (Cooking) -> clicking row filters Cooking SearchBox & opens recipe!
	local openedRecipeID = nil
	local cookBox = { SetText = function(self, t) self._text = t end, ClearFocus = function() end }
	c.env.ProfessionsFrame = {
		IsShown = function() return true end,
		CraftingPage = { RecipeList = { SearchBox = cookBox } },
	}
	c.env.C_TradeSkillUI = {
		OpenRecipe = function(id) openedRecipeID = id end,
	}
	ui.drawerRows[1]:Click()
	AssertEq(cookBox._text, "Roast Raptor", "Cooking SearchBox filtered to 'Roast Raptor'")
	AssertEq(openedRecipeID, 15856, "C_TradeSkillUI.OpenRecipe opened Roast Raptor recipe")
	c.env.ProfessionsFrame = nil

	-- 4. Active Chat EditBox + Shift-Click -> inserts clickable itemLink into chat!
	local insertedLink = nil
	c.env.IsShiftKeyDown = function() return true end
	c.env.ChatEdit_GetActiveWindow = function() return { Insert = function(_, t) insertedLink = t end } end
	c.env.ChatEdit_InsertLink = function(lnk) insertedLink = lnk end
	ui.drawerRows[1]:Click()
	AssertEq(insertedLink, "link", "Shift-Click with open chat inserts the resolved WoW itemLink")
end)

Test("12. DungeonJournal-style HUD renders 3-column metrics, 3 icon buff pills, action tray, and resize grip", function()
	local c = CreateEnv({
		playerLevel = 26,
		xp = 5000,
		maxXP = 20000,
		restedXP = 3000,
		playerAuras = {
			{ name = "Well Fed", spellId = 19705, expirationTime = 1000 + 840 },
			{ name = "Well-Rested", spellId = 436586, applications = 3, expirationTime = 1000 + 5400 },
			{ name = "Camp Benefits", spellId = 1229741, expirationTime = 1000 + 3600 },
		},
	})
	local ui = c.ns:GetModule("UI")
	ui:Refresh()

	AssertEq(ui.col1Val:GetText(), "+8%", "Column 1 displays +8% active XP bonus")
	AssertEq(ui.col2Val:GetText(), "25%", "Column 2 displays 25% level progress before XP/hr starts")
	AssertEq(ui.col3Val:GetText(), "15%", "Column 3 displays 15% Rested XP")
	AssertEq(ui.foodPill.text:GetText(), "14m", "Food pill shows 14m remaining")
	AssertEq(ui.bagPill.text:GetText(), "3/3 1h30m", "Bag pill shows 3/3 1h30m")
	AssertEq(ui.campPill.text:GetText(), "1h", "Camp pill shows 1h remaining")
	AssertEq(ui.actionTray:IsShown(), false, "Action tray collapses when all buffs are active")
	Assert(ui.grip ~= nil, "Corner resize grip is built")
	AssertEq(ui.missingBonusCount, 0, "Zero missing bonuses when Food, 3/3 Bag, and Camp are active")
	AssertEq(ui.fxRunning, false, "Zero-CPU idle: FX OnUpdate stays detached when all buffs are active")
end)

Test("13. Hollow icon border prevents Masque yellow-square bug, and missing bonuses drive non-flashing perimeter comet light", function()
	local masqueCalled = false
	local c = CreateEnv({
		playerLevel = 27,
		xp = 15000,
		maxXP = 20000,
		restedXP = 4800, -- 24% rested, just like live Student Fodder screenshot
		bagItems = {
			[0] = {
				[1] = { itemID = 216619, name = "Student Fodder", minLevel = 1, itemLevel = 20, sellPrice = 0, count = 3 },
			},
		},
	})
	c.env.LibStub = function(lib)
		if lib == "Masque" then
			return {
				Group = function()
					return {
						AddButton = function() masqueCalled = true end,
					}
				end,
			}
		end
		return nil
	end

	local ui = c.ns:GetModule("UI")
	ui:InitMasque()
	ui:Refresh()

	-- 1. No solid yellow square: Masque is bypassed on embedded callout icon & iconBorder is hollow 4-edge frame
	AssertEq(masqueCalled, false, "Embedded callout icon must not register with Masque (prevents BACKGROUND demotion & Mask corruption)")
	AssertEq(ui.masqued, false, "ui.masqued stays false")
	AssertEq(#ui.iconBorder.edges, 4, "iconBorder uses 4 hollow 1px edges instead of a solid filled rectangle")
	AssertEq(ui.topLine:GetText(), "Student Fodder", "Student Fodder action callout is shown")

	-- 2. Missing Food / Bag / Camp slots show orbiting perimeter comets (zero alpha blinking!)
	AssertEq(ui.foodPill.pulseState, "missing", "0 Food outdoors triggers 'missing' pill state")
	AssertEq(ui.bagPill.pulseState, "missing", "Missing Sleeping Bag at lvl 27 triggers 'missing' pill state")
	AssertEq(ui.campPill.pulseState, "missing", "Missing Camp buff outdoors triggers 'missing' pill state")
	AssertEq(ui.missingBonusCount, 3, "All 3 tracked XP bonuses are flagged missing")
	AssertEq(ui.tagRight:GetText(), "NO BUFFS", "Locked HUD with 0% XP bonus shows NO BUFFS warning badge")
	AssertEq(ui.fxRunning, true, "Perimeter comet OnUpdate activates when bonuses are missing")
	AssertEq(ui.foodPill.comet:IsShown(), true, "Missing Food pill displays ruby perimeter trail")
	AssertEq(ui.foodPill.comet.spark:IsShown(), false, "Out-of-stock 0 Food hides star4 spark to distinguish from Ready")
	AssertEq(ui.bagPill.comet:IsShown(), true, "Missing Bag pill displays perimeter trail")
	AssertEq(ui.campPill.comet:IsShown(), true, "Missing Camp pill displays perimeter trail")
	AssertEq(ui.iconComet:IsShown(), true, "Clickable Student Fodder icon displays perimeter comet")
	AssertEq(ui.iconComet.spark:IsShown(), true, "Clickable Student Fodder icon shows bright star4 spark")

	local _, _, _, x0, y0 = ui.foodPill.comet.beads[1]:GetPoint(1)
	local a0 = ui.iconComet.spark._alpha
	ui:StepEffects(0.45)
	local _, _, _, x1, y1 = ui.foodPill.comet.beads[1]:GetPoint(1)
	local a1 = ui.iconComet.spark._alpha
	Assert(x1 ~= x0 or y1 ~= y0, "Perimeter comet travels around the missing buff pill border")
	AssertEq(a1, a0, "Comet brightness stays 100% steady (zero flashing/blinking)")

	-- 3. Gaining Well Fed hides ONLY the Food comet while Bag & Camp comets keep orbiting
	c.SetAuras({
		{ name = "Well Fed", spellId = 19705, expirationTime = 1000 + 900 },
	})
	ui:Refresh()
	AssertEq(ui.foodPill.comet:IsShown(), false, "Active Food pill hides its perimeter comet")
	AssertEq(ui.bagPill.comet:IsShown(), true, "Still-missing Bag pill keeps its perimeter comet")
	AssertEq(ui.campPill.comet:IsShown(), true, "Still-missing Camp pill keeps its perimeter comet")

	-- 4. Disabling visualEffects in Settings stops FX loop & hides comets immediately
	c.ns.db.visualEffects = false
	ui:Refresh()
	AssertEq(ui.fxRunning, false, "Disabling visualEffects stops FX OnUpdate")
	AssertEq(ui.bagPill.comet:IsShown(), false, "Disabling visualEffects hides Bag comet")
	AssertEq(ui.iconComet:IsShown(), false, "Disabling visualEffects hides icon comet")

	-- 5. Re-enable visualEffects, then gain all 3 buffs & finish Student Fodder -> FX auto-detaches (Zero-CPU idle)
	c.ns.db.visualEffects = true
	c.ns.db.trackStudentFodder = false
	c.SetAuras({
		{ name = "Well Fed", spellId = 19705, expirationTime = 1000 + 900 },
		{ name = "Well-Rested", spellId = 436586, applications = 3, expirationTime = 1000 + 7200 },
		{ name = "Camp Benefits", spellId = 1229741, expirationTime = 1000 + 3600 },
	})
	ui:Refresh()
	ui:StepEffects(0.50)
	AssertEq(ui.missingBonusCount, 0, "All bonuses active -> 0 missing")
	AssertEq(ui.tagRight:GetText(), "+8% XP", "Header chip turns green +8% XP")
	AssertEq(ui.fxFrame._scripts.OnUpdate, nil, "FX OnUpdate detaches automatically once all buffs are active")
end)

Test("14. 0 Food warns even in Inns (click opens Food Guide), and clicking Ready pills focuses Eat / Cozy Bag / /sit", function()
	-- Part A: In an Inn with 0 food in bags -> 0 Food pill still shows out-of-stock ruby warning, click opens Food Guide
	local cInn = CreateEnv({
		isResting = true,
		playerLevel = 28,
		bagItems = {},
	})
	local uiInn = cInn.ns:GetModule("UI")
	uiInn:Refresh()
	AssertEq(uiInn.foodPill.pulseState, "missing", "0 Food out-of-stock warning stays visible even inside Inns/Cities")
	AssertEq(uiInn.foodPill.comet.spark:IsShown(), false, "0 Food out-of-stock hides star4 spark")
	uiInn.foodPill._scripts.OnMouseUp(uiInn.foodPill, "LeftButton")
	AssertEq(uiInn.foodDrawer:IsShown(), true, "Clicking 0 Food pill opens Recommended Food Guide window")

	-- Part B: Outdoors (unlocked!) with Roast Raptor + Cozy Sleeping Bag -> clicking Bag pill switches 1-click icon to Bag; nearby campfire binds /sit
	local cOut = CreateEnv({
		playerLevel = 28,
		bagItems = {
			[0] = {
				[1] = { itemID = 12210, name = "Roast Raptor", minLevel = 25, itemLevel = 35, sellPrice = 50, count = 5,
					tooltip = { "Well Fed: +5% experience" } },
				[2] = { itemID = 211527, name = "Cozy Sleeping Bag", minLevel = 14, itemLevel = 20, sellPrice = 0, count = 1 },
			},
		},
	})
	cOut.ns.db.locked = false -- Even when UNLOCKED, 1-click icon MUST work!
	local uiOut = cOut.ns:GetModule("UI")
	uiOut:Refresh()
	AssertEq(uiOut.topLine:GetText(), "Roast Raptor", "Roast Raptor is initial 1-click prompt")
	AssertEq(uiOut.clickBtn:IsMouseEnabled(), true, "Roast Raptor icon is clickable even when UNLOCKED")
	AssertEq(uiOut.clickBtn:GetAttribute("type1"), "item", "Roast Raptor binds type1=item")
	AssertEq(uiOut.clickBtn:GetAttribute("item1"), "0 1", "Roast Raptor binds bag 0 slot 1")

	-- Click [Ready] Bag pill -> switches 1-click icon directly to Cozy Sleeping Bag!
	uiOut.bagPill._scripts.OnMouseUp(uiOut.bagPill, "LeftButton")
	AssertEq(uiOut.topLine:GetText(), "Cozy Sleeping Bag", "Clicking Ready Bag pill focuses Cozy Sleeping Bag")
	AssertEq(uiOut.clickBtn:GetAttribute("item1"), "0 2", "Cozy Sleeping Bag binds bag 0 slot 2")

	-- Walk near an active Campfire -> click Camp pill / auto-priority binds 1-click /sit macro!
	cOut.SetAuras({ { name = "Campfire Nearby", spellId = 1283391 } })
	uiOut.campPill._scripts.OnMouseUp(uiOut.campPill, "LeftButton")
	AssertEq(uiOut.clickBtn:GetAttribute("type1"), "macro", "Campfire nearby binds type1=macro")
	AssertEq(uiOut.clickBtn:GetAttribute("macrotext1"), "/sit", "Campfire nearby binds /sit macro")
end)

Test("15. Secure clickBtn and visibility state driver hide cleanly when action tray collapses or HUD hides", function()
	local driverCalls = {}
	local c = CreateEnv({
		playerLevel = 28,
		bagItems = {
			[0] = {
				[1] = { itemID = 12210, name = "Roast Raptor", minLevel = 25, itemLevel = 35, sellPrice = 50, count = 5,
					tooltip = { "Well Fed: +5% experience" } },
				[2] = { itemID = 211527, name = "Cozy Sleeping Bag", minLevel = 14, itemLevel = 20, sellPrice = 0, count = 1 },
			},
		},
	})
	c.env.RegisterStateDriver = function(frame, attr, state)
		driverCalls[#driverCalls + 1] = { op = "register", frame = frame, attr = attr, state = state }
	end
	c.env.UnregisterStateDriver = function(frame, attr)
		driverCalls[#driverCalls + 1] = { op = "unregister", frame = frame, attr = attr }
	end

	local ui = c.ns:GetModule("UI")
	AssertEq(ui.clickBtn:IsShown(), true, "clickBtn is shown when an actionable buff is prompted")
	AssertEq(ui.clickBtn:IsMouseEnabled(), true, "clickBtn accepts mouse clicks when active")
	AssertEq(ui.clickBtnDriverActive, true, "Visibility state driver is active while button is shown")

	-- All buffs become active -> HUD collapses to compact pill -> clickBtn must hide & unregister driver
	c.SetAuras({
		{ name = "Well Fed", spellId = 19705, expirationTime = 1900 },
		{ name = "Cozy Sleeping Bag", spellId = 1283380, expirationTime = 8000, tooltip = { "Increases experience gained by 3%" } },
		{ name = "Campfire", spellId = 1283392, expirationTime = 8000 },
	})
	ui:Refresh()
	AssertEq(ui.actionTray:IsShown(), false, "Action tray collapses in compact pill mode")
	AssertEq(ui.clickBtn:IsShown(), false, "clickBtn MUST hide when action tray collapses so highlight cannot linger")
	AssertEq(ui.clickBtn:IsMouseEnabled(), false, "clickBtn disables mouse when hidden")
	AssertEq(ui.clickBtnDriverActive, false, "Visibility state driver is unregistered when collapsed")
	AssertEq(driverCalls[#driverCalls].op, "unregister", "UnregisterStateDriver called on collapse")

	-- Buff expires -> action tray re-expands -> clickBtn shows and re-registers visibility driver
	c.SetAuras({
		{ name = "Cozy Sleeping Bag", spellId = 1283380, expirationTime = 8000, tooltip = { "Increases experience gained by 3%" } },
		{ name = "Campfire", spellId = 1283392, expirationTime = 8000 },
	})
	ui:Refresh()
	AssertEq(ui.clickBtn:IsShown(), true, "clickBtn re-shows when actionable prompt returns")
	AssertEq(ui.clickBtn:IsMouseEnabled(), true, "clickBtn re-enables mouse when active")
	AssertEq(ui.clickBtnDriverActive, true, "Visibility state driver re-registers when active")
	AssertEq(driverCalls[#driverCalls].op, "register", "RegisterStateDriver called when action reappears")
	AssertEq(driverCalls[#driverCalls].state, "[combat] hide; show", "Visibility driver hides in combat")
end)

Test("16. EMA Telemetry: warmup, frozen between XP, stationary Idle & AFK/Inn/Taxi pause, 7m quest run, level-up & persistence", function()
	-- 1. Warmup: requires >= 60s active AND >= 2 XP gains
	local c = CreateEnv({ playerLevel = 26, xp = 7400, maxXP = 20000 })
	local ui = c.ns:GetModule("UI")
	local tel = c.ns:GetModule("Telemetry")

	c.Advance(30)
	c.SetXP(7700, 20000)
	AssertEq(tel:GetXPPerHour(), 0, "1 XP event / 30s stays in warmup (0 XP/hr)")

	c.Advance(30)
	c.SetXP(8000, 20000)
	ui:Refresh()
	AssertEq(tel:GetXPPerHour(), 36000, "After 60s active + 2 XP gains (600 XP / 60s) -> 36,000 XP/hr")
	AssertEq(tel:GetETASeconds(), 1200, "12,000 remaining XP at 36k/hr = 1200s (20m)")

	-- 2. Frozen between XP gains: standing still 600s does NOT decay XP/hr or inflate ETA
	c.Advance(600)
	ui:Refresh()
	AssertEq(tel:GetXPPerHour(), 36000, "Standing idle out of combat must not decay XP/hr")
	AssertEq(tel:GetETASeconds(), 1200, "Standing idle out of combat must not creep ETA upward")
	AssertEq(tel:GetPauseReason(), "Idle", "Standing stationary >= 120s sets Idle pause reason")

	-- 3. Resume moving after stationary Idle pause: all 600s (including 120s detection delay) excluded
	c.Fire("PLAYER_STARTED_MOVING")
	AssertEq(tel:GetPauseReason(), nil, "Moving clears Idle pause immediately")
	c.Advance(30)
	c.SetXP(8300, 20000)
	AssertEq(tel:GetXPPerHour(), 36000, "Idle time excluded cleanly; active 300 XP / 30s preserves 36,000 XP/hr")

	-- 4. Long active quest run (7 minutes = 420s moving): NOT paused and NOT discarded!
	c.Advance(420)
	c.SetXP(12500, 20000) -- 4,200 XP in 420s = 36,000 XP/hr
	AssertEq(tel:GetXPPerHour(), 36000, "7-minute active quest run counts both travel time and quest XP")

	-- 5. Inn, Flight Path, and /afk pauses excluded; rapid Inn quest turn-in (dt=0) merges cleanly
	c.SetResting(true)
	c.Advance(900)
	c.SetXP(13500, 20000) -- quest turn-in inside Inn right after questing
	AssertEq(tel.sessionGainedXP, 6100, "Inn quest turn-in XP counted in sessionGainedXP")
	c.SetResting(false)

	c.SetTaxi(true)
	ui:Refresh()
	c.Advance(600)
	c.SetTaxi(false)
	ui:Refresh()

	c.SetAFK(true)
	c.Advance(300)
	c.SetAFK(false)

	c.Fire("PLAYER_STARTED_MOVING")
	c.Advance(30)
	c.SetXP(13800, 20000)
	local xphAfterPauses = tel:GetXPPerHour()
	Assert(xphAfterPauses > 38000 and xphAfterPauses < 50000,
		"900s Inn + 600s Taxi + 300s AFK excluded from active denominator and Inn quest merged (got " .. tostring(xphAfterPauses) .. ")")

	-- 6. Continuous-time EMA smooth adaptation (no cliff drop): slow 7.2k -> fast 36k converges smoothly
	local cEma = CreateEnv({ playerLevel = 26, xp = 0, maxXP = 200000 })
	local telEma = cEma.ns:GetModule("Telemetry")
	cEma.Fire("PLAYER_STARTED_MOVING")
	local x = 0
	for _ = 1, 2 do
		cEma.Advance(150)
		x = x + 300 -- 7,200 XP/hr
		cEma.SetXP(x, 200000)
	end
	AssertEq(telEma:GetXPPerHour(), 7200, "Initial slow pace = 7,200 XP/hr")
	for _ = 1, 8 do
		cEma.Advance(300)
		x = x + 3000 -- 36,000 XP/hr for 40m (2 half-lives)
		cEma.SetXP(x, 200000)
	end
	local adapted = telEma:GetXPPerHour()
	Assert(adapted > 28000 and adapted <= 36000, "EMA converges smoothly toward 36,000 XP/hr without cliff drops (got " .. tostring(adapted) .. ")")

	-- 7. Level-up carry accuracy (Ordering B: PLAYER_LEVEL_UP fires before UnitXP/UnitXPMax update)
	local cLvl = CreateEnv({ playerLevel = 26, xp = 19800, maxXP = 20000 })
	local telLvl = cLvl.ns:GetModule("Telemetry")
	cLvl.Fire("PLAYER_STARTED_MOVING")
	cLvl.Advance(30)
	cLvl.SetXP(19900, 20000) -- +100 XP (event 1)
	cLvl.Advance(30)
	cLvl.Fire("PLAYER_LEVEL_UP", 27)
	AssertEq(telLvl.level, 27, "PLAYER_LEVEL_UP immediately updates Telemetry level")
	cLvl.SetXP(200, 22000) -- +100 carry + 200 new = +300 XP (event 2; EMA weights recent 36k/h slightly above 12k/h -> 24,104)
	AssertEq(telLvl.sessionGainedXP, 400, "Ordering B computes exact carry XP without double-counting")
	AssertEq(telLvl:GetXPPerHour(), 24104, "EMA carries seamlessly across level-up (expected 24,104 XP/hr)")

	-- 8. Persistence across /reload & short relog (<= 15m), auto-reset (> 15m), and /lp resetxp
	c.Fire("PLAYER_LOGOUT")
	Assert(c.env.LevelPulseCharDB.telemetry ~= nil, "PLAYER_LOGOUT persists EMA telemetry to LevelPulseCharDB")
	local savedDB = c.env.LevelPulseCharDB
	local logoutTime = c.env.time()

	local cReload = CreateEnv({ now = logoutTime + 300, playerLevel = 26, xp = 13800, maxXP = 20000, savedCharDB = savedDB })
	local telReload = cReload.ns:GetModule("Telemetry")
	Assert(telReload:GetXPPerHour() > 35000, "Reload/relog within 15m restores EMA immediately without re-entering warmup")

	local cExpired = CreateEnv({ now = logoutTime + 1200, playerLevel = 26, xp = 13800, maxXP = 20000, savedCharDB = savedDB })
	local telExpired = cExpired.ns:GetModule("Telemetry")
	AssertEq(telExpired:GetXPPerHour(), 0, "Relog after >15m offline auto-resets telemetry session")

	cReload.env.SlashCmdList.LEVELPULSE("resetxp")
	AssertEq(telReload:GetXPPerHour(), 0, "/lp resetxp resets live XP/hr to 0")
	AssertEq(cReload.env.LevelPulseCharDB.telemetry, nil, "/lp resetxp clears saved telemetry state")
end)

Test("17. Non-English (ruRU) client support: auras, Campfire spell, and bag item classification without English strings", function()
	local ruSpells = {
		[818] = "Костер",
		[1248421] = "Сытость",
		[429959] = "Отдохнувший",
		[433] = "Еда",
		[1283391] = "Костер поблизости",
		[7353] = "Уютный костер",
	}
	local c = CreateEnv({
		playerLevel = 26,
		spellById = ruSpells,
		knownSpells = { ["Костер"] = 818 },
		globals = { EXPERIENCE_COLON = "Опыт:" },
		bagItems = {
			[0] = {
				[1] = { itemID = 12210, name = "Жареный ящер", minLevel = 25, itemLevel = 35, sellPrice = 50, classID = 0, subClassID = 5, count = 4 },
				[2] = { itemID = 995555, name = "Особое жаркое", minLevel = 20, itemLevel = 30, sellPrice = 25, classID = 0, subClassID = 5, count = 2,
					tooltip = { "Восстанавливает здоровье. Вы станете сытым: Сытость (+5% опыта)." } },
				[3] = { itemID = 117, name = "Вяленое мясо", minLevel = 1, itemLevel = 5, sellPrice = 1, classID = 0, subClassID = 5, itemSpellID = 433, count = 8,
					tooltip = { "Восстанавливает 61 ед. здоровья." } },
				[4] = { itemID = 159, name = "Освежающая ключевая вода", minLevel = 1, itemLevel = 5, sellPrice = 1, classID = 0, subClassID = 5, itemSpellID = 430, count = 10,
					tooltip = { "Восстанавливает ману." } },
				[5] = { itemID = 211527, name = "Уютный спальный мешок", minLevel = 14, itemLevel = 20, classID = 0, subClassID = 8, count = 1 },
				[6] = { itemID = 216645, name = "Частица тьмы", minLevel = 1, itemLevel = 20, classID = 5, subClassID = 0, count = 3 },
				[7] = { itemID = 216619, name = "Студенческая еда", minLevel = 1, itemLevel = 20, classID = 0, subClassID = 8, count = 2 },
				[8] = { itemID = 3825, name = "Эликсир стойкости", minLevel = 10, itemLevel = 20, classID = 0, subClassID = 2, itemSpellID = 3593, count = 2 },
				[9] = { itemID = 2871, name = "Тяжелое точило", minLevel = 15, itemLevel = 25, classID = 0, subClassID = 8, count = 3 },
			},
		},
	})
	c.ns.db.trackElixirs = true
	c.ns.db.trackWeaponStones = true
	local scan = c.ns:GetModule("Scanner")
	local adv = c.ns:GetModule("Advisor")
	local ui = c.ns:GetModule("UI")

	-- 1. Bag item classification on Russian client
	AssertEq(scan.items.bestFood.id, 12210, "Curated Russian food itemID 12210 classified as xp_food")
	AssertEq(scan.items.foodCountsByID[12210], 4, "Russian food count tracked by itemID")
	AssertEq(scan.items.foodCountsByID[995555], 2, "Tooltip-detected Russian XP food classified as xp_food")
	AssertEq(scan.items.plainFoodCount, 8, "Russian plain meat (spell 433) counted as plainFoodCount, water (430) excluded")
	AssertEq(scan.items.sleepingBag.id, 211527, "Cozy Sleeping Bag matched by itemID 211527")
	Assert(scan.items.sleepingBag.id ~= 216645, "Mote of Darkness (216645, classID=5) must not collide with sleepingBag")
	AssertEq(scan.items.studentFodder.id, 216619, "Student Fodder matched by itemID 216619")
	AssertEq(scan.items.elixir.id, 3825, "Russian Elixir matched by classID=0, subClassID=2")
	AssertEq(scan.items.weaponStone.id, 2871, "Russian Sharpening Stone matched by itemID 2871")

	-- 2. Advisor prompts Russian food first
	local foodAct = adv:Evaluate()
	AssertEq(foodAct.key, "food", "Advisor prompts Well Fed food in ruRU")
	AssertEq(foodAct.title, "Жареный ящер", "Advisor displays Russian food name")

	-- 3. Russian auras recognized by spell ID and localized names -> XP bonus +8%, Elixir active, Campfire spell binds "Костер"
	c.SetAuras({
		{ name = "Сытость", spellId = 1248421, expirationTime = 1000 + 900 },
		{ name = "Отдохнувший", spellId = 429959, applications = 3, expirationTime = 1000 + 7200 },
		{ name = "Здоровье II", spellId = 3593, expirationTime = 1000 + 1800 },
	})
	ui:Refresh()
	AssertEq(scan.auras.wellFed, true, "Russian Well Fed (1248421) recognized")
	AssertEq(scan.auras.wellRested, true, "Russian Well-Rested (429959) recognized")
	AssertEq(scan.auras.wellRestedStacks, 3, "Russian Well-Rested has 3 stacks")
	AssertEq(scan.auras.elixirActive, true, "Russian Elixir buff (3593) recognized from bag elixir spell ID")
	AssertEq(scan:GetActiveXPBonusPercent(), 8, "Russian Well Fed + Well-Rested = +8% XP")

	local fodderAct = adv:Evaluate()
	AssertEq(fodderAct.key, "student_fodder", "Advisor prompts Student Fodder when rested < 145%")
	AssertEq(fodderAct.title, "Студенческая еда", "Advisor displays localized Student Fodder name")
	adv:Snooze("student_fodder")
	ui:Refresh()

	local campAct = adv:Evaluate()
	AssertEq(campAct.key, "campfire_place", "Advisor prompts placing Campfire outdoors in ruRU")
	AssertEq(campAct.spellName, "Костер", "Campfire spell resolves to localized 'Костер'")
	AssertEq(ui.clickBtn:GetAttribute("spell1"), "Костер", "Secure clickBtn binds localized 'Костер' spell")

	-- 4. Russian tooltip-only XP aura parses 3% XP via EXPERIENCE_COLON = "Опыт:"
	c.SetAuras({
		{ name = "Неизвестный бафф", spellId = 999999, applications = 0, expirationTime = 1000 + 1800,
			tooltip = { "Увеличивает получаемый опыт на 3%." } },
	})
	AssertEq(scan.auras.wellRested, true, "Russian tooltip XP% fallback parses 'опыт ... 3%'")
	AssertEq(scan.auras.wellRestedStacks, 3, "Russian tooltip sets wellRestedStacks = 3")
end)

Test("18. Non-English (ruRU) FoodGuide resolves localized names, links, bag counts, Copy Box, and AH/Cooking search", function()
	local ruLink = "|cffffffff|Hitem:12210::::::::26:::::::|h[Жареный ящер]|h|r"
	local c = CreateEnv({
		playerLevel = 26,
		playerClass = "PALADIN",
		playerClassName = "Паладин",
		knownSpells = { ["Жареный ящер"] = 15856 },
		itemCatalog = {
			[12210] = { itemID = 12210, name = "Жареный ящер", link = ruLink, minLevel = 25, itemLevel = 35, sellPrice = 50, classID = 0, subClassID = 5 },
		},
		bagItems = {
			[0] = {
				[1] = { itemID = 12210, name = "Жареный ящер", link = ruLink, minLevel = 25, itemLevel = 35, sellPrice = 50, classID = 0, subClassID = 5, count = 5 },
			},
		},
	})
	local fg = c.ns:GetModule("FoodGuide")
	local ui = c.ns:GetModule("UI")

	local rec = fg:GetRecommendations()
	AssertEq(rec.picks[1].name, "Жареный ящер", "FoodGuide displays localized Russian item name")
	AssertEq(rec.picks[1].link, ruLink, "FoodGuide resolves localized Russian item link")
	AssertEq(rec.picks[1].inBags, 5, "FoodGuide matches localized item count by itemID")

	ui:ToggleFoodDrawer(true)
	ui.drawerRows[1]:Click()
	AssertEq(ui.drawerCopyBox:GetText(), "Жареный ящер", "Copy Box filled with localized Russian name")

	local ahSearched = false
	local ahBox = { SetText = function(self, t) self._text = t end, ClearFocus = function() end }
	c.env.AuctionHouseFrame = {
		IsShown = function() return true end,
		SearchBar = { SearchBox = ahBox, StartSearch = function() ahSearched = true end },
	}
	ui.drawerRows[1]:Click()
	AssertEq(ahBox._text, "Жареный ящер", "AH SearchBox searches localized Russian food name")
	AssertEq(ahSearched, true, "AH search triggered for localized name")
	c.env.AuctionHouseFrame = nil

	local openedRecipeID = nil
	local cookBox = { SetText = function(self, t) self._text = t end, ClearFocus = function() end }
	c.env.ProfessionsFrame = {
		IsShown = function() return true end,
		CraftingPage = { RecipeList = { SearchBox = cookBox } },
	}
	c.env.C_TradeSkillUI = { OpenRecipe = function(id) openedRecipeID = id end }
	ui.drawerRows[1]:Click()
	AssertEq(cookBox._text, "Жареный ящер", "Cooking SearchBox filters localized Russian food name")
	AssertEq(openedRecipeID, 15856, "Cooking opens localized recipe by name")
	c.env.ProfessionsFrame = nil

	local insertedLink = nil
	c.env.IsShiftKeyDown = function() return true end
	c.env.ChatEdit_GetActiveWindow = function() return { Insert = function(_, t) insertedLink = t end } end
	c.env.ChatEdit_InsertLink = function(lnk) insertedLink = lnk end
	ui.drawerRows[1]:Click()
	AssertEq(insertedLink, ruLink, "Shift-Click inserts localized Russian itemLink into chat")
end)

Test("19. Buff expiry notification sound fires for Food, Camp, and Sleeping Bag (including post-combat) and respects settings", function()
	local c = CreateEnv({
		playerLevel = 26,
	})
	local ui = c.ns:GetModule("UI")
	AssertEq(#c.sounds, 0, "Logging in without buffs does not fire expiry sound")

	-- 1. Well Fed expires while Camp & Bag are still missing -> sound fires once!
	c.SetAuras({ { name = "Well Fed", spellId = 19705, expirationTime = 1900 } })
	ui:Refresh()
	local beforeFoodExpire = #c.sounds
	c.SetAuras({})
	ui:Refresh()
	AssertEq(#c.sounds, beforeFoodExpire + 1, "Expiring Well Fed plays notification sound once")
	AssertEq(c.sounds[#c.sounds], 12867, "Expiry sound uses ALARM_CLOCK_WARNING_3 kit")
	ui:Refresh()
	AssertEq(#c.sounds, beforeFoodExpire + 1, "Subsequent refresh does not replay expiry sound")

	-- 2. Camp buff expires -> sound fires once!
	c.SetAuras({ { name = "Camp Benefits", spellId = 1229741, expirationTime = 4600 } })
	ui:Refresh()
	local beforeCampExpire = #c.sounds
	c.SetAuras({})
	ui:Refresh()
	AssertEq(#c.sounds, beforeCampExpire + 1, "Expiring Camp buff plays notification sound once")
	AssertEq(c.sounds[#c.sounds], 12867, "Camp expiry uses notification sound")

	-- 3. Sleeping Bag expires mid-combat -> no sound in combat, fires immediately on combat exit!
	c.SetAuras({ { name = "Well-Rested", spellId = 429959, applications = 3, expirationTime = 8200 } })
	ui:Refresh()
	local beforeCombatExpire = #c.sounds
	c.SetCombat(true)
	c.SetAuras({})
	AssertEq(#c.sounds, beforeCombatExpire, "No sound fires during combat lockdown while auras are secret")
	c.SetCombat(false)
	AssertEq(#c.sounds, beforeCombatExpire + 1, "Buff that expired mid-combat plays sound immediately on PLAYER_REGEN_ENABLED")
	AssertEq(c.sounds[#c.sounds], 12867, "Post-combat expiry uses notification sound")

	-- 4. Respects expireSound = false and trackFood = false settings
	c.ns.db.expireSound = false
	c.SetAuras({ { name = "Well Fed", spellId = 19705, expirationTime = 1900 } })
	ui:Refresh()
	local beforeMuted = #c.sounds
	c.SetAuras({})
	ui:Refresh()
	AssertEq(#c.sounds, beforeMuted, "expireSound=false mutes buff expiry notification")

	c.ns.db.expireSound = true
	c.ns.db.trackFood = false
	c.SetAuras({ { name = "Well Fed", spellId = 19705, expirationTime = 1900 } })
	ui:Refresh()
	local beforeUntracked = #c.sounds
	c.SetAuras({})
	ui:Refresh()
	AssertEq(#c.sounds, beforeUntracked, "Untracked buff (trackFood=false) does not fire expiry sound")
end)

Test("20. Buff timers tick down live between UNIT_AURA events and reconcile on expiration", function()
	local c = CreateEnv({
		playerLevel = 33,
		playerAuras = {
			{ name = "Well Fed", spellId = 1248421, expirationTime = 1000 + 67 },
			{ name = "Well-Rested", spellId = 429959, applications = 3, expirationTime = 1000 + 1900 },
			{ name = "Camp Benefits", spellId = 1229741, expirationTime = 1000 + 3600 },
		},
	})
	local ui = c.ns:GetModule("UI")
	local scan = c.ns:GetModule("Scanner")
	ui:Refresh()
	AssertEq(ui.foodPill.text:GetText(), "1m07s", "Initial Food pill shows 1m07s")

	-- Advance 36s WITHOUT firing UNIT_AURA: pill must count down live to 31s (matching Blizzard buff bar)
	c.Advance(36)
	ui:Refresh()
	AssertEq(ui.foodPill.text:GetText(), "31s", "Food pill counts down live to 31s between UNIT_AURA events")
	AssertEq(scan.auras.wellRestedRemaining, 1864, "Well-Rested remaining ticks down live to 1864s")
	AssertEq(scan.auras.campBuffRemaining, 3564, "Camp buff remaining ticks down live to 3564s")

	-- Advance past Food expiration WITHOUT UNIT_AURA while aura disappears on server -> RefreshTimers rescans & fires expireSound!
	local beforeSounds = #c.sounds
	c.SetAuras({
		{ name = "Well-Rested", spellId = 429959, applications = 3, expirationTime = 1000 + 1900 },
		{ name = "Camp Benefits", spellId = 1229741, expirationTime = 1000 + 3600 },
	}, true)
	c.Advance(31)
	ui:Refresh()
	AssertEq(scan.auras.wellFed, false, "RefreshTimers rescans and clears expired Well Fed even if UNIT_AURA was delayed")
	AssertEq(#c.sounds, beforeSounds + 1, "Delayed UNIT_AURA expiry still fires notification sound")
end)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
	os.exit(1)
end
