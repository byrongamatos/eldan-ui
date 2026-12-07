-- Eldan UI adventure guide (Phase 10). The data is EldanUI_GuideData, written by tools/guide/build.py.
-- This file holds the parts that need no window (names, search, the toggles, the units-seen record, finding the entry
-- for a unit) and the glue: /eui guide, the Menu entry, the target frame's button, recording units as they appear.
-- Window.lua draws the window; Pins.lua puts the pins on our map and on the stock zone map.
local GU = {}
EldanUI_Guide = GU
local E, L

local STRINGS = {
	Guide = "Adventure guide",
	GuideBack = "Back",
	GuideHere = "Where I am",
	GuideSearch = "Search...",
	GuideContinent = "Continent %d", GuideNoContinent = "Other places",
	GuideZoneN = "Zone %d",
	GuideInstances = "Dungeons and raids",
	GuideOnMap = "Show",
	GuideHidden = "%d hidden: show them",
	GuideHide = "hide",
	GuideNoMap = "No map for this zone in the guide's window. The pins are on the stock zone map (M); the list is below.",
	GuideNothing = "The guide has nothing for this place.",
	GuideNoResults = "Nothing found.",
	GuideNoRetail = "No retail data yet.",
	GuideLevel = "Level %s",
	-- Bezgelor's own rating of how complete a zone or instance is: 0 not built to 3 (its fidelity map).
	GuideRating = "Bezgelor %s/3",
	GuideRank = "Rank: %s",
	GuideHealth = "Health: %s",
	GuideRetail = "Retail (Jabbithole, %s)",
	GuideOnBezgelor = " (Bezgelor %s)",
	GuideNotOnBezgelor = "  (not on Bezgelor)",
	GuideDropShare = "Drop %: share of the drops recorded, not a chance per kill.",
	GuideAbilities = "Abilities",
	GuideRewards = "Rewards",
	GuideStock = "Sells",
	GuideBosses = "Bosses",
	GuideLoot = "Loot",
	GuideNoLoot = "Loot: no retail data yet.",
	GuidePack = "Alerts: %s pack",
	GuideStatus = "On Bezgelor",
	GuideProv = "Bezgelor's provenance: %s",
	GuideAt = "Location: %d, %d",
	GuideTarget = "Open the target's entry in the adventure guide",
	GuideNoUnit = "The adventure guide has no entry for %s.",
	GuideHideDone = "Hide done path missions",
	GuideDone = "done", GuideNotDone = "not done",
	GuideMissionState = "Your character: %s",
	GuideMissionType = "Type: %s",
	GuideSpoilers = "Hide what I have not discovered",
	GuideNeeds = "What it involves", GuideWave = "Wave %d: %s", GuideBossOf = "Boss: %s", GuideBeacon = "Beacon: %s",
	GuideScan = "Scan: %s", GuideTool = "  (the mission's tool)", GuideCreatureN = "Creature %d",
}

-- Path mission types (PathMission.pathMissionTypeEnum), as the guide calls them.
local MISSION_TYPE = {
	[0] = "Holdout", [2] = "Scan", [3] = "Area", [4] = "Assassinate", [5] = "Demolition", [6] = "Rescue", [7] = "SWAT",
	[12] = "Door", [13] = "Scavenger hunt", [14] = "Scan checklist", [15] = "Vista", [16] = "Explore the zone",
	[17] = "Activate checklist", [18] = "Power map", [19] = "Settler hub", [20] = "Field study", [21] = "Infrastructure",
	[22] = "Experimentation", [23] = "Specimen survey", [24] = "Datacube discovery", [25] = "Mayor", [26] = "Sheriff",
	[27] = "Scout",
}
GU.MISSION_TYPE = MISSION_TYPE

