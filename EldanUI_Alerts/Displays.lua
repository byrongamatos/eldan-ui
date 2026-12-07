-- Eldan UI alerts: the display kinds (icon, bar, text, texture, 3D model, group) built from Lua specs, and how a
-- state shows on each. A display can also hang over a unit's head in the world (a WorldFixedWindow, like the
-- nameplates) instead of sitting where move mode puts it.

EldanUI_Alerts = EldanUI_Alerts or { inits = {}, strings = {} }
local AL = EldanUI_Alerts
local E, G, L

table.insert(AL.strings, {
	KindIcon = "Icon", KindBar = "Bar", KindText = "Text", KindTexture = "Texture", KindModel = "3D model", KindGroup = "Group",
	ColWhite = "White", ColRed = "Red", ColOrange = "Orange", ColYellow = "Yellow", ColGreen = "Green", ColCyan = "Cyan",
	ColBlue = "Blue", ColPurple = "Purple", ColGrey = "Grey", ColBlack = "Black", ColClear = "See-through",
	AlFontSmall = "Small", AlFontMedium = "Medium", AlFontLarge = "Large", AlFontHuge = "Huge", AlFontGiant = "Giant",
})

table.insert(AL.inits, function() E, G, L = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.L end)

AL.kindOrder = { "icon", "bar", "text", "texture", "model", "group" }
AL.kindLabel = { icon = "KindIcon", bar = "KindBar", text = "KindText", texture = "KindTexture", model = "KindModel", group = "KindGroup" }

AL.colors = {
	{ "ffffffff", "ColWhite" }, { "ffe04040", "ColRed" }, { "fff2a133", "ColOrange" }, { "fff2d24a", "ColYellow" },
	{ "ff4ac24a", "ColGreen" }, { "ff31fcf6", "ColCyan" }, { "ff3f8ff5", "ColBlue" }, { "ffb04df0", "ColPurple" },
	{ "ff8a8a8a", "ColGrey" }, { "ff000000", "ColBlack" }, { "00000000", "ColClear" },
}
AL.fonts = {
	{ "CRB_Pixel_O", "AlFontSmall" }, { "CRB_InterfaceMedium_BO", "AlFontMedium" }, { "CRB_InterfaceLarge_BO", "AlFontLarge" },
	{ "CRB_FloaterHuge_O", "AlFontHuge" }, { "CRB_FloaterGigantic_O", "AlFontGiant" },
}

-- Display defaults per kind; the editor shows the fields in AL.displayFields.
AL.displayDefaults = {
	icon = { w = 48, h = 48, color = "ff3a3a3a", text1 = "", text2 = "%t", font = "CRB_InterfaceMedium_BO", textColor = "ffffffff", sprite = "", shade = true },
	bar = { w = 220, h = 22, color = "ff3f8ff5", text1 = "%n", text2 = "%t", font = "CRB_Pixel_O", textColor = "ffffffff", showIcon = true, inverse = false },
	text = { w = 300, h = 40, color = "fff2d24a", text1 = "%n %t", font = "CRB_InterfaceLarge_BO" },
	texture = { w = 96, h = 96, color = "ffffffff", sprite = "EldanIcon_rotright", rotation = 0 },
	model = { w = 160, h = 200, unit = "player" },
	group = { w = 48, h = 48, grow = "right", spacing = 4, sort = "none" },
}
for _, d in pairs(AL.displayDefaults) do d.world = "" d.worldY = 40 d.code = "" end

-- "%n %t": name, whose (%u), time left, stacks, value, max, percent and the custom text (%c).
local function Time(n)
	if not n or n <= 0 then return "" end
	if n >= 3600 then return math.floor(n / 3600 + 0.5) .. "h" end
	if n >= 60 then return math.floor(n / 60 + 0.5) .. "m" end
	if n < 3 then return string.format("%.1f", n) end
	return tostring(math.ceil(n))
end
AL.Time = Time

local function Short(n)
	if not n then return "" end
	if n >= 1e6 then return string.format("%.1fm", n / 1e6) end
	if n >= 1e4 then return string.format("%.1fk", n / 1e3) end
	return tostring(math.floor(n + 0.5))
end

function AL.Format(fmt, s, now, strCustom)
	if not fmt or fmt == "" then return "" end
	return (fmt:gsub("%%(.)", function(c)
		if c == "n" then return s.name or "" end
		if c == "u" then return s.unit or "" end
		if c == "t" then return s.expires and Time(s.expires - now) or "" end
		if c == "s" then return (s.stacks and s.stacks > 1) and tostring(s.stacks) or "" end
		if c == "v" then return Short(s.value) end
		if c == "m" then return Short(s.max) end
		if c == "p" then return (s.max and s.max > 0) and (math.floor(s.value * 100 / s.max + 0.5) .. "%") or "" end
		if c == "c" then return strCustom or "" end
		if c == "%" then return "%" end
	end))
end

-- How full a bar or a cooldown shade is: the time left, else the value.
function AL.Fraction(s, now)
	if s.expires and (s.duration or 0) > 0 then return math.max(0, math.min(1, (s.expires - now) / s.duration)) end
	if s.max and s.max > 0 then return math.max(0, math.min(1, (s.value or 0) / s.max)) end
	return 1
end

