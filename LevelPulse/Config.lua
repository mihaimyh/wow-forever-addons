local addonName, ns = ...

local Config = ns:NewModule("Config")

-- Native Settings API panel for WoW: Forever (Interface 16001).

function Config:OnInitialize()
	self.settings = {}
	if not Settings or not Settings.RegisterVerticalLayoutCategory or not Settings.RegisterAddOnSetting then
		return
	end

	local ok, err = pcall(function()
		local PUI = ns.PulseUI
		local category, layout = Settings.RegisterVerticalLayoutCategory(addonName)

		local function AddCheck(var, label, tooltip, onChange)
			return PUI.AddCheckbox(category, self.settings, "LevelPulse_" .. var, var, label, tooltip, function()
				if onChange then onChange() end
				ns:NotifySetting()
			end)
		end

		PUI.AddSectionHeader(layout, "General & HUD")

		AddCheck("enabled", "Enable LevelPulse", "Turn the XP buff advisor and telemetry HUD on or off.")
		AddCheck("locked", "Lock HUD position", "Unlock to drag the LevelPulse Command Pill on screen.", function()
			if ns.SetLocked then ns.SetLocked(ns.db.locked) end
		end)

		PUI.AddDropdown(category, self.settings, "LevelPulse_Visibility", "visibility",
			"HUD display mode", "Choose how the LevelPulse HUD behaves when all XP buffs are active.",
			function()
				local c = Settings.CreateControlTextContainer()
				c:Add("pill", "Adaptive Command Pill", "Compact telemetry pill when buffed; expands with 1-Click icon when a buff is needed.")
				c:Add("alerts", "Alerts only (hide when buffed)", "Completely invisible while all XP buffs are active; pops up only when action is needed.")
				c:Add("always", "Always show pill", "Keep the HUD visible out of combat.")
				return c:GetData()
			end,
			function() ns:NotifySetting() end)

		AddCheck("smartContext", "Smart context filter (Inns / Mount / Flight)",
			"Suppress consumable prompts in Resting Cities/Inns, on Mounts, and on Flight Paths so buffs are never wasted (still alerts for nearby Campfires outdoors).")

		AddCheck("visualEffects", "Missing-buff perimeter light effect",
			"Animate a smooth traveling light around any missing XP buff slot and the 1-click action icon (zero flashing, zero CPU when all buffs are active).")

		AddCheck("readySound", "Play chime when buff completes",
			"Play a subtle audio cue the instant Well Fed, Campfire 60s sit, or 3/3 Cozy Sleeping Bag finishes so you can stand up immediately.")

		AddCheck("expireSound", "Play sound when Food / Camp / Bag buff expires",
			"Play a notification sound the moment your Well Fed, Campfire, or Cozy Sleeping Bag buff expires.")

		AddCheck("promptSound", "Play alert sound when a buff becomes missing",
			"Play a soft quest-log cue once when an XP bonus expires or needs refreshing.")

		PUI.AddSlider(category, self.settings, "LevelPulse_Scale", "scale",
			"HUD scale", 0.5, 2.0, 0.05, "Adjust the size of the LevelPulse HUD.", function()
				if ns.ApplyScale then ns.ApplyScale() end
			end)

		PUI.AddSlider(category, self.settings, "LevelPulse_EarlyRefresh", "earlyRefreshSeconds",
			"Early refresh warning (sec)", 0, 300, 15, "Seconds remaining before suggesting to refresh expiring buffs.", function()
				ns:NotifySetting()
			end)

		PUI.AddSectionHeader(layout, "XP Buffs & Consumables")

		AddCheck("trackFood", "Well Fed food (+5% Kill XP)",
			"Scan bags for Well Fed / XP cooked food and offer 1-Click eating.")
		AddCheck("foodTierAlerts", "Announce new Well Fed food tier on level-up",
			"Print recommended class & level foods in chat whenever leveling up unlocks a new Cooking food bracket.")

		PUI.AddDropdown(category, self.settings, "LevelPulse_FoodMode", "foodMode",
			"Preferred Well Fed food", "Choose which Well Fed food in your bags is used on 1-Click.",
			function()
				local c = Settings.CreateControlTextContainer()
				c:Add("best", "Best usable food (highest stats + 5% XP)", "Eat the highest-level Well Fed food your character can use.")
				c:Add("cheapest", "Cheapest / largest stack first", "Use cheap fish/food first while questing to save top stat food.")
				return c:GetData()
			end,
			function() ns:NotifySetting() end)

		AddCheck("trackCampfireSit", "Opportunistic Campfire (/sit near fire)",
			"Prompt 1-Click /sit whenever Campfire Nearby is detected and you lack 1h Camp Benefits.")
		AddCheck("trackCampfirePlace", "Place own Campfire (outdoors)",
			"Suggest placing your known Basic/Journeyman/Expert Campfire or Campfire Kit when outdoors without Camp buffs.")
		AddCheck("trackSleepingBag", "Cozy Sleeping Bag (+3% XP)",
			"Prompt 1-Click Cozy Sleeping Bag in the open world when stacks are below 3/3 or expiring.")
		AddCheck("trackStudentFodder", "Student Fodder (+Rested XP)",
			"Prompt 1-Click Student Fodder when in bags and Rested XP is below cap.")
		AddCheck("trackElixirs", "Track stat Elixirs in bags (optional)",
			"Also suggest drinking stat Elixirs currently carried in your bags.")
		AddCheck("trackWeaponStones", "Track Sharpening / Weightstones (optional)",
			"Also suggest applying Sharpening Stones or Weightstones from your bags to your main-hand weapon.")

		PUI.AddActionButton(layout, "Recommended Food Guide", "Open Food List", function()
			local fg = ns:GetModule("FoodGuide")
			local ui = ns:GetModule("UI")
			if fg and fg.PrintGuide then fg:PrintGuide() end
			if ui and ui.ToggleFoodDrawer then ui:ToggleFoodDrawer(true) end
		end, "Open the interactive Recommended Food list (Copy Ctrl+C, Shift-Click into Auction House & Cooking).")

		PUI.AddActionButton(layout, "HUD Position", "Reset Position", function()
			ns.db.position = ns.DefaultPosition()
			if ns.ApplyPosition then ns.ApplyPosition() end
			ns:Print("position reset")
		end, "Move the LevelPulse HUD back to its default top-center position.")

		PUI.AddActionButton(layout, "Snoozed Reminders", "Clear Snoozes", function()
			local adv = ns:GetModule("Advisor")
			if adv then adv:ClearSnoozes() end
			ns:NotifySetting()
			ns:Print("snoozed reminders cleared")
		end, "Restore any buff reminders you right-clicked to snooze.")

		Settings.RegisterAddOnCategory(category)
		self.category = category
	end)

	if not ok then
		ns:RecordError("Config:OnInitialize", err)
	end
end

function Config:Sync(variable)
	ns.PulseUI.SyncSetting(self.settings, variable)
end

function ns:OpenOptions()
	ns:RunOutOfCombat(function()
		if Config.category and Settings and Settings.OpenToCategory then
			Settings.OpenToCategory(Config.category:GetID())
		end
	end)
end
