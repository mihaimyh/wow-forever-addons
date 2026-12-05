local addonName, ns = ...

-------------------------------------------------------------------------------
-- LevelPulse — Smart XP Buff & Leveling Telemetry Advisor for WoW: Forever
-------------------------------------------------------------------------------
ns.printColor = "efc761"
ns.MAX_LEVEL = 60

-------------------------------------------------------------------------------
-- Locale-safe UTF-8 case folding & verified WoW: Forever 16001 spell/item IDs
-------------------------------------------------------------------------------
function ns.Utf8Lower(str)
	if type(str) ~= "string" then return "" end
	local s = str:lower()
	-- Latin-1 Supplement (U+00C0..U+00DE -> U+00E0..U+00FE, excluding U+00D7 multiplication sign)
	s = s:gsub("\195([\128-\158])", function(c)
		local b = string.byte(c)
		if b == 151 then return "\195\151" end
		return string.char(195, b + 32)
	end)
	-- Cyrillic capital Yo (U+0401 -> U+0451)
	s = s:gsub("\208\129", "\209\145")
	-- Cyrillic capitals (U+0410..U+042F -> U+0430..U+044F)
	s = s:gsub("\208([\144-\175])", function(c)
		local b = string.byte(c)
		if b <= 159 then
			return string.char(208, b + 32)
		end
		return string.char(209, b - 32)
	end)
	return s
end

ns.CAMPFIRE_NEARBY_SPELL_ID = 1283391
ns.BASIC_CAMPFIRE_SPELL_ID = 818

ns.WELL_FED_SPELL_IDS = {
	[1248421] = true,
	[19705] = true, [19706] = true, [19708] = true, [19709] = true,
	[19710] = true, [19711] = true,
	[24799] = true, [24800] = true, [24870] = true, [25694] = true, [25941] = true,
}

ns.WELL_RESTED_SPELL_IDS = {
	[429959] = true,
	[436586] = true,
}

ns.EATING_SPELL_IDS = {
	[433] = true, [434] = true, [435] = true,
	[1127] = true, [1129] = true, [1131] = true,
	[2639] = true, [25700] = true,
}

ns.DRINK_SPELL_IDS = {
	[430] = true, [431] = true, [432] = true,
	[1133] = true, [1135] = true, [1137] = true,
	[22734] = true, [25696] = true,
}

ns.CAMP_BUFF_SPELL_IDS = {
	[7353] = true,
	[1229741] = true,
}

ns.ELIXIR_SPELL_IDS = {
	[17538] = true, [17626] = true, [17627] = true, [17628] = true, [17629] = true,
	[11348] = true, [11390] = true, [17539] = true, [11405] = true, [11406] = true,
	[11334] = true, [3593] = true, [11328] = true, [2374] = true, [3164] = true,
	[3160] = true, [3220] = true, [3219] = true, [2367] = true, [11396] = true,
	[17535] = true, [24363] = true, [26276] = true, [21920] = true, [11474] = true,
	[24382] = true, [17537] = true, [24361] = true, [3222] = true, [3223] = true,
	[11319] = true,
}

ns.SLEEPING_BAG_ITEM_ID = 211527
ns.SLEEPING_BAG_LEGACY_ID = 216645 -- Live Forever 216645 is Mote of Darkness (classID=5); only accept when classID~=5
ns.STUDENT_FODDER_ITEM_ID = 216619

ns.WEAPON_STONE_ITEM_IDS = {
	[2862] = true, [2863] = true, [2871] = true, [7964] = true,
	[12404] = true, [18262] = true, [23122] = true,
	[3239] = true, [3240] = true, [3241] = true, [7965] = true, [12643] = true,
}

ns.SPELLS = {}

local function ResolveFirst(ids, fallback)
	if ns.GetSpellNameByID then
		for _, id in ipairs(ids) do
			local name = ns.GetSpellNameByID(id)
			if type(name) == "string" and name ~= "" then
				return name
			end
		end
	end
	return fallback
end

