local addonName, ns = ...

-------------------------------------------------------------------------------
-- PulseCore — Shared WoW: Forever (Interface 16001) core utilities
-- Embedded into each addon's private namespace (`local addonName, ns = ...`).
-- Zero globals; safe against Midnight/Forever secret values & combat lockdown.
-------------------------------------------------------------------------------
ns.addonName = addonName
ns.IsForever = WOW_PROJECT_ID == (WOW_PROJECT_CAMELOT or 18)

function ns.ApplyDefaults(db, defaults)
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if type(db[k]) ~= "table" then db[k] = {} end
			ns.ApplyDefaults(db[k], v)
		elseif db[k] == nil then
			db[k] = v
		end
	end
	return db
end

function ns.ClampScale(value, minVal, maxVal)
	if not value then return nil end
	local lo = minVal or 0.5
	local hi = maxVal or 2.0
	if value < lo then return lo end
	if value > hi then return hi end
	return value
end

-------------------------------------------------------------------------------
-- Secret-value & unit safety (Forever 16001)
-------------------------------------------------------------------------------
-- Supports both `ns.IsSecret(v)` and `ns:IsSecret(v)`.
function ns.IsSecret(a, b)
	local value = (a == ns) and b or a
	if value == nil then return false end
	if issecretvalue ~= nil and issecretvalue(value) then return true end
	if issecrettable ~= nil and issecrettable(value) then return true end
	return false
end

-- True only when a value can be used for arithmetic, comparisons, and table keys.
function ns.IsReadable(value)
	if value == nil then return false end
	if ns.IsSecret(value) then return false end
	local t = type(value)
	return t == "number" or t == "string" or t == "boolean"
end

function ns.AreAurasSecret()
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
		if ok and not ns.IsSecret(secret) and secret == true then
			return true
		end
	end
	return false
end

