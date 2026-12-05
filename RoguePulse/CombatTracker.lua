local addonName, ns = ...

local CombatTracker = ns:NewModule("CombatTracker")

-- Tracks Rogue combat state on WoW: Forever (Interface 16001):
--   * Combo Points (native GetComboPoints when readable; cast-tracked fallback when secret)
--   * Buff & Debuff timers (Slice and Dice, Hemorrhage, Rupture, Garrote, Death Mark, Expose Armor)
--   * Facing errors (UI_ERROR_MESSAGE)
--   * Pre-combat target creature type cache (bleed immunity for Elemental/Mechanical)
--   * Out-of-combat Weapon Poisons (slot 16/17), Stealth reminder, and group Feint threat warning
--   * Proc filtering (ns.IsPlayerSpellCast) & SPELL_ACTIVATION_OVERLAY_GLOW_SHOW relay

local SafeBool = ns.SafeBool
local IsKnown = ns.IsSpellKnownByName

local FACING_TIMEOUT = 2.5
local HEMO_DURATION = 15.0
local GARROTE_DURATION = 18.0
local DEATH_MARK_DURATION = 6.0
local EXPOSE_DURATION = 30.0
local POISON_MIN_EXP_MS = 300 * 1000 -- 5 minutes
local POISON_MIN_CHARGES = 10

local BLEED_IMMUNE_TYPES = {
	Elemental = true,
	Mechanical = true,
}

local BUILDER_CP = {
	[ns.SPELLS.HEMORRHAGE]      = 1,
	[ns.SPELLS.SINISTER_STRIKE] = 1,
	[ns.SPELLS.BACKSTAB]        = 1,
	[ns.SPELLS.AMBUSH]          = 1,
	[ns.SPELLS.GARROTE]         = 1,
	[ns.SPELLS.GHOSTLY_STRIKE]  = 1,
	[ns.SPELLS.CHEAP_SHOT]      = 2,
	[ns.SPELLS.GOUGE]           = 1,
}

local FINISHER_SPELLS = {
	[ns.SPELLS.SLICE_AND_DICE] = true,
	[ns.SPELLS.RUPTURE]        = true,
	[ns.SPELLS.EVISCERATE]     = true,
	[ns.SPELLS.DEATH_MARK]     = true,
	[ns.SPELLS.EXPOSE_ARMOR]   = true,
	[ns.SPELLS.KIDNEY_SHOT]    = true,
	[ns.SPELLS.DEADLY_THROW]   = true,
}

local POISON_RANKS = { "VII", "VI", "V", "IV", "III", "II" }

local function SafeRemain(untilAt, now)
	if not untilAt then return 0 end
	local rem = untilAt - (now or GetTime())
	return rem > 0 and rem or 0
end

local function GetTargetIdentityKey()
	local guid = ns.SafeUnitGUID("target")
	if guid then return guid end
	local nm = ns.SafeUnitName("target")
	if nm then return nm end
	return "default"
end

function CombatTracker:OnInitialize()
	self.comboPoints = 0
	self.cpTargetGuid = nil
	self.debuffTargetKey = nil
	self.sndUntil = 0
	self.hemoUntil = 0
	self.ruptureUntil = 0
	self.garroteUntil = 0
	self.deathMarkUntil = 0
	self.exposeUntil = 0
	self.facingErrUntil = nil
	self.lastSwingAt = nil
	self.targetCreatureTypes = {}
	self.glowListeners = {}
	self.aurasSecret = false
end

