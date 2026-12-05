local addonName, ns = ...

local Detector = ns:NewModule("Detector")

-------------------------------------------------------------------------------
-- ThankPulse Detector — Open-world friendly buff detection (Forever 16001)
-- Secret-safe across combat transitions; uses UNIT_AURA updateInfo, post-combat
-- diffing on PLAYER_REGEN_ENABLED, and unambiguous cast-witness fallback.
-------------------------------------------------------------------------------

local function NowTime()
	return GetTime and GetTime() or 0
end

local function ReadField(tbl, key)
	if type(tbl) ~= "table" or ns.IsSecret(tbl) then return nil, true end
	local ok, val = pcall(function() return tbl[key] end)
	if not ok then return nil, true end
	if val == nil then return nil, false end
	if ns.IsSecret(val) then return nil, true end
	return val, false
end

function Detector:OnInitialize()
	self.knownInstanceIDs = {}
	self.knownSpellExp = {}
	self.recentUnitCasts = {}
	self.recentSelfCasts = {}
	self.pendingUnknown = {}
	self.inCombat = false
end

function Detector:IsEligibleEnvironment(ignoreCombat)
	if not ns.db or not ns.db.enabled then
		return false, "disabled"
	end
	if not ignoreCombat and ((InCombatLockdown and InCombatLockdown()) or ns.AreAurasSecret()) then
		return false, "combat"
	end

	local inInst, instType = false, "none"
	if IsInInstance then
		local ok, inst, iType = pcall(IsInInstance)
		if ok and ns.IsReadable(inst) and inst == true then
			inInst = true
			instType = (ns.IsReadable(iType) and type(iType) == "string") and iType or "unknown"
		end
	end
	local isPvPInstance = inInst and (instType == "pvp" or instType == "arena")
	local isPvEInstance = inInst and not isPvPInstance and instType ~= "none"

	if isPvPInstance then
		return false, "battleground"
	elseif isPvEInstance and ns.db.allowInGroups ~= true then
		return false, "instance"
	end

	if (ns.SafeBool(IsInGroup) == true or ns.SafeBool(IsInRaid) == true) and ns.db.allowInGroups ~= true then
		return false, "group"
	end

	if ns.db.allowInCities == false and ns.SafeBool(IsResting) == true then
		return false, "resting"
	end
	if ns.SafeBool(UnitIsDeadOrGhost, "player") == true then
		return false, "dead"
	end
	return true, isPvEInstance and "instance" or "openworld"
end

function Detector:ResolveUnitTarget(unit)
	if type(unit) ~= "string" or unit == "" then return nil end
	if ns.SafeBool(UnitExists, unit) ~= true then return nil end
	if ns.SafeBool(UnitIsPlayer, unit) ~= true then return nil end
	if ns.SafeBool(UnitIsUnit, unit, "player") == true then return nil end
	if ns.SafeBool(UnitIsFriend, "player", unit) ~= true then return nil end

	local name, realm
	if UnitName then
		local okN, n, r = pcall(UnitName, unit)
		if okN and ns.IsReadable(n) and type(n) == "string" and n ~= "" then
			name = n
			if ns.IsReadable(r) and type(r) == "string" and r ~= "" then
				realm = r
			end
		end
	end
	if not name then return nil end

	local myRealm
	if GetNormalizedRealmName then
		local okR, mr = pcall(GetNormalizedRealmName)
		if okR and ns.IsReadable(mr) and type(mr) == "string" and mr ~= "" then
			myRealm = mr
		end
	end

	local target = name
	if realm and (not myRealm or realm ~= myRealm) then
		target = name .. "-" .. realm
	end

	local guid = ns.SafeUnitGUID and ns.SafeUnitGUID(unit) or nil
	local isGuildOrFriend = false
	if UnitIsInMyGuild and ns.SafeBool(UnitIsInMyGuild, unit) == true then
		isGuildOrFriend = true
	elseif guid and C_FriendList and C_FriendList.IsFriend and ns.SafeBool(C_FriendList.IsFriend, guid) == true then
		isGuildOrFriend = true
	elseif guid and C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID then
		local okB, info = pcall(C_BattleNet.GetGameAccountInfoByGUID, guid)
		if okB and type(info) == "table" and not ns.IsSecret(info) then
			isGuildOrFriend = true
		end
	end

	local key = guid or (ns.NormalizePlayerName and ns.NormalizePlayerName(name)) or target
	return {
		key = key,
		target = target,
		displayName = name,
		guid = guid,
		isGuildOrFriend = isGuildOrFriend,
	}
