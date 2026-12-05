local addonName, ns = ...

local Talents = ns:NewModule("Talents")

-- RoguePulse Talent Advisor for WoW: Forever (16001).
-- Hooks PlayerSpellsFrame.TalentsFrame (zero taint, read-only) and attaches
-- clearly branded "RGP NEXT" / "RGP X/Y" badges on the LEFT side of talent nodes
-- so they never overlap with Zygor's TOPRIGHT icon.

local ACCENT = { 1.00, 0.96, 0.41 }
local READY  = { 0.62, 1.00, 0.32 }
local DONE   = { 0.38, 0.85, 0.52 }
local DARK   = { 0.04, 0.04, 0.06 }
local DONE_TEXT = "RGP |TInterface\\RaidFrame\\ReadyCheck-Ready:10:10|t"

local function Repeat(name, n, into)
	for _ = 1, n do into[#into + 1] = name end
end

local function BuildPveOrder()
	local t = {}
	Repeat("Opportunity", 5, t)
	Repeat("Sleight of Hand", 2, t)
	Repeat("Initiative", 3, t)
	Repeat("Ghostly Strike", 1, t)
	Repeat("Elusiveness", 2, t)
	Repeat("Serrated Blades", 3, t)
	Repeat("Preparation", 1, t)
	Repeat("Dirty Deeds", 2, t)
	Repeat("Hemorrhage", 1, t)
	Repeat("Deadliness", 5, t)
	Repeat("Boot Knife", 5, t)
	Repeat("Death Mark", 1, t) -- 31 Subtlety
	Repeat("Malice", 5, t)
	Repeat("Murder", 2, t)
	Repeat("Ruthlessness", 3, t)
	Repeat("Relentless Strikes", 1, t)
	Repeat("Lethality", 1, t) -- 12 Assassination
	Repeat("Improved Gouge", 3, t)
	Repeat("Precision", 5, t) -- 8 Combat (51 total)
	return t
end

local function BuildPvpOrder()
	local t = {}
	Repeat("Master of Deception", 5, t)
	Repeat("Camouflage", 5, t)
	Repeat("Elusiveness", 2, t)
	Repeat("Serrated Blades", 3, t)
	Repeat("Ghostly Strike", 1, t)
	Repeat("Preparation", 1, t)
	Repeat("Dirty Deeds", 2, t)
	Repeat("Hemorrhage", 1, t)
	Repeat("Deadliness", 5, t)
	Repeat("Premeditation", 1, t)
	Repeat("Sleight of Hand", 1, t) -- 27 Subtlety
	Repeat("Improved Gouge", 3, t) -- 3 Combat
	Repeat("Malice", 5, t)
	Repeat("Ruthlessness", 3, t)
	Repeat("Murder", 2, t)
	Repeat("Relentless Strikes", 1, t)
	Repeat("Lethality", 5, t)
	Repeat("Improved Poisons", 4, t)
	Repeat("Cold Blood", 1, t) -- 21 Assassination (51 total)
	return t
end

local function BuildLevelingOrder()
	local t = {}
	Repeat("Remorseless Attacks", 2, t)
	Repeat("Malice", 5, t)
	Repeat("Camouflage", 5, t)
	Repeat("Opportunity", 5, t)
	Repeat("Ghostly Strike", 1, t)
	Repeat("Elusiveness", 2, t)
	Repeat("Serrated Blades", 3, t)
	Repeat("Preparation", 1, t)
	Repeat("Dirty Deeds", 2, t)
	Repeat("Hemorrhage", 1, t)
	Repeat("Deadliness", 5, t)
	Repeat("Boot Knife", 5, t)
	Repeat("Death Mark", 1, t)
	Repeat("Ruthlessness", 3, t)
	Repeat("Relentless Strikes", 1, t)
	Repeat("Improved Gouge", 3, t)
	Repeat("Precision", 5, t)
	Repeat("Sleight of Hand", 1, t) -- 51 total
	return t
end

local BUILDS = {
	pve      = { label = "PvE Bleed / Death Mark (12/8/31)", order = BuildPveOrder() },
	pvp      = { label = "PvP Hemo / Prep (21/3/27)",        order = BuildPvpOrder() },
	leveling = { label = "Subtlety Leveling",                order = BuildLevelingOrder() },
}

Talents.BUILDS = BUILDS

function Talents:OnInitialize()
	self.hooked = false
	self.overlayPool = {}
	self.activeOverlays = {}
	self.headerFrame = nil
end

function Talents:OnLogin()
	self:TryHook()

	ns:On("ADDON_LOADED", function(_, loaded)
		if loaded == "Blizzard_PlayerSpells" then
			self:TryHook()
		end
	end)

	ns:On("TRAIT_CONFIG_UPDATED", function()
		self:RefreshOverlay()
	end)
	ns:On("PLAYER_TALENT_UPDATE", function()
		self:RefreshOverlay()
	end)
end

function Talents:TryHook()
	if self.hooked then return end
	if not (PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame) then return end
	self.hooked = true

	local tf = PlayerSpellsFrame.TalentsFrame
	if type(tf.HookScript) == "function" then
		tf:HookScript("OnShow", function()
			self:RefreshOverlay()
		end)
		tf:HookScript("OnHide", function()
			self:ClearOverlays()
		end)
	end
end

function Talents:ComputePlan(currentRanks, buildId)
	local build = BUILDS[buildId or "pve"] or BUILDS.pve
	local ranks = currentRanks or {}
	local targets = {}
	local neededSoFar = {}
	local nextTalent = nil

	for _, name in ipairs(build.order) do
		targets[name] = (targets[name] or 0) + 1
		neededSoFar[name] = (neededSoFar[name] or 0) + 1
		if not nextTalent and (ranks[name] or 0) < neededSoFar[name] then
			nextTalent = name
		end
	end

	local invested = 0
	for name, targetRank in pairs(targets) do
		invested = invested + math.min(ranks[name] or 0, targetRank)
	end

	return {
		buildId = buildId or "pve",
		label = build.label,
		nextTalent = nextTalent,
		targets = targets,
		investedInBuild = invested,
		totalPoints = #build.order,
	}
end

local function ResolveEntryTalentName(configID, entryID)
	if not entryID or not C_Traits or not C_Traits.GetEntryInfo or not C_Traits.GetDefinitionInfo then
		return nil
	end
	local okE, entryInfo = pcall(C_Traits.GetEntryInfo, configID, entryID)
	if not okE or type(entryInfo) ~= "table" or not entryInfo.definitionID then return nil end
	local okD, defInfo = pcall(C_Traits.GetDefinitionInfo, entryInfo.definitionID)
	if not okD or type(defInfo) ~= "table" then return nil end

	if type(defInfo.overrideName) == "string" and defInfo.overrideName ~= "" and not ns.IsSecret(defInfo.overrideName) then
		return defInfo.overrideName
	end
	if defInfo.spellID and ns.GetSpellNameByID then
		return ns.GetSpellNameByID(defInfo.spellID)
	end
	return nil
end

local function ResolveButtonTalentName(configID, button)
	if type(button) ~= "table" then return nil end
	if type(button.IsForbidden) == "function" then
		local okF, forbidden = pcall(button.IsForbidden, button)
		if not okF or forbidden then return nil end
	end
	local okN, nodeInfo = pcall(function() return button.nodeInfo end)
	if not okN or type(nodeInfo) ~= "table" or type(nodeInfo.entryIDs) ~= "table" then return nil end
	return ResolveEntryTalentName(configID, nodeInfo.entryIDs[1])
end

function Talents:DumpLiveTree()
	local out = {}
	local tf = PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame
	if tf and type(tf.nodeIDToButton) == "table" then
		local configID = tf.configurationInfo and tf.configurationInfo.ID
			or (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID())
			or 1
		for nodeID, btn in pairs(tf.nodeIDToButton) do
			local nm = ResolveButtonTalentName(configID, btn)
			local okR, ranks = pcall(function()
				return btn.nodeInfo and (btn.nodeInfo.ranksPurchased or btn.nodeInfo.currentRank) or 0
			end)
			if nm then
				out[#out + 1] = string.format("%s=%s (node=%s)", nm, okR and tostring(ranks) or "?", tostring(nodeID))
			end
		end
		table.sort(out)
	elseif C_Traits and C_Traits.GetConfigInfo and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
		local okC, configID = pcall(C_ClassTalents.GetActiveConfigID)
		if okC and configID then
			local okI, info = pcall(C_Traits.GetConfigInfo, configID)
			if okI and type(info) == "table" and type(info.treeIDs) == "table" then
				for _, treeID in ipairs(info.treeIDs) do
					if C_Traits.GetTreeNodes and C_Traits.GetNodeInfo then
						local okN, nodes = pcall(C_Traits.GetTreeNodes, treeID)
						if okN and type(nodes) == "table" then
							for _, nodeID in ipairs(nodes) do
								local okNI, ni = pcall(C_Traits.GetNodeInfo, configID, nodeID)
								if okNI and type(ni) == "table" and type(ni.entryIDs) == "table" then
									local nm = ResolveEntryTalentName(configID, ni.entryIDs[1])
									if nm then
										local rank = ni.ranksPurchased or ni.currentRank or ni.activeRank or 0
										out[#out + 1] = string.format("%s=%s (node=%s)", nm, tostring(rank), tostring(nodeID))
									end
								end
							end
						end
					end
				end
				table.sort(out)
				if #out == 0 then
					out[1] = "config=" .. tostring(configID) .. " trees=" .. tostring(#info.treeIDs)
				end
			end
		end
	end
	if #out == 0 then
		out[1] = "TalentsFrame not opened yet (open Talents panel and rerun /rgp debug)"
	end
	return out
end

function Talents:EnsureOverlayRoot(talentsFrame)
	if not talentsFrame then return self.overlayRoot end
	if not self.overlayRoot then
		self.overlayRoot = CreateFrame("Frame", nil, talentsFrame)
	elseif self.overlayRoot.SetParent then
		local okP = pcall(self.overlayRoot.SetParent, self.overlayRoot, talentsFrame)
		if not okP then return self.overlayRoot end
	end
	self.overlayRoot:ClearAllPoints()
	self.overlayRoot:SetAllPoints(talentsFrame)
	local baseLevel = 10
	if type(talentsFrame.GetFrameLevel) == "function" then
		local okL, level = pcall(talentsFrame.GetFrameLevel, talentsFrame)
		if okL and type(level) == "number" then baseLevel = level end
	end
	self.overlayRoot:SetFrameLevel(baseLevel + 50)
	self.overlayRoot:Show()
	return self.overlayRoot
end

function Talents:AcquireOverlay(parentButton, root)
	local overlay
	for _, item in ipairs(self.overlayPool) do
		if not item._inUse then
			overlay = item
			break
		end
	end
	if not overlay then
		overlay = CreateFrame("Frame", nil, root, "BackdropTemplate")
		overlay:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Buttons\\WHITE8X8",
			tile = false,
			edgeSize = 2,
		})
		overlay:SetBackdropColor(0, 0, 0, 0)

		local pill = CreateFrame("Frame", nil, overlay, "BackdropTemplate")
		pill:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Buttons\\WHITE8X8",
			tile = false,
			edgeSize = 1,
		})
		pill:SetBackdropColor(DARK[1], DARK[2], DARK[3], 0.92)

		local badgeText = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		badgeText:SetPoint("CENTER", pill, "CENTER", 0, 0)
		badgeText:SetJustifyH("CENTER")
		if badgeText.SetShadowOffset then
			badgeText:SetShadowOffset(1, -1)
			badgeText:SetShadowColor(0, 0, 0, 1)
		end

		overlay.pill = pill
		overlay.badgeText = badgeText
		self.overlayPool[#self.overlayPool + 1] = overlay
	end

	overlay._inUse = true
	overlay:ClearAllPoints()
	overlay:SetPoint("TOPLEFT", parentButton, "TOPLEFT", -2, 2)
	overlay:SetPoint("BOTTOMRIGHT", parentButton, "BOTTOMRIGHT", 2, -2)
	overlay:SetFrameLevel((parentButton:GetFrameLevel() or 10) + 15)
	overlay:Show()
	return overlay
end

function Talents:ClearOverlays()
	for _, overlay in ipairs(self.overlayPool) do
		overlay._inUse = false
		overlay:Hide()
	end
	self.activeOverlays = {}
	if self.headerFrame then self.headerFrame:Hide() end
	if self.overlayRoot then self.overlayRoot:Hide() end
end

function Talents:EnsureHeader(talentsFrame, root)
	if not self.headerFrame then
		local hdr = CreateFrame("Frame", nil, root, "BackdropTemplate")
		hdr:SetSize(288, 22)
		hdr:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Buttons\\WHITE8X8",
			tile = false,
			edgeSize = 1,
		})
		hdr:SetBackdropColor(DARK[1], DARK[2], DARK[3], 0.90)
		hdr:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.70)

		local text = hdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		text:SetPoint("CENTER", hdr, "CENTER", 0, 0)
		text:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
		hdr.text = text
		self.headerFrame = hdr
	end
	self.headerFrame:ClearAllPoints()
	self.headerFrame:SetPoint("TOP", talentsFrame, "TOP", 0, -54)
	self.headerFrame:SetFrameLevel((talentsFrame:GetFrameLevel() or 10) + 25)
	return self.headerFrame
