local addonName, ns = ...

-------------------------------------------------------------------------------
-- Client facts
-------------------------------------------------------------------------------
-- WoW: Forever is the Camelot game type inside the Mainline client family.
-- Midnight's addon restrictions apply: no combat log, secret values in combat.
ns.printColor = "c8a44a"
ns.CURSEFORGE_URL = "https://www.curseforge.com/wow/addons/retpulse/comments"
ns.GITHUB_ISSUES_URL = "https://github.com/mihaimyh/wow-forever-addons/issues/new/choose"

ns._onErrorRecorded = function()
	if ns._errorHintShown then return end
	ns._errorHintShown = true
	ns:Print("caught an error — type |cffffffff/rp bug|r to copy a bug report.")
end

-- ID-backed localized spell registry. Reference spell IDs resolve to the
-- client's localized spell name so ranked spell APIs (C_Spell.*,
-- SecureActionButtonTemplate, Keybinds) work in every WoW client language.
ns.SPELL_FALLBACKS = {
	JUDGEMENT                = "Judgement",
	HOLY_STRIKE              = "Holy Strike",
	EXORCISM                 = "Exorcism",
	CONSECRATION             = "Consecration",
	HAMMER_OF_WRATH          = "Hammer of Wrath",
	HAMMER_OF_JUSTICE        = "Hammer of Justice",
	HOLY_SHOCK               = "Holy Shock",
	HOLY_WRATH               = "Holy Wrath",
	SEAL_COMMAND             = "Seal of Command",
	SEAL_RIGHT               = "Seal of Righteousness",
	SEAL_FURY                = "Seal of Fury",
	SEAL_CRUSADER            = "Seal of the Crusader",
	SEAL_JUSTICE             = "Seal of Justice",
	SEAL_LIGHT               = "Seal of Light",
	SEAL_WISDOM              = "Seal of Wisdom",
	BLESSING_KINGS           = "Blessing of Kings",
	GREATER_BLESSING_KINGS   = "Greater Blessing of Kings",
	BLESSING_MIGHT           = "Blessing of Might",
	GREATER_BLESSING_MIGHT   = "Greater Blessing of Might",
	BLESSING_WISDOM          = "Blessing of Wisdom",
	GREATER_BLESSING_WISDOM  = "Greater Blessing of Wisdom",
	BLESSING_FREEDOM         = "Blessing of Freedom",
	BLESSING_PROTECTION      = "Blessing of Protection",
	BLESSING_SACRIFICE       = "Blessing of Sacrifice",
	BLESSING_SALVATION       = "Blessing of Salvation",
	GREATER_BLESSING_SALVATION = "Greater Blessing of Salvation",
	BLESSING_SANCTUARY       = "Blessing of Sanctuary",
	GREATER_BLESSING_SANCTUARY = "Greater Blessing of Sanctuary",
	BLESSING_LIGHT           = "Blessing of Light",
	GREATER_BLESSING_LIGHT   = "Greater Blessing of Light",
	AURA_RETRIBUTION         = "Retribution Aura",
	AURA_SANCTITY            = "Sanctity Aura",
	AURA_DEVOTION            = "Devotion Aura",
	AURA_CONCENTRATION       = "Concentration Aura",
	AURA_SHADOW_RES          = "Shadow Resistance Aura",
	AURA_FROST_RES           = "Frost Resistance Aura",
	AURA_FIRE_RES            = "Fire Resistance Aura",
	UNSEALED_WRATH           = "Unsealed Wrath",
	PURIFY                   = "Purify",
	CLEANSE                  = "Cleanse",
	RIGHTEOUS_FURY           = "Righteous Fury",
	AVENGING_WRATH           = "Avenging Wrath",
	BLOOD_FURY               = "Blood Fury",
	BERSERKING               = "Berserking",
	REPENTANCE               = "Repentance",
	TURN_UNDEAD              = "Turn Undead",
	LAY_ON_HANDS             = "Lay on Hands",
	WILL_OF_FORSAKEN         = "Will of the Forsaken",
	DIVINE_SHIELD            = "Divine Shield",
	DIVINE_PROTECTION        = "Divine Protection",
	EVERY_MAN                = "Every Man for Himself",
	BLINK                    = "Blink",
}

ns.SPELL_IDS = {
	JUDGEMENT                  = 20271,
	HOLY_STRIKE                = 678,
	EXORCISM                   = 879,
	CONSECRATION               = 26573,
	HAMMER_OF_WRATH            = 24275,
	HAMMER_OF_JUSTICE          = 853,
	HOLY_SHOCK                 = 20473,
	HOLY_WRATH                 = 2812,
	SEAL_COMMAND               = 20375,
	SEAL_RIGHT                 = { 21084, 20288 },
	SEAL_FURY                  = 1311656,
	SEAL_CRUSADER              = { 21082, 20305 },
	SEAL_JUSTICE               = 20164,
	SEAL_LIGHT                 = 20165,
	SEAL_WISDOM                = 20166,
	BLESSING_KINGS             = 20217,
	GREATER_BLESSING_KINGS     = 25898,
	BLESSING_MIGHT             = { 19740, 19834, 19835 },
	GREATER_BLESSING_MIGHT     = 25782,
	BLESSING_WISDOM            = { 19742, 19850 },
	GREATER_BLESSING_WISDOM    = 25894,
	BLESSING_FREEDOM           = 1044,
	BLESSING_PROTECTION        = { 1022, 5599 },
	BLESSING_SACRIFICE         = 6940,
	BLESSING_SALVATION         = 1038,
	GREATER_BLESSING_SALVATION = 25895,
	BLESSING_SANCTUARY         = 20911,
	GREATER_BLESSING_SANCTUARY = 25899,
	BLESSING_LIGHT             = 19977,
	GREATER_BLESSING_LIGHT     = 25890,
	AURA_RETRIBUTION           = 7294,
	AURA_SANCTITY              = 20218,
	AURA_DEVOTION              = { 465, 643 },
	AURA_CONCENTRATION         = 19746,
	AURA_SHADOW_RES            = 19876,
	AURA_FROST_RES             = 19888,
	AURA_FIRE_RES              = 19891,
	UNSEALED_WRATH             = 1310735,
	PURIFY                     = 1152,
	CLEANSE                    = 4987,
	RIGHTEOUS_FURY             = 25780,
	AVENGING_WRATH             = 31884,
	BLOOD_FURY                 = 20572,
	BERSERKING                 = { 20554, 26297 },
	REPENTANCE                 = 20066,
	TURN_UNDEAD                = { 2878, 5627, 10326 },
	LAY_ON_HANDS               = { 633, 2800, 10310 },
	WILL_OF_FORSAKEN           = 7744,
	DIVINE_SHIELD              = 642,
	DIVINE_PROTECTION          = { 498, 5573 },
	EVERY_MAN                  = 59752,
	BLINK                      = 1953,
}

