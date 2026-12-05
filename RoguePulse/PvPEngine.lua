local addonName, ns = ...

local PvPEngine = ns:NewModule("PvPEngine")

-- Situational PvP intelligence module for RoguePulse (Interface 16001).
-- Strictly isolated from PvE: offensive/tactical rules run ONLY when
-- targeting an attackable enemy player, and defensive/radar rules run ONLY
-- against enemy players or inside Battlegrounds/Arenas.

local IsKnown = ns.IsSpellKnownByName
local SafeBool = ns.SafeBool

local HEAL_SPELLS = {
	["Flash Heal"] = true,
	["Greater Heal"] = true,
	["Heal"] = true,
	["Lesser Heal"] = true,
	["Binding Heal"] = true,
	["Prayer of Healing"] = true,
	["Holy Light"] = true,
	["Flash of Light"] = true,
	["Healing Touch"] = true,
	["Regrowth"] = true,
	["Healing Wave"] = true,
	["Lesser Healing Wave"] = true,
	["Chain Heal"] = true,
	["Polymorph"] = false,
}

local CASTER_HEALER_CLASSES = {
	PRIEST = true,
	MAGE = true,
	WARLOCK = true,
	DRUID = true,
	SHAMAN = true,
	PALADIN = true,
}

local STUN_DR_DURATION = { 4.0, 2.0, 1.0, 0 }

local function IsUsable(name)
	if not name or not C_Spell or not C_Spell.IsSpellUsable then return false end
	local ok, usable = pcall(C_Spell.IsSpellUsable, name)
	return ok and ns.IsReadable(usable) and usable == true
end

local function InRangeUnit(spellName, unit)
	if not spellName or not unit or not C_Spell or not C_Spell.IsSpellInRange then return false end
	local ok, r = pcall(C_Spell.IsSpellInRange, spellName, unit)
	if not ok or r == nil then return false end
	if ns.IsSecret(r) then return true end
	return r == true
end

local function IsUnitCastingInterruptible(unit)
	if UnitCastingInfo then
		local ok, name, _, _, _, _, _, _, notInt = pcall(UnitCastingInfo, unit)
		if ok and ns.IsReadable(name) and type(name) == "string" and name ~= "" and ns.IsReadable(notInt) and notInt == false then
			return true
		end
	end
	if UnitChannelInfo then
		local ok, name, _, _, _, _, _, notInt = pcall(UnitChannelInfo, unit)
		if ok and ns.IsReadable(name) and type(name) == "string" and name ~= "" and ns.IsReadable(notInt) and notInt == false then
			return true
		end
	end
	return false
end

local function IsUnitLivingHostilePlayer(unit)
	if type(unit) ~= "string" or ns.IsSecret(unit) then return false end
	if SafeBool(UnitExists, unit) ~= true then return false end
	if UnitIsDead and SafeBool(UnitIsDead, unit) ~= false then return false end
	if UnitCanAttack and SafeBool(UnitCanAttack, "player", unit) ~= true then return false end
	if UnitIsPlayer and SafeBool(UnitIsPlayer, unit) ~= true then return false end
	return true
end

function PvPEngine:OnInitialize()
	self.stunDR = {}
	self.knownHealers = {}
	self.targetImmuneUntil = nil
	self.stunActiveUntil = nil
	self.stunTargetKey = nil
	self.targetBlinkedUntil = nil
	self.offTargetAlert = nil
	self.lastPvpTargetClass = nil
	self.attackersCache = 0
	self.attackersCacheAt = 0
	self.offTargetCacheAt = 0
end

