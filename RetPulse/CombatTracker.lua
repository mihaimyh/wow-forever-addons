local addonName, ns = ...

local CombatTracker = ns:NewModule("CombatTracker")

-- Two independent things live here:
--   1. swing timing, from the client's own PLAYER_SWING event (real, not estimated)
--   2. Unsealed Wrath echo state.
--
-- Unsealed Wrath (spell 1310735) is a passive talent whose own aura is flagged
-- hidden, so the stacks are most likely counted server-side and never exposed.
-- We therefore read the aura when the client happens to expose it, and otherwise
-- keep our own count of swings that landed. Misses cannot be detected: the
-- combat log does not exist on this client, so the model can over-count.

local ECHO_DURATION = 15
local MAX_ECHOES = 3
local ECHO_TALENT_ID = 1310735
local ECHO_FURY_ID = 1311701    -- verified live in WoW: Forever 16001 (Echo of Fury)
local ECHO_COMMAND_ID = 1311703 -- verified live in WoW: Forever 16001 (Echo of Command)
local ECHO_RIGHT_ID = 1311704   -- verified live in WoW: Forever 16001 (Echo of Righteousness)
local ECHO_JUSTICE_ID = 1311705 -- verified live in WoW: Forever 16001 (Echo of Justice)
local ECHO_AURA_ID = ECHO_TALENT_ID
local ECHO_AURA_IDS = {
	[ECHO_TALENT_ID] = true,
	[ECHO_FURY_ID] = true,
	[ECHO_COMMAND_ID] = true,
	[ECHO_RIGHT_ID] = true,
	[ECHO_JUSTICE_ID] = true,
}
local ECHO_SEAL_KEY_BY_ID = {
	[ECHO_FURY_ID] = "SEAL_FURY",
	[ECHO_COMMAND_ID] = "SEAL_COMMAND",
	[ECHO_RIGHT_ID] = "SEAL_RIGHT",
	[ECHO_JUSTICE_ID] = "SEAL_JUSTICE",
}
local SEAL_DURATION = 30
local MISS_WINDOW = 0.25
local GROUP_MISS_WINDOW = 0.08
local AURA_CONFIRM_WINDOW = 0.12
local LATE_MISS_WINDOW = 1.05
local SWING_WOUND_WINDOW = 0.04
local MIN_SWING_RATIO = 0.18
local SafeBool = ns.SafeBool
local IsSpellKnownByName = ns.IsSpellKnownByName
local NormalizePlayerName = ns.NormalizePlayerName
local SamePlayerName = ns.SamePlayerName
local GetPlayerNameKeys = ns.GetPlayerNameKeys
local SafeNormalizedUnitName = ns.SafeNormalizedUnitName

local function WallTime()
	if time then return time() end
	if os and os.time then return os.time() end
	return math.floor(GetTime())
end

local function IsPersistentUnitToken(unit)
	return type(unit) == "string" and unit ~= "" and unit ~= "target"
end

local function BaseBlessingName(name)
	return ns.GetBaseBlessingName(name)
end

local function ApplyGroupDutyOrder(order, otherGroupBlessings, now)
	if not otherGroupBlessings or next(otherGroupBlessings) == nil then
		return order
	end
	local preferred = {}
	local deferred = {}
	for _, spellName in ipairs(order) do
		local exp = otherGroupBlessings[spellName]
		if exp and exp > now then
			deferred[#deferred + 1] = spellName
		else
			preferred[#preferred + 1] = spellName
		end
	end
	for _, spellName in ipairs(deferred) do
		preferred[#preferred + 1] = spellName
	end
	return preferred
end

CombatTracker.echoes = 0
CombatTracker.activeSeal = nil
CombatTracker.lastEchoAt = nil
CombatTracker.lastSealAtSwing = nil
CombatTracker.auraReadable = nil
CombatTracker.seenSeals = {}
CombatTracker.swingsTotal = 0
CombatTracker.swingsMissed = 0

CombatTracker.swingStart = nil
CombatTracker.swingDuration = nil
CombatTracker.swingKnown = false



function CombatTracker:OnLogin()
	self:Reset()
	self.castBuffedByName = {}
	self.castBuffedByGuid = {}
	self.castBuffedByUnit = {}
	self.castBuffedByClass = {}
	self.castBuffedSpellByName = {}
	self.castBuffedSpellByGuid = {}
	self.castBuffedSpellByUnit = {}
	self.castBuffedSpellByClass = {}
	self.castOwnBlessings = {}
	self.otherBlessingsOnSelf = {}
	self.otherBlessingsByUnit = {}
	self.otherBlessingsByClass = {}
	self.otherPaladinGroupBlessings = {}
	self.inferredOtherKingsDuty = false
	self.otherAurasOnPlayer = {}
	self.otherSubgroupAuras = {}
	self.ownActiveAura = nil
	self.auraScanValid = false
	self.buffSkipUntil = {}
	self.buffEvents = {}
	self.lastLoggedBuffSuggestKey = nil
	self.lastSentBlessingTarget = nil
	self.lastSentBlessingAt = nil
	self.lastSuggestedSelfBlessing = nil
	self.lastSuggestedSelfBlessingAt = nil
	if ns.db and type(ns.db.lastOwnBlessing) == "table" then
		local saved = ns.db.lastOwnBlessing
		local rem = (type(saved.expiresAt) == "number") and (saved.expiresAt - WallTime()) or 0
		local savedName = (saved.key and ns.SPELLS and ns.SPELLS[saved.key])
			or (ns.ResolveSpellSetting and ns.ResolveSpellSetting(saved.name))
			or saved.name
		if type(savedName) == "string" and savedName ~= "" and rem > 0 and rem <= 960 then
			local exp = GetTime() + rem
			self.activeBlessings = self.activeBlessings or {}
			self.ownBlessings = self.ownBlessings or {}
			self.ownBlessingExpiry = self.ownBlessingExpiry or {}
			self.activeBlessings[savedName] = true
			self.ownBlessings[savedName] = true
			self.ownBlessingExpiry[savedName] = exp
			local base = BaseBlessingName(savedName)
			if base then self.castOwnBlessings[base] = exp end
		else
			ns.db.lastOwnBlessing = nil
		end
	end
	local engine = ns:GetModule("WeaponEngine")
	self.lastWeaponItemID = engine and engine.weaponItemID or nil

	ns:On("PLAYER_SWING", function(_, duration, swingType)
		self:OnSwing(duration, swingType)
	end)

	ns:On("UNIT_ATTACK_SPEED", function(_, unit)
		if unit == "player" then self:ResetSwing() end
	end)

	ns:On("WEAPON_SLOT_CHANGED", function()
		self:ResetSwing()
	end)

	ns:On("UNIT_INVENTORY_CHANGED", function(_, unit)
		if unit == "player" then self:OnWeaponChanged() end
	end)

	ns:On("UNIT_AURA", function(_, unit)
		if unit == "player" then
			self:OnPlayerAura()
			self:RefreshSeal()
		end
	end)

	ns:On("UNIT_SPELLCAST_SENT", function(_, unit, targetName)
		if unit == "player" and ns.IsReadable(targetName) and type(targetName) == "string" and targetName ~= "" then
			self.lastSentBlessingTarget = NormalizePlayerName(targetName)
			self.lastSentBlessingAt = GetTime()
		end
	end)

	ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
		if unit == "player" then
			self:OnSpellCast(spellID)
		elseif not InCombatLockdown() and type(unit) == "string" and not ns.IsSecret(unit)
			and (unit:match("^party%d+$") or unit:match("^raid%d+$")) then
			self:OnGroupSpellCast(unit, spellID)
		end
	end)

	ns:On("GROUP_ROSTER_UPDATE", function()
		self.castBuffedByUnit = {}
		self.castBuffedSpellByUnit = {}
		self.otherSubgroupAuras = {}
	end)

	ns:On("PLAYER_ENTERING_WORLD", function()
		self.castBuffedByName = {}
		self.castBuffedByGuid = {}
		self.castBuffedByUnit = {}
		self.castBuffedByClass = {}
		self.castBuffedSpellByName = {}
		self.castBuffedSpellByGuid = {}
		self.castBuffedSpellByUnit = {}
		self.castBuffedSpellByClass = {}
		self.otherBlessingsOnSelf = {}
		self.otherBlessingsByUnit = {}
		self.otherBlessingsByClass = {}
		self.otherPaladinGroupBlessings = {}
		self.inferredOtherKingsDuty = false
		self.otherAurasOnPlayer = {}
		self.otherSubgroupAuras = {}
		self.buffSkipUntil = {}
		self:ClearLastSuggestedBuff()
		self:ClearLastClickedBuff()
		self.lastSentBlessingTarget = nil
		self.lastSentBlessingAt = nil
		self.lastSuggestedSelfBlessing = nil
		self.lastSuggestedSelfBlessingAt = nil
		self.aurasSecret = ns.AreAurasSecret and ns.AreAurasSecret() or false
		if self.aurasSecret or self:IsInBattleground() then
			if not self:HasValidOwnBlessing() then
				self.needsBlessingAfterDeath = true
			end
			local hasAuraForm = GetShapeshiftForm and (SafeBool(GetShapeshiftForm) == true or (function()
				local okF, f = pcall(GetShapeshiftForm)
				return okF and ns.IsReadable(f) and type(f) == "number" and f > 0
			end)())
			if not self.hasOwnAura and not hasAuraForm then
				self.needsAuraAfterDeath = true
			end
		end
	end)

	ns:On("PLAYER_REGEN_DISABLED", function()
		self.swingsWithSeal = 0
		self.pullSawUndeadOrDemon = (self.targetExorcismEligible == true)
	end)

	ns:On("UNIT_COMBAT", function(_, unit, action)
		self:OnUnitCombat(unit, action)
	end)

	ns:On("COOLDOWN_VIEWER_DATA_LOADED", function()
		self.cdmAttempts = 0
		self:RefreshCdm()
	end)

	ns:On("PLAYER_REGEN_ENABLED", function()
		-- No swings outside combat: drop the ring instead of leaving a finished
		-- cooldown on the icon, which is what made it flash.
		self:ResetSwing()
		self.lastSwingEventAt = nil
		self.glowingSpells = {}
		self.targetCasting = false
		self.notFacingUntil = nil
		self.outOfRangeUntil = nil
		self.hadMeleeWithTarget = false
		self.pullSawUndeadOrDemon = false
		self.targetExorcismRejected = false
		self.targetImmuneUntil = nil
		self.lastUnconfirmedSwing = nil
		if not InCombatLockdown() then
			self.judgedCrusader = false
		end
		-- Retry the Cooldown Manager scan a few times, then stop walking UIParent.
		if (not self.cdmFrames or #self.cdmFrames == 0) and (self.cdmAttempts or 0) < 4 then
			self:RefreshCdm()
		end
		if not InCombatLockdown() then
			self:RefreshSeal()
		end
	end)

	self.glowingSpells = {}
	ns:On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(_, spellID)
		self:SetSpellGlow(spellID, true)
	end)
	ns:On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", function(_, spellID)
		self:SetSpellGlow(spellID, false)
	end)

	C_Timer.After(8, function()
		if (not self.cdmFrames or #self.cdmFrames == 0) and (self.cdmAttempts or 0) < 4 then
			self:RefreshCdm()
		end
	end)

	ns:On("PLAYER_TARGET_CHANGED", function()
		self.targetInRange = nil
		self.targetInRangeAt = nil
		self.targetRangeFromEvent = false
		self.targetCasting = false
		self.notFacingUntil = nil
		self.outOfRangeUntil = nil
		self.hadMeleeWithTarget = false
		self.targetExorcismRejected = false
		self.targetExorcismEligible = nil
		self.targetBuffCovered = false
		self.targetImmuneUntil = nil
		self.lastUnconfirmedSwing = nil
		if self.lastSuggestedBuffUnit == "target" then
			self:ClearLastSuggestedBuff()
		end
		if UnitExists and UnitCreatureType and SafeBool(UnitExists, "target") == true then
			local okT, ct, ctID = pcall(UnitCreatureType, "target")
			if okT then
				local eligible = ns.IsUndeadOrDemonCreatureType(ct, ctID)
				if eligible ~= nil then
					self.targetExorcismEligible = eligible
					if self.targetExorcismEligible and InCombatLockdown() then
						self.pullSawUndeadOrDemon = true
					end
				end
			end
		end
		if not InCombatLockdown() then
			self.judgedCrusader = false
		end
	end)

	ns:On("UI_ERROR_MESSAGE", function(_, _, message)
		if type(message) ~= "string" or ns.IsSecret(message) then return end
		local lower = message:lower()

		if not InCombatLockdown() then
			local now = GetTime()
			local isMorePowerful = (SPELL_FAILED_AURA_BOUNCED and message == SPELL_FAILED_AURA_BOUNCED)
				or lower:find("more powerful", 1, true) ~= nil
			if isMorePowerful then
				if self.lastSuggestedBuffUnit and self.lastSuggestedBuffSpell and (now - (self.lastSuggestedBuffAt or 0)) <= 2.5 then
					self:LogBuffEvent("BUFFERR", "type=morePowerful", "unit=" .. tostring(self.lastSuggestedBuffUnit), "spell=" .. tostring(self.lastSuggestedBuffSpell))
					self:RecordOtherBlessingForTarget(
						self.lastSuggestedBuffGuid,
						self.lastSuggestedBuffName,
						self.lastSuggestedBuffUnit,
						nil,
						self.lastSuggestedBuffSpell,
						300,
						false
					)
					self:ClearLastSuggestedBuff()
				elseif self.lastSuggestedSelfBlessing and (now - (self.lastSuggestedSelfBlessingAt or 0)) <= 2.5 then
					self:LogBuffEvent("BUFFERR", "type=morePowerful", "unit=player", "spell=" .. tostring(self.lastSuggestedSelfBlessing))
					self:RecordOtherBlessingOnSelf(self.lastSuggestedSelfBlessing, 300)
					self.lastSuggestedSelfBlessing = nil
					self.lastSuggestedSelfBlessingAt = nil
				end
			elseif self.lastSuggestedBuffUnit and (now - (self.lastSuggestedBuffAt or 0)) <= 2.0 then
				local isBuffFail = (ERR_OUT_OF_RANGE and message == ERR_OUT_OF_RANGE)
					or (ERR_SPELL_OUT_OF_RANGE and message == ERR_SPELL_OUT_OF_RANGE)
					or (SPELL_FAILED_OUT_OF_RANGE and message == SPELL_FAILED_OUT_OF_RANGE)
					or (SPELL_FAILED_LINE_OF_SIGHT and message == SPELL_FAILED_LINE_OF_SIGHT)
					or (SPELL_FAILED_TARGETS_DEAD and message == SPELL_FAILED_TARGETS_DEAD)
					or (SPELL_FAILED_BAD_TARGETS and message == SPELL_FAILED_BAD_TARGETS)
					or (SPELL_FAILED_BAD_IMPLICIT_TARGETS and message == SPELL_FAILED_BAD_IMPLICIT_TARGETS)
					or (ERR_BADATTACKPOS and message == ERR_BADATTACKPOS)
					or (ERR_GENERIC_NO_TARGET and message == ERR_GENERIC_NO_TARGET)
					or (ERR_GENERIC_NO_VALID_TARGETS and message == ERR_GENERIC_NO_VALID_TARGETS)
					or lower:find("out of range", 1, true) ~= nil
					or lower:find("line of sight", 1, true) ~= nil
					or lower:find("dead", 1, true) ~= nil
					or lower:find("invalid target", 1, true) ~= nil
					or lower:find("too far", 1, true) ~= nil
				if isBuffFail then
					self:LogBuffEvent("BUFFERR", "type=fail", "unit=" .. tostring(self.lastSuggestedBuffUnit), "spell=" .. tostring(self.lastSuggestedBuffSpell), "msg=" .. message)
					self.buffSkipUntil = self.buffSkipUntil or {}
					local untilAt = now + 10.0
					if self.lastSuggestedBuffGuid then self.buffSkipUntil[self.lastSuggestedBuffGuid] = untilAt end
					if self.lastSuggestedBuffName then self.buffSkipUntil[self.lastSuggestedBuffName] = untilAt end
					if IsPersistentUnitToken(self.lastSuggestedBuffUnit) then
						self.buffSkipUntil[self.lastSuggestedBuffUnit] = untilAt
					end
					self:ClearLastSuggestedBuff()
				end
			end
		end

		if ns.db and ns.db.facingAlert ~= false then
			local isFacingErr = (ERR_ATTACK_FACING and message == ERR_ATTACK_FACING)
				or (SPELL_FAILED_UNIT_NOT_INFRONT and message == SPELL_FAILED_UNIT_NOT_INFRONT)
				or lower:find("facing", 1, true) ~= nil
				or lower:find("in front of you", 1, true) ~= nil
			if isFacingErr then
				self.notFacingUntil = GetTime() + 2.0
			end
		end

		if ns.db and ns.db.rangeAlert ~= false then
			local hasHostile = SafeBool(UnitExists, "target") == true
				and SafeBool(UnitCanAttack, "player", "target") == true
				and SafeBool(UnitIsDead, "target") ~= true
			if hasHostile then
				local isRangeErr = (ERR_OUT_OF_RANGE and message == ERR_OUT_OF_RANGE)
					or (ERR_ATTACK_OUT_OF_RANGE and message == ERR_ATTACK_OUT_OF_RANGE)
					or (SPELL_FAILED_OUT_OF_RANGE and message == SPELL_FAILED_OUT_OF_RANGE)
					or (ERR_BADATTACKPOS and message == ERR_BADATTACKPOS)
					or lower:find("out of range", 1, true) ~= nil
					or lower:find("too far away", 1, true) ~= nil
				if isRangeErr then
					self.outOfRangeUntil = GetTime() + 2.0
				end
			end
		end

		if InCombatLockdown() then
			local isBadExoTarget = (SPELL_FAILED_BAD_TARGETS and message == SPELL_FAILED_BAD_TARGETS)
				or (SPELL_FAILED_BAD_IMPLICIT_TARGETS and message == SPELL_FAILED_BAD_IMPLICIT_TARGETS)
				or (SPELL_FAILED_ONLY_UNDEAD and message == SPELL_FAILED_ONLY_UNDEAD)
				or (SPELL_FAILED_ONLY_DEMONS and message == SPELL_FAILED_ONLY_DEMONS)
				or (ERR_GENERIC_NO_VALID_TARGETS and message == ERR_GENERIC_NO_VALID_TARGETS)
				or lower:find("undead", 1, true) ~= nil
				or lower:find("demon", 1, true) ~= nil
				or lower:find("invalid target", 1, true) ~= nil
				or lower:find("bad target", 1, true) ~= nil
			if not isBadExoTarget and ns.EXORCISM_CREATURE_TYPES then
				for cName in pairs(ns.EXORCISM_CREATURE_TYPES) do
					if type(cName) == "string" and cName ~= "" and lower:find(cName:lower(), 1, true) ~= nil then
						isBadExoTarget = true
						break
					end
				end
			end
			if isBadExoTarget then
				self.targetExorcismRejected = true
				self.targetExorcismEligible = false
				self.pullSawUndeadOrDemon = false
			end
		end
	end)

	local function OnTargetCastStart(_, unit)
		if unit == "target" then self.targetCasting = true end
	end
	local function OnTargetCastEnd(_, unit)
		if unit == "target" then self.targetCasting = false end
	end
	ns:On("UNIT_SPELLCAST_START", OnTargetCastStart)
	ns:On("UNIT_SPELLCAST_CHANNEL_START", OnTargetCastStart)
	ns:On("UNIT_SPELLCAST_STOP", OnTargetCastEnd)
	ns:On("UNIT_SPELLCAST_INTERRUPTED", OnTargetCastEnd)
	ns:On("UNIT_SPELLCAST_FAILED", OnTargetCastEnd)
	ns:On("UNIT_SPELLCAST_CHANNEL_STOP", OnTargetCastEnd)
	ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit)
		if unit == "target" then self.targetCasting = false end
	end)

	if C_SwingTimer and C_SwingTimer.EnableRangeCheck and Enum and Enum.PlayerSwingType then
		pcall(C_SwingTimer.EnableRangeCheck, Enum.PlayerSwingType.MainHand, true)
	end

	ns:On("PLAYER_SWING_RANGE_UPDATE", function(_, swingType, isInRange, checksRange)
		local mainHand = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand
		if mainHand ~= nil and swingType ~= nil and not ns.IsSecret(swingType) and swingType ~= mainHand then return end
		if not ns.IsReadable(checksRange) or not checksRange then return end
		if not ns.IsReadable(isInRange) then return end
		self.targetInRange = isInRange and true or false
		self.targetInRangeAt = GetTime()
		self.targetRangeFromEvent = true
		if self.targetInRange then
			self.hadMeleeWithTarget = true
			self.outOfRangeUntil = nil
		end
	end)

	self.activeNameplates = {}
	ns:On("NAME_PLATE_UNIT_ADDED", function(_, unit)
		if type(unit) == "string" and not ns.IsSecret(unit) then
			self.activeNameplates[unit] = true
			self.meleeEnemyCountAt = nil
		end
	end)
	ns:On("NAME_PLATE_UNIT_REMOVED", function(_, unit)
		if type(unit) == "string" and not ns.IsSecret(unit) then
			self.activeNameplates[unit] = nil
			self.meleeEnemyCountAt = nil
		end
	end)

	ns:On("PLAYER_DEAD", function()
		self.activeBlessings = {}
		self.ownBlessings = {}
		self.ownBlessingExpiry = {}
		self.castOwnBlessings = {}
		self.otherBlessingsOnSelf = {}
		self.activeAuras = {}
		self.otherAurasOnPlayer = {}
		self.ownActiveAura = nil
		self.hasOwnAura = false
		self.activeSeal = nil
		self.activeSealID = nil
		self.sealExpiresAt = nil
		self.sealDuration = nil
		self.needsBlessingAfterDeath = true
		self.needsAuraAfterDeath = true
		if ns.db then ns.db.lastOwnBlessing = nil end
	end)

	self:RefreshSeal()
