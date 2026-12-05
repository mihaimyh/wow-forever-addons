local addonName, ns = ...

local PriorityQueue = ns:NewModule("PriorityQueue")

-- Evaluates the highest-priority action and NEXT preview for RoguePulse (16001).
-- Always resolves spells by localized NAME so all ranks work across levels.
-- Combines Forever Subtlety bleed/Death Mark mechanics with Classic Hemo/SnD
-- fallback, Auto-AoE Blade Flurry, Boss Burst, and safe OOC reminders.

local IsKnown = ns.IsSpellKnownByName
local SafeBool = ns.SafeBool

local GCD = 1.0

local BASE_COOLDOWN = {
	["Shank"]                 = 10,
	["Ghostly Strike"]        = 20,
	["Death Mark"]            = 10,
	["Kick"]                  = 10,
	["Gouge"]                 = 10,
	["Kidney Shot"]           = 20,
	["Blind"]                 = 180,
	["Stealth"]               = 10,
	["Vanish"]                = 180,
	["Evasion"]               = 180,
	["Sprint"]                = 180,
	["Feint"]                 = 10,
	["Cold Blood"]            = 180,
	["Preparation"]           = 600,
	["Premeditation"]         = 20,
	["Blade Flurry"]          = 120,
	["Adrenaline Rush"]       = 300,
	["Blood Fury"]            = 120,
	["Berserking"]            = 180,
	["Will of the Forsaken"]  = 120,
	["Escape Artist"]         = 105,
	["Every Man for Himself"] = 120,
}

local OFF_GCD = {
	["Kick"]                  = true,
	["Stealth"]               = true,
	["Vanish"]                = true,
	["Evasion"]               = true,
	["Sprint"]                = true,
	["Feint"]                 = true,
	["Cold Blood"]            = true,
	["Preparation"]           = true,
	["Premeditation"]         = true,
	["Blade Flurry"]          = true,
	["Adrenaline Rush"]       = true,
	["Blood Fury"]            = true,
	["Berserking"]            = true,
	["Will of the Forsaken"]  = true,
	["Escape Artist"]         = true,
	["Every Man for Himself"] = true,
}

local function IsUsable(name)
	if not name or not C_Spell or not C_Spell.IsSpellUsable then return false end
	local ok, usable = pcall(C_Spell.IsSpellUsable, name)
	if not ok or usable == nil or ns.IsSecret(usable) then return false end
	return usable == true
end

local function IsNoEnergy(name)
	if not name or not C_Spell or not C_Spell.IsSpellUsable then return false end
	local ok, _, insufficient = pcall(C_Spell.IsSpellUsable, name)
	if not ok or insufficient == nil or ns.IsSecret(insufficient) then return false end
	return insufficient == true
end

local function InRange(name)
	if not name then return true end
	if C_Spell and C_Spell.IsSpellInRange then
		local ok, r = pcall(C_Spell.IsSpellInRange, name, "target")
		if ok and r ~= nil then
			if ns.IsSecret(r) then return true end
			return r == true
		end
	end
	if C_SwingTimer and C_SwingTimer.IsTargetWithinSwingRange then
		local st = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0
		local okS, inSwing = pcall(C_SwingTimer.IsTargetWithinSwingRange, st)
		if okS and ns.IsReadable(inSwing) then
			return inSwing == true
		end
	end
	return true
end

local function IsTargetCastingInterruptible()
	if UnitCastingInfo then
		local ok, name, _, _, _, _, _, _, notInt = pcall(UnitCastingInfo, "target")
		if ok and ns.IsReadable(name) and type(name) == "string" and name ~= "" then
			return not (ns.IsReadable(notInt) and notInt == true)
		end
	end
	if UnitChannelInfo then
		local ok, name, _, _, _, _, _, notInt = pcall(UnitChannelInfo, "target")
		if ok and ns.IsReadable(name) and type(name) == "string" and name ~= "" then
			return not (ns.IsReadable(notInt) and notInt == true)
		end
	end
	return false
end

