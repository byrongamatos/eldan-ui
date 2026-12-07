-- The skin (EldanUI/Skin.lua) against a stub client: the picks resolve, every sprite a window, button or bar can ask
-- for is defined in Holo.xml or Looks.xml with its file in media, and the window, button and bar specs are built right.
-- Run from tests/run.lua.
local Win = {}
local function Build(node)
	local w = setmetatable({ name = node.Name, kids = {}, node = node }, Win)
	for _, c in ipairs(node) do if c.__XmlNode == "Control" then local k = Build(c) k.parent = w table.insert(w.kids, k) end end
	return w
end
Win.__index = {
	GetName = function(self) return self.name end,
	GetChildren = function(self) return self.kids end,
	FindChild = function(self, n) for _, c in ipairs(self.kids) do if c.name == n then return c end end end,
	SetSprite = function(self, s) self.node.Sprite = s end,
	SetBGColor = function(self, c) self.node.BGColor = c end,
	SetAnchorPoints = function(self, ...) self.points = { ... } end,
	SetProgress = function(self, f) self.progress = f end,
	Show = function(self, b) self.shown = b end,
}
XmlDoc = { CreateFromTable = function(t) return t end }
Apollo = { RegisterAddon = function() end, LoadForm = function(xml) return Build(xml[1]) end }
local classId
GameLib = { CodeEnumInputMouse = { Left = 0 }, CodeEnumClass = { Medic = 4, Warrior = 1 },
	GetPlayerUnit = function() return classId and { GetClassId = function() return classId end } end }
EldanUI_Shared = nil
dofile("EldanUI/Util.lua") dofile("EldanUI/Locale.lua") dofile("EldanUI/Media.lua") dofile("EldanUI/Gui.lua") dofile("EldanUI/Looks.lua") dofile("EldanUI/Skin.lua")
local E, G, L = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.L
E.db = { profile = { general = { theme = "holo", skin = EldanUI_Shared.Util.Copy(E.SkinDefaults) } } }
local pick = E.db.profile.general.skin

-- Holo.xml and Looks.xml: sprite names, and every texture they name exists.
local defined, n, frames = {}, 0, {}
for _, xml in ipairs({ "EldanUI/Holo.xml", "EldanUI/Looks.xml" }) do
	for line in io.lines(xml) do
		local name, dir, file = line:match('Sprite Name="([^"]+)".-Texture="EldanUI\\media\\([^\\]+)\\([^"]+)"')
		if name then
			defined[name] = true
			n = n + 1
			local _, k = line:gsub("<Frame ", "")
			frames[name] = k
			assert(io.open("EldanUI/media/" .. dir .. "/" .. file), "texture file exists: " .. dir .. "/" .. file)
		end
	end
end
assert(n > 120, "Holo.xml and Looks.xml define the sprites")
assert(frames.EldanLook_crystal_flow == 8 and frames.EldanLook_crystal_flow_still == 1 and frames.EldanLook_neon_shimmer == 16, "animated sprites and their still twins")

-- Every sprite in a spec (recursively) is one we define, or the client's white fill.
local function CheckSprites(spec, where)
	for _, k in ipairs({ "Sprite", "ProgressFull", "ProgressEmpty", "ProgressEdgeGlow" }) do
		local s = spec.attrs and spec.attrs[k]
		if s and s ~= "" and s ~= E.Media.flat then assert(defined[s], where .. ": undefined sprite " .. s) end
	end
	for _, c in ipairs(spec.children or {}) do CheckSprites(c, where) end