end

function Detector:FormatBuffLabel(spellId, auraName)
	if type(auraName) == "string" and auraName ~= "" then
		return auraName
	end
	if ns.GetSpellNameByID and type(spellId) == "number" then
		return ns.GetSpellNameByID(spellId)
	end
	return nil
end

function Detector:SnapshotCurrentAuras()
	if (InCombatLockdown and InCombatLockdown()) or ns.AreAurasSecret() then return end
	if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return end

	self.knownInstanceIDs = {}
	self.knownSpellExp = {}

	for i = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok or not aura or ns.IsSecret(aura) then
			break
		end
		local instID, secInst = ReadField(aura, "auraInstanceID")
		local spellId, secSp = ReadField(aura, "spellId")
		local exp, secExp = ReadField(aura, "expirationTime")
		if not secInst and type(instID) == "number" then
			self.knownInstanceIDs[instID] = true
		end
		if not secSp and type(spellId) == "number" then
			local expVal = (not secExp and type(exp) == "number") and exp or 0
			self.knownSpellExp[spellId] = math.max(self.knownSpellExp[spellId] or 0, expVal)
		end
	end
end

local function IsSelfOrPetUnit(unit)
	if type(unit) ~= "string" or unit == "" then return false end
	if unit == "player" or unit == "pet" or unit == "vehicle" then return true end
	if ns.SafeBool(UnitIsUnit, unit, "player") == true then return true end
	if UnitExists and ns.SafeBool(UnitExists, "pet") == true and ns.SafeBool(UnitIsUnit, unit, "pet") == true then
		return true
	end
	return false
end

