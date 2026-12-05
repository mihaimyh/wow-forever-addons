local addonName, ns = ...

-------------------------------------------------------------------------------
-- ThankPulse — Automatic localized buff thank-you whispers for WoW: Forever
-------------------------------------------------------------------------------
ns.printColor = "73e6a8"
ns.safeEvents = true

local DEFAULTS = {
	enabled = true,
	customMessage = "",
	batchSeconds = 2.0,
	cooldownSeconds = 300,
	includeShortBuffs = true,
	allowInCities = true,
	allowInGroups = false,
	catchCombatBuffs = true,
	thankGuildAndFriends = true,
	whisperEcho = false,
	debug = false,
}

ns.DEFAULTS = DEFAULTS

function ns:Debug(...)
	if ns.db and ns.db.debug == true then
		ns:Print("|cff999999[debug]|r", ...)
	end
end

function ns:NotifySetting()
	local cfg = ns:GetModule("Config")
	if cfg and cfg.SyncAll then cfg:SyncAll() end
end

ns:On("ADDON_LOADED", function(_, loadedName)
	if loadedName ~= addonName then return end
	ThankPulseDB = ns.ApplyDefaults(ThankPulseDB or {}, DEFAULTS)
	ns.db = ThankPulseDB
	ns.db.lastLoad = date("%Y-%m-%d %H:%M:%S")
	ns:InitModules("OnInitialize", false)
end)

ns:On("PLAYER_LOGIN", function()
	ns:InitModules("OnLogin", false)
end)

local function GetTestBuffLabel()
	local spellID = 1126 -- Mark of the Wild
	local name = ns.GetSpellNameByID and ns.GetSpellNameByID(spellID)
	if type(name) == "string" and name ~= "" then
		return name
	end
	return "Mark of the Wild"
end

-------------------------------------------------------------------------------
-- Slash commands (/thankpulse, /tp) & Addon Compartment
-------------------------------------------------------------------------------
function ns:HandleSlash(msg)
	if not ns.db then return end
	msg = strtrim and strtrim(msg or "") or (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local cmd, rest = msg:match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()
	rest = strtrim and strtrim(rest or "") or (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")

	if cmd == "" or cmd == "config" or cmd == "options" then
		if ns.OpenOptions then ns:OpenOptions() end
		return
	elseif cmd == "on" or cmd == "enable" then
		ns.db.enabled = true
		ns:NotifySetting()
		ns:Print("enabled")
		return
	elseif cmd == "off" or cmd == "disable" then
		ns.db.enabled = false
		ns:NotifySetting()
		ns:Print("disabled")
		return
	elseif cmd == "toggle" then
		ns.db.enabled = not ns.db.enabled
		ns:NotifySetting()
		ns:Print(ns.db.enabled and "enabled" or "disabled")
		return
	elseif cmd == "msg" then
		local lowRest = rest:lower()
		if lowRest == "" then
			ns:Print("template:", ns.GetActiveTemplate())
			ns:Print("usage: /tp msg <text> (placeholders: {buff}, {player}, {first}) | /tp msg reset")
			return
		elseif lowRest == "reset" or lowRest == "default" then
			ns.db.customMessage = ""
			ns:Print("message reset to locale default:", ns.GetDefaultTemplate())
			return
		end
		ns.db.customMessage = rest
		local previewName = (ns.SafeUnitName and ns.SafeUnitName("player")) or "Alden Stormwind"
		ns:Print("custom message set:", ns.FormatThankMessage({ GetTestBuffLabel() }, nil, nil, previewName))
		return
	elseif cmd == "test" then
		local target = ns.SafeUnitName and ns.SafeUnitName("player")
		local previewName = target or "Alden Stormwind"
		local sample = ns.FormatThankMessage({ GetTestBuffLabel() }, nil, nil, previewName)
		ns:Print("preview:", sample)
		local lowRest = rest:lower()
		if lowRest == "whisper" or lowRest == "self" then
			local whisper = ns:GetModule("Whisper")
			if target and whisper and whisper.SendWhisper then
				local ok = whisper:SendWhisper(target, sample, "__self_test__", target, true)
				ns:Print(ok and ("sent self-test whisper to " .. target) or "self-test whisper failed (see lastError)")
			else
				ns:Print("cannot determine player name for self-test whisper")
			end
		end
		return
	elseif cmd == "debug" then
		ns.db.debug = not ns.db.debug
		ns:NotifySetting()
		ns:Print("debug", ns.db.debug and "on" or "off")
		return
	elseif cmd == "clear" or cmd == "resetcd" then
		local whisper = ns:GetModule("Whisper")
		if whisper and whisper.ClearCooldowns then
			whisper:ClearCooldowns()
		end
		ns:Print("whisper cooldowns cleared")
		return
	elseif cmd == "status" then
		local det = ns:GetModule("Detector")
		local whisper = ns:GetModule("Whisper")
		local eligible, reason = true, "openworld"
		if det and det.IsEligibleEnvironment then
			eligible, reason = det:IsEligibleEnvironment(true)
		end
		local lastInfo = "none"
		if whisper and whisper.lastSent then
			lastInfo = string.format("%s -> %s", tostring(whisper.lastSent.target), tostring(whisper.lastSent.message))
		end
		ns:Print(string.format("enabled=%s locale=%s eligible=%s(%s) template=%q last=%s lastErr=%s",
			tostring(ns.db.enabled),
			ns.GetClientLocale(),
			tostring(eligible),
			tostring(reason),
			ns.GetActiveTemplate(),
			lastInfo,
			tostring(ns.db.lastError or "none")))
		return
	end

	ns:Print("commands: config | on | off | toggle | msg <text|reset> | test [whisper] | debug | clear | status")
end

SLASH_THANKPULSE1 = "/thankpulse"
SLASH_THANKPULSE2 = "/tp"
SlashCmdList.THANKPULSE = function(msg)
	ns:HandleSlash(msg)
end

function ThankPulse_OnCompartmentClick(_, mouseButton)
	if mouseButton == "RightButton" then
		if ns.OpenOptions then ns:OpenOptions() end
	else
		if not ns.db then return end
		ns.db.enabled = not ns.db.enabled
		ns:NotifySetting()
		ns:Print(ns.db.enabled and "enabled" or "disabled")
	end
end

function ThankPulse_OnCompartmentEnter(_, buttonFrame)
	if not GameTooltip then return end
	GameTooltip:SetOwner(buttonFrame, "ANCHOR_LEFT")
	GameTooltip:AddLine(addonName)
	local state = (ns.db and ns.db.enabled) and "|cff73e666Enabled|r" or "|cffff5555Disabled|r"
	GameTooltip:AddLine("Status: " .. state, 1, 1, 1)
	GameTooltip:AddLine("Template: " .. ns.GetActiveTemplate(), 0.85, 0.92, 0.88)
	GameTooltip:AddLine("Left-click: toggle\nRight-click: options", 0.9, 0.9, 0.9)
	GameTooltip:Show()
end

function ThankPulse_OnCompartmentLeave()
	if GameTooltip then GameTooltip:Hide() end
end
