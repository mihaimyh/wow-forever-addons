local addonName, ns = ...

-------------------------------------------------------------------------------
-- RetPulse SetupWizard — 4-step Paladin onboarding wizard over Shared\PulseWizard.
-- Runs once per character on first login (never in combat/cinematics); re-open
-- anytime via /rp setup or the Settings panel button.
-------------------------------------------------------------------------------
local SetupWizard = ns:NewModule("SetupWizard")

local function VisibilityLabel(vis)
	if vis == "always" then return "Always" end
	if vis == "target" then return "When targeting an enemy" end
	if vis == "never" then return "Never (Nameplate / FX only)" end
	return "In combat only"
end

ns.PulseWizard.Attach(SetupWizard, {
	addonTitle = "RetPulse",
	frameName = "RetPulseSetupWizardFrame",
	version = 1,
	seenDbKey = "wizardSeenByChar",
	delaySeconds = 2.0,
	isAllowed = function()
		return ns.IsPaladin == true
	end,
	pages = {
		{
			id = "hud",
			title = "Welcome to RetPulse",
			subtitle = "Choose where your rotation HUD appears and when it is visible.",
			items = {
				{
					type = "cards",
					label = "HUD Layout",
					columns = 2,
					height = 60,
					get = function()
						return (ns.db and ns.db.nameplateMode == true) and true or false
					end,
					set = function(val)
						if not ns.db then return end
						ns.db.nameplateMode = val == true
						ns:NotifySetting("nameplateMode", ns.db.nameplateMode)
					end,
					options = {
						{
							value = false,
							title = "Classic HUD",
							desc = "Movable panel with echo pips, swing bar, and spell text.",
						},
						{
							value = true,
							title = "Nameplate Mode",
							desc = "Compact icons anchored beside your target's nameplate.",
						},
					},
				},
				{
					type = "cards",
					label = "HUD Visibility",
					columns = 2,
					height = 46,
					get = function()
						return (ns.db and ns.db.visibility) or "combat"
					end,
					set = function(val)
						if not ns.db then return end
						ns.db.visibility = val
						if ns.SyncVisibilityFields then ns:SyncVisibilityFields() end
						ns:NotifySetting("visibility", val)
					end,
					options = {
						{ value = "combat", title = "In combat", desc = "Show only while fighting." },
						{ value = "target", title = "On target", desc = "Combat or hostile target." },
						{ value = "always", title = "Always", desc = "Softly faded out of combat." },
						{ value = "never", title = "Never (Hide HUD)", desc = "Nameplate & FX only." },
					},
				},
				{
					type = "action",
					label = "HUD Placement",
					desc = "Reveal the Classic HUD for 60 seconds so you can drag it into position.",
					buttonText = "Unlock & Move",
					onClick = function()
						if not ns.db then return end
						ns.db.locked = false
						if ns.SetLocked then ns.SetLocked(false) end
						ns:NotifySetting("locked", false)
					end,
				},
			},
		},
		{
			id = "wheel",
			title = "Mouseover CC & Support Wheel",
			subtitle = "Hover any nearby enemy or ally and press your bound key to open the radial wheel.",
			items = {
				{
					type = "keybind",
					label = "Mouseover Wheel Keybind",
					desc = "Click below, then press any key, modifier combo (e.g. ALT-Q), or mouse button (Middle-Click, Mouse4/5).",
					command = "CLICK RetPulseCCWheelTrigger:LeftButton",
					onChanged = function()
						local wheel = ns:GetModule("CCWheel")
						if wheel and wheel.RefreshConfig then wheel:RefreshConfig() end
					end,
				},
				{
					type = "cards",
					label = "Target Locking Mode",
					columns = 2,
					height = 58,
					get = function()
						return (ns.db and ns.db.ccWheelMode == "target") and "target" or "focus"
					end,
					set = function(val)
						if not ns.db then return end
						ns.db.ccWheelMode = val
						ns:NotifySetting("ccWheelMode", val)
					end,
					options = {
						{
							value = "focus",
							title = "Focus (keep target)",
							desc = "Locks hovered mob on @focus; your DPS target stays untouched.",
						},
						{
							value = "target",
							title = "Target (switch)",
							desc = "Switches your target to the hovered unit when opening.",
						},
					},
				},
				{
					type = "toggle",
					label = "Auto-close on click (in combat)",
					desc = "Close after casting in combat. Off keeps it open on Out of Range so you can spam-click.",
					get = function()
						return not ns.db or ns.db.ccWheelAutoClose ~= false
					end,
					set = function(val)
						if not ns.db then return end
						ns.db.ccWheelAutoClose = val == true
						ns:NotifySetting("ccWheelAutoClose", ns.db.ccWheelAutoClose)
					end,
				},
			},
		},
		{
			id = "gameplay",
			title = "Build, PvP & Reminders",
			subtitle = "Pick your Talent Advisor preset and toggle key combat helpers.",
			items = {
				{
					type = "cards",
					label = "Talent Advisor Preset",
					columns = 2,
					height = 58,
					get = function()
						return (ns.db and ns.db.talentBuild == "leveling") and "leveling" or "dps"
					end,
					set = function(val)
						if not ns.db then return end
						ns.db.talentBuild = val
						local talents = ns:GetModule("Talents")
						if talents and talents.RefreshOverlay then talents:RefreshOverlay() end
						ns:NotifySetting("talentBuild", val)
					end,
					options = {
						{
							value = "dps",
							title = "Unsealed Wrath (DPS)",
							desc = "12/8/31: 5/5 Benediction, 31 Ret / 12 Holy / 8 Prot.",
						},
						{
							value = "leveling",
							title = "Retribution (Leveling)",
							desc = "12/8/31: 5/5 Deflection, 31 Ret / 12 Holy / 8 Prot.",
						},
					},
				},
				{
					type = "toggle",
					label = "Enable PvP mode",
					desc = "Smart Stun Combo, anti-immunity holds, Blink catch, and 360 cast radar vs players.",
					get = function()
						return not ns.db or ns.db.pvpEnabled ~= false
					end,
					set = function(val)
						if not ns.db then return end
						ns.db.pvpEnabled = val == true
						ns:NotifySetting("pvpEnabled", ns.db.pvpEnabled)
					end,
				},
				{
					type = "toggle",
					label = "Auto-AoE from nameplates",
					desc = "Automatically weave Consecration when multiple hostile enemies are in melee range.",
					get = function()
						return not ns.db or ns.db.autoAoe ~= false
					end,
					set = function(val)
						if not ns.db then return end
						ns.db.autoAoe = val == true
						ns:NotifySetting("autoAoe", ns.db.autoAoe)
					end,
				},
				{
					type = "toggle",
					label = "Out-of-combat Blessing & Aura reminders",
					desc = "Remind out of combat when your Paladin Blessing or Aura is missing.",
					get = function()
						if not ns.db then return true end
						return (ns.db.remindAura ~= false) or (ns.db.preferredBlessing ~= "off")
					end,
					set = function(val)
						if not ns.db then return end
						ns.db.remindAura = val == true
						ns.db.preferredBlessing = val and "auto" or "off"
						ns:NotifySetting("remindAura", ns.db.remindAura)
						ns:NotifySetting("preferredBlessing", ns.db.preferredBlessing)
					end,
				},
			},
		},
		{
			id = "finish",
			title = "You're All Set!",
			subtitle = "Here is a summary of your current RetPulse setup on this character.",
			items = {
				{
					type = "summary",
					buildLines = function()
						local db = ns.db or {}
						local wheel = ns:GetModule("CCWheel")
						local boundKey = wheel and wheel.GetBoundKeyLabel and wheel:GetBoundKeyLabel() or "Not bound"
						return {
							{ label = "HUD Layout", value = (db.nameplateMode == true) and "Nameplate Mode" or "Classic HUD" },
							{ label = "HUD Visibility", value = VisibilityLabel(db.visibility) },
							{ label = "CC Wheel Keybind", value = boundKey },
							{ label = "Wheel Mode", value = (db.ccWheelMode == "target") and "Target" or "Focus (auto-clear)" },
							{ label = "Talent Build", value = (db.talentBuild == "leveling") and "Retribution (Leveling)" or "Unsealed Wrath (DPS)" },
							{ label = "PvP Mode", value = (db.pvpEnabled ~= false) and "Enabled" or "Disabled" },
						}
					end,
				},
				{
					type = "note",
					text = "All changes apply immediately without a /reload.\nCommands: /rp (Settings)  |  /rp setup (Re-run wizard)  |  /rp wheel (Wheel status)",
				},
			},
		},
	},
})
