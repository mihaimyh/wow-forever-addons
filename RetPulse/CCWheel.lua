local addonName, ns = ...

-------------------------------------------------------------------------------
-- RetPulse CCWheel — Paladin configuration adapter over shared Libs\PulseWheel.
-- Keeps the shared radial wheel library 100% class-agnostic.
-------------------------------------------------------------------------------
local CCWheel = ns:NewModule("CCWheel")

local CT = ns.PulseWheel and ns.PulseWheel.CREATURE_TYPES or { DEMON = 3, UNDEAD = 6, HUMANOID = 7 }

ns.PulseWheel.Attach(CCWheel, {
	addonTitle = "RetPulse",
	framePrefix = "RetPulseCCWheel",
	hostileFrameName = "RetPulseHostileCCWheel",
	friendlyFrameName = "RetPulseFriendlySupportWheel",
	bindingHeader = "RETPULSE",
	bindingLabel = "Open CC / Support Wheel (Mouseover)",
	masqueGroup = "CC Wheel",
	slashPrefix = "/rp wheel",
	maxSlots = 6,
	isAllowed = function()
		return ns.IsPaladin == true
	end,
	getCooldownWindow = function(spellName)
		local pq = ns:GetModule("PriorityQueue")
		if pq and pq.GetCooldownWindow then
			return pq:GetCooldownWindow(spellName)
		end
		return nil, nil
	end,
	isSpellReady = function(spellName)
		local pq = ns:GetModule("PriorityQueue")
		if pq and pq.IsReady then
			local ready = pq:IsReady(spellName)
			if ready == false and pq.GetRemainingInfo then
				local rem = pq:GetRemainingInfo(spellName)
				return false, rem
			end
			return ready ~= false, 0
		end
		return true, 0
	end,
	hostileSpells = {
		{
			dbKey = "ccWheelSpellHoJ",
			spellKey = "HAMMER_OF_JUSTICE",
			label = "Hammer of Justice",
			tooltip = "Show Hammer of Justice on the hostile wheel when learned.",
		},
		{
			dbKey = "ccWheelSpellRepentance",
			spellKey = "REPENTANCE",
			onlyTypes = { CT.HUMANOID },
			allowPlayers = true,
			reason = "Humanoid only",
			label = "Repentance",
			tooltip = "Show Repentance on the hostile wheel when talented.",
		},
		{
			dbKey = "ccWheelSpellTurnUndead",
			spellKey = "TURN_UNDEAD",
			onlyTypes = { CT.UNDEAD },
			allowPlayers = false,
			reason = "Undead only",
			label = "Turn Undead",
			tooltip = "Show Turn Undead on the hostile wheel when learned.",
		},
		{
			dbKey = "ccWheelSpellJudgement",
			spellKey = "JUDGEMENT",
			label = "Judgement",
			tooltip = "Show Judgement on the hostile wheel for quick off-target judgement.",
		},
		{
			dbKey = "ccWheelSpellHoW",
			spellKey = "HAMMER_OF_WRATH",
			label = "Hammer of Wrath",
			tooltip = "Show Hammer of Wrath on the hostile wheel for mouseover execute snipes.",
		},
		{
			dbKey = "ccWheelSpellExorcism",
			spellKey = "EXORCISM",
			onlyTypes = { CT.DEMON, CT.UNDEAD },
			allowPlayers = false,
			reason = "Undead / Demon only",
			label = "Exorcism",
			tooltip = "Show Exorcism on the hostile wheel when learned.",
		},
	},
	friendlySpells = {
		{
			dbKey = "ccWheelSpellBoP",
			spellKey = "BLESSING_PROTECTION",
			label = "Blessing of Protection",
			tooltip = "Show Blessing of Protection on the friendly wheel when learned.",
		},
		{
			dbKey = "ccWheelSpellFreedom",
			spellKey = "BLESSING_FREEDOM",
			label = "Blessing of Freedom",
			tooltip = "Show Blessing of Freedom on the friendly wheel when learned.",
		},
		{
			dbKey = "ccWheelSpellSacrifice",
			spellKey = "BLESSING_SACRIFICE",
			label = "Blessing of Sacrifice",
			tooltip = "Show Blessing of Sacrifice on the friendly wheel when learned.",
		},
		{
			dbKey = "ccWheelSpellCleanse",
			spellKey = "CLEANSE",
			fallbackKey = "PURIFY",
			label = "Cleanse / Purify",
			tooltip = "Show Cleanse (or Purify at lower levels) on the friendly wheel when learned.",
		},
		{
			dbKey = "ccWheelSpellLayOnHands",
			spellKey = "LAY_ON_HANDS",
			label = "Lay on Hands",
			tooltip = "Show Lay on Hands on the friendly wheel when learned.",
		},
	},
})