local function GetReadyTrinket()
	if not GetInventoryItemID or not GetInventoryItemCooldown or not C_Item then return nil end
	for _, slot in ipairs({ 13, 14 }) do
		local okI, itemID = pcall(GetInventoryItemID, "player", slot)
		if okI and ns.IsReadable(itemID) and itemID then
			local okU, usable = pcall(C_Item.IsUsableItem, itemID)
			local okS, spName = pcall(C_Item.GetItemSpell, itemID)
			if okU and okS and ns.IsReadable(usable) and usable == true and ns.IsReadable(spName) and spName then
				local okC, start, dur, enable = pcall(GetInventoryItemCooldown, "player", slot)
				if okC and ns.IsReadable(start) and ns.IsReadable(dur) and (enable == 1 or enable == nil) and ((start == 0) or (dur == 0)) then
					return spName, slot
				end
			end
		end
	end
	return nil
end

function PriorityQueue:OnInitialize()
	self.current = nil
	self.nextSpell = nil
	self.status = nil
	self.currentInRange = true
	self.currentOutOfEnergy = false
	self.currentIsProc = false
	self.currentClickKind = nil
	self.currentClickUnit = nil
	self.currentClickLabel = nil
	self.currentClickSpell = nil
	self.currentClickSlot = nil
	self.cdUntil = {}
	self.lastCastAt = {}
	self.procced = {}
	self.glowResetAt = {}
	self.gcdUntil = 0
	self.meleeEnemyCount = 0
	self.learned = (ns.db and ns.db.learnedCooldowns) or {}
end

function PriorityQueue:OnLogin()
	self.learned = (ns.db and ns.db.learnedCooldowns) or {}

	local tracker = ns:GetModule("CombatTracker")
	if tracker and tracker.OnGlowShow then
		tracker:OnGlowShow(function(name)
			local now = GetTime()
			local last = self.lastCastAt[name]
			if last and (now - last) <= 0.25 then
				return
			end
			self.cdUntil[name] = nil
			self.lastCastAt[name] = nil
			self.glowResetAt[name] = now
			self.procced[name] = now + 8.0
		end)
	end

	ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
		if unit ~= "player" then return end
		local name = ns.GetSpellNameByID(spellID)
		if not name or not ns.IsPlayerSpellCast(spellID, name) then return end

		local now = GetTime()
		self.procced[name] = nil

		if not OFF_GCD[name] then
			self.gcdUntil = now + GCD
		end

		if name == ns.SPELLS.PREPARATION then
			for _, resetSpell in ipairs({
				ns.SPELLS.VANISH,
				ns.SPELLS.EVASION,
				ns.SPELLS.SPRINT,
				ns.SPELLS.COLD_BLOOD,
				ns.SPELLS.PREMEDITATION,
			}) do
				self.cdUntil[resetSpell] = nil
			end
		end

		local base = BASE_COOLDOWN[name]
		if base then
			local prev = self.lastCastAt[name]
			local wasGlowReset = self.glowResetAt[name] and (now - self.glowResetAt[name]) <= 2.0
			self.glowResetAt[name] = nil
			if prev and not wasGlowReset then
				local elapsed = now - prev
				if elapsed >= 2.0 and elapsed < base then
					self.learned[name] = elapsed
					if ns.db and ns.db.learnedCooldowns then
						ns.db.learnedCooldowns[name] = elapsed
					end
				end
			end
			local dur = self.learned[name] or base
			self.cdUntil[name] = now + dur
			self.lastCastAt[name] = now
		end
	end)
end

function PriorityQueue:GetCooldownDuration(spell)
	return (self.learned and self.learned[spell]) or BASE_COOLDOWN[spell] or 0
end

function PriorityQueue:GetRemaining(spell)
	if not spell then return 0 end
	local now = GetTime()
	if not InCombatLockdown() and C_Spell and C_Spell.GetSpellCooldown then
		local ok, cd = pcall(C_Spell.GetSpellCooldown, spell)
		if ok and type(cd) == "table" and not ns.IsSecret(cd) then
			local start, dur = cd.startTime, cd.duration
			if ns.IsReadable(start) and ns.IsReadable(dur) and type(start) == "number" and type(dur) == "number" then
				if dur > 1.5 and start > 0 then
					local rem = (start + dur) - now
					if rem > 0 then return rem end
				end
			end
		end
	end
	local untilAt = self.cdUntil[spell]
	if untilAt then
		local rem = untilAt - now
		if rem > 0 then return rem end
	end
	return 0
