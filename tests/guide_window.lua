-- The adventure guide window against a stub client: every zone, entry, instance, boss and a search page builds,
-- toggles and pins run, the target lookup and the units-seen record work. Run from tests/run.lua.
-- stub client: every window method is a no-op returning a stub; a few return what the code reads.
local calls = {}
local Stub
local mt = { __index = function(t, k)
	return function(self, ...)
		calls[k] = (calls[k] or 0) + 1
		if k == "IsValid" then return true end
		if k == "GetObjectsAt" or k == "GetChildren" then return {} end
		if k == "WindowPointToClientPoint" then return { x = 0, y = 0 } end
		if k == "CreateOverlayType" then return calls[k] end
		if k == "GetName" then return "" end
		return Stub()
	end
end }
Stub = function() return setmetatable({}, mt) end
-- Windows from the XML tables, with names and children, so G.Find works.
local Win = {}
local function Build(node)
	local w = setmetatable({ name = node.Name, kids = {}, node = node }, Win)
	for _, c in ipairs(node) do if c.__XmlNode == "Control" then local k = Build(c) k.parent = w table.insert(w.kids, k) end end
	return w
end
Win.__index = function(t, k)
	if k == "GetName" then return function(self) return self.name end end
	if k == "GetChildren" then return function(self) return self.kids end end
	if k == "FindChild" then return function(self, n) for _, c in ipairs(self.kids) do if c.name == n then return c end end end end
	if k == "DestroyChildren" then return function(self) self.kids = {} end end
	if k == "GetParent" then return function(self) return self.parent end end
	return mt.__index(t, k)
end
XmlDoc = { CreateFromTable = function(t) return t end }
Apollo = { RegisterAddon = function() end, RegisterEventHandler = function() end, LoadForm = function(xml, name, parent) local w = Build(xml[1]) if parent and parent.kids then w.parent = parent table.insert(parent.kids, w) end return w end,
	GetString = function(id) return "T" .. id end, GetAddon = function() return { wndZoneMap = Stub() } end }
-- A Scientist of the Exiles, with the path missions of zone 13: the first one done.
local missions13 = {}
PathMission = { PathMissionState_Complete = 3 }
PlayerPathLib = { GetPlayerPathType = function() return 2 end, GetEpisodes = function()
	local pms = {}
	for i, id in ipairs(missions13) do
		pms[i] = { GetId = function() return id end, GetMissionState = function() return i == 1 and 3 or 2 end }
	end
	return { { GetMissions = function() return pms end } }
end }
GameLib = { CodeEnumInputMouse = { Left = 0 }, GetCurrentZoneId = function() return 13 end, GetCurrentWorldId = function() return 22 end,
	GetPlayerUnit = function() return { GetFaction = function() return 167 end } end,
	GetSpell = function(id) return id % 2 == 0 and Stub() or nil end }