end

function CombatTracker:Reset()
	self.echoes = 0
	self.activeSeal = nil
	self.activeSealID = nil
	self.sealExpiresAt = nil
	self.sealDuration = nil
	self.lastEchoAt = nil
	self.lastSealAtSwing = nil
	self.swingsWithSeal = 0
	self.hadMeleeWithTarget = false
	self.targetImmuneUntil = nil
	self.lastUnconfirmedSwing = nil
	self:ResetSwing()
end

-------------------------------------------------------------------------------
-- Swing timing
-------------------------------------------------------------------------------
local MISS_EVENTS = {
	MISS = true,
	DODGE = true,
	PARRY = true,
	IMMUNE = true,
	DEFLECT = true,
	EVADE = true,
}

function CombatTracker:OnSwing(duration, swingType)
	-- A swing event that lands after the fight is over (the client sends one when
	-- a swing finishes) would draw a timer on an idle icon.
	if not InCombatLockdown() then return end

	local mainHand = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand
	if mainHand ~= nil and swingType ~= nil and not ns.IsSecret(swingType) and swingType ~= mainHand then
		return
	end

	local now = GetTime()

	-- The client sometimes fires a second swing event mid-cycle. If the current
	-- swing barely started (< MIN_SWING_RATIO of swingDuration), drop it as a
	-- duplicate while allowing real Parry-Hasted swings (>= ~20% floor) through.
	local elapsed = self.swingStart and (now - self.swingStart) or nil
	local minInterval = math.max(0.20, (self.swingDuration or 0) * MIN_SWING_RATIO)
	if self.swingKnown and elapsed and elapsed < minInterval then
		self.swingRejected = (self.swingRejected or 0) + 1
		return
	end

	self.lastSwingEventAt = now
	self.swingAccepted = (self.swingAccepted or 0) + 1
	self.notFacingUntil = nil
	self.outOfRangeUntil = nil
	self.hadMeleeWithTarget = true
	self.lastUnconfirmedSwing = nil

	if ns.IsReadable(duration) then
		self.swingStart = now
		self.swingDuration = duration
		self.swingKnown = true
	end

	self.swingEvents = (self.swingEvents or 0) + 1

	-- An echo is only stored by a swing that lands, and the outcome arrives as a
	-- UNIT_COMBAT event a moment later. Count on confirmation, not on the swing.
	-- A faster-than-window swing would overwrite the pending one and lose its
	-- echo: settle the previous swing first.
	if self.pendingSwing then
		self:ConfirmSwing(self.pendingSwing)
	end

	local targetImmune = (self.targetImmuneUntil ~= nil and now <= self.targetImmuneUntil)
	local pending = {
		at = now,
		seal = self:GetActiveSeal(),
		missed = targetImmune,
		inRange = true,
		auraConfirmed = false,
		sawWound = false,
		sawAuraWithCast = false,
	}
	self.pendingSwing = pending
	C_Timer.After(MISS_WINDOW, function()
		self:ConfirmSwing(pending)
	end)
end

-- Unsealed Wrath echo updates trigger UNIT_AURA on the player within ~0.02s of
-- a landed swing; use that as a positive hit confirmation when groupmates hit
-- the same target, and opportunistically sync live CDM stack counts when
-- Blizzard Cooldown Manager exposes them. Never read raw aura tables here.
function CombatTracker:OnPlayerAura()
	if not InCombatLockdown() then return end

	local engine = ns:GetModule("WeaponEngine")
	local db = ns.db or {}
	local hasUnsealedWrath = (engine and engine.hasUnsealedWrath == true) or (db.twistWithoutTalent == true)
	if not hasUnsealedWrath then return end

	local now = GetTime()
	if self.cdmFrames and #self.cdmFrames > 0 then
		local cdmStacks = self:ReadCdmEchoes()
		if cdmStacks ~= nil then
			self.auraReadable = true
			self.lastUnconfirmedSwing = nil
			local clamped = math.min(math.max(cdmStacks, 0), MAX_ECHOES)
			self.echoes = clamped
			if clamped > 0 then
				if type(self.cdmExpiresAt) == "number" and self.cdmExpiresAt > now then
					self.lastEchoAt = self.cdmExpiresAt - ECHO_DURATION
				else
					self.lastEchoAt = now
				end
			else
				self.lastEchoAt = nil
			end
		end
	end

	local pending = self.pendingSwing
	if not pending or pending.auraConfirmed or not pending.seal then return end
	if self.targetImmuneUntil and now <= self.targetImmuneUntil then return end

	if (now - pending.at) <= AURA_CONFIRM_WINDOW then
		if (not pending.sawWound) and self.lastPlayerCastAt and (now - self.lastPlayerCastAt) <= 0.04 then
			pending.sawAuraWithCast = true
			return
		end
		pending.auraConfirmed = true
		pending.missed = false
	end
end

function CombatTracker:RollbackUnconfirmedSwing(action)
	if self.pendingSwing ~= nil then return end
	local u = self.lastUnconfirmedSwing
	if not u then return end
	self.lastUnconfirmedSwing = nil
	self.echoes = u.prevEchoes
	self.lastEchoAt = u.prevLastEchoAt
	self.lastSealAtSwing = u.prevLastSealAtSwing
	if self:GetActiveSeal() == u.seal then
		self.swingsWithSeal = u.prevSwingsWithSeal
	end
	self.swingsMissed = (self.swingsMissed or 0) + 1

	local diag = ns:GetModule("Diag")
	if diag and diag.t0 then
		diag:Add("SWINGROLLBACK",
			tostring(action or "miss"),
			"seal=" .. tostring(u.seal or "none"),
			"model=" .. tostring(self.echoes),
			"missed=" .. tostring(self.swingsMissed))
	end
end

-- Target-side combat result. Only misses/immunities matter here: a landed hit
-- is the absence of a miss event, so this is a one-way flag.
function CombatTracker:OnUnitCombat(unit, action)
	if unit ~= "target" or ns.IsSecret(action) or type(action) ~= "string" then return end
	local now = GetTime()
	if action == "WOUND" then
		self.targetImmuneUntil = nil
		local pending = self.pendingSwing
		if pending and (now - pending.at) <= SWING_WOUND_WINDOW then
			pending.sawWound = true
			if pending.sawAuraWithCast and (not pending.auraConfirmed) and (now - pending.at) <= AURA_CONFIRM_WINDOW then
				pending.auraConfirmed = true
				pending.missed = false
			end
		end
		return
	end
	if action == "IMMUNE" then
		self.targetImmuneUntil = now + 1.5
		local pending = self.pendingSwing
		if pending and (now - pending.at) <= MISS_WINDOW then
			pending.missed = true
			pending.auraConfirmed = false
		elseif not pending and self.lastUnconfirmedSwing
			and (now - self.lastUnconfirmedSwing.at) <= LATE_MISS_WINDOW
			and not (self.lastPlayerCastAt and (now - self.lastPlayerCastAt) <= 0.04) then
			self:RollbackUnconfirmedSwing("IMMUNE")
		end
		return
	end
	if not MISS_EVENTS[action] then return end
	local pending = self.pendingSwing
	local inGroup = SafeBool(IsInGroup) == true
	if pending then
		if pending.missed or pending.auraConfirmed then return end
		local window = inGroup and GROUP_MISS_WINDOW or MISS_WINDOW
		if (now - pending.at) <= window then
			pending.missed = true
		end
	elseif not inGroup and self.lastUnconfirmedSwing
		and (now - self.lastUnconfirmedSwing.at) <= LATE_MISS_WINDOW
		and not (self.lastPlayerCastAt and (now - self.lastPlayerCastAt) <= 0.04) then
		self:RollbackUnconfirmedSwing(action)
	end
end

function CombatTracker:ConfirmSwing(pending)
	if self.pendingSwing ~= pending then return end
	self.pendingSwing = nil

	self.swingsTotal = (self.swingsTotal or 0) + 1
	if pending.missed then
		self.swingsMissed = (self.swingsMissed or 0) + 1
		self.lastUnconfirmedSwing = nil
	else
		local prevEchoes = self:GetEchoes()
		local prevLastEchoAt = self.lastEchoAt
		local prevLastSealAtSwing = self.lastSealAtSwing
		local prevSwingsWithSeal = self.swingsWithSeal
		self:CountEcho(pending.seal, pending.inRange)
		if not pending.auraConfirmed and not self.auraReadable then
			self.lastUnconfirmedSwing = {
				at = pending.at,
				seal = pending.seal,
				prevEchoes = prevEchoes,
				prevLastEchoAt = prevLastEchoAt,
				prevLastSealAtSwing = prevLastSealAtSwing,
				prevSwingsWithSeal = prevSwingsWithSeal,
			}
		else
			self.lastUnconfirmedSwing = nil
		end
	end

	local diag = ns:GetModule("Diag")
	if diag and diag.t0 then
		diag:Add("SWINGRESULT",
			pending.missed and "no-echo" or "echo",
			"seal=" .. tostring(pending.seal or "none"),
			"model=" .. tostring(self.echoes),
			"total=" .. tostring(self.swingsTotal),
			"missed=" .. tostring(self.swingsMissed))
	end
end

function CombatTracker:ResetSwing()
	self.swingStart = nil
	self.swingDuration = nil
	self.swingKnown = false
end