ns.HEAL_SPELL_DEFS = {
	{ 2061,  "Flash Heal" },
	{ 2060,  "Greater Heal" },
	{ 2054,  "Heal" },
	{ 2050,  "Lesser Heal" },
	{ 32546, "Binding Heal" },
	{ 596,   "Prayer of Healing" },
	{ 635,   "Holy Light" },
	{ 19750, "Flash of Light" },
	{ 5185,  "Healing Touch" },
	{ 8936,  "Regrowth" },
	{ 331,   "Healing Wave" },
	{ 8004,  "Lesser Healing Wave" },
	{ 1064,  "Chain Heal" },
}

ns.PVP_TRINKET_SPELL_IDS = {
	[23273] = true,
	[23274] = true,
	[23275] = true,
	[23276] = true,
	[23277] = true,
	[23278] = true,
	[5579]  = true,
	[42292] = true,
	[59752] = true,
}

ns.KEY_BY_FALLBACK = {}
for key, fallback in pairs(ns.SPELL_FALLBACKS) do
	ns.KEY_BY_FALLBACK[fallback] = key
end

ns.SPELLS = ns.SPELLS or {}
ns.spellsVersion = ns.spellsVersion or 0

local function ResolveSpellEntry(idOrList, fallback)
	if type(idOrList) == "table" then
		for _, id in ipairs(idOrList) do
			local nm = ns.GetSpellNameByID(id)
			if nm and nm ~= "" then return nm end
		end
	elseif type(idOrList) == "number" then
		local nm = ns.GetSpellNameByID(idOrList)
		if nm and nm ~= "" then return nm end
	end
	return fallback
end