-- The toggles in the order the window shows them; each covers one or more of the data's lists.
GU.CATS = {
	{ key = "mobs", label = "Rares, elites and mobs", lists = { "mobs" } },
	{ key = "worldBosses", label = "World bosses", lists = { "worldBosses" } },
	{ key = "events", label = "Events", lists = { "events" } },
	{ key = "challenges", label = "Challenges", lists = { "challenges" } },
	{ key = "lore", label = "Lore", lists = { "lore" } },
	{ key = "pois", label = "Points of interest", lists = { "services" } },
	{ key = "vendors", label = "Vendors", lists = { "vendors" } },
	{ key = "trainers", label = "Trainers", lists = { "trainers" } },
	{ key = "hubs", label = "Quest hubs", lists = { "hubs" } },
	{ key = "travel", label = "Taxis and teleporters", lists = { "taxis", "teleporters" } },
	{ key = "entrances", label = "Dungeon entrances", lists = { "entrances" } },
	-- Path missions, one toggle per path (path: the client's PlayerPathType). Only your own path is on at first.
	{ key = "soldier", label = "Soldier missions", lists = { "soldier" }, path = 0 },
	{ key = "settler", label = "Settler missions", lists = { "settler" }, path = 1 },
	{ key = "scientist", label = "Scientist missions", lists = { "scientist" }, path = 2 },
	{ key = "explorer", label = "Explorer missions", lists = { "explorer" }, path = 3 },
}
GU.CAT_OF = {}
for _, c in ipairs(GU.CATS) do for _, list in ipairs(c.lists) do GU.CAT_OF[list] = c end end

-- What an unnamed entry is called: its kind and id.
local KIND = {
	mobs = "Creature", worldBosses = "World boss", events = "Event", challenges = "Challenge", lore = "Lore",
	services = "Service", vendors = "Vendor", trainers = "Trainer", hubs = "Quest hub", taxis = "Taxi",
	teleporters = "Teleporter", entrances = "Entrance",
	soldier = "Soldier mission", settler = "Settler mission", scientist = "Scientist mission", explorer = "Explorer mission",
}
local CAT = {}
for _, c in ipairs(GU.CATS) do CAT[c.key] = c end
-- Lists whose entries are units: the ones a unit seen nearby can name, and the ones the target button looks in.
local UNIT_LISTS = { "worldBosses", "mobs", "vendors", "trainers", "services" }
GU.KIND, GU.UNIT_LISTS = KIND, UNIT_LISTS
local SEEN_RANGE = 40 -- metres between an entry's pin and a unit seen there for the unit to name it

-- An entry's key, for hiding it on its own.
function GU.Key(list, e) return list .. ":" .. tostring(e.id or e.slug or e.name) end

-- Per-character state, in E.db.char (the Character save level): toggles off, entries hidden, units seen
-- (seen[top zone][unit name] = { x, z }), zones and worlds entered (zones[top] = true, worlds[world id] = true), and
-- spoilers = true when undiscovered things are hidden.
function GU.Store(tChar)
	tChar.guide = tChar.guide or {}
	local s = tChar.guide
	s.off, s.hidden, s.seen = s.off or {}, s.hidden or {}, s.seen or {}
	s.zones, s.worlds = s.zones or {}, s.worlds or {}
	return s
end

-- The spoiler option. With it off everything is discovered. With it on: a zone once entered (a unit seen there counts,
-- so a character's record from before the option is kept), then its services, travel and events; a mob or world boss
-- once seen there; lore once collected and a challenge once started (the client lists those); a path mission once the
-- client has it (your own path's, unlocked); a dungeon or raid once entered (its world), then its bosses.
function GU.ZoneKnown(s, top) return not s.spoilers or (top ~= nil and (s.zones[top] == true or s.seen[top] ~= nil)) end
function GU.InstanceKnown(s, inst) return not s.spoilers or s.worlds[inst.world] == true end
function GU.Discovered(s, list, e, top, rt)
	if not s.spoilers then return true end
	if not GU.ZoneKnown(s, top) then return false end
	rt = rt or GU.rt
	if list == "mobs" or list == "worldBosses" then
		local strName, src = GU.Name(e, list, top, rt)
		return src == "seen" or (s.seen[top] or {})[strName] ~= nil
	end
	if list == "lore" or list == "challenges" then return rt.lookup(list, e.id, top) ~= nil end
	if GU.IsMission(list) then return rt.known(e.id) end
	return true
end

-- A category's toggle when the player never touched it: on, except the paths that are not the player's.
function GU.DefaultOn(strCat, rt)
	local c = CAT[strCat]
	if not (c and c.path) then return true end
	return c.path == (rt or GU.rt).path()
end
-- s.off[cat]: true off, false on, nil the default.
function GU.IsOn(s, strCat, rt)
	local v = s.off[strCat]
	if v == nil then return GU.DefaultOn(strCat, rt) end
	return not v
end
function GU.SetOn(s, strCat, bOn, rt)
	if bOn == GU.DefaultOn(strCat, rt) then s.off[strCat] = nil else s.off[strCat] = not bOn end
end
function GU.IsMission(list) local c = GU.CAT_OF[list] return c and c.path ~= nil end
-- Listed at all: not when undiscovered with the spoiler option on (top: the entry's zone); a path mission of the other
-- faction never is, and a done one not with "hide done" on.
function GU.Listed(s, list, e, rt, top)
	rt = rt or GU.rt
	if not GU.Discovered(s, list, e, top, rt) then return false end
	if not GU.IsMission(list) then return true end
	local f = rt.faction()
	if e.faction and f and e.faction ~= f then return false end
	return not (s.hideDone and rt.done(e.id))
end
function GU.IsHidden(s, strKey) return s.hidden[strKey] == true end
function GU.SetHidden(s, strKey, bHide) s.hidden[strKey] = bHide or nil end
-- Shown on the map: its category is on and the entry is not hidden.
function GU.Shown(s, list, e, rt, top)
	return GU.IsOn(s, GU.CAT_OF[list].key, rt) and not GU.IsHidden(s, GU.Key(list, e)) and GU.Listed(s, list, e, rt, top)
end

-- Returns true the first time a name is seen in a zone.
function GU.RecordSeen(s, top, strName, x, z)
	if not (top and strName and strName ~= "") then return false end
	s.seen[top] = s.seen[top] or {}
	local bNew = s.seen[top][strName] == nil
	s.seen[top][strName] = { math.floor(x + 0.5), math.floor(z + 0.5) }
	return bNew
end

-- The name of the unit seen closest to a pin, within SEEN_RANGE.
function GU.SeenNear(tSeen, at)
	local best, bestD = nil, SEEN_RANGE * SEEN_RANGE
	for strName, p in pairs(tSeen or {}) do
		local dx, dz = p[1] - at[1], p[2] - at[2]
		local d = dx * dx + dz * dz
		if d <= bestD then best, bestD = strName, d end
	end
	return best
end

-- Runtime name sources, from the client. Tests swap them for their own.
local function NonEmpty(s) return type(s) == "string" and s ~= "" and s or nil end
GU.rt = {
	-- A client text id (shipped as a number) to its text.
	text = function(id)
		local ok, s = pcall(Apollo.GetString, id)
		-- The game's text carries markup such as a plural form: "Dominion Swordsman{p:Dominion Swordsmen}".
		return ok and type(s) == "string" and NonEmpty((s:gsub("{[^}]*}", ""))) or nil
	end,
	-- Challenges the player has unlocked, and the zone's datacubes, journals and tales.
	lookup = function(list, id, top)
		if list == "challenges" then
			local ok, t = pcall(ChallengesLib.GetActiveChallengeList)
			local c = ok and t and t[id]
			return c and NonEmpty(c:GetName()) or nil
		end
		if list == "lore" and top then
			for _, fn in ipairs({ "GetDatacubesForZone", "GetJournalsForZone", "GetTalesForZone" }) do
				local ok, t = pcall(DatacubeLib[fn], top)
				for _, d in ipairs(ok and t or {}) do
					if d.nDatacubeId == id then return NonEmpty(d.strTitle) end
				end
			end
		end
	end,
	seen = function(top) return GU.store and GU.store.seen[top] end,
	-- The player's path (PlayerPathType: 0 Soldier, 1 Settler, 2 Scientist, 3 Explorer) and faction (1 Exile,
	-- 2 Dominion, as the data has them), nil before the player is in the world.
	path = function()
		local ok, n = pcall(PlayerPathLib.GetPlayerPathType)
		return ok and n or nil
	end,
	faction = function()
		local unit = GameLib.GetPlayerUnit()
		local n = unit and unit:GetFaction()
		return n == 167 and 1 or n == 166 and 2 or nil
	end,
	-- Whether the player has done a path mission (only your own path's missions are known to the client).
	done = function(id) return GU.MissionStates()[id] == "done" end,
	-- Whether the client has the mission at all (unlocked or done).
	known = function(id) return GU.MissionStates()[id] ~= nil end,
	-- The character's store, for the spoiler option in search.
	store = function() return GU.store end,
}

-- The player's path missions: id -> "done" or "open", from the game's episodes; kept until a mission changes.
local tStates
function GU.MissionStates()
	if tStates then return tStates end
	tStates = {}
	local ok, eps = pcall(PlayerPathLib.GetEpisodes)
	for _, ep in ipairs(ok and eps or {}) do
		for _, pm in ipairs(ep:GetMissions() or {}) do
			tStates[pm:GetId()] = pm:GetMissionState() == PathMission.PathMissionState_Complete and "done" or "open"
		end
	end
	return tStates
end
function GU.ForgetMissions() tStates = nil end

-- An entry's name, and where it came from: the retail facts first, then the name the data ships, then the game at
-- runtime (the client's text for the entry's text id, the challenge list, the zone's datacubes), then a unit seen at
-- the pin. With none of those it is its kind and id ("Challenge 1234"), shown with its pin and status.
function GU.Name(e, list, top, rt)
	rt = rt or GU.rt
	if e.retail and e.retail.name then return e.retail.name, "retail" end
	if e.name then return e.name, "data" end
	local s = e.text and rt.text(e.text) or rt.lookup(list, e.id, top)
	if s then return s, "game" end
	for _, l in ipairs(UNIT_LISTS) do
		if l == list and e.at then
			s = GU.SeenNear(rt.seen(top), e.at)
			if s then return s, "seen" end
		end
	end
	return (KIND[list] or list) .. " " .. tostring(e.id or "?"), "none"
end

-- A zone's name: the client's text for its text id, else "Zone <id>".
function GU.ZoneName(z, rt)
	rt = rt or GU.rt
	return (z.text and rt.text(z.text)) or string.format(STRINGS.GuideZoneN, z.id)
end

-- What a search finds: zones, instances, bosses, then entries, whose name holds the text (any case). At most nMax.
-- Places and bosses come first: "storm" has dozens of creatures and taxis, and one Stormtalon's Lair. With the spoiler
-- option on, only what is discovered.
function GU.Search(D, strQuery, rt, nMax)
	nMax = nMax or 200
	rt = rt or GU.rt
	local s = rt.store and rt.store() or { seen = {}, zones = {}, worlds = {} }
	local q = (strQuery or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	local out, entries = {}, {}
	if #q < 2 then return out end
	local function Hit(s) return s:lower():find(q, 1, true) ~= nil end
	local function Add(r) if #out < nMax then out[#out + 1] = r end end
	local tops = {}
	for top in pairs(D.zones) do tops[#tops + 1] = top end
	table.sort(tops)
	for _, top in ipairs(tops) do
		local z = D.zones[top]
		local strZone = GU.ZoneName(z, rt)
		if Hit(strZone) and GU.ZoneKnown(s, top) then Add({ kind = "zone", zone = top, name = strZone }) end
		for _, c in ipairs(GU.CATS) do
			for _, list in ipairs(c.lists) do
				for _, e in ipairs(z[list] or {}) do
					local strName = GU.Name(e, list, top, rt)
					if Hit(strName) and GU.Listed({}, list, e, rt) and GU.Discovered(s, list, e, top, rt) then entries[#entries + 1] = { kind = "entry", zone = top, list = list, entry = e, name = strName } end
				end
			end
		end
	end
	local slugs = {}
	for slug in pairs(D.instances) do slugs[#slugs + 1] = slug end
	table.sort(slugs)
	for _, slug in ipairs(slugs) do
		local inst = D.instances[slug]
		local bKnown = GU.InstanceKnown(s, inst)
		if Hit(inst.name) and bKnown then Add({ kind = "instance", slug = slug, name = inst.name }) end
		for i, b in ipairs(inst.bosses) do
			if Hit(b.name) and bKnown then Add({ kind = "boss", slug = slug, index = i, name = b.name }) end
		end
	end
	for _, r in ipairs(entries) do Add(r) end
	return out
end

-- The entry for a unit. The client gives a unit's name but not its creature id (no Unit.GetCreatureId in the API),
-- so: a unit entry of this zone with that name, then a boss of an instance in this world, then a unit entry anywhere.
function GU.FindUnit(D, zoneId, worldId, strName, rt)
	if not strName or strName == "" then return nil end
	local want = strName:lower()
	local function InZone(top)
		local z = D.zones[top]
		if not z then return nil end
		for _, list in ipairs(UNIT_LISTS) do
			for _, e in ipairs(z[list] or {}) do
				if GU.Name(e, list, top, rt):lower() == want then return { kind = "entry", zone = top, list = list, entry = e } end
			end
		end
	end
	local top = zoneId and (D.top[zoneId] or zoneId)
	local r = top and InZone(top)
	if r then return r end
	for slug, inst in pairs(D.instances) do
		if inst.world == worldId then
			for i, b in ipairs(inst.bosses) do
				if b.name:lower() == want then return { kind = "boss", slug = slug, index = i } end
			end
		end
	end
	for other in pairs(D.zones) do
		if other ~= top then
			r = InZone(other)
			if r then return r end
		end
	end
	return nil
end

-- What the guide holds for a zone id (a sub-zone counts as its top zone): category -> count, and the zone.
function GU.Counts(zoneId)
	local D = EldanUI_GuideData
	local z = D.zones[D.top[zoneId] or zoneId]
	if not z then return nil end
	local t = {}
	for cat, list in pairs(z) do if type(list) == "table" and list[1] then t[cat] = #list end end
	return t, z
end

-- Where the player is: the top zone the guide knows, and the world.
function GU:Where()
	local D = EldanUI_GuideData
	local id = GameLib.GetCurrentZoneId()
	return id and (D.top[id] or id), GameLib.GetCurrentWorldId()
end

-- The glue. ----------------------------------------------------------------------------------------------------

function GU:OnLoad()
	E = EldanUI_Shared
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.E = E
	self.store = GU.Store(E.db.char)
	E:On("ProfileChanged", function() self.store = GU.Store(E.db.char) self:RefreshPins() end)
	E.slash.guide = function() self:Toggle() end
	E:On("GuideUnit", function(unit) self:OpenUnit(unit) end)
	Apollo.RegisterEventHandler("EldanGuide_Toggle", "Toggle", self)
	Apollo.RegisterEventHandler("InterfaceMenuListHasLoaded", "OnInterfaceMenuListHasLoaded", self)
	Apollo.RegisterEventHandler("UnitCreated", "OnUnitCreated", self)
	Apollo.RegisterEventHandler("SubZoneChanged", "OnZoneChanged", self)
	Apollo.RegisterEventHandler("ChangeWorld", "OnChangeWorld", self)
	Apollo.RegisterEventHandler("ToggleZoneMap", "OnToggleZoneMap", self)
	for _, ev in ipairs({ "PlayerPathMissionComplete", "PlayerPathMissionUnlocked", "PlayerPathRefresh", "SetPlayerPath" }) do
		Apollo.RegisterEventHandler(ev, "OnPathChanged", self)
	end
	self.top = nil
end

function GU:OnInterfaceMenuListHasLoaded()
	Event_FireGenericEvent("InterfaceMenuList_NewAddOn", L.Guide, { "EldanGuide_Toggle", "", "" })
end

-- Records where the player is, for the spoiler option: the top zone and the world, as entered.
function GU:Visit()
	local top, world = self:Where()
	self.top = top
	if not self.store then return end
	if top then self.store.zones[top] = true end
	if world then self.store.worlds[world] = true end
end

function GU:OnZoneChanged() self:Visit() end

-- A mission done or a path changed: forget the states, and redo the pins and the page if "hide done" or the path's
-- toggles change what they show.
function GU:OnPathChanged()
	GU.ForgetMissions()
	self:RefreshPins()
	if self.wnd and self.wnd:IsValid() and self.view and self.view.kind == "zone" then self:FillPage() end
end

function GU:OnChangeWorld()
	self.top = nil
	self:RefreshPins()
end

-- Units seen, per character: non-player units with a name, where they appeared.
function GU:OnUnitCreated(unit)
	if not unit or unit:GetType() ~= "NonPlayer" then return end
	if not self.top then self:Visit() end
	local pos = unit:GetPosition()
	if pos and self.store then GU.RecordSeen(self.store, self.top, unit:GetName(), pos.x, pos.z) end
end

-- The target frame's button.
function GU:OpenUnit(unit)
	if not unit then return end
	local zoneId, worldId = self:Where()
	local r = GU.FindUnit(EldanUI_GuideData, zoneId, worldId, unit:GetName())
	if not r then E:Print(string.format(L.GuideNoUnit, unit:GetName() or "?")) return end
	self:Open(r)
end

Apollo.RegisterAddon(GU, false, "", { "EldanUI" })
