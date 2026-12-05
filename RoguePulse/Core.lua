local addonName, ns = ...

-------------------------------------------------------------------------------
-- Client facts (WoW: Forever / Camelot 16001)
-------------------------------------------------------------------------------
ns.printColor = "fff569"
ns.safeEvents = true

-- Rank-independent spell names; IDs differ per rank, so we resolve by name.
ns.SPELLS = {
	HEMORRHAGE        = "Hemorrhage",
	SINISTER_STRIKE   = "Sinister Strike",
	SHANK             = "Shank",
	BACKSTAB          = "Backstab",
	AMBUSH            = "Ambush",
	GARROTE           = "Garrote",
	CHEAP_SHOT        = "Cheap Shot",
	GHOSTLY_STRIKE    = "Ghostly Strike",
	SLICE_AND_DICE    = "Slice and Dice",
	RUPTURE           = "Rupture",
	EVISCERATE        = "Eviscerate",
	DEATH_MARK        = "Death Mark",
	EXPOSE_ARMOR      = "Expose Armor",
	KIDNEY_SHOT       = "Kidney Shot",
	GOUGE             = "Gouge",
	KICK              = "Kick",
	BLIND             = "Blind",
	SAP               = "Sap",
	STEALTH           = "Stealth",
	VANISH            = "Vanish",
	EVASION           = "Evasion",
	SPRINT            = "Sprint",
	FEINT             = "Feint",
	COLD_BLOOD        = "Cold Blood",
	PREPARATION       = "Preparation",
	PREMEDITATION     = "Premeditation",
	BLADE_FLURRY      = "Blade Flurry",
	ADRENALINE_RUSH   = "Adrenaline Rush",
	THROW             = "Throw",
	DEADLY_THROW      = "Deadly Throw",
	BOOT_KNIFE        = "Boot Knife",
	BLOOD_FURY        = "Blood Fury",
	BERSERKING        = "Berserking",
	WILL_OF_FORSAKEN  = "Will of the Forsaken",
	ESCAPE_ARTIST     = "Escape Artist",
	EVERY_MAN         = "Every Man for Himself",
}

ns.POISONS = {
	INSTANT      = "Instant Poison",
	DEADLY       = "Deadly Poison",
	WOUND        = "Wound Poison",
	CRIPPLING    = "Crippling Poison",
	MIND_NUMBING = "Mind-Numbing Poison",
}

-------------------------------------------------------------------------------
-- Saved variables & defaults
-------------------------------------------------------------------------------
local DEFAULTS = {
	enabled = true,
	locked = true,
	scale = 1.0,
	aoe = false,
	autoAoe = true,
	autoAoeThreshold = 2,
	suggestInterrupt = true,
	facingAlert = true,
	suggestBurst = true,
	exposeArmor = false,
	pvpEnabled = true,
	pvpStunLock = true,
	pvpCcBreaker = true,
	pvpGapCloser = true,
	pvpAntiStealth = true,
	pvpAntiImmune = true,
	pvpSmartMatchup = true,
	pvpOffTargetAlert = true,
	pvpDefensive = true,
	pvpPeel = true,
	remindPoisons = true,
	poisonPreset = "auto", -- "auto" | "pve" | "pvp" | "off"
	poisonMhPve = "Instant Poison",
	poisonOhPve = "Deadly Poison",
	poisonMhPvp = "Wound Poison",
	poisonOhPvp = "Crippling Poison",
	remindStealth = true,
	remindFeint = true,
	talentAdvisor = true,
	talentBuild = "pve", -- "pve" | "pvp" | "leveling"
	learnedCooldowns = {},
	sound = true,
	alertSounds = true,
	visibility = "combat", -- "combat" | "target" | "always"
	showOutOfCombat = false,
	combatOnly = true,
	showKeybinds = true,
	nameplateMode = false,
	nameplateBars = true,
	nameplateOffsetX = -4,
	nameplateOffsetY = 0,
	clickToCast = true,
	effects = true,
	portraitRings = true,
	portraitRingGlow = true,
	tooltipClassBorder = true,
	traceEnabled = false,
	logEnabled = false,
	schema = 1,
	position = { point = "BOTTOM", relativePoint = "BOTTOM", x = 0, y = 220 },
}

ns.DEFAULTS = DEFAULTS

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

local function IsPlayerRogue()
	if not UnitClass then return false end
	local _, classFile = UnitClass("player")
	return classFile == "ROGUE"
end

-------------------------------------------------------------------------------
-- Lifecycle
-------------------------------------------------------------------------------
ns:On("ADDON_LOADED", function(_, loadedName)
	if loadedName ~= addonName then return end
	ns.IsRogue = IsPlayerRogue()
	if not ns.IsRogue then return end

	local isFresh = (RoguePulseDB == nil)
	RoguePulseDB = RoguePulseDB or {}
	if isFresh then
		RoguePulseDB.schema = DEFAULTS.schema
	end
	RoguePulseDB = ns.ApplyDefaults(RoguePulseDB, DEFAULTS)
	ns.db = RoguePulseDB
	ns:SyncVisibilityFields()
	ns.db.lastLoad = date and date("%Y-%m-%d %H:%M:%S") or "?"

	ns:InitModules("OnInitialize", true)
end)