function PvPEngine:OnLogin()
	ns:On("UNIT_COMBAT", function(_, unit, action)
		if unit ~= "target" or ns.IsSecret(action) or type(action) ~= "string" then return end
		if not self:IsPvpTarget() then return end
		if action == "IMMUNE" then
			self.targetImmuneUntil = GetTime() + 8.0
		elseif action == "WOUND" then
			self.targetImmuneUntil = nil
		end
	end)

	ns:On("UI_ERROR_MESSAGE", function(_, _, message)
		if type(message) ~= "string" or ns.IsSecret(message) then return end
		if not self:IsPvpTarget() then return end
		local isImmune = (SPELL_FAILED_IMMUNE and message == SPELL_FAILED_IMMUNE)
			or message:lower():find("immune", 1, true) ~= nil
		if isImmune then
			self.targetImmuneUntil = GetTime() + 8.0
		end
	end)

	ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
		local name = ns.GetSpellNameByID(spellID)
		if not name then return end
		local now = GetTime()

		if unit == "player" then
			if not ns.IsPlayerSpellCast(spellID, name) then return end
			if (name == ns.SPELLS.CHEAP_SHOT or name == ns.SPELLS.KIDNEY_SHOT) and self:IsPvpTarget() then
				local key = self:GetTargetKey()
				if key then
					local entry = self.stunDR[key]
					local level = 1
					if entry and now < entry.resetAt then
						level = math.min(4, entry.level + 1)
					end
					self.stunDR[key] = { level = level, resetAt = now + 18.0 }
					local dur = STUN_DR_DURATION[level] or 0
					if dur > 0 then
						self.stunActiveUntil = now + dur
						self.stunTargetKey = key
					else
						self.stunActiveUntil = nil
					end
				end
			elseif name == ns.SPELLS.GOUGE and self:IsPvpTarget() then
				self.stunActiveUntil = nil
			end
		elseif unit == "target" and self:IsPvpTarget() then
			if name == "Blink" then
				self.stunActiveUntil = nil
				self.targetBlinkedUntil = now + 4.0
			end
		end
	end)

	local function OnTargetCast(_, unit, _, spellID)
		if unit ~= "target" or not self:IsPvpTarget() then return end
		self.stunActiveUntil = nil
		local name = ns.GetSpellNameByID(spellID)
		if name and HEAL_SPELLS[name] then
			local key = self:GetTargetKey()
			if key then
				self.knownHealers[key] = true
			end
		end
	end
	ns:On("UNIT_SPELLCAST_START", OnTargetCast)
	ns:On("UNIT_SPELLCAST_CHANNEL_START", OnTargetCast)

	ns:On("PLAYER_TARGET_CHANGED", function()
		self.targetImmuneUntil = nil
		self.stunActiveUntil = nil
		self.stunTargetKey = nil
		self.targetBlinkedUntil = nil
	end)

	ns:On("PLAYER_REGEN_ENABLED", function()
		self.targetImmuneUntil = nil
		self.stunActiveUntil = nil
		self.stunTargetKey = nil
		self.targetBlinkedUntil = nil
		self.offTargetAlert = nil
	end)
end

function PvPEngine:IsPvpTarget()
	if ns.db and ns.db.pvpEnabled == false then return false end
	local tracker = ns:GetModule("CombatTracker")
	return tracker and tracker.IsPvpTarget and tracker:IsPvpTarget() or false
end

function PvPEngine:IsPvpContext()
	if ns.db and ns.db.pvpEnabled == false then return false end
	if self:IsPvpTarget() then return true end
	local tracker = ns:GetModule("CombatTracker")
	return tracker and tracker.IsInBattleground and tracker:IsInBattleground() or false
end

function PvPEngine:GetTargetKey()
	if SafeBool(UnitExists, "target") ~= true then return nil end
	return ns.SafeUnitGUID("target") or ns.SafeUnitName("target") or "target"
end

function PvPEngine:GetTargetClass()
	if SafeBool(UnitExists, "target") ~= true then return nil end
	return ns.SafeUnitClass("target")
end

function PvPEngine:IsTargetImmune()
	if ns.db and ns.db.pvpAntiImmune == false then return false end
	return self.targetImmuneUntil ~= nil and GetTime() < self.targetImmuneUntil
end

function PvPEngine:IsTargetStunnedByUs()
	if not self.stunActiveUntil or GetTime() >= self.stunActiveUntil then return false end
	local key = self:GetTargetKey()
	return key ~= nil and self.stunTargetKey == key
end

function PvPEngine:IsStunDRImmune()
	local key = self:GetTargetKey()
	if not key or not self.stunDR then return false end
	local entry = self.stunDR[key]
	if not entry or GetTime() >= entry.resetAt then return false end
	return entry.level >= 3
end

function PvPEngine:IsTargetHealer()
	if self:GetTargetClass() == "PRIEST" then return true end
	local key = self:GetTargetKey()
	return key ~= nil and self.knownHealers and self.knownHealers[key] == true or false
end