Item = { GetDataFromId = function() return Stub() end }
CColor = { new = function(...) return { ... } end }
ZoneMapWindow = { CodeEnumDisplayMode = { Scaled = 1 } }
ChallengesLib = { GetActiveChallengeList = function() return {} end }
DatacubeLib = { GetDatacubesForZone = function() return {} end }
ApolloTimer = { Create = function() return {} end }
dofile("EldanUI/Util.lua") dofile("EldanUI/Locale.lua") dofile("EldanUI/Media.lua") dofile("EldanUI/Gui.lua") dofile("EldanUI/Skin.lua")
local E = EldanUI_Shared
E.db = { char = {}, profile = { general = { theme = "dark" } } }
E.slash = {}
E.Print = function(_, s) print("PRINT", s) end
dofile("EldanUI_Guide/Data/Index.lua")
for _, f in ipairs(EldanUI_GuideData.index.files) do dofile("EldanUI_Guide/Data/" .. f) end
for _, f in ipairs({ "Guide", "Window", "Pins" }) do dofile("EldanUI_Guide/" .. f .. ".lua") end
local GU = EldanUI_Guide
for _, e in ipairs(EldanUI_GuideData.zones[13].scientist or {}) do missions13[#missions13 + 1] = e.id end
assert(#missions13 > 1, "zone 13 has scientist missions")
GU:OnLoad()
EldanUI_Packs = { S = { name = "Stormtalon's Lair" } }
GU:Toggle()
assert(GU.view.kind == "zone" and GU.view.zone == 13, "opens on the zone you are in")
local D = EldanUI_GuideData
local n = 0
for top, z in pairs(D.zones) do
	GU:Open({ kind = "zone", zone = top })
	for _, c in ipairs(GU.CATS) do for _, l in ipairs(c.lists) do for i, e in ipairs(z[l] or {}) do
		if i <= 3 then GU:Open({ kind = "entry", zone = top, list = l, entry = e }) n = n + 1 end
	end end end
end
for slug, inst in pairs(D.instances) do
	GU:Open({ kind = "instance", slug = slug })
	for i in ipairs(inst.bosses) do GU:Open({ kind = "boss", slug = slug, index = i }) n = n + 1 end
end
GU:OnSearch("storm") GU:OnSearch("stormt") GU:OnSearch("")
GU:Back()
GU.store.off.mobs = true GU:ApplyToggles() GU:FillZoneList() GU:UnhideZone(13) GU:StockPins()
GU:OpenUnit(setmetatable({ GetName = function() return "Mechathorn" end }, mt))
GU:OnUnitCreated(setmetatable({ GetType = function() return "NonPlayer" end, GetName = function() return "X" end, GetPosition = function() return { x = 1, z = 2 } end }, mt))
assert(GU.store.seen[13].X, "unit recorded")
assert(n > 600 and (calls.AddObject or 0) > 1000, "pages and pins built")
-- One ability row per name: Stormtalon's Thunder Call has a spell id per phase.
-- A name that points at another spell's ("$(spell=2)") is that spell's name.
GameLib.GetSpell = function(id)
	-- and a dev-only spell ("[STL] ...") is left out.
	return setmetatable({ GetName = function() return id == 2 and "Thunder Call" or id % 3 == 0 and "[STL] e312 - Invoker" or "$(spell=2)" end }, mt)
end
for slug, inst in pairs(D.instances) do
	for i, b in ipairs(inst.bosses) do
		if b.abilities and #b.abilities > 1 then
			GU:Open({ kind = "boss", slug = slug, index = i })
			local G = E.Gui
			local rows = G.Find(G.Find(GU.wnd, "Abilities"), "In"):GetChildren()
			assert(#rows == 1, "same-named spells make one row")
			assert(G.Find(rows[1], "Name").node.Text == "Thunder Call", "a name that points at another spell is resolved")
			break
		end
	end
end
-- The stock map knows our pin types (its hover errors on a type it does not know), under a category of our own.
local zm = { tPOITypes = { [1] = { strType = "Quest", eCategory = 1 } }, tButtonChecks = { [1] = false } }
GU.RegisterStockTypes(zm, { mobs = 101, lore = 102 })
assert(zm.tPOITypes[101].strType == "Adventure guide" and zm.tPOITypes[102].eCategory == 99, "our types registered")
assert(zm.tButtonChecks[99] == true and zm.tButtonChecks[1] == false and zm.tPOITypes[1].strType == "Quest", "stock ones untouched")
GU.RegisterStockTypes({}, { mobs = 101 })  -- a replaced map addon without those tables: nothing
-- Path missions on the zone page: own path listed with its done mark; "hide done" drops the done one.
local function ListNames()
	local t = {}
	local function Walk(w) for _, k in ipairs(w.kids or {}) do if k.name == "Name" then t[#t + 1] = k.node.Text end Walk(k) end end
	Walk(E.Gui.Find(GU.wnd, "List"))
	return table.concat(t, "|")
end
GU.store.off = {} GU.store.hideDone = nil GU.ForgetMissions()
GU:Open({ kind = "zone", zone = 13 })
assert(E.Gui.Find(GU.wnd, "Tscientist") and E.Gui.Find(GU.wnd, "HideDone"), "the scientist path's toggle and hide done")
local first = GU.Name(EldanUI_GuideData.zones[13].scientist[1], "scientist", 13)
assert(ListNames():find(first .. "  (done)", 1, true), "the done mission is marked")
GU.store.hideDone = true GU:FillZoneList()
assert(not ListNames():find(first .. "  (done)", 1, true), "hide done drops it")
GU:Open({ kind = "entry", zone = 13, list = "scientist", entry = EldanUI_GuideData.zones[13].scientist[1] })
assert(not E.Gui.Find(GU.wnd, "Rewards") and E.Gui.Find(GU.wnd, "Info"), "a mission page has no rewards")
-- What a holdout involves: its tool, boss and waves (creatures named from their text ids, counts kept); extra pins.
local holdout = { id = 9001, type = 0, at = { 1, 2 }, more = { { 3, 4 }, { 5, 6 } }, sum = 11, tool = 2,
	boss = { { 3, 7 } }, waves = { { { 1, 5, 2 }, { 2, 0, 1 }, { 4, 5, 1 } } }, status = "implemented" }
GU:Open({ kind = "entry", zone = 13, list = "scientist", entry = holdout })
local needs = {}
for _, r in ipairs(E.Gui.Find(E.Gui.Find(GU.wnd, "Abilities"), "In").kids) do needs[#needs + 1] = E.Gui.Find(r, "Name").node.Text end
assert(needs[2] == "Boss: T7" and needs[3] == "Wave 1: 3x T5, Creature 2", "what it involves: " .. table.concat(needs, " | "))
local nPins = 0
GU.AddPins(setmetatable({ AddObject = function() nPins = nPins + 1 end }, mt),
	{ { id = 13, scientist = { holdout } } }, { off = {}, hidden = {}, seen = {} })
assert(nPins == 3, "a pin at each of a mission's places: " .. nPins)
GU:OnPathChanged()
-- The spoiler option in the window: the header toggle; on, only the zones entered and the dungeons entered are listed.
local nZones = 0
for _ in pairs(D.zones) do nZones = nZones + 1 end
local function NavRows(prefix)
	local n = 0
	for _, k in ipairs(E.Gui.Find(E.Gui.Find(GU.wnd, "Nav"), "Rows").kids) do if k.name:sub(1, #prefix) == prefix then n = n + 1 end end
	return n
end
GU.store.zones, GU.store.worlds, GU.store.seen = {}, {}, {}
GU.history = {} GU:Open({ kind = "home" })
local spoil = E.Gui.Find(GU.wnd, "Spoilers")
assert(spoil, "the spoiler toggle")
for k in pairs(GU.expanded) do GU.expanded[k] = true end
for c in pairs(D.index.continents) do GU.expanded[c] = true end
GU:FillNav()
local nAllZones, nAllInst = NavRows("Z"), NavRows("I")
assert(nAllZones > 20 and nAllInst > 5, "off: every zone and instance")
assert(NavRows("Inst") == 1, "the instances header")
GU.store.spoilers = true GU:Visit() GU:RefreshPins() GU:Open(GU:Here(), true)
assert(NavRows("Z") == 1 and NavRows("I") == 0 and GU.store.zones[13] and GU.store.worlds[22], "on: only the zone you are in")
assert(GU.view.kind == "zone" and GU.view.zone == 13, "on: the page is where you are")
assert(ListNames() == "" or not ListNames():find("Creature", 1, true), "on: no unseen creature in the list")
GU:OnSearch("storm")
local nOn = #GU.Search(D, "storm")
for _, h in ipairs(GU.Search(D, "storm")) do assert(h.kind == "entry" and h.zone == 13, "on: search only in zone 13") end
GU.store.spoilers = nil
assert(#GU.Search(D, "storm") > nOn, "off again: everything (Stormtalon's Lair)")

-- The retail layer: a mob with retail drops shows the snapshot line and each drop's share; trash mobs stay out.
local function Texts(w, out)
	out = out or {}
	if w.node and w.node.Text then out[#out + 1] = w.node.Text end
	for _, ch in ipairs(w:GetChildren() or {}) do Texts(ch, out) end
	return out
end
local nTrash, hit = 0, nil
for t, z in pairs(D.zones) do for _, e in ipairs(z.mobs or {}) do
	local r = e.retail or {}
	if r.rank and r.rank ~= "Superior" and r.rank ~= "Prime" and r.eliteness == "Solo" then nTrash = nTrash + 1 end
	if not hit and r.drops and #r.drops > 0 then hit = { zone = t, entry = e } end
end end
assert(nTrash == 0, "no ordinary (Solo, below Superior) mob in the mob lists")
assert(hit, "a mob with retail drops")
GU:Open({ kind = "entry", zone = hit.zone, list = "mobs", entry = hit.entry })
local all = table.concat(Texts(GU.wnd), "\n")
assert(all:find("Retail (Jabbithole, ", 1, true), "the retail snapshot line")
assert(all:find("%d%.%d%%"), "a drop's share in %")
assert(not all:find("table: ", 1, true), "no table printed as text")
