-- Eldan UI: the skin. The look of windows, buttons and bars, picked in the settings: a border
-- style (Full holo by default, Clean holo, Tactical, or Flat, today's 1-pixel look), a bar texture, a panel
-- background and the accent colour (holo cyan, or your class colour). Sprites: EldanUI/Holo.xml and media/holo,
-- built by tools/textures/make.py; all white or grey, so BGColor (windows) and BarColor (bars) tint them.
--
-- E:Theme() carries the skin (theme.skin), so every G.Button takes it. A module's own frames take it by being built
-- with G.Window (instead of G.Panel), and its bars with G.Bar (a ProgressBar) or G.Track (a fill it resizes).
-- With the Flat style and the Flat bar texture everything is exactly the 1-pixel look from before the skin.
--
-- The painted looks (Astral Crystal, Neon Circuit, Gilded Obsidian) are full-colour
-- sprites, not tinted: a frame in three sizes reaching past the window (Looks.lua has the sizes), a panel, a title
-- strip, buttons, a bar with energy flowing in it and a spark on its end, and animated sprites (several <Frame>s,
-- Cycle="1", in Looks.xml) for the pulse, the shimmer on the top rail and the title's underline. With the
-- Animations setting off each animated sprite is swapped for its one-frame twin (<name>_still).

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local G = E.Gui

-- Border styles: their sprites (EldanHolo_<Key><Part>), corner brackets, overlays and which button shape they use.
-- `small` is the variant for small frames (unit frames, cast bars).
E.SkinBorders = {
	full = { key = "Full", overlays = { "EldanHolo_Scanlines", "EldanHolo_Sheen" }, button = "Clean", cut = 6 },
	clean = { key = "Clean", overlays = {}, button = "Clean", cut = 4 },
	tactical = { key = "Tactical", overlays = {}, button = "Tactical", cut = 9, ticks = true },
	crystal = { painted = "crystal" }, neon = { painted = "neon" }, obsidian = { painted = "obsidian" },
	flat = false,
}
E.SkinBars = {
	gloss = "EldanHolo_BarGloss", segmented = "EldanHolo_BarSegmented", scanline = "EldanHolo_BarScanline",
	chevron = "EldanHolo_BarChevron", glow = "EldanHolo_BarGlow", flat = E.Media.flat,
}
E.SkinPanels = { hex = "EldanHolo_GridHex", fine = "EldanHolo_GridFine", tactical = "EldanHolo_GridTactical", plain = false }
E.SkinAccents = { cyan = "ff31fcf6", class = "class" }
-- "look": the window style's own bar texture and background (glossy and hex grid for the holo styles).
E.SkinDefaults = { border = "full", bar = "look", panel = "look", accent = "cyan", anim = true }

-- The glow outside a window's edge, in pixels (the border sprites' outer ring).
local GLOW = 8