end

function PriorityQueue:GetGcdRemaining()
	local rem = (self.gcdUntil or 0) - GetTime()
	return rem > 0 and rem or 0
end

function PriorityQueue:IsReady(spell)
	if not spell or not IsKnown(spell) then return false end
	return self:GetRemaining(spell) <= 0.1
end

function PriorityQueue:GetMeleeEnemyCount()
	if not C_NamePlate or not C_NamePlate.GetNamePlates then
		self.meleeEnemyCount = 0
		return 0
	end
	local count = 0
	local okP, plates = pcall(C_NamePlate.GetNamePlates)
	if not okP or type(plates) ~= "table" then
		self.meleeEnemyCount = 0
		return 0
	end
	local swingSt = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0
	for _, plate in ipairs(plates) do
		local unit = plate and plate.namePlateUnitToken
		if unit and SafeBool(UnitCanAttack, "player", unit) == true and SafeBool(UnitIsDead, unit) ~= true then
			local active = SafeBool(UnitAffectingCombat, unit) == true or SafeBool(UnitIsUnit, unit, "target") == true
			if active then
				local inMelee = false
				if C_Spell and C_Spell.IsSpellInRange then
					local okR, r = pcall(C_Spell.IsSpellInRange, ns.SPELLS.HEMORRHAGE, unit)
					if okR and ns.IsReadable(r) and r == true then
						inMelee = true
					else
						local okS, r2 = pcall(C_Spell.IsSpellInRange, ns.SPELLS.SINISTER_STRIKE, unit)
						if okS and ns.IsReadable(r2) and r2 == true then
							inMelee = true
						end
					end
				end
				if not inMelee and SafeBool(UnitIsUnit, unit, "target") == true and C_SwingTimer and C_SwingTimer.IsTargetWithinSwingRange then
					local okSw, rSw = pcall(C_SwingTimer.IsTargetWithinSwingRange, swingSt)
					if okSw and ns.IsReadable(rSw) and rSw == true then
						inMelee = true
					end
				end
				if inMelee then
					count = count + 1
				end
			end
		end
	end
	self.meleeEnemyCount = count
	return count
end

function PriorityQueue:IsBossTarget()
	if not UnitClassification then return false end
	local ok, cls = pcall(UnitClassification, "target")
	if not ok or not ns.IsReadable(cls) then return false end
	return cls == "worldboss" or cls == "elite" or cls == "rareelite"
end

function PriorityQueue:PrimaryBuilder()
	if IsKnown(ns.SPELLS.HEMORRHAGE) then
		return ns.SPELLS.HEMORRHAGE
	end
	if IsKnown(ns.SPELLS.SINISTER_STRIKE) then
		return ns.SPELLS.SINISTER_STRIKE
	end
	return nil
end

function PriorityQueue:GetStealthOpener(tracker, isBoss, bleedImmune)
	if IsKnown(ns.SPELLS.PREMEDITATION) and self:IsReady(ns.SPELLS.PREMEDITATION) then
		local follow = self:SelectStealthDamageOpener(tracker, isBoss, bleedImmune)
		return ns.SPELLS.PREMEDITATION, follow, "PREMED"
	end
	local spell = self:SelectStealthDamageOpener(tracker, isBoss, bleedImmune)
	return spell, self:PrimaryBuilder(), "OPENER"
end

