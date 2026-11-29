local addonName, ns = ...

-------------------------------------------------------------------------------
-- Client facts
-------------------------------------------------------------------------------
-- WoW: Forever is the Camelot game type inside the Mainline client family.
-- Midnight's addon restrictions apply: no combat log, secret values in combat.
ns.addonName = addonName
ns.IsForever = WOW_PROJECT_ID == (WOW_PROJECT_CAMELOT or 18)

-- Rank-independent spell names. IDs differ per rank, so we resolve by name.
ns.SPELLS = {
	JUDGEMENT       = "Judgement",
	HOLY_STRIKE     = "Holy Strike",
	EXORCISM        = "Exorcism",
	CONSECRATION    = "Consecration",
	HAMMER_OF_WRATH = "Hammer of Wrath",
	HAMMER_OF_JUSTICE = "Hammer of Justice",
	HOLY_SHOCK      = "Holy Shock",
	HOLY_WRATH      = "Holy Wrath",
	SEAL_COMMAND    = "Seal of Command",
	SEAL_RIGHT      = "Seal of Righteousness",
	SEAL_FURY       = "Seal of Fury",
	SEAL_CRUSADER   = "Seal of the Crusader",
	BLESSING_KINGS  = "Blessing of Kings",
	BLESSING_MIGHT  = "Blessing of Might",
	BLESSING_WISDOM = "Blessing of Wisdom",
	AURA_RETRIBUTION = "Retribution Aura",
	AURA_SANCTITY    = "Sanctity Aura",
	AURA_DEVOTION    = "Devotion Aura",
	AURA_CONCENTRATION = "Concentration Aura",
	UNSEALED_WRATH  = "Unsealed Wrath",
	PURIFY          = "Purify",
	CLEANSE         = "Cleanse",
	RIGHTEOUS_FURY  = "Righteous Fury",
	AVENGING_WRATH  = "Avenging Wrath",
	BLOOD_FURY      = "Blood Fury",
	BERSERKING      = "Berserking",
	BLESSING_FREEDOM = "Blessing of Freedom",
	REPENTANCE      = "Repentance",
	SEAL_JUSTICE    = "Seal of Justice",
	WILL_OF_FORSAKEN = "Will of the Forsaken",
	DIVINE_SHIELD   = "Divine Shield",
	DIVINE_PROTECTION = "Divine Protection",
	BLESSING_PROTECTION = "Blessing of Protection",
	EVERY_MAN       = "Every Man for Himself",
}

-------------------------------------------------------------------------------
-- Saved variables
-------------------------------------------------------------------------------
local DEFAULTS = {
	enabled = true,
	locked = true,
	scale = 1.0,
	auto = true,          -- auto seal pairing from weapon speed (hint only)
	aoe = false,          -- always include Consecration / Holy Wrath
	autoAoe = true,       -- auto-enable AoE when enough hostile mobs are in melee range
	autoAoeThreshold = 2, -- minimum melee enemies for Auto-AoE (2, 3 or 4)
	manaSaver = true,     -- skip expensive openers when Consecration reports insufficient mana
	suggestInterrupt = true, -- suggest Hammer of Justice when target casts an interruptible spell
	facingAlert = true,      -- show FACE TARGET alert when melee/cast fails due to wrong facing
	suggestBurst = true,     -- suggest Avenging Wrath / racials / on-use trinkets on worldboss
	pvpEnabled = true,       -- PvP intelligence against hostile players / in Battlegrounds (zero effect on PvE)
	pvpStunCombo = true,     -- HoJ -> Judgement of Command double-damage combo on players
	pvpCcBreaker = true,     -- Will of the Forsaken on CC + Blessing of Freedom when slowed/rooted out of melee
	pvpGapCloser = true,     -- Repentance at range to close gap or secondary interrupt on casting players
	pvpAntiRunner = true,    -- Seal of Justice -> Judgement when a mobile enemy player escapes melee
	pvpAntiImmune = true,    -- hold Burst/HoJ/Judgement when target has Bubble / Ice Block / Immunity
	pvpExecuteSnipe = true,  -- 30yd Hammer of Wrath execute snipe & range-band prioritization
	pvpSmartMatchup = true,  -- class/role awareness (save HoJ on Healers, Catch Blink on Mage, burst gate)
	pvpOffTargetAlert = true, -- alert OFF-KICK! when a nearby enemy nameplate casts an interruptible spell
	pvpDefensive = true,     -- PvP trinket / Every Man on hard CC + Divine Shield when focused while stunned
	pvpPeel = true,          -- suggest HoJ or Blessing of Protection when attacker hits friendly healer/caster
	pvpAntiStealth = true,   -- suggest Consecration immediately if a melee Rogue/Druid vanishes
	crusaderOnBoss = true,   -- recommend Seal of the Crusader opener on Elites/Bosses
	crusaderBossOnly = true,  -- limit Crusader opener to worldbosses by default (saves mana on dungeon trash)
	talentAdvisor = true,    -- highlight RetPulse talents on PlayerSpellsFrame.TalentsFrame
	talentBuild = "dps",     -- "dps" (Benediction) or "leveling" (Deflection)
	preferredBlessing = "auto", -- "auto" (Kings->Might->Wisdom) | "kings" | "might" | "wisdom" | "off"
	buffRefreshEarly = true, -- remind to refresh blessings when < 60s remain out of combat
	preferGreaterBlessings = true, -- prefer Greater Blessings in raid when known & usable
	remindGroupBlessings = true, -- remind out of combat to buff missing party/raid members
	remindDispel = true,     -- remind out of combat to Purify/Cleanse Poison/Disease/Magic
	warnRighteousFury = true, -- warn out of combat in group if Righteous Fury is active for non-Tank
	remindAura = true,          -- remind out of combat if no Paladin Aura is active
	learnedCooldowns = {},      -- persisted talented/set-reduced spell cooldowns
	sound = true,         -- one click on SWAP NOW
	alertSounds = true,   -- SOUNDKIT cues on FACE! / INTERRUPT / PROC!
	visibility = "combat",       -- "combat" | "target" | "always"
	showOutOfCombat = false,     -- legacy mirror of visibility
	combatOnly = true,           -- legacy mirror of visibility
	showKeybinds = true,         -- show action-bar keybind badges on icons
	nameplateMode = false,       -- attach compact rotation icons to target nameplate when visible
	nameplateBars = true,        -- show mini swing bar & echo pips in nameplate mode
	nameplateOffsetX = -4,       -- horizontal offset (px) from left edge of target nameplate
	nameplateOffsetY = 0,        -- vertical offset (px) from target nameplate
	clickToCast = true,          -- click the HUD icon to cast the recommendation (out of combat only)
	schema = 6,
	twistWithoutTalent = false, -- twist below 40, as the sim video advises
	bracketMode = "video",       -- "video" (3 brackets, per the deep dive) or "icy" (2)
	bracketsIcy = false,         -- legacy mirror of bracketMode
	traceEnabled = false,        -- opt-in flight recorder (/rp trace on)
	logEnabled = false,          -- opt-in combat log (/rp log)
	forceUnsealedWrath = false,  -- manual override when the passive stays invisible
	effects = true,             -- holy aura, sparks and burst around the icon
	portraitRings = true,       -- class-colored rings around player & player-target portraits
	portraitRingGlow = true,    -- subtle class-colored glow around portrait rings
	tooltipClassBorder = true,  -- class-colored mouseover tooltip border on players
	position = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 220 },
	manual = {
		sealA = "Seal of Command",
		stacksA = 3,
		sealB = "Seal of Righteousness",
		stacksB = 1,
	},
}

