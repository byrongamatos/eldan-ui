-- The guide's pins: on the map in the guide's window and on the stock zone map (Apollo.GetAddon("ZoneMap").wndZoneMap,
-- when the stock map addon is the one in use). One overlay type per category, so a toggle shows or hides its pins.
local GU = EldanUI_Guide

-- Icon and tint per list (sprites the stock maps use).
local PIN = {
	mobs = { "sprMM_TargetCreature", "ffe0a040" }, worldBosses = { "sprMM_TargetCreature", "ffe04040" },
	events = { "sprMM_TargetObjective", "fff2d24a" }, challenges = { "sprMM_TargetObjective", "ff3fa9f5" },
	lore = { "sprMM_POI", "ff31fcf6" }, services = { "sprMM_POI", "ffffffff" },
	vendors = { "IconSprites:Icon_MapNode_Map_Vendor", "ffffffff" }, trainers = { "IconSprites:Icon_MapNode_Map_Trainer", "ffffffff" },
	hubs = { "IconSprites:Icon_MapNode_Map_Quest", "ffffffff" }, taxis = { "IconSprites:Icon_MapNode_Map_Taxi", "ffffffff" },
	teleporters = { "IconSprites:Icon_MapNode_Map_Portal", "ffffffff" }, entrances = { "IconSprites:Icon_MapNode_Map_Gate", "ffffffff" },
	soldier = { "IconSprites:Icon_MapNode_Map_Soldier", "ffffffff" }, settler = { "IconSprites:Icon_MapNode_Map_Settler", "ffffffff" },
	scientist = { "IconSprites:Icon_MapNode_Map_Scientist", "ffffffff" }, explorer = { "IconSprites:Icon_MapNode_Map_Explorer", "ffffffff" },
}
local OPTIONS = { bNeverShowOnEdge = true, bFixedSizeSmall = true }

local function Color(hex)
	local function c(i) return tonumber(hex:sub(i, i + 1), 16) / 255 end
	return CColor.new(c(3), c(5), c(7), c(1))
end

-- Puts the pins of these zones on a map (replacing the ones it had), each category shown or hidden by its toggle.
-- types: the map's overlay types from an earlier call, so a map gets them once. Returns them.
function GU.AddPins(map, zones, store, types)
	types = types or {}
	for _, c in ipairs(GU.CATS) do
		types[c.key] = types[c.key] or map:CreateOverlayType()
		map:RemoveObjectsByType(types[c.key])
	end
	for _, z in ipairs(zones) do
		for _, c in ipairs(GU.CATS) do
			for _, list in ipairs(c.lists) do
				local info = { strIcon = PIN[list][1], crObject = Color(PIN[list][2]), strIconEdge = "", crEdge = Color("ffffffff") }
				for _, e in ipairs(z[list] or {}) do
					if e.at and not GU.IsHidden(store, GU.Key(list, e)) and GU.Listed(store, list, e, nil, z.id) then
						-- A pin at each of the entry's places (a path mission can have up to four).
						local strName = GU.Name(e, list, z.id)
						for _, at in ipairs({ e.at, unpack(e.more or {}) }) do
							map:AddObject(types[c.key], { x = at[1], y = 0, z = at[2] }, strName, info, OPTIONS,
								not GU.IsOn(store, c.key), { guide = true, zone = z.id, list = list, entry = e })
						end
					end
				end
			end
		end
	end
	return types
end

-- The guide pin under a point of a map window, if any.
function GU.PinAt(map, nX, nY)
	local p = map:WindowPointToClientPoint(nX, nY)
	for _, o in pairs(map:GetObjectsAt(p.x, p.y) or {}) do
		if type(o.userData) == "table" and o.userData.guide then return o.userData end
	end
end

local function Apply(map, types, store)
	if not (map and types and map:IsValid()) then return end
	for _, c in ipairs(GU.CATS) do
		if GU.IsOn(store, c.key) then map:ShowObjectsByType(types[c.key]) else map:HideObjectsByType(types[c.key]) end
	end
end

function GU:ApplyToggles()
	Apply(self.map, self.mapTypes, self.store)
	Apply(self.stock, self.stockTypes, self.store)
end

-- After an entry is hidden or shown, or the zone changes: put the pins back on both maps.
function GU:RefreshPins()
	if self.map and self.map:IsValid() and self.view and self.view.kind == "zone" then
		self.mapTypes = GU.AddPins(self.map, { EldanUI_GuideData.zones[self.view.zone] }, self.store, self.mapTypes)
	end
	self:StockPins()
end

-- The stock zone map: the pins of every zone in your world (the map can be panned to the next zone).
function GU:StockPins()
	local zm = Apollo.GetAddon("ZoneMap")
	local map = zm and zm.wndZoneMap
	if not (map and map:IsValid() and self.store) then return end
	if map ~= self.stock then self.stock, self.stockTypes = map, nil end
	local _, world = self:Where()
	local zones = {}
	for _, z in pairs(EldanUI_GuideData.zones) do if z.world == world then zones[#zones + 1] = z end end
	local ok, types = pcall(GU.AddPins, map, zones, self.store, self.stockTypes)
	if ok then self.stockTypes = types else self.E:Print("Eldan UI guide: " .. tostring(types)) end
	GU.RegisterStockTypes(zm, self.stockTypes)
end

-- The stock map's hover looks every object's type up in its own tables (tPOITypes, then the filter state in
-- tButtonChecks by the type's category) and errors on a type it does not know. Our types get an entry, under a
-- category of their own that its filters never touch (99; the stock ones are 1 to 20), shown on.
local STOCK_CATEGORY = 99
function GU.RegisterStockTypes(zm, types)
	if not (zm and type(zm.tPOITypes) == "table" and type(zm.tButtonChecks) == "table" and types) then return end
	for _, ty in pairs(types) do
		zm.tPOITypes[ty] = zm.tPOITypes[ty] or { strType = GU.E.L.Guide, strSprite = "", eCategory = STOCK_CATEGORY }
	end
	zm.tButtonChecks[STOCK_CATEGORY] = true
end

-- The stock map builds its window when first opened: add the pins a moment later.
function GU:OnToggleZoneMap()
	self.timerStock = ApolloTimer.Create(0.5, false, "StockPins", self)
end
