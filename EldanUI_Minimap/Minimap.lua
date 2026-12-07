-- Eldan UI minimap: replaces the stock MiniMap with a square, flat map, the zone name above it and a clock
-- on it. The map window draws terrain and the player; every marker is ours: units by the minimap markers
-- the client gives them (vendors, trainers, quest givers, group members...), harvest nodes you can gather,
-- tracked quest objectives, active path missions and public events. Mouse wheel zooms. A mover.

local M = {}
local E, G, L, T

local STRINGS = {
	Minimap = "Minimap", MinimapSize = "Size", MinimapZone = "Show zone name", MinimapClock = "Show clock",
	MinimapNodes = "Show harvest nodes", MinimapEvents = "Show public events",
}

local ZONE = 18 -- height of the row above the map: zone name left, clock right

local function Cfg() return E.db.profile.minimap end

-- Minimap marker names (unit:GetMiniMapMarkers) we draw, and their client sprites. The first listed
-- marker a unit has wins.
local I = "IconSprites:Icon_MapNode_Map_"
local MARKERS = {}
local ORDER = {}
local function Marker(strName, strIcon, bSmall)
	MARKERS[strName] = { icon = strIcon, small = bSmall }
	ORDER[#ORDER + 1] = strName
end
Marker("GroupMember", I .. "GroupMember")
for _, q in ipairs({ { "QuestReward", "sprMM_QuestCompleteUntracked" }, { "QuestReceiving", "sprMM_QuestCompleteOngoing" },
		{ "QuestNew", I .. "Quest" }, { "QuestNewMain", I .. "Quest" }, { "QuestNewRepeatable", I .. "Quest" } }) do
	Marker(q[1], q[2])
	for _, strPath in ipairs({ "Soldier", "Settler", "Scientist", "Explorer" }) do Marker(q[1] .. strPath, I .. strPath) end
end
Marker("QuestNewSoon", I .. "Quest_Disabled")
Marker("QuestNewMainSoon", I .. "Quest_Disabled")
Marker("QuestKill", "sprMM_TargetCreature", true)
Marker("QuestTarget", "sprMM_TargetObjective", true)
Marker("PublicEventKill", "sprMM_TargetCreature", true)
Marker("PublicEventTarget", "sprMM_TargetObjective", true)
for _, v in ipairs({ "Armor", "Consumable", "ElderGem", "Housing", "Mount", "Renown", "Reputation", "ResourceConversion",
		"Tradeskill", "Weapon" }) do
	Marker("Vendor" .. v, I .. "Vendor_" .. v)
end
for _, m in ipairs({ { "Vendor", "Vendor" }, { "VendorGeneral", "Vendor" }, { "Trainer", "Trainer" },
		{ "TradeskillTrainer", "Trainer" }, { "CraftingStation", "Tradeskill" }, { "Mail", "Mailbox" }, { "Bank", "Bank" },
		{ "GuildBank", "Bank" }, { "CommodityMarketplace", "CommoditiesExchange" }, { "ItemAuctionhouse", "AuctionHouse" },
		{ "Dye", "DyeSpecialist" }, { "FlightPathSettler", "Vendor_Flight" }, { "FlightPath", "Taxi_Undiscovered" },
		{ "FlightPathNew", "Taxi" }, { "InstancePortal", "Portal" }, { "BindPoint", "Gate" }, { "BindPointCurrent", "Gate" },
		{ "CityDirections", "CityDirections" }, { "TalkTo", "Chat" }, { "ConvertItem", "Vendor_ResourceConversion" },
		{ "ConvertRep", "Vendor_Reputation" } }) do
	Marker(m[1], I .. m[2])
end
Marker("Hostile", "ClientSprites:MiniMapMarkerTiny", true)
Marker("Neutral", "ClientSprites:MiniMapMarkerTiny", true)

-- Harvest nodes by the tradeskill that gathers them.
local NODES = { Mining = "Node_Mining", ["Relic Hunter"] = "Node_Relic", Survivalist = "Node_Tree", Farmer = "Node_Plant",
	Fishing = "Node_Fishing" }

local COLORS = { Hostile = "ffff4040", Neutral = "ffffd040" }

local function Info(strIcon, strColor)
	local cr = ApolloColor.new(strColor or "ffffffff")
	return { strIcon = strIcon, strIconEdge = "", crObject = cr, crEdge = cr }
end

-- Units ------------------------------------------------------------------------------------------

-- self.units: every unit seen, so ones skipped now (another subzone, a node you can't gather yet) can
-- show later; self.shown: ids on the map.
function M:AddUnit(unit)
	if not (self.map and unit and unit:IsValid()) or unit == GameLib.GetPlayerUnit() then return end
	local id = unit:GetId()
	self.units[id] = unit
	if self.shown[id] then self.map:RemoveUnit(unit) end
	self.shown[id] = nil
	if not unit:IsVisibleOnCurrentZoneMinimap() then return end
	local strIcon, bSmall, strColor
	if unit:GetType() == "Harvest" then
		local strNode = NODES[unit:GetHarvestRequiredTradeskillName() or ""]
		if not (strNode and Cfg().nodes and unit:CanBeHarvestedBy(GameLib.GetPlayerUnit())) then return end
		strIcon = I .. strNode
	else
		local tHas = {}
		for _, strMarker in ipairs(unit:GetMiniMapMarkers() or {}) do tHas[strMarker] = true end
		for _, strMarker in ipairs(ORDER) do
			if tHas[strMarker] then
				strIcon, bSmall, strColor = MARKERS[strMarker].icon, MARKERS[strMarker].small, COLORS[strMarker]
				break
			end
		end
		if not strIcon then return end
	end
	local tFlags = { bNeverShowOnEdge = true, bFixedSizeMedium = not bSmall, bFixedSizeSmall = bSmall or nil }
	self.map:AddUnit(unit, GameLib.CodeEnumMapOverlayType.Unit, Info(strIcon, strColor), tFlags, false)
	self.shown[id] = true
end

function M:OnUnitCreated(unit) self:AddUnit(unit) end
function M:OnUnitChanged(unit) self:AddUnit(unit) end

function M:OnUnitDestroyed(unit)
	if not unit then return end
	local id = unit:GetId()
	if self.shown[id] and self.map then self.map:RemoveUnit(unit) end
	self.shown[id], self.units[id] = nil, nil
end

-- ponytail: re-adds every known unit (subzone change, new tradeskill, rebuild); fine for a few hundred units.
function M:ReAddUnits()
	local units = {}
	for id, unit in pairs(self.units) do
		if unit:IsValid() then units[#units + 1] = unit else self.units[id], self.shown[id] = nil, nil end
	end
	for _, unit in ipairs(units) do self:AddUnit(unit) end
end

-- Quests, path missions and public events: rebuilt whole when anything about them changes. -------

function M:UpdateQuests()
	if not self.map then return end
	self.map:RemoveObjectsByType(GameLib.CodeEnumMapOverlayType.QuestObjective)
	local n = 0
	for _, epi in ipairs(QuestLib.GetTrackedEpisodes(false) or {}) do
		for _, quest in ipairs(epi:GetTrackedQuests(0, false) or {}) do
			n = n + 1
			self.map:AddQuestIndicator(quest, tostring(n), Info("sprMM_QuestTrackedActivate"), { bAboveOverlay = true }, false)
		end
	end
end

function M:UpdatePath()
	if not self.map then return end
	self.map:RemoveObjectsByType(GameLib.CodeEnumMapOverlayType.PathObjective)
	local epi = PlayerPathLib.GetCurrentEpisode()
	for _, mission in ipairs(epi and epi:GetMissions() or {}) do
		if not mission:IsComplete() then
			self.map:AddPathIndicator(mission, Info(mission:GetMapIcon()), { bNeverShowOnEdge = true }, false)
		end
	end
end

function M:UpdateEvents()
	if not self.map then return end
	self.map:RemoveObjectsByType(self.eEvent)
	if not Cfg().events then return end
	for _, pe in ipairs(PublicEventsLib.GetActivePublicEventList() or {}) do
		for _, tPos in ipairs(pe:GetLocations() or {}) do
			self.map:AddObject(self.eEvent, tPos, pe:GetName(), Info("sprMM_POI"), { bNeverShowOnEdge = not pe:ShouldShowOnMiniMapEdge() }, false)
		end
	end
end

-- Text -------------------------------------------------------------------------------------------

function M:OnTimer()
	if not self.wnd then return end
	local c = Cfg()
	if c.zone then
		local strZone, strSub = GetCurrentZoneName() or "", GetCurrentSubZoneName() or ""
		G.Find(self.wnd, "Zone"):SetText(strSub ~= "" and strSub ~= strZone and (strSub .. ", " .. strZone) or strZone)
	end
	if c.clock then
		local t = GameLib.GetLocalTime() or {}
		local p = E.db.profile.panels
		G.Find(self.wnd, "Clock"):SetText(T.Clock(t.nHour or 0, t.nMinute or 0, not p or p.clock24 ~= false))
	end
end

function M:OnSubZoneChanged()
	self:ReAddUnits()
	self:OnTimer()
end

-- Build ------------------------------------------------------------------------------------------

local function Default()
	local c = Cfg()
	local nTop = (c.zone or c.clock) and ZONE or 0
	return { 1, 0, 1, 0, -8 - c.size, 8, -8, 8 + c.size + nTop }
end

function M:Build()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	self.shown = {}
	local c, theme = Cfg(), E:Theme()
	local nTop = (c.zone or c.clock) and ZONE or 0
	-- The map draws over its siblings, so the text sits in a row above it.
	local children = {}
	if c.zone then children[#children + 1] = G.Text("Zone", { 0, 0, 1, 0, 2, 0, c.clock and -50 or -2, ZONE }, "", { color = theme.text }) end
	if c.clock then children[#children + 1] = G.Text("Clock", { 1, 0, 1, 0, -60, 0, -2, ZONE }, "", { color = theme.text, right = true }) end
	local holder = G.Window("Holder", { 0, 0, 1, 1, 0, nTop, 0, 0 }, theme, {
		{ class = "MiniMapWindow", name = "Map", anchor = G.Fill(0), attrs = {
			Mask = "", CircularItems = false, ItemRadius = "1", IgnoreMouse = true, MapOrientation = "0",
			NewControlDepth = "2", Picture = false, Sprite = "",
		} },
	})
	holder.attrs.IgnoreMouse = false
	holder.on = { MouseWheel = function(_, _, _, _, fScroll)
		if fScroll > 0 then self.map:ZoomIn() else self.map:ZoomOut() end
	end }
	children[#children + 1] = holder
	self.wnd = G.Create({ name = "EldanUIMinimap", anchor = Default(), attrs = { IgnoreMouse = true }, children = children }, nil)
	self.map = G.Find(self.wnd, "Map")
	self.eEvent = self.map:CreateOverlayType()
	E.minimap = self.map -- for other modules' pins (the levelling guide); they re-pin on MinimapBuilt
	E:RegisterMover("minimap", self.wnd, L.Minimap, Default)
	self:ReAddUnits()
	self:UpdateQuests()
	self:UpdatePath()
	self:UpdateEvents()
	self:OnTimer()
	E:Fire("MinimapBuilt", self.map)
end

local function Options()
	return {
		{ type = "range", label = L.MinimapSize, path = "minimap.size", min = 120, max = 400, step = 10 },
		{ type = "toggle", label = L.MinimapZone, path = "minimap.zone" },
		{ type = "toggle", label = L.MinimapClock, path = "minimap.clock" },
		{ type = "toggle", label = L.MinimapNodes, path = "minimap.nodes" },
		{ type = "toggle", label = L.MinimapEvents, path = "minimap.events" },
	}
end

function M:OnLoad()
	E, G, T = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.Tags
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	Apollo.LoadSprites("NoCompass.xml") -- empties the compass ring the map window draws
	self.units, self.shown = {}, {}
	E:RegisterDefaults("minimap", { size = 200, zone = true, clock = true, nodes = true, events = true })
	E:RegisterOptions("minimap", L.Minimap, 35, Options())
	for strEvent, strFn in pairs({
		UnitCreated = "OnUnitCreated", UnitDestroyed = "OnUnitDestroyed",
		UnitMiniMapMarkerChanged = "OnUnitChanged", UnitActivationTypeChanged = "OnUnitChanged",
		SubZoneChanged = "OnSubZoneChanged",
		QuestTrackedChanged = "UpdateQuests", QuestStateChanged = "UpdateQuests", QuestObjectiveUpdated = "UpdateQuests",
		PlayerPathMissionActivate = "UpdatePath", PlayerPathMissionUpdate = "UpdatePath",
		PlayerPathMissionDeactivate = "UpdatePath", PlayerPathMissionComplete = "UpdatePath",
		PublicEventStart = "UpdateEvents", PublicEventEnd = "UpdateEvents", PublicEventLeave = "UpdateEvents",
		PublicEventLocationAdded = "UpdateEvents", PublicEventLocationRemoved = "UpdateEvents",
		-- Harvest nodes depend on known tradeskills.
		PlayerLevelChange = "ReAddUnits", TradeskillLearnedFromTHOR = "ReAddUnits",
	}) do
		Apollo.RegisterEventHandler(strEvent, strFn, self)
	end
	self:Build()
	E:On("ProfileChanged", function() self:Build() end)
	E:On("ThemeChanged", function() self:Build() end)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^minimap%.") then self:Build() end
	end)
	self.timer = ApolloTimer.Create(1.0, true, "OnTimer", self)
end

Apollo.RegisterAddon(M, false, "", { "EldanUI" })
