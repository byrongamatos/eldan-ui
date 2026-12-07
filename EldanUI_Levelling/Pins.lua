-- Eldan UI levelling guide: map pins. The current step (larger) and the next three on the stock zone map and on Eldan
-- UI's minimap, as the Adventure Guide pins its lists: one overlay type per map, AddObject per place. Only places in
-- this world; while under-level, the side content instead (the nearest larger). A setting turns them off.

local LV = EldanUI_Levelling

local SPRITE = "IconSprites:Icon_MapNode_Map_Quest" -- a stock map sprite
local NOW = { bNeverShowOnEdge = false, bFixedSizeMedium = true }
local NEXT = { bNeverShowOnEdge = true, bFixedSizeSmall = true }
local STOCK_CATEGORY = 98 -- the stock map's filter category for our type (its own are 1 to 20; the Guide's 99)

-- The places to pin: { { i = step, at = {x, y, z}, now = bool }, ... }, the current step's first.
function LV.PinList(route, current, nexts, world)
	local out = {}
	local function Add(i, now)
		local s = i and route.steps[i]
		if s and s.at and (not s.w or s.w == world) then out[#out + 1] = { i = i, at = s.at, now = now } end
	end
	Add(current, true)
	for _, j in ipairs(nexts or {}) do Add(j, false) end
	return out
end

-- Put the pins on one map, replacing ours there (the map's overlay type is made once per map window).
function LV:PinsOn(map, key)
	if not (map and map:IsValid()) then return end
	self.pinMaps, self.pinTypes = self.pinMaps or {}, self.pinTypes or {}
	if self.pinMaps[key] ~= map then self.pinMaps[key], self.pinTypes[key] = map, map:CreateOverlayType() end
	local ty = self.pinTypes[key]
	map:RemoveObjectsByType(ty)
	for _, p in ipairs(self.pins or {}) do
		local info = { strIcon = SPRITE, crObject = p.now and CColor.new(1, 1, 1, 1) or CColor.new(0.75, 0.75, 0.75, 0.85),
			strIconEdge = "", crEdge = CColor.new(1, 1, 1, 1) }
		map:AddObject(ty, { x = p.at[1], y = p.at[2], z = p.at[3] }, (LV.Text(self.route.steps[p.i])), info,
			p.now and NOW or NEXT, false, { levelling = true, step = p.i })
	end
	return ty
end

-- The stock map's hover looks every object's type up in its own tables and errors on one it does not know: ours
-- gets an entry under a category its filters never touch, shown on (as the Adventure Guide does).
local function RegisterStock(zm, ty)
	if not (ty and type(zm.tPOITypes) == "table" and type(zm.tButtonChecks) == "table") then return end
	zm.tPOITypes[ty] = zm.tPOITypes[ty] or { strType = LV.L.Levelling, strSprite = "", eCategory = STOCK_CATEGORY }
	zm.tButtonChecks[STOCK_CATEGORY] = true
end

-- Pins on both maps, when what they show changed (or force: a map window was made again).
function LV:Pins(force)
	local cfg = LV.E.db.profile.levelling
	local list = {}
	if cfg.enabled and cfg.pins and self.route and self.current then
		local now, nexts = self.current, LV.Next(self.states, self.current, 3)
		-- Under-level the step on screen is the level step: the large pin is its place (the nearest side content, where
		-- the arrow points), the other side content small; the gated quest's giver will not offer it yet.
		if self.under then now, nexts = self.side[1], { unpack(self.side, 2) } end
		list = LV.PinList(self.route, now, nexts, self.rt.world())
	end
	local parts = { tostring(self.key) }
	for _, p in ipairs(list) do parts[#parts + 1] = p.i .. (p.now and "*" or "") end
	local key = table.concat(parts, ",")
	if key == self.pinKey and not force then return end
	self.pinKey, self.pins = key, list
	local zm = Apollo.GetAddon and Apollo.GetAddon("ZoneMap")
	if zm and zm.wndZoneMap then
		local ok, ty = pcall(self.PinsOn, self, zm.wndZoneMap, "zone")
		if ok then RegisterStock(zm, ty) end
	end
	self:PinsOn(LV.E.minimap, "mini")
end

-- The stock map makes its window when first opened: pin it a moment later.
function LV:OnToggleZoneMap() self.timerPins = ApolloTimer.Create(0.5, false, "OnPinsAgain", self) end
function LV:OnPinsAgain() self:Pins(true) end

function LV:OnLoadPins()
	Apollo.RegisterEventHandler("ToggleZoneMap", "OnToggleZoneMap", self)
	LV.E:On("MinimapBuilt", function() self:Pins(true) end)
end