function CombatTracker:GetSwingRemaining()
	if not self.swingKnown or not self.swingStart or not self.swingDuration then
		return nil
	end
	local remaining = self.swingStart + self.swingDuration - GetTime()
	if remaining < 0 then return 0 end
	return remaining
end

-- A global can still finish before the next white swing.
function CombatTracker:IsSwingWindowOpen(gcd)
	local remaining = self:GetSwingRemaining()
	if remaining == nil then return true end
	return remaining > (gcd or 1.5)
end

function CombatTracker:GetSwingProgress()
	local remaining = self:GetSwingRemaining()
	if not remaining or not self.swingDuration or self.swingDuration <= 0 then return nil end
	local progress = 1 - (remaining / self.swingDuration)
	if progress < 0 then return 0 end
	if progress > 1 then return 1 end
	return progress
end

-------------------------------------------------------------------------------
-- Active seal
-------------------------------------------------------------------------------
local function IsAccessibleAuraTable(aura)
	if type(aura) ~= "table" or ns.IsSecret(aura) then return false end
	if canaccesstable ~= nil and not canaccesstable(aura) then return false end
	return true
end

local function IsSpellAuraSecret(spellIdentifier)
	if not C_Secrets or not C_Secrets.ShouldSpellAuraBeSecret then return false end
	local ok, sec = pcall(C_Secrets.ShouldSpellAuraBeSecret, spellIdentifier)
	return ok and ns.IsReadable(sec) and sec == true
end

local function QueryNamedHelpfulAura(unit, spellName)
	if not C_UnitAuras or not unit or not spellName then return nil end
	if IsSpellAuraSecret(spellName) then return nil end
	if C_UnitAuras.GetAuraDataBySpellName then
		local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, spellName, "HELPFUL")
		if ok and IsAccessibleAuraTable(aura) then
			return aura
		end
	end
	if C_UnitAuras.GetUnitAuraBySpellID and C_Spell and C_Spell.GetSpellIDForSpellIdentifier then
		local okId, spellID = pcall(C_Spell.GetSpellIDForSpellIdentifier, spellName)
		if okId and type(spellID) == "number" and not ns.IsSecret(spellID) and not IsSpellAuraSecret(spellID) then
			local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, spellID)
			if ok and IsAccessibleAuraTable(aura) then
				return aura
			end
		end
	end
	return nil
end

local function ExtractAuraName(aura, fallbackName)
	if not IsAccessibleAuraTable(aura) then return nil end
	local okN, name = pcall(function() return aura.name end)
	if okN and type(name) == "string" and not ns.IsSecret(name) and name ~= "" then
		return name
	end
	if fallbackName and (not okN or name == nil) then
		return fallbackName
	end
	return nil
end

local function IsAuraFromPlayer(aura)
	if type(aura) ~= "table" then return false, true end
	local okP, fromFlag = pcall(function() return aura.isFromPlayerOrPlayerPet end)
	if okP and ns.IsReadable(fromFlag) and type(fromFlag) == "boolean" then
		return fromFlag == true, false
	end
	local okS, src = pcall(function() return aura.sourceUnit end)
	if okS and type(src) == "string" and not ns.IsSecret(src) and src ~= "" then
		if src == "player" or src == "pet" then
			return true, false
		end
		if UnitIsUnit then
			local okU, same = pcall(UnitIsUnit, src, "player")
			if okU and ns.IsReadable(same) and type(same) == "boolean" then
				return same == true, false
			end
		else
			return false, false
		end
		local sg = ns.SafeUnitGUID(src)
		local pg = ns.SafeUnitGUID("player")
		if sg and pg then
			return sg == pg, false
		end
		local sNorm = SafeNormalizedUnitName(src)
		local pNorm = SafeNormalizedUnitName("player")
		if sNorm and pNorm then
			return SamePlayerName(sNorm, pNorm), false
		end
	end
	return false, true
end

function CombatTracker:HasOtherPaladinInGroup()
	return ns.ForEachGroupUnit(function(u)
		if SafeBool(UnitExists, u) == true and SafeBool(UnitIsUnit, u, "player") ~= true
			and ns.SafeUnitClass(u) == "PALADIN" then
			return true
		end
	end) == true
end

local EARLY_REFRESH_SECONDS = 60

local function IsBuffExpiringSoon(expiry)
	if ns.db and ns.db.buffRefreshEarly == false then return false end
	if not ns.IsReadable(expiry) or type(expiry) ~= "number" or expiry <= 0 then return false end
	return (expiry - GetTime()) <= EARLY_REFRESH_SECONDS
end

function CombatTracker:WasOwnBlessingCast(blessingName)
	local base = BaseBlessingName(blessingName)
	if not base or not self.castOwnBlessings then return false end
	local exp = self.castOwnBlessings[base]
	return exp ~= nil and exp > GetTime() and not IsBuffExpiringSoon(exp)
end