function ns.ResolveSpells()
	ns.SPELLS.BASIC_CAMPFIRE = ResolveFirst({ 818 }, "Basic Campfire")
	ns.SPELLS.WELL_FED = ResolveFirst({ 1248421, 19705 }, "Well Fed")
	ns.SPELLS.WELL_RESTED = ResolveFirst({ 429959, 436586 }, "Well-Rested")
	ns.SPELLS.CAMPFIRE_NEARBY = ResolveFirst({ 1283391 }, "Campfire Nearby")
	ns.SPELLS.FOOD = ResolveFirst({ 433, 25700 }, "Food")
	ns.SPELLS.COZY_FIRE = ResolveFirst({ 7353 }, "Cozy Fire")
end

function ns.GetLocalizedXPKeywords()
	local out = {}
	local seen = {}
	local function add(raw)
		if not ns.IsReadable(raw) or type(raw) ~= "string" then return end
		local clean = raw:gsub("[:：%.%!%?]+$", ""):gsub("^%s+", ""):gsub("%s+$", "")
		local low = ns.Utf8Lower(clean)
		if low ~= "" and #low >= 2 and not seen[low] then
			seen[low] = true
			out[#out + 1] = low
		end
	end
	add("experience")
	add(EXPERIENCE_COLON)
	add(XP)
	return out
end

ns.ResolveSpells()

local DEFAULTS = {
	enabled = true,
	locked = true,
	scale = 1.0,
	visibility = "pill",         -- "pill" (Adaptive Command Pill) | "alerts" (hide when fully buffed) | "always"
	smartContext = true,         -- suppress consumable nags in Inns/Cities, Mounted, and on Flight Paths
	earlyRefreshSeconds = 90,    -- remind when < 90s remain on Well Fed / Camp / Well-Rested
	snoozeMinutes = 15,          -- Right-click snooze duration (minutes)
	foodMode = "best",           -- "best" (highest usable level/stats) | "cheapest" (lowest vendor price / biggest stack)
	foodTierAlerts = true,       -- announce newly unlocked Well Fed food bracket on level-up
	trackFood = true,            -- Well Fed (+5% kill XP)
	trackCampfireSit = true,     -- /sit when Campfire Nearby (1283391) is detected
	trackCampfirePlace = true,   -- place own Basic/Journeyman/Expert Campfire outdoors
	trackSleepingBag = true,     -- Cozy Sleeping Bag (+1..3% XP, 2h)
	trackStudentFodder = true,   -- Student Fodder (Rested XP chunk)
	trackElixirs = false,        -- opt-in: suggest stat Elixirs carried in bags
	trackWeaponStones = false,   -- opt-in: suggest Sharpening / Weightstones carried in bags
	readySound = true,           -- subtle chime when eating / camping / 3/3 sleeping bag completes
	expireSound = true,          -- notification sound when Well Fed, Camp, or Cozy Sleeping Bag expires
	promptSound = false,         -- optional sound when a new XP buff becomes missing
	visualEffects = true,        -- procedural glow & pulse effects when XP bonuses are missing
	forceAtMaxLevel = false,     -- allow testing HUD at level 60
	position = { point = "TOP", relativePoint = "TOP", x = 0, y = -110 },
}

local CHAR_DEFAULTS = {
	lastCampCompletedAt = 0,
	snoozedUntil = {},
}

ns.DEFAULTS = DEFAULTS
ns.CHAR_DEFAULTS = CHAR_DEFAULTS

function ns.DefaultPosition()
	return { point = "TOP", relativePoint = "TOP", x = 0, y = -110 }
end

function ns:NotifySetting()
	local ui = ns:GetModule("UI")
	if ui and ui.Refresh then ui:Refresh() end
end

ns:On("ADDON_LOADED", function(_, loadedName)
	if loadedName ~= addonName then return end
	LevelPulseDB = ns.ApplyDefaults(LevelPulseDB or {}, DEFAULTS)
	LevelPulseCharDB = ns.ApplyDefaults(LevelPulseCharDB or {}, CHAR_DEFAULTS)
	ns.db = LevelPulseDB
	ns.char = LevelPulseCharDB
	ns.db.lastLoad = date("%Y-%m-%d %H:%M:%S")

	ns.ResolveSpells()
	ns:InitModules("OnInitialize", false)
end)

ns:On("PLAYER_LOGIN", function()
	ns.ResolveSpells()
	ns:InitModules("OnLogin", false)
end)

-------------------------------------------------------------------------------
-- Slash commands (/levelpulse, /lp) & Addon Compartment
-------------------------------------------------------------------------------
function ns:HandleSlash(msg)
	if not ns.db then return end
	msg = strtrim(msg or "")
	local cmd, rest = msg:match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()

	if cmd == "" or cmd == "config" or cmd == "options" then
		if ns.OpenOptions then ns:OpenOptions() end
		return
	elseif cmd == "lock" then
		ns.db.locked = true
		local cfg = ns:GetModule("Config")
		if cfg and cfg.Sync then cfg:Sync("locked") end
		if ns.SetLocked then ns.SetLocked(true) end
		ns:Print("HUD locked")
		return
	elseif cmd == "unlock" then
		ns.db.locked = false
		local cfg = ns:GetModule("Config")
		if cfg and cfg.Sync then cfg:Sync("locked") end
		if ns.SetLocked then ns.SetLocked(false) end
		ns:Print("HUD unlocked — drag anywhere on the bar, then type /lp lock")
		return
	elseif cmd == "reset" then
		ns.db.position = ns.DefaultPosition()
		if ns.ApplyPosition then ns.ApplyPosition() end
		ns:Print("HUD position reset")
		return
	elseif cmd == "resetxp" then
		local tel = ns:GetModule("Telemetry")
		if tel and tel.ResetSession then tel:ResetSession() end
		ns:NotifySetting()
		ns:Print("XP/hr session reset")
		return
	elseif cmd == "unsnooze" or cmd == "clear" then
		local adv = ns:GetModule("Advisor")
		if adv and adv.ClearSnoozes then adv:ClearSnoozes() end
		ns:NotifySetting()
		ns:Print("snoozed reminders cleared")
		return
	elseif cmd == "scale" then
		local s = ns.ClampScale(tonumber(rest))
		if not s then
			ns:Print("usage: /lp scale 0.5 - 2.0")
			return
		end
		ns.db.scale = s
		if ns.ApplyScale then ns.ApplyScale() end
		ns:Print("scale set to", s)
		return
	elseif cmd == "food" or cmd == "foods" or cmd == "guide" then
		local fg = ns:GetModule("FoodGuide")
		local ui = ns:GetModule("UI")
		if fg and fg.PrintGuide then fg:PrintGuide(tonumber(rest)) end
		if ui and ui.ToggleFoodDrawer then ui:ToggleFoodDrawer(true) end
		return
	elseif cmd == "status" or cmd == "debug" then
		local scan = ns:GetModule("Scanner")
		local adv = ns:GetModule("Advisor")
		local tel = ns:GetModule("Telemetry")
		if scan and scan.ScanAll then scan:ScanAll() end
		ns:Print("=== LevelPulse status ===")
		if tel and tel.DebugLine then ns:Print(tel:DebugLine()) end
		if scan and scan.DebugLine then ns:Print(scan:DebugLine()) end
		if adv and adv.DebugLine then ns:Print(adv:DebugLine()) end
		return
	end

	ns:Print("commands: config | food | lock | unlock | reset | resetxp | unsnooze | scale <0.5-2.0> | status")
end

SLASH_LEVELPULSE1 = "/levelpulse"
SLASH_LEVELPULSE2 = "/lp"
SlashCmdList.LEVELPULSE = function(msg)
	ns:HandleSlash(msg)
end

function LevelPulse_OnCompartmentClick(_, mouseButton)
	if mouseButton == "RightButton" then
		if ns.OpenOptions then ns:OpenOptions() end
	else
		if not ns.db then return end
		ns.db.enabled = not ns.db.enabled
		ns:NotifySetting()
		ns:Print(ns.db.enabled and "enabled" or "disabled")
	end
end

function LevelPulse_OnCompartmentEnter(_, buttonFrame)
	if not GameTooltip then return end
	GameTooltip:SetOwner(buttonFrame, "ANCHOR_LEFT")
	GameTooltip:AddLine(addonName)
	local state = (ns.db and ns.db.enabled) and "|cff73e666Enabled|r" or "|cffff5555Disabled|r"
	GameTooltip:AddLine("Status: " .. state, 1, 1, 1)
	GameTooltip:AddLine("Left-click: toggle HUD\nRight-click: options", 0.9, 0.9, 0.9)
	GameTooltip:Show()
end

function LevelPulse_OnCompartmentLeave()
	if GameTooltip then GameTooltip:Hide() end
end