-- The current skin: { border = table or false, look = Looks.lua entry or nil, id = its key, bar = sprite, empty =
-- sprite, edge = sprite or nil (holo gloss: a lit edge), flow and spark = sprites or nil (painted bars), panel =
-- sprite or false, panelTint, accent = "aarrggbb", anim = bool }. `over`: picks to use instead of the saved ones (the
-- wizard's previews).
function E:Skin(over)
	local s = over or self.db and self.db.profile.general.skin or E.SkinDefaults
	local border = E.SkinBorders[s.border]
	if border == nil then border = E.SkinBorders.full end
	local id = border and border.painted
	local look = id and E.SkinLooks[id]
	local anim = s.anim ~= false
	local function P(part, animated) return "EldanLook_" .. id .. "_" .. part .. ((animated and not anim) and "_still" or "") end
	local accent = E.SkinAccents[s.accent] or E.SkinAccents.cyan
	if accent == "class" then
		local unit = GameLib.GetPlayerUnit and GameLib.GetPlayerUnit()
		accent = unit and self:ClassColor(unit:GetClassId()) or E.SkinAccents.cyan
	elseif look then
		accent = look.accent
	end
	local panel, panelTint = E.SkinPanels[s.panel], accent
	if s.panel == "look" and look then panel, panelTint = P("panel"), "ffffffff"
	elseif panel == nil then panel = E.SkinPanels.hex end
	local skin = { border = border, look = look, id = id, panel = panel, panelTint = panelTint, accent = accent, anim = anim }
	if s.bar == "look" and look then
		skin.bar, skin.empty, skin.flow, skin.spark, skin.sparkSm = P("bar"), P("empty"), P("flow", true), P("spark", true), P("spark_sm", true)
	else
		local key = (s.bar == "look" or not E.SkinBars[s.bar]) and "gloss" or s.bar
		skin.bar = E.SkinBars[key]
		skin.empty = skin.bar ~= E.Media.flat and "EldanHolo_BarEmpty" or ""
		skin.edge = key == "gloss" and "EldanHolo_BarEdge" or nil
	end
	return skin
end

-- The theme with the skin: what G.Button and G.Window read. The theme's own colours stay as they are, except that a
-- painted look's highlights take its accent and its titles (theme.title: the accent elsewhere) its title colour
-- (white on the bright crystal and neon plates), or the class colour with that accent.
-- On a skinned bar the theme's dark health colour sat on the dark empty track (about 1.1:1), so a skinned theme uses
-- its healthSkin colour (Media.lua) instead; the Flat style keeps the flat look's colours.
local Colours = E.Theme
function E:Theme(over)
	local skin = self:Skin(over)
	local t = setmetatable({ skin = skin }, { __index = Colours(self) })
	t.accent = skin.look and skin.accent or t.accent
	if skin.border and t.healthSkin then t.health = t.healthSkin end
	t.title = (skin.look and not (self.db and self.db.profile.general.skin.accent == "class")) and skin.look.title or t.accent
	return t
end
E.SkinTheme = E.Theme

local OUT = { NoClip = true } -- for a child drawn past its parent's edge
local function Pic(name, anchor, sprite, color, extra)
	local attrs = { Sprite = sprite, Picture = true, BGColor = color or "ffffffff", IgnoreMouse = true }
	for k, v in pairs(extra or {}) do attrs[k] = v end
	return { name = name, anchor = anchor, attrs = attrs }
end

-- A window's height when its anchor fixes it (both top and bottom on the same point), else nil.
local function Height(a) return a and a[2] == a[4] and a[8] - a[6] or nil end

-- A painted look's window: the theme's background, the look's panel, a pulsing glow inside the edge, the title strip
-- with its breathing underline, the frame reaching (ox, oy) past the window, a shimmer running along its top rail and
-- (large frames) the centre ornaments. The frame size follows the window's height: frame, frame_sm (opts.small or
-- too short for the large one), frame_xs (too short for that too: no pulse or shimmer).
local function PaintedWindow(name, anchor, theme, children, extra, opts, skin)
	local look, h = skin.look, Height(anchor)
	local size = (opts.small or (h and h - 2 < look.frame.min)) and "frame_sm" or "frame"
	if size == "frame_sm" and h and h - 2 < look.frame_sm.min then size = "frame_xs" end
	local F = look[size]
	local function P(part, animated) return "EldanLook_" .. skin.id .. "_" .. part .. ((animated and not skin.anim) and "_still" or "") end
	-- The look's panel (opaque), or the theme's background, is the window's own sprite, drawn under every child: as
	-- children, the tiled panel hid the title strip after it and a background before it hid the panel (in the client).
	local own = skin.panelTint == "ffffffff" and skin.panel
	local kids = {}
	if skin.panel and not own then kids[#kids + 1] = Pic("SkinPanel", G.Fill(0), skin.panel, skin.panelTint) end
	if size ~= "frame_xs" then kids[#kids + 1] = Pic("SkinPulse", G.Fill(0), P(size == "frame" and "pulse" or "pulse_sm", true)) end
	if opts.header then
		local hh = opts.header
		kids[#kids + 1] = Pic("SkinHeader", { 0, 0, 1, 0, 0, 0, 0, hh }, P(hh >= 24 and "header" or "header_sm"))
		kids[#kids + 1] = Pic("SkinBreath", { 0, 0, 1, 0, 0, hh - 4, 0, hh + 4 }, P("breath", true))
	end
	kids[#kids + 1] = Pic("SkinFrame", { 0, 0, 1, 1, -F.ox, -F.oy, F.ox, F.oy }, P(size), nil, OUT)
	if size ~= "frame_xs" then
		kids[#kids + 1] = Pic("SkinShimmer", { 0, 0, 1, 0, F.left - F.ox, F.rail - F.oy - 5, F.ox - F.right, F.rail - F.oy + 5 }, P("shimmer", true), nil, OUT)
	end
	if size == "frame" and look.ornament then
		local w, oh = look.ornament.w, look.ornament.h
		kids[#kids + 1] = Pic("SkinOrnamentTop", { 0.5, 0, 0.5, 0, -w / 2, -F.oy, w / 2, oh - F.oy }, P("centre_top"), nil, OUT)
		kids[#kids + 1] = Pic("SkinOrnamentBottom", { 0.5, 1, 0.5, 1, -w / 2, F.oy - oh, w / 2, F.oy }, P("centre_bottom"), nil, OUT)
	end
	kids[#kids + 1] = { name = "Fill", anchor = G.Fill(1), attrs = { IgnoreMouse = true }, children = children }
	local attrs = { Sprite = own or E.Media.flat, Picture = true, BGColor = own and "ffffffff" or theme.bg, IgnoreMouse = false, NoClip = true }
	for k, v in pairs(extra or {}) do attrs[k] = v end
	return { name = name, anchor = anchor, attrs = attrs, children = kids }
end

-- A window frame: with a flat skin it is G.Panel; with a holo one, a filled border with its glow outside the edge,
-- the panel texture and overlays, the corner brackets, and (opts.header = height) a title strip. Children go in a
-- "Fill" window inside, as with G.Panel. opts.small: the small border (unit frames, cast bars), no brackets.
function G.Window(name, anchor, theme, children, extra, opts)
	opts = opts or {}
	local skin = theme.skin or E:Skin()
	local b = skin.border
	if not b then return G.Panel(name, anchor, theme, children, extra) end
	if b.painted then return PaintedWindow(name, anchor, theme, children, extra, opts, skin) end
	local size = opts.small and "Small" or ""
	local glow = opts.small and GLOW / 2 or GLOW
	local cut = opts.small and math.max(2, math.floor(b.cut / 2)) or b.cut
	local kids = {
		Pic("SkinFill", G.Fill(-glow), "EldanHolo_" .. b.key .. size .. "Fill", theme.bg, OUT),
	}
	local inner = {}
	if skin.panel and not opts.small then inner[#inner + 1] = Pic("SkinPanel", G.Fill(0), skin.panel, skin.panelTint) end
	if not opts.small then
		for _, o in ipairs(b.overlays) do inner[#inner + 1] = Pic("SkinOverlay", G.Fill(0), o) end
	end
	kids[#kids + 1] = { name = "SkinTexture", anchor = G.Fill(cut), attrs = { IgnoreMouse = true }, children = inner }
	if opts.header then
		-- The title strip sits a level down, like the grid, in a holder made after the grid's and before the content's:
		-- the client drew a window's children over a shallower window's, so the grid hid a strip that was its holder's
		-- sibling, and a strip nested deeper than the content hid the window's title. The line nests in the strip.
		local h = opts.header
		local strip = Pic("SkinHeader", { 0, 0, 1, 0, 1, 1, -1, h }, "EldanHolo_" .. b.key .. "HeaderBody", theme.bgLight)
		strip.children = { Pic("SkinHeaderLine", G.Fill(0), "EldanHolo_" .. b.key .. "HeaderLine", skin.accent) }
		kids[#kids + 1] = { name = "SkinTitle", anchor = G.Fill(0), attrs = { IgnoreMouse = true }, children = { strip } }
	end
	kids[#kids + 1] = Pic("SkinLine", G.Fill(-glow), "EldanHolo_" .. b.key .. size .. "Line", skin.accent, OUT)
	if not opts.small then
		local s, o = 64, -12
		kids[#kids + 1] = Pic("SkinBracketTL", { 0, 0, 0, 0, o, o, o + s, o + s }, "EldanHolo_" .. b.key .. "BracketTL", skin.accent, OUT)
		kids[#kids + 1] = Pic("SkinBracketTR", { 1, 0, 1, 0, -o - s, o, -o, o + s }, "EldanHolo_" .. b.key .. "BracketTR", skin.accent, OUT)
		kids[#kids + 1] = Pic("SkinBracketBL", { 0, 1, 0, 1, o, -o - s, o + s, -o }, "EldanHolo_" .. b.key .. "BracketBL", skin.accent, OUT)
		kids[#kids + 1] = Pic("SkinBracketBR", { 1, 1, 1, 1, -o - s, -o - s, -o, -o }, "EldanHolo_" .. b.key .. "BracketBR", skin.accent, OUT)
		if b.ticks then
			kids[#kids + 1] = Pic("SkinTicks", { 0.5, 0, 0.5, 0, -48, -3, 48, 3 }, "EldanHolo_Ticks", skin.accent, OUT)
			kids[#kids + 1] = Pic("SkinTicksBottom", { 0.5, 1, 0.5, 1, -48, -3, 48, 3 }, "EldanHolo_Ticks", skin.accent, OUT)
		end
	end
	kids[#kids + 1] = { name = "Fill", anchor = G.Fill(1), attrs = { IgnoreMouse = true }, children = children }
	-- NoClip on each child that reaches past the window's edge (the glow, the brackets): it is the clipped window
	-- that needs it, not its parent (seen in the client).
	local attrs = { IgnoreMouse = false, NoClip = true }
	for k, v in pairs(extra or {}) do attrs[k] = v end
	return { name = name, anchor = anchor, attrs = attrs, children = kids }
end

-- A bar: a ProgressBar with the skin's texture, tinted with `color`; with the glossy texture the client draws the
-- lit leading edge itself (EdgeGlow and ProgressEdgeGlow follow the bar's value). Set it with G.SetProgress.
-- The client draws ProgressEmpty over ProgressFull (seen in the client: the fill vanished under it), so the empty
-- track is the bar window's own background sprite instead, which is drawn first.
-- A painted bar's spark rides its end as the edge glow; its energy flows in "Flow", sized to the fill by G.SetProgress.
-- Flow sits in a full-size "FlowBox", the bar's first child: a window whose anchors change at run time draws over its
-- siblings, so only FlowBox's own child moves and the bar's texts and icons (later children) stay on top.
function G.Bar(name, anchor, color, children, theme)
	local skin = theme and theme.skin or E:Skin()
	local edge = skin.edge or skin.sparkSm
	local attrs = { ProgressFull = skin.bar, ProgressEmpty = "", BarColor = color, UseValues = false,
		EdgeGlow = edge ~= nil, ProgressEdgeGlow = edge or "", IgnoreMouse = true }
	if skin.empty ~= "" then attrs.Sprite, attrs.Picture, attrs.BGColor = skin.empty, true, "ffffffff" end
	if skin.flow then
		local kids = { { name = "FlowBox", anchor = G.Fill(0), attrs = { IgnoreMouse = true },
			children = { Pic("Flow", { 0, 0, 0, 1, 0, 0, 0, 0 }, skin.flow) } } }
		for _, c in ipairs(children or {}) do kids[#kids + 1] = c end
		children = kids
	end
	return { class = "ProgressBar", name = name, anchor = anchor, attrs = attrs, children = children }
end

-- Set a G.Bar to `frac` (0..1, with SetMax(1)), and its flowing energy with it.
function G.SetProgress(wnd, frac)
	wnd:SetProgress(frac)
	local box = wnd:FindChild("FlowBox")
	if box then box:FindChild("Flow"):SetAnchorPoints(0, 0, frac, 1) end
end

-- A fill the caller sizes with G.SetFill and colours with SetBGColor: the skin's bar texture, with the holo gloss a
-- lit edge on its end, with a painted look energy flowing in it and a spark on its end (the small one for bars under
-- 24 px). `h`: the bar's height, when known.
function G.FillBar(name, anchor, color, skin, h)
	local kids = {}
	if skin.edge then kids[#kids + 1] = Pic("Edge", { 1, 0, 1, 1, -3, 0, 3, 0 }, skin.edge, nil, { NoClip = true }) end
	if skin.flow then kids[#kids + 1] = Pic("Flow", G.Fill(0), skin.flow) end
	if skin.spark then
		local r = (h and h < 24) and 8 or 16
		kids[#kids + 1] = Pic("Spark", { 1, 0.5, 1, 0.5, -r, -r, r, r }, r == 8 and skin.sparkSm or skin.spark, nil, { NoClip = true })
	end
	return G.Flat(name, anchor, color, #kids > 0 and kids or nil, { Sprite = skin.bar })
end

-- Fill a G.FillBar to `frac` (0..1); its spark hides when the bar is empty or full.
function G.SetFill(wnd, frac)
	wnd:SetAnchorPoints(0, 0, frac, 1)
	local spark = wnd:FindChild("Spark")
	if spark then spark:Show(frac > 0.01 and frac < 0.99, true) end
end

-- A bar the caller fills with G.SetFill on its "Bar" child and colours with SetBGColor, as the unit frames do: the
-- skin's texture on the track and the fill (G.FillBar). `kids` (text, icons) go on the track, over the fill.
function G.Track(name, anchor, color, theme, kids)
	local skin = theme and theme.skin or E:Skin()
	local fill = G.FillBar("Bar", { 0, 0, 0, 1, 0, 0, 0, 0 }, color, skin, Height(anchor))
	local children = { fill }
	for _, k in ipairs(kids or {}) do children[#children + 1] = k end
	if skin.empty == "" then return G.Flat(name, anchor, E.Media.bars.empty, children) end
	return G.Flat(name, anchor, "ffffffff", children, { Sprite = skin.empty })
end

-- Colour a frame's edge (a target or aggro highlight): the skin's line on a G.Window, a painted frame's tint (the
-- theme's edge colour clears it), the flat edge otherwise.
function G.SetEdge(wnd, color)
	local line = wnd:FindChild("SkinLine")
	if line then line:SetBGColor(color) return end
	local frame = wnd:FindChild("SkinFrame")
	if frame then frame:SetBGColor(color == E:Theme().edge and "ffffffff" or color) return end
	wnd:SetBGColor(color)
end