local function ComputeSharedSpacePrefix(a, b)
	if type(a) ~= "string" or type(b) ~= "string" then return nil end
	local limit = math.min(#a, #b)
	local lastSpace = 0
	for i = 1, limit do
		local ba = a:byte(i)
		if ba ~= b:byte(i) then break end
		if ba == 32 then lastSpace = i end
	end
	if lastSpace > 0 then
		return a:sub(1, lastSpace)
	end
	return nil
end

function ns.ResolveSpells()
	local S = ns.SPELLS
	local keyByName = {}
	for key, fallback in pairs(ns.SPELL_FALLBACKS) do
		local resolved = ResolveSpellEntry(ns.SPELL_IDS[key], fallback)
		S[key] = resolved
		if resolved and resolved ~= "" and not keyByName[resolved] then
			keyByName[resolved] = key
		end
	end
	ns.KEY_BY_NAME = keyByName
	ns.spellsVersion = (ns.spellsVersion or 0) + 1

	ns.SEAL_NAMES = {
		[S.SEAL_COMMAND]  = true,
		[S.SEAL_RIGHT]    = true,
		[S.SEAL_FURY]     = true,
		[S.SEAL_CRUSADER] = true,
		[S.SEAL_JUSTICE]  = true,
		[S.SEAL_LIGHT]    = true,
		[S.SEAL_WISDOM]   = true,
	}

	local greaterByBase = {
		[S.BLESSING_KINGS]     = S.GREATER_BLESSING_KINGS,
		[S.BLESSING_MIGHT]     = S.GREATER_BLESSING_MIGHT,
		[S.BLESSING_WISDOM]    = S.GREATER_BLESSING_WISDOM,
		[S.BLESSING_SALVATION] = S.GREATER_BLESSING_SALVATION,
		[S.BLESSING_SANCTUARY] = S.GREATER_BLESSING_SANCTUARY,
		[S.BLESSING_LIGHT]     = S.GREATER_BLESSING_LIGHT,
	}
	local baseByGreater = {}
	for baseName, greaterName in pairs(greaterByBase) do
		if greaterName and greaterName ~= "" then
			baseByGreater[greaterName] = baseName
		end
	end
	ns.GREATER_BLESSING_BY_BASE = greaterByBase
	ns.BASE_BLESSING_BY_GREATER = baseByGreater

	ns.STAT_BLESSING_LIST = {
		S.BLESSING_KINGS,
		S.GREATER_BLESSING_KINGS,
		S.BLESSING_MIGHT,
		S.GREATER_BLESSING_MIGHT,
		S.BLESSING_WISDOM,
		S.GREATER_BLESSING_WISDOM,
	}
	ns.STAT_BLESSING_NAMES = {}
	for _, nm in ipairs(ns.STAT_BLESSING_LIST) do
		ns.STAT_BLESSING_NAMES[nm] = true
	end

	ns.NON_STAT_BLESSING_NAMES = {
		[S.BLESSING_FREEDOM]           = true,
		[S.BLESSING_PROTECTION]        = true,
		[S.BLESSING_SACRIFICE]         = true,
		[S.BLESSING_SALVATION]         = true,
		[S.GREATER_BLESSING_SALVATION] = true,
		[S.BLESSING_SANCTUARY]         = true,
		[S.GREATER_BLESSING_SANCTUARY] = true,
		[S.BLESSING_LIGHT]             = true,
		[S.GREATER_BLESSING_LIGHT]     = true,
	}

	ns.BLESSING_NAMES = {}
	for nm in pairs(ns.STAT_BLESSING_NAMES) do ns.BLESSING_NAMES[nm] = true end
	for nm in pairs(ns.NON_STAT_BLESSING_NAMES) do ns.BLESSING_NAMES[nm] = true end

	ns.PALADIN_AURA_LIST = {
		S.AURA_RETRIBUTION,
		S.AURA_SANCTITY,
		S.AURA_DEVOTION,
		S.AURA_CONCENTRATION,
	}
	ns.PALADIN_AURA_NAMES = {
		[S.AURA_RETRIBUTION]   = true,
		[S.AURA_SANCTITY]      = true,
		[S.AURA_DEVOTION]      = true,
		[S.AURA_CONCENTRATION] = true,
		[S.AURA_SHADOW_RES]    = true,
		[S.AURA_FROST_RES]     = true,
		[S.AURA_FIRE_RES]      = true,
	}

	local healIds, healNames = {}, {}
	for _, def in ipairs(ns.HEAL_SPELL_DEFS) do
		local id, fallback = def[1], def[2]
		healIds[id] = true
		healNames[fallback] = true
		local loc = ns.GetSpellNameByID(id)
		if loc and loc ~= "" then healNames[loc] = true end
	end
	ns.HEAL_SPELL_IDS = healIds
	ns.HEAL_SPELL_NAMES = healNames

	local trinketNames = {}
	for id in pairs(ns.PVP_TRINKET_SPELL_IDS) do
		local loc = ns.GetSpellNameByID(id)
		if loc and loc ~= "" then trinketNames[loc] = true end
	end
	ns.PVP_TRINKET_SPELL_NAMES = trinketNames

	local function ResolveCreatureTypes(defaults, typeIDs)
		local map = {}
		for k, v in pairs(defaults) do map[k] = v end
		if C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo then
			for _, typeID in ipairs(typeIDs) do
				local okT, info = pcall(C_CreatureInfo.GetCreatureTypeInfo, typeID)
				if okT and type(info) == "table" and not ns.IsSecret(info) then
					local okN, nm = pcall(function() return info.name end)
					if okN and ns.IsReadable(nm) and type(nm) == "string" and nm ~= "" then
						map[nm] = true
					end
				end
			end
		end
		return map
	end
	ns.EXORCISM_CREATURE_TYPES = ResolveCreatureTypes({ ["Undead"] = true, ["Demon"] = true }, { 3, 6 })
	ns.UNDEAD_CREATURE_TYPES = ResolveCreatureTypes({ ["Undead"] = true }, { 6 })
	ns.HUMANOID_CREATURE_TYPES = ResolveCreatureTypes({ ["Humanoid"] = true }, { 7 })

	ns.SEAL_PREFIX = ComputeSharedSpacePrefix(S.SEAL_RIGHT, S.SEAL_COMMAND)
end

function ns.SpellKeyForName(value)
	if type(value) ~= "string" or value == "" then return nil end
	if ns.SPELLS and ns.SPELLS[value] ~= nil then return value end
	if ns.KEY_BY_NAME and ns.KEY_BY_NAME[value] then return ns.KEY_BY_NAME[value] end
	if ns.KEY_BY_FALLBACK and ns.KEY_BY_FALLBACK[value] then return ns.KEY_BY_FALLBACK[value] end
	return nil
end

function ns.ResolveSpellSetting(value, fallbackKey)
	if type(value) == "string" and value ~= "" then
		if ns.SPELLS and ns.SPELLS[value] then return ns.SPELLS[value] end
		local key = (ns.KEY_BY_FALLBACK and ns.KEY_BY_FALLBACK[value]) or (ns.KEY_BY_NAME and ns.KEY_BY_NAME[value])
		if key and ns.SPELLS and ns.SPELLS[key] then return ns.SPELLS[key] end
		return value
	end
	return fallbackKey and ns.SPELLS and ns.SPELLS[fallbackKey] or nil
end

function ns.IsSealName(name)
	if type(name) ~= "string" then return false end
	if ns.SEAL_NAMES and ns.SEAL_NAMES[name] then return true end
	return name:find("^Seal of ") ~= nil
end

function ns.IsGreaterBlessingName(name)
	if type(name) ~= "string" then return false end
	if ns.BASE_BLESSING_BY_GREATER and ns.BASE_BLESSING_BY_GREATER[name] ~= nil then return true end
	return name:find("^Greater ") ~= nil
end

function ns.GetBaseBlessingName(name)
	if type(name) ~= "string" then return nil end
	if ns.BASE_BLESSING_BY_GREATER and ns.BASE_BLESSING_BY_GREATER[name] then
		return ns.BASE_BLESSING_BY_GREATER[name]
	end
	return (name:gsub("^Greater ", ""))
end

function ns.GetGreaterBlessingName(baseName)
	if type(baseName) ~= "string" then return nil end
	if ns.GREATER_BLESSING_BY_BASE and ns.GREATER_BLESSING_BY_BASE[baseName] then
		return ns.GREATER_BLESSING_BY_BASE[baseName]
	end
	return "Greater " .. baseName
end

function ns.IsBlessingName(name)
	if type(name) ~= "string" then return false end
	if ns.BLESSING_NAMES and ns.BLESSING_NAMES[name] then return true end
	return name:find("^Blessing of ") ~= nil or name:find("^Greater Blessing of ") ~= nil
end

function ns.IsStatBlessingName(name)
	if type(name) ~= "string" then return false end
	if ns.NON_STAT_BLESSING_NAMES and ns.NON_STAT_BLESSING_NAMES[name] then return false end
	if ns.STAT_BLESSING_NAMES and ns.STAT_BLESSING_NAMES[name] then return true end
	return name:find("^Blessing of ") ~= nil or name:find("^Greater Blessing of ") ~= nil
end

function ns.IsAuraName(name)
	if type(name) ~= "string" then return false end
	if ns.PALADIN_AURA_NAMES and ns.PALADIN_AURA_NAMES[name] then return true end
	return name:find(" Aura$") ~= nil
end

local function MatchCreatureType(creatureName, creatureTypeID, targetID, targetID2, typeTable)
	if ns.IsReadable(creatureTypeID) and type(creatureTypeID) == "number" then
		return creatureTypeID == targetID or (targetID2 ~= nil and creatureTypeID == targetID2)
	end
	if ns.IsReadable(creatureName) and type(creatureName) == "string" and creatureName ~= "" then
		return (typeTable and typeTable[creatureName] == true) or false
	end
	return nil
end

function ns.IsUndeadOrDemonCreatureType(creatureName, creatureTypeID)
	return MatchCreatureType(creatureName, creatureTypeID, 3, 6, ns.EXORCISM_CREATURE_TYPES)
end

function ns.IsUndeadCreatureType(creatureName, creatureTypeID)
	return MatchCreatureType(creatureName, creatureTypeID, 6, nil, ns.UNDEAD_CREATURE_TYPES)
end

function ns.IsHumanoidCreatureType(creatureName, creatureTypeID)
	return MatchCreatureType(creatureName, creatureTypeID, 7, nil, ns.HUMANOID_CREATURE_TYPES)
end

function ns.FormatShortSealName(sealName)
	if type(sealName) ~= "string" then return "" end
	local prefix = ns.SEAL_PREFIX
	if type(prefix) == "string" and prefix ~= "" and sealName:sub(1, #prefix) == prefix then
		return sealName:sub(#prefix + 1)
	end
	return (sealName:gsub("^Seal of ", ""))
end

ns.ResolveSpells()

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
	rangeAlert = true,       -- show OUT OF RANGE / RANGE! alert when target is too far away to hit
	suggestBurst = true,     -- suggest Avenging Wrath / racials / on-use trinkets on worldboss
	pvpEnabled = true,       -- PvP intelligence against hostile players / in Battlegrounds (zero effect on PvE)
	pvpStunCombo = true,     -- HoJ -> Judgement of Command double-damage combo on players
	pvpEchoTwist = true,     -- Unsealed Wrath Echo detonation in PvP (3x Command -> 1x Righteousness -> Command; never Fury)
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
	visibility = "combat",       -- "combat" | "target" | "always" | "never"
	showOutOfCombat = false,     -- legacy mirror of visibility
	combatOnly = true,           -- legacy mirror of visibility
	showKeybinds = true,         -- show action-bar keybind badges on icons
	nameplateMode = false,       -- attach compact rotation icons to target nameplate when visible
	nameplateBars = true,        -- show mini swing bar, seal expiration bar & echo pips in nameplate mode
	nameplateOffsetX = -4,       -- horizontal offset (px) from left edge of target nameplate
	nameplateOffsetY = 0,        -- vertical offset (px) from target nameplate
	clickToCast = true,          -- click the HUD icon to cast the recommendation (out of combat only)
	schema = 7,
	twistWithoutTalent = false, -- twist below 40, as the sim video advises
	bracketMode = "video",       -- "video" (3 brackets, per the deep dive) or "icy" (2)
	bracketsIcy = false,         -- legacy mirror of bracketMode
	weaponTooltipHint = true,    -- show 1-line speed bracket & seal hint on melee weapon tooltips
	traceEnabled = false,        -- opt-in flight recorder (/rp trace on)
	logEnabled = false,          -- opt-in combat log (/rp log)
	forceUnsealedWrath = false,  -- manual override when the passive stays invisible
	effects = true,             -- holy aura, sparks and burst around the icon
	echoDetonateFx = true,      -- radiant on-screen burst when Unsealed Wrath echoes are consumed
	echoDetonateStyle = "radiant", -- "radiant" | "shockwave" | "sparks" | "banner" | "flash"
	echoDetonateIntensity = 1.0,   -- visual strength & size multiplier (0.3 - 1.8)
	echoDetonateX = 0,             -- horizontal offset from screen center (-400 to 400)
	echoDetonateY = 150,           -- vertical offset from screen center (-350 to 350)
	portraitRings = true,       -- class-colored rings around player & player-target portraits
	portraitRingGlow = true,    -- subtle class-colored glow around portrait rings
	tooltipClassBorder = true,  -- class-colored mouseover tooltip border on players
	ccWheelEnabled = true,      -- mouseover radial CC & Support wheel
	ccWheelMode = "focus",      -- "focus" | "target"
	ccWheelClearFocus = true,   -- /clearfocus after cast or cancel in focus mode
	ccWheelAutoClose = true,    -- auto-close wheel on petal click in combat (off = stay open until right-click/center/keybind)
	ccWheelScale = 1.0,         -- wheel scale (0.6 - 1.8)
	ccWheelSpellHoJ = true,
	ccWheelSpellRepentance = true,
	ccWheelSpellTurnUndead = true,
	ccWheelSpellJudgement = true,
	ccWheelSpellHoW = true,
	ccWheelSpellExorcism = true,
	ccWheelSpellBoP = true,
	ccWheelSpellFreedom = true,
	ccWheelSpellSacrifice = true,
	ccWheelSpellCleanse = true,
	ccWheelSpellLayOnHands = true,
	wizardSeenByChar = {},      -- per-character first-run SetupWizard version map
	position = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 220 },
	manual = {
		sealA = "SEAL_COMMAND",
		stacksA = 3,
		sealB = "SEAL_RIGHT",
		stacksB = 1,
	},
}

ns.DEFAULTS = DEFAULTS

-- Debug output is written into RetPulseDB.debugLog and flushed to disk by the
-- next /reload, so nothing has to be copied out of the game client.
local debugBuffer

ns._onPrintLine = function(line)
	if debugBuffer then
		table.insert(debugBuffer, line)
	end
end

function ns.DefaultPosition()
	return { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 220 }
end

function ns:SyncVisibilityFields()
	if not ns.db then return end
	local vis = ns.db.visibility
	if vis ~= "combat" and vis ~= "target" and vis ~= "always" and vis ~= "never" then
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
	local wheel = ns:GetModule("CCWheel")
	if wheel and wheel.RefreshConfig then
		wheel:RefreshConfig()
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

	ns.ResolveSpells()
	local curLocale = (GetLocale and GetLocale()) or "enUS"

	local isFresh = (RetPulseDB == nil)
	RetPulseDB = RetPulseDB or {}
	if isFresh then
		RetPulseDB.schema = DEFAULTS.schema
		RetPulseDB.locale = curLocale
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
		if schema < 7 then
			if type(RetPulseDB.manual) == "table" then
				local kA = ns.SpellKeyForName(RetPulseDB.manual.sealA)
				if kA then RetPulseDB.manual.sealA = kA end
				local kB = ns.SpellKeyForName(RetPulseDB.manual.sealB)
				if kB then RetPulseDB.manual.sealB = kB end
			end
			if type(RetPulseDB.learnedCooldowns) == "table" then
				local remapped = {}
				for spellKeyOrName, cd in pairs(RetPulseDB.learnedCooldowns) do
					local k = ns.KEY_BY_FALLBACK[spellKeyOrName] or ns.SpellKeyForName(spellKeyOrName)
					local targetName = (k and ns.SPELLS[k]) or spellKeyOrName
					remapped[targetName] = cd
				end
				RetPulseDB.learnedCooldowns = remapped
			end
			if type(RetPulseDB.lastOwnBlessing) == "table" and RetPulseDB.lastOwnBlessing.name then
				local k = ns.SpellKeyForName(RetPulseDB.lastOwnBlessing.name)
				if k then
					RetPulseDB.lastOwnBlessing.key = k
					RetPulseDB.lastOwnBlessing.name = ns.SPELLS[k]
				end
			end
			schema = 7
		end
		if RetPulseDB.locale and RetPulseDB.locale ~= curLocale then
			if type(RetPulseDB.learnedCooldowns) == "table" then
				local remapped = {}
				for spellName, cd in pairs(RetPulseDB.learnedCooldowns) do
					local k = ns.SpellKeyForName(spellName)
					if k and ns.SPELLS[k] then
						remapped[ns.SPELLS[k]] = cd
					end
				end
				RetPulseDB.learnedCooldowns = remapped
			end
			if type(RetPulseDB.lastOwnBlessing) == "table" then
				local k = RetPulseDB.lastOwnBlessing.key or ns.SpellKeyForName(RetPulseDB.lastOwnBlessing.name)
				if k and ns.SPELLS[k] then
					RetPulseDB.lastOwnBlessing.key = k
					RetPulseDB.lastOwnBlessing.name = ns.SPELLS[k]
				else
					RetPulseDB.lastOwnBlessing = nil
				end
			end
		end
		RetPulseDB.locale = curLocale
		RetPulseDB.schema = schema
	end
	RetPulseDB = ns.ApplyDefaults(RetPulseDB, DEFAULTS)
	ns.db = RetPulseDB
	ns:SyncVisibilityFields()
	ns.db.bracketsIcy = (ns.db.bracketMode == "icy")
	ns.db.lastLoad = date("%Y-%m-%d %H:%M:%S")

	ns:InitModules("OnInitialize", true)
end)

