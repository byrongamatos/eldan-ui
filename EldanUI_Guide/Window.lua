-- The adventure guide window: a search box, the places on the left (continents with their zones, then dungeons and
-- raids), and a page on the right: a zone (its map with pins, the category toggles, the list by category), an entry
-- (model, level, abilities, rewards, what Bezgelor has of it) or an instance (bosses in order, loot, the alerts pack).
local GU = EldanUI_Guide
local WIDTH, HEIGHT, NAV = 980, 660, 230
local STATUS_COLOR = { implemented = "ff5ad25a", partial = "fff2d24a", missing = "ffe04040", guess = "ff9ab8d8" }

local function E() return GU.E end
local function G() return GU.E.Gui end
local function L() return GU.E.L end
local function D() return EldanUI_GuideData end

-- One word for an entry's status: its own word, or for several parts the worst of them.
function GU.Badge(status)
	if type(status) ~= "table" then return status end
	local worst
	for _, w in ipairs({ "missing", "guess", "partial", "implemented" }) do
		for _, v in pairs(status) do if v == w then worst = worst or w end end
	end
	return worst
end

local function LevelText(v)
	if type(v) == "table" then return v[1] == v[2] and tostring(v[1]) or (v[1] .. "-" .. v[2]) end
	return v and tostring(v)
end

-- The page to open on: the zone you are in, else the instance whose world you are in, else the first page.
function GU:Here()
	local top, world = self:Where()
	if top and D().zones[top] then return { kind = "zone", zone = top } end
	for slug, inst in pairs(D().instances) do
		if inst.world == world then return { kind = "instance", slug = slug } end
	end
	return { kind = "home" }
end

function GU:Toggle()
	if self.wnd and self.wnd:IsValid() then self.wnd:Close() return end
	self.history = {}
	self:Visit()
	self:Open(self:Here())
end

function GU:Open(view, bReplace)
	if not (self.wnd and self.wnd:IsValid()) then self:Build() self.history = {} end
	if self.view and not bReplace then table.insert(self.history, self.view) end
	self.view = view
	self.wnd:Show(true)
	self.wnd:ToFront()
	self:FillNav()
	self:FillPage()
end

function GU:Back()
	local v = table.remove(self.history or {})
	if v then self:Open(v, true) end
end

function GU:Build()
	local G, theme, L = G(), E():Theme(), L()
	local content = {
		G.Text("Title", { 0, 0, 0, 0, 10, 4, 300, 26 }, L.Guide, { font = E().Media.fontHeader, color = theme.title }),
		G.Button("Close", { 1, 0, 1, 0, -28, 4, -6, 24 }, "x", theme, function() self.wnd:Close() end),
		G.Input("Search", { 0, 0, 0, 0, 10, 32, NAV, 56 }, theme, "", { onChange = function(s) self:OnSearch(s) end }),
		G.Button("Back", { 0, 0, 0, 0, NAV + 20, 32, NAV + 90, 56 }, L.GuideBack, theme, function() self:Back() end),
		G.Button("Here", { 0, 0, 0, 0, NAV + 96, 32, NAV + 206, 56 }, L.GuideHere, theme, function() self:Open(self:Here()) end),
		G.Toggle("Spoilers", { 1, 0, 1, 0, -280, 34, -10, 54 }, L.GuideSpoilers, theme, self.store.spoilers == true, function(bOn)
			self.store.spoilers = bOn or nil
			self:RefreshPins()
			-- The page may be of something now hidden: go to where you are.
			if bOn then self:Open(self:Here(), true) else self:FillNav() self:FillPage() end
		end),
		{ name = "Nav", anchor = { 0, 0, 0, 1, 10, 64, NAV, -10 }, attrs = { VScroll = true, IgnoreMouse = false } },
		{ name = "Page", anchor = { 0, 0, 1, 1, NAV + 20, 64, -10, -10 }, attrs = { IgnoreMouse = false } },
		-- Never shown: asked for continent names.
		{ class = "ZoneMapWindow", name = "Probe", anchor = { 0, 0, 0, 0, 0, 0, 1, 1 }, attrs = { Visible = false, Template = "" } },
	}
	local spec = G.Window("EldanGuide", { 0.5, 0.5, 0.5, 0.5, -WIDTH / 2, -HEIGHT / 2, WIDTH / 2, HEIGHT / 2 }, theme, content,
		{ Moveable = true, Escapable = true }, { header = 28 })
	spec.on = { WindowClosed = function(wnd, wndControl)
		if wnd == wndControl then self.wnd, self.map, self.mapTypes, self.view = nil, nil, nil, nil wnd:Destroy() end
	end }
	self.wnd = G.Create(spec, nil)
	self.probe = G.Find(self.wnd, "Probe")
	self.expanded = {}
