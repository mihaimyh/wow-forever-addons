local addonName, ns = ...

local Trace = ns:NewModule("Trace")

-- Flight recorder for RoguePulse: captures discrete events, periodic snapshots,
-- and one-shot deep dumps into RoguePulseDB.traceLog / RoguePulseDB.dump.

local MAX_LINES = 4000
local SAMPLE_COMBAT = 0.5
local SAMPLE_IDLE = 2.0

local Safe = ns.Safe

function Trace:OnInitialize()
	self.buffer = {}
	self.enabled = false
	self.ticker = nil
	self.lastVisible = nil
end

function Trace:OnLogin()
	ns:On("PLAYER_REGEN_DISABLED", function() self:Record("COMBAT", "start") end)
	ns:On("PLAYER_REGEN_ENABLED", function() self:Record("COMBAT", "end") end)

	ns:On("PLAYER_TARGET_CHANGED", function()
		self:Record("TARGET",
			"name=" .. Safe(UnitName("target"), "none"),
			"exists=" .. Safe(UnitExists("target"), "?"),
			"hostile=" .. Safe(UnitCanAttack("player", "target"), "?"))
	end)

	ns:On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
		if unit ~= "player" then return end
		local name = ns.GetSpellNameByID(spellID) or "?"
		self:Record("EVENT", "CAST", "spell=" .. name, "id=" .. Safe(spellID, "?"))
	end)

	ns:On("PLAYER_LOGOUT", function()
		self:Flush()
	end)

	if ns.db and ns.db.traceEnabled then
		self:Start()
	end
end

function Trace:Record(kind, ...)
	if not self.enabled then return end
	local parts = { string.format("%8.2f", GetTime()), kind }
	for i = 1, select("#", ...) do
		parts[#parts + 1] = Safe((select(i, ...)), "?")
	end
	self.buffer[#self.buffer + 1] = table.concat(parts, " ")
end

function Trace:Sample()
	local ui = ns:GetModule("UI")
	local tracker = ns:GetModule("CombatTracker")
	local queue = ns:GetModule("PriorityQueue")
	local fx = ns:GetModule("FX")

	local line = { "STATE" }
	if ui and ui.DebugLine then line[#line + 1] = ui:DebugLine() end
	if tracker and tracker.DebugState then line[#line + 1] = tracker:DebugState() end
	if queue and queue.DebugState then line[#line + 1] = queue:DebugState() end
	if fx and fx.DebugLine then line[#line + 1] = fx:DebugLine() end

	self:Record(table.concat(line, " | "))
end

function Trace:Start()
	if self.enabled then return end
	self.enabled = true
	self.lastSampleAt = 0
	self.ticker = C_Timer.NewTicker(SAMPLE_COMBAT, function()
		local now = GetTime()
		local interval = InCombatLockdown() and SAMPLE_COMBAT or SAMPLE_IDLE
		if (now - (self.lastSampleAt or 0)) < (interval - 0.05) then return end
		self.lastSampleAt = now
		self:Sample()
	end)
	self:Record("TRACE", "started")
end

function Trace:Stop()
	if not self.enabled then return end
	self:Record("TRACE", "stopped")
	self.enabled = false
	if self.ticker then
		self.ticker:Cancel()
		self.ticker = nil
	end
	self:Flush()
end

function Trace:Flush()
	local db = ns.db
	if not db then return end

	db.traceLog = db.traceLog or {}
	for _, line in ipairs(self.buffer) do
		db.traceLog[#db.traceLog + 1] = line
	end
	while #db.traceLog > MAX_LINES do
		table.remove(db.traceLog, 1)
	end
	db.traceLines = #db.traceLog
	self.buffer = {}
end

function Trace:Clear()
	if ns.db then
		ns.db.traceLog = {}
		ns.db.traceLines = 0
	end
	self.buffer = {}
end

function Trace:Dump()
	local out = {}
	local function add(section, ...)
		out[#out + 1] = "[" .. section .. "]"
		for i = 1, select("#", ...) do
			out[#out + 1] = Safe((select(i, ...)), "?")
		end
	end

	local db = ns.db or {}
	for key, value in pairs(db) do
		if key ~= "traceLog" and key ~= "combatLog" and key ~= "debugLog" then
			out[#out + 1] = "db." .. key .. " = " .. Safe(value, "nil")
		end
	end

	local ui = ns:GetModule("UI")
	local tracker = ns:GetModule("CombatTracker")
	local queue = ns:GetModule("PriorityQueue")
	local fx = ns:GetModule("FX")

	add("ui", (ui and ui.DebugLine and ui:DebugLine()) or "missing")
	add("tracker", (tracker and tracker.DebugState and tracker:DebugState()) or "missing")
	add("queue", (queue and queue.DebugState and queue:DebugState()) or "missing")
	add("fx", (fx and fx.DebugLine and fx:DebugLine()) or "missing")

	if ns.db then
		ns.db.dump = out
		ns.db.dumpAt = date and date("%Y-%m-%d %H:%M:%S") or "?"
	end
	ns:Print("dump written:", #out, "lines")
end