ns:On("PLAYER_LOGIN", function()
	if not ns.IsPaladin then return end
	ns.ResolveSpells()
	ns:InitModules("OnLogin", true)
end)

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------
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
		if rest == "off" or rest == "hide" or rest == "none" then
			rest = "never"
		end
		if rest == "combat" or rest == "target" or rest == "always" or rest == "never" then
			ns.db.visibility = rest
			ns:SyncVisibilityFields()
			ns:NotifySetting("visibility", rest)
			ns:Print("visibility:", rest)
		else
			ns:Print("usage: /retpulse visibility combat | target | always | never")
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
	elseif cmd == "wheel" or cmd == "ccwheel" then
		local wheel = ns:GetModule("CCWheel")
		if wheel and wheel.HandleSlash then
			wheel:HandleSlash(rest)
		else
			ns:Print("CCWheel module is not loaded.")
		end
		return
	elseif cmd == "setup" or cmd == "wizard" then
		local wiz = ns:GetModule("SetupWizard")
		if wiz and wiz.Open then
			wiz:Open(true)
		else
			ns:Print("SetupWizard module is not loaded.")
		end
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
	elseif cmd == "detonate" then
		local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
		sub = (sub or ""):lower()
		arg = (arg or ""):lower()
		local fx = ns:GetModule("FX")
		if sub == "test" or sub == "preview" then
			if fx and fx.PlayEchoDetonate then
				fx:PlayEchoDetonate(3, ns.SPELLS.SEAL_COMMAND, ns.SPELLS.SEAL_RIGHT, true)
			end
			ns:Print("previewing Echo detonation effect (3x)")
		elseif sub == "reset" then
			ns.db.echoDetonateStyle = "radiant"
			ns.db.echoDetonateIntensity = 1.0
			ns.db.echoDetonateX = 0
			ns.db.echoDetonateY = 150
			ns:NotifySetting("echoDetonateStyle", ns.db.echoDetonateStyle)
			ns:NotifySetting("echoDetonateIntensity", ns.db.echoDetonateIntensity)
			ns:NotifySetting("echoDetonateX", ns.db.echoDetonateX)
			ns:NotifySetting("echoDetonateY", ns.db.echoDetonateY)
			if fx and fx.ApplyDetonatePosition then fx:ApplyDetonatePosition() end
			if fx and fx.PlayEchoDetonate then
				fx:PlayEchoDetonate(3, ns.SPELLS.SEAL_COMMAND, ns.SPELLS.SEAL_RIGHT, true)
			end
			ns:Print("Echo detonation settings reset to default.")
		elseif sub == "style" then
			local styles = fx and fx.DETONATE_STYLES
			if arg ~= "" and styles and styles[arg] then
				ns.db.echoDetonateStyle = arg
				ns:NotifySetting("echoDetonateStyle", arg)
				if fx and fx.PlayEchoDetonate then
					fx:PlayEchoDetonate(3, ns.SPELLS.SEAL_COMMAND, ns.SPELLS.SEAL_RIGHT, true)
				end
				ns:Print("Echo detonation style:", arg)
			else
				ns:Print("usage: /rp detonate style radiant | shockwave | sparks | banner | flash")
			end
		else
			if sub == "on" then
				ns.db.echoDetonateFx = true
			elseif sub == "off" then
				ns.db.echoDetonateFx = false
			else
				ns.db.echoDetonateFx = not (ns.db.echoDetonateFx ~= false)
			end
			ns:NotifySetting("echoDetonateFx", ns.db.echoDetonateFx)
			ns:Print("Echo detonation screen effect:", ns.db.echoDetonateFx and "on" or "off")
		end
		return
	elseif cmd == "scale" then
		local value = ns.ClampScale(tonumber(rest))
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
		ns:RunBuffDebug((rest or ""):lower())
		return
	elseif cmd == "feedback" then
		ns:OpenFeedback("feedback")
		return
	elseif cmd == "bug" or cmd == "report" or cmd == "issue" then
		ns:OpenFeedback("bug")
		return
	end

	ns:Print("commands: config | setup | lock | unlock | visibility combat|target|always|never | keybinds | combat | trace on|off|dump | auto | aoe | twist | uw | brackets | log | effects | detonate | rings | wheel | sound | scale | feedback | bug | reset | debug | buffdebug")
