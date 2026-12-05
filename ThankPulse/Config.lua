local addonName, ns = ...

local Config = ns:NewModule("Config")

-- Native Settings API panel for WoW: Forever (Interface 16001).

local function RegisterCustomMessagePopup()
	if not StaticPopupDialogs or StaticPopupDialogs["THANKPULSE_CUSTOM_MSG"] then return end
	StaticPopupDialogs["THANKPULSE_CUSTOM_MSG"] = {
		text = "Enter custom whisper message (placeholders: {buff}, {player}, {first}; blank = locale default):",
		button1 = SAVE or "Save",
		button2 = CANCEL or "Cancel",
		hasEditBox = true,
		editBoxWidth = 320,
		maxLetters = 200,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		OnShow = function(self)
			local eb = self.editBox or self.EditBox
			if eb and eb.SetText then
				eb:SetText(ns.GetActiveTemplate())
				if eb.HighlightText then eb:HighlightText() end
				if eb.SetFocus then eb:SetFocus() end
			end
		end,
		OnAccept = function(self)
			local eb = self.editBox or self.EditBox
			local text = eb and eb.GetText and eb:GetText() or ""
			text = strtrim and strtrim(text) or text:gsub("^%s+", ""):gsub("%s+$", "")
			if not ns.db then return end
			if text == "" or text == ns.GetDefaultTemplate() then
				ns.db.customMessage = ""
				ns:Print("message set to locale default:", ns.GetDefaultTemplate())
			else
				ns.db.customMessage = text
				ns:Print("custom message saved:", ns.db.customMessage)
			end
		end,
		EditBoxOnEnterPressed = function(self)
			local parent = self:GetParent()
			if StaticPopupDialogs["THANKPULSE_CUSTOM_MSG"].OnAccept then
				StaticPopupDialogs["THANKPULSE_CUSTOM_MSG"].OnAccept(parent)
			end
			if parent and parent.Hide then parent:Hide() end
		end,
		EditBoxOnEscapePressed = function(self)
			local parent = self:GetParent()
			if parent and parent.Hide then parent:Hide() end
		end,
	}
end

function Config:OnInitialize()
	self.settings = {}
	RegisterCustomMessagePopup()
	if not Settings or not Settings.RegisterVerticalLayoutCategory or not Settings.RegisterAddOnSetting then
		return
	end

	local ok, err = pcall(function()
		local PUI = ns.PulseUI
		local category, layout = Settings.RegisterVerticalLayoutCategory(addonName)

		local function AddCheck(var, label, tooltip, onChange)
			return PUI.AddCheckbox(category, self.settings, "ThankPulse_" .. var, var, label, tooltip, onChange)
		end

		PUI.AddSectionHeader(layout, "General")

		AddCheck("enabled", "Enable ThankPulse",
			"Automatically whisper a localized thank-you when another player buffs you in the open world.")
		AddCheck("includeShortBuffs", "Thank for short HoTs & shields (< 60s)",
			"Include short-duration buffs such as Renew or Power Word: Shield (turn off to thank only long buffs).")
		AddCheck("allowInCities", "Allow in resting cities & inns",
			"Also whisper thank-yous when buffed in capital cities or inns while solo.")
		AddCheck("allowInGroups", "Allow in party & raid (and dungeons)",
			"Also whisper thank-yous when buffed while in a party, raid, or PvE dungeon/raid instance.")
		AddCheck("catchCombatBuffs", "Catch buffs applied mid-combat",
			"Wait until combat ends (when auras become readable) and whisper if a stranger freshly buffed you during the fight.")
		AddCheck("thankGuildAndFriends", "Thank guildmates & friends when solo",
			"Also whisper guildmates and friends who buff you while you are not grouped with them.")
		AddCheck("whisperEcho", "Print sent thank-yous locally",
			"Print a local confirmation line in your chat frame whenever ThankPulse sends a whisper.")
		AddCheck("debug", "Debug logging",
			"Print detailed detection and whisper diagnostic messages in chat.")

		PUI.AddSectionHeader(layout, "Timing & Anti-Spam")

		PUI.AddSlider(category, self.settings, "ThankPulse_BatchSeconds", "batchSeconds",
			"Multi-buff batch window (sec)", 0, 5.0, 0.5,
			"Seconds to wait for additional buffs from the same player so multiple buffs combine into one whisper (0 = instant).")
		PUI.AddSlider(category, self.settings, "ThankPulse_CooldownSeconds", "cooldownSeconds",
			"Per-player cooldown (sec)", 0, 600, 30,
			"Minimum seconds before thanking the same player again (0 = no cooldown).")

		PUI.AddSectionHeader(layout, "Message & Tools")

		PUI.AddActionButton(layout, "Custom Message", "Edit Message", function()
			if StaticPopup_Show then
				StaticPopup_Show("THANKPULSE_CUSTOM_MSG")
			else
				ns:Print("Use /tp msg <text> ({buff}, {player}, {first}) or /tp msg reset")
			end
		end, "Set a custom thank-you template ({buff} = buff name, {player} = full name, {first} = first name). You can also use /tp msg <text>.")

		PUI.AddActionButton(layout, "Reset Message", "Use Locale Default", function()
			if ns.db then ns.db.customMessage = "" end
			ns:Print("message reset to locale default:", ns.GetDefaultTemplate())
		end, "Revert to the built-in message for your client language (" .. ns.GetClientLocale() .. ").")

		PUI.AddActionButton(layout, "Preview Message", "Test in Chat", function()
			ns:HandleSlash("test")
		end, "Print an example localized thank-you message in your chat frame.")

		PUI.AddActionButton(layout, "Cooldowns", "Clear Cooldowns", function()
			local whisper = ns:GetModule("Whisper")
			if whisper and whisper.ClearCooldowns then whisper:ClearCooldowns() end
			ns:Print("whisper cooldowns cleared")
		end, "Reset per-player whisper cooldowns immediately.")

		Settings.RegisterAddOnCategory(category)
		self.category = category
	end)

	if not ok then
		ns:RecordError("Config:OnInitialize", err)
	end
end

function Config:Sync(variable)
	if ns.PulseUI and ns.PulseUI.SyncSetting then
		ns.PulseUI.SyncSetting(self.settings, variable)
	end
end

function Config:SyncAll()
	if not self.settings then return end
	for var in pairs(self.settings) do
		self:Sync(var)
	end
end

function ns:OpenOptions()
	ns:RunOutOfCombat(function()
		if Config.category and Settings and Settings.OpenToCategory then
			Settings.OpenToCategory(Config.category:GetID())
		end
	end)
end
