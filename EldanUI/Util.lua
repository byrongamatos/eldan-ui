-- Eldan UI: plain Lua helpers with no client calls, so tests/run.lua can check them outside the game.

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local U = {}
E.Util = U

-- Callbacks: E:On("ProfileChanged", fn) and E:Fire("ProfileChanged", ...). A failing callback is
-- reported and does not stop the others.
E.callbacks = E.callbacks or {}
function E:On(strName, fn)
	E.callbacks[strName] = E.callbacks[strName] or {}
	table.insert(E.callbacks[strName], fn)
end

function E:Fire(strName, ...)
	for _, fn in ipairs(E.callbacks[strName] or {}) do
		local ok, err = pcall(fn, ...)
		if not ok and E.Print then E:Print("Eldan UI error in " .. strName .. ": " .. tostring(err)) end
	end
end

-- A deep copy of a table (values that are not tables are returned as they are).
function U.Copy(t)
	if type(t) ~= "table" then return t end
	local r = {}
	for k, v in pairs(t) do r[k] = U.Copy(v) end
	return r
end

-- Fill the keys missing from `t` with copies of `defaults`, recursively. Returns `t`.
function U.MergeDefaults(t, defaults)
	for k, v in pairs(defaults) do
		if t[k] == nil then
			t[k] = U.Copy(v)
		elseif type(v) == "table" and type(t[k]) == "table" then
			U.MergeDefaults(t[k], v)
		end
	end
	return t
end

-- The value at a dotted path ("unitframes.player.width") in `t`, or nil.
function U.Get(t, path)
	for part in string.gmatch(path, "[^%.]+") do
		if type(t) ~= "table" then return nil end
		t = t[tonumber(part) or part]
	end
	return t
end

