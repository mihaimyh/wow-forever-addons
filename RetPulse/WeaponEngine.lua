local addonName, ns = ...

local WeaponEngine = ns:NewModule("WeaponEngine")

-- Reads the equipped main-hand and turns weapon speed into a seal-pairing hint.
-- Weapon speed never changes the echo cap (always 3): it only decides which seal
-- is the better primary. Nothing here is a recommendation on its own.

function WeaponEngine:OnLogin()
	self:ReadWeapon()

	ns:On("UNIT_INVENTORY_CHANGED", function(_, unit)
		if unit == "player" then self:ReadWeapon() end
	end)
	ns:On("PLAYER_EQUIPMENT_CHANGED", function()
		self:ReadWeapon()
	end)
	ns:On("UNIT_ATTACK_SPEED", function(_, unit)
		if unit == "player" then self:ReadWeapon() end
	end)
	ns:On("SPELLS_CHANGED", function()
		self:RefreshTalents()
	end)
	self:RefreshTalents()
	self:InitWeaponTooltip()
end

local function ParseSpeedFromText(text)
	if type(text) ~= "string" or ns.IsSecret(text) then return nil end
	local speedLabel = (type(SPEED) == "string" and not ns.IsSecret(SPEED) and SPEED ~= "") and SPEED or nil
	local raw
	if speedLabel then
		local escaped = speedLabel:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
		raw = text:match(escaped .. "[^%d]*(%d+[%.%,]%d+)")
	end
	if not raw then
		raw = text:match("[Ss]peed%s+(%d+[%.%,]%d+)")
	end
	if not raw then return nil end
	local val = tonumber((raw:gsub(",", ".")))
	if val and val >= 1.0 and val <= 5.0 then
		return math.floor(val * 100 + 0.5) / 100
	end
	return nil
end

local function ExtractSpeedFromLines(lines)
	if type(lines) ~= "table" or ns.IsSecret(lines) then return nil end
	for _, line in ipairs(lines) do
		if type(line) == "table" and not ns.IsSecret(line) then
			local okR, rightText = pcall(function() return line.rightText end)
			if okR then
				local sp = ParseSpeedFromText(rightText)
				if sp then return sp end
			end
			local okL, leftText = pcall(function() return line.leftText end)
			if okL then
				local sp = ParseSpeedFromText(leftText)
				if sp then return sp end
			end
		end
	end
	return nil
end

local function ReadTooltipWeaponSpeed()
	if InCombatLockdown and InCombatLockdown() then return nil end
	if not C_TooltipInfo or not C_TooltipInfo.GetInventoryItem then return nil end
	local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", 16)
	if not ok or type(data) ~= "table" or ns.IsSecret(data) then return nil end
	return ExtractSpeedFromLines(data.lines)
end