function PriorityQueue:SelectStealthDamageOpener(tracker, isBoss, bleedImmune)
	local dagger = tracker and tracker:IsMainHandDagger()
	if isBoss then
		if dagger and IsKnown(ns.SPELLS.AMBUSH) and self:IsReady(ns.SPELLS.AMBUSH) then
			return ns.SPELLS.AMBUSH
		end
		if not bleedImmune and IsKnown(ns.SPELLS.GARROTE) and self:IsReady(ns.SPELLS.GARROTE) then
			return ns.SPELLS.GARROTE
		end
		if IsKnown(ns.SPELLS.AMBUSH) and self:IsReady(ns.SPELLS.AMBUSH) then
			return ns.SPELLS.AMBUSH
		end
		if IsKnown(ns.SPELLS.CHEAP_SHOT) and self:IsReady(ns.SPELLS.CHEAP_SHOT) then
			return ns.SPELLS.CHEAP_SHOT
		end
	else
		if dagger and IsKnown(ns.SPELLS.AMBUSH) and self:IsReady(ns.SPELLS.AMBUSH) then
			return ns.SPELLS.AMBUSH
		end
		if IsKnown(ns.SPELLS.CHEAP_SHOT) and self:IsReady(ns.SPELLS.CHEAP_SHOT) then
			return ns.SPELLS.CHEAP_SHOT
		end
		if IsKnown(ns.SPELLS.AMBUSH) and self:IsReady(ns.SPELLS.AMBUSH) then
			return ns.SPELLS.AMBUSH
		end
		if not bleedImmune and IsKnown(ns.SPELLS.GARROTE) and self:IsReady(ns.SPELLS.GARROTE) then
			return ns.SPELLS.GARROTE
		end
	end
	return self:PrimaryBuilder()
end

function PriorityQueue:FinishResult(spell, nextSpell, status, procFlag)
	self.current = spell
	self.nextSpell = nextSpell
	if not status and spell then
		local pvp = ns:GetModule("PvPEngine")
		if pvp and pvp.offTargetAlert then
			status = pvp.offTargetAlert
		end
	end
	self.status = status
	self.currentIsProc = procFlag == true
	if spell and self.currentClickKind == nil then
		self.currentInRange = InRange(spell)
		self.currentOutOfEnergy = IsNoEnergy(spell)
	else
		self.currentInRange = true
		self.currentOutOfEnergy = false
	end
	return spell, nextSpell, status
end