end

function Talents:RefreshOverlay()
	self:ClearOverlays()
	if InCombatLockdown and InCombatLockdown() then return end

	local db = ns.db
	if db and db.talentAdvisor == false then return end
	if not (PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame) then return end

	local tf = PlayerSpellsFrame.TalentsFrame
	if type(tf.IsVisible) == "function" and not tf:IsVisible() then return end
	if type(tf.nodeIDToButton) ~= "table" then return end

	local root = self:EnsureOverlayRoot(tf)
	local configID = tf.configurationInfo and tf.configurationInfo.ID
		or (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID())
		or 1

	local buttonsByName = {}
	local currentRanks = {}
	for _, btn in pairs(tf.nodeIDToButton) do
		local name = ResolveButtonTalentName(configID, btn)
		if name then
			buttonsByName[name] = btn
			local okR, ranks = pcall(function()
				return btn.nodeInfo and (btn.nodeInfo.ranksPurchased or btn.nodeInfo.currentRank) or 0
			end)
			if okR and ns.IsReadable(ranks) then
				currentRanks[name] = ranks
			end
		end
	end

	local buildId = (db and db.talentBuild) or "pve"
	local plan = self:ComputePlan(currentRanks, buildId)

	local hdr = self:EnsureHeader(tf, root)
	hdr.text:SetText(string.format("RoguePulse: %s (%d/%d)", plan.label, plan.investedInBuild, plan.totalPoints))
	hdr:Show()

	for name, targetRank in pairs(plan.targets) do
		local btn = buttonsByName[name]
		local cur = currentRanks[name] or 0
		if btn then
			local overlay = self:AcquireOverlay(btn, root)
			overlay.pill:ClearAllPoints()

			if cur >= targetRank then
				overlay:SetBackdropBorderColor(DONE[1], DONE[2], DONE[3], 0.40)
				overlay.pill:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", -4, -6)
				overlay.pill:SetSize(40, 14)
				overlay.pill:SetBackdropBorderColor(DONE[1], DONE[2], DONE[3], 0.65)
				overlay.badgeText:SetTextColor(DONE[1], DONE[2], DONE[3])
				overlay.badgeText:SetText(DONE_TEXT)
			elseif name == plan.nextTalent then
				overlay:SetBackdropBorderColor(READY[1], READY[2], READY[3], 0.95)
				overlay.pill:SetPoint("TOPLEFT", overlay, "TOPLEFT", -6, 10)
				overlay.pill:SetSize(58, 15)
				overlay.pill:SetBackdropBorderColor(READY[1], READY[2], READY[3], 0.95)
				overlay.badgeText:SetTextColor(READY[1], READY[2], READY[3])
				overlay.badgeText:SetText("RGP NEXT")
			else
				overlay:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.45)
				overlay.pill:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", -4, -6)
				overlay.pill:SetSize(48, 14)
				overlay.pill:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.75)
				overlay.badgeText:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
				overlay.badgeText:SetText(string.format("RGP %d/%d", cur, targetRank))
			end

			self.activeOverlays[name] = overlay
		end
	end
end
