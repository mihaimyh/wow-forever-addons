local addonName, ns = ...

local Whisper = ns:NewModule("Whisper")

-------------------------------------------------------------------------------
-- ThankPulse Whisper — Batching, per-player cooldowns, and safe WHISPER send
-------------------------------------------------------------------------------

local function NowTime()
	return GetTime and GetTime() or 0
end

function Whisper:OnInitialize()
	self.pending = {}
	self.lastThankedAt = {}
	self.lastSent = nil
end

function Whisper:IsOnCooldown(casterKey, now)
	if not casterKey then return false end
	local cd = (ns.db and tonumber(ns.db.cooldownSeconds)) or 0
	if cd <= 0 then return false end
	local prev = self.lastThankedAt[casterKey]
	if type(prev) ~= "number" then return false end
	return ((now or NowTime()) - prev) < cd
end

function Whisper:ClearCooldowns()
	self.lastThankedAt = {}
	self.pending = {}
end

function Whisper:QueueThank(caster, spellId, buffLabel)
	if not caster or type(caster.target) ~= "string" or caster.target == "" then return end
	if type(buffLabel) ~= "string" or buffLabel == "" then return end

	local myName = ns.SafeUnitName and ns.SafeUnitName("player")
	if myName and ns.SamePlayerName and ns.SamePlayerName(caster.displayName or caster.target, myName) then
		return
	end

	local now = NowTime()
	if self:IsOnCooldown(caster.key, now) then
		ns:Debug("cooldown active for", caster.displayName or caster.target)
		return
	end

	local batch = self.pending[caster.key]
	if not batch then
		batch = {
			caster = caster,
			buffs = {},
			seenSpell = {},
			scheduled = false,
		}
		self.pending[caster.key] = batch
	end

	local dedupeKey = (type(spellId) == "number") and spellId or buffLabel
	if not batch.seenSpell[dedupeKey] then
		batch.seenSpell[dedupeKey] = true
		batch.buffs[#batch.buffs + 1] = buffLabel
	end

	local delay = (ns.db and tonumber(ns.db.batchSeconds)) or 2.0
	if delay <= 0 or not C_Timer or not C_Timer.After then
		self:Flush(caster.key)
	elseif not batch.scheduled then
		batch.scheduled = true
		local key = caster.key
		C_Timer.After(delay, function()
			self:Flush(key)
		end)
	end
end

function Whisper:Flush(casterKey)
	local batch = self.pending[casterKey]
	if not batch then return end
	self.pending[casterKey] = nil

	local det = ns:GetModule("Detector")
	if det and det.IsEligibleEnvironment then
		local eligible, reason = det:IsEligibleEnvironment(false)
		if not eligible then
			ns:Debug("dropped batch (not eligible):", reason)
			return
		end
	end

	local now = NowTime()
	if self:IsOnCooldown(casterKey, now) then
		return
	end

	local msg = ns.FormatThankMessage(batch.buffs, nil, nil, batch.caster.displayName or batch.caster.target)
	if type(msg) ~= "string" or msg == "" then return end

	self:SendWhisper(batch.caster.target, msg, casterKey, batch.caster.displayName, false)
end

function Whisper:SendWhisper(target, msg, casterKey, displayName, allowSelf)
	if type(target) ~= "string" or target == "" or type(msg) ~= "string" or msg == "" then
		return false
	end

	if not allowSelf then
		local myName = ns.SafeUnitName and ns.SafeUnitName("player")
		if myName and ns.SamePlayerName and ns.SamePlayerName(displayName or target, myName) then
			return false
		end
	end

	local ok, err = false, "SendChatMessage unavailable"
	if C_ChatInfo and C_ChatInfo.SendChatMessage then
		ok, err = pcall(C_ChatInfo.SendChatMessage, msg, "WHISPER", nil, target)
	elseif SendChatMessage then
		ok, err = pcall(SendChatMessage, msg, "WHISPER", nil, target)
	end

	if not ok then
		ns:RecordError("SendWhisper", err)
		ns:Debug("whisper failed:", err)
		return false
	end

	local now = NowTime()
	if casterKey and not allowSelf then
		self.lastThankedAt[casterKey] = now
	end
	self.lastSent = {
		target = target,
		message = msg,
		at = now,
	}

	if ns.db and (ns.db.whisperEcho == true or ns.db.debug == true) then
		ns:Print(string.format("Whispered %s: %s", displayName or target, msg))
	end
	return true
end
