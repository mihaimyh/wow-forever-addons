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