function Detector:AddCastWitnessEntry(spellID, caster)
	if type(spellID) ~= "number" or not caster or not caster.key then return end
	local now = NowTime()
	local list = self.recentUnitCasts[spellID]
	if not list then
		list = {}
		self.recentUnitCasts[spellID] = list
	end

	-- Prune stale casts (> 2.0s) and deduplicate by caster key
	local kept = {}
	for _, entry in ipairs(list) do
		if (now - entry.at) <= 2.0 and entry.caster.key ~= caster.key then
			kept[#kept + 1] = entry
		end
	end
	kept[#kept + 1] = { at = now, caster = caster }
	self.recentUnitCasts[spellID] = kept
end

function Detector:RecordUnitCast(unit, spellID)
	if not ns.IsReadable(spellID) or type(spellID) ~= "number" then return end
	if unit == "player" or IsSelfOrPetUnit(unit) then
		self.recentSelfCasts[spellID] = NowTime()
		return
	end
	if type(unit) ~= "string" or unit == "" then return end

	local caster = self:ResolveUnitTarget(unit)
	if not caster then return end
	self:AddCastWitnessEntry(spellID, caster)
end

function Detector:RecordCombatLogLine(text)
	if type(text) ~= "string" or ns.IsSecret(text) then return end
	if not self:IsEligibleEnvironment(true) then return end

	local guid, rawName = text:match("|Hunit:(Player%-[^:|]+):([^|]+)|h")
	local spellIDStr = text:match("|Hspell:(%d+)")
	local spellID = spellIDStr and tonumber(spellIDStr) or nil
	if not guid or not rawName or rawName == "" or not spellID then return end

	local myName = ns.SafeUnitName and ns.SafeUnitName("player")
	if myName and ns.SamePlayerName and ns.SamePlayerName(rawName, myName) then
		self.recentSelfCasts[spellID] = NowTime()
		return
	end

	local selfCastAt = self.recentSelfCasts and self.recentSelfCasts[spellID]
	if selfCastAt and (NowTime() - selfCastAt) <= 2.0 then
		return
	end

	local target = rawName
	local displayName = rawName
	local nameOnly, realmPart = rawName:match("^(.+)%-([^%-]+)$")
	if nameOnly and realmPart then
		displayName = nameOnly
		local okR, myRealm = pcall(GetNormalizedRealmName or function() return nil end)
		if okR and ns.IsReadable(myRealm) and type(myRealm) == "string" and realmPart == myRealm then
			target = nameOnly
		end
	end

	local isGuildOrFriend = false
	if C_FriendList and C_FriendList.IsFriend and ns.SafeBool(C_FriendList.IsFriend, guid) == true then
		isGuildOrFriend = true
	elseif C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID then
		local okB, info = pcall(C_BattleNet.GetGameAccountInfoByGUID, guid)
		if okB and type(info) == "table" and not ns.IsSecret(info) then
			isGuildOrFriend = true
		end
	end

	self:AddCastWitnessEntry(spellID, {
		key = guid,
		target = target,
		displayName = displayName,
		guid = guid,
		isGuildOrFriend = isGuildOrFriend,
	})
end

function Detector:FindCastWitness(spellID, now)
	if type(spellID) ~= "number" then return nil end
	local list = self.recentUnitCasts[spellID]
	if not list or #list == 0 then return nil end

	now = now or NowTime()
	local fresh = {}
	for _, entry in ipairs(list) do
		if (now - entry.at) <= 1.5 then
			fresh[#fresh + 1] = entry
		end
	end
	self.recentUnitCasts[spellID] = (#fresh > 0) and fresh or nil

	-- Only attribute via cast witness when unambiguous (exactly 1 distinct caster)
	if #fresh == 1 then
		return fresh[1].caster
	end
	return nil
end

function Detector:InspectAura(aura, isPostCombat)
	if type(aura) ~= "table" or ns.IsSecret(aura) then return end

	-- Note: On WoW: Forever 16001, aura.isFromPlayerOrPlayerPet is true even for other
	-- players' buffs, so we filter self/pet via sourceUnit and recentSelfCasts instead.
	local isHarmful, secH = ReadField(aura, "isHarmful")
	local isHelpful, secHelp = ReadField(aura, "isHelpful")
	local instID, secInst = ReadField(aura, "auraInstanceID")
	local spellId, secSp = ReadField(aura, "spellId")
	local name, secName = ReadField(aura, "name")
	local duration, secDur = ReadField(aura, "duration")
	local expirationTime, secExp = ReadField(aura, "expirationTime")
	local sourceUnit, secSrc = ReadField(aura, "sourceUnit")

	if secH or secHelp or secInst or secSp or secName or secDur or secExp or secSrc then
		ns:Debug("skipped aura (secret field):", name or spellId or "?")
		return
	end
	if isHarmful == true or isHelpful == false then return end

	local dur = type(duration) == "number" and duration or 0
	local exp = type(expirationTime) == "number" and expirationTime or 0
	if dur == 0 and exp == 0 then return end -- Skip timeless passive auras

	if ns.db and ns.db.includeShortBuffs == false and dur > 0 and dur < 60 then
		ns:Debug("skipped short buff:", name or spellId, dur)
		return
	end

	local now = NowTime()
	if isPostCombat then
		if ns.db and ns.db.catchCombatBuffs == false then return end
		if dur > 0 and exp > 0 then
			local elapsed = dur - (exp - now)
			if elapsed > 30 then return end
		end
	end

	local caster
	if type(sourceUnit) == "string" and sourceUnit ~= "" then
		if IsSelfOrPetUnit(sourceUnit) then
			return
		end
		caster = self:ResolveUnitTarget(sourceUnit)
		if not caster then
			ns:Debug("skipped aura (non-player sourceUnit):", name or spellId, sourceUnit)
			return
		end
	else
		local selfCastAt = (type(spellId) == "number") and self.recentSelfCasts and self.recentSelfCasts[spellId]
		if selfCastAt and (now - selfCastAt) <= 2.0 then
			return
		end
		caster = self:FindCastWitness(spellId, now)
		if not caster then
			local isFresh = (dur > 0 and exp > 0) and ((dur - (exp - now)) <= 10.0)
			if isFresh and type(instID) == "number" and self.pendingUnknown then
				self.pendingUnknown[instID] = {
					spellId = spellId,
					name = name,
					addedAt = now,
				}
				ns:Debug("pending caster (mouseover/target/nameplate within 15s):", name or spellId, "inst=" .. tostring(instID))
			else
				ns:Debug("skipped aura (no caster / not fresh):", name or spellId, "src=nil")
			end
			return
		end
	end

	if ns.db and ns.db.thankGuildAndFriends == false and caster.isGuildOrFriend then
		ns:Debug("skipped guild/friend:", caster.displayName, name or spellId)
		return
	end

	local buffLabel = self:FormatBuffLabel(spellId, name)
	if not buffLabel then return end

	ns:Debug("queued thank:", caster.displayName or caster.target, name or spellId, "src=" .. tostring(sourceUnit))
	local whisper = ns:GetModule("Whisper")
	if whisper and whisper.QueueThank then
		whisper:QueueThank(caster, spellId, buffLabel)
	end
end

local function LookupUpdatedAura(instID)
	if C_UnitAuras.GetAuraDataByAuraInstanceID then
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", instID)
		if ok and type(aura) == "table" and not ns.IsSecret(aura) then
			return aura
		end
	end
	if C_UnitAuras.GetAuraDataByIndex then
		for i = 1, 40 do
			local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
			if not ok or not aura or ns.IsSecret(aura) then break end
			local id, sec = ReadField(aura, "auraInstanceID")
			if not sec and id == instID then
				return aura
			end
		end
	end
	return nil
end

function Detector:RetryPendingUnknown()
	if not self.pendingUnknown or next(self.pendingUnknown) == nil then return end
	if not self:IsEligibleEnvironment(false) then return end

	local now = NowTime()
	local toRemove = {}
	for instID, entry in pairs(self.pendingUnknown) do
		if (now - entry.addedAt) > 15.0 then
			toRemove[#toRemove + 1] = instID
		else
			local aura = LookupUpdatedAura(instID)
			if not aura then
				toRemove[#toRemove + 1] = instID
			else
				local sourceUnit, secSrc = ReadField(aura, "sourceUnit")
				if not secSrc and type(sourceUnit) == "string" and sourceUnit ~= "" then
					toRemove[#toRemove + 1] = instID
					if not IsSelfOrPetUnit(sourceUnit) then
						local caster = self:ResolveUnitTarget(sourceUnit)
						if caster and not (ns.db and ns.db.thankGuildAndFriends == false and caster.isGuildOrFriend) then
							local label = self:FormatBuffLabel(entry.spellId, entry.name)
							if label then
								ns:Debug("resolved pending buff:", caster.displayName or caster.target, entry.name or entry.spellId, "via", sourceUnit)
								local whisper = ns:GetModule("Whisper")
								if whisper and whisper.QueueThank then
									whisper:QueueThank(caster, entry.spellId, label)
								end
							end
						end
					end
				end
			end
		end
	end

	for _, instID in ipairs(toRemove) do
		self.pendingUnknown[instID] = nil
	end
end

function Detector:CheckAllHelpfulDiff(isPostCombat)
	if (InCombatLockdown and InCombatLockdown()) or ns.AreAurasSecret() then return end
	if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return end

	for i = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok or not aura or ns.IsSecret(aura) then break end
		local instID, secInst = ReadField(aura, "auraInstanceID")
		local spellId, secSp = ReadField(aura, "spellId")
		local exp, secExp = ReadField(aura, "expirationTime")
		if not secInst and not secSp and not secExp then
			local isNew = (type(instID) == "number") and (not self.knownInstanceIDs[instID])
			local prevExp = (type(spellId) == "number") and self.knownSpellExp[spellId] or nil
			local curExp = type(exp) == "number" and exp or 0
			local isRefresh = (prevExp ~= nil) and (curExp > (prevExp + 5))
			if isNew or isRefresh then
				self:InspectAura(aura, isPostCombat)
			end
		end
	end
end

function Detector:OnLogin()
	self:SnapshotCurrentAuras()

	if ChatFrame2 and type(ChatFrame2.AddMessage) == "function" and hooksecurefunc and not self.chatHooked then
		self.chatHooked = true
		pcall(hooksecurefunc, ChatFrame2, "AddMessage", function(_, text)
			self:RecordCombatLogLine(text)
		end)
	end

	ns:On("PLAYER_ENTERING_WORLD", function()
		self.pendingUnknown = {}
		self:SnapshotCurrentAuras()
	end)

	ns:On("GROUP_ROSTER_UPDATE", function()
		self.pendingUnknown = {}
		self:SnapshotCurrentAuras()
	end)

	ns:On("PLAYER_TARGET_CHANGED", function()
		self:RetryPendingUnknown()
	end)

	ns:On("UPDATE_MOUSEOVER_UNIT", function()
		self:RetryPendingUnknown()
	end)

	ns:On("PLAYER_SOFT_FRIEND_CHANGED", function()
		self:RetryPendingUnknown()
	end)

	ns:On("NAME_PLATE_UNIT_ADDED", function()
		self:RetryPendingUnknown()
	end)

	ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
		if self:IsEligibleEnvironment(true) then
			self:RecordUnitCast(unit, spellID)
		end
	end)

	ns:On("PLAYER_REGEN_DISABLED", function()
		self.inCombat = true
	end)

	ns:On("PLAYER_REGEN_ENABLED", function()
		self.inCombat = false
		if self:IsEligibleEnvironment(false) and (not ns.db or ns.db.catchCombatBuffs ~= false) then
			self:CheckAllHelpfulDiff(true)
		end
		self:SnapshotCurrentAuras()
	end)

	ns:On("UNIT_AURA", function(_, unit, updateInfo)
		if unit ~= "player" then return end
		if (InCombatLockdown and InCombatLockdown()) or ns.AreAurasSecret() then return end

		if not self:IsEligibleEnvironment(false) then
			self:SnapshotCurrentAuras()
			return
		end

		if type(updateInfo) == "table" and not ns.IsSecret(updateInfo) and updateInfo.isFullUpdate ~= true then
			if type(updateInfo.addedAuras) == "table" and not ns.IsSecret(updateInfo.addedAuras) then
				for _, aura in ipairs(updateInfo.addedAuras) do
					self:InspectAura(aura, false)
					local instID, s1 = ReadField(aura, "auraInstanceID")
					local spellId, s2 = ReadField(aura, "spellId")
					local exp, s3 = ReadField(aura, "expirationTime")
					if not s1 and type(instID) == "number" then
						self.knownInstanceIDs[instID] = true
					end
					if not s2 and type(spellId) == "number" then
						self.knownSpellExp[spellId] = (not s3 and type(exp) == "number") and exp or 0
					end
				end
			end

			if type(updateInfo.updatedAuraInstanceIDs) == "table" and not ns.IsSecret(updateInfo.updatedAuraInstanceIDs) then
				for _, instID in ipairs(updateInfo.updatedAuraInstanceIDs) do
					if ns.IsReadable(instID) and type(instID) == "number" then
						local aura = LookupUpdatedAura(instID)
						if aura then
							local spellId, s2 = ReadField(aura, "spellId")
							local exp, s3 = ReadField(aura, "expirationTime")
							if not s2 and not s3 and type(spellId) == "number" and type(exp) == "number" then
								local prevExp = self.knownSpellExp[spellId] or 0
								if exp > (prevExp + 5) then
									self:InspectAura(aura, false)
								end
								self.knownSpellExp[spellId] = math.max(prevExp, exp)
							end
							self.knownInstanceIDs[instID] = true
						end
					end
				end
			end

			if type(updateInfo.removedAuraInstanceIDs) == "table" and not ns.IsSecret(updateInfo.removedAuraInstanceIDs) then
				for _, instID in ipairs(updateInfo.removedAuraInstanceIDs) do
					if ns.IsReadable(instID) and type(instID) == "number" then
						self.knownInstanceIDs[instID] = nil
						if self.pendingUnknown then
							self.pendingUnknown[instID] = nil
						end
					end
				end
			end
		else
			self:CheckAllHelpfulDiff(false)
			self:SnapshotCurrentAuras()
		end
	end)
end
