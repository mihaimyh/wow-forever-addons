local addonName, ns = ...

-------------------------------------------------------------------------------
-- PulseUI — Shared WoW: Forever (Interface 16001) UI & Settings helpers
-- Embedded into each addon's private namespace (`ns.PulseUI`).
-- Zero globals; safe against combat lockdown, secret values, and missing LibStub.
-------------------------------------------------------------------------------
ns.PulseUI = ns.PulseUI or {}
local PulseUI = ns.PulseUI

-------------------------------------------------------------------------------
-- Pixel & Texture Helpers
-------------------------------------------------------------------------------
function PulseUI.SetPixelSize(region, w, h)
	if PixelUtil and PixelUtil.SetSize then
		PixelUtil.SetSize(region, w, h)
	else
		region:SetSize(w, h)
	end
end

function PulseUI.SetPixelWidth(region, w)
	if PixelUtil and PixelUtil.SetWidth then
		PixelUtil.SetWidth(region, w)
	else
		region:SetWidth(w)
	end
end

function PulseUI.SetPixelHeight(region, h)
	if PixelUtil and PixelUtil.SetHeight then
		PixelUtil.SetHeight(region, h)
	else
		region:SetHeight(h)
	end
end

function PulseUI.SetSolid(tex, rgb, a)
	tex:SetColorTexture(rgb[1], rgb[2], rgb[3], a or 1)
end

function PulseUI.ColorBorder(frame, rgb, a)
	frame:SetBackdropBorderColor(rgb[1], rgb[2], rgb[3], a or 0.85)
end

-------------------------------------------------------------------------------
-- Class-colored display helpers
-------------------------------------------------------------------------------
function PulseUI.ClassColoredName(unit, name)
	local display = name
	if type(display) ~= "string" or display == "" or (ns.IsSecret and ns.IsSecret(display)) then
		display = (type(unit) == "string" and unit) or ""
	end
	if display == "" then return display end

	local classFile = (type(unit) == "string" and unit ~= "" and ns.SafeUnitClass) and ns.SafeUnitClass(unit) or nil
	if not classFile or not ns.GetClassColorRGB then return display end

	local ok, r, g, b = ns.GetClassColorRGB(classFile, false)
	if not ok then
		return display
	end

	return string.format("|cff%02x%02x%02x%s|r",
		math.floor(r * 255 + 0.5),
		math.floor(g * 255 + 0.5),
		math.floor(b * 255 + 0.5),
		display)
end

-------------------------------------------------------------------------------
-- Zero-taint Secure Click-to-Cast anchor sync & optional Masque lookup
-------------------------------------------------------------------------------
function PulseUI.SyncSecureAnchor(btn, targetRegion, parentFrame)
	if not btn or not targetRegion or (InCombatLockdown and InCombatLockdown()) then return end

	if parentFrame and parentFrame.GetScale and btn.SetScale then
		local okS, scale = pcall(parentFrame.GetScale, parentFrame)
		if okS and ns.IsReadable and ns.IsReadable(scale) and type(scale) == "number" and scale > 0 then
			pcall(btn.SetScale, btn, scale)
		end
	end

	if targetRegion.GetCenter and targetRegion.GetSize then
		local okC, cx, cy = pcall(targetRegion.GetCenter, targetRegion)
		local okSz, w, h = pcall(targetRegion.GetSize, targetRegion)
		if okC and ns.IsReadable and ns.IsReadable(cx) and ns.IsReadable(cy)
			and type(cx) == "number" and type(cy) == "number"
			and okSz and ns.IsReadable(w) and ns.IsReadable(h)
			and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
			btn:ClearAllPoints()
			btn:SetSize(w, h)
			btn:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
		end
	end
end

function PulseUI.GetMasque()
	if not LibStub then return nil end
	local ok, MSQ = pcall(LibStub, "Masque", true)
	if not ok or not MSQ or type(MSQ.Group) ~= "function" then return nil end
	return MSQ
end

-------------------------------------------------------------------------------
-- Native Settings API Helpers (Forever 16001)
-------------------------------------------------------------------------------
function PulseUI.AddSectionHeader(layout, title)
	if layout and CreateSettingsListSectionHeaderInitializer then
		pcall(function()
			layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(title))
		end)
	end
end

