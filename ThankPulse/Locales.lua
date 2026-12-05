local addonName, ns = ...

-------------------------------------------------------------------------------
-- ThankPulse Locales — Client-localized thank-you templates & safe formatting
-------------------------------------------------------------------------------
ns.LOCALE_TEMPLATES = {
	enUS = "Thanks for {buff}!",
	enGB = "Thanks for {buff}!",
	ruRU = "Спасибо за {buff}!",
	deDE = "Danke für {buff}!",
	frFR = "Merci pour {buff} !",
	esES = "¡Gracias por {buff}!",
	esMX = "¡Gracias por {buff}!",
	ptBR = "Obrigado por {buff}!",
	ptPT = "Obrigado por {buff}!",
	itIT = "Grazie per {buff}!",
	koKR = "{buff} 감사합니다!",
	zhCN = "谢谢你的{buff}！",
	zhTW = "謝謝你的{buff}！",
}

ns.LOCALE_SEPARATORS = {
	zhCN = "、",
	zhTW = "、",
}

local MAX_CHAT_BYTES = 255

function ns.GetClientLocale()
	if GetLocale then
		local ok, loc = pcall(GetLocale)
		if ok and ns.IsReadable(loc) and type(loc) == "string" and loc ~= "" then
			return loc
		end
	end
	return "enUS"
end

function ns.GetDefaultTemplate(locale)
	local loc = locale or ns.GetClientLocale()
	return ns.LOCALE_TEMPLATES[loc] or ns.LOCALE_TEMPLATES.enUS
end

function ns.GetActiveTemplate(localeOverride)
	local custom = ns.db and ns.db.customMessage
	if type(custom) == "string" then
		local trimmed = strtrim and strtrim(custom) or custom:gsub("^%s+", ""):gsub("%s+$", "")
		if trimmed ~= "" then
			return trimmed
		end
	end
	return ns.GetDefaultTemplate(localeOverride)
end

local function TruncateUtf8Bytes(str, maxBytes)
	if #str <= maxBytes then return str end
	local i = maxBytes
	while i > 0 do
		local b = string.byte(str, i)
		if b < 128 or b >= 192 then
			-- If this byte starts a multi-byte char that would be cut, stop before it
			local charLen = 1
			if b >= 240 then charLen = 4
			elseif b >= 224 then charLen = 3
			elseif b >= 192 then charLen = 2 end
			if (i + charLen - 1) <= maxBytes then
				return str:sub(1, i + charLen - 1)
			end
			return str:sub(1, i - 1)
		end
		i = i - 1
	end
	return ""
end

local function ResolveNameParts(playerName)
	if type(playerName) ~= "string" or playerName == "" then
		return "", ""
	end
	if ns.SplitPlayerName then
		local full, first = ns.SplitPlayerName(playerName)
		if type(full) == "string" and full ~= "" then
			return full, (type(first) == "string" and first ~= "") and first or full
		end
	end
	local firstWord = playerName:match("^(%S+)") or playerName
	return playerName, firstWord
end

local function RenderTemplate(template, buffText, fullName, firstName)
	local out = template
	out = out:gsub("{player}", function() return fullName or "" end)
	out = out:gsub("{name}", function() return fullName or "" end)
	out = out:gsub("{first}", function() return firstName or "" end)
	if out:find("{buff}", 1, true) then
		return (out:gsub("{buff}", function() return buffText end))
	elseif out:find("%s", 1, true) then
		return (out:gsub("%%s", function() return buffText end))
	end
	if out:find("%s+$") or buffText == "" then
		return out
	end
	return out .. " " .. buffText
end

function ns.FormatThankMessage(buffLabels, templateOverride, localeOverride, playerName)
	local loc = localeOverride or ns.GetClientLocale()
	local sep = ns.LOCALE_SEPARATORS[loc] or ", "
	local tpl = templateOverride or ns.GetActiveTemplate(loc)
	local fullName, firstName = ResolveNameParts(playerName)

	local labels = {}
	if type(buffLabels) == "table" then
		for _, v in ipairs(buffLabels) do
			if type(v) == "string" and v ~= "" then
				labels[#labels + 1] = v
			end
		end
	elseif type(buffLabels) == "string" and buffLabels ~= "" then
		labels[1] = buffLabels
	end

	if #labels == 0 then
		return TruncateUtf8Bytes(RenderTemplate(tpl, "", fullName, firstName), MAX_CHAT_BYTES)
	end

	-- Drop trailing buff labels if combined whisper exceeds WoW's 255-byte chat limit
	local count = #labels
	local rendered = RenderTemplate(tpl, table.concat(labels, sep, 1, count), fullName, firstName)
	while #rendered > MAX_CHAT_BYTES and count > 1 do
		count = count - 1
		rendered = RenderTemplate(tpl, table.concat(labels, sep, 1, count), fullName, firstName)
	end

	if #rendered > MAX_CHAT_BYTES then
		rendered = TruncateUtf8Bytes(rendered, MAX_CHAT_BYTES)
	end
	return rendered
end
