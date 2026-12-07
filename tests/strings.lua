-- Every module adds its strings to the one shared table (rawset): a key two modules define with different text shows
-- one of them the other's, whichever loads last. A key defined twice must hold the same text.

-- The keys at the top level of the table that starts at `from` (the index of its "{"), with their values' source
-- text: strings kept whole, comments and nested tables skipped.
local function Keys(src, from)
	local keys, depth, i, flat, lits = {}, 0, from, {}, {}
	while i <= #src do
		local c = src:sub(i, i)
		if src:sub(i, i + 1) == "--" then
			i = (src:find("\n", i, true) or #src) - 1
		elseif c == '"' or c == "'" then
			local j = i + 1
			while src:sub(j, j) ~= c do j = j + (src:sub(j, j) == "\\" and 2 or 1) end
			if depth == 1 then lits[#lits + 1] = src:sub(i, j) flat[#flat + 1] = "@" .. #lits .. "@" end
			i = j
		elseif c == "{" then
			depth = depth + 1
			if depth == 1 then flat[#flat + 1] = "{" end
		elseif c == "}" then
			depth = depth - 1
			if depth == 0 then break end
		elseif depth == 1 then
			flat[#flat + 1] = c
		end
		i = i + 1
	end
	local body = table.concat(flat) .. ","
	for k, v in body:gmatch("[{,]%s*([%a_][%w_]*)%s*=%s*([^=,][^,]*)") do
		keys[#keys + 1] = { k, (v:gsub("@(%d+)@", function(n) return lits[tonumber(n)] end):gsub("%s+$", "")) }
	end
	return keys
end

local STARTS = { "local STRINGS = {", "E.L = setmetatable({", "table.insert(AL.strings, {" }
local function TablesIn(path)
	local f = assert(io.open(path))
	local src = f:read("*a")
	f:close()
	local out = {}
	for _, s in ipairs(STARTS) do
		local at = src:find(s, 1, true)
		if at then out[#out + 1] = Keys(src, at + #s - 1) end
	end
	return out
end

-- The scanner itself: nested tables, strings with braces and commas, comments, and `==` are no keys.
local probe = 'local STRINGS = { A = "x, B = {", C = { D = 1 }, -- E = 2\n F = a == b, G = 3 }'
local got = {}
for _, kv in ipairs(Keys(probe, 17)) do got[#got + 1] = kv[1] .. "=" .. kv[2] end
assert(table.concat(got, "|") == 'A="x, B = {"|C=|F=a == b|G=3', "the key scanner: " .. table.concat(got, "|"))

local seen, n, clashes = {}, 0, {}
local ls = assert(io.popen("ls EldanUI*/*.lua"))
for path in ls:lines() do
	for _, keys in ipairs(TablesIn(path)) do
		for _, kv in ipairs(keys) do
			local k, v = kv[1], kv[2]
			n = n + 1
			local was = seen[k]
			if was and was.v ~= v then clashes[#clashes + 1] = k .. " (" .. was.path .. ", " .. path .. ")" end
			seen[k] = was or { path = path, v = v }
		end
	end
end
ls:close()
assert(n > 500, "the string tables were found (" .. n .. " keys)")
assert(#clashes == 0, "a string key defined twice: " .. table.concat(clashes, "; "))
print("string key tests passed")
