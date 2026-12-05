local addonName, ns = ...

local Diag = ns:NewModule("Diag")

-- Records per-pull Rogue combat telemetry (pulls, target changes, player casts,
-- and advice transitions) into RoguePulseDB.combatLog on combat end / /reload.

local MAX_LINES = 900
local Safe = ns.Safe

function Diag:OnInitialize()
	self.session = {}
	self.t0 = nil
	self.ticker = nil
	self.lastSuggestion = nil
	self.lastInRange = nil
	self.pulls = 0
end

function Diag:OnLogin()
	ns:On("PLAYER_REGEN_DISABLED", function()
		self:Start()
	end)

	ns:On("PLAYER_REGEN_ENABLED", function()
		self:Flush()
	end)

	ns:On("PLAYER_LOGOUT", function()
		self:Flush()
	end)

	ns:On("PLAYER_TARGET_CHANGED", function()
		if not self.t0 then return end
		self:Add("TARGET",
			"name=" .. Safe(UnitName("target"), "none"),
			"lvl=" .. Safe(UnitLevel("target"), "?"),
			"type=" .. Safe(UnitCreatureType("target"), "?"),
			"class=" .. Safe(UnitClassification("target"), "?"))
	end)

	ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
		if not self.t0 or unit ~= "player" then return end
		local spellName = ns.GetSpellNameByID(spellID) or "?"
		local pq = ns:GetModule("PriorityQueue")
		self:Add("CAST",
			"spell=" .. spellName,
			"suggested=" .. Safe(pq and pq.current, "none"),
			"match=" .. tostring(pq and pq.current == spellName),
			"range=" .. Safe(pq and pq.currentInRange, "?"))
	end)
end

function Diag:Add(kind, ...)
	if not self.t0 then return end
	local stamp = string.format("%7.2f", GetTime() - self.t0)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = Safe((select(i, ...)), "secret")
	end
	self.session[#self.session + 1] = stamp .. " " .. kind .. " " .. table.concat(parts, " ")
end

function Diag:Start()
	local db = ns.db
	if not db or db.logEnabled == false then
		if self.ticker then
			self.ticker:Cancel()
			self.ticker = nil
		end
		self.t0 = nil
		return
	end

	self:Flush()
	self.t0 = GetTime()
	self.pulls = (self.pulls or 0) + 1
	self.session = {}
	self.lastSuggestion = nil
	self.lastInRange = nil

	local tracker = ns:GetModule("CombatTracker")
	self:Add("PULL", "n=" .. self.pulls,
		"lvl=" .. Safe(UnitLevel("player"), "?"),
		"cp=" .. Safe(tracker and tracker:GetComboPoints(), "?"),
		"stealth=" .. Safe(tracker and tracker:IsStealthed(), "?"),
		"target=" .. Safe(UnitName("target"), "none"))

	if self.ticker then self.ticker:Cancel() end
	self.ticker = C_Timer.NewTicker(0.5, function() self:Tick() end)
end

function Diag:Tick()
	if not self.t0 then return end
	local pq = ns:GetModule("PriorityQueue")
	if not pq then return end

	if pq.current ~= self.lastSuggestion or pq.currentInRange ~= self.lastInRange then
		self.lastSuggestion = pq.current
		self.lastInRange = pq.currentInRange
		local tracker = ns:GetModule("CombatTracker")
		self:Add("NEXT",
			"sug=" .. Safe(pq.current, "none"),
			"status=" .. Safe(pq.status, "none"),
			"cp=" .. Safe(tracker and tracker:GetComboPoints(), "?"),
			"snd=" .. string.format("%.1f", tracker and tracker:GetSliceAndDiceRemaining() or 0),
			"hemo=" .. string.format("%.1f", tracker and tracker:GetHemoRemaining() or 0),
			"rup=" .. string.format("%.1f", tracker and tracker:GetRuptureRemaining() or 0),
			"dm=" .. string.format("%.1f", tracker and tracker:GetDeathMarkRemaining() or 0))
	end
end

function Diag:Flush()
	if not self.t0 then return end
	self:Add("END", "dur=" .. string.format("%.1f", GetTime() - self.t0))

	if self.ticker then
		self.ticker:Cancel()
		self.ticker = nil
	end
	self.t0 = nil

	local db = ns.db
	if db then
		db.combatLog = db.combatLog or {}
		for _, line in ipairs(self.session) do
			db.combatLog[#db.combatLog + 1] = line
		end
		while #db.combatLog > MAX_LINES do
			table.remove(db.combatLog, 1)
		end
		db.logLines = #db.combatLog
	end

	self.session = {}
end
