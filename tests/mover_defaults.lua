-- Every module loaded as the client does, in an environment of its own whose client calls are stubs, to read the
-- default place of every mover. The levelling arrow's default box overlaps no other mover's, for every role, on screens
-- 1050 to 2160 pixels high (client check: it sat under the Communicator's and the level-up window's; then over a
-- healer's party frames). Run from tests/run.lua.
-- ponytail: the arena frames' default reaches the arrow's on a screen narrower than about 1680 pixels (they anchor to
-- the right edge: 1280x1024) or 900 pixels high or less; screens like those get a check of their own if players use
-- them.

-- A stub: any field is a stub, a call gives nil (so `x or 0` holds), arithmetic gives 0.
local stubmt = {}
local function Stub() return setmetatable({}, stubmt) end
stubmt.__index = function() return Stub() end
stubmt.__call = function() return nil end
for _, m in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm" }) do stubmt[m] = function() return 0 end end
stubmt.__concat = function(a, b) return (type(a) == "string" and a or "") .. (type(b) == "string" and b or "") end
stubmt.__len = function() return 0 end

-- Windows from the form tables, with names and children (G.Find walks them); any other method a stub.
local Win = {}
Win.__index = function(_, k)
	if k == "GetName" then return function(self) return self.name end end
	if k == "GetChildren" then return function(self) return self.kids end end
	if k == "FindChild" then return function(self, n) for _, c in ipairs(self.kids) do if c.name == n then return c end end end end
	if k == "IsValid" then return function() return true end end
	return function() return Stub() end
end
local function Build(node)
	local w = setmetatable({ name = node.Name, kids = {} }, Win)
	for _, c in ipairs(node) do if type(c) == "table" and c.__XmlNode == "Control" then w.kids[#w.kids + 1] = Build(c) end end
	return w
end

local addons = {}
local LIB = { string = true, math = true, table = true, os = true, coroutine = true }
local env = setmetatable({}, { __index = function(t, k)
	if k:find("^EldanUI") then return nil end -- the addon's own globals: made by its files
	local v = _G[k]
	if LIB[k] or (v ~= nil and type(v) ~= "table") then return v end
	local s = Stub()
	rawset(t, k, s)
	return s
end })
env.require = function() return Stub() end
env.XmlDoc = { CreateFromTable = function(t) return t end }
env.Apollo = setmetatable({ RegisterAddon = function(a) addons[#addons + 1] = a end, GetAddon = function() return nil end,
	LoadForm = function(xml) return Build(xml[1]) end }, stubmt)
env.GameLib = setmetatable({ GetPlayerLevel = function() return 1 end }, stubmt)

local function Load(dir)
	local toc = assert(io.open(dir .. "/toc.xml")):read("*a")
	for f in toc:gmatch('Script Name="([^"]+)"') do
		local fn = assert(loadfile(dir .. "/" .. f))
		setfenv(fn, env)
		fn()
	end
end
Load("EldanUI")
local dirs = {}
for d in io.popen("ls -d EldanUI_*/"):lines() do dirs[#dirs + 1] = d:gsub("/$", "") end
assert(#dirs >= 15, "the modules: " .. #dirs)
for _, d in ipairs(dirs) do Load(d) end
for _, a in ipairs(addons) do
	if a.OnLoad then
		local ok, err = xpcall(function() a:OnLoad() end, debug.traceback)
		assert(ok, "a module's OnLoad against the stubs: " .. tostring(err))
	end
end

-- The movers made later, as the client gives what they need: the vehicle and shortcut bars (shown by the client), the
-- class resource bar (by class), the objective tracker (once the stock one loads) and an alert's display.
local E = env.EldanUI_Shared
local function Addon(method) -- an addon, or one of its parts (the Windows addon's), with that method
	for _, a in ipairs(addons) do
		if a[method] then return a end
		for _, part in ipairs(rawget(a, "parts") or {}) do if part[method] then return part end end
	end
end
local AB, UF, Q, AL = Addon("OnShowActionBarShortcut"), Addon("BuildResource"), Addon("OnObjectiveTrackerLoaded"), Addon("NewId")
AB:OnShowActionBarShortcut(0, true)
AB:OnShowActionBarShortcut(1, true)
UF:BuildResource(E:Theme(), 4)
local tracker = setmetatable({ name = "ObjectiveTrackerForm", kids = {}, GetParent = function() return nil end }, Win)
Q:OnObjectiveTrackerLoaded(setmetatable({ name = "Form", kids = {}, GetParent = function() return tracker end }, Win))
local alert = AL:New("bar")
AL:Build()
local n = 0
for _ in pairs(E.movers) do n = n + 1 end
for _, key in ipairs({ "party", "raid", "communicator", "levelup", "levellingArrow", "vehicle", "shortcut", "resource", "objectives", "alert_" .. alert.id }) do
	assert(E.movers[key], "the mover " .. key .. " registered (" .. n .. " in all)")
end
local function Rect(m, w, h)
	local a = type(m.default) == "function" and m.default() or m.default
	return { a[1] * w + a[5], a[2] * h + a[6], a[3] * w + a[7], a[4] * h + a[8] }
end
for _, size in ipairs({ { 1920, 1080 }, { 2560, 1440 }, { 1680, 1050 }, { 3840, 2160 } }) do
	for _, role in ipairs({ "dps", "healer", "tank" }) do
		E.db.profile.general.role = role
		local a = Rect(E.movers.levellingArrow, size[1], size[2])
		for key, m in pairs(E.movers) do
			local r = Rect(m, size[1], size[2])
			assert(key == "levellingArrow" or a[3] <= r[1] or a[1] >= r[3] or a[4] <= r[2] or a[2] >= r[4],
				string.format("the arrow's default (%s) over %s's (%s), %s, %dx%d", table.concat(a, ","), key, table.concat(r, ","), role, size[1], size[2]))
		end
	end
end
print("mover default tests passed")