function WeaponEngine:ReadWeapon()
	local ok, itemID = pcall(GetInventoryItemID, "player", 16)
	if ok then
		self.weaponItemID = itemID
	end

	local tracker = ns:GetModule("CombatTracker")
	-- Ensure player seal state is scanned before reading UnitAttackSpeed on login/reload,
	-- because WeaponEngine loads before CombatTracker in the TOC.
	if not InCombatLockdown() and tracker and tracker.RefreshSeal and tracker.activeSeal == nil then
		tracker:RefreshSeal()
	end

	local speedOk, speed = pcall(function()
		return select(1, UnitAttackSpeed("player"))
	end)
	if speedOk and ns.IsReadable(speed) and speed > 0 then
		self.hastedSpeed = speed
	end

	-- Best source out of combat: printed weapon speed from tooltip data, completely
	-- immune to melee haste buffs and Seal of the Crusader (+40% attack speed).
	local tooltipSpeed = ReadTooltipWeaponSpeed()
	if tooltipSpeed then
		self.weaponSpeed = tooltipSpeed
		self.speedItemID = self.weaponItemID
		if ns.db and type(self.weaponItemID) == "number" and not ns.IsSecret(self.weaponItemID) then
			ns.db.weaponSpeedCache = ns.db.weaponSpeedCache or {}
			ns.db.weaponSpeedCache[self.weaponItemID] = self.weaponSpeed
		end
		return
	end

	-- UnitAttackSpeed returns the hasted swing speed (e.g. 2.87s for a 3.30s
	-- weapon under 15% haste like Warchief's Blessing) and becomes secret in
	-- combat. Convert back to the weapon's base speed via GetMeleeHaste() so
	-- haste buffs never downgrade a slow 2H weapon into a faster seal bracket.
	-- Seal of the Crusader also speeds swings by 40% outside GetMeleeHaste():
	-- preserve the already-known base speed for the equipped weapon, or undo 1.4x.
	if speedOk and ns.IsReadable(speed) and speed > 0 then
		local crusaderUp = tracker and tracker.GetActiveSeal and tracker:GetActiveSeal() == ns.SPELLS.SEAL_CRUSADER
		if crusaderUp then
			if self.weaponSpeed and self.speedItemID == self.weaponItemID then
				return
			end
			if ns.db and type(ns.db.weaponSpeedCache) == "table"
				and type(self.weaponItemID) == "number" and not ns.IsSecret(self.weaponItemID) then
				local cached = ns.db.weaponSpeedCache[self.weaponItemID]
				if type(cached) == "number" and cached > 0 then
					self.weaponSpeed = cached
					self.speedItemID = self.weaponItemID
					return
				end
			end
		end

		local baseSpeed = speed
		if GetMeleeHaste then
			local hasteOk, haste = pcall(GetMeleeHaste)
			if hasteOk and ns.IsReadable(haste) and haste > -100 then
				baseSpeed = speed * (1 + haste / 100)
			elseif self.weaponSpeed and self.speedItemID == self.weaponItemID then
				return
			end
		end
		if crusaderUp then
			baseSpeed = baseSpeed * 1.4
		end
		self.weaponSpeed = math.floor(baseSpeed * 100 + 0.5) / 100
		self.speedItemID = self.weaponItemID
		if (not crusaderUp) and ns.db and type(self.weaponItemID) == "number" and not ns.IsSecret(self.weaponItemID) then
			ns.db.weaponSpeedCache = ns.db.weaponSpeedCache or {}
			ns.db.weaponSpeedCache[self.weaponItemID] = self.weaponSpeed
		end
	elseif (not self.weaponSpeed or self.speedItemID ~= self.weaponItemID)
		and ns.db and type(ns.db.weaponSpeedCache) == "table"
		and type(self.weaponItemID) == "number" and not ns.IsSecret(self.weaponItemID) then
		local cached = ns.db.weaponSpeedCache[self.weaponItemID]
		if type(cached) == "number" and cached > 0 then
			self.weaponSpeed = cached
			self.speedItemID = self.weaponItemID
		end
	end
end

function WeaponEngine:RefreshTalents()
	local tracker = ns:GetModule("CombatTracker")

	-- Rank-independent: the talent's own spell is 1310735. A passive talent can
	-- also be invisible to IsSpellKnown, so accept it when the Cooldown Manager
	-- exposes it, and always allow a manual override.
	local known = false
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		local okK, isKnown = pcall(C_SpellBook.IsSpellKnown, 1310735)
		known = okK and not ns.IsSecret(isKnown) and isKnown and true or false
	end
	if not known and tracker and tracker.cdmFrames and #tracker.cdmFrames > 0 then
		known = true
	end
	if ns.db and ns.db.forceUnsealedWrath then
		known = true
	end
	self.hasUnsealedWrath = known

	self.hasSealOfCommand = (tracker and tracker:IsSealAvailable(ns.SPELLS.SEAL_COMMAND))
		or ns.IsSpellKnownByName(ns.SPELLS.SEAL_COMMAND)
end

function WeaponEngine:GetBracketForSpeed(speed)
	if type(speed) ~= "number" or ns.IsSecret(speed) or speed <= 0 then return "unknown" end

	local mode = (ns.db and ns.db.bracketMode) or "video"

	if mode == "video" then
		-- Three brackets from the Unsealed Wrath deep dive, with 0.05s float
		-- tolerance so de-hasting a 2.50s or 3.20s weapon never drifts up a tier.
		if speed <= 2.55 then return "fast" end
		if speed <= 3.25 then return "medium" end
		return "slow"
	end

	-- Two brackets: Icy Veins treats 2.9 and faster as fast, 3.0+ as slow.
	if speed < 2.95 then return "fast" end
	return "slow"
end

function WeaponEngine:GetBracket()
	return self:GetBracketForSpeed(self.weaponSpeed)
end

-- The hint, not the rotation: fast weapons lean Righteousness, slow ones Command.
function WeaponEngine:GetPrimarySealHint()
	local rot = self:GetRotation()
	return rot and rot.primary or nil
end

-- Seal pairs by weapon speed, from the Unsealed Wrath simulations.
-- Every pair is "build N in the primary seal, detonate with 1 in the secondary".
local ROTATIONS, SINGLE_SEAL, FALLBACK
local cachedSpellsVersion

local function EnsureRotationTables()
	if cachedSpellsVersion == ns.spellsVersion and ROTATIONS then
		return ROTATIONS, SINGLE_SEAL, FALLBACK
	end
	cachedSpellsVersion = ns.spellsVersion
	local S = ns.SPELLS
	ROTATIONS = {
		fast   = { primary = S.SEAL_RIGHT, primaryStacks = 3,
		           secondary = S.SEAL_FURY, secondaryStacks = 1 },
		medium = { primary = S.SEAL_RIGHT, primaryStacks = 2,
		           secondary = S.SEAL_COMMAND, secondaryStacks = 1 },
		slow   = { primary = S.SEAL_COMMAND, primaryStacks = 3,
		           secondary = S.SEAL_RIGHT, secondaryStacks = 1 },
	}
	-- Single-seal selections when Unsealed Wrath is not learned (e.g. Level 20-39
	-- leveling with Seal of Command, or Level 60 non-Unsealed-Wrath / Holy Shock).
	SINGLE_SEAL = {
		right   = { primary = S.SEAL_RIGHT, primaryStacks = 3,
		            secondary = nil, secondaryStacks = 1 },
		command = { primary = S.SEAL_COMMAND, primaryStacks = 3,
		            secondary = nil, secondaryStacks = 1 },
	}
	FALLBACK = ROTATIONS.fast
	return ROTATIONS, SINGLE_SEAL, FALLBACK
end

function WeaponEngine:HasSealOfCommand()
	return self.hasSealOfCommand == true
end

function WeaponEngine:GetRotationForSpeed(speed)
	local rotations, singleSeal, fallback = EnsureRotationTables()
	local hasUW = (self.hasUnsealedWrath == true) or (ns.db and ns.db.twistWithoutTalent == true)

	-- Without Seal of Command (levels 1-19 or untalented), Righteousness is primary
	-- (and if Unsealed Wrath / twistWithoutTalent is active, twists with Fury).
	if not self:HasSealOfCommand() then
		return hasUW and fallback or singleSeal.right
	end

	-- With Seal of Command but WITHOUT Unsealed Wrath (levels 20-39 leveling or
	-- non-UW builds): no echoes exist to justify the 2x SoR -> 1x SoC medium twist,
	-- so two-handed weapons (>= 2.6s in default mode, >= 3.0s in Icy mode) stay on
	-- Seal of Command while fast 1H weapons stay on Seal of Righteousness.
	local bracket = self:GetBracketForSpeed(speed)
	if not hasUW then
		if bracket == "fast" then
			return singleSeal.right
		end
		return singleSeal.command
	end

	return rotations[bracket] or fallback
end

function WeaponEngine:GetRotation()
	return self:GetRotationForSpeed(self.weaponSpeed)
end

local PALADIN_MELEE_SUBCLASSES = {
	[0] = true, -- Axe1H
	[1] = true, -- Axe2H
	[4] = true, -- Mace1H
	[5] = true, -- Mace2H
	[6] = true, -- Polearm
	[7] = true, -- Sword1H
	[8] = true, -- Sword2H
}

local REJECTED_EQUIP_LOCS = {
	INVTYPE_WEAPONOFFHAND = true,
	INVTYPE_RANGED        = true,
	INVTYPE_RANGEDRIGHT   = true,
	INVTYPE_THROWN        = true,
}

local BRACKET_META = {
	slow   = { label = "Slow",   r = 1.00, g = 0.85, b = 0.45 },
	medium = { label = "Medium", r = 0.95, g = 0.90, b = 0.75 },
	fast   = { label = "Fast",   r = 0.72, g = 0.88, b = 1.00 },
}

function WeaponEngine:FormatWeaponTooltipHint(speed)
	local bracket = self:GetBracketForSpeed(speed)
	local meta = BRACKET_META[bracket]
	if not meta then return nil end

	local rotation = self:GetRotationForSpeed(speed)
	if not rotation or not rotation.primary then return nil end

	local sealText
	if rotation.secondary then
		sealText = string.format("%dx %s -> %dx %s",
			rotation.primaryStacks or 3,
			ns.FormatShortSealName(rotation.primary),
			rotation.secondaryStacks or 1,
			ns.FormatShortSealName(rotation.secondary))
	else
		sealText = rotation.primary
	end

	local rightText = string.format("%s (%.2f) - %s", meta.label, speed, sealText)
	return rightText, meta.r, meta.g, meta.b
end

local function IsUsableTooltip(tooltip)
	if not tooltip or ns.IsSecret(tooltip) or type(tooltip) ~= "table" then return false end
	if type(tooltip.IsForbidden) == "function" then
		local okF, forbidden = pcall(tooltip.IsForbidden, tooltip)
		if not okF or ns.IsSecret(forbidden) or forbidden then return false end
	end
	return type(tooltip.AddDoubleLine) == "function"
end

local function ResolveTooltipItemIdentifier(tooltip, data)
	if type(data) == "table" and not ns.IsSecret(data) then
		local okId, itemId = pcall(function() return data.id end)
		if okId and type(itemId) == "number" and not ns.IsSecret(itemId) and itemId > 0 then
			return itemId
		end
	end
	if type(tooltip.GetItem) == "function" then
		local okI, _, itemLink = pcall(tooltip.GetItem, tooltip)
		if okI and type(itemLink) == "string" and not ns.IsSecret(itemLink) and itemLink ~= "" then
			return itemLink
		end
	end
	return nil
end

local function IsPaladinMeleeWeapon(itemIdentifier)
	local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
	if type(fn) ~= "function" then return false end
	local ok, _, _, _, itemEquipLoc, _, classID, subClassID = pcall(fn, itemIdentifier)
	if not ok then return false end
	if not ns.IsReadable(classID) or classID ~= 2 then return false end
	if not ns.IsReadable(subClassID) or not PALADIN_MELEE_SUBCLASSES[subClassID] then return false end
	if ns.IsReadable(itemEquipLoc) and type(itemEquipLoc) == "string" and REJECTED_EQUIP_LOCS[itemEquipLoc] then
		return false
	end
	return true
end

local function ExtractSpeedFromTooltipFontStrings(tooltip)
	if type(tooltip.GetName) ~= "function" or type(tooltip.NumLines) ~= "function" then return nil end
	local okN, tipName = pcall(tooltip.GetName, tooltip)
	local okL, numLines = pcall(tooltip.NumLines, tooltip)
	if not okN or type(tipName) ~= "string" or ns.IsSecret(tipName) or tipName == "" then return nil end
	if not okL or type(numLines) ~= "number" or ns.IsSecret(numLines) or numLines <= 0 then return nil end

	for i = 1, numLines do
		for _, side in ipairs({ "TextRight", "TextLeft" }) do
			local region = _G and _G[tipName .. side .. i]
			if region and type(region.GetText) == "function" then
				local okT, text = pcall(region.GetText, region)
				if okT then
					local sp = ParseSpeedFromText(text)
					if sp then return sp end
				end
			end
		end
	end
	return nil
end

function WeaponEngine:ApplyWeaponTooltipHint(tooltip, data)
	local db = ns.db
	if not ns.IsPaladin or not db or not db.enabled or db.weaponTooltipHint == false then return end
	if not IsUsableTooltip(tooltip) then return end

	local itemIdentifier = ResolveTooltipItemIdentifier(tooltip, data)
	if not itemIdentifier or not IsPaladinMeleeWeapon(itemIdentifier) then return end

	local speed
	if type(data) == "table" and not ns.IsSecret(data) then
		local okLines, lines = pcall(function() return data.lines end)
		if okLines then
			speed = ExtractSpeedFromLines(lines)
		end
	end
	if not speed then
		speed = ExtractSpeedFromTooltipFontStrings(tooltip)
	end
	if not speed then return end

	local rightText, r, g, b = self:FormatWeaponTooltipHint(speed)
	if not rightText then return end

	pcall(tooltip.AddDoubleLine, tooltip, addonName, rightText, 0.784, 0.643, 0.290, r, g, b)
end

function WeaponEngine:InitWeaponTooltip()
	if self.tooltipHooked then return end
	self.tooltipHooked = true

	if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
		and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item ~= nil then
		pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
			self:ApplyWeaponTooltipHint(tooltip, data)
		end)
	elseif GameTooltip and type(GameTooltip.HookScript) == "function" then
		pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tooltip)
			self:ApplyWeaponTooltipHint(tooltip, nil)
		end)
	end
end

function WeaponEngine:DebugLine()
	local rotation = self:GetRotation()
	local speed = self.weaponSpeed
	if speed == nil or ns.IsSecret(speed) then
		speed = "?"
	else
		speed = string.format("%.2f", speed)
	end
	return string.format("wpn speed=%s bracket=%s mode=%s uw=%s soc=%s pair=%s/%d+%s",
		speed,
		tostring(self:GetBracket()),
		tostring(ns.db and ns.db.bracketMode),
		tostring(self.hasUnsealedWrath),
		tostring(self.hasSealOfCommand),
		tostring(rotation and rotation.primary),
		rotation and rotation.primaryStacks or 0,
		tostring(rotation and rotation.secondary))
end