ns.DEFAULTS = DEFAULTS

local function ApplyDefaults(db, defaults)
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if type(db[k]) ~= "table" then db[k] = {} end
			ApplyDefaults(db[k], v)
		elseif db[k] == nil then
			db[k] = v
		end
	end
	return db
end

-------------------------------------------------------------------------------
-- Event dispatcher (many handlers per event, one frame)
-------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}
local blockedEvents = {}

function ns:On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
		if not ok then
			blockedEvents[event] = true
			ns:Print("|cffff5555event blocked on this client|r", event)
		end
	end
	table.insert(handlers[event], fn)
end

function ns:IsEventBlocked(event)
	return blockedEvents[event] == true
end

function ns:Off(event, fn)
	local list = handlers[event]
	if not list then return end
	for i = #list, 1, -1 do
		if list[i] == fn then table.remove(list, i) end
	end
	if #list == 0 then
		handlers[event] = nil
		eventFrame:UnregisterEvent(event)
	end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if not list then return end
	for _, fn in ipairs(list) do
		fn(event, ...)
	end
end)

-- Debug output is written into RetPulseDB.debugLog and flushed to disk by the
-- next /reload, so nothing has to be copied out of the game client.
local debugBuffer

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------
function ns:Print(...)
	local count = select("#", ...)
	local parts = {}
	for i = 1, count do
		local v = select(i, ...)
		parts[i] = ns.IsSecret(v) and "SECRET" or tostring(v)
	end
	local line = table.concat(parts, " ")
	print("|cffc8a44a" .. addonName .. "|r:", line)
	if debugBuffer then
		table.insert(debugBuffer, line)
	end
end

-- Errors are recorded in the SavedVariables, because chat is not readable here.
function ns:RecordError(where, err)
	if ns.db then
		ns.db.lastError = tostring(where) .. ": " .. tostring(err) .. " @ " .. tostring(date("%H:%M:%S"))
	end
end

function ns.IsSecret(value)
	if value == nil then return false end
	if issecretvalue ~= nil and issecretvalue(value) then return true end
	if issecrettable ~= nil and issecrettable(value) then return true end
	return false
end

-- True only when a value can be used for arithmetic and comparisons.
function ns.IsReadable(value)
	if value == nil then return false end
	if ns.IsSecret(value) then return false end
	local t = type(value)
	return t == "number" or t == "string" or t == "boolean"
end

function ns.AreAurasSecret()
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
		if ok and not ns.IsSecret(secret) and secret == true then
			return true
		end
	end
	return false
end

