local addonName, ns = ...

-------------------------------------------------------------------------------
-- PulseWizard — Shared WoW: Forever (Interface 16001) First-Run Setup Wizard
-- Embedded into any addon's private namespace (`ns.PulseWizard`).
-- Zero class- or addon-specific hardcoding; safe against secret values,
-- combat lockdown, cinematics, and minimal test mocks.
-------------------------------------------------------------------------------
ns.PulseWizard = ns.PulseWizard or {}
local PulseWizard = ns.PulseWizard

local DEFAULT_ACCENT = { 0.94, 0.78, 0.38 }
local SOLID = "Interface\\Buttons\\WHITE8X8"

local IGNORED_KEYS = {
	[""] = true,
	["UNKNOWN"] = true,
	["LSHIFT"] = true,
	["RSHIFT"] = true,
	["LCTRL"] = true,
	["RCTRL"] = true,
	["LALT"] = true,
	["RALT"] = true,
}

local MOUSE_BUTTON_MAP = {
	["MiddleButton"] = "BUTTON3",
	["Button4"] = "BUTTON4",
	["Button5"] = "BUTTON5",
}

local MOD_MOUSE_MAP = {
	["LeftButton"] = "BUTTON1",
	["RightButton"] = "BUTTON2",
}

-- Normalizes a captured keyboard key or mouse button into a WoW binding string.
-- Returns (bindingKey, "bind") | (nil, "cancel") | (nil, "ignore").
function PulseWizard.NormalizeCapturedKey(rawKey, isMouse, altDown, ctrlDown, shiftDown)
	if not isMouse then
		if rawKey == "ESCAPE" then
			return nil, "cancel"
		end
		if type(rawKey) ~= "string" then
			return nil, "ignore"
		end
		local upper = rawKey:upper()
		if IGNORED_KEYS[upper] then
			return nil, "ignore"
		end
		local prefix = ""
		if altDown then prefix = prefix .. "ALT-" end
		if ctrlDown then prefix = prefix .. "CTRL-" end
		if shiftDown then prefix = prefix .. "SHIFT-" end
		return prefix .. upper, "bind"
	end

	local hasMod = (altDown == true) or (ctrlDown == true) or (shiftDown == true)
	local mapped = MOUSE_BUTTON_MAP[rawKey]
	if not mapped then
		if rawKey == "RightButton" and not hasMod then
			return nil, "cancel"
		elseif rawKey == "LeftButton" and not hasMod then
			return nil, "ignore"
		end
		mapped = MOD_MOUSE_MAP[rawKey]
	end
	if not mapped then
		return nil, "ignore"
	end

	local prefix = ""
	if altDown then prefix = prefix .. "ALT-" end
	if ctrlDown then prefix = prefix .. "CTRL-" end
	if shiftDown then prefix = prefix .. "SHIFT-" end
	return prefix .. mapped, "bind"
end

-- Returns a secret-safe per-character key ("Name-Realm").
function PulseWizard.GetCharacterKey()
	local name, realm
	if UnitFullName then
		local ok, n, r = pcall(UnitFullName, "player")
		if ok then
			if ns.IsReadable and ns.IsReadable(n) and type(n) == "string" and n ~= "" then
				name = n
			end
			if ns.IsReadable and ns.IsReadable(r) and type(r) == "string" and r ~= "" then
				realm = r
			end
		end
	end
	if not name and ns.SafeUnitName then
		name = ns.SafeUnitName("player")
	elseif not name and UnitName then
		local okN, n = pcall(UnitName, "player")
		if okN and (not ns.IsReadable or ns.IsReadable(n)) and type(n) == "string" and n ~= "" then
			name = n
		end
	end
	if not realm and GetRealmName then
		local okR, r = pcall(GetRealmName)
		if okR and (not ns.IsReadable or ns.IsReadable(r)) and type(r) == "string" and r ~= "" then
			realm = r
		end
	end
	return tostring(name or "Unknown") .. "-" .. tostring(realm or "Realm")