function PvPEngine:GetLossOfControlInfo()
	local info = {
		hasAny = false,
		hasFearCharmSleep = false,
		hasHardCC = false,
		hasRoot = false,
		hasSnare = false,
	}
	if C_LossOfControl and C_LossOfControl.GetActiveLossOfControlDataCount then
		local okC, count = pcall(C_LossOfControl.GetActiveLossOfControlDataCount)
		if okC and ns.IsReadable(count) and type(count) == "number" and count > 0 then
			info.hasAny = true
			if not C_LossOfControl.GetActiveLossOfControlData then
				info.hasHardCC = true
			else
				for i = 1, count do
					local okD, data = pcall(C_LossOfControl.GetActiveLossOfControlData, i)
					if okD and type(data) == "table" and not ns.IsSecret(data) and ns.IsReadable(data.locType) then
						local t = data.locType
						if t == "FEAR" or t == "FEAR_MECHANIC" or t == "CHARM" or t == "POSSESS" or t == "SLEEP" or t == "HORROR" then
							info.hasFearCharmSleep = true
							info.hasHardCC = true
						elseif t == "STUN" or t == "STUN_MECHANIC" or t == "CONFUSE" or t == "INCAPACITATE" or t == "POLYMORPH" then
							info.hasHardCC = true
						elseif t == "ROOT" then
							info.hasRoot = true
						elseif t == "SNARE" then
							info.hasSnare = true
						end
					end
				end
			end
		end
	end
	return info
end

function PvPEngine:IsPvpTrinketSpellName(spellName)
	if type(spellName) ~= "string" then return false end
	local lower = spellName:lower()
	return lower:find("pvp trinket", 1, true) ~= nil
		or lower:find("insignia", 1, true) ~= nil
		or lower:find("medallion", 1, true) ~= nil
		or lower:find("will to survive", 1, true) ~= nil
end

function PvPEngine:FindReadyPvpTrinket()
	if not GetInventoryItemID or not C_Item or not C_Item.GetItemSpell or not C_Item.GetItemCooldown then
		return nil
	end
	for _, slot in ipairs({ 13, 14 }) do
		local okI, itemID = pcall(GetInventoryItemID, "player", slot)
		if okI and type(itemID) == "number" and not ns.IsSecret(itemID) then
			local okS, spellName = pcall(C_Item.GetItemSpell, itemID)
			if okS and type(spellName) == "string" and not ns.IsSecret(spellName) and self:IsPvpTrinketSpellName(spellName) then
				local okC, start, duration, enable = pcall(C_Item.GetItemCooldown, itemID)
				if okC and ns.IsReadable(start) and ns.IsReadable(duration) and (enable == true or enable == 1 or enable == nil) then
					if start == 0 or duration == 0 or (start + duration - GetTime()) <= 0.2 then
						return spellName
					end
				end
			end
		end
	end
	return nil
end

function PvPEngine:CountAttackersOnPlayer(tracker)
	if not tracker or not tracker.GetActiveNameplateUnits then return 0 end
	local count = 0
	for unit in pairs(tracker:GetActiveNameplateUnits()) do
		if IsUnitLivingHostilePlayer(unit) and SafeBool(UnitIsUnit, unit .. "target", "player") == true then
			count = count + 1
		end
	end
	return count
end

function PvPEngine:UpdateOffTargetAlert(pq, tracker)
	if ns.db and (ns.db.pvpEnabled == false or ns.db.pvpOffTargetAlert == false) then
		self.offTargetAlert = nil
		return nil
	end

	if not tracker or not tracker.GetActiveNameplateUnits or not pq then
		self.offTargetAlert = nil
		return nil
	end

	local kickReady = IsKnown(ns.SPELLS.KICK) and IsUsable(ns.SPELLS.KICK) and pq:IsReady(ns.SPELLS.KICK)
	local blindReady = IsKnown(ns.SPELLS.BLIND) and IsUsable(ns.SPELLS.BLIND) and pq:IsReady(ns.SPELLS.BLIND)
	if not kickReady and not blindReady then
		self.offTargetAlert = nil
		return nil
	end

	for unit in pairs(tracker:GetActiveNameplateUnits()) do
		if SafeBool(UnitIsUnit, unit, "target") ~= true and IsUnitLivingHostilePlayer(unit) and IsUnitCastingInterruptible(unit) then
			if (kickReady and InRangeUnit(ns.SPELLS.KICK, unit)) or (blindReady and InRangeUnit(ns.SPELLS.BLIND, unit)) then
				self.offTargetAlert = "OFF-KICK!"
				return self.offTargetAlert
			end
		end
	end

	self.offTargetAlert = nil
	return nil
end