function PriorityQueue:Evaluate()
	local tracker = ns:GetModule("CombatTracker")
	local pvp = ns:GetModule("PvPEngine")
	local now = GetTime()

	self.currentClickKind = nil
	self.currentClickUnit = nil
	self.currentClickLabel = nil
	self.currentClickSpell = nil
	self.currentClickSlot = nil
	self.currentIsProc = false

	-- 1. PvP Defensive / CC Breaker / Off-target interrupt radar (BG/Arena/PvP)
	if pvp and pvp.EvaluatePreTarget then
		local pSpell, pNext, pStatus = pvp:EvaluatePreTarget(self, tracker)
		if pSpell then
			return self:FinishResult(pSpell, pNext, pStatus)
		end
	end

	local hasHostileTarget = SafeBool(UnitExists, "target") == true
		and SafeBool(UnitCanAttack, "player", "target") == true
		and SafeBool(UnitIsDead, "target") ~= true

	local isPvpTarget = hasHostileTarget and pvp and pvp.IsPvpTarget and pvp:IsPvpTarget()

	-- 2. Interrupts on active hostile target
	if hasHostileTarget and (ns.db == nil or ns.db.suggestInterrupt ~= false) then
		if IsTargetCastingInterruptible() then
			if isPvpTarget and pvp and pvp.GetInterruptSpell then
				local iSpell, iStatus = pvp:GetInterruptSpell(self, tracker)
				if iSpell then
					return self:FinishResult(iSpell, self:PrimaryBuilder(), iStatus or "INTERRUPT!")
				end
			elseif self:IsReady(ns.SPELLS.KICK) and InRange(ns.SPELLS.KICK) then
				return self:FinishResult(ns.SPELLS.KICK, self:PrimaryBuilder(), "INTERRUPT!")
			end
		end
	end

	-- 3. PvP full tactical rules (strictly isolated to player targets)
	if isPvpTarget and pvp and pvp.EvaluateTarget then
		local pvpSpell, pvpNext, pvpStatus = pvp:EvaluateTarget(self, tracker)
		if pvpSpell then
			return self:FinishResult(pvpSpell, pvpNext, pvpStatus)
		end
	end

	-- 4. Stealth opener (PvE / pre-pull)
	if hasHostileTarget and tracker and tracker:IsStealthed() then
		local isBoss = self:IsBossTarget()
		local bleedImmune = tracker:IsTargetBleedImmune()
		local sp, nxt, st = self:GetStealthOpener(tracker, isBoss, bleedImmune)
		if sp then
			return self:FinishResult(sp, nxt, st)
		end
	end

	-- 5. Out-of-combat utility reminders (Poisons MH/OH -> Stealth)
	if not InCombatLockdown() and tracker and not tracker:IsStealthed() then
		local poisonItem, slot, label = tracker:GetMissingPoison()
		if poisonItem and slot then
			self.currentClickKind = "poison"
			self.currentClickUnit = "player"
			self.currentClickSpell = poisonItem
			self.currentClickSlot = slot
			self.currentClickLabel = label
			return self:FinishResult(poisonItem, nil, label .. ": " .. poisonItem)
		end
		local stealthSpell = tracker:GetMissingStealth()
		if stealthSpell then
			self.currentClickKind = "stealth"
			self.currentClickUnit = "player"
			self.currentClickSpell = stealthSpell
			self.currentClickLabel = "Stealth"
			return self:FinishResult(stealthSpell, nil, "STEALTH")
		end
	end

	-- Clear expired procs
	for k, exp in pairs(self.procced) do
		if exp <= now then self.procced[k] = nil end
	end

	if not hasHostileTarget and not InCombatLockdown() then
		return self:FinishResult(nil, nil, nil)
	end

	-- 6. Threat reduction in dungeon/raid
	if tracker then
		local feint = tracker:GetThreatWarning()
		if feint and self:IsReady(feint) then
			return self:FinishResult(feint, self:PrimaryBuilder(), "THREAT! Feint")
		end
	end

	-- 7. Facing alert annotation
	local facingWarn = (tracker and tracker:IsNotFacing()) and "FACE TARGET!" or nil

	-- 8. Active glow procs (non-echo resets)
	for _, procCandidate in ipairs({ ns.SPELLS.SHANK, ns.SPELLS.HEMORRHAGE, ns.SPELLS.EVISCERATE, ns.SPELLS.DEATH_MARK }) do
		if self.procced[procCandidate] and self:IsReady(procCandidate) and InRange(procCandidate) then
			return self:FinishResult(procCandidate, self:PrimaryBuilder(), facingWarn or "PROC!", true)
		end
	end

	-- 9. Auto-AoE / Manual Blade Flurry
	local meleeCount = self:GetMeleeEnemyCount()
	local threshold = (ns.db and ns.db.autoAoeThreshold) or 2
	local wantAoe = (ns.db and ns.db.aoe)
		or ((not ns.db or ns.db.autoAoe ~= false) and meleeCount >= threshold)
	if wantAoe and self:IsReady(ns.SPELLS.BLADE_FLURRY) then
		return self:FinishResult(ns.SPELLS.BLADE_FLURRY, self:PrimaryBuilder(), facingWarn or ("AoE x" .. math.max(meleeCount, 2)))
	end

	local cp = tracker and tracker:GetComboPoints() or 0
	local energy = tracker and tracker:GetEnergy()
	local isBoss = self:IsBossTarget()
	local bleedImmune = tracker and tracker:IsTargetBleedImmune() or false
	local builder = self:PrimaryBuilder()

	local hemoRem = tracker and tracker:GetHemoRemaining() or 0
	local sndRem = tracker and tracker:GetSliceAndDiceRemaining() or 0
	local rupRem = tracker and tracker:GetRuptureRemaining() or 0
	local dmActive = tracker and tracker:IsDeathMarkActive() or false

	-- 10. Boss Burst (Cold Blood / Adrenaline Rush / Racials / On-Use Trinket)
	if isBoss and (not ns.db or ns.db.suggestBurst ~= false) then
		local burstReady = dmActive or not IsKnown(ns.SPELLS.DEATH_MARK)
		if burstReady then
			if self:IsReady(ns.SPELLS.COLD_BLOOD) and (dmActive or cp >= 4) then
				return self:FinishResult(ns.SPELLS.COLD_BLOOD, builder, facingWarn or "BURST!")
			end
			if self:IsReady(ns.SPELLS.ADRENALINE_RUSH) then
				return self:FinishResult(ns.SPELLS.ADRENALINE_RUSH, builder, facingWarn or "BURST!")
			end
			for _, racial in ipairs({ ns.SPELLS.BLOOD_FURY, ns.SPELLS.BERSERKING }) do
				if self:IsReady(racial) then
					return self:FinishResult(racial, builder, facingWarn or "BURST!")
				end
			end
			local trinketName = GetReadyTrinket()
			if trinketName then
				return self:FinishResult(trinketName, builder, facingWarn or "TRINKET!")
			end
		end
	end

	-- 11. Subtlety / Hemo Forever Priority Loop
	local spenderThreshold = isBoss and 5 or 4
	local atSpendCap = (cp >= spenderThreshold)

	-- Maintain Hemorrhage bleed-amp debuff on target when not capped on Combo Points
	if not atSpendCap and IsKnown(ns.SPELLS.HEMORRHAGE) and hemoRem < 2.0 then
		return self:FinishResult(ns.SPELLS.HEMORRHAGE, self:IsReady(ns.SPELLS.SHANK) and ns.SPELLS.SHANK or ns.SPELLS.SLICE_AND_DICE, facingWarn)
	end

	-- Maintain Slice and Dice at 2+ CP (or 1+ CP if SnD missing and Boss setup wants haste)
	if IsKnown(ns.SPELLS.SLICE_AND_DICE) and sndRem < 2.5 and cp >= 2 then
		return self:FinishResult(ns.SPELLS.SLICE_AND_DICE, self:IsReady(ns.SPELLS.SHANK) and ns.SPELLS.SHANK or builder, facingWarn or "MAINTAIN SnD")
	end

	-- Shank on CD (low energy, feeds Boot Knife +2 CP & refunds energy)
	if IsKnown(ns.SPELLS.SHANK) and self:IsReady(ns.SPELLS.SHANK) and cp <= 4 then
		return self:FinishResult(ns.SPELLS.SHANK, builder, facingWarn)
	end

	-- Boss Forever Bleed & Death Mark finishers
	if isBoss and not bleedImmune and IsKnown(ns.SPELLS.RUPTURE) and cp >= 4 and rupRem < 2.0 then
		return self:FinishResult(ns.SPELLS.RUPTURE, builder, facingWarn or "BLEED")
	end

	if isBoss and IsKnown(ns.SPELLS.DEATH_MARK) and self:IsReady(ns.SPELLS.DEATH_MARK) and cp >= 5 then
		local pooled = (energy == nil) or (energy >= 60)
		if pooled then
			return self:FinishResult(ns.SPELLS.DEATH_MARK, IsKnown(ns.SPELLS.SHANK) and ns.SPELLS.SHANK or builder, facingWarn or "DEATH MARK!")
		end
	end

	-- Optional Expose Armor maintenance on Boss
	if isBoss and ns.db and ns.db.exposeArmor and IsKnown(ns.SPELLS.EXPOSE_ARMOR) and cp >= 5 and (tracker:GetExposeArmorRemaining() < 3.0) then
		return self:FinishResult(ns.SPELLS.EXPOSE_ARMOR, builder, facingWarn or "EXPOSE")
	end

	-- Ghostly Strike on CD (if not sitting on 5 CP waiting to spend)
	if IsKnown(ns.SPELLS.GHOSTLY_STRIKE) and self:IsReady(ns.SPELLS.GHOSTLY_STRIKE) and cp < 5 then
		return self:FinishResult(ns.SPELLS.GHOSTLY_STRIKE, builder, facingWarn)
	end

	-- Eviscerate spender at high CP (or 4+ CP on normal mobs)
	if IsKnown(ns.SPELLS.EVISCERATE) and cp >= spenderThreshold then
		return self:FinishResult(ns.SPELLS.EVISCERATE, builder, facingWarn)
	end

	-- Fallback builder (Hemorrhage -> Sinister Strike)
	if builder then
		local nxt = (cp >= spenderThreshold - 1) and ns.SPELLS.EVISCERATE or builder
		return self:FinishResult(builder, nxt, facingWarn)
	end

	return self:FinishResult(nil, nil, facingWarn)
end

function PriorityQueue:DebugState()
	return string.format("cur=%s next=%s status=%s gcd=%.1fs melee=%d oor=%s ooe=%s",
		tostring(self.current),
		tostring(self.nextSpell),
		tostring(self.status),
		self:GetGcdRemaining(),
		self.meleeEnemyCount or 0,
		tostring(self.currentInRange == false),
		tostring(self.currentOutOfEnergy))
end
