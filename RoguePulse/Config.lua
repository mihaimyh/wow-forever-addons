local addonName, ns = ...

local Config = ns:NewModule("Config")

-- Native Settings API panel for RoguePulse, organized into subcategories.

local PUI = ns.PulseUI

function Config:AddCheckbox(category, variableKey, dbKey, label, tooltip, onChange)
	return PUI.AddCheckbox(category, self.settings, variableKey, dbKey, label, tooltip, onChange)
end

function Config:AddSlider(category, variableKey, dbKey, label, minVal, maxVal, step, tooltip, onChange)
	return PUI.AddSlider(category, self.settings, variableKey, dbKey, label, minVal, maxVal, step, tooltip, onChange)
end

function Config:AddDropdown(category, variableKey, dbKey, label, options, tooltip, onChange)
	local function buildOptions()
		local container = Settings.CreateControlTextContainer()
		for _, opt in ipairs(options or {}) do
			container:Add(opt.value, opt.label, opt.tooltip)
		end
		return container:GetData()
	end
	return PUI.AddDropdown(category, self.settings, variableKey, dbKey, label, tooltip, buildOptions, onChange)
end

function Config:AddActionButton(targetLayout, label, tooltip, onClick)
	return PUI.AddActionButton(targetLayout, label, label, onClick, tooltip)
end

function Config:SyncSetting(variable, value)
	return PUI.SyncSetting(self.settings, variable, value)
end

