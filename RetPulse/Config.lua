local addonName, ns = ...

local Config = ns:NewModule("Config")

-- Native Settings API panel, organized into subcategories (like Spoken) with
-- section headers inside each page. Works identically on Mainline 12.x and Forever 16001.

function Config:OnInitialize()
	self.settings = {}
	self.subcategories = {}
	if not Settings or not Settings.RegisterVerticalLayoutCategory or not Settings.RegisterAddOnSetting then
		return
	end

	local ok, err = pcall(function()
		local category, layout = Settings.RegisterVerticalLayoutCategory(addonName)

		local function AddSection(targetLayout, title)
			if targetLayout and CreateSettingsListSectionHeaderInitializer then
				pcall(function()
					targetLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer(title))
				end)
			end
		end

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
		-- Main page: General & HUD
		-----------------------------------------------------------------------
		AddSection(layout, "General")

		self:AddCheckbox(category, "RetPulse_Enabled", "enabled",
			"Enable RetPulse", "Turn the whole addon on or off.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
				local pr = ns:GetModule("PortraitRing")
				if pr then pr:Refresh() end
				local wheel = ns:GetModule("CCWheel")
				if wheel then wheel:RefreshConfig() end
			end)

		self:AddCheckbox(category, "RetPulse_Locked", "locked",
			"Lock frames", "Unlock to drag the HUD into place.", function()
				ns.SetLocked(ns.db.locked)
			end)

		self:AddCheckbox(category, "RetPulse_ClickToCast", "clickToCast",
			"Click-to-cast out of combat", "Click the main HUD icon to cast the recommended spell (Blessing, Aura, Seal). Disabled in combat.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		if Settings.CreateDropdown and Settings.CreateControlTextContainer then
			local visSetting = Settings.RegisterAddOnSetting(category, "RetPulse_Visibility", "visibility", ns.db,
				Settings.VarType.String, "HUD visibility", "combat")
			self.settings["visibility"] = visSetting
			Settings.CreateDropdown(category, visSetting, function()
				local container = Settings.CreateControlTextContainer()
				container:Add("combat", "In combat only", "Show the HUD only while fighting.")
				container:Add("target", "When targeting an enemy", "Show when you have an attackable target or are in combat.")
				container:Add("always", "Always", "Keep the HUD visible at all times.")
				container:Add("never", "Never (Nameplate / FX only)", "Never show the main HUD box. Keeps enemy nameplate icons, Echo FX, Portrait Rings, and CC Wheel active.")
				return container:GetData()
			end, "Choose when the RetPulse HUD appears on screen.")
			visSetting:SetValueChangedCallback(function()
				ns:SyncVisibilityFields()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)
		else
			self:AddCheckbox(category, "RetPulse_CombatOnly", "combatOnly",
				"Show only in combat", "Hide the HUD when not fighting.", function()
					ns.db.visibility = ns.db.combatOnly and "combat" or "always"
					ns:SyncVisibilityFields()
					local ui = ns:GetModule("UI")
					if ui then ui:Refresh() end
				end)
		end

		AddSection(layout, "HUD & Visuals")

		self:AddCheckbox(category, "RetPulse_NameplateMode", "nameplateMode",
			"Attach to target nameplate", "Show compact spell + NEXT icons to the left of your target's nameplate; falls back to the classic HUD when no nameplate is visible (set HUD visibility to Never for nameplate-only).", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddCheckbox(category, "RetPulse_NameplateBars", "nameplateBars",
			"Nameplate bars & echoes", "Show mini swing bar, seal expiration bar, and 3 Echo pips on the compact nameplate widget.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddSlider(category, "RetPulse_NameplateOffsetX", "nameplateOffsetX",
			"Nameplate X offset", -40, 40, 2,
			"Horizontal distance (px) from the target nameplate. Increase toward + to move closer.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddSlider(category, "RetPulse_NameplateOffsetY", "nameplateOffsetY",
			"Nameplate Y offset", -40, 40, 2,
			"Vertical offset (px) relative to the target nameplate.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddCheckbox(category, "RetPulse_ShowKeybinds", "showKeybinds",
			"Show keybinds", "Display action-bar keybind badges on the main and next icons.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddCheckbox(category, "RetPulse_Effects", "effects",
			"Holy effects", "Holy aura, ring and sparks around the icon.")

		self:AddCheckbox(category, "RetPulse_PortraitRings", "portraitRings",
			"Class-colored portrait rings", "Encircle your portrait and player target portraits with their class color (Masque-compatible).", function()
				local pr = ns:GetModule("PortraitRing")
				if pr then pr:Refresh() end
				local wheel = ns:GetModule("CCWheel")
				if wheel then wheel:RefreshConfig() end
			end)

		self:AddCheckbox(category, "RetPulse_PortraitRingGlow", "portraitRingGlow",
			"Portrait ring glow", "Add a subtle class-colored glow around the portrait ring.", function()
				local pr = ns:GetModule("PortraitRing")
				if pr then pr:Refresh() end
				local wheel = ns:GetModule("CCWheel")
				if wheel then wheel:RefreshConfig() end
			end)

		self:AddCheckbox(category, "RetPulse_TooltipClassBorder", "tooltipClassBorder",
			"Class-colored tooltip border", "Tint the mouseover GameTooltip border with the hovered player's class color.", function()
				local pr = ns:GetModule("PortraitRing")
				if pr then pr:Refresh() end
				local wheel = ns:GetModule("CCWheel")
				if wheel then wheel:RefreshConfig() end
			end)

		self:AddCheckbox(category, "RetPulse_Sound", "sound",
			"SWAP NOW sound", "Soft click when echoes hit cap and it is time to twist.")

		self:AddCheckbox(category, "RetPulse_AlertSounds", "alertSounds",
			"Alert sounds (Interrupt / Proc / Face)", "Play subtle audio cues on FACE!, INTERRUPT, and PROC! alerts.")

		self:AddSlider(category, "RetPulse_Scale", "scale",
			"Scale", 0.5, 2.0, 0.05, "HUD scale.", function()
				ns.ApplyScale()
			end)

		if layout and CreateSettingsButtonInitializer then
			pcall(function()
				local resetInit = CreateSettingsButtonInitializer(
					"HUD Position",
					"Reset Position",
					function()
						ns.db.position = ns.DefaultPosition()
						ns.ApplyPosition()
						ns:Print("position reset")
					end,
					"Move the RetPulse HUD back to its default position.",
					true
				)
				layout:AddInitializer(resetInit)
			end)
		end

		AddSection(layout, "Echo Detonation Effect")

		local function PreviewDetonate()
			local fx = ns:GetModule("FX")
			if fx then
				if fx.ApplyDetonatePosition then fx:ApplyDetonatePosition() end
				if fx.PlayEchoDetonate then
					fx:PlayEchoDetonate(3, ns.SPELLS.SEAL_COMMAND, ns.SPELLS.SEAL_RIGHT, true)
				end
			end
		end

		self:AddCheckbox(category, "RetPulse_EchoDetonateFx", "echoDetonateFx",
			"Enable Echo detonation effect", "Show an on-screen effect when Unsealed Wrath echoes are consumed by a seal twist.", function()
				if ns.db.echoDetonateFx then
					PreviewDetonate()
				end
			end)

		if Settings.CreateDropdown and Settings.CreateControlTextContainer then
			local detonateStyleSetting = Settings.RegisterAddOnSetting(category, "RetPulse_EchoDetonateStyle", "echoDetonateStyle", ns.db,
				Settings.VarType.String, "Effect style", "radiant")
			self.settings["echoDetonateStyle"] = detonateStyleSetting
			Settings.CreateDropdown(category, detonateStyleSetting, function()
				local container = Settings.CreateControlTextContainer()
				container:Add("radiant", "Radiant Burst (Rings + Sparks + Label)", "Full holy rings, glow, radial sparks, seal icon, and ECHO text.")
				container:Add("shockwave", "Holy Shockwave (Clean Rings + Label)", "Crisp expanding double rings with seal icon and ECHO text.")
				container:Add("sparks", "Starburst Sparks (Sparks + Label)", "Bursting holy sparks and soft glow with seal icon and ECHO text.")
				container:Add("banner", "Minimal Crest (Label + Icon)", "Subtle glow behind the seal icon and ECHO x3 banner.")
				container:Add("flash", "Pure Holy Burst (No Text)", "Radiant rings, glow, and sparks with no floating text or icon.")
				return container:GetData()
			end, "Choose the visual style for the Echo detonation effect.")
			detonateStyleSetting:SetValueChangedCallback(function()
				PreviewDetonate()
			end)
		end

		self:AddSlider(category, "RetPulse_EchoDetonateIntensity", "echoDetonateIntensity",
			"Effect intensity", 0.3, 1.8, 0.1,
			"Adjust brightness, size, and spark count of the Echo detonation effect.", PreviewDetonate)

		self:AddSlider(category, "RetPulse_EchoDetonateX", "echoDetonateX",
			"Horizontal position (X)", -400, 400, 10,
			"Horizontal offset in pixels from the center of the screen.", PreviewDetonate)

		self:AddSlider(category, "RetPulse_EchoDetonateY", "echoDetonateY",
			"Vertical position (Y)", -350, 350, 10,
			"Vertical offset in pixels from the center of the screen.", PreviewDetonate)

		if ns.PulseUI and ns.PulseUI.AddActionButton then
			ns.PulseUI.AddActionButton(layout, "Echo Effect Preview", "Preview Effect", PreviewDetonate,
				"Trigger a live preview of the Echo detonation effect above Settings (same as '/rp detonate test').")
		end

		if ns.PulseUI and ns.PulseUI.AddActionButton then
			ns.PulseUI.AddActionButton(layout, "Setup Wizard", "Run Setup Wizard", function()
				if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and SettingsPanel.Hide then
					pcall(SettingsPanel.Hide, SettingsPanel)
				end
				local wiz = ns:GetModule("SetupWizard")
				if wiz and wiz.Open then
					wiz:Open(true)
				end
			end, "Re-open the 4-step initial setup wizard (HUD, CC Wheel keybind, Build & Reminders).")
		end

		AddSection(layout, "Feedback & Support")

		if ns.PulseUI and ns.PulseUI.AddActionButton then
			ns.PulseUI.AddActionButton(layout, "Feedback & Bug Report", "Open Feedback / Bug Report", function()
				if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() and SettingsPanel.Hide then
					pcall(SettingsPanel.Hide, SettingsPanel)
				end
				if ns.OpenFeedback then
					ns:OpenFeedback("bug")
				end
			end, "Copy CurseForge / GitHub Issues links or a ready-to-paste diagnostic bug report (same as '/rp feedback' or '/rp bug').")
		end

		-----------------------------------------------------------------------
		-- Subcategory 1: Rotation & Mana
		-----------------------------------------------------------------------
		local rotCat, rotLayout = MakeSubcategory("Rotation & Mana")
		AddSection(rotLayout, "Seals & Weapon Speed")

		self:AddCheckbox(rotCat, "RetPulse_Auto", "auto",
			"Pair seals from weapon speed", "Suggests primary/secondary seals based on weapon speed.")

		if Settings.CreateDropdown and Settings.CreateControlTextContainer then
			local bracketSetting = Settings.RegisterAddOnSetting(rotCat, "RetPulse_BracketMode", "bracketMode", ns.db,
				Settings.VarType.String, "Weapon speed brackets", "video")
			self.settings["bracketMode"] = bracketSetting
			Settings.CreateDropdown(rotCat, bracketSetting, function()
				local container = Settings.CreateControlTextContainer()
				container:Add("video", "Three brackets (Deep dive)", "Fast <= 2.5, Medium 2.6-3.2, Slow >= 3.3.")
				container:Add("icy", "Two brackets (Icy Veins)", "Fast < 3.0, Slow >= 3.0.")
				return container:GetData()
			end, "Choose how weapon speed maps to seal pairs.")
			bracketSetting:SetValueChangedCallback(function()
				ns.db.bracketsIcy = (ns.db.bracketMode == "icy")
			end)
		else
			self:AddCheckbox(rotCat, "RetPulse_BracketsIcy", "bracketsIcy",
				"Two brackets (Icy Veins)", "Off uses the three weapon-speed brackets from the deep dive.", function()
					ns.db.bracketMode = ns.db.bracketsIcy and "icy" or "video"
				end)
		end

		self:AddCheckbox(rotCat, "RetPulse_Twist", "twistWithoutTalent",
			"Twist without Unsealed Wrath", "Below level 40 the echoes do not exist; this follows the video literally.")

		self:AddCheckbox(rotCat, "RetPulse_ForceUW", "forceUnsealedWrath",
			"Force Unsealed Wrath tracking", "Use when the passive talent stays invisible to the client.", function()
				local engine = ns:GetModule("WeaponEngine")
				if engine then engine:RefreshTalents() end
			end)

		self:AddCheckbox(rotCat, "RetPulse_WeaponTooltipHint", "weaponTooltipHint",
			"Weapon tooltip seal hint", "Show a 1-line speed bracket and seal recommendation on melee weapon tooltips.")

		AddSection(rotLayout, "AoE & Mana Saving")

		self:AddCheckbox(rotCat, "RetPulse_AoE", "aoe",
			"Always include Consecration", "Force Consecration and Holy Wrath into single-target rotation too.")

		self:AddCheckbox(rotCat, "RetPulse_AutoAoE", "autoAoe",
			"Auto-AoE from nameplates", "Automatically switch to AoE when enough hostile enemies are in melee range.")

		if Settings.CreateDropdown and Settings.CreateControlTextContainer then
			local aoeThresholdSetting = Settings.RegisterAddOnSetting(rotCat, "RetPulse_AutoAoeThreshold", "autoAoeThreshold", ns.db,
				Settings.VarType.Number, "Auto-AoE enemy threshold", 2)
			self.settings["autoAoeThreshold"] = aoeThresholdSetting
			Settings.CreateDropdown(rotCat, aoeThresholdSetting, function()
				local container = Settings.CreateControlTextContainer()
				container:Add(2, "2+ enemies", "Use Consecration when 2 or more enemies are in melee range.")
				container:Add(3, "3+ enemies (Mana friendly)", "Save mana in dungeons by waiting for 3+ melee enemies.")
				container:Add(4, "4+ enemies (Big pulls)", "Only use Auto-AoE on large packs of 4+ enemies.")
				return container:GetData()
			end, "Minimum melee enemies needed before Auto-AoE switches to Consecration.")
		end

		self:AddCheckbox(rotCat, "RetPulse_ManaSaver", "manaSaver",
			"Low-mana guard (combat)", "Skip expensive openers when Consecration hits insufficient mana, keeping Judgement and Holy Strike flowing.")

		AddSection(rotLayout, "Combat Utility")

		self:AddCheckbox(rotCat, "RetPulse_Interrupt", "suggestInterrupt",
			"Interrupt alerts (Hammer of Justice)", "Prioritize Hammer of Justice when your target casts an interruptible spell.")

		self:AddCheckbox(rotCat, "RetPulse_FacingAlert", "facingAlert",
			"Facing target alert", "Show FACE TARGET / FACE! warning when an attack or spell fails because you are not facing your target.")

		self:AddCheckbox(rotCat, "RetPulse_RangeAlert", "rangeAlert",
			"Out-of-range alert", "Show OUT OF RANGE / RANGE! warning when your target is too far away to hit.")

		self:AddCheckbox(rotCat, "RetPulse_SuggestBurst", "suggestBurst",
			"Burst cooldowns on Boss", "Suggest ready Avenging Wrath, offensive racials, or on-use trinkets on worldboss targets.")

		self:AddCheckbox(rotCat, "RetPulse_CrusaderBoss", "crusaderOnBoss",
			"Crusader opener on Boss/Elite", "Recommend Seal of the Crusader + Judgement once per Boss/Elite pull.")

		self:AddCheckbox(rotCat, "RetPulse_CrusaderBossOnly", "crusaderBossOnly",
			"Crusader opener: Boss only", "Skip dungeon trash elites and only use Seal of the Crusader opener on worldbosses.")

		-----------------------------------------------------------------------
		-- Subcategory 1b: PvP
		-----------------------------------------------------------------------
		local pvpCat, pvpLayout = MakeSubcategory("PvP")
		AddSection(pvpLayout, "Core & Target Matchups")

		self:AddCheckbox(pvpCat, "RetPulse_PvpEnabled", "pvpEnabled",
			"Enable PvP mode", "Activates smart PvP rotation and alerts only against hostile players or in Battlegrounds. Never affects PvE.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpStunCombo", "pvpStunCombo",
			"Stun burst combo (HoJ -> Judgement)", "Holds Judgement during Seal GCD and prioritizes HoJ -> JUDGE STUN! for double damage on players (with DR & overlap protection).")

		self:AddCheckbox(pvpCat, "RetPulse_PvpEchoTwist", "pvpEchoTwist",
			"Unsealed Wrath Echo burst (SoC -> SoR)", "Detonates 3x Echo of Command (or 2+ expiring stacks) with 1x Seal of Righteousness in melee, then returns to Seal of Command. Never blocks Stun Combo and never uses Seal of Fury.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpAntiImmune", "pvpAntiImmune",
			"Anti-immunity hold (Bubble / Ice Block)", "Freezes Burst, HoJ, and Judgement when your target shows IMMUNE! so cooldowns are never wasted.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpExecuteSnipe", "pvpExecuteSnipe",
			"30yd Execute snipe & range bands", "Prioritizes Hammer of Wrath (FINISH!) up to 30yd and hides melee-only Holy Strike while kiting at 10-20yd.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpSmartMatchup", "pvpSmartMatchup",
			"Smart matchup (Healer / Mage / Burst gate)", "Saves HoJ on Healers unless executing/bursting, catches Mage Blink with Repentance, and gates Burst to melee/stun windows.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpGapCloser", "pvpGapCloser",
			"Gap closer & 2nd interrupt (Repentance)", "Uses Repentance at range to stop fleeing players or interrupt casts when Hammer of Justice is unavailable.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpAntiRunner", "pvpAntiRunner",
			"Anti-runner (Seal of Justice)", "Swaps to Seal of Justice + Judgement when a mobile enemy player (Druid/Shaman/Hunter/Rogue) escapes melee.")

		AddSection(pvpLayout, "360 Awareness & Survival")

		self:AddCheckbox(pvpCat, "RetPulse_PvpCcBreaker", "pvpCcBreaker",
			"CC breaker (WotF / Every Man / Freedom)", "Suggests Will of the Forsaken on Fear/Charm/Sleep, Every Man on hard CC, and Blessing of Freedom on roots/snares.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpDefensive", "pvpDefensive",
			"Focused survival (PvP Trinket / Bubble)", "Uses equipped PvP Trinket on long hard CC and prompts Divine Shield / Divine Protection when focused by multiple attackers.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpOffTargetAlert", "pvpOffTargetAlert",
			"Nearby enemy cast radar (OFF-KICK!)", "Alerts when another hostile player nameplate nearby casts an interruptible spell within HoJ or Repentance range.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpPeel", "pvpPeel",
			"Teammate peel (HoJ / BoP on healer)", "Suggests Hammer of Justice or Blessing of Protection when your target is hitting a friendly healer or caster.")

		self:AddCheckbox(pvpCat, "RetPulse_PvpAntiStealth", "pvpAntiStealth",
			"Anti-stealth reflex (Consecration on Vanish)", "Briefly prompts Consecration if a Rogue or Druid vanishes right out of melee combat.")

		-----------------------------------------------------------------------
		-- Subcategory 1c: CC & Support Wheel
		-----------------------------------------------------------------------
		local wheelCat, wheelLayout = MakeSubcategory("CC & Support Wheel")
		local wheel = ns:GetModule("CCWheel")
		if wheel and wheel.RegisterSettings then
			wheel:RegisterSettings(wheelCat, wheelLayout, self.settings)
		end

		-----------------------------------------------------------------------
		-- Subcategory 2: Buffs & Talents
		-----------------------------------------------------------------------
		local buffCat, buffLayout = MakeSubcategory("Buffs & Talents")
		AddSection(buffLayout, "Blessings & Auras (Out of Combat)")

		if Settings.CreateDropdown and Settings.CreateControlTextContainer then
			local blessSetting = Settings.RegisterAddOnSetting(buffCat, "RetPulse_PreferredBlessing", "preferredBlessing", ns.db,
				Settings.VarType.String, "Missing Blessing reminder", "auto")
			self.settings["preferredBlessing"] = blessSetting
			Settings.CreateDropdown(buffCat, blessSetting, function()
				local container = Settings.CreateControlTextContainer()
				container:Add("auto", "Auto (Kings -> Might -> Wisdom)", "Remind out of combat if no Blessing is active on you.")
				container:Add("kings", "Blessing of Kings", "Remind out of combat if Blessing of Kings is missing.")
				container:Add("might", "Blessing of Might", "Remind out of combat if Blessing of Might is missing.")
				container:Add("wisdom", "Blessing of Wisdom", "Remind out of combat if Blessing of Wisdom is missing.")
				container:Add("off", "Off", "Disable missing Blessing reminders.")
				return container:GetData()
			end, "Remind you out of combat when your Paladin Blessing expires.")
			blessSetting:SetValueChangedCallback(function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)
		end

		self:AddCheckbox(buffCat, "RetPulse_RemindAura", "remindAura",
			"Remind missing Aura", "Remind out of combat if no Paladin Aura is active.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddCheckbox(buffCat, "RetPulse_RemindGroupBlessings", "remindGroupBlessings",
			"Buff party/raid & friendly target", "Remind out of combat to cast the best missing Blessing on party/raid members or your friendly player target (click icon to cast).", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddCheckbox(buffCat, "RetPulse_BuffRefreshEarly", "buffRefreshEarly",
			"Refresh blessings early (< 60s)", "Remind out of combat to refresh your Blessings when less than 60 seconds remain.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddCheckbox(buffCat, "RetPulse_PreferGreaterBlessings", "preferGreaterBlessings",
			"Prefer Greater Blessings in raid", "Suggest Greater Blessings in raids when learned and usable (falls back to regular if out of reagents).", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddCheckbox(buffCat, "RetPulse_RemindDispel", "remindDispel",
			"Dispel reminder (Purify / Cleanse)", "Remind out of combat to cleanse lingering Poison, Disease, or Magic debuffs on you, your target, or group (click to cast).", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		self:AddCheckbox(buffCat, "RetPulse_WarnRighteousFury", "warnRighteousFury",
			"Warn Righteous Fury in group", "Warn out of combat if Righteous Fury is active while you are not assigned as Tank.", function()
				local ui = ns:GetModule("UI")
				if ui then ui:Refresh() end
			end)

		AddSection(buffLayout, "Talent Advisor")

		self:AddCheckbox(buffCat, "RetPulse_TalentAdvisor", "talentAdvisor",
			"Show talent recommendations", "Display RP NEXT / RP X/Y badges on the left side of talent buttons (does not overlap Zygor).", function()
				local talents = ns:GetModule("Talents")
				if talents then talents:RefreshOverlay() end
			end)

		if Settings.CreateDropdown and Settings.CreateControlTextContainer then
			local buildSetting = Settings.RegisterAddOnSetting(buffCat, "RetPulse_TalentBuild", "talentBuild", ns.db,
				Settings.VarType.String, "Talent build preset", "dps")
			self.settings["talentBuild"] = buildSetting
			Settings.CreateDropdown(buffCat, buildSetting, function()
				local container = Settings.CreateControlTextContainer()
				container:Add("dps", "Unsealed Wrath (DPS / Benediction)", "12/8/31: 5/5 Benediction into 31 Ret / 12 Holy / 8 Prot (Divine Intellect + Precision).")
				container:Add("leveling", "Retribution (Leveling / Deflection)", "12/8/31: 5/5 Deflection into 31 Ret / 12 Holy / 8 Prot (Divine Intellect + Precision).")
				return container:GetData()
			end, "Choose which RetPulse talent build to highlight in the Talent window.")
			buildSetting:SetValueChangedCallback(function()
				local talents = ns:GetModule("Talents")
				if talents then talents:RefreshOverlay() end
			end)
		end

		-----------------------------------------------------------------------
		-- Subcategory 3: Debug
		-----------------------------------------------------------------------
		local dbgCat, dbgLayout = MakeSubcategory("Debug")
		AddSection(dbgLayout, "Diagnostics & Logging")

		self:AddCheckbox(dbgCat, "RetPulse_Log", "logEnabled",
			"Record combat log (debug)", "Writes swings, casts and advice into RetPulseDB for review.")

		self:AddCheckbox(dbgCat, "RetPulse_Trace", "traceEnabled",
			"Flight recorder trace (debug)", "Samples addon state into RetPulseDB.traceLog.", function()
				local trace = ns:GetModule("Trace")
				if not trace then return end
				if ns.db.traceEnabled then
					trace:Start()
				else
					trace:Stop()
				end
			end)

		Settings.RegisterAddOnCategory(category)
		self.category = category
	end)

	if not ok then
		ns:Print("|cffff5555options panel failed|r", tostring(err))
		ns:RecordError("Config:OnInitialize", err)
	end
end

function Config:AddCheckbox(category, name, variable, label, tooltip, onChange)
	return ns.PulseUI.AddCheckbox(category, self.settings, name, variable, label, tooltip, onChange)
end

function Config:AddSlider(category, name, variable, label, minVal, maxVal, step, tooltip, onChange)
	return ns.PulseUI.AddSlider(category, self.settings, name, variable, label, minVal, maxVal, step, tooltip, onChange)
end

function Config:Sync(variable)
	ns.PulseUI.SyncSetting(self.settings, variable)
end

function Config:Open()
	if InCombatLockdown() then
		ns:Print("options open after combat")
		return
	end
	if self.category and Settings and Settings.OpenToCategory then
		Settings.OpenToCategory(self.category:GetID())
	end
end

function ns:OpenOptions()
	Config:Open()
end