function ns.SafeBool(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, val = pcall(fn, ...)
	if not ok or not ns.IsReadable(val) then return nil end
	return val and true or false
end

function ns.SafeUnitGUID(unit)
	if not unit or not UnitGUID then return nil end
	local ok, guid = pcall(UnitGUID, unit)
	if ok and ns.IsReadable(guid) and type(guid) == "string" and guid ~= "" then
		return guid
	end
	return nil
end

function ns.SafeUnitName(unit)
	if not unit or not UnitName then return nil end
	local ok, name = pcall(UnitName, unit)
	if ok and ns.IsReadable(name) and type(name) == "string" and name ~= "" then
		return name
	end
	return nil
end

function ns.NormalizePlayerName(name)
	if type(name) ~= "string" or ns.IsSecret(name) then return nil end
	local stripped = name:gsub("%s*%(%*%)$", ""):gsub("%s*%-.+$", "")
	if strtrim then
		stripped = strtrim(stripped)
	else
		stripped = stripped:gsub("^%s+", ""):gsub("%s+$", "")
	end
	if stripped == "" or stripped == "Unknown" or (UNKNOWNOBJECT and stripped == UNKNOWNOBJECT) then
		return nil
	end
	return stripped
end

function ns.SplitPlayerName(name)
	local full = ns.NormalizePlayerName(name)
	if not full then return nil, nil, nil end
	local first, last = full:match("^(%S+)%s+(.+)$")
	if first then
		return full, first, last
	end
	return full, full, nil
end

function ns.GetPlayerNameKeys(name)
	local full, first = ns.SplitPlayerName(name)
	if not full then return {} end
	if first and first ~= full then
		return { full, first }
	end
	return { full }
end

function ns.SamePlayerName(a, b)
	local na = ns.NormalizePlayerName(a)
	local nb = ns.NormalizePlayerName(b)
	if not na or not nb then return false end
	if na == nb then return true end
	return na:sub(1, #nb + 1) == (nb .. " ") or nb:sub(1, #na + 1) == (na .. " ")
end

function ns.SafeNormalizedUnitName(unit)
	return ns.NormalizePlayerName(ns.SafeUnitName(unit))
end

function ns.SafeUnitClass(unit)
	if not unit or not UnitClass then return nil end
	local ok, localized, file = pcall(UnitClass, unit)
	if not ok then return nil end
	if type(file) == "string" and not ns.IsSecret(file) and file ~= "" then
		return file
	end
	if file == nil and type(localized) == "string" and not ns.IsSecret(localized) and localized ~= "" then
		return localized
	end
	return nil
end

function ns.GetClassColorRGB(classToken, allowSecret)
	local isSecretToken = ns.IsSecret(classToken)
	if not isSecretToken and (type(classToken) ~= "string" or classToken == "") then
		return false
	end

	local function ValidChannel(v)
		if allowSecret and ns.IsSecret(v) then return true end
		return ns.IsReadable(v) and type(v) == "number"
	end

	local r, g, b
	if C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
		local okColor, color = pcall(C_ClassColor.GetClassColor, classToken)
		if okColor and type(color) == "table" then
			if type(color.GetRGB) == "function" then
				local okRGB, cr, cg, cb = pcall(color.GetRGB, color)
				if okRGB then r, g, b = cr, cg, cb end
			end
			if not ValidChannel(r) or not ValidChannel(g) or not ValidChannel(b) then
				r, g, b = color.r, color.g, color.b
			end
		end
	end

	if not isSecretToken and (not ValidChannel(r) or not ValidChannel(g) or not ValidChannel(b))
		and type(RAID_CLASS_COLORS) == "table" then
		local color = RAID_CLASS_COLORS[classToken]
		if type(color) == "table" then
			if type(color.GetRGB) == "function" then
				local okRGB, cr, cg, cb = pcall(color.GetRGB, color)
				if okRGB then r, g, b = cr, cg, cb end
			end
			if not ValidChannel(r) or not ValidChannel(g) or not ValidChannel(b) then
				r, g, b = color.r, color.g, color.b
			end
		end
	end

	if not ValidChannel(r) or not ValidChannel(g) or not ValidChannel(b) then
		return false
	end
	return true, r, g, b
end

function ns.ForEachGroupUnit(fn)
	if type(fn) ~= "function" or ns.SafeBool(IsInGroup) ~= true then return nil end
	local inRaid = ns.SafeBool(IsInRaid) == true
	local total = GetNumGroupMembers and GetNumGroupMembers() or 0
	local prefix = inRaid and "raid" or "party"
	local maxUnits = inRaid and math.min(total, 40) or math.min(total, 4)
	for idx = 1, maxUnits do
		local a, b, c, d = fn(prefix .. idx, idx)
		if a ~= nil then
			return a, b, c, d
		end
	end
	return nil
end

-- Shared, secret-safe spell helpers (one implementation for every module).
function ns.GetSpellNameByID(spellID)
	if type(spellID) ~= "number" or ns.IsSecret(spellID) then return nil end
	if not C_Spell or not C_Spell.GetSpellInfo then return nil end
	local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
	if not ok or type(info) ~= "table" then return nil end
	local name = info.name
	if type(name) ~= "string" or ns.IsSecret(name) then return nil end
	return name
end

-- Resolves by name so every spell rank counts as known.
function ns.IsSpellKnownByName(name)
	if not name then return false end
	if not (C_Spell and C_Spell.GetSpellIDForSpellIdentifier and C_SpellBook and C_SpellBook.IsSpellKnown) then
		return false
	end
	local okId, id = pcall(C_Spell.GetSpellIDForSpellIdentifier, name)
	if not okId or type(id) ~= "number" or ns.IsSecret(id) then return false end
	local okK, known = pcall(C_SpellBook.IsSpellKnown, id)
	if not okK or ns.IsSecret(known) then return false end
	return known and true or false
end

-- Triggered melee proc spell IDs that share the Seal buff's name and fire
-- UNIT_SPELLCAST_SUCCEEDED on swing procs (e.g. Seal of Command 20424).
local SEAL_PROC_SPELL_IDS = {
	[20424] = true, [20944] = true, [20945] = true, [20946] = true, [20947] = true, [27172] = true, -- Seal of Command
	[25742] = true, -- Seal of Righteousness
	[20170] = true, -- Seal of Justice
	[20167] = true, [20333] = true, [20334] = true, [20340] = true, [27161] = true, -- Seal of Light
	[20168] = true, [20350] = true, [20351] = true, [27167] = true, -- Seal of Wisdom
}

-- True only for actual player Seal buff casts, never triggered melee proc casts.
function ns.IsSealBuffCast(spellID, name)
	if type(name) ~= "string" or name:find("^Seal of ") == nil then return false end
	if type(spellID) == "number" and not ns.IsSecret(spellID) then
		if SEAL_PROC_SPELL_IDS[spellID] then return false end
		if C_SpellBook and C_SpellBook.IsSpellKnown and ns.IsSpellKnownByName(name) then
			local okK, known = pcall(C_SpellBook.IsSpellKnown, spellID)
			local isKnown = okK and ns.IsReadable(known) and known == true
			if not isKnown and C_SpellBook.IsSpellKnownOrInSpellBook then
				local okB, inBook = pcall(C_SpellBook.IsSpellKnownOrInSpellBook, spellID)
				isKnown = okB and ns.IsReadable(inBook) and inBook == true
			end
			if okK and ns.IsReadable(known) and not isKnown then
				return false
			end
		end
	end
	return true
end

-- Debug-friendly tostring that never throws on secret values.
function ns.Safe(value, fallback)
	if value == nil then return fallback end
	if ns.IsSecret(value) then return "secret" end
	if type(value) == "table" then return "table" end
	return tostring(value)
end

function ns.DefaultPosition()
	return { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 220 }
end

-- Work that touches secure frames must wait for combat to end.
local outOfCombatQueue = {}

function ns:RunOutOfCombat(fn)
	if InCombatLockdown() then
		table.insert(outOfCombatQueue, fn)
	else
		fn()
	end
end

-------------------------------------------------------------------------------
-- Modules
-------------------------------------------------------------------------------
ns.modules = {}

function ns:NewModule(name)
	local module = { name = name }
	ns.modules[name] = module
	table.insert(ns.modules, module)
	return module
end

function ns:GetModule(name)
	return ns.modules[name]
end

function ns:SyncVisibilityFields()
	if not ns.db then return end
	local vis = ns.db.visibility
	if vis ~= "combat" and vis ~= "target" and vis ~= "always" then
		if ns.db.combatOnly ~= false then
			vis = "combat"
		elseif ns.db.showOutOfCombat then
			vis = "always"
		else
			vis = "target"
		end
		ns.db.visibility = vis
	end
	ns.db.combatOnly = (vis == "combat")
	ns.db.showOutOfCombat = (vis == "always")
end

function ns:NotifySetting(variable, value)
	local config = ns:GetModule("Config")
	if config and config.SyncSetting then
		config:SyncSetting(variable, value)
	end
	local ui = ns:GetModule("UI")
	if ui and ui.Refresh then
		ui:Refresh()
	end
	local pr = ns:GetModule("PortraitRing")
	if pr and pr.Refresh then
		pr:Refresh()
	end
end

local function IsPlayerPaladin()
	if not UnitClass then return true end
	local _, classFile = UnitClass("player")
	return classFile == "PALADIN"
end

-------------------------------------------------------------------------------
-- Lifecycle
-------------------------------------------------------------------------------
ns:On("ADDON_LOADED", function(_, loadedName)
	if loadedName ~= addonName then return end
	ns.IsPaladin = IsPlayerPaladin()
	if not ns.IsPaladin then return end

	local isFresh = (RetPulseDB == nil)
	RetPulseDB = RetPulseDB or {}
	if isFresh then
		RetPulseDB.schema = DEFAULTS.schema
	else
		local schema = RetPulseDB.schema or 1
		if schema < 2 then
			RetPulseDB.showOutOfCombat = true
			schema = 2
		end
		if schema < 3 then
			RetPulseDB.position = ns.DefaultPosition()
			schema = 3
		end
		if schema < 4 then
			RetPulseDB.bracketMode = "video"
			schema = 4
		end
		if schema < 5 then
			if RetPulseDB.combatOnly ~= false then
				RetPulseDB.visibility = "combat"
			elseif RetPulseDB.showOutOfCombat then
				RetPulseDB.visibility = "always"
			else
				RetPulseDB.visibility = "target"
			end
			RetPulseDB.traceEnabled = false
			RetPulseDB.logEnabled = false
			schema = 5
		end
		if schema < 6 then
			-- Clear pre-fix weaponSpeedCache entries that could have been distorted by
			-- Seal of the Crusader (+40% attack speed) on login/reload before RefreshSeal.
			RetPulseDB.weaponSpeedCache = {}
			schema = 6
		end
		RetPulseDB.schema = schema
	end
	RetPulseDB = ApplyDefaults(RetPulseDB, DEFAULTS)
	ns.db = RetPulseDB
	ns:SyncVisibilityFields()
	ns.db.bracketsIcy = (ns.db.bracketMode == "icy")
	ns.db.lastLoad = date("%Y-%m-%d %H:%M:%S")

	for _, module in ipairs(ns.modules) do
		if module.OnInitialize then
			local ok, err = pcall(module.OnInitialize, module)
			if not ok then
				ns:Print("|cffff5555" .. module.name .. ":OnInitialize|r", err)
				ns:RecordError(module.name .. ":OnInitialize", err)
			end
		end
	end
end)

ns:On("PLAYER_LOGIN", function()
	if not ns.IsPaladin then return end
	for _, module in ipairs(ns.modules) do
		if module.OnLogin then
			local ok, err = pcall(module.OnLogin, module)
			if not ok then
				ns:Print("|cffff5555" .. module.name .. ":OnLogin|r", err)
				ns:RecordError(module.name .. ":OnLogin", err)
			end
		end
	end
end)

ns:On("PLAYER_REGEN_ENABLED", function()
	local queue = outOfCombatQueue
	outOfCombatQueue = {}
	for _, fn in ipairs(queue) do fn() end
end)

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------
local function ClampScale(value)
	if not value then return nil end
	if value < 0.5 then return 0.5 end
	if value > 2.0 then return 2.0 end
	return value
end

function ns:HandleSlash(msg)
	if not ns.IsPaladin then
		ns:Print("RetPulse only runs on Paladins.")
		return
	end
	if not ns.db then return end

	ns.db.lastSlash = tostring(msg)
	msg = strtrim(msg or "")
	local cmd, rest = msg:match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()

	if cmd == "" or cmd == "config" then
		if ns.OpenOptions then
			ns:OpenOptions()
		else
			ns:Print("the options panel is not built yet")
		end
		return
	elseif cmd == "lock" then
		ns.db.locked = true
		if ns.SetLocked then ns.SetLocked(true) end
		ns:NotifySetting("locked", true)
		ns:Print("frames locked")
		return
	elseif cmd == "unlock" then
		ns.db.locked = false
		if ns.SetLocked then ns.SetLocked(false) end
		ns:NotifySetting("locked", false)
		ns:Print("frames unlocked, drag them into place")
		return
	elseif cmd == "auto" then
		ns.db.auto = not ns.db.auto
		ns:NotifySetting("auto", ns.db.auto)
		ns:Print("auto seal pairing:", ns.db.auto and "on" or "off, using manual pair")
		return
	elseif cmd == "aoe" then
		ns.db.aoe = not ns.db.aoe
		ns:NotifySetting("aoe", ns.db.aoe)
		ns:Print("Consecration:", ns.db.aoe and "in rotation" or "off")
		return
	elseif cmd == "keybinds" or cmd == "keys" then
		ns.db.showKeybinds = not (ns.db.showKeybinds ~= false)
		ns:NotifySetting("showKeybinds", ns.db.showKeybinds)
		ns:Print("keybind badges:", ns.db.showKeybinds and "on" or "off")
		return
	elseif cmd == "visibility" or cmd == "vis" then
		rest = (rest or ""):lower()
		if rest == "combat" or rest == "target" or rest == "always" then
			ns.db.visibility = rest
			ns:SyncVisibilityFields()
			ns:NotifySetting("visibility", rest)
			ns:Print("visibility:", rest)
		else
			ns:Print("usage: /retpulse visibility combat | target | always")
		end
		return
	elseif cmd == "log" then
		rest = (rest or ""):lower()
		if rest == "clear" then
			ns.db.combatLog = {}
			ns.db.logLines = 0
			ns:Print("combat log cleared")
		else
			ns.db.logEnabled = not (ns.db.logEnabled == true)
			ns:NotifySetting("logEnabled", ns.db.logEnabled)
			ns:Print("combat log recording:", ns.db.logEnabled and "on" or "off")
		end
		return
	elseif cmd == "trace" then
		local trace = ns:GetModule("Trace")
		rest = (rest or ""):lower()
		if rest == "on" then
			ns.db.traceEnabled = true
			if trace then trace:Start() end
			ns:NotifySetting("traceEnabled", true)
			ns:Print("trace on")
		elseif rest == "off" then
			ns.db.traceEnabled = false
			if trace then trace:Stop() end
			ns:NotifySetting("traceEnabled", false)
			ns:Print("trace off,", ns.db.traceLines or 0, "lines saved")
		elseif rest == "clear" then
			if trace then trace:Clear() end
			ns:Print("trace cleared")
		elseif rest == "dump" then
			if trace then trace:Dump() end
		else
			ns:Print("usage: /retpulse trace on | off | clear | dump")
		end
		return
	elseif cmd == "combat" then
		ns.db.visibility = (ns.db.visibility == "combat") and "always" or "combat"
		ns:SyncVisibilityFields()
		ns:NotifySetting("visibility", ns.db.visibility)
		ns:Print("show only in combat:", ns.db.combatOnly and "on" or "off")
		return
	elseif cmd == "uw" then
		rest = (rest or ""):lower()
		if rest == "on" then
			ns.db.forceUnsealedWrath = true
		elseif rest == "off" then
			ns.db.forceUnsealedWrath = false
		else
			ns.db.forceUnsealedWrath = not ns.db.forceUnsealedWrath
		end
		local engine = ns:GetModule("WeaponEngine")
		if engine then engine:RefreshTalents() end
		ns:NotifySetting("forceUnsealedWrath", ns.db.forceUnsealedWrath)
		ns:Print("Unsealed Wrath tracking:", ns.db.forceUnsealedWrath and "forced on" or "auto detect")
		return
	elseif cmd == "effects" then
		ns.db.effects = not (ns.db.effects ~= false)
		ns:NotifySetting("effects", ns.db.effects)
		ns:Print("holy effects:", ns.db.effects and "on" or "off")
		return
	elseif cmd == "rings" or cmd == "portrait" then
		ns.db.portraitRings = not (ns.db.portraitRings ~= false)
		ns:NotifySetting("portraitRings", ns.db.portraitRings)
		ns:Print("portrait rings:", ns.db.portraitRings and "on" or "off")
		return
	elseif cmd == "brackets" then
		rest = (rest or ""):lower()
		if rest == "video" or rest == "icy" then
			ns.db.bracketMode = rest
			ns.db.bracketsIcy = (rest == "icy")
			ns:NotifySetting("bracketMode", rest)
			ns:Print("weapon brackets:", rest)
		else
			ns:Print("usage: /retpulse brackets icy | video")
		end
		return
	elseif cmd == "twist" then
		ns.db.twistWithoutTalent = not ns.db.twistWithoutTalent
		ns:NotifySetting("twistWithoutTalent", ns.db.twistWithoutTalent)
		ns:Print("twist without Unsealed Wrath:", ns.db.twistWithoutTalent and "on" or "off")
		return
	elseif cmd == "sound" then
		ns.db.sound = not ns.db.sound
		ns:NotifySetting("sound", ns.db.sound)
		ns:Print("SWAP NOW sound:", ns.db.sound and "on" or "off")
		return
	elseif cmd == "scale" then
		local value = ClampScale(tonumber(rest))
		if not value then
			ns:Print("usage: /retpulse scale 0.5 - 2.0")
			return
		end
		ns.db.scale = value
		if ns.ApplyScale then ns.ApplyScale() end
		ns:NotifySetting("scale", value)
		ns:Print("scale set to", value)
		return
	elseif cmd == "reset" then
		ns.db.position = ns.DefaultPosition()
		if ns.ApplyPosition then ns.ApplyPosition() end
		ns:Print("position reset")
		return
	elseif cmd == "debug" then
		ns:RunDebug()
		return
	elseif cmd == "buffdebug" then
		ns:RunBuffDebug()
		return
	end

	ns:Print("commands: config | lock | unlock | visibility combat|target|always | keybinds | combat | trace on|off|dump | auto | aoe | twist | uw | brackets | log | effects | rings | sound | scale | reset | debug | buffdebug")
end

SLASH_RETPULSE1 = "/retpulse"
SLASH_RETPULSE2 = "/rp"
SlashCmdList.RETPULSE = function(msg)
	ns:HandleSlash(msg)
end

-------------------------------------------------------------------------------
-- Addon compartment (names must match the TOC)
-------------------------------------------------------------------------------
function RetPulse_OnCompartmentClick(_, mouseButton)
	if not ns.IsPaladin then
		ns:Print("RetPulse only runs on Paladins.")
		return
	end
	if mouseButton == "RightButton" then
		if ns.OpenOptions then ns:OpenOptions() end
	elseif ns.ToggleVisibility then
		ns.ToggleVisibility()
	end
end

function RetPulse_OnCompartmentEnter(_, buttonFrame)
	GameTooltip:SetOwner(buttonFrame, "ANCHOR_LEFT")
	GameTooltip:AddLine(addonName)
	if not ns.IsPaladin then
		GameTooltip:AddLine("Paladin only", 0.7, 0.7, 0.7)
	else
		local state = (ns.db and ns.db.enabled) and "|cff33ff99Enabled|r" or "|cffff5555Disabled|r"
		GameTooltip:AddLine("Status: " .. state, 1, 1, 1)
		GameTooltip:AddLine("Left-click: toggle\nRight-click: options", 0.9, 0.9, 0.9)
	end
	GameTooltip:Show()
end

function RetPulse_OnCompartmentLeave()
	GameTooltip:Hide()
end

-------------------------------------------------------------------------------
-- Debug probe: the only thing that can settle what this client allows.
-------------------------------------------------------------------------------
local function Report(label, ...)
	local parts = {}
	local args = { ... }
	for i = 1, 3 do
		local v = args[i]
		if v ~= nil then
			if ns.IsSecret(v) then
				parts[#parts + 1] = "|cffff5555SECRET|r"
			else
				parts[#parts + 1] = tostring(v)
			end
		end
	end
	ns:Print(label .. ":", table.concat(parts, " | "))
end

local function Probe(label, fn)
	local ok, a, b, c = pcall(fn)
	if not ok then
		ns:Print(label .. ":", "|cffff5555error|r", tostring(a))
		return
	end
	Report(label, a, b, c)
end

local function AuraProbe()
	if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then
		ns:Print("auras:", "|cffff5555C_UnitAuras.GetAuraDataByIndex unavailable|r")
		return
	end

	local found = {}
	for i = 1, 40 do
		local callOk, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not callOk then
			found[#found + 1] = "|cffff5555error: " .. tostring(aura) .. "|r"
			break
		end
		if not aura then break end

		local name = aura.name
		local stacks = "--"
		if aura.applications ~= nil then
			stacks = ns.IsSecret(aura.applications) and "SECRET" or tostring(aura.applications)
		end

		local idText = ns.IsSecret(aura.spellId) and "SECRET" or tostring(aura.spellId)
		if name ~= nil and not ns.IsSecret(name) then
			found[#found + 1] = name .. "[" .. idText .. "] x" .. stacks
		else
			found[#found + 1] = "|cffff5555SECRET|r[" .. idText .. "] x" .. stacks
		end
		if #found >= 12 then break end
	end

	ns:Print("auras:", #found > 0 and table.concat(found, ", ") or "none")
end

function ns:RunDebug()
	debugBuffer = {}
	ns:Print("=== RetPulse debug ===")

	local ok, err = pcall(function()
	local version, build, buildDate, toc = GetBuildInfo()
	ns:Print("client:", tostring(version), tostring(build), tostring(buildDate), "toc", tostring(toc))
	ns:Print("project:", tostring(WOW_PROJECT_ID), "camelot", tostring(WOW_PROJECT_CAMELOT), "IsForever", tostring(ns.IsForever))

	Probe("SpellIDs", function()
		if not C_Spell or not C_Spell.GetSpellIDForSpellIdentifier then return "missing" end
		local parts = {}
		for key, name in pairs(ns.SPELLS) do
			local id = C_Spell.GetSpellIDForSpellIdentifier(name)
			parts[#parts + 1] = key .. "=" .. tostring(id)
		end
		return table.concat(parts, " ")
	end)

	Probe("KnownByID", function()
		if not C_SpellBook or not C_SpellBook.IsSpellKnown then return "missing" end
		local ids = {
			1310735, -- Unsealed Wrath
			20375,   -- Seal of Command
			20271,   -- Judgement
			678,     -- Holy Strike
			20288,   -- Seal of Righteousness
			1311656, -- Seal of Fury
			26573,   -- Consecration
			20473,   -- Holy Shock
			24275,   -- Hammer of Wrath
			879,     -- Exorcism
		}
		local parts = {}
		for _, id in ipairs(ids) do
			local info = C_Spell.GetSpellInfo(id)
			local nm = (type(info) == "table" and info.name) and info.name or "?"
			local known = C_SpellBook.IsSpellKnown(id)
			parts[#parts + 1] = id .. ":" .. nm .. "=" .. (known and "Y" or "n")
		end
		return table.concat(parts, " ")
	end)

	Probe("UnitLevel", function() return UnitLevel("player") end)
	Probe("UnitClass", function() return UnitClass("player") end)
	Probe("UnitAttackSpeed", function() return UnitAttackSpeed("player") end)
	Probe("UnitPower(player)", function() return UnitPower("player") end)
	Probe("UnitHealth(target)", function() return UnitHealth("target") end)
	Probe("UnitCreatureType", function() return UnitCreatureType("target") end)
	Probe("GetInventoryItemID", function() return GetInventoryItemID("player", 16) end)

	Probe("C_Spell.GetSpellCooldown(Judgement)", function()
		local info = C_Spell.GetSpellCooldown(ns.SPELLS.JUDGEMENT)
		if type(info) ~= "table" then return tostring(info) end
		return info.startTime, info.duration, info.isEnabled
	end)

	Probe("C_Spell.IsSpellUsable(Holy Strike)", function()
		if not C_Spell or not C_Spell.IsSpellUsable then return "missing" end
		return C_Spell.IsSpellUsable(ns.SPELLS.HOLY_STRIKE)
	end)

	Probe("C_SpellBook.IsSpellKnown(Unsealed Wrath)", function()
		if not C_SpellBook or not C_SpellBook.IsSpellKnown then return "missing" end
		local id = C_Spell.GetSpellIDForSpellIdentifier(ns.SPELLS.UNSEALED_WRATH)
		if type(id) ~= "number" then return "no spell id" end
		return id, C_SpellBook.IsSpellKnown(id)
	end)

	Probe("Unsealed Wrath aura", function()
		if not C_UnitAuras or not C_UnitAuras.GetPlayerAuraBySpellID then return "missing" end
		local id = C_Spell.GetSpellIDForSpellIdentifier(ns.SPELLS.UNSEALED_WRATH)
		if type(id) ~= "number" then return "no spell id" end
		local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
		if not aura then return "not on player", id end
		return "stacks", aura.applications, aura.expirationTime
	end)

	Probe("C_Secrets.ShouldAurasBeSecret", function()
		if not C_Secrets or not C_Secrets.ShouldAurasBeSecret then return "missing" end
		return C_Secrets.ShouldAurasBeSecret()
	end)

	Probe("PLAYER_SWING registrable", function()
		local probe = CreateFrame("Frame")
		local ok = pcall(probe.RegisterEvent, probe, "PLAYER_SWING")
		probe:UnregisterAllEvents()
		return ok and "yes" or "blocked"
	end)

	Probe("C_Spell.IsSpellInRange(Judgement)", function()
		if not C_Spell or not C_Spell.IsSpellInRange then return "missing" end
		return C_Spell.IsSpellInRange(ns.SPELLS.JUDGEMENT, "target")
	end)

	Probe("RangeByName", function()
		if not C_Spell or not C_Spell.IsSpellInRange then return "missing" end
		local j = C_Spell.IsSpellInRange(ns.SPELLS.JUDGEMENT, "target")
		local h = C_Spell.IsSpellInRange(ns.SPELLS.HOLY_STRIKE, "target")
		return "judgement", j, h
	end)

	Probe("CombatState", function()
		local inCombat = InCombatLockdown()
		local hasTarget = UnitExists("target") and UnitCanAttack("player", "target")
		local function SafeStr(v) return ns.IsSecret(v) and "SECRET" or tostring(v) end
		local j = C_Spell.IsSpellInRange and C_Spell.IsSpellInRange(ns.SPELLS.JUDGEMENT, "target")
		local h = C_Spell.IsSpellInRange and C_Spell.IsSpellInRange(ns.SPELLS.HOLY_STRIKE, "target")
		return "combat", tostring(inCombat), "target " .. SafeStr(hasTarget), "J " .. SafeStr(j) .. " HS " .. SafeStr(h)
	end)

	Probe("Secrecy", function()
		if not C_Secrets or not C_Secrets.ShouldAurasBeSecret then return "missing" end
		return "aurasSecret", tostring(C_Secrets.ShouldAurasBeSecret()),
			"cooldownSecret", tostring(C_Secrets.ShouldCooldownsBeSecret and C_Secrets.ShouldCooldownsBeSecret())
	end)

	Probe("C_SwingTimer", function()
		if not C_SwingTimer then return "missing" end
		return C_SwingTimer.IsTargetWithinSwingRange(Enum.PlayerSwingType.MainHand)
	end)

	local tracker = ns:GetModule("CombatTracker")
	local engine = ns:GetModule("WeaponEngine")
	ns:Print("tracker:", "seal", tostring(tracker and tracker:GetActiveSeal()),
		"echoes", tostring(tracker and tracker:GetEchoes()),
		"auraReadable", tostring(tracker and tracker.auraReadable),
		"swings", tostring(tracker and tracker.swingsTotal), "missed", tostring(tracker and tracker.swingsMissed),
		"missRate", tostring(tracker and tracker.swingsTotal and tracker.swingsTotal > 0
			and string.format("%.1f%%", 100 * (tracker.swingsMissed or 0) / tracker.swingsTotal) or "0%"),
		"unsealedWrath", tostring(engine and engine.hasUnsealedWrath),
		"bracket", tostring(engine and engine:GetBracket()),
		"sealCasts", tostring(tracker and tracker.sealCasts),
		"lastCast", tostring(tracker and tracker.lastCastName),
		"cdm", tostring(tracker and tracker.cdmReport),
		"expiresIn", tostring(tracker and tracker.sealExpiresAt and (tracker.sealExpiresAt - GetTime())))

	ns:Print("swing:", tostring(tracker and tracker:GetSwingRemaining()), "progress", tostring(tracker and tracker:GetSwingProgress()),
		"events", tostring(tracker and tracker.swingEvents),
		"accepted", tostring(tracker and tracker.swingAccepted),
		"rejected", tostring(tracker and tracker.swingRejected))

	local db = ns.db
	if db then
		local pos = db.position or {}
		ns:Print("ui:", "built", tostring(db.uiBuilt), "shown", tostring(db.uiShown),
			"scale", tostring(db.scale), "point", tostring(pos.point), "y", tostring(pos.y))
		ns:Print("lastError:", tostring(db.lastError or "none"))
	end

	AuraProbe()
	end)
	if not ok then
		ns:Print("ERROR:", tostring(err))
	end

	local diag = ns:GetModule("Diag")
	if diag then diag:Flush() end
	if ns.db then ns:Print("combatLog:", tostring(ns.db.logLines or 0), "lines saved") end

	ns:Print("=== end ===")

	local db = ns.db
	if db then
		db.debugLog = debugBuffer
		db.debugAt = date("%Y-%m-%d %H:%M:%S")
	end
	debugBuffer = nil

	ns:Print("|cff33ff99saved to RetPulseDB.debugLog|r. Type |cffffffff/reload|r to flush it to disk, then tell the agent it is ready.")
end

function ns:RunBuffDebug()
	debugBuffer = {}
	ns:Print("=== RetPulse buffdebug ===")

	local ok, err = pcall(function()
		local tracker = ns:GetModule("CombatTracker")
		local shouldSecret = C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()
		ns:Print("state:",
			"ShouldAurasBeSecret=" .. ns.Safe(shouldSecret, "nil"),
			"trackerSecret=" .. ns.Safe(tracker and tracker.aurasSecret, "nil"),
			"bg=" .. ns.Safe(tracker and tracker:IsInBattleground(), "nil"),
			"otherPala=" .. ns.Safe(tracker and tracker:HasOtherPaladinInGroup(), "nil"),
			"inferredKings=" .. ns.Safe(tracker and tracker.inferredOtherKingsDuty, "nil"))

		for _, bName in ipairs({ ns.SPELLS.BLESSING_KINGS, ns.SPELLS.BLESSING_MIGHT, ns.SPELLS.BLESSING_WISDOM }) do
			local sSecret = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret and (function()
				local okS, v = pcall(C_Secrets.ShouldSpellAuraBeSecret, bName)
				return okS and ns.Safe(v, "nil") or "err"
			end)() or "missing"
			local sLevel = C_Secrets and C_Secrets.GetSpellAuraSecrecy and (function()
				local okL, v = pcall(C_Secrets.GetSpellAuraSecrecy, bName)
				return okL and ns.Safe(v, "nil") or "err"
			end)() or "missing"
			ns:Print("spell:", bName, "shouldSecret=" .. tostring(sSecret), "secrecy=" .. tostring(sLevel))
		end

		if tracker and tracker.otherPaladinGroupBlessings then
			local parts = {}
			local now = GetTime()
			for k, exp in pairs(tracker.otherPaladinGroupBlessings) do
				parts[#parts + 1] = tostring(k) .. "=" .. string.format("%.0fs", (exp or 0) - now)
			end
			ns:Print("groupDuty:", #parts > 0 and table.concat(parts, ", ") or "none")
		end

		if ns.SafeBool(UnitExists, "target") == true then
			local rawName = ns.SafeUnitName("target")
			local fullName = GetUnitName and (function()
				local okU, u = pcall(GetUnitName, "target", true)
				return okU and ns.Safe(u, "nil") or "err"
			end)() or "missing"
			local cls = ns.SafeUnitClass("target")
			ns:Print("target:", "name=" .. tostring(rawName or "SECRET/nil"), "full=" .. tostring(fullName), "class=" .. tostring(cls or "SECRET/nil"))

			if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
				local okK, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "target", ns.SPELLS.BLESSING_KINGS, "HELPFUL")
				if not okK then
					ns:Print("targetKingsByName:", "error:", tostring(aura))
				elseif aura == nil then
					ns:Print("targetKingsByName:", "nil")
				elseif ns.IsSecret(aura) then
					ns:Print("targetKingsByName:", "SECRET")
				else
					local fp = pcall(function() return aura.isFromPlayerOrPlayerPet end) and aura.isFromPlayerOrPlayerPet or nil
					local su = pcall(function() return aura.sourceUnit end) and aura.sourceUnit or nil
					ns:Print("targetKingsByName:", "hit",
						"fromPlayer=" .. ns.Safe(fp, "nil"),
						"sourceUnit=" .. ns.Safe(su, "nil"))
				end
			end

			if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
				local readableCount, secretCount, stoppedErr = 0, 0, nil
				for i = 1, 40 do
					local okI, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HELPFUL")
					if not okI then
						stoppedErr = tostring(aura)
						break
					end
					if not aura then break end
					if ns.IsSecret(aura) or ns.IsSecret(aura.name) then
						secretCount = secretCount + 1
					else
						readableCount = readableCount + 1
					end
				end
				ns:Print("targetIndexScan:", "readable=" .. readableCount, "secret=" .. secretCount, "err=" .. tostring(stoppedErr or "none"))
			end

			if tracker and rawName then
				local fullNorm, firstNorm = ns.SplitPlayerName(rawName)
				local distinctFirst = (firstNorm and firstNorm ~= fullNorm) and firstNorm or nil
				local guid = ns.SafeUnitGUID("target")
				local cbFull = fullNorm and tracker.castBuffedByName and tracker.castBuffedByName[fullNorm]
				local cbFirst = distinctFirst and tracker.castBuffedByName and tracker.castBuffedByName[distinctFirst]
				local obFull = fullNorm and tracker.otherBlessingsByUnit and tracker.otherBlessingsByUnit[fullNorm]
				local obFirst = distinctFirst and tracker.otherBlessingsByUnit and tracker.otherBlessingsByUnit[distinctFirst]
				local obGuid = guid and tracker.otherBlessingsByUnit and tracker.otherBlessingsByUnit[guid]
				ns:Print("targetTrack:",
					"castFull=" .. tostring(cbFull ~= nil),
					"castFirst=" .. tostring(cbFirst ~= nil),
					"otherFull=" .. tostring(obFull ~= nil),
					"otherFirst=" .. tostring(obFirst ~= nil),
					"otherGuid=" .. tostring(obGuid ~= nil))
			end
		else
			ns:Print("target:", "none")
		end
	end)

	if not ok then
		ns:Print("ERROR:", tostring(err))
	end
	ns:Print("=== end ===")

	local db = ns.db
	if db then
		db.debugLog = debugBuffer
		db.debugAt = date("%Y-%m-%d %H:%M:%S")
	end
	debugBuffer = nil

	ns:Print("|cff33ff99saved to RetPulseDB.debugLog|r. Type |cffffffff/reload|r to flush it to disk.")
end