-- Set the value at a dotted path, making the tables on the way.
function U.Set(t, path, value)
	local parts = {}
	for part in string.gmatch(path, "[^%.]+") do parts[#parts + 1] = tonumber(part) or part end
	for i = 1, #parts - 1 do
		if type(t[parts[i]]) ~= "table" then t[parts[i]] = {} end
		t = t[parts[i]]
	end
	t[parts[#parts]] = value
end

-- Serialize a table of strings, numbers, booleans and tables into a string, and back. Deserialize parses
-- the text itself and never runs it as code, so an imported profile string cannot execute anything.
-- Format: s<len>:<bytes>  n<number>;  T  F  t <key value>... e
local function Ser(v, out)
	local tv = type(v)
	if tv == "string" then
		out[#out + 1] = "s" .. #v .. ":" .. v
	elseif tv == "number" then
		out[#out + 1] = "n" .. string.format("%.17g", v) .. ";"
	elseif tv == "boolean" then
		out[#out + 1] = v and "T" or "F"
	elseif tv == "table" then
		out[#out + 1] = "t"
		for k, val in pairs(v) do
			if (type(k) == "string" or type(k) == "number") and type(val) ~= "function" and type(val) ~= "userdata" then
				Ser(k, out)
				Ser(val, out)
			end
		end
		out[#out + 1] = "e"
	else
		error("cannot serialize a " .. tv)
	end
end

function U.Serialize(v)
	local out = {}
	Ser(v, out)
	return table.concat(out)
end

-- Returns the value, or nil and an error message for malformed text.
function U.Deserialize(str)
	local pos = 1
	local Parse
	Parse = function(depth)
		if depth > 50 then error("too deep") end
		local c = str:sub(pos, pos)
		pos = pos + 1
		if c == "s" then
			local len = str:match("^(%d+):", pos)
			if not len then error("bad string") end
			pos = pos + #len + 1
			local s = str:sub(pos, pos + tonumber(len) - 1)
			if #s ~= tonumber(len) then error("short string") end
			pos = pos + tonumber(len)
			return s
		elseif c == "n" then
			local num = str:match("^([^;]+);", pos)
			if not num or not tonumber(num) then error("bad number") end
			pos = pos + #num + 1
			return tonumber(num)
		elseif c == "T" then
			return true
		elseif c == "F" then
			return false
		elseif c == "t" then
			local t = {}
			while str:sub(pos, pos) ~= "e" do
				if pos > #str then error("unterminated table") end
				local k = Parse(depth + 1)
				if type(k) ~= "string" and type(k) ~= "number" then error("bad key") end
				t[k] = Parse(depth + 1)
			end
			pos = pos + 1
			return t
		end
		error("unexpected '" .. c .. "' at " .. (pos - 1))
	end
	local ok, result = pcall(Parse, 0)
	if not ok then return nil, tostring(result) end
	if pos <= #str then return nil, "trailing data" end
	return result
end

-- Base64 (Lua 5.1 has no bit operators, so this uses arithmetic).
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

function U.Base64Encode(s)
	local out = {}
	for i = 1, #s, 3 do
		local a, b, c = s:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		local c1, c2 = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64
		local c3, c4 = math.floor(n / 64) % 64, n % 64
		out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1)
			.. (b and B64:sub(c3 + 1, c3 + 1) or "=") .. (c and B64:sub(c4 + 1, c4 + 1) or "=")
	end
	return table.concat(out)
end

function U.Base64Decode(s)
	s = s:gsub("%s", "")
	if #s % 4 ~= 0 or s:find("[^%w%+/=]") then return nil end
	local out = {}
	for i = 1, #s, 4 do
		local n, pad = 0, 0
		for j = i, i + 3 do
			local ch = s:sub(j, j)
			if ch == "=" then
				pad = pad + 1
				n = n * 64
			else
				n = n * 64 + (B64:find(ch, 1, true) - 1)
			end
		end
		local bytes = string.char(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
		out[#out + 1] = bytes:sub(1, 3 - pad)
	end
	return table.concat(out)
end

-- LZW compression straight into the Base64 alphabet: each code is written as base-64 digits, as many as the
-- dictionary's size needs (2 digits up to 4096 entries, 3 up to 262144), so there is no bit packing. Shared
-- strings are pasted into an EditBox, which holds at most 31,744 characters: compressing keeps them under that.
local function Width(n)
	local d, cap = 1, 64
	while cap < n do d, cap = d + 1, cap * 64 end
	return d
end

local function Digits(code, d, out)
	local t = {}
	for i = d, 1, -1 do
		local r = code % 64
		t[i] = B64:sub(r + 1, r + 1)
		code = (code - r) / 64
	end
	out[#out + 1] = table.concat(t)
end

function U.Compress(s)
	local dict, nextCode, out = {}, 256, {}
	for i = 0, 255 do dict[string.char(i)] = i end
	local w = ""
	for i = 1, #s do
		local c = s:sub(i, i)
		local wc = w .. c
		if dict[wc] then
			w = wc
		else
			Digits(dict[w], Width(nextCode), out)
			dict[wc], nextCode, w = nextCode, nextCode + 1, c
		end
	end
	if w ~= "" then Digits(dict[w], Width(nextCode), out) end
	return table.concat(out)
end

-- Returns the text, or nil and a reason.
function U.Decompress(s)
	if s:find("[^%w%+/]") then return nil, "damaged string" end
	local dict, nextCode, pos, out = {}, 256, 1, {}
	for i = 0, 255 do dict[i] = string.char(i) end
	local prev
	while pos <= #s do
		-- The decoder adds each entry one code later than the encoder did, so it reads one size ahead.
		local d = Width(prev and nextCode + 1 or nextCode)
		if pos + d - 1 > #s then return nil, "short string" end
		local code = 0
		for i = pos, pos + d - 1 do code = code * 64 + (B64:find(s:sub(i, i), 1, true) - 1) end
		pos = pos + d
		local entry = dict[code]
		if not entry then
			if not prev or code ~= nextCode then return nil, "damaged string" end
			entry = prev .. prev:sub(1, 1)
		end
		out[#out + 1] = entry
		if prev then
			dict[nextCode] = prev .. entry:sub(1, 1)
			nextCode = nextCode + 1
		end
		prev = entry
	end
	return table.concat(out)
end

-- A table as a shareable text string, and back. strPrefix names the kind (profile: EUI2:); Import also reads
-- the first, uncompressed profile strings (EUI1:).
U.ExportPrefix = "EUI2:"
U.MaxPaste = 31744

function U.Export(t, strPrefix)
	return (strPrefix or U.ExportPrefix) .. U.Compress(U.Serialize(t))
end

function U.Import(str, strPrefix)
	strPrefix = strPrefix or U.ExportPrefix
	str = (str or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local raw, err
	if str:sub(1, #strPrefix) == strPrefix then
		raw, err = U.Decompress(str:sub(#strPrefix + 1))
	elseif strPrefix == U.ExportPrefix and str:sub(1, 5) == "EUI1:" then
		raw = U.Base64Decode(str:sub(6))
		err = "damaged string"
	else
		return nil, "not an Eldan UI string"
	end
	if not raw then return nil, err end
	local t
	t, err = U.Deserialize(raw)
	if type(t) ~= "table" then return nil, err or "not a profile" end
	return t
end