function CombatTracker:OnLogin()
	self:CacheTargetCreatureType()
	self:SyncOutOfCombatAuras()

	ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
		if unit ~= "player" then return end
		self:OnPlayerSpellCast(spellID)
	end)

	ns:On("PLAYER_SWING", function(_, _, swingType)
		if swingType == nil or swingType == (Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0) then
			self.lastSwingAt = GetTime()
			self.facingErrUntil = nil
		end
	end)

	ns:On("UNIT_POWER_UPDATE", function(_, unit)
		if unit == "player" or unit == "target" then
			self:ReadLiveComboPoints()
		end
	end)

	ns:On("PLAYER_TARGET_CHANGED", function()
		self.facingErrUntil = nil
		self:CacheTargetCreatureType()
		local key = SafeBool(UnitExists, "target") == true and GetTargetIdentityKey() or nil
		if key ~= self.debuffTargetKey then
			self.debuffTargetKey = key
			self.hemoUntil = 0
			self.ruptureUntil = 0
			self.garroteUntil = 0
			self.deathMarkUntil = 0
			self.exposeUntil = 0
		end
		if not InCombatLockdown() then
			self:SyncOutOfCombatAuras()
		end
	end)

	ns:On("PLAYER_REGEN_ENABLED", function()
		self.facingErrUntil = nil
		self.aurasSecret = ns.AreAurasSecret and ns.AreAurasSecret() or false
		self:SyncOutOfCombatAuras()
	end)

	ns:On("PLAYER_REGEN_DISABLED", function()
		self.aurasSecret = ns.AreAurasSecret and ns.AreAurasSecret() or false
	end)

	ns:On("UNIT_AURA", function(_, unit)
		if unit == "player" or unit == "target" then
			self:SyncOutOfCombatAuras()
		end
	end)

	ns:On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(_, spellID)
		local name = ns.GetSpellNameByID(spellID)
		if not name then return end
		for _, fn in ipairs(self.glowListeners) do
			pcall(fn, name, spellID)
		end
	end)

	ns:On("UI_ERROR_MESSAGE", function(_, _, message)
		if type(message) ~= "string" or ns.IsSecret(message) then return end
		if ns.db and ns.db.facingAlert ~= false then
			local lower = message:lower()
			local isFacing = (ERR_ATTACK_FACING and message == ERR_ATTACK_FACING)
				or (SPELL_FAILED_UNIT_NOT_INFRONT and message == SPELL_FAILED_UNIT_NOT_INFRONT)
				or lower:find("facing", 1, true) ~= nil
				or lower:find("in front of you", 1, true) ~= nil
			if isFacing then
				self.facingErrUntil = GetTime() + FACING_TIMEOUT
			end
		end
	end)
end