function CombatTracker:LogBuffEvent(kind, ...)
	self.buffEvents = self.buffEvents or {}
	local parts = { string.format("%.1f %s", GetTime(), tostring(kind or "?")) }
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if v ~= nil and v ~= "" then
			parts[#parts + 1] = tostring(v)
		end
	end
	self.buffEvents[#self.buffEvents + 1] = table.concat(parts, " ")
	while #self.buffEvents > 60 do
		table.remove(self.buffEvents, 1)
	end
end

function CombatTracker:LogBuffSuggestion(kind, spell, unit, unitName)
	if not spell then return end
	local key = tostring(kind) .. "|" .. tostring(spell) .. "|" .. tostring(unit or "player")
	if self.lastLoggedBuffSuggestKey == key then return end
	self.lastLoggedBuffSuggestKey = key
	self:LogBuffEvent("SUGGEST",
		"src=" .. tostring(kind),
		"spell=" .. tostring(spell),
		unit and ("unit=" .. tostring(unit)) or nil,
		unitName and ("name=" .. tostring(unitName)) or nil)
end

function CombatTracker:RecordOtherBlessingOnSelf(spellName, dur)
	local base = BaseBlessingName(spellName)
	if not base then return end
	local now = GetTime()
	self.otherBlessingsOnSelf = self.otherBlessingsOnSelf or {}
	self.otherBlessingsOnSelf[base] = now + (dur or 300)

	local greater = ns.GetGreaterBlessingName(base)
	local hadOwn = (self.castOwnBlessings and self.castOwnBlessings[base] ~= nil)
		or (self.ownBlessings and (self.ownBlessings[base] or self.ownBlessings[greater]))
	self:LogBuffEvent("OTHERBLESS", "scope=self", "spell=" .. tostring(spellName), "dur=" .. tostring(dur or 300), "hadOwn=" .. tostring(hadOwn == true))
	if hadOwn then
		if self.castOwnBlessings then self.castOwnBlessings[base] = nil end
		if self.ownBlessings then
			self.ownBlessings[base] = nil
			self.ownBlessings[greater] = nil
		end
		if self.ownBlessingExpiry then
			self.ownBlessingExpiry[base] = nil
			self.ownBlessingExpiry[greater] = nil
		end
		if self.activeBlessings then
			self.activeBlessings[base] = true
		end
		if ns.db and type(ns.db.lastOwnBlessing) == "table"
			and BaseBlessingName(ns.db.lastOwnBlessing.name) == base then
			ns.db.lastOwnBlessing = nil
		end
		if not self:HasValidOwnBlessing() then
			self.needsBlessingAfterDeath = true
		end
	end
end

function CombatTracker:RecordOtherBlessingForTarget(guid, normName, unitToken, classToken, spellName, dur, isGreater)
	local base = BaseBlessingName(spellName)
	if not base then return end
	self:LogBuffEvent("OTHERBLESS", "scope=target", "spell=" .. tostring(spellName), "unit=" .. tostring(unitToken), "name=" .. tostring(normName), "class=" .. tostring(classToken), "greater=" .. tostring(isGreater == true))
	local exp = GetTime() + (dur or 300)
	self.otherBlessingsByUnit = self.otherBlessingsByUnit or {}

	local nameKeys = GetPlayerNameKeys(normName)
	local keys = {}
	if guid then keys[#keys + 1] = guid end
	for _, key in ipairs(nameKeys) do
		keys[#keys + 1] = key
	end
	if IsPersistentUnitToken(unitToken) then
		keys[#keys + 1] = unitToken
	end

	for _, key in ipairs(keys) do
		self.otherBlessingsByUnit[key] = self.otherBlessingsByUnit[key] or {}
		self.otherBlessingsByUnit[key][base] = exp
	end

	local overwritten = (guid and self.castBuffedSpellByGuid and self.castBuffedSpellByGuid[guid] == base)
		or (IsPersistentUnitToken(unitToken) and self.castBuffedSpellByUnit and self.castBuffedSpellByUnit[unitToken] == base)
	if not overwritten and self.castBuffedSpellByName then
		for _, key in ipairs(nameKeys) do
			if self.castBuffedSpellByName[key] == base then
				overwritten = true
				break
			end
		end
	end
	if overwritten then
		if guid then
			if self.castBuffedByGuid then self.castBuffedByGuid[guid] = nil end
			if self.castBuffedSpellByGuid then self.castBuffedSpellByGuid[guid] = nil end
		end
		for _, key in ipairs(nameKeys) do
			if self.castBuffedByName then self.castBuffedByName[key] = nil end
			if self.castBuffedSpellByName then self.castBuffedSpellByName[key] = nil end
		end
		if IsPersistentUnitToken(unitToken) then
			if self.castBuffedByUnit then self.castBuffedByUnit[unitToken] = nil end
			if self.castBuffedSpellByUnit then self.castBuffedSpellByUnit[unitToken] = nil end
		end
	end

	if isGreater and classToken then
		self.otherBlessingsByClass = self.otherBlessingsByClass or {}
		self.otherBlessingsByClass[classToken] = self.otherBlessingsByClass[classToken] or {}
		self.otherBlessingsByClass[classToken][base] = exp
		if self.castBuffedSpellByClass and self.castBuffedSpellByClass[classToken] == base then
			if self.castBuffedByClass then self.castBuffedByClass[classToken] = nil end
			self.castBuffedSpellByClass[classToken] = nil
		end
	end
end

function CombatTracker:IsUnitInPlayerSubgroup(unit)
	if not unit or SafeBool(UnitIsUnit, unit, "player") == true then return false end
	if SafeBool(IsInRaid) ~= true then
		return type(unit) == "string" and unit:match("^party%d+$") ~= nil
	end

	local idx = type(unit) == "string" and tonumber(unit:match("^raid(%d+)$")) or nil
	if not idx or not GetRaidRosterInfo then return false end
	local okT, _, _, targetSubgroup = pcall(GetRaidRosterInfo, idx)
	if not okT or not ns.IsReadable(targetSubgroup) or type(targetSubgroup) ~= "number" then
		return false
	end

	local playerNorm = SafeNormalizedUnitName("player")
	local total = GetNumGroupMembers and GetNumGroupMembers() or 40
	for i = 1, math.min(total, 40) do
		local okP, rName, _, pSub = pcall(GetRaidRosterInfo, i)
		if okP and ns.IsReadable(pSub) and type(pSub) == "number" then
			local isMe = SafeBool(UnitIsUnit, "raid" .. i, "player") == true
			if not isMe and playerNorm and ns.IsReadable(rName) and type(rName) == "string" then
				isMe = SamePlayerName(NormalizePlayerName(rName), playerNorm)
			end
			if isMe then
				return pSub == targetSubgroup
			end
		end
	end
	return false
end

function CombatTracker:GetOwnActiveAuraName()
	if GetShapeshiftForm then
		local okF, form = pcall(GetShapeshiftForm)
		if okF and ns.IsReadable(form) and type(form) == "number" then
			if form == 0 then
				return nil
			end
			if form > 0 and GetShapeshiftFormInfo then
				local okI, _, _, _, spellID = pcall(GetShapeshiftFormInfo, form)
				if okI and ns.IsReadable(spellID) and type(spellID) == "number" then
					local nm = ns.GetSpellNameByID(spellID)
					if nm and self:IsAuraName(nm) then
						return nm
					end
				end
			end
		end
	end
	return self.ownActiveAura
end

function CombatTracker:OnGroupSpellCast(casterUnit, spellID)
	local spellName = ns.GetSpellNameByID(spellID)
	if not spellName then return end
	if SafeBool(UnitIsUnit, casterUnit, "player") == true then return end

	if self:IsAuraName(spellName) then
		if not self:IsUnitInPlayerSubgroup(casterUnit) then return end
		local casterKey = ns.SafeUnitGUID(casterUnit)
			or SafeNormalizedUnitName(casterUnit)
			or casterUnit
		self.otherSubgroupAuras = self.otherSubgroupAuras or {}
		self.otherSubgroupAuras[casterKey] = spellName
		self:LogBuffEvent("GROUPCAST", "kind=aura", "caster=" .. tostring(casterUnit), "spell=" .. tostring(spellName))
		return
	end

	if not self:IsStatBlessingName(spellName) then return end

	local base = BaseBlessingName(spellName)
	local isGreater = ns.IsGreaterBlessingName(spellName)
	local dur = isGreater and 900 or 300
	local exp = GetTime() + dur

	self.otherPaladinGroupBlessings = self.otherPaladinGroupBlessings or {}
	self.otherPaladinGroupBlessings[base] = exp
	if base == ns.SPELLS.BLESSING_KINGS then
		self.inferredOtherKingsDuty = false
	end

	local tUnit = casterUnit .. "target"
	local tExists = SafeBool(UnitExists, tUnit) == true
	local tFriend = tExists and SafeBool(UnitIsFriend, "player", tUnit) == true
	local tNorm = tExists and SafeNormalizedUnitName(tUnit) or nil
	local persistentUnit
	if tExists and tFriend then
		if SafeBool(UnitIsUnit, tUnit, "player") == true then
			self:LogBuffEvent("GROUPCAST", "kind=blessing", "caster=" .. tostring(casterUnit), "spell=" .. tostring(spellName), "tUnit=" .. tostring(tUnit), "tExists=true", "tFriend=true", "tName=" .. tostring(tNorm), "persistent=player")
			self:RecordOtherBlessingOnSelf(spellName, dur)
			return
		end
		local tGuid = ns.SafeUnitGUID(tUnit)
		local tClass = ns.SafeUnitClass(tUnit)
		persistentUnit = ns.ForEachGroupUnit(function(u)
			if SafeBool(UnitExists, u) == true and SafeBool(UnitIsUnit, u, tUnit) == true then
				return u
			end
		end)
		self:LogBuffEvent("GROUPCAST", "kind=blessing", "caster=" .. tostring(casterUnit), "spell=" .. tostring(spellName), "tUnit=" .. tostring(tUnit), "tExists=true", "tFriend=true", "tName=" .. tostring(tNorm), "persistent=" .. tostring(persistentUnit))
		self:RecordOtherBlessingForTarget(tGuid, tNorm, persistentUnit, tClass, spellName, dur, isGreater)
		if isGreater and tClass == "PALADIN" then
			self:RecordOtherBlessingOnSelf(spellName, dur)
		end
	else
		self:LogBuffEvent("GROUPCAST", "kind=blessing", "caster=" .. tostring(casterUnit), "spell=" .. tostring(spellName), "tUnit=" .. tostring(tUnit), "tExists=" .. tostring(tExists), "tFriend=" .. tostring(tFriend), "tName=" .. tostring(tNorm), "persistent=nil")
	end
end

local function GetLocalizedEchoPrefix()
	local echoName = ns.GetSpellNameByID and ns.GetSpellNameByID(ECHO_COMMAND_ID)
	if (type(echoName) ~= "string" or echoName == "") and C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, ECHO_COMMAND_ID)
		if ok and type(info) == "table" and type(info.name) == "string" and not ns.IsSecret(info.name) then
			echoName = info.name
		end
	end
	local sealCmd = ns.SPELLS and ns.SPELLS.SEAL_COMMAND
	if type(echoName) ~= "string" or echoName == "" or ns.IsSecret(echoName)
		or type(sealCmd) ~= "string" or sealCmd == "" or ns.IsSecret(sealCmd) then
		return nil
	end
	local s = 0
	while s < #echoName and s < #sealCmd and echoName:byte(#echoName - s) == sealCmd:byte(#sealCmd - s) do
		s = s + 1
	end
	if s >= 3 and #echoName > s then
		local prefixLen = #echoName - s
		if echoName:byte(prefixLen + 1) == 32 then
			prefixLen = prefixLen + 1
		end
		return echoName:sub(1, prefixLen)
	end
	return nil
end

local function IsEchoAuraName(name)
	if type(name) ~= "string" or ns.IsSecret(name) or name == "" then return false end
	if name:find("^Echo of ") then return true end
	local prefix = GetLocalizedEchoPrefix()
	return prefix ~= nil and #name > #prefix and name:sub(1, #prefix) == prefix
end

local function IsEchoAura(aura, name)
	local spellId = nil
	if type(aura) == "table" then
		local okId, sid = pcall(function() return aura.spellId end)
		if okId and ns.IsReadable(sid) and type(sid) == "number" then
			spellId = sid
		end
	end
	if spellId and ECHO_AURA_IDS[spellId] then
		return true, spellId
	end
	if IsEchoAuraName(name) then
		if spellId and spellId > 0 then
			ECHO_AURA_IDS[spellId] = true
		end
		return true, spellId
	end
	return false, nil
end

local function ResolveSealFromEchoAura(spellId, name)
	local sealKey = spellId and ECHO_SEAL_KEY_BY_ID[spellId]
	if sealKey and ns.SPELLS and ns.SPELLS[sealKey] then
		return ns.SPELLS[sealKey]
	end
	if type(name) ~= "string" or ns.IsSecret(name) then return nil end
	local suffix
	if name:find("^Echo of ") then
		suffix = name:sub(9)
	else
		local prefix = GetLocalizedEchoPrefix()
		if prefix and #name > #prefix and name:sub(1, #prefix) == prefix then
			suffix = name:sub(#prefix + 1)
		end
	end
	if not suffix or suffix == "" then return nil end
	for sealName in pairs(ns.SEAL_NAMES or {}) do
		if type(sealName) == "string" and #sealName >= #suffix and sealName:sub(-#suffix) == suffix then
			return sealName
		end
	end
	return nil
end

function CombatTracker:RefreshSeal()
	if InCombatLockdown() then
		-- Auras are unreadable while tainted in combat; preserve cast-tracked state.
		return
	end
	if not C_UnitAuras then return end

	local globalSecret = (ns.AreAurasSecret and ns.AreAurasSecret()) == true
	-- Rank-proof: the buff's spell ID changes per rank, its name does not.
	-- If any aura entry errors or returns secret data, this scan proves
	-- nothing and must not wipe what the cast tracker already knows.
	local sawReadable = false
	local sawNamedReadable = false
	local sawSecret = false
	local foundSeal = false
	local foundEcho = false
	local foundEchoStacks = 0
	local foundEchoExpiry = nil
	local foundEchoSeal = nil
	local scanComplete = false
	local foundOwnAura = false
	local foundOwnAuraName = nil
	local foundRighteousFury = false
	local foundAuras = {}
	local foundOtherAuras = {}
	local foundBlessings = {}
	local foundOwnBlessings = {}
	local foundOwnBlessingExpiry = {}
	local foundOtherBlessingExpiry = {}

	local function ConsumePlayerAura(aura, fallbackName)
		local name = ExtractAuraName(aura, fallbackName)
		if not name then
			return false
		end
		local fromPlayer, sourceUnknown = IsAuraFromPlayer(aura)
		local okE, expiry = pcall(function() return aura.expirationTime end)
		local validExpiry = (okE and ns.IsReadable(expiry) and type(expiry) == "number" and expiry > 0) and expiry or nil
		local isEcho, echoSpellId = IsEchoAura(aura, name)
		if isEcho then
			local okA, apps = pcall(function() return aura.applications end)
			local validApps = (okA and ns.IsReadable(apps) and type(apps) == "number") and apps or 0
			if echoSpellId ~= ECHO_TALENT_ID or validApps > 0 then
				foundEcho = true
				foundEchoStacks = validApps > 0 and validApps or 1
				foundEchoExpiry = validExpiry
				foundEchoSeal = ResolveSealFromEchoAura(echoSpellId, name)
			end
			return true
		end
		if name == ns.SPELLS.RIGHTEOUS_FURY then
			foundRighteousFury = true
		elseif self:IsStatBlessingName(name) then
			foundBlessings[name] = true
			local treatAsOwn = fromPlayer
			if not treatAsOwn and sourceUnknown then
				treatAsOwn = self:WasOwnBlessingCast(name) or not self:HasOtherPaladinInGroup()
			end
			if treatAsOwn then
				foundOwnBlessings[name] = true
				if validExpiry then
					foundOwnBlessingExpiry[name] = validExpiry
				end
			else
				foundOtherBlessingExpiry[name] = validExpiry or 0
			end
		elseif self:IsAuraName(name) then
			foundAuras[name] = true
			if fromPlayer then
				foundOwnAura = true
				foundOwnAuraName = name
			else
				foundOtherAuras[name] = true
			end
		elseif not foundSeal and self:IsSealName(name) then
			foundSeal = true
			local prevSeal = self.activeSeal
			self.activeSeal = name
			self.activeSealID = aura.spellId
			self.seenSeals[name] = true
			local validDuration = (ns.IsReadable(aura.duration) and type(aura.duration) == "number" and aura.duration > 0) and aura.duration or nil
			if validDuration then
				self.sealDuration = validDuration
			elseif prevSeal ~= name or not self.sealDuration then
				self.sealDuration = SEAL_DURATION
			end
			if validExpiry and validExpiry > GetTime() then
				self.sealExpiresAt = validExpiry
			elseif prevSeal ~= name or not self.sealExpiresAt then
				-- Auras may report 0 for "no expiration"; never treat that as expired,
				-- and never overwrite an already cast-tracked timer for the same seal.
				self.sealExpiresAt = GetTime() + SEAL_DURATION
			end
		end
		return true
	end

	if not globalSecret and C_UnitAuras.GetAuraDataByIndex then
		for i = 1, 40 do
			local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
			if not ok then
				sawSecret = true
				break
			end
			if not aura then
				-- A clean, readable end of the list (even an empty one) proves the
				-- player has no further buffs, so a cancelled seal can be cleared.
				scanComplete = true
				break
			end
			if ns.IsSecret(aura) then
				sawSecret = true
			elseif ConsumePlayerAura(aura) then
				sawReadable = true
			else
				sawSecret = true
			end
		end
	end

	if globalSecret or sawSecret then
		for _, bName in ipairs(ns.STAT_BLESSING_LIST or {}) do
			local aura = QueryNamedHelpfulAura("player", bName)
			if aura and ConsumePlayerAura(aura, bName) then
				sawNamedReadable = true
			end
		end
		for _, aName in ipairs(ns.PALADIN_AURA_LIST or {}) do
			local aura = QueryNamedHelpfulAura("player", aName)
			if aura and ConsumePlayerAura(aura, aName) then
				sawNamedReadable = true
			end
		end
	end

	-- Out of combat when auras are completely readable: replace blessings & aura state.
	-- On partial or secret scans (e.g. inside a Battleground), keep cast-tracked state
	-- intact and merge any individually readable NeverSecret buffs/auras.
	if not InCombatLockdown() and not globalSecret and not sawSecret and (sawReadable or scanComplete) then
		self.aurasSecret = false
		self.activeBlessings = foundBlessings
		self.ownBlessings = foundOwnBlessings
		self.ownBlessingExpiry = foundOwnBlessingExpiry
		self.activeAuras = foundAuras
		self.otherAurasOnPlayer = foundOtherAuras
		self.ownActiveAura = foundOwnAuraName
		self.auraScanValid = true
		self.hasOwnAura = foundOwnAura
		self.hasRighteousFury = foundRighteousFury
		if next(foundOwnBlessings) ~= nil then
			self.needsBlessingAfterDeath = false
			if ns.db then
				for bName in pairs(foundOwnBlessings) do
					local exp = foundOwnBlessingExpiry[bName]
					local rem = (type(exp) == "number" and exp > GetTime()) and (exp - GetTime()) or 300
					ns.db.lastOwnBlessing = { name = bName, key = ns.SpellKeyForName(bName), expiresAt = WallTime() + rem }
					break
				end
			end
		elseif ns.db then
			ns.db.lastOwnBlessing = nil
		end
		if foundOwnAura then
			self.needsAuraAfterDeath = false
		end
		if not foundSeal then
			self.activeSeal = nil
			self.activeSealID = nil
			self.sealExpiresAt = nil
			self.sealDuration = nil
		end
		if foundEcho then
			self.auraReadable = true
			self.lastUnconfirmedSwing = nil
			self.echoes = math.min(math.max(foundEchoStacks, 1), MAX_ECHOES)
			if foundEchoExpiry and foundEchoExpiry > GetTime() then
				self.lastEchoAt = foundEchoExpiry - ECHO_DURATION
			elseif not self.lastEchoAt then
				self.lastEchoAt = GetTime()
			end
			if foundEchoSeal then
				self.lastSealAtSwing = foundEchoSeal
			end
		elseif not self.pendingSwing and self.echoes and self.echoes > 0 then
			self.lastUnconfirmedSwing = nil
			self.echoes = 0
			self.lastEchoAt = nil
			self.lastSealAtSwing = nil
			self.swingsWithSeal = 0
		end
	else
		self.aurasSecret = globalSecret or (sawSecret and not sawReadable)
		self.auraScanValid = false
		if sawReadable or sawNamedReadable then
			local now = GetTime()
			self.activeBlessings = self.activeBlessings or {}
			self.ownBlessings = self.ownBlessings or {}
			self.ownBlessingExpiry = self.ownBlessingExpiry or {}
			self.castOwnBlessings = self.castOwnBlessings or {}
			for bName in pairs(foundBlessings) do
				self.activeBlessings[bName] = true
				local base = BaseBlessingName(bName)
				if foundOwnBlessings[bName] then
					self.ownBlessings[bName] = true
					local exp = foundOwnBlessingExpiry[bName]
					if exp then
						self.ownBlessingExpiry[bName] = exp
						if base then self.castOwnBlessings[base] = exp end
					end
					self.needsBlessingAfterDeath = false
				else
					local exp = foundOtherBlessingExpiry[bName]
					local rem = (type(exp) == "number" and exp > now) and (exp - now) or 300
					self:RecordOtherBlessingOnSelf(bName, rem)
				end
			end
			self.activeAuras = self.activeAuras or {}
			self.otherAurasOnPlayer = self.otherAurasOnPlayer or {}
			for aName in pairs(foundAuras) do
				self.activeAuras[aName] = true
				if foundOtherAuras[aName] then
					self.otherAurasOnPlayer[aName] = true
				end
			end
			if foundOwnAura then
				self.hasOwnAura = true
				self.ownActiveAura = foundOwnAuraName
				self.needsAuraAfterDeath = false
			end
		end
	end
end

function CombatTracker:ClearLastSuggestedBuff()
	self.lastSuggestedBuffUnit = nil
	self.lastSuggestedBuffGuid = nil
	self.lastSuggestedBuffName = nil
	self.lastSuggestedBuffSpell = nil
	self.lastSuggestedBuffAt = nil
end

function CombatTracker:ClearLastClickedBuff()
	self.lastClickedBuffUnit = nil
	self.lastClickedBuffGuid = nil
	self.lastClickedBuffName = nil
	self.lastClickedBuffSpell = nil
	self.lastClickedBuffAt = nil
end

function CombatTracker:IsTargetBuffCovered()
	return self.targetBuffCovered == true
end

-- Cast tracking is the in-combat (and Battleground secret-aura) fallback:
-- cast events and spell IDs stay readable even when aura names are secret.
function CombatTracker:ResolveClassForTargetName(targetNorm)
	if not targetNorm or not UnitClass then return nil end
	local pNorm = SafeNormalizedUnitName("player")
	if pNorm and SamePlayerName(targetNorm, pNorm) then
		return ns.SafeUnitClass("player")
	end
	if SafeBool(UnitExists, "target") == true then
		local tNorm = SafeNormalizedUnitName("target")
		if SamePlayerName(tNorm, targetNorm) then
			local token = ns.SafeUnitClass("target")
			if token then return token end
		end
	end
	return ns.ForEachGroupUnit(function(u)
		if SafeBool(UnitExists, u) == true then
			local uNorm = SafeNormalizedUnitName(u)
			if SamePlayerName(uNorm, targetNorm) then
				return ns.SafeUnitClass(u)
			end
		end
	end)
end

function CombatTracker:NoteBuffClick(unit, unitName, spellName)
	self.lastClickedBuffUnit = unit
	if unit == "player" then
		self.lastClickedBuffName = SafeNormalizedUnitName("player")
	else
		self.lastClickedBuffName = NormalizePlayerName(unitName)
	end
	self.lastClickedBuffSpell = spellName
	self.lastClickedBuffAt = GetTime()
	self.lastClickedBuffGuid = ns.SafeUnitGUID(unit)
end

function CombatTracker:OnSpellCast(spellID)
	local name = ns.GetSpellNameByID(spellID)
	if not name or not ns.IsPlayerSpellCast(spellID, name) then return end
	self.lastPlayerCastAt = GetTime()
	self.notFacingUntil = nil
	self.outOfRangeUntil = nil

	if name == ns.SPELLS.JUDGEMENT and self:GetActiveSeal() == ns.SPELLS.SEAL_CRUSADER then
		self.judgedCrusader = true
	elseif name == ns.SPELLS.EXORCISM or name == ns.SPELLS.HOLY_WRATH then
		self.targetExorcismEligible = true
		self.targetExorcismRejected = false
		if InCombatLockdown() then
			self.pullSawUndeadOrDemon = true
		end
	end
	if name == ns.SPELLS.BLESSING_FREEDOM or name == ns.SPELLS.BLESSING_PROTECTION then
		local now = GetTime()
		local sentTarget = (self.lastSentBlessingTarget and (now - (self.lastSentBlessingAt or 0)) <= 2.0) and self.lastSentBlessingTarget or nil
		local playerNorm = SafeNormalizedUnitName("player")
		local clickedTeammate = self.lastClickedBuffUnit and self.lastClickedBuffUnit ~= "player" and self.lastClickedBuffSpell == name
			and (now - (self.lastClickedBuffAt or 0)) <= 2.5
		local targetFriend = (not sentTarget) and SafeBool(UnitExists, "target") == true and SafeBool(UnitIsFriend, "player", "target") == true
			and SafeBool(UnitIsUnit, "target", "player") == false
		local onSelf = (not clickedTeammate) and (not targetFriend) and (not sentTarget or (playerNorm and SamePlayerName(sentTarget, playerNorm)))
		if onSelf then
			if self.activeBlessings and self.ownBlessings then
				for bName in pairs(self.ownBlessings) do
					self.activeBlessings[bName] = nil
				end
			end
			self.ownBlessings = {}
			self.ownBlessingExpiry = {}
			self.castOwnBlessings = {}
			self.needsBlessingAfterDeath = true
			if ns.db then ns.db.lastOwnBlessing = nil end
		end
		return
	end
	if self:IsStatBlessingName(name) then
		local now = GetTime()
		local dur = ns.IsGreaterBlessingName(name) and 900 or 300
		local exp = now + dur

		local targetNorm, targetGuid, targetUnit, via
		local clickedNorm, suggestedNorm
		if self.lastSentBlessingTarget and (now - (self.lastSentBlessingAt or 0)) <= 2.0 then
			targetNorm = self.lastSentBlessingTarget
			self.lastSentBlessingTarget = nil
			self.lastSentBlessingAt = nil
			via = "sent"
		else
			self.lastSentBlessingTarget = nil
			self.lastSentBlessingAt = nil
		end

		if self.lastClickedBuffUnit and self.lastClickedBuffSpell == name
			and (now - (self.lastClickedBuffAt or 0)) <= 2.5 then
			if not targetNorm or SamePlayerName(targetNorm, self.lastClickedBuffName) then
				targetUnit = self.lastClickedBuffUnit
				targetGuid = self.lastClickedBuffGuid
				clickedNorm = self.lastClickedBuffName
				targetNorm = targetNorm or clickedNorm
				via = via and ("click+" .. via) or "click"
			end
			self:ClearLastClickedBuff()
		elseif self.lastSuggestedBuffUnit and self.lastSuggestedBuffSpell == name
			and (now - (self.lastSuggestedBuffAt or 0)) <= 4.0 then
			if not targetNorm or SamePlayerName(targetNorm, self.lastSuggestedBuffName) then
				suggestedNorm = self.lastSuggestedBuffName
				targetNorm = targetNorm or suggestedNorm
				targetGuid = self.lastSuggestedBuffGuid
				targetUnit = self.lastSuggestedBuffUnit
				via = via or "suggested"
			end
		end

		if targetNorm and not targetUnit then
			local matchedUnit, matchedGuid = ns.ForEachGroupUnit(function(u)
				if SafeBool(UnitExists, u) == true then
					local uNorm = SafeNormalizedUnitName(u)
					if uNorm and SamePlayerName(uNorm, targetNorm) then
						return u, ns.SafeUnitGUID(u)
					end
				end
			end)
			if matchedUnit then
				targetUnit = matchedUnit
				targetGuid = matchedGuid or targetGuid
			end
		end

		if not targetNorm and not targetUnit and SafeBool(UnitExists, "target") == true and SafeBool(UnitIsFriend, "player", "target") == true then
			targetNorm = SafeNormalizedUnitName("target")
			targetGuid = ns.SafeUnitGUID("target")
			targetUnit = "target"
			via = "target"
		elseif not targetNorm and not targetUnit then
			targetNorm = SafeNormalizedUnitName("player")
			targetGuid = ns.SafeUnitGUID("player")
			via = "self"
		end

		self.castBuffedByName = self.castBuffedByName or {}
		self.castBuffedByGuid = self.castBuffedByGuid or {}
		self.castBuffedByUnit = self.castBuffedByUnit or {}
		self.castBuffedByClass = self.castBuffedByClass or {}
		self.castBuffedSpellByName = self.castBuffedSpellByName or {}
		self.castBuffedSpellByGuid = self.castBuffedSpellByGuid or {}
		self.castBuffedSpellByUnit = self.castBuffedSpellByUnit or {}
		self.castBuffedSpellByClass = self.castBuffedSpellByClass or {}
		local baseSpell = BaseBlessingName(name)
		local targetKeys = GetPlayerNameKeys(targetNorm)
		for _, key in ipairs(targetKeys) do
			self.castBuffedByName[key] = exp
			self.castBuffedSpellByName[key] = baseSpell
		end
		if clickedNorm then
			self.castBuffedByName[clickedNorm] = exp
			self.castBuffedSpellByName[clickedNorm] = baseSpell
		end
		if suggestedNorm then
			self.castBuffedByName[suggestedNorm] = exp
			self.castBuffedSpellByName[suggestedNorm] = baseSpell
		end
		if targetGuid then
			self.castBuffedByGuid[targetGuid] = exp
			self.castBuffedSpellByGuid[targetGuid] = baseSpell
		end
		if IsPersistentUnitToken(targetUnit) then
			self.castBuffedByUnit[targetUnit] = exp
			self.castBuffedSpellByUnit[targetUnit] = baseSpell
		end

		if self.otherBlessingsByUnit and baseSpell then
			if targetGuid and self.otherBlessingsByUnit[targetGuid] then
				self.otherBlessingsByUnit[targetGuid][baseSpell] = nil
			end
			for _, key in ipairs(targetKeys) do
				if self.otherBlessingsByUnit[key] then
					self.otherBlessingsByUnit[key][baseSpell] = nil
				end
			end
			if IsPersistentUnitToken(targetUnit) and self.otherBlessingsByUnit[targetUnit] then
				self.otherBlessingsByUnit[targetUnit][baseSpell] = nil
			end
		end

		if self.lastSuggestedBuffUnit and ((targetUnit and targetUnit == self.lastSuggestedBuffUnit)
			or (targetGuid and targetGuid == self.lastSuggestedBuffGuid)
			or (targetNorm and SamePlayerName(targetNorm, self.lastSuggestedBuffName))) then
			self:ClearLastSuggestedBuff()
		end

		local trace = ns:GetModule("Trace")
		if trace and trace.enabled and trace.Record then
			trace:Record("BUFFCAST",
				"spell=" .. tostring(name),
				"unit=" .. tostring(targetUnit),
				"name=" .. tostring(targetNorm),
				"via=" .. tostring(via))
		end

		local classToken
		if ns.IsGreaterBlessingName(name) then
			classToken = self:ResolveClassForTargetName(targetNorm)
			if classToken then
				self.castBuffedByClass[classToken] = exp
				self.castBuffedSpellByClass[classToken] = baseSpell
			end
		end

		local playerNorm = SafeNormalizedUnitName("player")
		local onSelf = (not targetNorm and not targetUnit)
			or (targetUnit == "player")
			or (targetUnit and SafeBool(UnitIsUnit, targetUnit, "player") == true)
			or (playerNorm and SamePlayerName(targetNorm, playerNorm))
			or (classToken == "PALADIN")
		self:LogBuffEvent("SELFCAST", "kind=blessing", "spell=" .. tostring(name), "via=" .. tostring(via), "unit=" .. tostring(targetUnit), "name=" .. tostring(targetNorm), "onSelf=" .. tostring(onSelf == true), "class=" .. tostring(classToken))
		if onSelf then
			self.activeBlessings = self.activeBlessings or {}
			self.ownBlessings = self.ownBlessings or {}
			self.ownBlessingExpiry = self.ownBlessingExpiry or {}
			self.castOwnBlessings = self.castOwnBlessings or {}
			self.activeBlessings[name] = true
			self.ownBlessings[name] = true
			self.ownBlessingExpiry[name] = exp
			if baseSpell then
				self.castOwnBlessings[baseSpell] = exp
				if self.otherBlessingsOnSelf then
					self.otherBlessingsOnSelf[baseSpell] = nil
				end
			end
			self.needsBlessingAfterDeath = false
			if ns.db then
				ns.db.lastOwnBlessing = { name = name, key = ns.SpellKeyForName(name), expiresAt = WallTime() + dur }
			end
		end
		local aurasSecret = (ns.AreAurasSecret and ns.AreAurasSecret()) or self.aurasSecret
		if aurasSecret and self:HasOtherPaladinInGroup() and ((ns.db and ns.db.preferredBlessing) or "auto") == "auto" then
			if baseSpell == ns.SPELLS.BLESSING_KINGS then
				if self.inferredOtherKingsDuty and self.otherPaladinGroupBlessings then
					self.otherPaladinGroupBlessings[ns.SPELLS.BLESSING_KINGS] = nil
					self.inferredOtherKingsDuty = false
				end
			elseif (baseSpell == ns.SPELLS.BLESSING_MIGHT or baseSpell == ns.SPELLS.BLESSING_WISDOM)
				and IsSpellKnownByName(ns.SPELLS.BLESSING_KINGS) then
				self.otherPaladinGroupBlessings = self.otherPaladinGroupBlessings or {}
				local existing = self.otherPaladinGroupBlessings[ns.SPELLS.BLESSING_KINGS]
				if not (existing and existing > now and not self.inferredOtherKingsDuty) then
					self.inferredOtherKingsDuty = true
					self.otherPaladinGroupBlessings[ns.SPELLS.BLESSING_KINGS] = now + dur
				else
					self.otherPaladinGroupBlessings[ns.SPELLS.BLESSING_KINGS] = math.max(existing, now + dur)
				end
			end
		end
		return
	end
	if self:IsAuraName(name) then
		self.activeAuras = self.activeAuras or {}
		self.activeAuras[name] = true
		self.ownActiveAura = name
		self.hasOwnAura = true
		self.needsAuraAfterDeath = false
		self:LogBuffEvent("SELFCAST", "kind=aura", "spell=" .. tostring(name))
		return
	end
	if not ns.IsSealBuffCast(spellID, name) then return end

	self.sealCasts = (self.sealCasts or 0) + 1
	self.lastCastName = name
	-- Swapping seals starts a fresh "swings with this seal" count: the
	-- detonation swing has not happened yet.
	if self.activeSeal ~= name then
		self.swingsWithSeal = 0
	end
	self.activeSeal = name
	self.activeSealID = spellID
	self.seenSeals[name] = true
	self.sealDuration = SEAL_DURATION
	self.sealExpiresAt = GetTime() + SEAL_DURATION
end

-- Any damage-dealing seal counts, plus any other seal, so the HUD never nags
-- the player to cast a seal that is already up.
function CombatTracker:IsSealName(name)
	return ns.IsSealName(name)
end

function CombatTracker:IsBlessingName(name)
	return ns.IsBlessingName(name)
end

function CombatTracker:IsStatBlessingName(name)
	return ns.IsStatBlessingName(name)
end

function CombatTracker:IsAuraName(name)
	return ns.IsAuraName(name)
end

function CombatTracker:ResolveBlessingSpell(baseSpell)
	if not baseSpell then return nil end
	if (not ns.db or ns.db.preferGreaterBlessings ~= false) and IsInRaid and IsInRaid() then
		local greater = ns.GetGreaterBlessingName(baseSpell)
		if IsSpellKnownByName(greater) and C_Spell and C_Spell.IsSpellUsable then
			local okU, usable = pcall(C_Spell.IsSpellUsable, greater)
			if okU and not ns.IsSecret(usable) and usable == true then
				return greater
			end
		end
	end
	return baseSpell
end

function CombatTracker:HasValidOwnBlessing()
	local own = self.ownBlessings
	if not own then return false end
	local ownExpiry = self.ownBlessingExpiry or {}
	local now = GetTime()
	for bName in pairs(own) do
		local exp = ownExpiry[bName]
		if (not exp or exp > now) and not IsBuffExpiringSoon(exp) then
			return true
		end
	end
	return false
end

function CombatTracker:SelectAvailablePaladinSpell(order, opts)
	opts = opts or {}
	local list = order
	if opts.deferByGroupDuty then
		list = ApplyGroupDutyOrder(order, opts.deferByGroupDuty, opts.now or GetTime())
	end
	local blocked = opts.blocked or {}
	local allowRefresh = opts.allowRefresh or {}
	local exclude = opts.exclude
	local checkGreater = opts.checkGreater == true
	local resolve = opts.resolve
	local accept = opts.accept

	for _, spellName in ipairs(list) do
		if spellName ~= exclude and IsSpellKnownByName(spellName) then
			local isBlocked = (blocked[spellName] and not allowRefresh[spellName])
			if not isBlocked and checkGreater then
				local greater = ns.GetGreaterBlessingName(spellName)
				isBlocked = (blocked[greater] and not allowRefresh[greater])
			end
			if not isBlocked then
				local resolved = resolve and resolve(spellName) or spellName
				if accept then
					local ok, stop = accept(resolved, spellName)
					if ok then return resolved end
					if stop then return nil end
				else
					return resolved
				end
			end
		end
	end
	return nil
end

function CombatTracker:GetMissingBlessing()
	if InCombatLockdown() then return nil end
	if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return nil end
	local aurasSecret = (ns.AreAurasSecret and ns.AreAurasSecret()) or self.aurasSecret
	if aurasSecret and not self.needsBlessingAfterDeath then
		-- When auras are secret, still allow reminding if our own cast-tracked
		-- Blessing has expired or is expiring soon (< 60s).
		if not self.ownBlessings or next(self.ownBlessings) == nil or self:HasValidOwnBlessing() then
			return nil
		end
	end

	local pref = (ns.db and ns.db.preferredBlessing) or "auto"
	if pref == "off" then return nil end

	local now = GetTime()
	local active = {}
	for k, v in pairs(self.activeBlessings or {}) do
		if v then active[k] = true end
	end
	for bBase, exp in pairs(self.otherBlessingsOnSelf or {}) do
		if exp and exp > now then
			active[bBase] = true
			active[ns.GetGreaterBlessingName(bBase)] = true
		end
	end

	local own = self.ownBlessings or {}
	local ownExpiry = self.ownBlessingExpiry or {}

	if pref == "auto" then
		-- Satisfied when YOU have your own Blessing active on yourself and not
		-- expiring soon (< 60s). Track which own blessing is expiring so we can refresh it.
		local expiringOwn = {}
		for bName in pairs(own) do
			if IsBuffExpiringSoon(ownExpiry[bName]) then
				expiringOwn[bName] = true
			else
				return nil
			end
		end
		local order = {
			ns.SPELLS.BLESSING_KINGS,
			ns.SPELLS.BLESSING_MIGHT,
			ns.SPELLS.BLESSING_WISDOM,
		}
		local resolved = self:SelectAvailablePaladinSpell(order, {
			blocked = active,
			allowRefresh = expiringOwn,
			checkGreater = true,
			deferByGroupDuty = aurasSecret and self.otherPaladinGroupBlessings or nil,
			now = now,
			resolve = function(s) return self:ResolveBlessingSpell(s) end,
		})
		if resolved then
			self.lastSuggestedSelfBlessing = resolved
			self.lastSuggestedSelfBlessingAt = now
			self:LogBuffSuggestion("self", resolved, "player", "You")
			return resolved
		end
		return nil
	end

	local map = {
		kings = ns.SPELLS.BLESSING_KINGS,
		might = ns.SPELLS.BLESSING_MIGHT,
		wisdom = ns.SPELLS.BLESSING_WISDOM,
	}
	local desired = map[pref]
	if not desired or not IsSpellKnownByName(desired) then return nil end
	local greater = ns.GetGreaterBlessingName(desired)
	if active[desired] or active[greater] then
		local isOwnExpiring = (own[desired] and IsBuffExpiringSoon(ownExpiry[desired]))
			or (own[greater] and IsBuffExpiringSoon(ownExpiry[greater]))
		if not isOwnExpiring then return nil end
	end
	local resolved = self:ResolveBlessingSpell(desired)
	self.lastSuggestedSelfBlessing = resolved
	self.lastSuggestedSelfBlessingAt = now
	self:LogBuffSuggestion("self", resolved, "player", "You")
	return resolved
end

local CASTER_CLASSES = { MAGE = true, PRIEST = true, WARLOCK = true }
local PHYSICAL_CLASSES = { WARRIOR = true, ROGUE = true }

local function BlessingOrderForUnit(unit)
	local classToken = ns.SafeUnitClass(unit)

	local powerType
	if UnitPowerType then
		local okP, pt = pcall(UnitPowerType, unit)
		if okP and ns.IsReadable(pt) and type(pt) == "number" then
			powerType = pt
		end
	end

	-- Casters always prefer Kings -> Wisdom (never Might).
	if classToken and CASTER_CLASSES[classToken] then
		return { ns.SPELLS.BLESSING_KINGS, ns.SPELLS.BLESSING_WISDOM }
	end
	-- Pure rage/energy melee prefer Kings -> Might (never Wisdom).
	if classToken and PHYSICAL_CLASSES[classToken] then
		return { ns.SPELLS.BLESSING_KINGS, ns.SPELLS.BLESSING_MIGHT }
	end
	-- Bear/Cat Druids (rage/energy) prefer Kings -> Might -> Wisdom so a second Paladin still offers Wisdom.
	if powerType == 1 or powerType == 3 then
		if classToken == "DRUID" then
			return { ns.SPELLS.BLESSING_KINGS, ns.SPELLS.BLESSING_MIGHT, ns.SPELLS.BLESSING_WISDOM }
		end
		return { ns.SPELLS.BLESSING_KINGS, ns.SPELLS.BLESSING_MIGHT }
	end
	if classToken == "HUNTER" then
		return { ns.SPELLS.BLESSING_KINGS, ns.SPELLS.BLESSING_MIGHT, ns.SPELLS.BLESSING_WISDOM }
	end
	if powerType == 0 then
		return { ns.SPELLS.BLESSING_KINGS, ns.SPELLS.BLESSING_WISDOM, ns.SPELLS.BLESSING_MIGHT }
	end
	return { ns.SPELLS.BLESSING_KINGS, ns.SPELLS.BLESSING_MIGHT, ns.SPELLS.BLESSING_WISDOM }
end

function CombatTracker:FindMissingBlessingForUnit(unit, dryRun)
	local exists = SafeBool(UnitExists, unit) == true
	local connected = (not UnitIsConnected) or (SafeBool(UnitIsConnected, unit) == true)
	local isSelf = SafeBool(UnitIsUnit, unit, "player") == true
	if not (exists and connected and not isSelf) then
		return nil
	end
	if UnitIsVisible and SafeBool(UnitIsVisible, unit) ~= true then
		return nil
	end
	if UnitInPhase and SafeBool(UnitInPhase, unit) == false then
		return nil
	end

	local rawName = ns.SafeUnitName(unit)
	local unitNorm = NormalizePlayerName(rawName)
	local unitKeys = GetPlayerNameKeys(unitNorm)
	local unitGuid = ns.SafeUnitGUID(unit)

	local dead = (UnitIsDeadOrGhost and SafeBool(UnitIsDeadOrGhost, unit) ~= false)
		or (UnitIsDead and SafeBool(UnitIsDead, unit) ~= false)
		or (UnitIsGhost and SafeBool(UnitIsGhost, unit) ~= false)
		or false
	if dead then
		if not dryRun then
			for _, key in ipairs(unitKeys) do
				if self.castBuffedByName then self.castBuffedByName[key] = nil end
				if self.castBuffedSpellByName then self.castBuffedSpellByName[key] = nil end
				if self.otherBlessingsByUnit then self.otherBlessingsByUnit[key] = nil end
			end
			if unitGuid then
				if self.castBuffedByGuid then self.castBuffedByGuid[unitGuid] = nil end
				if self.castBuffedSpellByGuid then self.castBuffedSpellByGuid[unitGuid] = nil end
				if self.otherBlessingsByUnit then self.otherBlessingsByUnit[unitGuid] = nil end
			end
			if self.castBuffedByUnit then self.castBuffedByUnit[unit] = nil end
			if self.castBuffedSpellByUnit then self.castBuffedSpellByUnit[unit] = nil end
			if self.otherBlessingsByUnit then self.otherBlessingsByUnit[unit] = nil end
		end
		return nil
	end

	local now = GetTime()
	if self.buffSkipUntil then
		local skipAt = (unitGuid and self.buffSkipUntil[unitGuid])
			or (unitNorm and self.buffSkipUntil[unitNorm])
			or (IsPersistentUnitToken(unit) and self.buffSkipUntil[unit])
		if skipAt and now < skipAt then
			return nil
		end
	end

	local hasOwn = false
	local active = {}
	local aurasSecret = (ns.AreAurasSecret and ns.AreAurasSecret()) or self.aurasSecret

	local nameExp = 0
	if self.castBuffedByName then
		for _, key in ipairs(unitKeys) do
			local exp = self.castBuffedByName[key]
			if exp and exp > nameExp then nameExp = exp end
		end
	end
	local guidExp = unitGuid and self.castBuffedByGuid and self.castBuffedByGuid[unitGuid] or nil
	local unitExp = IsPersistentUnitToken(unit) and self.castBuffedByUnit and self.castBuffedByUnit[unit] or nil
	local classToken = ns.SafeUnitClass(unit)
	local classExp = (classToken and self.castBuffedByClass) and self.castBuffedByClass[classToken] or nil
	local bestCastExp = math.max(nameExp, guidExp or 0, unitExp or 0, classExp or 0)

	if self.otherBlessingsByUnit then
		local keys = { unitGuid, IsPersistentUnitToken(unit) and unit or nil }
		for _, key in ipairs(unitKeys) do
			keys[#keys + 1] = key
		end
		for _, key in pairs(keys) do
			local tbl = key and self.otherBlessingsByUnit[key]
			if type(tbl) == "table" then
				for bBase, exp in pairs(tbl) do
					if exp and exp > now then
						active[bBase] = true
					end
				end
			end
		end
	end
	if classToken and self.otherBlessingsByClass and type(self.otherBlessingsByClass[classToken]) == "table" then
		for bBase, exp in pairs(self.otherBlessingsByClass[classToken]) do
			if exp and exp > now then
				active[bBase] = true
			end
		end
	end

	local function ConsumeUnitBlessingAura(aura, fallbackName)
		local name = ExtractAuraName(aura, fallbackName)
		if not name then
			return false
		end
		if self:IsStatBlessingName(name) then
			local fromPlayer, sourceUnknown = IsAuraFromPlayer(aura)
			if fromPlayer then
				local okE, exp = pcall(function() return aura.expirationTime end)
				if IsBuffExpiringSoon(okE and exp or nil) then
					-- Expiring own blessing: allow re-buffing instead of treating as covered.
				else
					hasOwn = true
				end
			elseif sourceUnknown and bestCastExp > now and not IsBuffExpiringSoon(bestCastExp) then
				hasOwn = true
			else
				active[name] = true
			end
		end
		return true
	end

	if aurasSecret then
		if bestCastExp > now and not IsBuffExpiringSoon(bestCastExp) then
			hasOwn = true
		end
		if not hasOwn then
			for _, bName in ipairs(ns.STAT_BLESSING_LIST or {}) do
				local aura = QueryNamedHelpfulAura(unit, bName)
				if aura then
					ConsumeUnitBlessingAura(aura, bName)
					if hasOwn then break end
				end
			end
		end
	else
		if (bestCastExp - now) > 290 then
			hasOwn = true
		end
		if not hasOwn then
			if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return nil end
			local sawSecret = false
			local sawReadable = false
			local sawNamedReadable = false
			for i = 1, 40 do
				local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
				if not ok then
					sawSecret = true
					break
				end
				if not aura then break end
				if ns.IsSecret(aura) then
					sawSecret = true
				elseif ConsumeUnitBlessingAura(aura) then
					sawReadable = true
					if hasOwn then break end
				else
					sawSecret = true
				end
			end
			if not hasOwn and sawSecret then
				for _, bName in ipairs(ns.STAT_BLESSING_LIST or {}) do
					local aura = QueryNamedHelpfulAura(unit, bName)
					if aura and ConsumeUnitBlessingAura(aura, bName) then
						sawNamedReadable = true
						if hasOwn then break end
					end
				end
				if not hasOwn and not sawReadable and not sawNamedReadable then
					return nil
				end
			end
		end
	end

	if hasOwn then
		if unit == "target" and not dryRun then self.targetBuffCovered = true end
		return nil
	end

	local missingButOutOfRange = false
	local resolved = self:SelectAvailablePaladinSpell(BlessingOrderForUnit(unit), {
		blocked = active,
		checkGreater = true,
		deferByGroupDuty = aurasSecret and self.otherPaladinGroupBlessings or nil,
		now = now,
		resolve = function(s) return self:ResolveBlessingSpell(s) end,
		accept = function(candidate)
			local inRange = false
			local rangeKnown = false
			if C_Spell and C_Spell.IsSpellInRange then
				local okR, r = pcall(C_Spell.IsSpellInRange, candidate, unit)
				if okR and ns.IsReadable(r) then
					inRange = (r == true)
					rangeKnown = true
				end
			end
			if not rangeKnown and CheckInteractDistance then
				local close = SafeBool(CheckInteractDistance, unit, 4)
				if close ~= nil then
					inRange = close
					rangeKnown = true
				end
			end
			if not rangeKnown and UnitInRange then
				local okU, rU, checkedU = pcall(UnitInRange, unit)
				if okU and ns.IsReadable(checkedU) and checkedU == true and ns.IsReadable(rU) then
					inRange = (rU == true)
				end
			end
			if inRange then
				return true, false
			end
			missingButOutOfRange = true
			return false, true
		end,
	})
	if resolved then
		local unitName = rawName or unit
		if not dryRun then
			self.lastSuggestedBuffUnit = unit
			self.lastSuggestedBuffGuid = unitGuid
			self.lastSuggestedBuffName = unitNorm
			self.lastSuggestedBuffSpell = resolved
			self.lastSuggestedBuffAt = now
		end
		return resolved, unit, unitName
	end
	if unit == "target" and not dryRun and not missingButOutOfRange and next(active) ~= nil then
		self.targetBuffCovered = true
	end
	return nil
end

function CombatTracker:InspectUnitBuffs(unit)
	local lines = {}
	if SafeBool(UnitExists, unit) ~= true then
		lines[#lines + 1] = tostring(unit) .. ": not present"
		return lines
	end

	local now = GetTime()
	local rawName = ns.SafeUnitName(unit)
	local fullName = GetUnitName and (function()
		local okU, u = pcall(GetUnitName, unit, true)
		return okU and ns.Safe(u, "nil") or "err"
	end)() or "missing"
	local unitNorm = NormalizePlayerName(rawName)
	local unitKeys = GetPlayerNameKeys(unitNorm)
	local unitGuid = ns.SafeUnitGUID(unit)
	local classToken = ns.SafeUnitClass(unit)
	local connected = (not UnitIsConnected) or (SafeBool(UnitIsConnected, unit) == true)
	local visible = UnitIsVisible and SafeBool(UnitIsVisible, unit)
	local inPhase = UnitInPhase and SafeBool(UnitInPhase, unit)
	local dead = (UnitIsDeadOrGhost and SafeBool(UnitIsDeadOrGhost, unit) ~= false)
		or (UnitIsDead and SafeBool(UnitIsDead, unit) ~= false)
		or (UnitIsGhost and SafeBool(UnitIsGhost, unit) ~= false)
		or false

	local inRange = "missing"
	if C_Spell and C_Spell.IsSpellInRange then
		local okR, r = pcall(C_Spell.IsSpellInRange, ns.SPELLS.BLESSING_KINGS, unit)
		inRange = okR and ns.Safe(r, "nil") or "err"
	end

	lines[#lines + 1] = string.format("%s: name=%s full=%s class=%s conn=%s vis=%s phase=%s dead=%s range=%s",
		tostring(unit),
		tostring(rawName or "SECRET/nil"),
		tostring(fullName),
		tostring(classToken or "SECRET/nil"),
		tostring(connected),
		tostring(visible),
		tostring(inPhase),
		tostring(dead),
		tostring(inRange))

	local readableCount, secretCount, stoppedErr = 0, 0, nil
	local indexHits = {}
	if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
		for i = 1, 40 do
			local okI, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
			if not okI then
				stoppedErr = tostring(aura)
				break
			end
			if not aura then break end
			if ns.IsSecret(aura) then
				secretCount = secretCount + 1
			else
				local nm = ExtractAuraName(aura)
				if not nm then
					secretCount = secretCount + 1
				else
					readableCount = readableCount + 1
					if self:IsStatBlessingName(nm) or self:IsAuraName(nm) or nm == ns.SPELLS.RIGHTEOUS_FURY then
						local okId, id = pcall(function() return aura.spellId end)
						local okFp, fp = pcall(function() return aura.isFromPlayerOrPlayerPet end)
						local okSrc, src = pcall(function() return aura.sourceUnit end)
						local okExp, exp = pcall(function() return aura.expirationTime end)
						local fromPlayer, srcUnknown = IsAuraFromPlayer(aura)
						local remStr = "nil"
						if okExp and ns.IsReadable(exp) and type(exp) == "number" then
							remStr = string.format("%.0fs", exp - now)
						elseif okExp and ns.IsSecret(exp) then
							remStr = "SECRET"
						end
						indexHits[#indexHits + 1] = string.format("%s[id=%s fp=%s src=%s isMe=%s unk=%s rem=%s]",
							nm,
							okId and ns.Safe(id, "nil") or "err",
							okFp and ns.Safe(fp, "nil") or "err",
							okSrc and ns.Safe(src, "nil") or "err",
							tostring(fromPlayer),
							tostring(srcUnknown),
							remStr)
					end
				end
			end
		end
	end
	lines[#lines + 1] = string.format("  aurasIndex: readable=%d secret=%d err=%s hits=[%s]",
		readableCount,
		secretCount,
		tostring(stoppedErr or "none"),
		#indexHits > 0 and table.concat(indexHits, "; ") or "none")

	if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
		local namedParts = {}
		for _, bName in ipairs(ns.STAT_BLESSING_LIST or {}) do
			local okN, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, bName, "HELPFUL")
			if not okN then
				namedParts[#namedParts + 1] = bName .. "=err"
			elseif ns.IsSecret(aura) then
				namedParts[#namedParts + 1] = bName .. "=SECRET"
			elseif aura then
				local okFp, fp = pcall(function() return aura.isFromPlayerOrPlayerPet end)
				local okSrc, src = pcall(function() return aura.sourceUnit end)
				local fromPlayer, srcUnknown = IsAuraFromPlayer(aura)
				namedParts[#namedParts + 1] = string.format("%s=hit(fp=%s,src=%s,isMe=%s,unk=%s)",
					bName,
					okFp and ns.Safe(fp, "nil") or "err",
					okSrc and ns.Safe(src, "nil") or "err",
					tostring(fromPlayer),
					tostring(srcUnknown))
			end
		end
		lines[#lines + 1] = "  aurasByName: " .. (#namedParts > 0 and table.concat(namedParts, "; ") or "all nil")
	end

	local castParts = {}
	local otherParts = {}
	if SafeBool(UnitIsUnit, unit, "player") == true then
		for bName in pairs(self.ownBlessings or {}) do
			local exp = self.ownBlessingExpiry and self.ownBlessingExpiry[bName]
			castParts[#castParts + 1] = string.format("own:%s=%.0fs", tostring(bName), (exp or 0) - now)
		end
		for bBase, exp in pairs(self.castOwnBlessings or {}) do
			if exp and exp > now then
				castParts[#castParts + 1] = string.format("castOwn:%s=%.0fs", tostring(bBase), exp - now)
			end
		end
		for bBase, exp in pairs(self.otherBlessingsOnSelf or {}) do
			if exp and exp > now then
				otherParts[#otherParts + 1] = string.format("self:%s=%.0fs", tostring(bBase), exp - now)
			end
		end
	else
		local function addCastEntry(label, exp, spell)
			if exp and exp > now then
				castParts[#castParts + 1] = string.format("%s:%s=%.0fs", label, tostring(spell or "?"), exp - now)
			end
		end
		if unitGuid and self.castBuffedByGuid then
			addCastEntry("guid", self.castBuffedByGuid[unitGuid], self.castBuffedSpellByGuid and self.castBuffedSpellByGuid[unitGuid])
		end
		if IsPersistentUnitToken(unit) and self.castBuffedByUnit then
			addCastEntry("unit", self.castBuffedByUnit[unit], self.castBuffedSpellByUnit and self.castBuffedSpellByUnit[unit])
		end
		if classToken and self.castBuffedByClass then
			addCastEntry("class", self.castBuffedByClass[classToken], self.castBuffedSpellByClass and self.castBuffedSpellByClass[classToken])
		end
		for _, key in ipairs(unitKeys) do
			if self.castBuffedByName then
				addCastEntry("name:" .. key, self.castBuffedByName[key], self.castBuffedSpellByName and self.castBuffedSpellByName[key])
			end
		end

		local function addOtherTbl(label, tbl)
			if type(tbl) ~= "table" then return end
			for bBase, exp in pairs(tbl) do
				if exp and exp > now then
					otherParts[#otherParts + 1] = string.format("%s:%s=%.0fs", label, tostring(bBase), exp - now)
				end
			end
		end
		if self.otherBlessingsByUnit then
			if unitGuid then addOtherTbl("guid", self.otherBlessingsByUnit[unitGuid]) end
			if IsPersistentUnitToken(unit) then addOtherTbl("unit", self.otherBlessingsByUnit[unit]) end
			for _, key in ipairs(unitKeys) do
				addOtherTbl("name:" .. key, self.otherBlessingsByUnit[key])
			end
		end
		if classToken and self.otherBlessingsByClass then
			addOtherTbl("class", self.otherBlessingsByClass[classToken])
		end
	end

	local skipStr = "none"
	if self.buffSkipUntil then
		local skipAt = (unitGuid and self.buffSkipUntil[unitGuid])
			or (unitNorm and self.buffSkipUntil[unitNorm])
			or (IsPersistentUnitToken(unit) and self.buffSkipUntil[unit])
		if skipAt and skipAt > now then
			skipStr = string.format("%.1fs", skipAt - now)
		end
	end

	local sugStr = "self"
	if SafeBool(UnitIsUnit, unit, "player") ~= true then
		sugStr = tostring(self:FindMissingBlessingForUnit(unit, true) or "none")
	end

	lines[#lines + 1] = string.format("  tracker: cast=[%s] other=[%s] skip=%s suggest=%s",
		#castParts > 0 and table.concat(castParts, ", ") or "none",
		#otherParts > 0 and table.concat(otherParts, ", ") or "none",
		skipStr,
		sugStr)

	return lines
end

function CombatTracker:GetMissingTargetBlessing()
	self.targetBuffCovered = false
	if InCombatLockdown() then return nil end
	if ns.db and ns.db.remindGroupBlessings == false then return nil end
	if UnitIsDeadOrGhost and SafeBool(UnitIsDeadOrGhost, "player") ~= false then return nil end
	if SafeBool(UnitExists, "target") ~= true then return nil end
	if UnitIsPlayer and SafeBool(UnitIsPlayer, "target") ~= true then return nil end
	if UnitCanAttack and SafeBool(UnitCanAttack, "player", "target") ~= false then return nil end
	if UnitIsFriend and SafeBool(UnitIsFriend, "player", "target") ~= true then return nil end
	local s, u, n = self:FindMissingBlessingForUnit("target")
	if s then self:LogBuffSuggestion("target", s, u, n) end
	return s, u, n
end

function CombatTracker:GetMissingGroupBlessing()
	if InCombatLockdown() then return nil end
	if ns.db and ns.db.remindGroupBlessings == false then return nil end
	if UnitIsDeadOrGhost and SafeBool(UnitIsDeadOrGhost, "player") ~= false then return nil end

	local s, u, n = ns.ForEachGroupUnit(function(unit)
		local spellName, resolvedUnit, unitName = self:FindMissingBlessingForUnit(unit)
		if spellName then
			return spellName, resolvedUnit, unitName
		end
	end)
	if s then self:LogBuffSuggestion("group", s, u, n) end
	return s, u, n
end

function CombatTracker:FindDispelForUnit(unit, spellName, canMagic)
	local exists = (unit == "player") or (UnitExists and UnitExists(unit))
	local connected = (unit == "player") or (not UnitIsConnected) or UnitIsConnected(unit)
	local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)
	if not (exists and connected and not dead) then return nil end

	for i = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
		if not ok or not aura then break end
		local dispel = aura.dispelName
		if type(dispel) == "string" and not ns.IsSecret(dispel) then
			if dispel == "Poison" or dispel == "Disease" or (canMagic and dispel == "Magic") then
				local inRange = true
				if unit ~= "player" and C_Spell and C_Spell.IsSpellInRange then
					local okR, r = pcall(C_Spell.IsSpellInRange, spellName, unit)
					if okR and ns.IsReadable(r) and r == false then
						inRange = false
					end
				end
				if inRange then
					local unitName = (unit == "player") and "You" or (ns.SafeUnitName(unit) or unit)
					return spellName, unit, unitName, dispel
				end
			end
		end
	end
	return nil
end

function CombatTracker:GetMissingDispel()
	if InCombatLockdown() then return nil end
	if ns.AreAurasSecret and ns.AreAurasSecret() then return nil end
	if ns.db and ns.db.remindDispel == false then return nil end
	if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return nil end
	if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return nil end

	local spellName, canMagic
	if IsSpellKnownByName(ns.SPELLS.CLEANSE) then
		spellName, canMagic = ns.SPELLS.CLEANSE, true
	elseif IsSpellKnownByName(ns.SPELLS.PURIFY) then
		spellName, canMagic = ns.SPELLS.PURIFY, false
	else
		return nil
	end

	local s, u, n = self:FindDispelForUnit("player", spellName, canMagic)
	if s then return s, u, n end

	if UnitExists and UnitExists("target") and (not UnitIsPlayer or UnitIsPlayer("target"))
		and (not UnitCanAttack or not UnitCanAttack("player", "target"))
		and (not UnitIsFriend or UnitIsFriend("player", "target"))
		and (not UnitIsUnit or not UnitIsUnit("target", "player")) then
		s, u, n = self:FindDispelForUnit("target", spellName, canMagic)
		if s then return s, u, n end
	end

	return ns.ForEachGroupUnit(function(unit)
		if not (UnitIsUnit and UnitIsUnit(unit, "player")) then
			local gSpell, gUnit, gName = self:FindDispelForUnit(unit, spellName, canMagic)
			if gSpell then return gSpell, gUnit, gName end
		end
	end)
end

function CombatTracker:GetThreatBuffWarning()
	if InCombatLockdown() then return nil end
	if ns.AreAurasSecret and ns.AreAurasSecret() then return nil end
	if ns.db and ns.db.warnRighteousFury == false then return nil end
	if not (IsInGroup and IsInGroup()) then return nil end
	if not self.hasRighteousFury then return nil end
	if UnitGroupRolesAssigned then
		local okR, role = pcall(UnitGroupRolesAssigned, "player")
		if okR and not ns.IsSecret(role) and role == "TANK" then
			return nil
		end
	end
	return ns.SPELLS.RIGHTEOUS_FURY
end

function CombatTracker:GetMissingAura()
	if InCombatLockdown() then return nil end
	if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return nil end
	if ns.db and ns.db.remindAura == false then return nil end

	local otherAuras = {}
	for auraName, active in pairs(self.otherAurasOnPlayer or {}) do
		if active then otherAuras[auraName] = true end
	end
	for _, auraName in pairs(self.otherSubgroupAuras or {}) do
		if type(auraName) == "string" then otherAuras[auraName] = true end
	end
	if not self.hasOwnAura then
		for auraName, active in pairs(self.activeAuras or {}) do
			if active then otherAuras[auraName] = true end
		end
	end

	local form = 0
	if GetShapeshiftForm then
		local okF, f = pcall(GetShapeshiftForm)
		if okF and ns.IsReadable(f) and type(f) == "number" then
			form = f
		end
	end
	local myAura = self:GetOwnActiveAuraName()
	local aurasSecret = (ns.AreAurasSecret and ns.AreAurasSecret()) or self.aurasSecret

	if aurasSecret then
		local duplicateInSubgroup = (myAura ~= nil and otherAuras[myAura] == true)
		if not duplicateInSubgroup then
			if self.hasOwnAura or form > 0 then return nil end
			if not self.needsAuraAfterDeath then return nil end
		end
	else
		if self.hasOwnAura then
			if not (myAura and otherAuras[myAura]) then
				return nil
			end
		elseif form > 0 then
			if myAura then
				if not otherAuras[myAura] then return nil end
			elseif not self.auraScanValid or next(otherAuras) == nil then
				return nil
			end
		end
	end

	local order = {
		ns.SPELLS.AURA_RETRIBUTION,
		ns.SPELLS.AURA_SANCTITY,
		ns.SPELLS.AURA_DEVOTION,
		ns.SPELLS.AURA_CONCENTRATION,
	}
	local resolved = self:SelectAvailablePaladinSpell(order, {
		blocked = otherAuras,
		exclude = myAura,
	})
	if resolved then self:LogBuffSuggestion("aura", resolved, "player", "You") end
	return resolved
end

function CombatTracker:IsSealAvailable(name)
	if not name then return false end
	if self.seenSeals[name] then return true end
	return ns.IsSpellKnownByName(name)
end

function CombatTracker:GetActiveSeal()
	if self.activeSeal and self.sealExpiresAt and GetTime() > self.sealExpiresAt then
		self.activeSeal = nil
		self.activeSealID = nil
		self.sealExpiresAt = nil
		self.sealDuration = nil
	end
	return self.activeSeal
end

function CombatTracker:GetActiveSealID()
	return self.activeSealID
end

-- Swings landed since the active seal last changed. The detonation swing is the
-- first one, so the queue waits for it before sending the player back.
function CombatTracker:GetSwingsWithSeal()
	return self.swingsWithSeal or 0
end

-------------------------------------------------------------------------------
-- Weapon swap: a main-hand change wipes every echo
-------------------------------------------------------------------------------
function CombatTracker:OnWeaponChanged()
	local engine = ns:GetModule("WeaponEngine")
	local previous = self.lastWeaponItemID
	engine:ReadWeapon()
	local current = engine.weaponItemID
	self.lastWeaponItemID = current

	self:ResetSwing()

	if previous ~= nil and current ~= previous then
		self.lastUnconfirmedSwing = nil
		self.echoes = 0
		self.lastEchoAt = nil
		self.lastSealAtSwing = nil
		self.swingsWithSeal = 0
	end
end

-------------------------------------------------------------------------------
-- Echoes
-------------------------------------------------------------------------------
-- The client's own stacks, when it exposes them. Returns nil when unreadable.
function CombatTracker:ReadAuraEchoes()
	-- Best source: Blizzard's Cooldown Manager, which keeps aura data for the
	-- talent and exposes it through its own widgets (readable where raw auras
	-- are blocked to tainted code in combat).
	local cdmStacks = self:ReadCdmEchoes()
	if cdmStacks then
		self.auraReadable = true
		if cdmStacks > MAX_ECHOES then cdmStacks = MAX_ECHOES end
		return cdmStacks
	end

	-- Raw player auras throw while tainted in combat; the Cooldown Manager above
	-- is the only in-combat source. Fall back to the cast model otherwise.
	if InCombatLockdown() then
		self.auraReadable = false
		return nil
	end

	if not C_UnitAuras then return nil end

	if C_UnitAuras.GetPlayerAuraBySpellID then
		for spellId in pairs(ECHO_AURA_IDS) do
			local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellId)
			if ok and type(aura) == "table" and not ns.IsSecret(aura) then
				local okS, stacks = pcall(function() return aura.applications end)
				if okS and ns.IsReadable(stacks) and type(stacks) == "number" then
					if spellId ~= ECHO_TALENT_ID and stacks <= 0 then
						stacks = 1
					end
					if stacks >= 0 then
						self.auraReadable = true
						if stacks > MAX_ECHOES then stacks = MAX_ECHOES end
						return stacks
					end
				end
			end
		end
	end

	if C_UnitAuras.GetAuraDataByIndex then
		for i = 1, 40 do
			local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
			if not ok then break end
			if not aura then break end
			if not ns.IsSecret(aura) then
				local name = ExtractAuraName(aura)
				local isEcho, echoSpellId = IsEchoAura(aura, name)
				if isEcho then
					local okS, stacks = pcall(function() return aura.applications end)
					if okS and ns.IsReadable(stacks) and type(stacks) == "number" then
						if echoSpellId ~= ECHO_TALENT_ID and stacks <= 0 then
							stacks = 1
						end
						if stacks >= 0 then
							self.auraReadable = true
							if stacks > MAX_ECHOES then stacks = MAX_ECHOES end
							return stacks
						end
					end
				end
			end
		end
	end

	self.auraReadable = false
	return nil
end

-------------------------------------------------------------------------------
-- Cooldown Manager bridge
-------------------------------------------------------------------------------
local CDM_VIEWER_NAMES = {
	"BuffIconCooldownViewer",
	"BuffBarCooldownViewer",
	"EssentialCooldownViewer",
	"UtilityCooldownViewer",
}

local function IsFrameForbidden(frame)
	if type(frame) ~= "table" then return true end
	if type(frame.IsForbidden) == "function" then
		local ok, forbidden = pcall(frame.IsForbidden, frame)
		if not ok or forbidden then return true end
	end
	return false
end

local function ReadFieldSafe(obj, key)
	local ok, val = pcall(function() return obj[key] end)
	if not ok then return nil end
	return val
end

function CombatTracker:RefreshCdm()
	self.cdmAttempts = (self.cdmAttempts or 0) + 1

	if not C_CooldownViewer or not C_CooldownViewer.GetCooldownViewerCategorySet then
		self.cdmReport = "C_CooldownViewer missing"
		return
	end

	local ids = {}
	for category = 0, 8 do
		local ok, list = pcall(C_CooldownViewer.GetCooldownViewerCategorySet, category, true)
		if ok and type(list) == "table" then
			for _, cooldownID in ipairs(list) do
				local okInfo, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
				if okInfo and type(info) == "table" then
					local match = info.spellID and ECHO_AURA_IDS[info.spellID] == true
					if not match and type(info.linkedSpellIDs) == "table" then
						for _, linked in ipairs(info.linkedSpellIDs) do
							if ECHO_AURA_IDS[linked] then
								match = true
								break
							end
						end
					end
					if match then ids[cooldownID] = true end
				end
			end
		end
	end

	local idCount = 0
	for _ in pairs(ids) do idCount = idCount + 1 end
	if idCount == 0 then
		self.cdmReport = "no cooldown id for the talent"
		return
	end

	local frames = {}
	local seen = {}
	local scanned = 0

	local function Scan(frame, depth)
		if depth > 6 or scanned > 2500 then return end
		if IsFrameForbidden(frame) or seen[frame] then return end
		seen[frame] = true
		scanned = scanned + 1

		local cooldownID = ReadFieldSafe(frame, "cooldownID")
		if type(cooldownID) == "number" and ids[cooldownID] then
			frames[#frames + 1] = frame
		else
			local item = ReadFieldSafe(frame, "itemData")
			if type(item) == "table" then
				local itemCdID = ReadFieldSafe(item, "cooldownID")
				if type(itemCdID) == "number" and ids[itemCdID] then
					frames[#frames + 1] = frame
				end
			end
		end

		local getChildren = ReadFieldSafe(frame, "GetChildren")
		if type(getChildren) ~= "function" then return end
		local okChildren, children = pcall(function() return { getChildren(frame) } end)
		if not okChildren or type(children) ~= "table" then return end
		for i = 1, #children do
			Scan(children[i], depth + 1)
		end
	end

	-- Prefer Blizzard's dedicated Cooldown Viewer containers before touching UIParent.
	local roots = {}
	for _, name in ipairs(CDM_VIEWER_NAMES) do
		local viewer = _G[name]
		if viewer then roots[#roots + 1] = viewer end
	end
	if #roots == 0 and UIParent then
		roots[1] = UIParent
	end

	local okScan = true
	for _, root in ipairs(roots) do
		local ok = pcall(Scan, root, 0)
		if not ok then okScan = false end
	end

	self.cdmFrames = frames
	self.cdmReport = string.format("ids=%d frames=%d scanned=%d ok=%s",
		idCount, #frames, scanned, tostring(okScan))

	-- The Unsealed Wrath fallback depends on the CDM frames: tell the engine.
	local engine = ns:GetModule("WeaponEngine")
	if engine and engine.RefreshTalents and #frames > 0 and not engine.hasUnsealedWrath then
		engine:RefreshTalents()
	end
end

function CombatTracker:ReadCdmEchoes()
	if not self.cdmFrames then self:RefreshCdm() end
	if not self.cdmFrames or #self.cdmFrames == 0 then return nil end

	for _, frame in ipairs(self.cdmFrames) do
		if not IsFrameForbidden(frame) then
			local item = ReadFieldSafe(frame, "itemData")
			local aura = type(item) == "table" and ReadFieldSafe(item, "auraDataCached") or nil
			if type(aura) == "table" then
				local stacks = ReadFieldSafe(aura, "applications")
				if ns.IsReadable(stacks) then
					local expiry = ReadFieldSafe(aura, "expirationTime")
					self.cdmExpiresAt = ns.IsReadable(expiry) and expiry or nil
					return stacks
				end
			end

			local charge = ReadFieldSafe(frame, "ChargeCount")
			if type(charge) == "table" and type(charge.GetText) == "function" then
				local ok, text = pcall(charge.GetText, charge)
				if ok and text and not ns.IsSecret(text) then
					local value = tonumber(text)
					if value then return value end
				end
			end
		end
	end

	return nil
end

function CombatTracker:IsInSwingRange()
	if self.targetRangeFromEvent and self.targetInRange ~= nil then
		return self.targetInRange
	end
	local now = GetTime()
	if self.targetInRange ~= nil and self.targetInRangeAt and (now - self.targetInRangeAt) < 0.15 then
		return self.targetInRange
	end

	local ok, inRange = pcall(function()
		if C_SwingTimer and C_SwingTimer.IsTargetWithinSwingRange and Enum and Enum.PlayerSwingType then
			return C_SwingTimer.IsTargetWithinSwingRange(Enum.PlayerSwingType.MainHand)
		end
		return nil
	end)

	self.targetInRangeAt = now
	if ok and inRange ~= nil and ns.IsReadable(inRange) then
		self.targetInRange = inRange and true or false
	else
		local meleeSpellInRange = nil
		if C_Spell and C_Spell.IsSpellInRange and ns.SPELLS and ns.SPELLS.HOLY_STRIKE then
			local okS, rS = pcall(C_Spell.IsSpellInRange, ns.SPELLS.HOLY_STRIKE, "target")
			if okS and rS ~= nil and ns.IsReadable(rS) then
				meleeSpellInRange = rS and true or false
			end
		end
		if meleeSpellInRange ~= nil then
			self.targetInRange = meleeSpellInRange
		else
			-- No answer: assume a target we can hit, the model is best-effort anyway.
			self.targetInRange = (SafeBool(UnitExists, "target") == true)
				and (SafeBool(UnitIsDead, "target") ~= true) or false
		end
	end
	if self.targetInRange then
		self.hadMeleeWithTarget = true
		self.outOfRangeUntil = nil
	end
	return self.targetInRange
end

function CombatTracker:CountEcho(sealOverride, inRangeOverride)
	local engine = ns:GetModule("WeaponEngine")
	local db = ns.db or {}
	local hasUnsealedWrath = (engine and engine.hasUnsealedWrath == true) or (db.twistWithoutTalent == true)

	-- Without the talent there are no echoes at all; do not invent them.
	if not hasUnsealedWrath then
		self.echoes = 0
		self.lastEchoAt = nil
		return
	end

	local activeSeal = self:GetActiveSeal()
	local seal = sealOverride or activeSeal
	if not seal then
		self.echoes = 0
		return
	end

	local prevEchoes = self:GetEchoes()
	local prevSeal = self.lastSealAtSwing
	local inRange = (inRangeOverride ~= nil) and inRangeOverride or self:IsInSwingRange()

	-- A different seal than the one on the previous swing consumed every echo.
	-- That swing is itself the first swing with the new seal (the detonation).
	-- Only credit swingsWithSeal when this swing belongs to the currently active
	-- seal; a late confirmation from the previous seal after a swap must never
	-- count as the detonation swing of the newly cast seal.
	if prevSeal ~= nil and prevSeal ~= seal then
		self.echoes = 0
		if seal == activeSeal then
			self.swingsWithSeal = 1
		end
		if prevEchoes > 0 and inRange then
			local fx = ns:GetModule("FX")
			if fx and fx.PlayEchoDetonate then
				fx:PlayEchoDetonate(prevEchoes, prevSeal, seal)
			end
		end
	elseif seal == activeSeal then
		self.swingsWithSeal = (self.swingsWithSeal or 0) + 1
	end
	self.lastSealAtSwing = seal

	local auraStacks = self:ReadAuraEchoes()
	if auraStacks then
		self.echoes = auraStacks
		if auraStacks > 0 then self.lastEchoAt = GetTime() end
		return
	end

	if not inRange then return end
	self.lastEchoAt = GetTime()
	if self.echoes >= MAX_ECHOES then return end

	self.echoes = self.echoes + 1
end

function CombatTracker:GetEchoes()
	if self.lastEchoAt and (GetTime() - self.lastEchoAt) > ECHO_DURATION then
		self.echoes = 0
		self.lastEchoAt = nil
		self.lastSealAtSwing = nil
		self.swingsWithSeal = 0
	end
	return self.echoes
end

function CombatTracker:GetEchoSeal()
	if self:GetEchoes() <= 0 then
		return nil
	end
	return self.lastSealAtSwing
end

function CombatTracker:GetMaxEchoes()
	return MAX_ECHOES
end

function CombatTracker:GetEchoDuration()
	return ECHO_DURATION
end

function CombatTracker:GetEchoRemaining()
	if not self.lastEchoAt then return nil end
	local remaining = ECHO_DURATION - (GetTime() - self.lastEchoAt)
	if remaining < 0 then return 0 end
	return remaining
end

function CombatTracker:GetSealRemaining()
	if not self.sealExpiresAt then return nil end
	local remaining = self.sealExpiresAt - GetTime()
	if remaining < 0 then return 0 end
	return remaining
end

function CombatTracker:GetSealDuration()
	return (self.sealDuration and self.sealDuration > 0) and self.sealDuration or SEAL_DURATION
end

function CombatTracker:SetSpellGlow(spellID, glowing)
	local name = ns.GetSpellNameByID(spellID)
	if not name then return end
	self.glowingSpells = self.glowingSpells or {}
	self.glowingSpells[name] = glowing and true or nil
end

function CombatTracker:IsSpellGlowing(name)
	if not name then return false end
	if self.glowingSpells and self.glowingSpells[name] then return true end
	if C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed
		and C_Spell and C_Spell.GetSpellIDForSpellIdentifier then
		local okId, id = pcall(C_Spell.GetSpellIDForSpellIdentifier, name)
		if okId and type(id) == "number" and not ns.IsSecret(id) then
			local okOv, ov = pcall(C_SpellActivationOverlay.IsSpellOverlayed, id)
			if okOv and ns.IsReadable(ov) and ov then return true end
		end
	end
	return false
end

function CombatTracker:GetActiveNameplateUnits()
	local units = {}
	if self.activeNameplates then
		for unit in pairs(self.activeNameplates) do
			units[unit] = true
		end
	end
	if C_NamePlate and C_NamePlate.GetNamePlates then
		local ok, plates = pcall(C_NamePlate.GetNamePlates)
		if ok and type(plates) == "table" then
			for _, plate in ipairs(plates) do
				if type(plate) == "table" and not IsFrameForbidden(plate) then
					-- Mainline 12.x / Forever uses plate.unitToken (NamePlateBaseMixin);
					-- keep namePlateUnitToken & UnitFrame.unit as fallbacks.
					local unit = ReadFieldSafe(plate, "unitToken")
						or ReadFieldSafe(plate, "namePlateUnitToken")
					if not unit then
						local uf = ReadFieldSafe(plate, "UnitFrame")
						if type(uf) == "table" then
							unit = ReadFieldSafe(uf, "unit")
						end
					end
					if type(unit) == "string" and not ns.IsSecret(unit) then
						units[unit] = true
					end
				end
			end
		end
	end
	return units
end

function CombatTracker:GetMeleeEnemyCount()
	local now = GetTime()
	if self.meleeEnemyCount ~= nil and self.meleeEnemyCountAt and (now - self.meleeEnemyCountAt) < 0.2 then
		return self.meleeEnemyCount
	end

	local units = self:GetActiveNameplateUnits()

	local count = 0
	for unit in pairs(units) do
		local okH, hostile = pcall(UnitCanAttack, "player", unit)
		local okD, dead = pcall(UnitIsDead, unit)
		local okF, fighting = pcall(UnitAffectingCombat, unit)
		hostile = okH and not ns.IsSecret(hostile) and hostile
		dead = okD and not ns.IsSecret(dead) and dead
		fighting = (not okF) or ns.IsSecret(fighting) or fighting
		if hostile and not dead and fighting then
			local inMelee = false
			if C_Spell and C_Spell.IsSpellInRange then
				local okR, r = pcall(C_Spell.IsSpellInRange, ns.SPELLS.HOLY_STRIKE, unit)
				if okR and ns.IsReadable(r) then
					inMelee = r and true or false
				end
			end
			if not inMelee and CheckInteractDistance then
				-- Index 3 (~10 yd) closely matches Consecration's 8 yd radius when
				-- IsSpellInRange returns nil/secret for a nameplate unit.
				local okC, close = pcall(CheckInteractDistance, unit, 3)
				if okC and ns.IsReadable(close) and close then
					inMelee = true
				end
			end
			if inMelee then
				count = count + 1
			end
		end
	end

	self.meleeEnemyCount = count
	self.meleeEnemyCountAt = now
	return count
end

function CombatTracker:IsTargetCastingInterruptible()
	if not UnitExists("target") or not UnitCanAttack("player", "target") then
		return false
	end
	if UnitCastingInfo then
		local ok, castName, _, _, _, _, _, _, notInterruptible = pcall(UnitCastingInfo, "target")
		if ok and castName ~= nil then
			-- A secret flag cannot be proven interruptible: stay silent rather
			-- than flash a false INTERRUPT on an uninterruptible boss cast.
			if not ns.IsReadable(notInterruptible) or notInterruptible == true then
				return false
			end
			return true
		end
	end
	if UnitChannelInfo then
		local ok, chanName, _, _, _, _, _, notInterruptible = pcall(UnitChannelInfo, "target")
		if ok and chanName ~= nil then
			if not ns.IsReadable(notInterruptible) or notInterruptible == true then
				return false
			end
			return true
		end
	end
	if not UnitCastingInfo and not UnitChannelInfo then
		return self.targetCasting == true
	end
	return false
end

function CombatTracker:HasJudgedCrusader()
	return self.judgedCrusader == true
end

-- UnitCreatureType("target") is guarded by SecretWhenUnitIdentityRestricted on
-- Forever 16001 (secret on non-player targets in restricted/dungeon combat).
-- Read it live when readable, preserve any pre-combat target observation, and
-- allow manual Exorcism/Holy Wrath casts to confirm an Undead/Demon pull safely.
function CombatTracker:IsTargetUndeadOrDemon()
	if not UnitExists or SafeBool(UnitExists, "target") ~= true then return false end
	if UnitCanAttack and SafeBool(UnitCanAttack, "player", "target") ~= true then return false end

	if UnitCreatureType then
		local ok, ct, ctID = pcall(UnitCreatureType, "target")
		if ok then
			local eligible = ns.IsUndeadOrDemonCreatureType(ct, ctID)
			if eligible ~= nil then
				self.targetExorcismEligible = eligible
				if eligible and InCombatLockdown() then
					self.pullSawUndeadOrDemon = true
				end
				return eligible
			end
		end
	end

	if self.targetExorcismRejected then return false end
	if self.targetExorcismEligible ~= nil then
		return self.targetExorcismEligible == true
	end
	if InCombatLockdown() and self.pullSawUndeadOrDemon == true then
		return true
	end
	return false
end

function CombatTracker:IsNotFacing()
	if ns.db and ns.db.facingAlert == false then return false end
	return self.notFacingUntil ~= nil and GetTime() < self.notFacingUntil
end

function CombatTracker:IsOutOfRange(currentInRange, inCombat)
	if ns.db and ns.db.rangeAlert == false then return false, nil end
	local hasHostile = SafeBool(UnitExists, "target") == true
		and SafeBool(UnitCanAttack, "player", "target") == true
		and SafeBool(UnitIsDead, "target") ~= true
	if not hasHostile then return false, nil end

	if currentInRange == false then
		return true, "spell"
	end
	if self.outOfRangeUntil ~= nil and GetTime() < self.outOfRangeUntil then
		return true, "spell"
	end
	if inCombat and not self:IsInSwingRange() then
		return true, "melee"
	end
	return false, nil
end

function CombatTracker:IsPvpTarget()
	if not UnitExists or not UnitExists("target") then return false end
	if not UnitCanAttack or not UnitCanAttack("player", "target") then return false end
	if not UnitIsPlayer then return false end
	local ok, isPlayer = pcall(UnitIsPlayer, "target")
	return ok and ns.IsReadable(isPlayer) and isPlayer == true or false
end

function CombatTracker:IsInBattleground()
	if not IsInInstance then return false end
	local ok, _, instanceType = pcall(IsInInstance)
	if not ok or not ns.IsReadable(instanceType) then return false end
	return instanceType == "pvp" or instanceType == "arena"
end

function CombatTracker:HasActiveCC()
	if C_LossOfControl and C_LossOfControl.GetActiveLossOfControlDataCount then
		local ok, count = pcall(C_LossOfControl.GetActiveLossOfControlDataCount)
		if ok and ns.IsReadable(count) and type(count) == "number" and count > 0 then
			return true
		end
	end
	return false
end

function CombatTracker:IsPlayerSlowedOrRooted()
	if C_LossOfControl and C_LossOfControl.GetActiveLossOfControlDataCount and C_LossOfControl.GetActiveLossOfControlData then
		local okC, count = pcall(C_LossOfControl.GetActiveLossOfControlDataCount)
		if okC and ns.IsReadable(count) and type(count) == "number" and count > 0 then
			for i = 1, count do
				local okD, data = pcall(C_LossOfControl.GetActiveLossOfControlData, i)
				if okD and type(data) == "table" and not ns.IsSecret(data) and ns.IsReadable(data.locType) then
					if data.locType == "ROOT" or data.locType == "SNARE" then
						return true
					end
				end
			end
		end
	end
	if GetUnitSpeed then
		local okS, speed = pcall(GetUnitSpeed, "player")
		if okS and ns.IsReadable(speed) and type(speed) == "number" and speed > 0 and speed < 6.5 then
			return true
		end
	end
	return false
end

function CombatTracker:DebugLine()
	local sealLeft = self:GetSealRemaining()
	return string.format("trk seal=%s left=%s echoes=%d swings=%d missed=%d aura=%s cdm=%s",
		tostring(self:GetActiveSeal()),
		sealLeft and string.format("%.1f", sealLeft) or "?",
		self:GetEchoes(),
		self.swingsTotal or 0,
		self.swingsMissed or 0,
		tostring(self.auraReadable),
		tostring(self.cdmReport))
end