function PulseUI.AddCheckbox(category, settingsMap, settingName, variable, label, tooltip, onChange)
	local defaultValue = ns.DEFAULTS and ns.DEFAULTS[variable]
	if defaultValue == nil then defaultValue = false end
	local setting = Settings.RegisterAddOnSetting(category, settingName, variable, ns.db,
		Settings.VarType.Boolean, label, defaultValue == true)
	if settingsMap then settingsMap[variable] = setting end
	Settings.CreateCheckbox(category, setting, tooltip)
	if onChange then
		setting:SetValueChangedCallback(function()
			onChange()
		end)
	end
	return setting
end

function PulseUI.AddSlider(category, settingsMap, settingName, variable, label, minVal, maxVal, step, tooltip, onChange)
	local defaultValue = ns.DEFAULTS and ns.DEFAULTS[variable]
	if defaultValue == nil then defaultValue = minVal end
	local setting = Settings.RegisterAddOnSetting(category, settingName, variable, ns.db,
		Settings.VarType.Number, label, defaultValue)
	if settingsMap then settingsMap[variable] = setting end
	local sliderOptions = Settings.CreateSliderOptions(minVal, maxVal, step)
	if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
		sliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
	end
	Settings.CreateSlider(category, setting, sliderOptions, tooltip)
	if onChange then
		setting:SetValueChangedCallback(function()
			onChange()
		end)
	end
	return setting
end

function PulseUI.AddDropdown(category, settingsMap, settingName, variable, label, tooltip, buildOptionsFn, onChange)
	if not Settings or not Settings.CreateDropdown or not Settings.CreateControlTextContainer then
		return nil
	end
	local defaultValue = ns.DEFAULTS and ns.DEFAULTS[variable]
	local setting = Settings.RegisterAddOnSetting(category, settingName, variable, ns.db,
		Settings.VarType.String, label, defaultValue)
	if settingsMap then settingsMap[variable] = setting end
	Settings.CreateDropdown(category, setting, buildOptionsFn, tooltip)
	if onChange then
		setting:SetValueChangedCallback(function()
			onChange()
		end)
	end
	return setting
end

function PulseUI.AddActionButton(layout, label, buttonText, onClick, tooltip)
	if layout and CreateSettingsButtonInitializer then
		pcall(function()
			layout:AddInitializer(CreateSettingsButtonInitializer(label, buttonText, onClick, tooltip, true))
		end)
	end
end

function PulseUI.SyncSetting(settingsMap, variable, value)
	local setting = settingsMap and settingsMap[variable]
	if setting and setting.SetValue and ns.db then
		local val = value
		if val == nil then val = ns.db[variable] end
		pcall(setting.SetValue, setting, val, true)
	end
end

-------------------------------------------------------------------------------
-- Reusable Copyable Feedback & Bug Report Dialog (Obsidian Glass & Gold)
-------------------------------------------------------------------------------
local FEEDBACK_SOLID = "Interface\\Buttons\\WHITE8X8"

local function ApplyFeedbackBackdrop(frame, bgR, bgG, bgB, bgA, bdR, bdG, bdB, bdA)
	if not frame or not frame.SetBackdrop then return end
	frame:SetBackdrop({
		bgFile = FEEDBACK_SOLID,
		edgeFile = FEEDBACK_SOLID,
		tile = false,
		edgeSize = 1,
	})
	if frame.SetBackdropColor then
		frame:SetBackdropColor(bgR, bgG, bgB, bgA)
	end
	if frame.SetBackdropBorderColor then
		frame:SetBackdropBorderColor(bdR, bdG, bdB, bdA)
	end
end

local function CreateFeedbackBtn(parent, w, h, label, accent, isPrimary)
	local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
	btn:SetSize(w, h)
	if isPrimary then
		ApplyFeedbackBackdrop(btn, accent[1] * 0.22, accent[2] * 0.22, accent[3] * 0.22, 0.95, accent[1], accent[2], accent[3], 0.85)
	else
		ApplyFeedbackBackdrop(btn, 0.09, 0.09, 0.12, 0.92, 1, 1, 1, 0.16)
	end
	local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
	fs:SetJustifyH("CENTER")
	fs:SetText(label or "")
	if isPrimary then
		fs:SetTextColor(1, 0.96, 0.85, 1)
	else
		fs:SetTextColor(0.84, 0.84, 0.82, 1)
	end
	btn.label = fs
	btn._isPrimary = isPrimary and true or false
	btn:SetScript("OnEnter", function(self)
		if not self.SetBackdropBorderColor then return end
		self:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.95)
	end)
	btn:SetScript("OnLeave", function(self)
		if not self.SetBackdropBorderColor then return end
		if self._isPrimary then
			self:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.85)
		else
			self:SetBackdropBorderColor(1, 1, 1, 0.16)
		end
	end)
	return btn