function CombatTracker:OnGlowShow(fn)
	if type(fn) == "function" then
		self.glowListeners[#self.glowListeners + 1] = fn
	end
end

function CombatTracker:ReadLiveComboPoints()
	local raw
	if GetComboPoints then
		local ok, v = pcall(GetComboPoints, "player", "target")
		if ok and ns.IsReadable(v) and type(v) == "number" then
			raw = v
		elseif ok and ns.IsSecret(v) then
			return nil
		end
	elseif UnitPower then
		local pt = Enum and Enum.PowerType and Enum.PowerType.ComboPoints or 4
		local ok, v = pcall(UnitPower, "player", pt)
		if ok and ns.IsReadable(v) and type(v) == "number" then
			raw = v
		end
	end
	if raw ~= nil then
		self.comboPoints = math.max(0, math.min(5, raw))
		return self.comboPoints
	end
	return nil
end

function CombatTracker:GetComboPoints()
	local live = self:ReadLiveComboPoints()
	if live ~= nil then
		return live
	end
	return self.comboPoints or 0
end

function CombatTracker:GetEnergy()
	if not UnitPower then return nil end
	local pt = Enum and Enum.PowerType and Enum.PowerType.Energy or 3
	local ok, v = pcall(UnitPower, "player", pt)
	if ok and ns.IsReadable(v) and type(v) == "number" then
		return v
	end
	return nil
end

function CombatTracker:GetMaxEnergy()
	if not UnitPowerMax then return 100 end
	local pt = Enum and Enum.PowerType and Enum.PowerType.Energy or 3
	local ok, v = pcall(UnitPowerMax, "player", pt)
	if ok and ns.IsReadable(v) and type(v) == "number" and v > 0 then
		return v
	end
	return 100
end

function CombatTracker:IsStealthed()
	return SafeBool(IsStealthed) == true
end

function CombatTracker:IsMounted()
	return SafeBool(IsMounted) == true
end

function CombatTracker:IsInBattleground()
	if not IsInInstance then return false end
	local ok, inInst, instType = pcall(IsInInstance)
	if not ok or not ns.IsReadable(inInst) then return false end
	return inInst == true and (instType == "pvp" or instType == "arena")
end

function CombatTracker:IsPvpTarget()
	if SafeBool(UnitExists, "target") ~= true then return false end
	if SafeBool(UnitIsDead, "target") == true then return false end
	if SafeBool(UnitCanAttack, "player", "target") ~= true then return false end
	return SafeBool(UnitIsPlayer, "target") == true
end

function CombatTracker:IsInSwingRange()
	if C_SwingTimer and C_SwingTimer.IsTargetWithinSwingRange then
		local st = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand or 0
		local ok, inSwing = pcall(C_SwingTimer.IsTargetWithinSwingRange, st)
		if ok and ns.IsReadable(inSwing) then
			return inSwing == true
		end
	end
	if C_Spell and C_Spell.IsSpellInRange then
		for _, spell in ipairs({ ns.SPELLS.HEMORRHAGE, ns.SPELLS.SINISTER_STRIKE }) do
			if IsKnown(spell) then
				local okR, r = pcall(C_Spell.IsSpellInRange, spell, "target")
				if okR and ns.IsReadable(r) then
					return r == true
				end
			end
		end
	end
	return true
end

function CombatTracker:GetActiveNameplateUnits()
	local set = {}
	if C_NamePlate and C_NamePlate.GetNamePlates then
		local ok, plates = pcall(C_NamePlate.GetNamePlates)
		if ok and type(plates) == "table" then
			for _, p in ipairs(plates) do
				local u = p and p.namePlateUnitToken
				if type(u) == "string" and not ns.IsSecret(u) then
					set[u] = true
				end
			end
		end
	end
	return set
end

function CombatTracker:IsMainHandDagger()
	if not GetInventoryItemID or not C_Item or not C_Item.GetItemInfoInstant then
		return false
	end
	local okID, itemID = pcall(GetInventoryItemID, "player", 16)
	if not okID or not ns.IsReadable(itemID) or not itemID then return false end
	local okInfo, _, _, subType, _, _, classID, subclassID = pcall(C_Item.GetItemInfoInstant, itemID)
	if not okInfo then return false end
	if subclassID == (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Dagger or 15) then
		return true
	end
	return type(subType) == "string" and subType:lower():find("dagger", 1, true) ~= nil
end

function CombatTracker:CacheTargetCreatureType()
	if SafeBool(UnitExists, "target") ~= true then return end
	if not UnitCreatureType then return end
	local ok, cType = pcall(UnitCreatureType, "target")
	if ok and ns.IsReadable(cType) and type(cType) == "string" and cType ~= "" then
		local key = GetTargetIdentityKey()
		self.targetCreatureTypes[key] = cType
	end
end

function CombatTracker:GetTargetCreatureType()
	if SafeBool(UnitExists, "target") ~= true then return nil end
	if UnitCreatureType then
		local ok, cType = pcall(UnitCreatureType, "target")
		if ok and ns.IsReadable(cType) and type(cType) == "string" and cType ~= "" then
			local key = GetTargetIdentityKey()
			self.targetCreatureTypes[key] = cType
			return cType
		end
	end
	local key = GetTargetIdentityKey()
	return self.targetCreatureTypes[key]
end

function CombatTracker:IsTargetBleedImmune()
	local cType = self:GetTargetCreatureType()
	return cType ~= nil and BLEED_IMMUNE_TYPES[cType] == true
end

function CombatTracker:SyncOutOfCombatAuras()
	if InCombatLockdown() then return end
	if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return end
	local now = GetTime()

	if SafeBool(UnitExists, "player") == true then
		for i = 1, 40 do
			local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
			if not ok or not aura then break end
			if not ns.IsSecret(aura) then
				local okN, nm = pcall(function() return aura.name end)
				if okN and ns.IsReadable(nm) and nm == ns.SPELLS.SLICE_AND_DICE then
					local okE, exp = pcall(function() return aura.expirationTime end)
					if okE and ns.IsReadable(exp) and type(exp) == "number" and exp > now then
						self.sndUntil = exp
					end
					break
				end
			end
		end
	end

	if SafeBool(UnitExists, "target") == true then
		for i = 1, 40 do
			local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL")
			if not ok or not aura then break end
			if not ns.IsSecret(aura) then
				local okN, nm = pcall(function() return aura.name end)
				local okE, exp = pcall(function() return aura.expirationTime end)
				local okFp, fp = pcall(function() return aura.isFromPlayerOrPlayerPet end)
				local mine = not (okFp and ns.IsReadable(fp) and fp == false)
				if okN and ns.IsReadable(nm) and mine and okE and ns.IsReadable(exp) and type(exp) == "number" and exp > now then
					if nm == ns.SPELLS.HEMORRHAGE then
						self.hemoUntil = exp
					elseif nm == ns.SPELLS.RUPTURE then
						self.ruptureUntil = exp
					elseif nm == ns.SPELLS.GARROTE then
						self.garroteUntil = exp
					elseif nm == ns.SPELLS.DEATH_MARK then
						self.deathMarkUntil = exp
					elseif nm == ns.SPELLS.EXPOSE_ARMOR then
						self.exposeUntil = exp
					end
				end
			end
		end
	end
end

function CombatTracker:OnPlayerSpellCast(spellID)
	local name = ns.GetSpellNameByID(spellID)
	if not name then return end
	if not ns.IsPlayerSpellCast(spellID, name) then return end

	local now = GetTime()
	self.facingErrUntil = nil

	local targetKey = SafeBool(UnitExists, "target") == true and GetTargetIdentityKey() or nil
	if targetKey then
		self.debuffTargetKey = self.debuffTargetKey or targetKey
	end

	-- Track CP before resetting on finishers
	local currentCP = self:GetComboPoints()
	local effectiveCP = math.max(1, currentCP)

	local cpGain = BUILDER_CP[name]
	if name == ns.SPELLS.SHANK then
		cpGain = IsKnown(ns.SPELLS.BOOT_KNIFE) and 2 or 1
	end

	if cpGain then
		if targetKey and self.cpTargetGuid and targetKey ~= self.cpTargetGuid then
			-- Forever drops old CP only once you start building on a new target
			currentCP = 0
		end
		if targetKey then
			self.cpTargetGuid = targetKey
		end
		self.comboPoints = math.min(5, currentCP + cpGain)
	elseif name == ns.SPELLS.PREMEDITATION then
		if targetKey then self.cpTargetGuid = targetKey end
		self.comboPoints = math.min(5, currentCP + 2)
	elseif FINISHER_SPELLS[name] then
		self.comboPoints = 0
	end

	-- Buff & Debuff timers
	if name == ns.SPELLS.SLICE_AND_DICE then
		self.sndUntil = now + 6 + (3 * effectiveCP)
	elseif name == ns.SPELLS.HEMORRHAGE then
		self.hemoUntil = now + HEMO_DURATION
		if targetKey then self.debuffTargetKey = targetKey end
	elseif name == ns.SPELLS.GARROTE then
		self.garroteUntil = now + GARROTE_DURATION
		if targetKey then self.debuffTargetKey = targetKey end
	elseif name == ns.SPELLS.GHOSTLY_STRIKE then
		if self.garroteUntil and self.garroteUntil > now then
			self.garroteUntil = now + GARROTE_DURATION
		end
	elseif name == ns.SPELLS.RUPTURE then
		self.ruptureUntil = now + 6 + (2 * effectiveCP)
		if targetKey then self.debuffTargetKey = targetKey end
	elseif name == ns.SPELLS.DEATH_MARK then
		self.deathMarkUntil = now + DEATH_MARK_DURATION
		if targetKey then self.debuffTargetKey = targetKey end
	elseif name == ns.SPELLS.EXPOSE_ARMOR then
		self.exposeUntil = now + EXPOSE_DURATION
		if targetKey then self.debuffTargetKey = targetKey end
	end
end

function CombatTracker:GetSliceAndDiceRemaining()
	return SafeRemain(self.sndUntil)
end

function CombatTracker:GetHemoRemaining()
	return SafeRemain(self.hemoUntil)
end

function CombatTracker:GetRuptureRemaining()
	return SafeRemain(self.ruptureUntil)
end

function CombatTracker:GetGarroteRemaining()
	return SafeRemain(self.garroteUntil)
end

function CombatTracker:GetDeathMarkRemaining()
	return SafeRemain(self.deathMarkUntil)
end

function CombatTracker:IsDeathMarkActive()
	return SafeRemain(self.deathMarkUntil) > 0
end

function CombatTracker:GetExposeArmorRemaining()
	return SafeRemain(self.exposeUntil)
end

function CombatTracker:IsNotFacing()
	if not self.facingErrUntil then return false end
	if GetTime() >= self.facingErrUntil then
		self.facingErrUntil = nil
		return false
	end
	return true
end

local function FindBagPoison(baseName)
	if not baseName or baseName == "" or baseName == "none" then return nil end
	if C_Item and C_Item.GetItemCount then
		local okBase, nBase = pcall(C_Item.GetItemCount, baseName)
		if okBase and ns.IsReadable(nBase) and type(nBase) == "number" and nBase > 0 then
			return baseName
		end
		for _, rank in ipairs(POISON_RANKS) do
			local candidate = baseName .. " " .. rank
			local okR, nR = pcall(C_Item.GetItemCount, candidate)
			if okR and ns.IsReadable(nR) and type(nR) == "number" and nR > 0 then
				return candidate
			end
		end
	end
	if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo then
		for bag = 0, 4 do
			local okS, slots = pcall(C_Container.GetContainerNumSlots, bag)
			if okS and ns.IsReadable(slots) and type(slots) == "number" then
				for slot = 1, slots do
					local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
					if okI and type(info) == "table" then
						local itemName = info.itemName
						if type(itemName) == "string" and not ns.IsSecret(itemName) and itemName:find(baseName, 1, true) then
							return itemName
						end
					end
				end
			end
		end
	end
	return nil
end

local function IsWeaponEquipped(slot)
	if not GetInventoryItemID then return slot == 16 end
	local ok, id = pcall(GetInventoryItemID, "player", slot)
	return ok and ns.IsReadable(id) and id ~= nil
end

local function IsPoisonValid(has, expMs, charges)
	if has ~= true then return false end
	if ns.IsReadable(expMs) and type(expMs) == "number" and expMs > 0 and expMs < POISON_MIN_EXP_MS then
		return false
	end
	if ns.IsReadable(charges) and type(charges) == "number" and charges > 0 and charges < POISON_MIN_CHARGES then
		return false
	end
	return true
end

function CombatTracker:GetMissingPoison()
	if InCombatLockdown() then return nil end
	if ns.db and ns.db.remindPoisons == false then return nil end
	local preset = (ns.db and ns.db.poisonPreset) or "auto"
	if preset == "off" then return nil end
	if UnitLevel then
		local okL, lvl = pcall(UnitLevel, "player")
		if okL and ns.IsReadable(lvl) and type(lvl) == "number" and lvl < 20 then
			return nil
		end
	end
	if SafeBool(UnitIsDeadOrGhost, "player") == true or self:IsMounted() then
		return nil
	end
	if not GetWeaponEnchantInfo then return nil end

	local okE, hasMH, expMH, chargesMH, _, hasOH, expOH, chargesOH = pcall(GetWeaponEnchantInfo)
	if not okE then return nil end
	if ns.IsSecret(hasMH) or ns.IsSecret(hasOH) then return nil end

	local usePvp = (preset == "pvp")
	if preset == "auto" then
		local isTargetPlayer = SafeBool(UnitExists, "target") == true
			and SafeBool(UnitIsPlayer, "target") == true
			and SafeBool(UnitCanAttack, "player", "target") == true
		usePvp = isTargetPlayer or self:IsInBattleground()
	end

	local desiredMH = usePvp
		and ((ns.db and ns.db.poisonMhPvp) or ns.POISONS.WOUND)
		or ((ns.db and ns.db.poisonMhPve) or ns.POISONS.INSTANT)
	local desiredOH = usePvp
		and ((ns.db and ns.db.poisonOhPvp) or ns.POISONS.CRIPPLING)
		or ((ns.db and ns.db.poisonOhPve) or ns.POISONS.DEADLY)

	if IsWeaponEquipped(16) and not IsPoisonValid(hasMH, expMH, chargesMH) then
		local item = FindBagPoison(desiredMH)
		if item then
			return item, 16, "MH Poison"
		end
	end

	if IsWeaponEquipped(17) and not IsPoisonValid(hasOH, expOH, chargesOH) then
		local item = FindBagPoison(desiredOH)
		if item then
			return item, 17, "OH Poison"
		end
	end

	return nil
end

function CombatTracker:GetMissingStealth()
	if InCombatLockdown() then return nil end
	if ns.db and ns.db.remindStealth == false then return nil end
	if not IsKnown(ns.SPELLS.STEALTH) then return nil end
	if self:IsStealthed() or self:IsMounted() or SafeBool(UnitIsDeadOrGhost, "player") == true then
		return nil
	end

	local hostileTarget = SafeBool(UnitExists, "target") == true
		and SafeBool(UnitCanAttack, "player", "target") == true
		and SafeBool(UnitIsDead, "target") ~= true
	if not hostileTarget and not self:IsInBattleground() then
		return nil
	end

	if C_Spell and C_Spell.IsSpellUsable then
		local okU, usable = pcall(C_Spell.IsSpellUsable, ns.SPELLS.STEALTH)
		if okU and ns.IsReadable(usable) and usable == false then
			return nil
		end
	end
	return ns.SPELLS.STEALTH
end

function CombatTracker:GetThreatWarning()
	if ns.db and ns.db.remindFeint == false then return nil end
	if not IsKnown(ns.SPELLS.FEINT) then return nil end
	if SafeBool(IsInGroup) ~= true then return nil end
	if SafeBool(UnitExists, "target") ~= true or SafeBool(UnitCanAttack, "player", "target") ~= true then
		return nil
	end
	if UnitGroupRolesAssigned then
		local okR, role = pcall(UnitGroupRolesAssigned, "player")
		if okR and ns.IsReadable(role) and role == "TANK" then
			return nil
		end
	end
	if UnitThreatSituation then
		local okT, status = pcall(UnitThreatSituation, "player", "target")
		if okT and ns.IsReadable(status) and type(status) == "number" and status >= 2 then
			return ns.SPELLS.FEINT
		end
	end
	return nil
end

function CombatTracker:DebugState()
	return string.format("cp=%d energy=%s stealth=%s snd=%.1fs hemo=%.1fs rup=%.1fs gar=%.1fs dm=%.1fs",
		self:GetComboPoints(),
		tostring(self:GetEnergy() or "SECRET"),
		tostring(self:IsStealthed()),
		self:GetSliceAndDiceRemaining(),
		self:GetHemoRemaining(),
		self:GetRuptureRemaining(),
		self:GetGarroteRemaining(),
		self:GetDeathMarkRemaining())
end