function Config:OnInitialize()
	self.settings = {}
	self.subcategories = {}
	if not Settings or not Settings.RegisterVerticalLayoutCategory or not Settings.RegisterAddOnSetting then
		return
	end

	local ok, err = pcall(function()
		local category, layout = Settings.RegisterVerticalLayoutCategory(addonName)
		self.category = category

		local function MakeSubcategory(name)
			if Settings.RegisterVerticalLayoutSubcategory then
				local sub, subLayout = Settings.RegisterVerticalLayoutSubcategory(category, name)
				if sub then
					self.subcategories[name] = sub
					return sub, subLayout
				end
			end
			return category, layout
		end

		-----------------------------------------------------------------------
		-- Main page: General
		-----------------------------------------------------------------------
		PUI.AddSectionHeader(layout, "General")

		self:AddCheckbox(category, "RoguePulse_Enabled", "enabled",
			"Enable RoguePulse", "Turn the whole addon on or off.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
				local pr = ns:GetModule("PortraitRing")
				if pr then pr:Refresh() end
			end)

		self:AddCheckbox(category, "RoguePulse_Locked", "locked",
			"Lock frames", "Unlock to drag the HUD into place.", function()
				if ns.SetLocked then ns.SetLocked(ns.db.locked) end
			end)

		self:AddCheckbox(category, "RoguePulse_ClickToCast", "clickToCast",
			"Click-to-cast out of combat", "Click the HUD icon out of combat to apply Poisons or Stealth.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddDropdown(category, "RoguePulse_Visibility", "visibility", "HUD visibility", {
			{ value = "combat", label = "In combat only", tooltip = "Show the HUD only while fighting." },
			{ value = "target", label = "When targeting an enemy", tooltip = "Show when you have an attackable target or are in combat." },
			{ value = "always", label = "Always", tooltip = "Keep the HUD visible at all times." },
		}, "Choose when the RoguePulse HUD appears on screen.", function()
			ns:SyncVisibilityFields()
			local ui = ns:GetModule("UI")
			if ui then ui:Refresh() end
		end)

		self:AddActionButton(layout, "Reset HUD position", "Move the HUD back to the default position.", function()
			ns.db.position = ns.DefaultPosition()
			if ns.ApplyPosition then ns.ApplyPosition() end
		end)

		-----------------------------------------------------------------------
		-- Rotation
		-----------------------------------------------------------------------
		local rotCat, rotLayout = MakeSubcategory("Rotation")
		PUI.AddSectionHeader(rotLayout, "Subtlety / Hemorrhage")

		self:AddCheckbox(rotCat, "RoguePulse_AutoAoe", "autoAoe",
			"Auto Blade Flurry AoE", "Automatically recommend Blade Flurry when multiple melee enemies are in range.")
		self:AddSlider(rotCat, "RoguePulse_AutoAoeThreshold", "autoAoeThreshold",
			"AoE enemy count", 2, 4, 1, "Minimum hostile enemies in melee range before Auto-AoE triggers.")
		self:AddCheckbox(rotCat, "RoguePulse_AoE", "aoe",
			"Force AoE mode", "Always prioritize Blade Flurry on cooldown.")
		self:AddCheckbox(rotCat, "RoguePulse_SuggestBurst", "suggestBurst",
			"Boss burst prompts", "Recommend Cold Blood / Adrenaline Rush / Racials / Trinkets on Bosses.")
		self:AddCheckbox(rotCat, "RoguePulse_ExposeArmor", "exposeArmor",
			"Maintain Expose Armor on Boss", "Prioritize 5-point Expose Armor upkeep on Boss targets.")
		self:AddCheckbox(rotCat, "RoguePulse_SuggestInterrupt", "suggestInterrupt",
			"Interrupt prompts", "Suggest Kick when your target casts an interruptible spell.")

		-----------------------------------------------------------------------
		-- PvP
		-----------------------------------------------------------------------
		local pvpCat, pvpLayout = MakeSubcategory("PvP")
		PUI.AddSectionHeader(pvpLayout, "PvP Intelligence (Player Targets & BG/Arena)")

		self:AddCheckbox(pvpCat, "RoguePulse_PvpEnabled", "pvpEnabled",
			"Enable PvP intelligence", "Master toggle for all PvP combat, CC, and defensive rules.")
		self:AddCheckbox(pvpCat, "RoguePulse_PvpStunLock", "pvpStunLock",
			"Stun-Lock & Diminishing Returns", "Chain Cheap Shot into Kidney Shot while avoiding DR immunity.")
		self:AddCheckbox(pvpCat, "RoguePulse_PvpAntiStealth", "pvpAntiStealth",
			"Anti-Stealth Bleeds", "Prioritize Rupture/Garrote on enemy Rogues and Druids.")
		self:AddCheckbox(pvpCat, "RoguePulse_PvpAntiImmune", "pvpAntiImmune",
			"Anti-Immunity hold", "Hold finishers and CC while target has Divine Shield / Ice Block / BoP.")
		self:AddCheckbox(pvpCat, "RoguePulse_PvpGapCloser", "pvpGapCloser",
			"Gap-closer & Anti-runner", "Suggest Sprint / Deadly Throw / Throw when enemy escapes melee.")
		self:AddCheckbox(pvpCat, "RoguePulse_PvpCcBreaker", "pvpCcBreaker",
			"CC Breakers", "Suggest Will of the Forsaken, Escape Artist, Every Man, or PvP Trinket when CC'd.")
		self:AddCheckbox(pvpCat, "RoguePulse_PvpDefensive", "pvpDefensive",
			"Defensives & Preparation", "Suggest Evasion when focused by 2+ players and Preparation when CDs are spent.")
		self:AddCheckbox(pvpCat, "RoguePulse_PvpPeel", "pvpPeel",
			"Teammate Peel", "Suggest Blind or Kidney Shot when an enemy focuses a friendly healer/caster.")
		self:AddCheckbox(pvpCat, "RoguePulse_PvpOffTargetAlert", "pvpOffTargetAlert",
			"OFF-KICK! Nameplate Radar", "Alert when a nearby hostile player nameplate casts an interruptible spell.")

		-----------------------------------------------------------------------
		-- Poisons & Reminders
		-----------------------------------------------------------------------
		local poiCat, poiLayout = MakeSubcategory("Poisons & Reminders")
		PUI.AddSectionHeader(poiLayout, "Out-of-Combat Poisons & Stealth")

		self:AddCheckbox(poiCat, "RoguePulse_RemindPoisons", "remindPoisons",
			"Weapon poison reminders", "Remind out of combat when MH/OH poison is missing or <5 min / <10 charges.")
		self:AddDropdown(poiCat, "RoguePulse_PoisonPreset", "poisonPreset", "Poison preset", {
			{ value = "auto", label = "Auto (PvE / PvP)", tooltip = "Use PvE poisons by default and switch to PvP poisons in BG or targeting players." },
			{ value = "pve", label = "Always PvE", tooltip = "Always check Instant + Deadly Poison." },
			{ value = "pvp", label = "Always PvP", tooltip = "Always check Wound + Crippling Poison." },
			{ value = "off", label = "Off", tooltip = "Disable poison reminders." },
		}, "Select poison preset behavior.")
		self:AddCheckbox(poiCat, "RoguePulse_RemindStealth", "remindStealth",
			"Stealth reminder", "Remind to enter Stealth out of combat near hostile targets or in BGs.")
		self:AddCheckbox(poiCat, "RoguePulse_RemindFeint", "remindFeint",
			"Feint threat warning", "Warn in party/raid when threat nears pulling aggro.")
		self:AddCheckbox(poiCat, "RoguePulse_FacingAlert", "facingAlert",
			"Facing error alert", "Show FACE TARGET! when melee/casts fail due to facing.")

		-----------------------------------------------------------------------
		-- Appearance & Bars
		-----------------------------------------------------------------------
		local appCat, appLayout = MakeSubcategory("Appearance & Bars")
		PUI.AddSectionHeader(appLayout, "HUD, Nameplate Mode & Rings")

		self:AddSlider(appCat, "RoguePulse_Scale", "scale",
			"HUD scale", 0.5, 2.0, 0.05, "Scale of the RoguePulse HUD.", function()
				if ns.ApplyScale then ns.ApplyScale() end
			end)
		self:AddCheckbox(appCat, "RoguePulse_Effects", "effects",
			"Shadow & crimson effects", "Animated aura, ring, burst, and CP sparks.")
		self:AddCheckbox(appCat, "RoguePulse_ShowKeybinds", "showKeybinds",
			"Show keybind badges", "Display action-bar hotkey badges on HUD icons.")
		self:AddCheckbox(appCat, "RoguePulse_NameplateMode", "nameplateMode",
			"Attach to target nameplate", "Show compact icons, CP pips, and Energy bar on the target nameplate when visible.")
		self:AddCheckbox(appCat, "RoguePulse_NameplateBars", "nameplateBars",
			"Nameplate mini bars", "Show Combo Point pips and Energy bar in Nameplate Mode.")
		self:AddCheckbox(appCat, "RoguePulse_PortraitRings", "portraitRings",
			"Class portrait rings", "Show class-colored rings around player & player-target portraits.")
		self:AddCheckbox(appCat, "RoguePulse_TooltipClassBorder", "tooltipClassBorder",
			"Class tooltip border", "Tint GameTooltip border by player class on mouseover.")
		self:AddCheckbox(appCat, "RoguePulse_AlertSounds", "alertSounds",
			"Alert sounds", "Play subtle audio cues on INTERRUPT!, OFF-KICK!, FACE!, and PROC!.")

		-----------------------------------------------------------------------
		-- Talents
		-----------------------------------------------------------------------
		local talCat, talLayout = MakeSubcategory("Talents")
		PUI.AddSectionHeader(talLayout, "Talent Advisor")

		self:AddCheckbox(talCat, "RoguePulse_TalentAdvisor", "talentAdvisor",
			"Show Talent Advisor badges", "Highlight recommended Rogue talents on PlayerSpellsFrame.")
		self:AddDropdown(talCat, "RoguePulse_TalentBuild", "talentBuild", "Talent preset", {
			{ value = "pve", label = "PvE Bleed / Death Mark (12/8/31)", tooltip = "Forever Subtlety Bleed & Death Mark raiding build." },
			{ value = "pvp", label = "PvP Hemo / Prep (21/3/27)", tooltip = "Classic/Forever Cold Blood + Hemorrhage + Preparation PvP build." },
			{ value = "leveling", label = "Subtlety Leveling", tooltip = "Leveling order from 10 to 60." },
		}, "Select which 51-point Rogue build to highlight.")

		Settings.RegisterAddOnCategory(category)

		ns.OpenOptions = function()
			if Settings.OpenToCategory and category and category.GetID then
				Settings.OpenToCategory(category:GetID())
			end
		end
	end)

	if not ok then
		ns:RecordError("Config:OnInitialize", err)
	end
end