end

local function SelectFeedbackBox(box, statusLabel, statusText)
	if not box then return end
	if box.SetFocus then box:SetFocus() end
	if box.HighlightText then box:HighlightText() end
	if statusLabel and statusLabel.SetText and statusText then
		statusLabel:SetText(statusText)
	end
end

local function BuildFeedbackDialog(cfg)
	local T = ns.UITheme or {}
	local accent = cfg.accentColor or T.GOLD or { 0.94, 0.78, 0.38 }
	local titleText = cfg.title or ((cfg.addonTitle or tostring(ns.addonName or addonName)) .. " — Feedback & Bug Report")
	local subtitleText = cfg.subtitle or "Press Ctrl+C to copy a link or diagnostic snapshot, then paste it into your browser."
	local links = cfg.links or {}
	local hasSnapshot = type(cfg.buildSnapshot) == "function"
	local frameName = cfg.frameName or (tostring(ns.addonName or addonName) .. "FeedbackDialog")

	local width = 500
	local linksHeight = 0
	for _, link in ipairs(links) do
		linksHeight = linksHeight + (link.desc and link.desc ~= "" and 56 or 42)
	end
	local snapshotHeight = hasSnapshot and 172 or 0
	local totalHeight = 112 + linksHeight + snapshotHeight

	local frame = CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
	frame:SetSize(width, totalHeight)
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, 24)
	if frame.SetFrameStrata then frame:SetFrameStrata("DIALOG") end
	if frame.SetClampedToScreen then frame:SetClampedToScreen(true) end
	if frame.SetMovable then frame:SetMovable(true) end
	if frame.EnableMouse then frame:EnableMouse(true) end
	if frame.RegisterForDrag then frame:RegisterForDrag("LeftButton") end
	frame:SetScript("OnDragStart", function(self)
		if self.StartMoving then self:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function(self)
		if self.StopMovingOrSizing then self:StopMovingOrSizing() end
	end)
	ApplyFeedbackBackdrop(frame, 0.05, 0.05, 0.07, 0.96, accent[1], accent[2], accent[3], 0.85)

	if type(UISpecialFrames) == "table" and frameName ~= "" then
		local found = false
		for _, n in ipairs(UISpecialFrames) do
			if n == frameName then found = true break end
		end
		if not found then
			UISpecialFrames[#UISpecialFrames + 1] = frameName
		end
	end

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -14)
	title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -44, -14)
	title:SetJustifyH("LEFT")
	title:SetText(titleText)
	title:SetTextColor(accent[1], accent[2], accent[3], 1)

	local closeX = CreateFeedbackBtn(frame, 22, 22, "×", accent, false)
	closeX:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -12)
	closeX:SetScript("OnClick", function() frame:Hide() end)

	local subtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	subtitle:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -36)
	subtitle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -36)
	subtitle:SetJustifyH("LEFT")
	if subtitle.SetWordWrap then subtitle:SetWordWrap(true) end
	subtitle:SetText(subtitleText)
	subtitle:SetTextColor(0.75, 0.74, 0.70, 1)

	local divider = frame:CreateTexture(nil, "ARTWORK")
	divider:SetHeight(1)
	divider:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -56)
	divider:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -56)
	divider:SetColorTexture(accent[1], accent[2], accent[3], 0.30)

	local statusLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	statusLabel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 18)
	statusLabel:SetPoint("RIGHT", frame, "RIGHT", -110, 0)
	statusLabel:SetJustifyH("LEFT")
	statusLabel:SetText("Select a box and press Ctrl+C to copy.")
	statusLabel:SetTextColor(accent[1], accent[2], accent[3], 0.90)
	frame._statusLabel = statusLabel

	local closeBtn = CreateFeedbackBtn(frame, 82, 24, "Close", accent, false)
	closeBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 12)
	closeBtn:SetScript("OnClick", function() frame:Hide() end)

	local y = -68
	frame._linkBoxes = {}
	for _, link in ipairs(links) do
		local rowLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		rowLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, y)
		rowLabel:SetText(link.label or "Link")
		rowLabel:SetTextColor(0.95, 0.94, 0.90, 1)
		y = y - 15

		if link.desc and link.desc ~= "" then
			local rowDesc = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			rowDesc:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, y)
			rowDesc:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, y)
			rowDesc:SetJustifyH("LEFT")
			rowDesc:SetText(link.desc)
			rowDesc:SetTextColor(0.65, 0.64, 0.60, 1)
			y = y - 14
		end

		local holder = CreateFrame("Frame", nil, frame, "BackdropTemplate")
		holder:SetSize(width - 114, 24)
		holder:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, y)
		ApplyFeedbackBackdrop(holder, 0.03, 0.03, 0.04, 0.95, 1, 1, 1, 0.16)

		local url = tostring(link.url or "")
		local eb = CreateFrame("EditBox", nil, holder)
		eb:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -2)
		eb:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -6, 2)
		if eb.SetAutoFocus then eb:SetAutoFocus(false) end
		if eb.SetFontObject then eb:SetFontObject("GameFontHighlightSmall") end
		if eb.SetText then eb:SetText(url) end
		if eb.SetCursorPosition then eb:SetCursorPosition(0) end
		eb._canonicalText = url
		eb:SetScript("OnEditFocusGained", function(self)
			if self.HighlightText then self:HighlightText() end
		end)
		eb:SetScript("OnTextChanged", function(self, isUserInput)
			if isUserInput and self.GetText and self:GetText() ~= self._canonicalText then
				if self.SetText then self:SetText(self._canonicalText) end
				if self.HighlightText then self:HighlightText() end
			end
		end)
		eb:SetScript("OnEscapePressed", function(self)
			if self.ClearFocus then self:ClearFocus() end
			frame:Hide()
		end)

		local selectBtn = CreateFeedbackBtn(frame, 72, 24, "Select", accent, false)
		selectBtn:SetPoint("LEFT", holder, "RIGHT", 6, 0)
		selectBtn:SetScript("OnClick", function()
			SelectFeedbackBox(eb, statusLabel, "Press Ctrl+C to copy " .. tostring(link.label or "link") .. ".")
		end)

		frame._linkBoxes[#frame._linkBoxes + 1] = {
			label = link.label,
			url = url,
			editBox = eb,
			button = selectBtn,
		}
		y = y - 30
	end

	if hasSnapshot then
		y = y - 6
		local snapTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		snapTitle:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, y)
		snapTitle:SetText("Diagnostic Snapshot (for Bug Reports)")
		snapTitle:SetTextColor(0.95, 0.94, 0.90, 1)

		local selectSnapBtn = CreateFeedbackBtn(frame, 96, 20, "Select Report", accent, true)
		selectSnapBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, y + 3)

		local refreshBtn = CreateFeedbackBtn(frame, 68, 20, "Refresh", accent, false)
		refreshBtn:SetPoint("RIGHT", selectSnapBtn, "LEFT", -6, 0)

		y = y - 20

		local boxBg = CreateFrame("Frame", nil, frame, "BackdropTemplate")
		boxBg:SetSize(width - 36, 134)
		boxBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, y)
		ApplyFeedbackBackdrop(boxBg, 0.03, 0.03, 0.04, 0.95, 1, 1, 1, 0.16)

		local scroll = CreateFrame("ScrollFrame", nil, boxBg)
		scroll:SetPoint("TOPLEFT", boxBg, "TOPLEFT", 6, -6)
		scroll:SetPoint("BOTTOMRIGHT", boxBg, "BOTTOMRIGHT", -6, 6)
		if scroll.EnableMouseWheel then scroll:EnableMouseWheel(true) end

		local snapBox = CreateFrame("EditBox", nil, scroll)
		snapBox:SetSize(width - 52, 122)
		if snapBox.SetMultiLine then snapBox:SetMultiLine(true) end
		if snapBox.SetAutoFocus then snapBox:SetAutoFocus(false) end
		if snapBox.SetFontObject then snapBox:SetFontObject("GameFontHighlightSmall") end
		if snapBox.SetTextInsets then snapBox:SetTextInsets(2, 2, 2, 2) end
		if scroll.SetScrollChild then scroll:SetScrollChild(snapBox) end

		scroll:SetScript("OnMouseWheel", function(self, delta)
			if not (self.GetVerticalScroll and self.SetVerticalScroll) then return end
			local cur = self:GetVerticalScroll() or 0
			local maxScroll = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
			local nextVal = math.max(0, math.min(maxScroll, cur - (delta or 0) * 24))
			self:SetVerticalScroll(nextVal)
		end)

		snapBox:SetScript("OnEditFocusGained", function(self)
			if self.HighlightText then self:HighlightText() end
		end)
		snapBox:SetScript("OnTextChanged", function(self, isUserInput)
			if isUserInput and frame._snapshotText and self.GetText and self:GetText() ~= frame._snapshotText then
				if self.SetText then self:SetText(frame._snapshotText) end
				if self.HighlightText then self:HighlightText() end
			end
		end)
		snapBox:SetScript("OnEscapePressed", function(self)
			if self.ClearFocus then self:ClearFocus() end
			frame:Hide()
		end)

		frame._snapshotBox = snapBox
		frame._refreshBtn = refreshBtn
		frame._selectSnapshotBtn = selectSnapBtn
		frame._refreshSnapshot = function()
			local fn = frame._buildSnapshot
			if type(fn) ~= "function" then return end
			local okS, txt = pcall(fn)
			local safeTxt = (okS and type(txt) == "string" and txt ~= "") and txt or "Unavailable"
			frame._snapshotText = safeTxt
			if snapBox.SetText then snapBox:SetText(safeTxt) end
			if snapBox.SetCursorPosition then snapBox:SetCursorPosition(0) end
			if scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
		end

		refreshBtn:SetScript("OnClick", function()
			frame._refreshSnapshot()
			SelectFeedbackBox(snapBox, statusLabel, "Snapshot refreshed — press Ctrl+C to copy.")
		end)
		selectSnapBtn:SetScript("OnClick", function()
			SelectFeedbackBox(snapBox, statusLabel, "Press Ctrl+C to copy the diagnostic snapshot.")
		end)
	end

	frame:Hide()
	return frame