ns:On("PLAYER_LOGIN", function()
	if not ns.IsRogue then return end
	ns:InitModules("OnLogin", true)
end)

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------
function ns:HandleSlash(msg)
	if not ns.IsRogue then
		ns:Print("RoguePulse only runs on Rogues.")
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
		ns:Print("frames unlocked — drag to reposition, /rgp lock to save")
		return
	elseif cmd == "visibility" or cmd == "vis" then
		rest = (rest or ""):lower()
		if rest == "combat" or rest == "target" or rest == "always" then
			ns.db.visibility = rest
			ns:SyncVisibilityFields()
			ns:NotifySetting("visibility", rest)
			ns:Print("HUD visibility:", rest)
		else
			ns:Print("usage: /rgp visibility combat | target | always")
		end
		return
	elseif cmd == "combat" then
		local nextVis = (ns.db.visibility == "combat") and "always" or "combat"
		ns.db.visibility = nextVis
		ns:SyncVisibilityFields()
		ns:NotifySetting("visibility", nextVis)
		ns:Print("HUD visibility:", nextVis)
		return
	elseif cmd == "trace" then
		local trace = ns:GetModule("Trace")
		rest = (rest or ""):lower()
		if rest == "on" then
			ns.db.traceEnabled = true
			if trace and trace.Start then trace:Start() end
			ns:Print("trace ON")
		elseif rest == "off" then
			ns.db.traceEnabled = false
			if trace and trace.Stop then trace:Stop() end
			ns:Print("trace OFF and saved to RoguePulseDB.traceLog")
		elseif rest == "dump" then
			if trace and trace.Dump then trace:Dump() end
			ns:Print("state snapshot saved to RoguePulseDB.dump")
		else
			ns:Print("usage: /rgp trace on | off | dump")
		end
		return
	elseif cmd == "aoe" then
		ns.db.aoe = not ns.db.aoe
		ns:NotifySetting("aoe", ns.db.aoe)
		ns:Print("Blade Flurry AoE:", ns.db.aoe and "on" or "off")
		return
	elseif cmd == "pvp" then
		ns.db.pvpEnabled = not ns.db.pvpEnabled
		ns:NotifySetting("pvpEnabled", ns.db.pvpEnabled)
		ns:Print("PvP intelligence:", ns.db.pvpEnabled and "on" or "off")
		return
	elseif cmd == "poisons" then
		ns.db.remindPoisons = not ns.db.remindPoisons
		ns:NotifySetting("remindPoisons", ns.db.remindPoisons)
		ns:Print("poison reminders:", ns.db.remindPoisons and "on" or "off")
		return
	elseif cmd == "log" then
		ns.db.logEnabled = not ns.db.logEnabled
		ns:Print("combat log:", ns.db.logEnabled and "on (writes to RoguePulseDB.combatLog on /reload)" or "off")
		return
	elseif cmd == "effects" then
		ns.db.effects = not (ns.db.effects ~= false)
		ns:NotifySetting("effects", ns.db.effects)
		ns:Print("shadow effects:", ns.db.effects and "on" or "off")
		return
	elseif cmd == "rings" or cmd == "portrait" then
		ns.db.portraitRings = not (ns.db.portraitRings ~= false)
		ns:NotifySetting("portraitRings", ns.db.portraitRings)
		ns:Print("portrait rings:", ns.db.portraitRings and "on" or "off")
		return
	elseif cmd == "sound" then
		ns.db.sound = not ns.db.sound
		ns:NotifySetting("sound", ns.db.sound)
		ns:Print("alert sounds:", ns.db.sound and "on" or "off")
		return
	elseif cmd == "scale" then
		local value = ns.ClampScale(tonumber(rest))
		if not value then
			ns:Print("usage: /rgp scale 0.5 - 2.0")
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
	end

	ns:Print("commands: config | lock | unlock | visibility combat|target|always | combat | trace on|off|dump | aoe | pvp | poisons | log | effects | rings | sound | scale | reset | debug")
end

SLASH_ROGUEPULSE1 = "/roguepulse"
SLASH_ROGUEPULSE2 = "/rgp"
SlashCmdList.ROGUEPULSE = function(msg)
	ns:HandleSlash(msg)
end

-------------------------------------------------------------------------------
-- Addon compartment (names must match the TOC)
-------------------------------------------------------------------------------
function RoguePulse_OnCompartmentClick(_, mouseButton)
	if not ns.IsRogue then
		ns:Print("RoguePulse only runs on Rogues.")
		return
	end
	if mouseButton == "RightButton" then
		if ns.OpenOptions then ns:OpenOptions() end
	elseif ns.ToggleVisibility then
		ns.ToggleVisibility()
	elseif ns.db then
		ns.db.enabled = not ns.db.enabled
		ns:NotifySetting("enabled", ns.db.enabled)
	end
end