function PvPEngine:GetInterruptSpell(pq, tracker)
	if not self:IsPvpTarget() then return nil end
	if IsKnown(ns.SPELLS.KICK) and IsUsable(ns.SPELLS.KICK) and pq:IsReady(ns.SPELLS.KICK) and InRangeUnit(ns.SPELLS.KICK, "target") then
		return ns.SPELLS.KICK, "INTERRUPT!"
	end
	if IsKnown(ns.SPELLS.GOUGE) and IsUsable(ns.SPELLS.GOUGE) and pq:IsReady(ns.SPELLS.GOUGE) and InRangeUnit(ns.SPELLS.GOUGE, "target") then
		return ns.SPELLS.GOUGE, "INTERRUPT!"
	end
	local cp = tracker and tracker:GetComboPoints() or 0
	if cp >= 1 and IsKnown(ns.SPELLS.KIDNEY_SHOT) and IsUsable(ns.SPELLS.KIDNEY_SHOT) and pq:IsReady(ns.SPELLS.KIDNEY_SHOT) and not self:IsStunDRImmune() and InRangeUnit(ns.SPELLS.KIDNEY_SHOT, "target") then
		return ns.SPELLS.KIDNEY_SHOT, "INTERRUPT!"
	end
	if IsKnown(ns.SPELLS.BLIND) and IsUsable(ns.SPELLS.BLIND) and pq:IsReady(ns.SPELLS.BLIND) and InRangeUnit(ns.SPELLS.BLIND, "target") then
		return ns.SPELLS.BLIND, "INTERRUPT!"
	end
	return nil
end

function PvPEngine:GetPeelSpell(pq, tracker)
	if ns.db and ns.db.pvpPeel == false then return nil end
	if not self:IsPvpTarget() then return nil end
	if SafeBool(UnitExists, "targettarget") ~= true or SafeBool(UnitIsFriend, "player", "targettarget") ~= true then
		return nil
	end
	if SafeBool(UnitIsUnit, "targettarget", "player") == true then
		return nil
	end
	local allyClass = ns.SafeUnitClass("targettarget")
	if not (allyClass and CASTER_HEALER_CLASSES[allyClass]) then
		return nil
	end
	if IsKnown(ns.SPELLS.BLIND) and IsUsable(ns.SPELLS.BLIND) and pq:IsReady(ns.SPELLS.BLIND) and InRangeUnit(ns.SPELLS.BLIND, "target") then
		return ns.SPELLS.BLIND
	end
	local cp = tracker and tracker:GetComboPoints() or 0
	if cp >= 2 and IsKnown(ns.SPELLS.KIDNEY_SHOT) and IsUsable(ns.SPELLS.KIDNEY_SHOT) and pq:IsReady(ns.SPELLS.KIDNEY_SHOT) and not self:IsStunDRImmune() and InRangeUnit(ns.SPELLS.KIDNEY_SHOT, "target") then
		return ns.SPELLS.KIDNEY_SHOT
	end
	return nil
end

function PvPEngine:EvaluatePreTarget(pq, tracker)
	if not self:IsPvpContext() then
		self.offTargetAlert = nil
		return nil
	end

	self:UpdateOffTargetAlert(pq, tracker)

	-- 1. CC Breakers
	if not ns.db or ns.db.pvpCcBreaker ~= false then
		local loc = self:GetLossOfControlInfo()
		if loc.hasFearCharmSleep and IsKnown(ns.SPELLS.WILL_OF_FORSAKEN) and IsUsable(ns.SPELLS.WILL_OF_FORSAKEN) and pq:IsReady(ns.SPELLS.WILL_OF_FORSAKEN) then
			return ns.SPELLS.WILL_OF_FORSAKEN, nil, "BREAK CC!"
		end
		if (loc.hasRoot or loc.hasSnare) and IsKnown(ns.SPELLS.ESCAPE_ARTIST) and IsUsable(ns.SPELLS.ESCAPE_ARTIST) and pq:IsReady(ns.SPELLS.ESCAPE_ARTIST) then
			return ns.SPELLS.ESCAPE_ARTIST, nil, "BREAK CC!"
		end
		if loc.hasHardCC then
			if IsKnown(ns.SPELLS.EVERY_MAN) and IsUsable(ns.SPELLS.EVERY_MAN) and pq:IsReady(ns.SPELLS.EVERY_MAN) then
				return ns.SPELLS.EVERY_MAN, nil, "BREAK CC!"
			end
			local trinket = self:FindReadyPvpTrinket()
			if trinket then
				return trinket, nil, "BREAK CC!"
			end
		end
	end

	-- 2. Defensives (Evasion on 2+ attackers, Preparation reset)
	if not ns.db or ns.db.pvpDefensive ~= false then
		local attackers = self:CountAttackersOnPlayer(tracker)
		if attackers >= 2 and IsKnown(ns.SPELLS.EVASION) and IsUsable(ns.SPELLS.EVASION) and pq:IsReady(ns.SPELLS.EVASION) then
			return ns.SPELLS.EVASION, nil, "EVASION! x" .. attackers
		end
		if InCombatLockdown() and IsKnown(ns.SPELLS.PREPARATION) and IsUsable(ns.SPELLS.PREPARATION) and pq:IsReady(ns.SPELLS.PREPARATION) then
			local vanishDown = IsKnown(ns.SPELLS.VANISH) and not pq:IsReady(ns.SPELLS.VANISH)
			local secondDown = (IsKnown(ns.SPELLS.EVASION) and not pq:IsReady(ns.SPELLS.EVASION))
				or (IsKnown(ns.SPELLS.COLD_BLOOD) and not pq:IsReady(ns.SPELLS.COLD_BLOOD))
				or (IsKnown(ns.SPELLS.SPRINT) and not pq:IsReady(ns.SPELLS.SPRINT))
			if vanishDown and secondDown then
				return ns.SPELLS.PREPARATION, nil, "PREP RESET!"
			end
		end
	end

	return nil
