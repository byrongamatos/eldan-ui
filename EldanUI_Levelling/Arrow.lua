-- Eldan UI levelling guide: the pointer. Our own arrow (the default) turns to the step's place, with the distance under
-- it and a ring when you are there; the game's waypoint (SetNavPoint, shown on the stock map, minimap and its own hint
-- arrow) is a setting. If the arrow's sprite does not load, the arrow falls back to the game's waypoint.

local LV = EldanUI_Levelling
local E, G, L

local SIZE, NEAR = 64, 15 -- the arrow's size; metres that count as "there" for a step with no radius of its own

-- Low in the middle, between the player and target frames, under a healer's party frames (bottom -330) and over the
-- action bars: clear of every module's default place (tests/mover_defaults.lua).
local function Default() return { 0.5, 1, 0.5, 1, -SIZE / 2, -330, SIZE / 2, -330 + SIZE + 18 } end

-- The arrow's art for a look (E:Skin()): the painted looks (crystal, neon, gilded obsidian) have their own set in full
-- colour, untinted; the holo set (grey to white, tinted with the accent) serves Full holo, Clean, Tactical and Flat.
-- Returns the arrow and ring sprites (EldanUI/Sprites.xml) and the tint, nil for the accent.
function LV.ArrowArt(skin)
	local id = skin and skin.id
	local set = id or "holo"
	return "EldanArrow_" .. set, "EldanRing_" .. set, id and "ffffffff" or nil
end

-- Whether the arrow's sprite for this look loaded (else the game's waypoint stands in).
function LV.HasArrowArt()
	return Apollo.IsSpriteLoaded ~= nil and Apollo.IsSpriteLoaded((LV.ArrowArt(LV.E:Skin()))) == true
end

-- What to point at: a place set with /eui levelling way, else the current step's place in this world.
function LV:Target()
	if self.way then return self.way, NEAR end
	local s = self:Step()
	if not (s and s.at) or (s.w and s.w ~= self.rt.world()) then return nil end
	return s.at, s.r or NEAR
end

-- Which pointers to use: "arrow" (ours, or the waypoint without its art), "nav", "both", "none".
function LV.Pointers(mode, bArt)
	if mode == "none" then return false, false end
	if mode == "nav" then return false, true end
	if mode == "both" then return bArt, true end
	return bArt, not bArt
end

function LV:Point()
	local cfg = E.db.profile.levelling
	local at = cfg.enabled and self:Target() or nil
	local bArrow, bNav = LV.Pointers(cfg.pointer, LV.HasArrowArt())
	self.arrowOn = at ~= nil and bArrow
	if self.wndArrow then self.wndArrow:Show(self.arrowOn, true) end
	local key = at and bNav and table.concat(at, ",") or nil
	if key ~= self.navKey then
		if key then
			local zone = GameLib.GetCurrentZoneMap and GameLib.GetCurrentZoneMap()
			GameLib.SetNavPoint({ x = at[1], y = at[2], z = at[3] }, zone and zone.id)
			GameLib.ShowNavPointHintArrow()
		elseif self.navKey then
			GameLib.ClearNavPoint() -- only the waypoint we set
		end
		self.navKey = key
	end
	self:Tick()
end

-- Every half second: turn the arrow, the distance, the ring; the step frame's distance.
function LV:Tick()
	local at, r = self:Target()
	local x, _, z, fx, fz = self.rt.pos()
	self.dist = (at and x) and LV.Distance(x, z, at[1], at[3]) or nil
	if self.DrawDistance then self:DrawDistance() end
	local wnd = self.wndArrow
	if not (self.arrowOn and wnd and wnd:IsValid() and self.dist) then return end
	G.Find(wnd, "Arrow"):SetRotation(LV.Angle(x, z, fx, fz, at[1], at[3]))
	G.Find(wnd, "Distance"):SetText(string.format(L.LvlDistance, self.dist))
	local bHere = self.dist <= r
	G.Find(wnd, "Arrow"):Show(not bHere, true)
	G.Find(wnd, "Ring"):Show(bHere, true)
end

local function Build(self)
	E, G, L = LV.E, LV.E.Gui, LV.L
	if self.wndArrow and self.wndArrow:IsValid() then self.wndArrow:Destroy() end
	local theme = E:Theme()
	local arrow, ring, tint = LV.ArrowArt(E:Skin())
	local function Pic(name, sprite)
		return { name = name, anchor = { 0, 0, 1, 0, 0, 0, 0, SIZE }, attrs = { Sprite = sprite, Picture = true, BGColor = tint or theme.accent, IgnoreMouse = true } }
	end
	self.wndArrow = G.Create({ name = "EldanLevellingArrow", anchor = Default(), attrs = { IgnoreMouse = true, NoClip = true }, children = {
		Pic("Arrow", arrow), Pic("Ring", ring),
		G.Text("Distance", { 0, 1, 1, 1, -20, -18, 20, 0 }, "", { center = true, color = theme.text }),
	} }, nil)
	E:RegisterMover("levellingArrow", self.wndArrow, L.LvlArrowMover, Default)
	self.wndArrow:Show(false, true)
end
LV.builders[#LV.builders + 1] = Build