end

function GU:ContinentName(id)
	local ok, t = pcall(function() return self.probe:GetContinentInfo(id) end)
	local s = ok and type(t) == "table" and (t.strName or t.Name)
	if type(s) == "string" and s ~= "" then return s end
	-- No name from the client (a World Story map): a continent of one zone takes the zone's name.
	local zones = D().index.continents[id]
	local z = id ~= 0 and zones and #zones == 1 and D().zones[zones[1]]
	if z and z.text then return GU.ZoneName(z) end
	return id == 0 and L().GuideNoContinent or string.format(L().GuideContinent, id)
end

function GU:OnSearch(strText)
	if #strText < 2 then
		if self.view and self.view.kind == "search" then self:Back() end
		return
	end
	self:Open({ kind = "search", q = strText }, self.view and self.view.kind == "search")
end

-- A clickable row: a flat button with a left text and an optional right text.
local function Row(name, y, h, strLeft, strRight, colorRight, bPicked, onClick)
	local G, theme = G(), E():Theme()
	local row = G.Button(name, { 0, 0, 1, 0, 0, y, -4, y + h }, "", {
		edge = bPicked and theme.accent or theme.edge, bg = bPicked and theme.bgLight or theme.bg, text = theme.text, accent = theme.accent,
	}, onClick)
	row.children[1].children = {
		G.Text("Name", { 0, 0, 1, 1, 6, 0, -90, 0 }, strLeft, { color = theme.text }),
		G.Text("Right", { 1, 0, 1, 1, -88, 0, -4, 0 }, strRight or "", { color = colorRight or theme.textDim, right = true }),
	}
	return row
end

-- All rows in one form: one XmlDoc load however long the list.
local function CreateRows(wndParent, rows, nHeight)
	wndParent:DestroyChildren()
	G().Create({ name = "Rows", anchor = { 0, 0, 1, 0, 0, 0, 0, nHeight }, attrs = { IgnoreMouse = true }, children = rows }, wndParent)
	wndParent:SetVScrollPos(0)
end