end

function ns:BuildBugReportSnapshot()
	local db = ns.db or {}
	local tracker = ns:GetModule("CombatTracker")
	local engine = ns:GetModule("WeaponEngine")

	local addonVersion = "unknown"
	if C_AddOns and C_AddOns.GetAddOnMetadata then
		local okV, ver = pcall(C_AddOns.GetAddOnMetadata, addonName, "Version")
		if okV and ns.IsReadable(ver) and type(ver) == "string" and ver ~= "" then
			addonVersion = ver
		end
	end

	local clientVer, clientBuild, _, toc = "?", "?", "?", "?"
	if GetBuildInfo then
		local okB, v, b, _, t = pcall(GetBuildInfo)
		if okB then
			clientVer = ns.Safe(v, "?")
			clientBuild = ns.Safe(b, "?")
			toc = ns.Safe(t, "?")
		end
	end

	local locale = "?"
	if GetLocale then
		local okL, loc = pcall(GetLocale)
		if okL then locale = ns.Safe(loc, "?") end
	end

	local level = "?"
	if UnitLevel then
		local okLvl, lvl = pcall(UnitLevel, "player")
		if okLvl then level = ns.Safe(lvl, "?") end
	end

	local classFile = (ns.SafeUnitClass and ns.SafeUnitClass("player")) or "?"
	local inCombat = (InCombatLockdown and ns.SafeBool(InCombatLockdown) == true) and true or false
	local aurasSecret = (ns.AreAurasSecret and ns.AreAurasSecret()) and true or false

	local hasUW = engine and engine.hasUnsealedWrath and true or false
	local bracket = (engine and engine.GetBracket and ns.Safe(engine:GetBracket(), "?")) or "?"
	local weaponSpeed = (engine and ns.Safe(engine.weaponSpeed, "?")) or "?"
	local activeSeal = (tracker and tracker.GetActiveSeal and ns.Safe(tracker:GetActiveSeal(), "none")) or "none"
	local echoes = (tracker and tracker.GetEchoes and ns.Safe(tracker:GetEchoes(), "0")) or "0"

	local lines = {
		"**RetPulse Bug Report**",
		string.format("- Version: %s | Client: %s (%s, TOC %s) | Locale: %s",
			tostring(addonVersion), tostring(clientVer), tostring(clientBuild), tostring(toc), tostring(locale)),
		string.format("- Character: Lvl %s %s | Combat: %s | AurasSecret: %s",
			tostring(level), tostring(classFile), tostring(inCombat), tostring(aurasSecret)),
		string.format("- Weapon: speed=%s bracket=%s | UnsealedWrath=%s | Seal=%s | Echoes=%s",
			tostring(weaponSpeed), tostring(bracket), tostring(hasUW), tostring(activeSeal), tostring(echoes)),
		string.format("- Settings: vis=%s nameplate=%s npBars=%s pvp=%s autoAoe=%s(%s) clickCast=%s wheel=%s(%s) build=%s",
			tostring(db.visibility or "combat"),
			tostring(db.nameplateMode == true),
			tostring(db.nameplateBars ~= false),
			tostring(db.pvpEnabled ~= false),
			tostring(db.autoAoe ~= false),
			tostring(db.autoAoeThreshold or 2),
			tostring(db.clickToCast ~= false),
			tostring(db.ccWheelEnabled ~= false),
			tostring(db.ccWheelMode or "focus"),
			tostring(db.talentBuild or "dps")),
		string.format("- LastError: %s", tostring(db.lastError or "none")),
	}
	return table.concat(lines, "\n")
