-- Eldan UI: text tags for bars, like ElvUI's: a style name turns (current, max) into the text on a bar.
-- Styles: none, current, percent, deficit, curmax (current / max), curpct (current | percent).

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local T = {}
E.Tags = T

T.styles = { "none", "current", "percent", "deficit", "curmax", "curpct" }

-- 950, 12.3k, 4.5m: short numbers for bars.
function T.Short(n)
	n = n or 0
	if n >= 1e6 then return string.format("%.1fm", n / 1e6) end
	if n >= 1e4 then return string.format("%.1fk", n / 1e3) end
	return tostring(math.floor(n + 0.5))
end

function T.Percent(cur, max)
	if not max or max <= 0 then return "0%" end
	return math.floor((cur or 0) / max * 100 + 0.5) .. "%"
end

function T.Format(style, cur, max)
	cur, max = cur or 0, max or 0
	if style == "current" then return T.Short(cur) end
	if style == "percent" then return T.Percent(cur, max) end
	if style == "deficit" then return cur < max and ("-" .. T.Short(max - cur)) or "" end
	if style == "curmax" then return T.Short(cur) .. " / " .. T.Short(max) end
	if style == "curpct" then return T.Short(cur) .. " | " .. T.Percent(cur, max) end
	return ""
end

-- Credits in copper as short text: 1p 2g 3s 4c, leaving out leading zero units (100 copper a silver,
-- 100 silver a gold, 100 gold a platinum).
function T.Money(n)
	n = math.floor(n or 0)
	local units, out = { { 1000000, "p" }, { 10000, "g" }, { 100, "s" }, { 1, "c" } }, {}
	for _, u in ipairs(units) do
		local v = math.floor(n / u[1])
		n = n - v * u[1]
		if v > 0 or #out > 0 or u[2] == "c" then out[#out + 1] = v .. u[2] end
	end
	return table.concat(out, " ")
end

-- A fraction 0..1 of the way from `low` to `high` (a level band); 0 for an empty band.
function T.Fraction(value, low, high)
	if not (value and low and high) or high <= low then return 0 end
	return math.max(0, math.min(1, (value - low) / (high - low)))
end

-- A clock: "20:05" or "8:05 pm".
function T.Clock(h, m, b24)
	if b24 then return string.format("%02d:%02d", h, m) end
	return string.format("%d:%02d %s", (h + 11) % 12 + 1, m, h < 12 and "am" or "pm")
end

-- Text split around web addresses: { {text}, {text, url = true}, ... } in order.
function T.SplitUrls(strText)
	local parts, nPos = {}, 1
	while true do
		local nFrom, nTo = strText:find("https?://[^%s]+", nPos)
		local nFrom2, nTo2 = strText:find("www%.[%w%-]+%.[^%s]+", nPos)
		if nFrom2 and (not nFrom or nFrom2 < nFrom) then nFrom, nTo = nFrom2, nTo2 end
		if not nFrom then break end
		-- Trailing punctuation belongs to the sentence, not the address.
		while nTo > nFrom and strText:sub(nTo, nTo):find("[%.,;:!%?%)%]]") do nTo = nTo - 1 end
		if nFrom > nPos then parts[#parts + 1] = { strText:sub(nPos, nFrom - 1) } end
		parts[#parts + 1] = { strText:sub(nFrom, nTo), url = true }
		nPos = nTo + 1
	end
	if nPos <= #strText then parts[#parts + 1] = { strText:sub(nPos) } end
	return parts
end

-- The edit box shows links as "[Name]"; put each link's chat code back in their place before sending.
-- links: EditBox:GetAllLinks() entries {iMin, iLim, data}, 1-based, iLim exclusive; fnCode(data) gives the code.
-- The whisper target at the start of a whisper: "First Last" for a character, one word for an account
-- (the same split the server and the stock chat use).
function T.WhisperTarget(strMessage, bAccount)
	return strMessage:match(bAccount and "^%s*(%S+)" or "^%s*(%S+%s+%S+)")
end

function T.ReplaceLinks(strText, links, fnCode)
	local sorted = {}
	for _, l in pairs(links or {}) do sorted[#sorted + 1] = l end
	table.sort(sorted, function(a, b) return a.iMin > b.iMin end)
	for _, l in ipairs(sorted) do
		local strCode = fnCode(l.data)
		if strCode then strText = strText:sub(1, l.iMin - 1) .. strCode .. strText:sub(l.iLim) end
	end
	return strText
end