end

local function SafeReadBinding(command)
	if not command or not GetBindingKey then return nil end
	local ok, k1, k2 = pcall(GetBindingKey, command)
	if ok and (not ns.IsReadable or ns.IsReadable(k1)) and type(k1) == "string" and k1 ~= "" then
		if (not ns.IsReadable or ns.IsReadable(k2)) and type(k2) == "string" and k2 ~= "" then
			return k1 .. ", " .. k2
		end
		return k1
	end
	return nil
end

local function ApplyBackdrop(frame, bgR, bgG, bgB, bgA, bdR, bdG, bdB, bdA)
	if not frame or not frame.SetBackdrop then return end
	frame:SetBackdrop({
		bgFile = SOLID,
		edgeFile = SOLID,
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

local function CreateActionBtn(parent, w, h, label, accent, isPrimary)
	local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
	btn:SetSize(w, h)
	if isPrimary then
		ApplyBackdrop(btn, accent[1] * 0.22, accent[2] * 0.22, accent[3] * 0.22, 0.95, accent[1], accent[2], accent[3], 0.85)
	else
		ApplyBackdrop(btn, 0.09, 0.09, 0.12, 0.92, 1, 1, 1, 0.16)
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
	btn._accent = accent
	btn._enabled = true
	function btn:SetWizardEnabled(enabled)
		self._enabled = enabled and true or false
		if enabled then
			if self.Enable then self:Enable() end
			if self.SetAlpha then self:SetAlpha(1.0) end
		else
			if self.Disable then self:Disable() end
			if self.SetAlpha then self:SetAlpha(0.45) end
		end
	end
	btn:SetScript("OnEnter", function(self)
		if not self._enabled or not self.SetBackdropBorderColor then return end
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

function PulseWizard.Attach(mod, cfg)
	assert(type(mod) == "table", "PulseWizard.Attach expects a module table")
	assert(type(cfg) == "table", "PulseWizard.Attach expects a config table")

	local T = ns.UITheme or {}
	local accent = cfg.accentColor or T.GOLD or DEFAULT_ACCENT
	local addonTitle = cfg.addonTitle or tostring(ns.addonName or addonName)
	local frameName = cfg.frameName or (addonTitle .. "SetupWizardFrame")
	local version = cfg.version or 1
	local seenDbKey = cfg.seenDbKey or "wizardSeenByChar"
	local delaySeconds = cfg.delaySeconds or 2.0
	local width = cfg.width or 520
	local height = cfg.height or 440
	local pages = cfg.pages or {}

	local function IsAllowed()
		if type(cfg.isAllowed) == "function" then
			return cfg.isAllowed() == true
		end
		return true
	end

	mod._wizardConfig = cfg
	mod.currentPage = 1
	mod.pendingAutoOpen = false
	mod.pendingManualOpen = false
	mod.pausedForCombat = false
	mod.pausedForCinematic = false
	mod.pausedWasManual = false
	mod.capturingSlot = nil

	function mod:GetSeenTable()
		if not ns.db then return nil end
		if type(ns.db[seenDbKey]) ~= "table" then
			ns.db[seenDbKey] = {}
		end
		return ns.db[seenDbKey]
	end

	function mod:IsSeen()
		local tbl = self:GetSeenTable()
		if not tbl then return true end
		local key = PulseWizard.GetCharacterKey()
		return (tonumber(tbl[key]) or 0) >= version
	end

	function mod:MarkSeen()
		local tbl = self:GetSeenTable()
		if not tbl then return end
		tbl[PulseWizard.GetCharacterKey()] = version
		self.pendingAutoOpen = false
	end

	function mod:CancelCapture()
		local slot = self.capturingSlot
		if not slot then return end
		self.capturingSlot = nil
		if slot.captureBtn then
			if slot.captureBtn.EnableKeyboard then slot.captureBtn:EnableKeyboard(false) end
			if slot.captureBtn.SetPropagateKeyboardInput then slot.captureBtn:SetPropagateKeyboardInput(true) end
			if slot.captureBtn.SetBackdropBorderColor then
				slot.captureBtn:SetBackdropBorderColor(1, 1, 1, 0.20)
			end
		end
		if slot.refresh then slot:refresh() end
	end

	function mod:ApplyCapturedBinding(slot, rawKey, isMouse)
		if InCombatLockdown and InCombatLockdown() then
			self:CancelCapture()
			ns:Print("cannot change keybinds in combat")
			return
		end
		local altDown = IsAltKeyDown and IsAltKeyDown() == true or false
		local ctrlDown = IsControlKeyDown and IsControlKeyDown() == true or false
		local shiftDown = IsShiftKeyDown and IsShiftKeyDown() == true or false

		local key, action = PulseWizard.NormalizeCapturedKey(rawKey, isMouse, altDown, ctrlDown, shiftDown)
		if action == "ignore" then
			return
		elseif action == "cancel" then
			self:CancelCapture()
			return
		end

		if key and type(SetBinding) == "function" then
			local ok, bound = pcall(SetBinding, key, slot.command)
			if ok and bound then
				if type(SaveBindings) == "function" and type(GetCurrentBindingSet) == "function" then
					local okS, setID = pcall(GetCurrentBindingSet)
					if okS and setID then pcall(SaveBindings, setID) end
				end
				if type(slot.onChanged) == "function" then
					pcall(slot.onChanged, key)
				end
			end
		end
		self:CancelCapture()
		self:RefreshCurrentPage()
	end

	function mod:ClearCapturedBinding(slot)
		if InCombatLockdown and InCombatLockdown() then
			ns:Print("cannot change keybinds in combat")
			return
		end
		self:CancelCapture()
		if type(GetBindingKey) == "function" and type(SetBinding) == "function" then
			local keys = { GetBindingKey(slot.command) }
			local cleared = 0
			for _, k in ipairs(keys) do
				if type(k) == "string" and k ~= "" then
					if pcall(SetBinding, k) then cleared = cleared + 1 end
				end
			end
			if cleared > 0 and type(SaveBindings) == "function" and type(GetCurrentBindingSet) == "function" then
				local okS, setID = pcall(GetCurrentBindingSet)
				if okS and setID then pcall(SaveBindings, setID) end
			end
			if type(slot.onChanged) == "function" then
				pcall(slot.onChanged, nil)
			end
		end
		self:RefreshCurrentPage()
	end

	function mod:BuildPageContent(parent, pageSpec, pageIdx)
		local container = CreateFrame("Frame", nil, parent)
		container:SetAllPoints(parent)
		container:Hide()

		local refreshers = {}
		local y = -4
		local cw = width - 48

		local function AddWidgetRefresher(fn)
			refreshers[#refreshers + 1] = fn
		end

		for _, item in ipairs(pageSpec.items or {}) do
			if item.type == "section" then
				local hdr = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
				hdr:SetPoint("TOPLEFT", container, "TOPLEFT", 0, y)
				hdr:SetText(item.label or "")
				hdr:SetTextColor(accent[1], accent[2], accent[3], 1)
				y = y - 20

			elseif item.type == "note" then
				local note = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				note:SetPoint("TOPLEFT", container, "TOPLEFT", 0, y)
				note:SetWidth(cw)
				note:SetJustifyH("LEFT")
				if note.SetWordWrap then note:SetWordWrap(true) end
				note:SetText(item.text or "")
				note:SetTextColor(0.76, 0.75, 0.70, 1)
				y = y - 44

			elseif item.type == "cards" then
				if item.label then
					local lbl = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
					lbl:SetPoint("TOPLEFT", container, "TOPLEFT", 0, y)
					lbl:SetText(item.label)
					lbl:SetTextColor(0.90, 0.89, 0.84, 1)
					y = y - 16
				end
				local cols = item.columns or #item.options
				if cols < 1 then cols = 1 end
				local gap = 8
				local cardW = math.floor((cw - gap * (cols - 1)) / cols)
				local cardH = item.height or 58
				local cardButtons = {}

				for i, opt in ipairs(item.options or {}) do
					local col = (i - 1) % cols
					local row = math.floor((i - 1) / cols)
					local card = CreateFrame("Button", nil, container, "BackdropTemplate")
					card:SetSize(cardW, cardH)
					card:SetPoint("TOPLEFT", container, "TOPLEFT", col * (cardW + gap), y - row * (cardH + gap))
					ApplyBackdrop(card, 0.08, 0.08, 0.11, 0.92, 1, 1, 1, 0.14)

					local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
					title:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -8)
					title:SetPoint("TOPRIGHT", card, "TOPRIGHT", -10, -8)
					title:SetJustifyH("LEFT")
					title:SetText(opt.title or "")

					local desc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
					desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
					desc:SetPoint("RIGHT", card, "RIGHT", -10, 0)
					desc:SetJustifyH("LEFT")
					if desc.SetWordWrap then desc:SetWordWrap(true) end
					desc:SetText(opt.desc or "")
					desc:SetTextColor(0.68, 0.67, 0.63, 1)

					card.optionValue = opt.value
					card.title = title
					card:SetScript("OnClick", function()
						if item.set then item.set(opt.value) end
						self:RefreshCurrentPage()
					end)
					cardButtons[#cardButtons + 1] = card
				end

				AddWidgetRefresher(function()
					local current = item.get and item.get()
					for _, card in ipairs(cardButtons) do
						local selected = (card.optionValue == current)
						if selected then
							ApplyBackdrop(card, accent[1] * 0.14, accent[2] * 0.14, accent[3] * 0.14, 0.95, accent[1], accent[2], accent[3], 0.95)
							card.title:SetTextColor(1, 0.96, 0.85, 1)
						else
							ApplyBackdrop(card, 0.08, 0.08, 0.11, 0.92, 1, 1, 1, 0.14)
							card.title:SetTextColor(0.84, 0.83, 0.78, 1)
						end
					end
				end)

				local totalRows = math.max(1, math.ceil(#(item.options or {}) / cols))
				y = y - totalRows * (cardH + gap) - 6

			elseif item.type == "toggle" then
				local row = CreateFrame("Button", nil, container, "BackdropTemplate")
				row:SetSize(cw, 36)
				row:SetPoint("TOPLEFT", container, "TOPLEFT", 0, y)
				ApplyBackdrop(row, 0.07, 0.07, 0.10, 0.85, 1, 1, 1, 0.10)

				local box = row:CreateTexture(nil, "ARTWORK")
				box:SetSize(14, 14)
				box:SetPoint("LEFT", row, "LEFT", 10, 0)

				local title = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
				title:SetPoint("LEFT", box, "RIGHT", 10, 5)
				title:SetText(item.label or "")
				title:SetTextColor(0.95, 0.94, 0.90, 1)

				local desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
				desc:SetPoint("RIGHT", row, "RIGHT", -10, 0)
				desc:SetJustifyH("LEFT")
				desc:SetText(item.desc or "")
				desc:SetTextColor(0.65, 0.64, 0.60, 1)

				row:SetScript("OnClick", function()
					local cur = item.get and item.get() == true
					if item.set then item.set(not cur) end
					self:RefreshCurrentPage()
				end)

				AddWidgetRefresher(function()
					local on = item.get and item.get() == true
					if on then
						box:SetColorTexture(accent[1], accent[2], accent[3], 0.95)
					else
						box:SetColorTexture(0.20, 0.20, 0.24, 0.95)
					end
				end)

				y = y - 42

			elseif item.type == "keybind" then
				local box = CreateFrame("Frame", nil, container, "BackdropTemplate")
				box:SetSize(cw, 74)
				box:SetPoint("TOPLEFT", container, "TOPLEFT", 0, y)
				ApplyBackdrop(box, 0.08, 0.08, 0.11, 0.92, 1, 1, 1, 0.14)

				local title = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
				title:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -8)
				title:SetText(item.label or "Keybind")
				title:SetTextColor(0.96, 0.95, 0.90, 1)

				local desc = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
				desc:SetPoint("RIGHT", box, "RIGHT", -10, 0)
				desc:SetJustifyH("LEFT")
				desc:SetText(item.desc or "")
				desc:SetTextColor(0.68, 0.67, 0.63, 1)

				local captureBtn = CreateActionBtn(box, 260, 26, "Not Bound (Click to set)", accent, false)
				captureBtn:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 10, 8)
				if captureBtn.EnableKeyboard then captureBtn:EnableKeyboard(false) end
				if captureBtn.SetPropagateKeyboardInput then captureBtn:SetPropagateKeyboardInput(true) end

				local clearBtn = CreateActionBtn(box, 70, 26, "Clear", accent, false)
				clearBtn:SetPoint("LEFT", captureBtn, "RIGHT", 8, 0)

				local slot = {
					command = item.command,
					onChanged = item.onChanged,
					captureBtn = captureBtn,
					clearBtn = clearBtn,
				}
				function slot:refresh()
					if mod.capturingSlot == self then
						self.captureBtn.label:SetText("Press key or mouse button (ESC cancels)...")
						self.captureBtn.label:SetTextColor(accent[1], accent[2], accent[3], 1)
						if self.captureBtn.SetBackdropBorderColor then
							self.captureBtn:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
						end
					else
						local bound = SafeReadBinding(self.command)
						if bound then
							self.captureBtn.label:SetText("Bound: " .. bound .. "  (Click to change)")
							self.captureBtn.label:SetTextColor(0.55, 0.95, 0.55, 1)
						else
							self.captureBtn.label:SetText("Not Bound  (Click to bind key or mouse)")
							self.captureBtn.label:SetTextColor(0.95, 0.80, 0.45, 1)
						end
						if self.captureBtn.SetBackdropBorderColor then
							self.captureBtn:SetBackdropBorderColor(1, 1, 1, 0.20)
						end
					end
				end

				captureBtn:SetScript("OnClick", function()
					if InCombatLockdown and InCombatLockdown() then
						ns:Print("cannot change keybinds in combat")
						return
					end
					if mod.capturingSlot == slot then
						mod:CancelCapture()
						return
					end
					mod:CancelCapture()
					mod.capturingSlot = slot
					if captureBtn.EnableKeyboard then captureBtn:EnableKeyboard(true) end
					if captureBtn.SetPropagateKeyboardInput then captureBtn:SetPropagateKeyboardInput(false) end
					slot:refresh()
				end)

				captureBtn:SetScript("OnKeyDown", function(_, key)
					if mod.capturingSlot ~= slot then return end
					mod:ApplyCapturedBinding(slot, key, false)
				end)

				captureBtn:SetScript("OnMouseDown", function(_, mouseButton)
					if mod.capturingSlot ~= slot then return end
					mod:ApplyCapturedBinding(slot, mouseButton, true)
				end)

				clearBtn:SetScript("OnClick", function()
					mod:ClearCapturedBinding(slot)
				end)

				container._keybindSlot = slot
				AddWidgetRefresher(function()
					slot:refresh()
				end)

				y = y - 82

			elseif item.type == "action" then
				local row = CreateFrame("Frame", nil, container, "BackdropTemplate")
				row:SetSize(cw, 44)
				row:SetPoint("TOPLEFT", container, "TOPLEFT", 0, y)
				ApplyBackdrop(row, 0.08, 0.08, 0.11, 0.85, 1, 1, 1, 0.10)

				local title = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
				title:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -8)
				title:SetText(item.label or "")
				title:SetTextColor(0.95, 0.94, 0.90, 1)

				local desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
				desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
				desc:SetPoint("RIGHT", row, "RIGHT", -130, 0)
				desc:SetJustifyH("LEFT")
				desc:SetText(item.desc or "")
				desc:SetTextColor(0.65, 0.64, 0.60, 1)

				local actBtn = CreateActionBtn(row, 110, 26, item.buttonText or "Run", accent, false)
				actBtn:SetPoint("RIGHT", row, "RIGHT", -10, 0)
				actBtn:SetScript("OnClick", function()
					if item.onClick then item.onClick() end
					self:RefreshCurrentPage()
				end)

				y = y - 50

			elseif item.type == "summary" then
				local card = CreateFrame("Frame", nil, container, "BackdropTemplate")
				card:SetSize(cw, 176)
				card:SetPoint("TOPLEFT", container, "TOPLEFT", 0, y)
				ApplyBackdrop(card, 0.08, 0.08, 0.11, 0.92, accent[1], accent[2], accent[3], 0.35)

				local rows = {}
				for rIdx = 1, 8 do
					local lineFrame = CreateFrame("Frame", nil, card)
					lineFrame:SetSize(cw - 20, 18)
					lineFrame:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -10 - (rIdx - 1) * 20)

					local kFs = lineFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
					kFs:SetPoint("LEFT", lineFrame, "LEFT", 0, 0)
					kFs:SetTextColor(0.75, 0.74, 0.70, 1)

					local vFs = lineFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
					vFs:SetPoint("RIGHT", lineFrame, "RIGHT", 0, 0)
					vFs:SetTextColor(accent[1], accent[2], accent[3], 1)

					lineFrame.kFs = kFs
					lineFrame.vFs = vFs
					lineFrame:Hide()
					rows[rIdx] = lineFrame
				end

				AddWidgetRefresher(function()
					local lines = item.buildLines and item.buildLines() or {}
					for rIdx = 1, #rows do
						local entry = lines[rIdx]
						if entry then
							rows[rIdx].kFs:SetText(entry.label or "")
							rows[rIdx].vFs:SetText(entry.value or "")
							rows[rIdx]:Show()
						else
							rows[rIdx]:Hide()
						end
					end
				end)

				y = y - 184
			end
		end

		container._refreshers = refreshers
		return container
	end

	function mod:Build()
		if self.frame then return self.frame end

		local frame = CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
		frame:SetSize(width, height)
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
		frame:SetFrameStrata("DIALOG")
		frame:SetClampedToScreen(true)
		frame:SetMovable(true)
		frame:EnableMouse(true)
		frame:RegisterForDrag("LeftButton")
		frame:SetScript("OnDragStart", function(f) f:StartMoving() end)
		frame:SetScript("OnDragStop", function(f) f:StopMovingOrSizing() end)
		ApplyBackdrop(frame, 0.05, 0.05, 0.07, 0.96, accent[1], accent[2], accent[3], 0.45)

		-- Top accent bar
		local topRim = frame:CreateTexture(nil, "OVERLAY")
		topRim:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
		topRim:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
		topRim:SetHeight(2)
		topRim:SetColorTexture(accent[1], accent[2], accent[3], 0.90)

		-- Header
		local badge = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		badge:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -14)
		badge:SetText(addonTitle:upper() .. " SETUP")
		badge:SetTextColor(accent[1], accent[2], accent[3], 0.85)

		local closeX = CreateActionBtn(frame, 22, 22, "X", accent, false)
		closeX:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -12)
		closeX:SetScript("OnClick", function()
			self:Close(true)
		end)

		local pageTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		pageTitle:SetPoint("TOPLEFT", badge, "BOTTOMLEFT", 0, -4)
		pageTitle:SetTextColor(1, 0.98, 0.94, 1)

		local pageSubtitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		pageSubtitle:SetPoint("TOPLEFT", pageTitle, "BOTTOMLEFT", 0, -4)
		pageSubtitle:SetPoint("RIGHT", frame, "RIGHT", -24, 0)
		pageSubtitle:SetJustifyH("LEFT")
		pageSubtitle:SetTextColor(0.72, 0.71, 0.66, 1)

		local headerDiv = frame:CreateTexture(nil, "BORDER")
		headerDiv:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -78)
		headerDiv:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -24, -78)
		headerDiv:SetHeight(1)
		headerDiv:SetColorTexture(1, 1, 1, 0.08)

		-- Body container
		local body = CreateFrame("Frame", nil, frame)
		body:SetPoint("TOPLEFT", frame, "TOPLEFT", 24, -88)
		body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 58)

		-- Footer
		local footerDiv = frame:CreateTexture(nil, "BORDER")
		footerDiv:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 24, 52)
		footerDiv:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 52)
		footerDiv:SetHeight(1)
		footerDiv:SetColorTexture(1, 1, 1, 0.08)

		local skipBtn = CreateActionBtn(frame, 74, 26, "Skip", accent, false)
		skipBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 24, 14)
		skipBtn:SetScript("OnClick", function()
			self:Close(true)
		end)

		local stepLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		stepLabel:SetPoint("BOTTOM", frame, "BOTTOM", 0, 26)
		stepLabel:SetTextColor(0.75, 0.74, 0.70, 1)

		local dots = {}
		local dotSpacing = 12
		local totalDots = math.max(1, #pages)
		local startX = -((totalDots - 1) * dotSpacing) / 2
		for i = 1, totalDots do
			local dot = frame:CreateTexture(nil, "OVERLAY")
			dot:SetSize(6, 6)
			dot:SetPoint("BOTTOM", frame, "BOTTOM", startX + (i - 1) * dotSpacing, 14)
			dot:SetColorTexture(1, 1, 1, 0.20)
			dots[i] = dot
		end

		local nextBtn = CreateActionBtn(frame, 86, 26, "Next", accent, true)
		nextBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -24, 14)
		nextBtn:SetScript("OnClick", function()
			if self.currentPage >= #pages then
				self:Close(true)
			else
				self:NextPage()
			end
		end)

		local backBtn = CreateActionBtn(frame, 74, 26, "Back", accent, false)
		backBtn:SetPoint("RIGHT", nextBtn, "LEFT", -8, 0)
		backBtn:SetScript("OnClick", function()
			self:PrevPage()
		end)

		self.pageFrames = {}
		for i, spec in ipairs(pages) do
			self.pageFrames[i] = self:BuildPageContent(body, spec, i)
		end

		frame:Hide()

		frame:SetScript("OnHide", function()
			self:CancelCapture()
			if not self._suppressMarkSeen then
				self:MarkSeen()
			end
		end)

		if type(UISpecialFrames) == "table" and frameName then
			local listed = false
			for _, v in ipairs(UISpecialFrames) do
				if v == frameName then listed = true; break end
			end
			if not listed then
				table.insert(UISpecialFrames, frameName)
			end
		end

		self.frame = frame
		self.pageTitle = pageTitle
		self.pageSubtitle = pageSubtitle
		self.stepLabel = stepLabel
		self.dots = dots
		self.skipBtn = skipBtn
		self.backBtn = backBtn
		self.nextBtn = nextBtn
		return frame
	end

	function mod:RefreshCurrentPage()
		if not self.frame or #pages == 0 then return end
		local idx = math.max(1, math.min(self.currentPage or 1, #pages))
		self.currentPage = idx
		local spec = pages[idx]

		if self.pageTitle then self.pageTitle:SetText(spec.title or "") end
		if self.pageSubtitle then self.pageSubtitle:SetText(spec.subtitle or "") end
		if self.stepLabel then
			self.stepLabel:SetText(string.format("Step %d of %d", idx, #pages))
		end

		for i, pf in ipairs(self.pageFrames or {}) do
			if i == idx then
				for _, fn in ipairs(pf._refreshers or {}) do fn() end
				pf:Show()
			else
				pf:Hide()
			end
		end

		for i, dot in ipairs(self.dots or {}) do
			if i == idx then
				dot:SetColorTexture(accent[1], accent[2], accent[3], 0.95)
			else
				dot:SetColorTexture(1, 1, 1, 0.20)
			end
		end

		if self.backBtn then
			self.backBtn:SetWizardEnabled(idx > 1)
		end
		if self.nextBtn and self.nextBtn.label then
			self.nextBtn.label:SetText(idx >= #pages and "Finish" or "Next")
		end
	end

	function mod:GoToPage(idx)
		if #pages == 0 then return end
		self:CancelCapture()
		self.currentPage = math.max(1, math.min(idx or 1, #pages))
		self:RefreshCurrentPage()
	end

	function mod:NextPage()
		self:GoToPage((self.currentPage or 1) + 1)
	end

	function mod:PrevPage()
		self:GoToPage((self.currentPage or 1) - 1)
	end

	function mod:Open(force, pageIndex)
		if not IsAllowed() then return false end
		if not force and self:IsSeen() then return false end
		if InCombatLockdown and InCombatLockdown() then
			self.pendingManualOpen = true
			self.pausedPage = pageIndex or self.currentPage or 1
			ns:Print("Setup wizard will open after combat.")
			return false
		end
		if self.inCinematic then
			if force then
				self.pendingManualOpen = true
				self.pausedPage = pageIndex or self.currentPage or 1
			end
			return false
		end

		self:Build()
		self.pendingAutoOpen = false
		self.pendingManualOpen = false
		self.pausedForCombat = false
		self.pausedForCinematic = false
		self.currentPage = pageIndex or 1
		self:RefreshCurrentPage()
		self.frame:Show()
		return true
	end

	function mod:Close(markSeen)
		self:CancelCapture()
		if markSeen then
			self:MarkSeen()
		end
		if self.frame and self.frame:IsShown() then
			if not markSeen then
				self._suppressMarkSeen = true
			end
			self.frame:Hide()
			self._suppressMarkSeen = false
		end
	end

	function mod:TryOpenPending()
		if not IsAllowed() then return end
		if self.inCinematic or (InCombatLockdown and InCombatLockdown()) then return end

		if self.pausedForCombat or self.pausedForCinematic then
			local resumePage = self.pausedPage or self.currentPage or 1
			local wasManual = self.pausedWasManual
			self.pausedForCombat = false
			self.pausedForCinematic = false
			self.pausedWasManual = false
			self:Open(wasManual, resumePage)
		elseif self.pendingManualOpen then
			local page = self.pausedPage or 1
			self:Open(true, page)
		elseif self.pendingAutoOpen and not self:IsSeen() then
			self:Open(false, 1)
		end
	end

	function mod:OnLogin()
		if not IsAllowed() then return end

		ns:On("PLAYER_REGEN_DISABLED", function()
			self:CancelCapture()
			if self.frame and self.frame:IsShown() then
				self.pausedForCombat = true
				self.pausedPage = self.currentPage or 1
				self.pausedWasManual = self:IsSeen()
				self:Close(false)
			end
		end)

		ns:On("PLAYER_REGEN_ENABLED", function()
			self:TryOpenPending()
		end)

		local function OnCinematicStart()
			self.inCinematic = true
			if self.frame and self.frame:IsShown() then
				self.pausedForCinematic = true
				self.pausedPage = self.currentPage or 1
				self.pausedWasManual = self:IsSeen()
				self:Close(false)
			end
		end
		local function OnCinematicStop()
			self.inCinematic = false
			self:TryOpenPending()
		end
		ns:On("CINEMATIC_START", OnCinematicStart)
		ns:On("PLAY_MOVIE", OnCinematicStart)
		ns:On("CINEMATIC_STOP", OnCinematicStop)
		ns:On("STOP_MOVIE", OnCinematicStop)

		if not self:IsSeen() then
			self.pendingAutoOpen = true
			if C_Timer and C_Timer.After then
				C_Timer.After(delaySeconds, function()
					if self.pendingAutoOpen and not self:IsSeen() then
						self:TryOpenPending()
					end
				end)
			else
				self:TryOpenPending()
			end
		end
	end

	return mod
end