end

function PulseUI.ShowFeedbackDialog(cfg)
	assert(type(cfg) == "table", "PulseUI.ShowFeedbackDialog expects a config table")
	PulseUI._feedbackFrames = PulseUI._feedbackFrames or {}
	local frameName = cfg.frameName or (tostring(ns.addonName or addonName) .. "FeedbackDialog")
	local linksCount = #(cfg.links or {})
	local hasSnapshot = type(cfg.buildSnapshot) == "function"
	local frame = PulseUI._feedbackFrames[frameName]
	if not frame or frame._linksCount ~= linksCount or frame._hasSnapshot ~= hasSnapshot then
		if frame and frame.Hide then frame:Hide() end
		frame = BuildFeedbackDialog(cfg)
		frame._linksCount = linksCount
		frame._hasSnapshot = hasSnapshot
		PulseUI._feedbackFrames[frameName] = frame
	end

	frame._buildSnapshot = cfg.buildSnapshot
	if frame._refreshSnapshot then
		frame._refreshSnapshot()
	end
	frame:Show()

	if cfg.focus == "bug" and frame._snapshotBox then
		SelectFeedbackBox(frame._snapshotBox, frame._statusLabel, "Press Ctrl+C to copy the diagnostic snapshot.")
	elseif frame._linkBoxes and frame._linkBoxes[1] then
		SelectFeedbackBox(frame._linkBoxes[1].editBox, frame._statusLabel, "Press Ctrl+C to copy " .. tostring(frame._linkBoxes[1].label or "link") .. ".")
	end
	return frame
end

function PulseUI.HideFeedbackDialog(frameName)
	if not PulseUI._feedbackFrames then return end
	local key = frameName or (tostring(ns.addonName or addonName) .. "FeedbackDialog")
	local frame = PulseUI._feedbackFrames[key]
	if frame and frame.Hide then
		frame:Hide()
	end
end