function GU:FillNav()
	local G, theme, L, v = G(), E():Theme(), L(), self.view
	local cur = v.zone
	local rows, y = {}, 0
	local conts = {}
	for c in pairs(D().index.continents) do conts[#conts + 1] = c end
	table.sort(conts)
	for _, c in ipairs(conts) do
		local zones = {}
		for _, z in ipairs(D().index.continents[c]) do if GU.ZoneKnown(self.store, z) then zones[#zones + 1] = z end end
		for _, z in ipairs(zones) do if z == cur and self.expanded[c] == nil then self.expanded[c] = true end end
		local bOpen = self.expanded[c]
		if #zones > 0 then rows[#rows + 1] = G.Button("C" .. c, { 0, 0, 1, 0, 0, y, -4, y + 22 }, (bOpen and "- " or "+ ") .. self:ContinentName(c), theme,
			function() self.expanded[c] = not bOpen self:FillNav() end)
		y = y + 24 end
		if bOpen then
			for _, top in ipairs(zones) do
				local z = D().zones[top]
				if z then
					rows[#rows + 1] = Row("Z" .. top, y, 20, "   " .. GU.ZoneName(z), z.rating and tostring(z.rating), nil,
						v.kind == "zone" and v.zone == top, function() self:Open({ kind = "zone", zone = top }) end)
					y = y + 22
				end
			end
		end
	end
	local slugs = {}
	for slug, inst in pairs(D().instances) do if GU.InstanceKnown(self.store, inst) then slugs[#slugs + 1] = slug end end
	if #slugs > 0 then
		rows[#rows + 1] = G.Text("Inst", { 0, 0, 1, 0, 2, y + 4, -4, y + 24 }, L.GuideInstances, { font = E().Media.fontBold, color = theme.accent })
		y = y + 26
	end
	table.sort(slugs, function(a, b) return D().instances[a].name < D().instances[b].name end)
	for _, slug in ipairs(slugs) do
		local inst = D().instances[slug]
		rows[#rows + 1] = Row("I" .. slug, y, 20, inst.name, inst.kind, nil, v.slug == slug,
			function() self:Open({ kind = "instance", slug = slug }) end)
		y = y + 22
	end
	CreateRows(G.Find(self.wnd, "Nav"), rows, y)
end

function GU:FillPage()
	local page = G().Find(self.wnd, "Page")
	page:DestroyChildren()
	self.map, self.mapTypes = nil, nil
	local v = self.view
	if v.kind == "zone" then self:FillZone(page, v.zone)
	elseif v.kind == "instance" then self:FillInstance(page, v.slug)
	elseif v.kind == "entry" or v.kind == "boss" then self:FillEntry(page, v)
	elseif v.kind == "search" then self:FillSearch(page, v.q)
	else G().Create(G().Text("None", { 0, 0, 1, 0, 0, 0, 0, 24 }, L().GuideNothing, { color = E():Theme().textDim }), page) end
end

-- Zone page. ---------------------------------------------------------------------------------------------------

function GU:FillZone(page, top)
	local G, theme, L, z = G(), E():Theme(), L(), D().zones[top]
	local toggles, y = {}, 0
	local bMissions = false
	for _, c in ipairs(GU.CATS) do
		local n = 0
		for _, list in ipairs(c.lists) do
			for _, e in ipairs(z[list] or {}) do if GU.Listed({}, list, e) and GU.Discovered(self.store, list, e, top) then n = n + 1 end end
		end
		bMissions = bMissions or (c.path ~= nil and n > 0)
		if n > 0 then
			toggles[#toggles + 1] = G.Toggle("T" .. c.key, { 0, 0, 1, 0, 0, y, 0, y + 20 }, c.label .. " (" .. n .. ")", theme,
				GU.IsOn(self.store, c.key), function(bOn)
					GU.SetOn(self.store, c.key, bOn)
					self:ApplyToggles()
					self:FillZoneList()
				end)
			y = y + 22
		end
	end
	if bMissions then
		toggles[#toggles + 1] = G.Toggle("HideDone", { 0, 0, 1, 0, 0, y, 0, y + 20 }, L.GuideHideDone, theme, self.store.hideDone == true,
			function(bOn)
				self.store.hideDone = bOn or nil
				self:RefreshPins()
				self:FillZoneList()
			end)
		y = y + 22
	end
	toggles[#toggles + 1] = G.Button("Unhide", { 0, 0, 1, 0, 0, y + 6, 0, y + 28 }, "", theme, function() self:UnhideZone(top) end)
	local spec = { name = "Zone", anchor = G.Fill(0), attrs = { IgnoreMouse = true }, children = {
		G.Text("Head", { 0, 0, 1, 0, 0, 0, 0, 24 }, GU.ZoneName(z) .. (z.rating and ("   " .. string.format(L.GuideRating, z.rating)) or ""),
			{ font = E().Media.fontHeader, color = theme.accent }),
		G.Flat("MapBox", { 0, 0, 0.64, 0.58, 0, 28, 0, 0 }, theme.edge, {
			{ class = "ZoneMapWindow", name = "Map", anchor = G.Fill(1), attrs = { Template = "", IgnoreMouse = false, TooltipType = "OnCursor" },
				on = {
					MouseMove = function(wnd, wndControl, nX, nY)
						if wnd ~= wndControl then return end
						local o = GU.PinAt(wnd, nX, nY)
						wnd:SetTooltip(o and self:PinTip(o) or "")
					end,
					MouseButtonDown = function(wnd, wndControl, eButton, nX, nY)
						if wnd ~= wndControl or eButton ~= GameLib.CodeEnumInputMouse.Left then return end
						local o = GU.PinAt(wnd, nX, nY)
						if o then self:Open({ kind = "entry", zone = o.zone, list = o.list, entry = o.entry }) end
					end,
				} },
			G.Text("NoMap", G.Fill(8), L.GuideNoMap, { color = theme.textDim, wrap = true, center = true }),
		}),
		-- Scrolls: a big zone with path missions has more toggles than fit beside the map.
		{ name = "Toggles", anchor = { 0.64, 0, 1, 0.58, 12, 28, 0, 0 }, attrs = { VScroll = true, IgnoreMouse = false }, children = toggles },
		{ name = "List", anchor = { 0, 0.58, 1, 1, 0, 8, 0, 0 }, attrs = { VScroll = true, IgnoreMouse = false } },
	} }
	local wnd = G.Create(spec, page)
	local map = G.Find(wnd, "Map")
	-- The map: the zone's map id from the data, the player's arrow, our pins. If the control will not take the zone,
	-- the pins stay on the stock zone map and the list below still has everything.
	local ok = z.map and pcall(function()
		map:SetZone(z.map)
		map:SetDisplayMode(ZoneMapWindow.CodeEnumDisplayMode.Scaled)
		map:SetPlayerArrowSprite("sprMap_PlayerArrow")
	end)
	G.Find(wnd, "NoMap"):Show(not ok)
	map:Show(ok and true or false)
	if ok then
		self.map = map
		self.mapTypes = GU.AddPins(map, { z }, self.store)
	end
	self:FillZoneList()
end

function GU:PinTip(o)
	local status = GU.Badge(o.entry.status)
	return GU.Name(o.entry, o.list, o.zone) .. "\n" .. (GU.KIND[o.list] or o.list) .. (status and ("  -  " .. status) or "")
end

function GU:UnhideZone(top)
	local z = D().zones[top]
	for _, c in ipairs(GU.CATS) do
		for _, list in ipairs(c.lists) do
			for _, e in ipairs(z[list] or {}) do GU.SetHidden(self.store, GU.Key(list, e), false) end
		end
	end
	self:RefreshPins()
	self:FillZoneList()
end

function GU:FillZoneList()
	local v = self.view
	if not (self.wnd and v and v.kind == "zone") then return end
	local G, theme, L, z = G(), E():Theme(), L(), D().zones[v.zone]
	local rows, y, nHidden = {}, 0, 0
	for _, c in ipairs(GU.CATS) do
		local items = {}
		for _, list in ipairs(c.lists) do
			for _, e in ipairs(z[list] or {}) do
				if GU.IsHidden(self.store, GU.Key(list, e)) then nHidden = nHidden + 1
				elseif GU.IsOn(self.store, c.key) and GU.Listed(self.store, list, e, nil, z.id) then
					local strName = GU.Name(e, list, z.id)
					if c.path and GU.rt.done(e.id) then strName = strName .. "  (" .. L.GuideDone .. ")" end
					items[#items + 1] = { list = list, e = e, name = strName }
				end
			end
		end
		if #items > 0 then
			table.sort(items, function(a, b) return a.name < b.name end)
			rows[#rows + 1] = G.Text("H" .. c.key, { 0, 0, 1, 0, 2, y, -4, y + 20 }, c.label .. " (" .. #items .. ")", { font = E().Media.fontBold, color = theme.accent })
			y = y + 22
			for i, it in ipairs(items) do
				local badge = GU.Badge(it.e.status)
				local row = Row("E" .. c.key .. i, y, 20, it.name, badge, STATUS_COLOR[badge], false,
					function() self:Open({ kind = "entry", zone = z.id, list = it.list, entry = it.e }) end)
				row.anchor[7] = -52
				local hide = G.Button("Hide" .. c.key .. i, { 1, 0, 1, 0, -48, y, -4, y + 20 }, L.GuideHide, theme, function()
					GU.SetHidden(self.store, GU.Key(it.list, it.e), true)
					self:RefreshPins()
					self:FillZoneList()
				end)
				rows[#rows + 1], rows[#rows + 2] = row, hide
				y = y + 22
			end
		end
	end
	CreateRows(G.Find(self.wnd, "List"), rows, y)
	local unhide = G.Find(self.wnd, "Unhide")
	unhide:Show(nHidden > 0)
	G.Find(unhide, "Label"):SetText(string.format(L.GuideHidden, nHidden))
end

-- Entry page. --------------------------------------------------------------------------------------------------

-- The first list that has something in it (an empty retail list must not hide Bezgelor's).
local function Some(a, b) return (a and next(a)) and a or b end

-- An entry or a boss as one shape: name, what it is, creature id, numbers, spell and item ids, status.
function GU:Card(v)
	if v.kind == "boss" then
		local inst = D().instances[v.slug]
		local b = inst.bosses[v.index]
		local r = b.retail or {}
		return { name = b.name, sub = inst.name .. "  -  " .. (b.role or "boss"), cid = b.ids and (b.ids.normal or b.ids.veteran),
			retail = b.retail, level = r.level or inst.level, rank = r.rank, health = r.health,
			abilities = Some(r.abilities, b.abilities), drops = Some(r.drops, b.drops), dropPct = r.drops and r.dropPct,
			snapshot = r.snapshot, status = b.status, prov = b.prov }
	end
	local e, list = v.entry, v.list
	local r = e.retail or {}
	local bUnit = false
	for _, l in ipairs(GU.UNIT_LISTS) do if l == list then bUnit = true end end
	return { name = GU.Name(e, list, v.zone), sub = (GU.KIND[list] or list) .. "  -  " .. GU.ZoneName(D().zones[v.zone] or { id = v.zone }),
		cid = bUnit and type(e.id) == "number" and e.id or nil, retail = e.retail, level = r.level or e.level, rank = r.rank or e.rank,
		health = r.health, abilities = Some(r.abilities, e.abilities), drops = r.drops, dropPct = r.dropPct, stock = r.stock,
		snapshot = r.snapshot, bzLevel = r.level and e.level, status = e.status, prov = e.prov,
		stockStatus = e.stock, stockMissing = e.stockMissing, at = e.at, key = GU.Key(list, e), mission = GU.IsMission(list) and e or nil }
end

-- A list of spells or items: icon, name, and the client's tooltip on hover. With bOneName (spells), one row per name:
-- a boss has several spell ids called the same (Stormtalon's Thunder Call, once for each phase). Items keep every id.
local function IconRows(ids, fnGet, bOneName, tSuffix)
	local G, theme = G(), E():Theme()
	local rows, seen = {}, {}
	for _, id in ipairs(ids or {}) do
		local obj, strName, strIcon, fnTip = fnGet(id)
		-- With bOneName (spells), a dev-only spell is left out: its name starts with a tag ("[STL] e312 - Invoker ...").
		if not (bOneName and (seen[strName] or strName:find("^%[%w+%]"))) then
			seen[strName] = true
			local suf = tSuffix and tSuffix[_]
			if type(suf) == "number" then strName = string.format("%s  %.1f%%", strName, suf)
			elseif suf then strName = strName .. suf end
			local y = #rows * 24
			local bTip = false
			rows[#rows + 1] = { name = "R" .. #rows + 1, anchor = { 0, 0, 1, 0, 0, y, -4, y + 22 },
				attrs = { IgnoreMouse = false, TooltipType = "OnCursor" },
				on = { MouseEnter = function(wnd, wndControl)
					if wnd ~= wndControl or bTip or not obj then return end
					bTip = true
					pcall(fnTip, wnd, obj)
				end },
				children = {
					{ name = "Icon", anchor = { 0, 0, 0, 0, 0, 1, 20, 21 }, attrs = { Sprite = strIcon or "", Picture = true, IgnoreMouse = true } },
					G.Text("Name", { 0, 0, 1, 1, 26, 0, 0, 0 }, strName, { color = obj and theme.text or theme.textDim }),
				} }
		end
	end
	return rows, #rows * 24
end

local function Spell(id)
	local ok, spell = pcall(GameLib.GetSpell, id)
	spell = ok and spell or nil
	local strName = spell and spell:GetName()
	-- Some names point at another spell's: "$(spell=39633)" (Stormtalon's Thunder Call).
	local ref = tonumber(type(strName) == "string" and strName:match("^%$%(spell=(%d+)%)$"))
	if ref then
		local ok2, other = pcall(GameLib.GetSpell, ref)
		strName = ok2 and other and other:GetName() or nil
	end
	return spell, (strName and strName ~= "") and strName or ("Spell " .. id), spell and spell:GetIcon(),
		function(wnd, s) Tooltip.GetSpellTooltipForm(GU, wnd, s) end
end

local function ItemOf(id)
	local ok, item = pcall(Item.GetDataFromId, id)
	item = ok and item or nil
	local strName = item and item:GetName()
	return item, (strName and strName ~= "") and strName or ("Item " .. id), item and item:GetIcon(),
		function(wnd, it) Tooltip.GetItemTooltipForm(GU, wnd, it, {}) end
end

-- What a path mission involves, one row each: its tool (a spell), a holdout's boss and waves, a soldier mission's
-- beacons, a scan's creatures. Creatures come as { id, name text id, count }; the client names them.
local function Needs(m, L)
	local function Name(t) return t[2] ~= 0 and GU.rt.text(t[2]) or string.format(L.GuideCreatureN, t[1]) end
	local function Who(t) return t[3] and t[3] > 1 and (t[3] .. "x " .. Name(t)) or Name(t) end
	local rows, suffix = {}, {}
	if m.tool then rows[1], suffix[1] = m.tool, L.GuideTool end
	for _, b in ipairs(m.boss or {}) do rows[#rows + 1] = string.format(L.GuideBossOf, Who(b)) end
	for i, w in ipairs(m.waves or {}) do
		-- Creatures of one name (several ids, one per variant) count together: "2x Fierce Skeech Scratcher".
		local names, at = {}, {}
		for _, t in ipairs(w) do
			local strName = Name(t)
			if not at[strName] then names[#names + 1], at[strName] = { strName, 0 }, #names + 1 end
			local n = names[at[strName]]
			n[2] = n[2] + (t[3] or 1)
		end
		for i, n in ipairs(names) do names[i] = n[2] > 1 and (n[2] .. "x " .. n[1]) or n[1] end
		rows[#rows + 1] = string.format(L.GuideWave, i, table.concat(names, ", "))
	end
	for _, b in ipairs(m.beacons or {}) do rows[#rows + 1] = string.format(L.GuideBeacon, Who(b)) end
	for _, t in ipairs(m.scan or {}) do rows[#rows + 1] = string.format(L.GuideScan, Who(t)) end
	return rows, suffix
end

-- A Needs row: the tool's spell (icon and tooltip), or a line of text.
local function NeedRow(x)
	if type(x) == "number" then return Spell(x) end
	return true, x, nil, function() end
end

function GU:FillEntry(page, v)
	local G, theme, L = G(), E():Theme(), L()
	local c = self:Card(v)
	local info, y = {}, 0
	local function Line(s, color, font)
		info[#info + 1] = G.Text("L" .. #info, { 0, 0, 1, 0, 0, y, 0, y + 20 }, s, { color = color or theme.text, font = font })
		y = y + 20
	end
	if c.snapshot then Line(string.format(L.GuideRetail, c.snapshot), theme.accent, E().Media.fontBold) end
	if c.level then
		local s = string.format(L.GuideLevel, LevelText(c.level))
		-- Where Bezgelor's level differs from retail's, both show.
		if c.bzLevel and LevelText(c.bzLevel) ~= LevelText(c.level) then s = s .. string.format(L.GuideOnBezgelor, LevelText(c.bzLevel)) end
		Line(s)
	end
	if c.rank then Line(string.format(L.GuideRank, tostring(c.rank))) end
	if c.mission then
		Line(string.format(L.GuideMissionType, GU.MISSION_TYPE[c.mission.type] or tostring(c.mission.type)))
		local st = GU.MissionStates()[c.mission.id]
		if st then Line(string.format(L.GuideMissionState, st == "done" and L.GuideDone or L.GuideNotDone)) end
		-- What to do, in the game's words (wrapped, three lines).
		local strSum = c.mission.sum and GU.rt.text(c.mission.sum)
		if strSum then
			info[#info + 1] = G.Text("L" .. #info, { 0, 0, 1, 0, 0, y, 0, y + 54 }, strSum, { color = theme.textDim, wrap = true })
			y = y + 58
		end
	end
	if c.health then Line(string.format(L.GuideHealth, LevelText(c.health))) end
	if c.dropPct then Line(L.GuideDropShare, theme.textDim) end
	if not (c.retail or c.mission) then Line(L.GuideNoRetail, theme.textDim) end
	y = y + 6
	Line(L.GuideStatus, theme.accent, E().Media.fontBold)
	if type(c.status) == "table" then
		local parts = {}
		for k in pairs(c.status) do parts[#parts + 1] = k end
		table.sort(parts)
		for _, k in ipairs(parts) do Line(k .. ": " .. c.status[k], STATUS_COLOR[c.status[k]]) end
	elseif c.status then
		Line(c.status, STATUS_COLOR[c.status])
	end
	if c.stockStatus then Line(L.GuideStock .. ": " .. c.stockStatus, STATUS_COLOR[c.stockStatus]) end
	if c.prov then Line(string.format(L.GuideProv, tostring(c.prov)), theme.textDim) end
	if c.at then Line(string.format(L.GuideAt, c.at[1], c.at[2]), theme.textDim) end
	local spells, hSpells
	if c.mission then
		local rows, suffix = Needs(c.mission, L)
		spells, hSpells = IconRows(rows, NeedRow, false, suffix)
	else
		spells, hSpells = IconRows(c.abilities, Spell, true)
	end
	local nAbRight = c.mission and 1 or 0.5  -- a mission's list takes the whole width (it has no rewards)
	local rewards = c.drops or c.stock
	local suffix = c.drops and c.dropPct
	if c.stock and c.stockMissing and not c.drops then
		local miss = {}
		for _, id in ipairs(c.stockMissing) do miss[id] = true end
		suffix = {}
		for i, id in ipairs(c.stock) do if miss[id] then suffix[i] = L.GuideNotOnBezgelor end end
	end
	local items, hItems = IconRows(rewards, ItemOf, false, suffix)
	local children = {
		G.Text("Head", { 0, 0, 1, 0, 0, 0, -90, 24 }, c.name, { font = E().Media.fontHeader, color = theme.accent }),
		G.Text("Sub", { 0, 0, 1, 0, 0, 24, 0, 44 }, c.sub, { color = theme.textDim }),
		{ name = "Info", anchor = { 0, 0, 1, 0, c.cid and 226 or 0, 50, 0, 300 }, attrs = { IgnoreMouse = true }, children = info },
		G.Text("AbHead", { 0, 0, nAbRight, 0, 0, 306, -8, 326 }, (c.mission and L.GuideNeeds or L.GuideAbilities) .. " (" .. #spells .. ")",
			{ font = E().Media.fontBold, color = theme.accent }),
		{ name = "Abilities", anchor = { 0, 0, nAbRight, 1, 0, 328, -8, 0 }, attrs = { VScroll = true, IgnoreMouse = false },
			children = { { name = "In", anchor = { 0, 0, 1, 0, 0, 0, 0, hSpells }, attrs = { IgnoreMouse = true }, children = spells } } },
		G.Text("RwHead", { 0.5, 0, 1, 0, 8, 306, 0, 326 }, (c.stock and not c.drops and L.GuideStock or L.GuideRewards) .. " (" .. #items .. ")",
			{ font = E().Media.fontBold, color = theme.accent }),
		{ name = "Rewards", anchor = { 0.5, 0, 1, 1, 8, 328, 0, 0 }, attrs = { VScroll = true, IgnoreMouse = false },
			children = { { name = "In", anchor = { 0, 0, 1, 0, 0, 0, 0, hItems }, attrs = { IgnoreMouse = true }, children = items } } },
	}
	-- A path mission has neither abilities nor drops; a vendor with no abilities shows only what it sells.
	if c.mission or (#spells == 0 and (c.stock or c.stockStatus)) then
		for i = #children, 1, -1 do
			local n = children[i].name
			if ((n == "AbHead" or n == "Abilities") and #spells == 0) or (c.mission and (n == "RwHead" or n == "Rewards")) then table.remove(children, i) end
		end
	end
	if c.cid then
		children[#children + 1] = G.Window("ModelBox", { 0, 0, 0, 0, 0, 50, 216, 300 }, theme, {
			{ class = "CostumeWindow", name = "Model", anchor = G.Fill(1), attrs = { Animated = true, IgnoreMouse = false } },
		}, nil, { small = true })
	end
	if c.key then
		local bHidden = GU.IsHidden(self.store, c.key)
		children[#children + 1] = G.Button("HideEntry", { 1, 0, 1, 0, -84, 0, 0, 22 }, bHidden and L.GuideOnMap or L.GuideHide, theme, function()
			GU.SetHidden(self.store, c.key, not bHidden)
			self:RefreshPins()
			self:FillPage()
		end)
	end
	local wnd = G.Create({ name = "Entry", anchor = G.Fill(0), attrs = { IgnoreMouse = true }, children = children }, page)
	local model = c.cid and G.Find(wnd, "Model")
	if model then pcall(function() model:SetCostumeToCreatureId(c.cid) end) end
end

-- Instance page. -----------------------------------------------------------------------------------------------

function GU:FillInstance(page, slug)
	local G, theme, L = G(), E():Theme(), L()
	local inst = D().instances[slug]
	local sub = {}
	for _, s in ipairs({ inst.kind, inst.level and string.format(L.GuideLevel, LevelText(inst.level)), inst.rating and string.format(L.GuideRating, inst.rating) }) do
		if s then sub[#sub + 1] = s end
	end
	local children = {
		G.Text("Head", { 0, 0, 1, 0, 0, 0, -220, 24 }, inst.name, { font = E().Media.fontHeader, color = theme.accent }),
		G.Text("Sub", { 0, 0, 1, 0, 0, 24, 0, 44 }, table.concat(sub, "  -  "), { color = theme.textDim }),
		G.Text("BHead", { 0, 0, 1, 0, 0, 52, 0, 72 }, L.GuideBosses, { font = E().Media.fontBold, color = theme.accent }),
	}
	-- The encounter pack for this instance, if one is installed as an addon: its alerts live in the Alerts settings.
	for _, p in pairs(EldanUI_Packs or {}) do
		if p.name == inst.name then
			children[#children + 1] = G.Button("Pack", { 1, 0, 1, 0, -216, 0, 0, 24 }, string.format(L.GuidePack, p.name), theme,
				function() if E().slash.alerts then E().slash.alerts() end end)
		end
	end
	local y, drops = 74, {}
	for i, b in ipairs(inst.bosses) do
		local badge = GU.Badge(b.status)
		local row = Row("B" .. i, y, 24, i .. ".  " .. b.name .. (b.role == "miniboss" and "  (miniboss)" or ""), badge, STATUS_COLOR[badge], false,
			function() self:Open({ kind = "boss", slug = slug, index = i }) end)
		children[#children + 1] = row
		y = y + 26
		for _, id in ipairs((b.retail and b.retail.drops) or b.drops or {}) do drops[#drops + 1] = id end
	end
	y = y + 10
	if #drops == 0 then
		children[#children + 1] = G.Text("NoLoot", { 0, 0, 1, 0, 0, y, 0, y + 20 }, L.GuideNoLoot, { color = theme.textDim })
	else
		local items, h = IconRows(drops, ItemOf)
		children[#children + 1] = G.Text("LHead", { 0, 0, 1, 0, 0, y, 0, y + 20 }, L.GuideLoot, { font = E().Media.fontBold, color = theme.accent })
		children[#children + 1] = { name = "Loot", anchor = { 0, 0, 1, 1, 0, y + 22, 0, 0 }, attrs = { VScroll = true, IgnoreMouse = false },
			children = { { name = "In", anchor = { 0, 0, 1, 0, 0, 0, 0, h }, attrs = { IgnoreMouse = true }, children = items } } }
	end
	G.Create({ name = "Instance", anchor = G.Fill(0), attrs = { IgnoreMouse = true }, children = children }, page)
end

-- Search page. -------------------------------------------------------------------------------------------------

function GU:FillSearch(page, q)
	local G, theme, L = G(), E():Theme(), L()
	local hits = GU.Search(D(), q)
	local rows, y = {}, 0
	for i, h in ipairs(hits) do
		local strWhere
		if h.kind == "entry" then strWhere = GU.KIND[h.list]
		elseif h.kind == "boss" then strWhere = D().instances[h.slug].name
		else strWhere = h.kind end
		local view = h.kind == "zone" and { kind = "zone", zone = h.zone } or h.kind == "instance" and { kind = "instance", slug = h.slug } or h
		rows[#rows + 1] = Row("S" .. i, y, 22, h.name, strWhere, nil, false, function() self:Open(view) end)
		y = y + 24
	end
	if #hits == 0 then rows[1] = G.Text("None", { 0, 0, 1, 0, 0, 0, 0, 22 }, L.GuideNoResults, { color = theme.textDim }) y = 22 end
	local list = G.Create({ name = "Results", anchor = G.Fill(0), attrs = { VScroll = true, IgnoreMouse = false } }, page)
	CreateRows(list, rows, y)
end