end

function ns:OpenFeedback(focusMode)
	if not (ns.PulseUI and ns.PulseUI.ShowFeedbackDialog) then
		ns:Print("CurseForge:", ns.CURSEFORGE_URL)
		ns:Print("GitHub Issues:", ns.GITHUB_ISSUES_URL)
		return
	end
	return ns.PulseUI.ShowFeedbackDialog({
		addonTitle = "RetPulse",
		frameName = "RetPulseFeedbackDialog",
		focus = focusMode or "feedback",
		links = {
			{
				label = "CurseForge Comments",
				desc = "Questions, quick feedback, and general comments.",
				url = ns.CURSEFORGE_URL,
			},
			{
				label = "GitHub Issues",
				desc = "Bug reports & feature requests (paste the snapshot below).",
				url = ns.GITHUB_ISSUES_URL,
			},
		},
		buildSnapshot = function()
			return ns:BuildBugReportSnapshot()
		end,
	})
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
		local tracker = ns:GetModule("CombatTracker")
		if tracker and tracker.ReadAuraEchoes then
			local stacks = tracker:ReadAuraEchoes()
			if stacks ~= nil then
				return "stacks", stacks
			end
			return "not on player"
		end
		if not C_UnitAuras or not C_UnitAuras.GetPlayerAuraBySpellID then return "missing" end
		local aura = C_UnitAuras.GetPlayerAuraBySpellID(ns.SPELLS.UNSEALED_WRATH)
		if not aura then return "not on player", ns.SPELLS.UNSEALED_WRATH end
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

