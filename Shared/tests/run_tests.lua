-- Offline unit test suite for Shared/PulseCore.lua and Shared/PulseUI.lua (WoW: Forever 16001)
-- Run from repo root:
--   npx --yes --package=fengari-node-cli fengari Shared/tests/run_tests.lua

local passed, failed = 0, 0

local function Assert(cond, msg)
	if not cond then
		error("ASSERTION FAILED: " .. tostring(msg), 2)
	end
end

local function AssertEq(actual, expected, msg)
	if actual ~= expected then
		error(string.format("ASSERTION FAILED: %s (expected=%s, actual=%s)",
			tostring(msg), tostring(expected), tostring(actual)), 2)
	end
end

local function Test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
		print("[PASS] " .. name)
	else
		failed = failed + 1
		print("[FAIL] " .. name .. "\n       " .. tostring(err))
	end
end

local function CreateEnv(opts)
	opts = opts or {}
	local inCombat = opts.inCombat or false
	local frames = {}
	local printed = {}
	local aurasSecret = opts.aurasSecret or false
	local knownSpells = opts.knownSpells or {}
	local inBookSpells = opts.inBookSpells or {}
	local spellInfoById = opts.spellInfoById or {}

	local function MakeSecret(v)
		return setmetatable({ __secret = true, val = v }, {
			__tostring = function() error("secret value converted to string") end,
		})
	end

	local env = {
		WOW_PROJECT_ID = 18,
		WOW_PROJECT_CAMELOT = 18,
		UNKNOWNOBJECT = "Unknown",
		issecretvalue = function(v) return type(v) == "table" and rawget(v, "__secret") == true end,
		issecrettable = function(v) return type(v) == "table" and rawget(v, "__secret") == true end,
		InCombatLockdown = function() return inCombat end,
		date = function() return "12:00:00" end,
		strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end,
		print = function(...)
			local parts = {}
			for i = 1, select("#", ...) do
				parts[i] = tostring(select(i, ...))
			end
			printed[#printed + 1] = table.concat(parts, " ")
		end,
		CreateFrame = function()
			local f = { _events = {}, _scripts = {}, _shown = true, _alpha = 1 }
			local function MakeReg()
				local r = { _shown = true, _text = "" }
				function r:SetPoint() end
				function r:SetSize() end
				function r:SetWidth() end
				function r:SetHeight() end
				function r:SetColorTexture() end
				function r:SetText(t) self._text = t end
				function r:GetText() return self._text end
				function r:SetTextColor() end
				function r:SetJustifyH() end
				function r:SetWordWrap() end
				function r:Show() self._shown = true end
				function r:Hide() self._shown = false end
				return r
			end
			function f:RegisterEvent(ev)
				if opts.blockedEvents and opts.blockedEvents[ev] then
					error("blocked event")
				end
				self._events[ev] = true
			end
			function f:UnregisterEvent(ev) self._events[ev] = nil end
			function f:SetScript(name, fn) self._scripts[name] = fn end
			function f:GetScript(name) return self._scripts[name] end
			function f:CreateTexture() return MakeReg() end
			function f:CreateFontString() return MakeReg() end
			function f:SetAllPoints() end
			function f:SetPoint() end
			function f:SetSize() end
			function f:SetFrameStrata() end
			function f:SetClampedToScreen() end
			function f:SetMovable() end
			function f:EnableMouse() end
			function f:RegisterForDrag() end
			function f:SetBackdrop() end
			function f:SetBackdropColor() end
			function f:SetBackdropBorderColor() end
			function f:EnableKeyboard() end
			function f:SetPropagateKeyboardInput() end
			function f:Enable() end
			function f:Disable() end
			function f:SetText(t) self._text = t end
			function f:GetText() return self._text or "" end
			function f:HighlightText() self._highlighted = true end
			function f:SetFocus() self._focused = true end
			function f:ClearFocus() self._focused = false end
			function f:SetAutoFocus() end
			function f:SetMultiLine() end
			function f:SetFontObject() end
			function f:SetTextInsets() end
			function f:SetCursorPosition() end
			function f:SetScrollChild(ch) self._scrollChild = ch end
			function f:SetVerticalScroll(v) self._vScroll = v end
			function f:GetVerticalScroll() return self._vScroll or 0 end
			function f:GetVerticalScrollRange() return 100 end
			function f:EnableMouseWheel(v) self._mouseWheel = v and true or false end
			function f:SetAlpha(a) self._alpha = a end
			function f:Show() self._shown = true end
			function f:Hide()
				self._shown = false
				if self._scripts.OnHide then self._scripts.OnHide(self) end
			end
			function f:IsShown() return self._shown end
			frames[#frames + 1] = f
			return f
		end,
		UISpecialFrames = {},
		UnitFullName = function() return "Tester", "Forever" end,
		GetRealmName = function() return "Forever" end,
		IsAltKeyDown = function() return false end,
		IsControlKeyDown = function() return false end,
		IsShiftKeyDown = function() return false end,
		C_Secrets = {
			ShouldAurasBeSecret = function() return aurasSecret end,
		},
		C_Spell = {
			GetSpellIDForSpellIdentifier = function(name) return knownSpells[name] end,
			GetSpellInfo = function(id) return spellInfoById[id] end,
		},
		C_SpellBook = {
			IsSpellKnown = function(id)
				for _, kid in pairs(knownSpells) do
					if kid == id then return true end
				end
				return false
			end,
			IsSpellKnownOrInSpellBook = function(id)
				return inBookSpells[id] == true
			end,
		},
		C_ClassColor = {
			GetClassColor = function(tok)
				if type(tok) == "table" and rawget(tok, "__secret") then
					return { r = MakeSecret(1), g = MakeSecret(0), b = MakeSecret(0) }
				end
				if tok == "PALADIN" then
					return {
						GetRGB = function() return 0.96, 0.55, 0.73 end,
					}
				end
				return nil
			end,
		},
		RAID_CLASS_COLORS = {
			MAGE = { r = 0.25, g = 0.78, b = 0.92 },
		},
	}

	setmetatable(env, { __index = _G })
	env._G = env

	local ns = {}
	for _, file in ipairs({ "Shared/PulseCore.lua", "Shared/PulseUI.lua", "Shared/PulseWheel.lua", "Shared/PulseWizard.lua" }) do
		local chunk, err = loadfile(file, "t", env)
		if not chunk then error("Failed to load " .. file .. ": " .. tostring(err)) end
		chunk("TestAddon", ns)
	end

	return {
		env = env,
		ns = ns,
		printed = printed,
		MakeSecret = MakeSecret,
		SetCombat = function(v)
			inCombat = v
			if not v then
				for _, f in ipairs(frames) do
					if f._events["PLAYER_REGEN_ENABLED"] and f._scripts.OnEvent then
						f._scripts.OnEvent(f, "PLAYER_REGEN_ENABLED")
					end
				end
			end
		end,
		Fire = function(ev, ...)
			for _, f in ipairs(frames) do
				if f._events[ev] and f._scripts.OnEvent then
					f._scripts.OnEvent(f, ev, ...)
				end
			end
		end,
	}
end

Test("1. ApplyDefaults and ClampScale", function()
	local c = CreateEnv()
	local db = { a = 1, nested = { x = 10 } }
	c.ns.ApplyDefaults(db, { a = 99, b = 2, nested = { x = 0, y = 20 } })
	AssertEq(db.a, 1, "Existing scalar preserved")
	AssertEq(db.b, 2, "Missing scalar filled")
	AssertEq(db.nested.x, 10, "Existing nested preserved")
	AssertEq(db.nested.y, 20, "Missing nested filled")

	AssertEq(c.ns.ClampScale(nil), nil, "nil stays nil")
	AssertEq(c.ns.ClampScale(0.1), 0.5, "Clamps low to 0.5")
	AssertEq(c.ns.ClampScale(3.5), 2.0, "Clamps high to 2.0")
	AssertEq(c.ns.ClampScale(1.25), 1.25, "In-range preserved")
end)

Test("2. Secret-value, readability, SafeBool, Safe, and unit helpers", function()
	local c = CreateEnv({ aurasSecret = true })
	local sec = c.MakeSecret(42)

	AssertEq(c.ns.IsSecret(sec), true, "Dot call IsSecret detects secret")
	AssertEq(c.ns:IsSecret(sec), true, "Colon call :IsSecret detects secret")
	AssertEq(c.ns:IsSecret(nil), false, "Colon call :IsSecret(nil) is false")
	AssertEq(c.ns.IsSecret("ok"), false, "Plain string is not secret")

	AssertEq(c.ns.IsReadable(sec), false, "Secret is not readable")
	AssertEq(c.ns.IsReadable({}), false, "Plain table is not readable")
	AssertEq(c.ns.IsReadable(123), true, "Number is readable")
	AssertEq(c.ns.IsReadable(false), true, "Boolean false is readable")
	AssertEq(c.ns.AreAurasSecret(), true, "AreAurasSecret reads C_Secrets")

	AssertEq(c.ns.SafeBool(function() return sec end), nil, "SafeBool returns nil on secret")
	AssertEq(c.ns.SafeBool(function() error("boom") end), nil, "SafeBool returns nil on error")
	AssertEq(c.ns.SafeBool(function() return 1 end), true, "SafeBool coerces readable truthy")
	AssertEq(c.ns.SafeBool(function() return false end), false, "SafeBool preserves false")

	AssertEq(c.ns.Safe(sec, "?"), "secret", "Safe formats secret safely")
	AssertEq(c.ns.Safe(nil, "fallback"), "fallback", "Safe returns fallback for nil")
	AssertEq(c.ns.Safe({}, "?"), "table", "Safe formats table")

	c.env.UnitGUID = function() return sec end
	c.env.UnitName = function() return "Thrall" end
	c.env.UnitClass = function() return "Mage", "MAGE" end
	AssertEq(c.ns.SafeUnitGUID("target"), nil, "SafeUnitGUID rejects secret")
	AssertEq(c.ns.SafeUnitName("target"), "Thrall", "SafeUnitName reads plain name")
	AssertEq(c.ns.SafeUnitClass("target"), "MAGE", "SafeUnitClass reads file token")

	local okP, pr, pg, pb = c.ns.GetClassColorRGB("PALADIN", false)
	AssertEq(okP, true, "PALADIN class color from C_ClassColor")
	AssertEq(pr, 0.96, "PALADIN r")
	local okM, mr = c.ns.GetClassColorRGB("MAGE", false)
	AssertEq(okM, true, "MAGE fallback from RAID_CLASS_COLORS")
	AssertEq(mr, 0.25, "MAGE r")
	local okS, sr = c.ns.GetClassColorRGB(sec, true)
	AssertEq(okS, true, "Secret class token allowed when allowSecret=true")
	AssertEq(c.ns.IsSecret(sr), true, "Secret RGB channel passed through")
end)

Test("3. Forever surname helpers & ForEachGroupUnit", function()
	local c = CreateEnv()
	local sec = c.MakeSecret("x")
	AssertEq(c.ns.NormalizePlayerName("  Johnathan Doe-Camelot (*) "), "Johnathan Doe", "Normalizes surname + realm")
	AssertEq(c.ns.NormalizePlayerName("Unknown"), nil, "Unknown rejected")
	AssertEq(c.ns.NormalizePlayerName(sec), nil, "Secret rejected")

	local full, first, last = c.ns.SplitPlayerName("Johnathan Doe-Realm")
	AssertEq(full, "Johnathan Doe", "Full surname")
	AssertEq(first, "Johnathan", "First name")
	AssertEq(last, "Doe", "Last name")

	local keys = c.ns.GetPlayerNameKeys("Johnathan Doe")
	AssertEq(#keys, 2, "Two keys for surname")
	AssertEq(c.ns.SamePlayerName("Johnathan Doe", "Johnathan"), true, "Matches surname vs first name")
	AssertEq(c.ns.SamePlayerName("Johnathan", "John"), false, "No partial-word match")

	c.env.IsInGroup = function() return true end
	c.env.IsInRaid = function() return false end
	c.env.GetNumGroupMembers = function() return 3 end
	local seen = {}
	local hit = c.ns.ForEachGroupUnit(function(u)
		seen[#seen + 1] = u
		if u == "party2" then return "found", 2 end
	end)
	AssertEq(hit, "found", "ForEachGroupUnit returns early on non-nil")
	AssertEq(#seen, 2, "Stopped at party2")
end)

Test("4. Spell & proc-safe cast filtering (IsPlayerSpellCast & IsSealBuffCast)", function()
	local c = CreateEnv({
		knownSpells = {
			["Seal of Command"] = 20375,
			["Holy Strike"] = 678,
			["Exorcism"] = 879,
		},
		inBookSpells = {
			[20375] = true,
			[678] = true,
			[879] = true,
			[20920] = true, -- lower learned rank
		},
		spellInfoById = {
			[20375] = { name = "Seal of Command" },
			[20424] = { name = "Seal of Command" },
			[1399901] = { name = "Holy Strike" },
			[20920] = { name = "Holy Strike" },
			[879] = { name = "Exorcism" },
		},
	})

	AssertEq(c.ns.GetSpellNameByID(20375), "Seal of Command", "GetSpellNameByID resolves name")
	AssertEq(c.ns.IsSpellKnownByName("Seal of Command"), true, "IsSpellKnownByName true")
	AssertEq(c.ns.IsSealBuffCast(20375, "Seal of Command"), true, "Real Seal of Command allowed")
	AssertEq(c.ns.IsSealBuffCast(20424, "Seal of Command"), false, "Known Seal proc ID 20424 blocked")
	AssertEq(c.ns.IsSealBuffCast(20375, "Holy Strike"), false, "Non-seal rejected by IsSealBuffCast")
	AssertEq(c.ns.IsPlayerSpellCast(1399901, "Holy Strike"), false, "Unlearned proc ID sharing known spell name blocked")
	AssertEq(c.ns.IsPlayerSpellCast(20920, "Holy Strike"), true, "Learned spellbook rank allowed via IsSpellKnownOrInSpellBook")
	AssertEq(c.ns.IsPlayerSpellCast(879, "Exorcism", { [879] = true }), false, "extraProcIDs overrides allow")
end)

Test("5. Event bus (blocked, safeEvents, Off), RunOutOfCombat, Print & Modules", function()
	local c = CreateEnv({ blockedEvents = { SECRET_EVT = true } })
	c.ns.db = {}
	c.ns.printColor = "efc761"
	local captured = {}
	c.ns._onPrintLine = function(line) captured[#captured + 1] = line end

	c.ns:On("SECRET_EVT", function() end)
	AssertEq(c.ns:IsEventBlocked("SECRET_EVT"), true, "Blocked event recorded")
	Assert(#captured >= 1, "_onPrintLine hook invoked")

	c.ns.safeEvents = true
	local calls = 0
	local fn = function()
		calls = calls + 1
		error("handler oops")
	end
	c.ns:On("CUSTOM_EVT", fn)
	c.Fire("CUSTOM_EVT")
	AssertEq(calls, 1, "Handler ran once")
	Assert(type(c.ns.db.lastError) == "string" and c.ns.db.lastError:find("handler oops", 1, true) ~= nil,
		"safeEvents recorded error")
	c.ns:Off("CUSTOM_EVT", fn)
	c.Fire("CUSTOM_EVT")
	AssertEq(calls, 1, "Off unregistered handler")

	local ran = false
	c.SetCombat(true)
	c.ns:RunOutOfCombat(function() ran = true end)
	AssertEq(ran, false, "Queued during combat")
	c.SetCombat(false)
	AssertEq(ran, true, "Flushed on PLAYER_REGEN_ENABLED")

	local m1 = c.ns:NewModule("Alpha")
	local initOk = false
	m1.OnInitialize = function(self) initOk = (self == m1) end
	local m2 = c.ns:NewModule("Beta")
	m2.OnInitialize = function() error("bad init") end
	c.ns:InitModules("OnInitialize", false)
	AssertEq(initOk, true, "Alpha initialized")
	Assert(c.ns.db.lastError:find("Beta:OnInitialize", 1, true) ~= nil, "Beta error recorded")
end)

Test("6. PulseUI: pixels, ClassColoredName, SyncSecureAnchor, GetMasque, Settings helpers", function()
	local c = CreateEnv()
	local ui = c.ns.PulseUI
	c.ns.DEFAULTS = { enabled = true, scale = 1.25, mode = "pill" }
	c.ns.db = { enabled = true, scale = 1.25, mode = "pill" }

	-- PixelUtil fallback & direct use
	local region = {
		SetSize = function(self, w, h) self.w, self.h = w, h end,
		SetWidth = function(self, w) self.w = w end,
		SetHeight = function(self, h) self.h = h end,
	}
	ui.SetPixelSize(region, 100, 40)
	AssertEq(region.w, 100, "Fallback SetSize w")
	AssertEq(region.h, 40, "Fallback SetSize h")

	c.env.PixelUtil = {
		SetSize = function(r, w, h) r.pw, r.ph = w * 2, h * 2 end,
		SetWidth = function(r, w) r.pw = w * 2 end,
		SetHeight = function(r, h) r.ph = h * 2 end,
	}
	ui.SetPixelSize(region, 50, 20)
	AssertEq(region.pw, 100, "PixelUtil SetSize w")
	AssertEq(region.ph, 40, "PixelUtil SetSize h")

	c.env.UnitClass = function() return "Paladin", "PALADIN" end
	AssertEq(ui.ClassColoredName("party1", "Bob"), "|cfff58cbaBob|r", "ClassColoredName formats RGB hex")

	-- SyncSecureAnchor
	c.env.UIParent = {}
	local parentFrame = { GetScale = function() return 1.2 end }
	local targetRegion = {
		GetCenter = function() return 250, 300 end,
		GetSize = function() return 44, 44 end,
	}
	local btn = {
		SetScale = function(self, s) self.s = s end,
		ClearAllPoints = function(self) self.cleared = true end,
		SetSize = function(self, w, h) self.w, self.h = w, h end,
		SetPoint = function(self, ...) self.pt = { ... } end,
	}
	c.SetCombat(true)
	ui.SyncSecureAnchor(btn, targetRegion, parentFrame)
	AssertEq(btn.s, nil, "SyncSecureAnchor does nothing in combat")
	c.SetCombat(false)
	ui.SyncSecureAnchor(btn, targetRegion, parentFrame)
	AssertEq(btn.s, 1.2, "SyncSecureAnchor copies scale")
	AssertEq(btn.w, 44, "SyncSecureAnchor copies size")
	AssertEq(btn.pt[4], 250, "SyncSecureAnchor copies cx")
	AssertEq(btn.pt[5], 300, "SyncSecureAnchor copies cy")

	-- GetMasque
	AssertEq(ui.GetMasque(), nil, "GetMasque nil without LibStub")
	local fakeMasque = { Group = function() return {} end }
	c.env.LibStub = function() return fakeMasque end
	AssertEq(ui.GetMasque(), fakeMasque, "GetMasque returns Masque when present")

	-- Settings helpers
	local registered = {}
	local inits = {}
	local sliders, dropdowns, checkboxes = 0, 0, 0
	c.env.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
	c.env.CreateSettingsListSectionHeaderInitializer = function(t) return { header = t } end
	c.env.CreateSettingsButtonInitializer = function(l, b) return { label = l, button = b } end
	c.env.Settings = {
		VarType = { Boolean = "bool", Number = "num", String = "str" },
		RegisterAddOnSetting = function(_, name, var, tbl, typ, lbl, def)
			local s = {
				name = name, var = var, tbl = tbl, typ = typ, lbl = lbl, def = def,
				SetValueChangedCallback = function(self, fn) self.cb = fn end,
				SetValue = function(self, v) self.synced = v end,
			}
			registered[var] = s
			return s
		end,
		CreateCheckbox = function() checkboxes = checkboxes + 1 end,
		CreateSliderOptions = function() return { SetLabelFormatter = function() end } end,
		CreateSlider = function() sliders = sliders + 1 end,
		CreateDropdown = function() dropdowns = dropdowns + 1 end,
		CreateControlTextContainer = function() return { Add = function() end, GetData = function() return {} end } end,
	}
	local layout = { AddInitializer = function(_, obj) inits[#inits + 1] = obj end }
	local map = {}
	local changed = 0
	ui.AddSectionHeader(layout, "General")
	ui.AddCheckbox({}, map, "Test_Enabled", "enabled", "Enabled", "Tip", function() changed = changed + 1 end)
	ui.AddSlider({}, map, "Test_Scale", "scale", "Scale", 0.5, 2.0, 0.05, "Tip", function() changed = changed + 1 end)
	ui.AddDropdown({}, map, "Test_Mode", "mode", "Mode", "Tip", function() return {} end, function() changed = changed + 1 end)
	ui.AddActionButton(layout, "Pos", "Reset", function() end, "Tip")

	AssertEq(checkboxes, 1, "Checkbox created")
	AssertEq(sliders, 1, "Slider created")
	AssertEq(dropdowns, 1, "Dropdown created")
	AssertEq(#inits, 2, "Section header & button initializers added")
	map.enabled.cb()
	map.scale.cb()
	map.mode.cb()
	AssertEq(changed, 3, "Callbacks invoked")
	ui.SyncSetting(map, "enabled", false)
	AssertEq(map.enabled.synced, false, "SyncSetting preserves explicit false")
end)

Test("7. PulseWizard: key normalization, per-char seen tracking, and combat pause/resume", function()
	local c = CreateEnv()
	local pw = c.ns.PulseWizard
	Assert(pw ~= nil, "PulseWizard attached to ns")

	-- NormalizeCapturedKey
	local k1, a1 = pw.NormalizeCapturedKey("q", false, true, false, false)
	AssertEq(k1, "ALT-Q", "ALT+q normalizes to ALT-Q")
	AssertEq(a1, "bind", "ALT+q action is bind")

	local k2, a2 = pw.NormalizeCapturedKey("MiddleButton", true, false, false, false)
	AssertEq(k2, "BUTTON3", "MiddleButton maps to BUTTON3")
	AssertEq(a2, "bind", "MiddleButton action is bind")

	local k3, a3 = pw.NormalizeCapturedKey("Button4", true, false, true, false)
	AssertEq(k3, "CTRL-BUTTON4", "CTRL+Button4 maps to CTRL-BUTTON4")
	AssertEq(a3, "bind", "CTRL+Button4 action is bind")

	local _, aShift = pw.NormalizeCapturedKey("LSHIFT", false, false, false, true)
	AssertEq(aShift, "ignore", "Bare LSHIFT is ignored")

	local _, aLeft = pw.NormalizeCapturedKey("LeftButton", true, false, false, false)
	AssertEq(aLeft, "ignore", "Bare LeftButton is ignored")

	local kRightMod, aRightMod = pw.NormalizeCapturedKey("RightButton", true, true, false, false)
	AssertEq(kRightMod, "ALT-BUTTON2", "ALT+RightButton maps to ALT-BUTTON2")
	AssertEq(aRightMod, "bind", "ALT+RightButton binds")

	local _, aEsc = pw.NormalizeCapturedKey("ESCAPE", false, false, false, false)
	AssertEq(aEsc, "cancel", "ESCAPE cancels capture")

	AssertEq(pw.GetCharacterKey(), "Tester-Forever", "GetCharacterKey formats Name-Realm")

	-- Class-agnostic attach & per-char tracking + combat pause/resume
	c.ns.db = { mode = "a" }
	local wiz = {}
	pw.Attach(wiz, {
		addonTitle = "TestAddon",
		frameName = "TestAddonWizardFrame",
		pages = {
			{
				id = "p1",
				title = "Step 1",
				subtitle = "Sub 1",
				items = {
					{
						type = "cards",
						get = function() return c.ns.db.mode end,
						set = function(v) c.ns.db.mode = v end,
						options = {
							{ value = "a", title = "A", desc = "Option A" },
							{ value = "b", title = "B", desc = "Option B" },
						},
					},
				},
			},
			{ id = "p2", title = "Step 2", subtitle = "Sub 2", items = {} },
		},
	})

	wiz:OnLogin()
	AssertEq(wiz.frame:IsShown(), true, "Auto-opens on unseen character when C_Timer is absent")
	AssertEq(wiz:IsSeen(), false, "Opening does not mark seen until finished/closed")

	wiz:NextPage()
	AssertEq(wiz.currentPage, 2, "NextPage advances to step 2")

	c.SetCombat(true)
	c.Fire("PLAYER_REGEN_DISABLED")
	AssertEq(wiz.frame:IsShown(), false, "Hides during combat")
	AssertEq(wiz.pausedForCombat, true, "Marks pausedForCombat")
	AssertEq(wiz:IsSeen(), false, "Combat pause does not mark seen")

	c.SetCombat(false)
	c.Fire("PLAYER_REGEN_ENABLED")
	AssertEq(wiz.frame:IsShown(), true, "Reopens after combat")
	AssertEq(wiz.currentPage, 2, "Restores paused page 2")

	wiz:Close(true)
	AssertEq(wiz.frame:IsShown(), false, "Closes on Finish/Skip")
	AssertEq(wiz:IsSeen(), true, "Marks character as seen after Close(true)")
	AssertEq(c.ns.db.wizardSeenByChar["Tester-Forever"], 1, "Persists version 1 under Name-Realm")
end)

Test("8. PulseWheel.ParseMouseBinding: parses mouse buttons/modifiers and protects LMB/RMB", function()
	local c = CreateEnv()
	local pw = c.ns.PulseWheel
	Assert(pw ~= nil, "PulseWheel attached to ns")

	local b3 = pw.ParseMouseBinding("BUTTON3")
	Assert(b3 ~= nil, "BUTTON3 parses")
	AssertEq(b3.typeAttr, "type3", "BUTTON3 maps to type3")
	AssertEq(b3.clickAttr, "clickbutton3", "BUTTON3 maps to clickbutton3")

	local mid = pw.ParseMouseBinding("middlebutton")
	Assert(mid ~= nil, "MiddleButton parses case-insensitively")
	AssertEq(mid.typeAttr, "type3", "MiddleButton maps to type3")
	AssertEq(mid.clickAttr, "clickbutton3", "MiddleButton maps to clickbutton3")

	local b4 = pw.ParseMouseBinding("BUTTON4")
	AssertEq(b4 and b4.typeAttr, "type4", "BUTTON4 maps to type4")
	AssertEq(b4 and b4.clickAttr, "clickbutton4", "BUTTON4 maps to clickbutton4")

	local b5 = pw.ParseMouseBinding("BUTTON5")
	AssertEq(b5 and b5.typeAttr, "type5", "BUTTON5 maps to type5")
	AssertEq(b5 and b5.clickAttr, "clickbutton5", "BUTTON5 maps to clickbutton5")

	local alt1 = pw.ParseMouseBinding("ALT-BUTTON1")
	AssertEq(alt1 and alt1.typeAttr, "alt-type1", "ALT-BUTTON1 maps to alt-type1")
	AssertEq(alt1 and alt1.clickAttr, "alt-clickbutton1", "ALT-BUTTON1 maps to alt-clickbutton1")

	local shift2 = pw.ParseMouseBinding("SHIFT-BUTTON2")
	AssertEq(shift2 and shift2.typeAttr, "shift-type2", "SHIFT-BUTTON2 maps to shift-type2")
	AssertEq(shift2 and shift2.clickAttr, "shift-clickbutton2", "SHIFT-BUTTON2 maps to shift-clickbutton2")

	local ctrl3 = pw.ParseMouseBinding("CTRL-BUTTON3")
	AssertEq(ctrl3 and ctrl3.typeAttr, "ctrl-type3", "CTRL-BUTTON3 maps to ctrl-type3")
	AssertEq(ctrl3 and ctrl3.clickAttr, "ctrl-clickbutton3", "CTRL-BUTTON3 maps to ctrl-clickbutton3")

	local multi = pw.ParseMouseBinding("SHIFT-ALT-CTRL-BUTTON5")
	AssertEq(multi and multi.typeAttr, "alt-ctrl-shift-type5", "Multi-modifier normalizes to alt-ctrl-shift order")
	AssertEq(multi and multi.clickAttr, "alt-ctrl-shift-clickbutton5", "Multi-modifier clickbutton matches order")

	AssertEq(pw.ParseMouseBinding("BUTTON1"), nil, "Unmodified BUTTON1 is never hijacked")
	AssertEq(pw.ParseMouseBinding("BUTTON2"), nil, "Unmodified BUTTON2 is never hijacked")
	AssertEq(pw.ParseMouseBinding("LeftButton"), nil, "Unmodified LeftButton is never hijacked")
	AssertEq(pw.ParseMouseBinding("RightButton"), nil, "Unmodified RightButton is never hijacked")

	AssertEq(pw.ParseMouseBinding("F"), nil, "Keyboard key returns nil")
	AssertEq(pw.ParseMouseBinding("ALT-Q"), nil, "Modified keyboard key returns nil")
	AssertEq(pw.ParseMouseBinding("MOUSEWHEELUP"), nil, "Mouse wheel returns nil")
	AssertEq(pw.ParseMouseBinding(""), nil, "Empty string returns nil")
	AssertEq(pw.ParseMouseBinding(nil), nil, "nil returns nil")
end)

Test("9. PulseUI.ShowFeedbackDialog & ns:RecordError hook: copyable links, snapshot refresh, and error callback", function()
	local c = CreateEnv()
	c.ns.db = {}
	local errCalled = 0
	local lastWhere, lastErr
	c.ns._onErrorRecorded = function(where, err)
		errCalled = errCalled + 1
		lastWhere, lastErr = where, err
	end
	c.ns:RecordError("UI:Refresh", "boom")
	AssertEq(errCalled, 1, "_onErrorRecorded fires on RecordError")
	AssertEq(lastWhere, "UI:Refresh", "where forwarded to _onErrorRecorded")
	AssertEq(lastErr, "boom", "err forwarded to _onErrorRecorded")

	local snapCount = 0
	local dlg = c.ns.PulseUI.ShowFeedbackDialog({
		addonTitle = "TestPulse",
		frameName = "TestPulseFeedbackDialog",
		focus = "bug",
		links = {
			{ label = "CurseForge", desc = "Comments", url = "https://www.curseforge.com/wow/addons/test" },
			{ label = "GitHub Issues", desc = "Bugs", url = "https://github.com/example/issues" },
		},
		buildSnapshot = function()
			snapCount = snapCount + 1
			return "Snapshot #" .. snapCount
		end,
	})

	AssertEq(dlg:IsShown(), true, "Feedback dialog is shown")
	AssertEq(#dlg._linkBoxes, 2, "Two link boxes rendered")
	AssertEq(dlg._linkBoxes[1].editBox:GetText(), "https://www.curseforge.com/wow/addons/test", "CurseForge URL populated")
	AssertEq(dlg._linkBoxes[2].editBox:GetText(), "https://github.com/example/issues", "GitHub URL populated")
	AssertEq(dlg._snapshotBox:GetText(), "Snapshot #1", "Snapshot populated on open")
	AssertEq(dlg._snapshotBox._focused, true, "focus='bug' focuses snapshot box")
	AssertEq(dlg._snapshotBox._highlighted, true, "focus='bug' highlights snapshot box")

	-- User edit on read-only URL box reverts back to canonical URL
	local urlBox = dlg._linkBoxes[1].editBox
	urlBox:SetText("tampered")
	urlBox:GetScript("OnTextChanged")(urlBox, true)
	AssertEq(urlBox:GetText(), "https://www.curseforge.com/wow/addons/test", "Read-only URL box reverts user edits")

	-- Refresh button updates snapshot
	dlg._refreshBtn:GetScript("OnClick")(dlg._refreshBtn)
	AssertEq(dlg._snapshotBox:GetText(), "Snapshot #2", "Refresh updates snapshot text")

	-- Escape hides dialog
	dlg._snapshotBox:GetScript("OnEscapePressed")(dlg._snapshotBox)
	AssertEq(dlg:IsShown(), false, "Escape hides feedback dialog")
end)

print(string.format("\nResults: %d passed, %d failed", passed, failed))
if failed > 0 then
	os.exit(1)
end
