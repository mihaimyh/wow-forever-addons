local addonName, ns = ...

local Telemetry = ns:NewModule("Telemetry")

-- Tracks player level, XP, Rested XP exhaustion, XP/hour, and ETA to next level.
-- UnitXP, UnitXPMax, UnitLevel, and GetXPExhaustion have no secret restrictions on 16001,
-- though all reads remain guarded with ns.IsReadable for absolute safety.

local EMA_HALF_LIFE_SECONDS = 1200 -- 20-minute half-life for smooth continuous-time EMA
local STATIONARY_PAUSE_SECONDS = 120 -- 2 minutes stationary out of combat -> Idle pause
local MAX_SINGLE_DT_SECONDS = 1800 -- 30-minute safety cap against clock jumps / PC sleep
local WARMUP_SECONDS = 60
local WARMUP_EVENTS = 2
local PERSIST_MAX_OFFLINE_SECONDS = 900 -- 15 minutes: preserve EMA across /reload & short relogs
local MAX_DISPLAY_ETA_SECONDS = 360000 -- 100h cap -> ">99h"
local TELEMETRY_STATE_VERSION = 2

local function WallClock()
	if time then return time() end
	if os and os.time then return os.time() end
	return math.floor(GetTime and GetTime() or 0)
end

local function ReadNumber(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, val = pcall(fn, ...)
	if not ok or not ns.IsReadable(val) or type(val) ~= "number" then return nil end
	return val
end

local function NonNegNumber(val)
	if type(val) ~= "number" or val ~= val or val < 0 or val == math.huge then return 0 end
	return val
end

function Telemetry:OnInitialize()
	self.level = 1
	self.xp = 0
	self.maxXP = 1
	self.restedXP = 0
	self.sessionStartAt = nil
	self.sessionGainedXP = 0
	self.lastXP = nil
	self.lastMaxXP = nil
	self.lastLevel = nil
	self.pendingLevelUp = nil
	self.emaXP = 0
	self.emaElapsed = 0
	self.totalActiveElapsed = 0
	self.xpEvents = 0
	self.pendingActiveDt = 0
	self.lastXPAt = nil
	self.lastActivityAt = nil
	self.isMoving = false
	self.paused = false
	self.pauseReason = nil
	self.segmentStartAt = nil
end

function Telemetry:ComputePauseReason(now)
	now = now or (GetTime and GetTime() or 0)
	if InCombatLockdown and InCombatLockdown() then return nil end
	if IsResting and ns.SafeBool(IsResting) == true then return "Inn" end
	if UnitOnTaxi and ns.SafeBool(UnitOnTaxi, "player") == true then return "Flight" end
	if UnitIsDeadOrGhost and ns.SafeBool(UnitIsDeadOrGhost, "player") == true then return "Dead" end
	if UnitIsAFK and ns.SafeBool(UnitIsAFK, "player") == true then return "AFK" end
	if not self.isMoving and self.lastActivityAt and (now - self.lastActivityAt) >= STATIONARY_PAUSE_SECONDS then
		return "Idle"
	end
	return nil
end

function Telemetry:GetPauseReason()
	return self.pauseReason
end

function Telemetry:IsPaused()
	return self.paused == true
end

function Telemetry:SaveState()
	if not ns.char then return end
	ns.char.telemetry = {
		version = TELEMETRY_STATE_VERSION,
		savedAt = WallClock(),
		emaXP = NonNegNumber(self.emaXP),
		emaElapsed = NonNegNumber(self.emaElapsed),
		totalActiveElapsed = NonNegNumber(self.totalActiveElapsed),
		xpEvents = NonNegNumber(self.xpEvents),
		sessionGainedXP = NonNegNumber(self.sessionGainedXP),
		pendingActiveDt = NonNegNumber(self.pendingActiveDt),
	}
end

function Telemetry:TryRestoreState()
	local saved = ns.char and ns.char.telemetry
	if type(saved) ~= "table" or saved.version ~= TELEMETRY_STATE_VERSION then
		return false
	end
	if type(saved.savedAt) ~= "number" then
		return false
	end
	local offline = WallClock() - saved.savedAt
	if offline < -60 or offline > PERSIST_MAX_OFFLINE_SECONDS then
		return false
	end

	local now = GetTime and GetTime() or 0
	self.emaXP = NonNegNumber(saved.emaXP)
	self.emaElapsed = NonNegNumber(saved.emaElapsed)
	self.totalActiveElapsed = NonNegNumber(saved.totalActiveElapsed)
	self.xpEvents = NonNegNumber(saved.xpEvents)
	self.sessionGainedXP = NonNegNumber(saved.sessionGainedXP)
	self.pendingActiveDt = NonNegNumber(saved.pendingActiveDt)
	self.sessionStartAt = now
	self.lastActivityAt = now
	self.isMoving = false
	self.pendingLevelUp = nil
	self.lastXPAt = (self.xpEvents > 0) and now or nil
	self.lastXP = ReadNumber(UnitXP, "player")
	self.lastMaxXP = ReadNumber(UnitXPMax, "player")
	self.lastLevel = ReadNumber(UnitLevel, "player")

	local reason = self:ComputePauseReason(now)
	self.pauseReason = reason
	self.paused = (reason ~= nil)
	self.segmentStartAt = self.paused and nil or now
	return true
end

function Telemetry:OnLogin()
	if not self:TryRestoreState() then
		self:ResetSession()
	end
	self:Update()

	ns:On("PLAYER_XP_UPDATE", function() self:Update() end)
	ns:On("PLAYER_LEVEL_UP", function(_, newLevel)
		self:Update(tonumber(newLevel))
	end)
	ns:On("UPDATE_EXHAUSTION", function() self:Update() end)
	ns:On("PLAYER_ENTERING_WORLD", function() self:Update() end)

	ns:On("PLAYER_STARTED_MOVING", function() self:NoteActivity(nil, true) end)
	ns:On("PLAYER_STOPPED_MOVING", function() self:NoteActivity(nil, false) end)
	ns:On("UNIT_SPELLCAST_START", function(_, unit)
		if unit == "player" then self:NoteActivity() end
	end)
	ns:On("PLAYER_REGEN_DISABLED", function() self:NoteActivity() end)

	local function OnPauseTransition()
		self:SyncPauseState()
	end
	ns:On("PLAYER_REGEN_ENABLED", OnPauseTransition)
	ns:On("PLAYER_UPDATE_RESTING", OnPauseTransition)
	ns:On("PLAYER_DEAD", OnPauseTransition)
	ns:On("PLAYER_ALIVE", OnPauseTransition)
	ns:On("PLAYER_UNGHOST", OnPauseTransition)
	ns:On("PLAYER_CONTROL_LOST", OnPauseTransition)
	ns:On("PLAYER_CONTROL_GAINED", OnPauseTransition)
	ns:On("PLAYER_FLAGS_CHANGED", OnPauseTransition)

	ns:On("PLAYER_LOGOUT", function()
		self:SyncPauseState()
		self:SaveState()
	end)
end

function Telemetry:ResetSession()
	local now = GetTime and GetTime() or 0
	self.sessionStartAt = now
	self.sessionGainedXP = 0
	self.emaXP = 0
	self.emaElapsed = 0
	self.totalActiveElapsed = 0
	self.xpEvents = 0
	self.pendingActiveDt = 0
	self.lastXPAt = nil
	self.lastActivityAt = now
	self.isMoving = false
	self.pendingLevelUp = nil
	self.lastXP = ReadNumber(UnitXP, "player")
	self.lastMaxXP = ReadNumber(UnitXPMax, "player")
	self.lastLevel = ReadNumber(UnitLevel, "player")

	local reason = self:ComputePauseReason(now)
	self.pauseReason = reason
	self.paused = (reason ~= nil)
	self.segmentStartAt = self.paused and nil or now

	if ns.char then
		ns.char.telemetry = nil
	end
end

function Telemetry:SyncPauseState(now)
	now = now or (GetTime and GetTime() or 0)
	if type(GetUnitSpeed) == "function" then
		local spd = ReadNumber(GetUnitSpeed, "player")
		if spd then
			if spd > 0 then
				self.isMoving = true
				self.lastActivityAt = now
			else
				self.isMoving = false
			end
		end
	end
	if InCombatLockdown and InCombatLockdown() then
		self.lastActivityAt = now
	end

	local reason = self:ComputePauseReason(now)
	if reason ~= nil then
		if not self.paused and self.segmentStartAt then
			local cutoff = (reason == "Idle" and self.lastActivityAt) and math.min(now, self.lastActivityAt) or now
			local dt = cutoff - self.segmentStartAt
			if dt > 0 and dt <= MAX_SINGLE_DT_SECONDS then
				self.pendingActiveDt = (self.pendingActiveDt or 0) + dt
			end
			self.segmentStartAt = nil
		end
		self.paused = true
		self.pauseReason = reason
	else
		if self.paused or not self.segmentStartAt then
			self.segmentStartAt = now
		end
		self.paused = false
		self.pauseReason = nil
	end
end

function Telemetry:NoteActivity(now, movingState)
	now = now or (GetTime and GetTime() or 0)
	-- Flush any prior stationary Idle gap BEFORE advancing lastActivityAt.
	self:SyncPauseState(now)
	if movingState ~= nil then
		self.isMoving = movingState
	end
	self.lastActivityAt = now
	self:SyncPauseState(now)
end

function Telemetry:RecordXPGain(gain, now)
	if not gain or gain <= 0 then return end
	now = now or (GetTime and GetTime() or 0)
	self:SyncPauseState(now)

	local activeDt = self.pendingActiveDt or 0
	if not self.paused and self.segmentStartAt then
		local seg = now - self.segmentStartAt
		if seg > 0 then
			activeDt = activeDt + seg
		end
		self.segmentStartAt = now
	end
	self.pendingActiveDt = 0

	self.lastActivityAt = now
	if self.pauseReason == "Idle" then
		self:SyncPauseState(now)
	end

	self.sessionGainedXP = (self.sessionGainedXP or 0) + gain
	local prevXPAt = self.lastXPAt
	self.lastXPAt = now

	if activeDt > MAX_SINGLE_DT_SECONDS then
		self:SaveState()
		return
	end

	if activeDt <= 0 then
		if (self.totalActiveElapsed or 0) > 0 and prevXPAt and (now - prevXPAt) <= PERSIST_MAX_OFFLINE_SECONDS then
			self.emaXP = (self.emaXP or 0) + gain
			self.xpEvents = (self.xpEvents or 0) + 1
		end
		self:SaveState()
		return
	end

	local decay = 0.5 ^ (activeDt / EMA_HALF_LIFE_SECONDS)
	self.emaXP = ((self.emaXP or 0) * decay) + gain
	self.emaElapsed = ((self.emaElapsed or 0) * decay) + activeDt
	self.totalActiveElapsed = (self.totalActiveElapsed or 0) + activeDt
	self.xpEvents = (self.xpEvents or 0) + 1
	self:SaveState()
end

function Telemetry:Update(overrideLevel)
	local now = GetTime and GetTime() or 0
	self:SyncPauseState(now)

	local unitLvl = ReadNumber(UnitLevel, "player")
	local lvl = overrideLevel or unitLvl or self.level or 1
	local curXP = ReadNumber(UnitXP, "player")
	local maxXP = ReadNumber(UnitXPMax, "player")
	local rested = ReadNumber(GetXPExhaustion) or 0

	if curXP ~= nil and maxXP ~= nil and maxXP > 0 then
		local gain = 0
		if self.lastXP ~= nil and self.lastLevel ~= nil then
			local barFlipped = (self.lastMaxXP ~= nil) and (maxXP ~= self.lastMaxXP or curXP < self.lastXP)
			local levelAdvanced = (lvl > self.lastLevel)

			if levelAdvanced and not barFlipped and self.lastMaxXP and maxXP == self.lastMaxXP and curXP >= self.lastXP then
				-- Ordering B: PLAYER_LEVEL_UP fired before UnitXP/UnitXPMax flipped.
				-- Defer updating lastXP/lastMaxXP/lastLevel until PLAYER_XP_UPDATE brings the new bar.
				self.pendingLevelUp = lvl
			elseif barFlipped and (levelAdvanced or self.pendingLevelUp or curXP < self.lastXP or maxXP > (self.lastMaxXP or 0)) then
				if self.lastMaxXP and self.lastMaxXP >= self.lastXP then
					gain = (self.lastMaxXP - self.lastXP) + curXP
				end
				self.lastLevel = math.max(lvl, self.pendingLevelUp or 0, (self.lastLevel or 1) + 1)
				self.pendingLevelUp = nil
				self.xp = curXP
				self.maxXP = maxXP
				self.lastXP = curXP
				self.lastMaxXP = maxXP
			elseif lvl == self.lastLevel then
				if curXP > self.lastXP then
					gain = curXP - self.lastXP
				end
				self.xp = curXP
				self.maxXP = maxXP
				self.lastXP = curXP
				self.lastMaxXP = maxXP
			else
				self.pendingLevelUp = nil
				self.lastLevel = lvl
				self.xp = curXP
				self.maxXP = maxXP
				self.lastXP = curXP
				self.lastMaxXP = maxXP
			end
		else
			self.lastLevel = lvl
			self.xp = curXP
			self.maxXP = maxXP
			self.lastXP = curXP
			self.lastMaxXP = maxXP
		end

		if gain > 0 then
			self:RecordXPGain(gain, now)
		end
	end

	self.level = self.pendingLevelUp and math.max(lvl, self.pendingLevelUp) or math.max(lvl, self.lastLevel or lvl)
	self.restedXP = math.max(0, rested)
end

function Telemetry:IsMaxLevel()
	if ns.db and ns.db.forceAtMaxLevel then return false end
	return (self.level or 1) >= (ns.MAX_LEVEL or 60)
end

function Telemetry:GetXPProgress()
	if not self.maxXP or self.maxXP <= 0 then return 0 end
	local p = (self.xp or 0) / self.maxXP
	if p < 0 then return 0 end
	if p > 1 then return 1 end
	return p
end

function Telemetry:GetRestedPercent()
	if not self.maxXP or self.maxXP <= 0 then return 0 end
	return math.floor(((self.restedXP or 0) / self.maxXP) * 100 + 0.5)
end

function Telemetry:GetXPPerHour()
	if (self.xpEvents or 0) < WARMUP_EVENTS
		or (self.totalActiveElapsed or 0) < WARMUP_SECONDS
		or (self.emaElapsed or 0) <= 0
		or (self.emaXP or 0) <= 0 then
		return 0
	end
	return math.floor((self.emaXP / self.emaElapsed) * 3600 + 0.5)
end

function Telemetry:GetETASeconds()
	local xph = self:GetXPPerHour()
	if xph <= 0 or not self.maxXP or self.maxXP <= (self.xp or 0) then
		return nil
	end
	local remXP = self.maxXP - (self.xp or 0)
	return math.floor((remXP / xph) * 3600 + 0.5)
end

function Telemetry:FormatCompact(xpBonusPct)
	local bonus = tonumber(xpBonusPct) or 0
	local lvl = self.level or 1
	local progPct = math.floor(self:GetXPProgress() * 100 + 0.5)
	local restedPct = self:GetRestedPercent()
	local xph = self:GetXPPerHour()
	local eta = self:GetETASeconds()

	local parts = {}
	if xph > 0 then
		parts[#parts + 1] = string.format("L%d", lvl)
	else
		parts[#parts + 1] = string.format("Lvl %d (%d%%)", lvl, progPct)
	end
	parts[#parts + 1] = string.format("+%d%% XP", bonus)
	if restedPct > 0 and xph <= 0 then
		parts[#parts + 1] = string.format("Rest %d%%", restedPct)
	end
	if xph >= 1000 then
		parts[#parts + 1] = string.format("%.1fk/h", xph / 1000)
	elseif xph > 0 then
		parts[#parts + 1] = string.format("%d/h", xph)
	end
	if eta and eta > 0 and lvl < (ns.MAX_LEVEL or 60) then
		local etaStr = eta >= MAX_DISPLAY_ETA_SECONDS and ">99h" or ns.UITheme.FmtDuration(eta)
		parts[#parts + 1] = "L" .. tostring(lvl + 1) .. " " .. etaStr
	end
	return table.concat(parts, " • ")
end

function Telemetry:DebugLine()
	return string.format("lvl=%d xp=%d/%d rested=%d%% xph=%d",
		self.level or 0, self.xp or 0, self.maxXP or 0,
		self:GetRestedPercent(), self:GetXPPerHour())
end