function ns:RunBuffDebug(arg)
	local tracker = ns:GetModule("CombatTracker")
	if arg == "clear" then
		if tracker then
			tracker.buffEvents = {}
			tracker.lastLoggedBuffSuggestKey = nil
		end
		if ns.db then
			ns.db.buffDebugLog = nil
			ns.db.buffDebugAt = nil
		end
		ns:Print("buffdebug log and events cleared.")
		return
	end

	local stamp = date and date("%Y-%m-%d %H:%M:%S") or "?"
	local log = { "=== RetPulse buffdebug @ " .. stamp .. " ===" }
	local function add(line)
		log[#log + 1] = tostring(line)
	end

	local summaryState = "secret=? bg=? otherPala=?"
	local summaryDecisions = "unavailable"
	local summaryTarget = "none"
	local prevEventCount = (tracker and tracker.buffEvents) and #tracker.buffEvents or 0

	local saved
	if tracker then
		saved = {
			lastSuggestedBuffUnit = tracker.lastSuggestedBuffUnit,
			lastSuggestedBuffGuid = tracker.lastSuggestedBuffGuid,
			lastSuggestedBuffName = tracker.lastSuggestedBuffName,
			lastSuggestedBuffSpell = tracker.lastSuggestedBuffSpell,
			lastSuggestedBuffAt = tracker.lastSuggestedBuffAt,
			lastSuggestedSelfBlessing = tracker.lastSuggestedSelfBlessing,
			lastSuggestedSelfBlessingAt = tracker.lastSuggestedSelfBlessingAt,
			targetBuffCovered = tracker.targetBuffCovered,
			lastLoggedBuffSuggestKey = tracker.lastLoggedBuffSuggestKey,
			eventCount = prevEventCount,
		}
	end

	local ok, err = pcall(function()
		local now = GetTime()
		local shouldSecret = C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()
		local inGroup = IsInGroup and ns.SafeBool(IsInGroup)
		local inRaid = IsInRaid and ns.SafeBool(IsInRaid)
		local members = GetNumGroupMembers and ns.Safe(GetNumGroupMembers(), "0") or "0"
		local pref = (ns.db and ns.db.preferredBlessing) or "auto"
		local remGroup = not (ns.db and ns.db.remindGroupBlessings == false)
		local remAura = not (ns.db and ns.db.remindAura == false)
		local warnRF = not (ns.db and ns.db.warnRighteousFury == false)
		local otherPala = tracker and tracker:HasOtherPaladinInGroup()
		local inBG = tracker and tracker:IsInBattleground()

		summaryState = string.format("secret=%s(tracker=%s) bg=%s group=%s(%s) otherPala=%s pref=%s",
			ns.Safe(shouldSecret, "nil"),
			ns.Safe(tracker and tracker.aurasSecret, "nil"),
			ns.Safe(inBG, "nil"),
			tostring(inGroup),
			tostring(members),
			ns.Safe(otherPala, "nil"),
			tostring(pref))

		add("[STATE]")
		add(string.format("ShouldAurasBeSecret=%s trackerSecret=%s combat=%s group=%s raid=%s members=%s bg=%s otherPala=%s",
			ns.Safe(shouldSecret, "nil"),
			ns.Safe(tracker and tracker.aurasSecret, "nil"),
			tostring(InCombatLockdown()),
			tostring(inGroup),
			tostring(inRaid),
			tostring(members),
			ns.Safe(inBG, "nil"),
			ns.Safe(otherPala, "nil")))
		add(string.format("pref=%s remindGroup=%s remindAura=%s warnRF=%s inferredKings=%s needsAfterDeath=%s auraScanValid=%s ownAura=%s",
			tostring(pref),
			tostring(remGroup),
			tostring(remAura),
			tostring(warnRF),
			ns.Safe(tracker and tracker.inferredOtherKingsDuty, "nil"),
			ns.Safe(tracker and tracker.needsBlessingAfterDeath, "nil"),
			ns.Safe(tracker and tracker.auraScanValid, "nil"),
			tostring(tracker and tracker:GetOwnActiveAuraName() or "none")))

		if tracker then
			local dSelf = tracker:GetMissingBlessing()
			local dTarget, dTargetUnit, dTargetName = tracker:GetMissingTargetBlessing()
			local dGroup, dGroupUnit, dGroupName = tracker:GetMissingGroupBlessing()
			local dAura = tracker:GetMissingAura()
			local dRF = tracker:GetThreatBuffWarning()
			local function fmtSug(s, u, n)
				if not s then return "none" end
				if u then return string.format("%s@%s(%s)", tostring(s), tostring(u), tostring(n or "?")) end
				return tostring(s)
			end
			summaryDecisions = string.format("self=%s target=%s group=%s aura=%s rf=%s",
				fmtSug(dSelf),
				fmtSug(dTarget, dTargetUnit, dTargetName),
				fmtSug(dGroup, dGroupUnit, dGroupName),
				fmtSug(dAura),
				fmtSug(dRF))
			add("[DECISIONS]")
			add(summaryDecisions)
		end

		add("[SECRECY]")
		for _, bName in ipairs(ns.STAT_BLESSING_LIST or {}) do
			local sSecret = C_Secrets and C_Secrets.ShouldSpellAuraBeSecret and (function()
				local okS, v = pcall(C_Secrets.ShouldSpellAuraBeSecret, bName)
				return okS and ns.Safe(v, "nil") or "err"
			end)() or "missing"
			local sLevel = C_Secrets and C_Secrets.GetSpellAuraSecrecy and (function()
				local okL, v = pcall(C_Secrets.GetSpellAuraSecrecy, bName)
				return okL and ns.Safe(v, "nil") or "err"
			end)() or "missing"
			add(string.format("%s: shouldSecret=%s secrecy=%s", bName, tostring(sSecret), tostring(sLevel)))
		end

		if tracker then
			add("[TRACKER]")
			local dutyParts = {}
			for k, exp in pairs(tracker.otherPaladinGroupBlessings or {}) do
				dutyParts[#dutyParts + 1] = string.format("%s=%.0fs", tostring(k), (exp or 0) - now)
			end
			add("groupDuty: " .. (#dutyParts > 0 and table.concat(dutyParts, ", ") or "none"))

			local sgParts = {}
			for k, aName in pairs(tracker.otherSubgroupAuras or {}) do
				sgParts[#sgParts + 1] = tostring(k) .. "=" .. tostring(aName)
			end
			add("otherSubgroupAuras: " .. (#sgParts > 0 and table.concat(sgParts, ", ") or "none"))

			local playerOtherAuraParts = {}
			for aName, on in pairs(tracker.otherAurasOnPlayer or {}) do
				if on then playerOtherAuraParts[#playerOtherAuraParts + 1] = tostring(aName) end
			end
			add("otherAurasOnPlayer: " .. (#playerOtherAuraParts > 0 and table.concat(playerOtherAuraParts, ", ") or "none"))

			local otherClassParts = {}
			for cls, tbl in pairs(tracker.otherBlessingsByClass or {}) do
				if type(tbl) == "table" then
					for bBase, exp in pairs(tbl) do
						if exp and exp > now then
							otherClassParts[#otherClassParts + 1] = string.format("%s:%s=%.0fs", tostring(cls), tostring(bBase), exp - now)
						end
					end
				end
			end
			add("otherBlessingsByClass: " .. (#otherClassParts > 0 and table.concat(otherClassParts, ", ") or "none"))

			local castClassParts = {}
			for cls, exp in pairs(tracker.castBuffedByClass or {}) do
				if exp and exp > now then
					local sp = tracker.castBuffedSpellByClass and tracker.castBuffedSpellByClass[cls]
					castClassParts[#castClassParts + 1] = string.format("%s:%s=%.0fs", tostring(cls), tostring(sp or "?"), exp - now)
				end
			end
			add("castBuffedByClass: " .. (#castClassParts > 0 and table.concat(castClassParts, ", ") or "none"))

			add("[PLAYER]")
			for _, line in ipairs(tracker:InspectUnitBuffs("player")) do
				add(line)
			end

			add("[TARGET]")
			if ns.SafeBool(UnitExists, "target") == true then
				local tLines = tracker:InspectUnitBuffs("target")
				summaryTarget = tLines[1] or "present"
				for _, line in ipairs(tLines) do
					add(line)
				end
			else
				add("none")
			end

			add("[GROUP]")
			local groupCount = 0
			ns.ForEachGroupUnit(function(u)
				if ns.SafeBool(UnitExists, u) == true then
					groupCount = groupCount + 1
					for _, line in ipairs(tracker:InspectUnitBuffs(u)) do
						add(line)
					end
				end
			end)
			if groupCount == 0 then
				add("solo / no other group units")
			end

			add("[EVENTS]")
			local events = tracker.buffEvents
			if events and saved.eventCount > 0 then
				for i = 1, saved.eventCount do
					if events[i] then add(events[i]) end
				end
			else
				add("none")
			end
		end
	end)

	if tracker and saved then
		tracker.lastSuggestedBuffUnit = saved.lastSuggestedBuffUnit
		tracker.lastSuggestedBuffGuid = saved.lastSuggestedBuffGuid
		tracker.lastSuggestedBuffName = saved.lastSuggestedBuffName
		tracker.lastSuggestedBuffSpell = saved.lastSuggestedBuffSpell
		tracker.lastSuggestedBuffAt = saved.lastSuggestedBuffAt
		tracker.lastSuggestedSelfBlessing = saved.lastSuggestedSelfBlessing
		tracker.lastSuggestedSelfBlessingAt = saved.lastSuggestedSelfBlessingAt
		tracker.targetBuffCovered = saved.targetBuffCovered
		tracker.lastLoggedBuffSuggestKey = saved.lastLoggedBuffSuggestKey
		if tracker.buffEvents then
			while #tracker.buffEvents > saved.eventCount do
				table.remove(tracker.buffEvents)
			end
		end
	end

	if not ok then
		add("ERROR: " .. tostring(err))
	end
	add("=== end ===")

	local db = ns.db
	if db then
		db.buffDebugLog = log
		db.buffDebugAt = stamp
		db.debugLog = log
		db.debugAt = stamp
	end

	ns:Print(string.format("=== RetPulse buffdebug (%d lines) ===", #log))
	ns:Print("state:", summaryState)
	ns:Print("decisions:", summaryDecisions)
	ns:Print("target:", summaryTarget)
	ns:Print("events logged:", tostring(prevEventCount))
	ns:Print("|cff33ff99saved to RetPulseDB.buffDebugLog|r. Type |cffffffff/reload|r to flush it to disk. ('/rp buffdebug clear' to reset events)")
end