function RoguePulse_OnCompartmentEnter(_, buttonFrame)
	GameTooltip:SetOwner(buttonFrame, "ANCHOR_LEFT")
	GameTooltip:AddLine(addonName)
	if not ns.IsRogue then
		GameTooltip:AddLine("Rogue only", 0.7, 0.7, 0.7)
	else
		local state = (ns.db and ns.db.enabled) and "|cff33ff99Enabled|r" or "|cffff5555Disabled|r"
		GameTooltip:AddLine("Status: " .. state, 1, 1, 1)
		GameTooltip:AddLine("Left-click: toggle\nRight-click: options", 0.9, 0.9, 0.9)
	end
	GameTooltip:Show()
end

function RoguePulse_OnCompartmentLeave()
	GameTooltip:Hide()
end

-------------------------------------------------------------------------------
-- Debug probe
-------------------------------------------------------------------------------
local function Report(label, ...)
	local parts = {}
	local args = { ... }
	for i = 1, 4 do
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
	local ok, a, b, c, d = pcall(fn)
	if not ok then
		ns:Print(label .. ":", "|cffff5555error|r", tostring(a))
		return
	end
	Report(label, a, b, c, d)
end

function ns:RunDebug()
	debugBuffer = {}
	ns:Print("=== RoguePulse debug ===")

	local ok, err = pcall(function()
		if GetBuildInfo then
			local version, build, buildDate, toc = GetBuildInfo()
			ns:Print("client:", tostring(version), tostring(build), tostring(buildDate), "toc", tostring(toc))
		end
		ns:Print("project:", tostring(WOW_PROJECT_ID), "camelot", tostring(WOW_PROJECT_CAMELOT), "IsForever", tostring(ns.IsForever))

		Probe("SpellIDs", function()
			if not C_Spell or not C_Spell.GetSpellIDForSpellIdentifier then return "missing" end
			local parts = {}
			for _, name in pairs(ns.SPELLS) do
				local id = C_Spell.GetSpellIDForSpellIdentifier(name)
				if id then
					parts[#parts + 1] = name .. "=" .. tostring(id)
				end
			end
			table.sort(parts)
			return #parts > 0 and table.concat(parts, " ") or "none"
		end)

		Probe("poisons", function()
			if not GetWeaponEnchantInfo then return "missing" end
			local hasMH, expMH, chargesMH, idMH, hasOH, expOH, chargesOH, idOH = GetWeaponEnchantInfo()
			local function fmtExp(v)
				if ns.IsSecret(v) then return "SECRET" end
				if type(v) == "number" then return string.format("%.0fs", v / 1000) end
				return "0s"
			end
			return string.format("MH=%s(rem=%s,chg=%s,id=%s) OH=%s(rem=%s,chg=%s,id=%s)",
				ns.Safe(hasMH, "false"),
				fmtExp(expMH),
				ns.Safe(chargesMH, "0"),
				ns.Safe(idMH, "0"),
				ns.Safe(hasOH, "false"),
				fmtExp(expOH),
				ns.Safe(chargesOH, "0"),
				ns.Safe(idOH, "0"))
		end)

		Probe("ComboPoints", function()
			if not GetComboPoints then return "missing" end
			return GetComboPoints("player", "target")
		end)

		Probe("Energy", function()
			if not UnitPower then return "missing" end
			return UnitPower("player", 3), UnitPowerMax and UnitPowerMax("player", 3) or nil
		end)

		Probe("Secrecy", function()
			if not C_Secrets or not C_Secrets.ShouldAurasBeSecret then return "missing" end
			return "aurasSecret=" .. tostring(C_Secrets.ShouldAurasBeSecret()),
				"cdSecret=" .. tostring(C_Secrets.ShouldCooldownsBeSecret and C_Secrets.ShouldCooldownsBeSecret())
		end)

		local talents = ns:GetModule("Talents")
		if talents and talents.DumpLiveTree then
			for _, line in ipairs(talents:DumpLiveTree()) do
				ns:Print("talent:", line)
			end
		end

		local tracker = ns:GetModule("CombatTracker")
		if tracker and tracker.DebugState then
			ns:Print("tracker:", tracker:DebugState())
		end

		local pq = ns:GetModule("PriorityQueue")
		if pq and pq.DebugState then
			ns:Print("queue:", pq:DebugState())
		end

		if ns.db then
			ns:Print("config:",
				"enabled=" .. tostring(ns.db.enabled),
				"vis=" .. tostring(ns.db.visibility),
				"pvp=" .. tostring(ns.db.pvpEnabled),
				"poisonPreset=" .. tostring(ns.db.poisonPreset),
				"talentBuild=" .. tostring(ns.db.talentBuild))
		end
	end)

	if not ok then
		ns:Print("debug error:", tostring(err))
	end
	ns:Print("=== end ===")

	if ns.db then
		ns.db.debugLog = debugBuffer
		ns.db.debugAt = date and date("%Y-%m-%d %H:%M:%S") or "?"
	end
	debugBuffer = nil

	ns:Print("|cff33ff99saved to RoguePulseDB.debugLog|r. Type |cffffffff/reload|r to flush it to disk.")
end