local function Kids(d, theme, kind)
	local w, h = d.w, d.h
	if kind == "icon" then
		local big = G.Text("Text2", G.Fill(0), "", { center = true, font = d.font, color = d.textColor })
		local below = G.Text("Text1", { 0, 1, 1, 1, -40, 2, 40, 20 }, "", { center = true, font = E.Media.fontBold, color = d.textColor })
		below.attrs.NoClip = true
		return { G.Flat("Edge", G.Fill(0), d.color, {
			-- The shade is the icon's child: a sibling drawn after an icon picture still shows under it.
			{ name = "Icon", anchor = G.Fill(1), attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" },
				children = { G.Flat("Shade", G.Fill(0), "b0000000") } },
			big,
			G.Text("Stacks", { 0, 1, 1, 1, 0, -16, -3, 0 }, "", { right = true, font = E.Media.fontBold, color = d.textColor }),
		}), below }
	elseif kind == "bar" then
		local x = d.showIcon and h or 0
		return { G.Flat("Edge", G.Fill(0), theme.edge, {
			G.Flat("Back", G.Fill(1), "c0101010"),
			{ name = "Icon", anchor = { 0, 0, 0, 1, 1, 1, x, -1 }, attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" } },
			G.Bar("Bar", { 0, 0, 1, 1, x + 1, 1, -1, -1 }, d.color, {
				G.Text("Text1", { 0, 0, 1, 1, 4, 0, -50, 0 }, "", { font = d.font, color = d.textColor }),
				G.Text("Text2", { 1, 0, 1, 1, -50, 0, -4, 0 }, "", { right = true, font = d.font, color = d.textColor }),
			}),
		}) }
	elseif kind == "text" then
		-- Wraps at the width (an NPC line is long); NoClip lets the extra lines show above and below.
		local t = G.Text("Text1", G.Fill(0), "", { center = true, wrap = true, font = d.font, color = d.color })
		t.attrs.NoClip = true
		return { t }
	elseif kind == "texture" then
		return { { name = "Tex", anchor = G.Fill(0), attrs = { Sprite = d.sprite, Picture = true, BGColor = d.color, IgnoreMouse = true } } }
	elseif kind == "model" then
		return { { class = "CostumeWindow", name = "Model", anchor = G.Fill(0), attrs = { IgnoreMouse = true, Animated = true } } }
	end
	return {}
end

-- Build the window for an alert. view.wnd is what move mode, groups and the animations move.
function AL:BuildView(a, theme)
	local d = a.display
	local w, h = d.w, d.h
	local spec = { name = "EldanAlert_" .. a.id, anchor = G.Box(0, 0, w, h), attrs = { IgnoreMouse = true, NoClip = true, Visible = false },
		children = Kids(d, theme, a.kind) }
	local parent
	if d.world ~= "" and a.kind ~= "group" then
		spec.class = "WorldFixedWindow"
		spec.anchor = { 0, 0.5, 0, 0.5, -w / 2, -h - d.worldY, w / 2, -d.worldY }
		spec.attrs.LAnchorPoint, spec.attrs.RAnchorPoint = "SELF", "SELF"
		parent = "InWorldHudStratum"
	end
	local v = { id = a.id, kind = a.kind, world = parent ~= nil, w = w, h = h }
	v.wnd = G.Create(spec, parent)
	for _, part in ipairs({ "Edge", "Icon", "Shade", "Text1", "Text2", "Stacks", "Bar", "Tex", "Model" }) do
		v[part] = G.Find(v.wnd, part)
	end
	if v.Bar then v.Bar:SetMax(1) end
	if a.kind == "group" then v.wnd:Show(true) end
	return v
end

local function SetText(v, part, str)
	local wnd = v[part]
	if wnd and v["s" .. part] ~= str then v["s" .. part] = str wnd:SetText(str) end
end

-- Show a state. look: the conditions' result (color, hide).
function AL:Paint(v, a, s, now, look, strCustom)
	local d = a.display
	local color = look.color or d.color
	if v.kind == "icon" then
		local icon = d.sprite ~= "" and d.sprite or s.icon or ""
		if v.sIcon ~= icon then v.sIcon = icon v.Icon:SetSprite(icon) end
		v.Edge:SetBGColor(color)
		-- A cooldown shade shrinks as it comes back; a buff's grows as it runs out.
		local f = s.cooling and AL.Fraction(s, now) or (s.expires and d.shade) and 1 - AL.Fraction(s, now) or 0
		v.Shade:SetAnchorPoints(0, 0, 1, f)
		SetText(v, "Text1", AL.Format(d.text1, s, now, strCustom))
		SetText(v, "Text2", AL.Format(d.text2, s, now, strCustom))
		SetText(v, "Stacks", (s.stacks and s.stacks > 1) and tostring(s.stacks) or "")
	elseif v.kind == "bar" then
		local icon = s.icon or ""
		if v.sIcon ~= icon then v.sIcon = icon v.Icon:SetSprite(icon) end
		local f = AL.Fraction(s, now)
		G.SetProgress(v.Bar, d.inverse and 1 - f or f)
		v.Bar:SetBarColor(color)
		SetText(v, "Text1", AL.Format(d.text1, s, now, strCustom))
		SetText(v, "Text2", AL.Format(d.text2, s, now, strCustom))
	elseif v.kind == "text" then
		v.Text1:SetTextColor(color)
		SetText(v, "Text1", AL.Format(d.text1, s, now, strCustom))
	elseif v.kind == "texture" then
		v.Tex:SetBGColor(color)
	elseif v.kind == "model" then
		local u = AL.Unit(d.unit)
		local id = u and u:GetId()
		if v.unitId ~= id then v.unitId = id if u then v.Model:SetCostume(u) end end
	end
	-- Over a unit's head: follow the unit the setting names.
	if v.world then
		local u = AL.Unit(d.world)
		local id = u and u:GetId()
		if v.worldId ~= id then v.worldId = id if u then v.wnd:SetUnit(u, 1) end end
		if not u then return false end
	end
	return true
end