function ns.SafeBool(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, val = pcall(fn, ...)
	if not ok or not ns.IsReadable(val) then return nil end
	return val and true or false
end

-- Debug-friendly tostring that never throws on secret values.
function ns.Safe(value, fallback)
	if value == nil then return fallback end
	if ns.IsSecret(value) then return "secret" end
	if type(value) == "table" then return "table" end
	return tostring(value)
end

function ns.SafeUnitGUID(unit)
	if not unit or not UnitGUID then return nil end
	local ok, guid = pcall(UnitGUID, unit)
	if ok and ns.IsReadable(guid) and type(guid) == "string" and guid ~= "" then
		return guid
	end
	return nil
end

function ns.SafeUnitName(unit)
	if not unit or not UnitName then return nil end
	local ok, name = pcall(UnitName, unit)
	if ok and ns.IsReadable(name) and type(name) == "string" and name ~= "" then
		return name
	end
	return nil
end

function ns.SafeUnitClass(unit)
	if not unit or not UnitClass then return nil end
	local ok, localized, file = pcall(UnitClass, unit)
	if not ok then return nil end
	if type(file) == "string" and not ns.IsSecret(file) and file ~= "" then
		return file
	end
	if file == nil and type(localized) == "string" and not ns.IsSecret(localized) and localized ~= "" then
		return localized
	end
	return nil
end

function ns.GetClassColorRGB(classToken, allowSecret)
	local isSecretToken = ns.IsSecret(classToken)
	if not isSecretToken and (type(classToken) ~= "string" or classToken == "") then
		return false
	end

	local function ValidChannel(v)
		if allowSecret and ns.IsSecret(v) then return true end
		return ns.IsReadable(v) and type(v) == "number"
	end

	local r, g, b
	if C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
		local okColor, color = pcall(C_ClassColor.GetClassColor, classToken)
		if okColor and type(color) == "table" then
			if type(color.GetRGB) == "function" then
				local okRGB, cr, cg, cb = pcall(color.GetRGB, color)
				if okRGB then r, g, b = cr, cg, cb end
			end
			if not ValidChannel(r) or not ValidChannel(g) or not ValidChannel(b) then
				r, g, b = color.r, color.g, color.b
			end
		end
	end

	if not isSecretToken and (not ValidChannel(r) or not ValidChannel(g) or not ValidChannel(b))
		and type(RAID_CLASS_COLORS) == "table" then
		local color = RAID_CLASS_COLORS[classToken]
		if type(color) == "table" then
			if type(color.GetRGB) == "function" then
				local okRGB, cr, cg, cb = pcall(color.GetRGB, color)
				if okRGB then r, g, b = cr, cg, cb end
			end
			if not ValidChannel(r) or not ValidChannel(g) or not ValidChannel(b) then
				r, g, b = color.r, color.g, color.b
			end
		end
	end

	if not ValidChannel(r) or not ValidChannel(g) or not ValidChannel(b) then
		return false
	end
	return true, r, g, b
end

-------------------------------------------------------------------------------
-- Forever surname-aware player-name & group helpers
-------------------------------------------------------------------------------
function ns.NormalizePlayerName(name)
	if type(name) ~= "string" or ns.IsSecret(name) then return nil end
	local stripped = name:gsub("%s*%(%*%)$", ""):gsub("%s*%-.+$", "")
	if strtrim then
		stripped = strtrim(stripped)
	else
		stripped = stripped:gsub("^%s+", ""):gsub("%s+$", "")
	end
	if stripped == "" or stripped == "Unknown" or (UNKNOWNOBJECT and stripped == UNKNOWNOBJECT) then
		return nil
	end
	return stripped
end

function ns.SplitPlayerName(name)
	local full = ns.NormalizePlayerName(name)
	if not full then return nil, nil, nil end
	local first, last = full:match("^(%S+)%s+(.+)$")
	if first then
		return full, first, last
	end
	return full, full, nil
end

function ns.GetPlayerNameKeys(name)
	local full, first = ns.SplitPlayerName(name)
	if not full then return {} end
	if first and first ~= full then
		return { full, first }
	end
	return { full }
end

function ns.SamePlayerName(a, b)
	local na = ns.NormalizePlayerName(a)
	local nb = ns.NormalizePlayerName(b)
	if not na or not nb then return false end
	if na == nb then return true end
	return na:sub(1, #nb + 1) == (nb .. " ") or nb:sub(1, #na + 1) == (na .. " ")
end

function ns.SafeNormalizedUnitName(unit)
	return ns.NormalizePlayerName(ns.SafeUnitName(unit))
end

function ns.ForEachGroupUnit(fn)
	if type(fn) ~= "function" or ns.SafeBool(IsInGroup) ~= true then return nil end
	local inRaid = ns.SafeBool(IsInRaid) == true
	local total = GetNumGroupMembers and GetNumGroupMembers() or 0
	local prefix = inRaid and "raid" or "party"
	local maxUnits = inRaid and math.min(total, 40) or math.min(total, 4)
	for idx = 1, maxUnits do
		local a, b, c, d = fn(prefix .. idx, idx)
		if a ~= nil then
			return a, b, c, d
		end
	end
	return nil
end

-------------------------------------------------------------------------------
-- Spell & proc-safe helpers
-------------------------------------------------------------------------------
function ns.GetSpellNameByID(spellID)
	if type(spellID) ~= "number" or ns.IsSecret(spellID) then return nil end
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
		if ok and type(info) == "table" then
			local name = info.name
			if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then
				return name
			end
		end
	end
	if C_Spell and C_Spell.GetSpellName then
		local ok, name = pcall(C_Spell.GetSpellName, spellID)
		if ok and type(name) == "string" and name ~= "" and not ns.IsSecret(name) then
			return name
		end
	end
	return nil
end

-- Resolves by name so every spell rank counts as known.
function ns.IsSpellKnownByName(name)
	if not name then return false end
	if not (C_Spell and C_Spell.GetSpellIDForSpellIdentifier and C_SpellBook and C_SpellBook.IsSpellKnown) then
		return false
	end
	local okId, id = pcall(C_Spell.GetSpellIDForSpellIdentifier, name)
	if not okId or type(id) ~= "number" or ns.IsSecret(id) then return false end
	local okK, known = pcall(C_SpellBook.IsSpellKnown, id)
	if not okK or ns.IsSecret(known) then return false end
	return known and true or false
end

-- Triggered melee proc spell IDs that share the Seal buff's name and fire
-- UNIT_SPELLCAST_SUCCEEDED on swing procs (e.g. Seal of Command 20424).
ns.SEAL_PROC_SPELL_IDS = {
	[20424] = true, [20944] = true, [20945] = true, [20946] = true, [20947] = true, [27172] = true, -- Seal of Command
	[25742] = true, -- Seal of Righteousness
	[20170] = true, -- Seal of Justice
	[20167] = true, [20333] = true, [20334] = true, [20340] = true, [27161] = true, -- Seal of Light
	[20168] = true, [20350] = true, [20351] = true, [27167] = true, -- Seal of Wisdom
}

-- True only for actual player-cast spells, never triggered proc casts that
-- happen to share the same localized spell name.
function ns.IsPlayerSpellCast(spellID, name, extraProcIDs)
	if type(name) ~= "string" or name == "" then return false end
	if type(spellID) == "number" and not ns.IsSecret(spellID) then
		if ns.SEAL_PROC_SPELL_IDS[spellID] then return false end
		if extraProcIDs and extraProcIDs[spellID] then return false end
		if C_SpellBook and C_SpellBook.IsSpellKnown and ns.IsSpellKnownByName(name) then
			local okK, known = pcall(C_SpellBook.IsSpellKnown, spellID)
			local isKnown = okK and ns.IsReadable(known) and known == true
			if not isKnown and C_SpellBook.IsSpellKnownOrInSpellBook then
				local okB, inBook = pcall(C_SpellBook.IsSpellKnownOrInSpellBook, spellID)
				isKnown = okB and ns.IsReadable(inBook) and inBook == true
			end
			if okK and ns.IsReadable(known) and not isKnown then
				return false
			end
		end
	end
	return true
end

-- True only for actual player Seal buff casts, never triggered melee proc casts.
function ns.IsSealBuffCast(spellID, name)
	if type(name) ~= "string" or name == "" then return false end
	local isSeal
	if type(ns.IsSealName) == "function" then
		isSeal = ns.IsSealName(name)
	elseif type(ns.SEAL_NAMES) == "table" and next(ns.SEAL_NAMES) ~= nil then
		isSeal = (ns.SEAL_NAMES[name] == true)
	else
		isSeal = (name:find("^Seal of ") ~= nil)
	end
	if not isSeal then return false end
	return ns.IsPlayerSpellCast(spellID, name)
end

-------------------------------------------------------------------------------
-- Logging & Error recording
-------------------------------------------------------------------------------
function ns:Print(...)
	local count = select("#", ...)
	local parts = {}
	for i = 1, count do
		local v = select(i, ...)
		parts[i] = ns.IsSecret(v) and "SECRET" or tostring(v)
	end
	local line = table.concat(parts, " ")
	local hex = ns.printColor or "c8a44a"
	print("|cff" .. hex .. tostring(ns.addonName or addonName) .. "|r:", line)
	if type(ns._onPrintLine) == "function" then
		ns._onPrintLine(line)
	end
end

function ns:RecordError(where, err)
	if ns.db then
		ns.db.lastError = tostring(where) .. ": " .. tostring(err) .. " @ " .. tostring(date("%H:%M:%S"))
	end
	if type(ns._onErrorRecorded) == "function" then
		pcall(ns._onErrorRecorded, where, err)
	end
end

-------------------------------------------------------------------------------
-- Event dispatcher (many handlers per event, one frame) & Out-of-Combat queue
-------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}
local blockedEvents = {}

function ns:On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
		if not ok then
			blockedEvents[event] = true
			ns:Print("|cffff5555event blocked on this client|r", event)
		end
	end
	table.insert(handlers[event], fn)
end

function ns:IsEventBlocked(event)
	return blockedEvents[event] == true
end

function ns:Off(event, fn)
	local list = handlers[event]
	if not list then return end
	for i = #list, 1, -1 do
		if list[i] == fn then table.remove(list, i) end
	end
	if #list == 0 then
		handlers[event] = nil
		pcall(eventFrame.UnregisterEvent, eventFrame, event)
	end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if not list then return end
	if ns.safeEvents then
		for i = 1, #list do
			local ok, err = pcall(list[i], event, ...)
			if not ok then
				ns:Print("|cffff5555" .. tostring(event) .. "|r", err)
				ns:RecordError(event, err)
			end
		end
	else
		for _, fn in ipairs(list) do
			fn(event, ...)
		end
	end
end)

local outOfCombatQueue = {}

function ns:RunOutOfCombat(fn)
	if InCombatLockdown and InCombatLockdown() then
		table.insert(outOfCombatQueue, fn)
	else
		fn()
	end
end

ns:On("PLAYER_REGEN_ENABLED", function()
	local queue = outOfCombatQueue
	outOfCombatQueue = {}
	for _, fn in ipairs(queue) do fn() end
end)

-------------------------------------------------------------------------------
-- Module registry & lifecycle
-------------------------------------------------------------------------------
ns.modules = ns.modules or {}

function ns:NewModule(name)
	local module = { name = name }
	ns.modules[name] = module
	table.insert(ns.modules, module)
	return module
end

function ns:GetModule(name)
	return ns.modules[name]
end

function ns:InitModules(hookName, printErrors)
	for _, module in ipairs(ns.modules) do
		local fn = module[hookName]
		if type(fn) == "function" then
			local ok, err = pcall(fn, module)
			if not ok then
				if printErrors then
					ns:Print("|cffff5555" .. module.name .. ":" .. hookName .. "|r", err)
				end
				ns:RecordError(module.name .. ":" .. hookName, err)
			end
		end
	end
end