end

function PvPEngine:EvaluateTarget(pq, tracker)
	if not self:IsPvpTarget() then return nil end

	local builder = pq:PrimaryBuilder()
	local cp = tracker and tracker:GetComboPoints() or 0

	-- 1. Stealth Opener (Premeditation -> Cheap Shot / Garrote)
	if tracker and tracker:IsStealthed() then
		if IsKnown(ns.SPELLS.PREMEDITATION) and pq:IsReady(ns.SPELLS.PREMEDITATION) then
			local follow = (not self:IsStunDRImmune() and IsKnown(ns.SPELLS.CHEAP_SHOT)) and ns.SPELLS.CHEAP_SHOT or builder
			return ns.SPELLS.PREMEDITATION, follow, "OPENER"
		end
		if IsKnown(ns.SPELLS.CHEAP_SHOT) and IsUsable(ns.SPELLS.CHEAP_SHOT) and pq:IsReady(ns.SPELLS.CHEAP_SHOT) and not self:IsStunDRImmune() then
			return ns.SPELLS.CHEAP_SHOT, builder, "OPENER"
		end
	end

	-- 2. Anti-Immunity Hold
	if self:IsTargetImmune() then
		return builder, nil, "IMMUNE! HOLD"
	end

	-- 3. Teammate Peel
	local peel = self:GetPeelSpell(pq, tracker)
	if peel then
		return peel, builder, "PEEL!"
	end

	-- 4. Gap Closer & Anti-Runner (out of melee range)
	if (not ns.db or ns.db.pvpGapCloser ~= false) and tracker and not tracker:IsInSwingRange() then
		if IsKnown(ns.SPELLS.SPRINT) and IsUsable(ns.SPELLS.SPRINT) and pq:IsReady(ns.SPELLS.SPRINT) then
			return ns.SPELLS.SPRINT, builder, "GAP CLOSE"
		end
		if cp >= 1 and IsKnown(ns.SPELLS.DEADLY_THROW) and IsUsable(ns.SPELLS.DEADLY_THROW) and pq:IsReady(ns.SPELLS.DEADLY_THROW) and InRangeUnit(ns.SPELLS.DEADLY_THROW, "target") then
			return ns.SPELLS.DEADLY_THROW, builder, "SLOW!"
		end
		if IsKnown(ns.SPELLS.THROW) and IsUsable(ns.SPELLS.THROW) and pq:IsReady(ns.SPELLS.THROW) and InRangeUnit(ns.SPELLS.THROW, "target") then
			return ns.SPELLS.THROW, builder, "RANGE"
		end
	end

	-- 5. Anti-Stealth Bleed vs Rogue / Druid
	if not ns.db or ns.db.pvpAntiStealth ~= false then
		local tClass = self:GetTargetClass()
		if (tClass == "ROGUE" or tClass == "DRUID")
			and IsKnown(ns.SPELLS.RUPTURE)
			and cp >= 3
			and tracker:GetRuptureRemaining() < 2.0 then
			return ns.SPELLS.RUPTURE, builder, "ANTI-STEALTH!"
		end
	end

	-- 6. Stun-Lock (Kidney Shot at 4-5 CP when not on Stun DR immunity)
	if (not ns.db or ns.db.pvpStunLock ~= false)
		and cp >= 4
		and IsKnown(ns.SPELLS.KIDNEY_SHOT)
		and IsUsable(ns.SPELLS.KIDNEY_SHOT)
		and pq:IsReady(ns.SPELLS.KIDNEY_SHOT)
		and not self:IsTargetStunnedByUs()
		and not self:IsStunDRImmune() then
		return ns.SPELLS.KIDNEY_SHOT, builder, "STUN LOCK!"
	end

	return nil
end