end
local function Names(spec) local t = {} for _, c in ipairs(spec.children) do t[#t + 1] = c.name end return table.concat(t, ",") end

-- Defaults: Full holo, glossy bars with the lit edge, hex grid, holo cyan.
local s = E:Skin()
assert(s.border == E.SkinBorders.full and s.bar == "EldanHolo_BarGloss" and s.edge == "EldanHolo_BarEdge", "default skin")
assert(s.panel == "EldanHolo_GridHex" and s.accent == "ff31fcf6" and s.empty == "EldanHolo_BarEmpty", "default panel and accent")

-- Every pick builds a window (big and small, with a header), a button and a bar using only defined sprites.
local bars, panels = { look = true }, { look = true }
for k in pairs(E.SkinBars) do bars[k] = true end
for k in pairs(E.SkinPanels) do panels[k] = true end
for _, anim in ipairs({ true, false }) do pick.anim = anim
for border in pairs(E.SkinBorders) do for bar in pairs(bars) do for panel in pairs(panels) do
	pick.border, pick.bar, pick.panel = border, bar, panel
	local theme = E:SkinTheme()
	local where = border .. "/" .. bar .. "/" .. panel
	CheckSprites(G.Window("W", G.Fill(0), theme, {}, nil, { header = 30 }), where)
	CheckSprites(G.Window("W", G.Fill(0), theme, {}, nil, { small = true }), where)
	CheckSprites(G.Button("B", G.Fill(0), "x", theme, function() end), where)
	CheckSprites(G.Bar("Bar", G.Fill(0), "ffffffff", nil, theme), where)
	CheckSprites(G.Window("W", G.Box(0, 0, 100, 14), theme, {}), where)
	CheckSprites(G.Track("T", G.Box(0, 0, 100, 30), "ffffffff", theme), where)
end end end end
pick.anim = true

-- Full holo window: fill under everything, the content last (on top), the glow outside, brackets, NoClip.
pick.border, pick.bar, pick.panel = "full", "gloss", "hex"
local theme = E:SkinTheme()
assert(theme.bg == E.Themes.holo.bg and theme.skin.border.key == "Full", "the skinned theme keeps the theme's colours")
local w = G.Window("W", G.Fill(0), theme, { { name = "Mine" } }, { Moveable = true }, { header = 30 })
assert(Names(w) == "SkinFill,SkinTexture,SkinTitle,SkinLine,SkinBracketTL,SkinBracketTR,SkinBracketBL,SkinBracketBR,Fill",
	"window layers in draw order: " .. Names(w))
assert(w.attrs.NoClip and w.attrs.Moveable and not w.attrs.IgnoreMouse, "window attrs")
assert(w.children[1].anchor[5] == -8 and w.children[1].attrs.BGColor == theme.bg, "fill reaches the glow ring, tinted bg")
assert(w.children[4].name == "SkinLine" and w.children[4].attrs.BGColor == theme.skin.accent, "line tinted with the accent")
assert(Names(w.children[2]) == "SkinPanel,SkinOverlay,SkinOverlay", "hex grid, scanlines and sheen")
-- The title strip: a level down in its own holder, after the grid's and before the content; its line nested in it.
assert(Names(w.children[3]) == "SkinHeader" and Names(w.children[3].children[1]) == "SkinHeaderLine", "title strip holder")
assert(w.children[#w.children].children[1].name == "Mine", "children go in Fill")
local small = G.Window("S", G.Fill(0), theme, {}, nil, { small = true })
assert(Names(small) == "SkinFill,SkinTexture,SkinLine,Fill" and small.children[1].attrs.Sprite == "EldanHolo_FullSmallFill", "small window")
pick.border = "tactical"
assert(Names(G.Window("T", G.Fill(0), E:SkinTheme(), {})):find("SkinTicks,SkinTicksBottom,Fill", 1, true), "tactical edge ticks")
-- Flat: exactly today's panel.
pick.border = "flat"
assert(Names(G.Window("F", G.Fill(0), E:SkinTheme(), {})) == "Fill" and G.Window("F", G.Fill(0), E:SkinTheme(), {}).attrs.BGColor == theme.edge, "flat is G.Panel")
assert(G.Button("B", G.Fill(0), "x", E:SkinTheme(), function() end).attrs.Sprite == E.Media.flat, "flat button")

-- Skinned button: label in Fill, the edge glows under the mouse and dims after.
pick.border = "full"
local spec = G.Button("B", G.Fill(0), "Go", E:SkinTheme(), function() end)
assert(spec.children[1].name == "Fill" and spec.children[1].children[1].name == "Label", "button label in Fill")
local wnd = G.Create(spec, nil)
spec.on.MouseEnter(wnd, wnd)
assert(wnd:FindChild("SkinLine").node.Sprite == "EldanHolo_CleanButtonHover" and wnd:FindChild("SkinLine").node.BGColor == "ff31fcf6", "hover glows")
spec.on.MouseExit(wnd, wnd)
assert(wnd:FindChild("SkinLine").node.Sprite == "EldanHolo_CleanButtonLine" and wnd:FindChild("SkinLine").node.BGColor == "9631fcf6", "exit dims")
assert(E:Theme().title == E:Theme().accent, "holo titles in the accent")
-- E:Theme() carries the skin; a theme table of a module's own (rows, pickers) keeps the flat button.
assert(E:Theme().skin and G.Button("B", G.Fill(0), "x", E:Theme(), function() end).attrs.Sprite == "EldanHolo_CleanButtonFill", "E:Theme() is skinned")
assert(G.Button("B", G.Fill(0), "x", { edge = "ff000000", bg = "ff000000", text = "ffffffff", accent = "ffffffff" }, function() end).attrs.Sprite == E.Media.flat, "own theme tables stay flat")

-- G.Track: the skin's texture on track and fill, the lit edge on the fill; flat is the old track exactly.
local track = G.Track("T", G.Fill(0), "ffcc3a3a", E:Theme(), { { name = "Txt" } })
assert(track.attrs.Sprite == "EldanHolo_BarEmpty" and track.children[1].name == "Bar" and track.children[1].attrs.Sprite == "EldanHolo_BarGloss", "holo track")
assert(track.children[1].children[1].attrs.Sprite == "EldanHolo_BarEdge" and track.children[2].name == "Txt", "lit edge on the fill; kids over it")
pick.bar = "flat"
track = G.Track("T", G.Fill(0), "ffcc3a3a", E:Theme())
assert(track.attrs.Sprite == E.Media.flat and track.attrs.BGColor == E.Media.bars.empty and track.children[1].attrs.Sprite == E.Media.flat
	and track.children[1].attrs.BGColor == "ffcc3a3a" and not track.children[1].children, "flat track is the old one")
pick.bar = "gloss"
-- G.SetEdge: the skin's line when there is one, the window itself otherwise.
local holoWnd = G.Create(G.Window("W", G.Fill(0), E:Theme(), {}), nil)
G.SetEdge(holoWnd, "ffff0000")
assert(holoWnd:FindChild("SkinLine").node.BGColor == "ffff0000", "SetEdge colours the line")
pick.border = "flat"
local flatWnd = G.Create(G.Window("W", G.Fill(0), E:Theme(), {}), nil)
G.SetEdge(flatWnd, "ffff0000")
assert(flatWnd.node.BGColor == "ffff0000", "SetEdge on a flat window")
pick.border = "full"

-- Bars: only the glossy texture asks the client for the lit edge; flat is today's bar.
pick.bar = "segmented"
local bar = G.Bar("Bar", G.Fill(0), "ffcc3a3a")
assert(bar.class == "ProgressBar" and bar.attrs.ProgressFull == "EldanHolo_BarSegmented" and bar.attrs.EdgeGlow == false and bar.attrs.BarColor == "ffcc3a3a", "segmented bar")
assert(bar.attrs.ProgressEmpty == "" and bar.attrs.Sprite == "EldanHolo_BarEmpty", "the empty track sits under the fill, not over it")
pick.bar = "flat"
bar = G.Bar("Bar", G.Fill(0), "ffcc3a3a")
assert(bar.attrs.ProgressFull == E.Media.flat and bar.attrs.ProgressEmpty == "" and bar.attrs.EdgeGlow == false, "flat bar")
pick.bar = "gloss"
assert(G.Bar("Bar", G.Fill(0), "ffffffff").attrs.EdgeGlow == true, "glossy bar has the lit edge")

-- Accent: class colour once the player unit exists; cyan before; unknown picks fall back to the defaults.
pick.accent = "class"
assert(E:Skin().accent == "ff31fcf6", "class accent before the player unit: cyan")
classId = 4
assert(E:Skin().accent == E.ClassColorsByName.Medic, "class accent: the Medic's colour")
pick.accent, pick.border, pick.bar, pick.panel = "nope", "nope", "nope", "nope"
s = E:Skin()
assert(s.accent == "ff31fcf6" and s.border == E.SkinBorders.full and s.bar == "EldanHolo_BarGloss" and s.panel == "EldanHolo_GridHex", "unknown picks fall back")

-- The settings: every value has a label of its own.
E.optionGroups = {}
function E:RegisterOptions(id, label, order, options) self.optionGroups[id] = { options = options } end
E.On = function() end
dofile("EldanUI/Options.lua")
for key, values in pairs(E.skinValues) do
	for _, v in ipairs(values) do assert(v[2] and not v[2]:match("^%u%l+%u"), "label for " .. key .. " " .. v[1] .. ": " .. tostring(v[2])) end
end
local found = 0
for _, opt in ipairs(E.optionGroups.general.options) do if opt.path and opt.path:match("^general%.skin%.") then found = found + 1 end end
assert(found == 5, "five skin settings in General (with Animations)")

-- Painted looks (Looks.lua): the layers, the frame size by height, the bar's flow and spark, the button's states.
pick.border, pick.bar, pick.panel, pick.accent, classId = "crystal", "look", "look", "cyan", nil
local look = E.SkinLooks.crystal
theme = E:Theme()
assert(theme.skin.look == look and theme.title == look.title and theme.accent == look.accent and theme.skin.accent == look.accent, "a painted look's colours")
local pw = G.Window("P", G.Fill(0), theme, { { name = "Mine" } }, { Moveable = true }, { header = 30 })
assert(Names(pw) == "SkinPulse,SkinHeader,SkinBreath,SkinFrame,SkinShimmer,SkinOrnamentTop,SkinOrnamentBottom,Fill",
	"painted window layers: " .. Names(pw))
local frameSpec = pw.children[4]
assert(frameSpec.attrs.Sprite == "EldanLook_crystal_frame" and frameSpec.anchor[5] == -look.frame.ox and frameSpec.anchor[8] == look.frame.oy, "large frame, outset")
assert(pw.attrs.Sprite == "EldanLook_crystal_panel" and pw.attrs.BGColor == "ffffffff", "the look's panel, untinted, is the window's own sprite")
assert(pw.children[1].attrs.Sprite == "EldanLook_crystal_pulse" and frameSpec.attrs.NoClip, "animated pulse; the frame NoClip")
local function FrameOf(spec) for _, c in ipairs(spec.children) do if c.name == "SkinFrame" then return c.attrs.Sprite end end end
assert(FrameOf(G.Window("P", G.Box(0, 0, 200, 40), theme, {})) == "EldanLook_crystal_frame_sm", "too short for the large frame: small")
assert(FrameOf(G.Window("P", G.Box(0, 0, 200, 20), theme, {})) == "EldanLook_crystal_frame_xs", "too short for the small: extra small")
assert(FrameOf(G.Window("P", G.Fill(0), theme, {}, nil, { small = true })) == "EldanLook_crystal_frame_sm", "small asked for")
assert(not Names(G.Window("P", G.Box(0, 0, 200, 20), theme, {})):find("SkinPulse"), "no pulse on the extra small frame")
pick.anim = false
assert(G.Window("P", G.Fill(0), E:Theme(), {}).children[1].attrs.Sprite == "EldanLook_crystal_pulse_still", "Animations off: still twins")
pick.anim = true
-- The bar: flow in the fill, a spark on its end that hides when empty or full.
local pt = G.Track("T", G.Box(0, 0, 100, 30), "ffcc3a3a", E:Theme())
local fill = pt.children[1]
assert(fill.attrs.Sprite == "EldanLook_crystal_bar" and pt.attrs.Sprite == "EldanLook_crystal_empty", "the look's bar and track")
assert(Names(fill) == "Flow,Spark" and fill.children[1].attrs.Sprite == "EldanLook_crystal_flow" and fill.children[2].attrs.Sprite == "EldanLook_crystal_spark", "flow and spark")
assert(G.Track("T", G.Box(0, 0, 100, 16), "ffcc3a3a", E:Theme()).children[1].children[2].attrs.Sprite == "EldanLook_crystal_spark_sm", "small spark on a thin bar")
local fw = G.Create(G.Track("T", G.Box(0, 0, 100, 30), "ffcc3a3a", E:Theme()), nil):FindChild("Bar")
G.SetFill(fw, 0.5) assert(fw:FindChild("Spark").shown == true and fw.points[3] == 0.5, "spark shown mid-bar")
G.SetFill(fw, 1) assert(fw:FindChild("Spark").shown == false, "spark hidden when full")
G.SetFill(fw, 0) assert(fw:FindChild("Spark").shown == false, "spark hidden when empty")
assert(G.Bar("Bar", G.Fill(0), "ffffffff").attrs.ProgressEdgeGlow == "EldanLook_crystal_spark_sm", "a ProgressBar's spark is its edge glow")
-- A ProgressBar's flow: the first child, a full-size FlowBox holding Flow, which G.SetProgress sizes to the fill.
local pbar = G.Bar("Bar", G.Fill(0), "ffffffff", { { name = "Txt" } })
assert(Names(pbar) == "FlowBox,Txt" and pbar.children[1].children[1].attrs.Sprite == "EldanLook_crystal_flow", "the bar's flow, under its texts")
local pbw = G.Create(pbar, nil)
G.SetProgress(pbw, 0.4) assert(pbw.progress == 0.4 and pbw:FindChild("FlowBox"):FindChild("Flow").points[3] == 0.4, "the flow follows the value")
pick.border, pick.bar = "full", "gloss"
assert(Names(G.Bar("Bar", G.Fill(0), "ffffffff", { { name = "Txt" } })) == "Txt", "no flow without a painted bar")
local hbw2 = G.Create(G.Bar("Bar", G.Fill(0), "ffffffff"), nil)
G.SetProgress(hbw2, 0.7) assert(hbw2.progress == 0.7, "SetProgress without a flow")
pick.border, pick.bar = "crystal", "look"
-- Mixing: holo glossy bars under a painted look.
pick.bar = "gloss"
assert(E:Skin().bar == "EldanHolo_BarGloss" and E:Skin().edge and not E:Skin().spark, "holo bars under a painted look")
pick.bar = "look"
-- Buttons: the look's sprite per state; a click ends back on hover.
local pb = G.Button("B", G.Fill(0), "Go", E:Theme(), function() end)
local pbw = G.Create(pb, nil)
assert(pb.attrs.Sprite == "EldanLook_crystal_button_normal", "painted button")
pb.on.MouseEnter(pbw, pbw) assert(pbw.node.Sprite == "EldanLook_crystal_button_hover", "hover")
pb.on.MouseButtonDown(pbw, pbw, 0) assert(pbw.node.Sprite == "EldanLook_crystal_button_pressed", "pressed")
pb.on.MouseButtonUp(pbw, pbw, 0) assert(pbw.node.Sprite == "EldanLook_crystal_button_hover", "released: hover again")
-- SetEdge tints a painted frame; the theme's edge colour clears it.
local pwnd = G.Create(G.Window("W", G.Fill(0), E:Theme(), {}), nil)
G.SetEdge(pwnd, "ffff0000") assert(pwnd:FindChild("SkinFrame").node.BGColor == "ffff0000", "painted SetEdge")
G.SetEdge(pwnd, E:Theme().edge) assert(pwnd:FindChild("SkinFrame").node.BGColor == "ffffffff", "edge colour clears it")
-- Holo buttons sink when pressed.
pick.border = "full"
local hb = G.Button("B", G.Fill(0), "Go", E:Theme(), function() end)
local hbw = G.Create(hb, nil)
hb.on.MouseButtonDown(hbw, hbw, 0) assert(hbw.node.BGColor == E:Theme().bg, "holo pressed")
hb.on.MouseButtonUp(hbw, hbw, 0) assert(hbw.node.BGColor == E:Theme().bgLight, "holo released")

-- Health on a skinned bar: the theme's lighter healthSkin; the Flat style keeps the flat health colour.
E.db.profile.general.theme = "dark"
assert(E:Theme().health == E.Themes.dark.healthSkin, "skinned: the lighter health")
pick.border = "flat"
assert(E:Theme().health == E.Themes.dark.health, "flat: the flat health")
E.db.profile.general.theme = "classcolor"
assert(E:Theme().health == "class", "class health stays")
E.db.profile.general.theme = "holo"
-- E:Skin(over) / E:Theme(over): another style without touching the saved picks (the wizard's tiles).
assert(E:Theme({ border = "neon", bar = "look", panel = "look", accent = "cyan", anim = true }).skin.look == E.SkinLooks.neon and pick.border == "flat", "a preview theme")

-- The wizard's window style step: a tile per style, each in its style; a click picks it.
GameLib.CodeEnumInputMouse.Left = 0
dofile("EldanUI/Wizard.lua")
local step
for i, st in ipairs(E.wizardSteps) do if st.id == "style" then step, E.wizardStep = st, i end end
assert(step and E.wizardSteps[E.wizardStep - 1].id == "look", "the style step follows the look step")
pick.border = "full"
local specs = step.build(E:Theme())
local tiles, picked = {}, 0
for _, sp in ipairs(specs) do
	if sp.name:match("^Style") then tiles[#tiles + 1] = sp end
	if sp.name == "Picked" then picked = picked + 1 end
end
assert(#tiles == #E.skinValues.border and picked == 1, "a tile per style, one picked")
for _, t in ipairs(tiles) do CheckSprites(t, t.name) end
assert(tiles[4].attrs.Sprite == "EldanLook_crystal_panel" and tiles[1].children[1].attrs.Sprite == "EldanHolo_FullSmallFill", "tiles in their own styles")
local fired
local fire = E.Fire
E.Fire = function(self, n, ...) if n == "ThemeChanged" then fired = true end return fire(self, n, ...) end
local tw = G.Create(tiles[5], nil)
tiles[5].on.MouseButtonUp(tw, tw, 0)
assert(pick.border == "neon" and fired and E.wndWizard, "a click picks the style and rebuilds the wizard")
E.Fire, pick.border = fire, "full"
print("skin tests passed")
