-- Eldan UI: windows built from Lua tables (XmlDoc.CreateFromTable) and the flat widgets made from them.
--
-- A spec is a table: class ("Window" by default), name, anchor ({lp, tp, rp, bp, lo, to, ro, bo}: the
-- client's anchor points 0..1 and pixel offsets), attrs (any XML attributes), on ({EventName = function(wnd,
-- wndControl, ...)}), and children (more specs). G.Create(spec, parent) loads it and returns the window.

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local G = {}
E.Gui = G

local nNextHandler = 0

local function ToNode(spec, tHandler, bForm)
	local a = spec.anchor or { 0, 0, 1, 1, 0, 0, 0, 0 }
	local n = {
		__XmlNode = bForm and "Form" or "Control",
		Class = spec.class or "Window", Name = spec.name or "Window",
		LAnchorPoint = a[1], TAnchorPoint = a[2], RAnchorPoint = a[3], BAnchorPoint = a[4],
		LAnchorOffset = a[5], TAnchorOffset = a[6], RAnchorOffset = a[7], BAnchorOffset = a[8],
		RelativeToClient = "1", Font = "Default", Template = "Default", TooltipType = "OnCursor",
		BGColor = "ffffffff", TextColor = "ffffffff", Border = "0",
	}
	for k, v in pairs(spec.attrs or {}) do
		if type(v) == "boolean" then v = v and "1" or "0" end
		n[k] = v
	end
	-- Each Lua function becomes a uniquely named method on the form's handler table.
	for strEvent, fn in pairs(spec.on or {}) do
		nNextHandler = nNextHandler + 1
		local strFunction = "EldanHandler" .. nNextHandler
		-- What the function returns goes back to the client (drag-drop queries need an answer).
		tHandler[strFunction] = function(_, ...)
			local r = { pcall(fn, ...) }
			if not r[1] then E:Print("Eldan UI error (" .. strEvent .. " on " .. tostring(spec.name) .. "): " .. tostring(r[2])) return end
			return unpack(r, 2)
		end
		n[#n + 1] = { __XmlNode = "Event", Name = strEvent, Function = strFunction }
	end
	for _, child in ipairs(spec.children or {}) do
		n[#n + 1] = ToNode(child, tHandler, false)
	end
	return n
end

-- tHandler: optional; a BagWindow calls its sort comparer only when its form's handler is an addon.
function G.Create(spec, wndParent, tHandler)
	tHandler = tHandler or {}
	local xml = XmlDoc.CreateFromTable({ __XmlNode = "Forms", ToNode(spec, tHandler, true) })
	return Apollo.LoadForm(xml, spec.name or "Window", wndParent, tHandler)
end

-- The first window named `name` anywhere below `wnd` (Window:FindChild only looks one level down).
function G.Find(wnd, name)
	if not wnd then return nil end
	for _, child in ipairs(wnd:GetChildren() or {}) do
		-- FindChild returns the control with its class methods (EditBox, ProgressBar...); GetChildren may not.
		if child:GetName() == name then return wnd:FindChild(name) or child end
		local found = G.Find(child, name)
		if found then return found end
	end
	return nil
end

-- Anchors: fill the parent with an inset, or a fixed box at the top left.
function G.Fill(inset)
	inset = inset or 0
	return { 0, 0, 1, 1, inset, inset, -inset, -inset }
end

function G.Box(x, y, w, h)
	return { 0, 0, 0, 0, x, y, x + w, y + h }
end

-- A flat surface: the white sprite tinted with `color`.
function G.Flat(name, anchor, color, children, extra)
	local attrs = { Sprite = E.Media.flat, Picture = true, BGColor = color, IgnoreMouse = true }
	for k, v in pairs(extra or {}) do attrs[k] = v end
	return { name = name, anchor = anchor, attrs = attrs, children = children }
end

-- A bordered panel: a 1-pixel `edge` frame around a `bg` fill. Children go inside the fill.
function G.Panel(name, anchor, theme, children, extra)
	local outer = G.Flat(name, anchor, theme.edge, {
		G.Flat("Fill", G.Fill(1), theme.bg, children),
	}, extra)
	outer.attrs.IgnoreMouse = false
	return outer
end

function G.Text(name, anchor, text, opts)
	opts = opts or {}
	return { name = name, anchor = anchor, attrs = {
		Text = text, Font = opts.font or E.Media.font, TextColor = opts.color or "ffffffff",
		DT_CENTER = opts.center or false, DT_RIGHT = opts.right or false, DT_VCENTER = true,
		DT_WORDBREAK = opts.wrap or false, IgnoreMouse = true,
	} }
end

-- A button that lights up under the mouse and calls onClick on a left click: a flat panel, or with a skinned theme
-- (E:Theme() once Skin.lua is loaded) the skin's button, whose edge glows under the mouse. The label sits in "Fill" either way.
function G.Button(name, anchor, text, theme, onClick)
	local label = G.Text("Label", G.Fill(0), text, { center = true, color = theme.text })
	local skin = theme.skin
	local b = skin and skin.border
	local spec, enter, exit, press
	if b and b.painted then
		-- A painted look's compact button: its own sprite per state.
		local key = "EldanLook_" .. skin.id .. "_button_"
		spec = { name = name, anchor = anchor, attrs = { Sprite = key .. "normal", Picture = true, BGColor = "ffffffff", IgnoreMouse = false },
			children = { { name = "Fill", anchor = G.Fill(1), attrs = { IgnoreMouse = true }, children = { label } } } }
		enter = function(wnd) wnd:SetSprite(key .. "hover") end
		exit = function(wnd) wnd:SetSprite(key .. "normal") end
		press = function(wnd) wnd:SetSprite(key .. "pressed") end
	elseif b then
		local key, accent = "EldanHolo_" .. b.button .. "Button", skin.accent
		local dim = "96" .. accent:sub(3)
		spec = { name = name, anchor = anchor, attrs = { Sprite = key .. "Fill", Picture = true, BGColor = theme.bgLight, IgnoreMouse = false },
			children = {
				{ name = "Fill", anchor = G.Fill(1), attrs = { IgnoreMouse = true }, children = { label } },
				{ name = "SkinLine", anchor = G.Fill(0), attrs = { Sprite = key .. "Line", Picture = true, BGColor = dim, IgnoreMouse = true } },
			} }
		enter = function(wnd) local l = wnd:FindChild("SkinLine") l:SetSprite(key .. "Hover") l:SetBGColor(accent) wnd:SetBGColor(theme.bgLight) end
		exit = function(wnd) local l = wnd:FindChild("SkinLine") l:SetSprite(key .. "Line") l:SetBGColor(dim) wnd:SetBGColor(theme.bgLight) end
		-- Pressed: the fill sinks to the theme's darkest background under the lit edge.
		press = function(wnd) wnd:SetBGColor(theme.bg) end
	else
		spec = G.Panel(name, anchor, theme, { label })
		enter = function(wnd) wnd:SetBGColor(theme.accent) end
		exit = function(wnd) wnd:SetBGColor(theme.edge) end
	end
	local function IsLeftButton(eButton) return eButton == GameLib.CodeEnumInputMouse.Left end
	spec.on = {
		MouseEnter = function(wnd, wndControl)
			if wnd == wndControl then enter(wnd) end
		end,
		MouseExit = function(wnd, wndControl)
			if wnd == wndControl then exit(wnd) end
		end,
		MouseButtonDown = press and function(wnd, wndControl, eButton)
			if wnd == wndControl and IsLeftButton(eButton) then press(wnd) end
		end or nil,
		MouseButtonUp = function(wnd, wndControl, eButton)
			if wnd == wndControl and IsLeftButton(eButton) then
				if press then enter(wnd) end
				onClick(wnd)
			end
		end,
	}
	return spec
end

-- One of our white icons (media/icons), tinted with `color`.
function G.Icon(name, anchor, icon, color)
	return { name = name, anchor = anchor, attrs = { Sprite = "EldanIcon_" .. icon, Picture = true, BGColor = color or "ffffffff", IgnoreMouse = true } }
end

-- A square button showing an icon, with a tooltip.
function G.IconButton(name, anchor, icon, theme, tooltip, onClick)
	local spec = G.Button(name, anchor, "", theme, onClick)
	spec.children[1].children = { G.Icon("Icon", G.Fill(4), icon, theme.text) }
	spec.attrs.Tooltip = tooltip or ""
	return spec
end

local function IsLeft(eButton) return eButton == GameLib.CodeEnumInputMouse.Left end

-- A checkbox: a small box filled with the accent colour when on, and a label. onChange(bOn).
function G.Toggle(name, anchor, label, theme, bOn, onChange)
	local spec = { name = name, anchor = anchor, attrs = { IgnoreMouse = false }, children = {
		G.Flat("Box", { 0, 0.5, 0, 0.5, 0, -7, 14, 7 }, theme.edge, {
			G.Flat("Fill", G.Fill(1), bOn and theme.accent or theme.bg),
		}),
		G.Text("Label", { 0, 0, 1, 1, 22, 0, 0, 0 }, label, { color = theme.text }),
	} }
	spec.on = { MouseButtonUp = function(wnd, wndControl, eButton)
		if wnd ~= wndControl or not IsLeft(eButton) then return end
		bOn = not bOn
		G.Find(wnd, "Box"):FindChild("Fill"):SetBGColor(bOn and theme.accent or theme.bg)
		onChange(bOn)
	end }
	return spec
end

-- A number with - and + buttons. onChange(nValue). fmt(n) turns the value into text.
function G.Stepper(name, anchor, label, theme, nValue, nMin, nMax, nStep, fmt, onChange)
	fmt = fmt or tostring
	local function Change(wnd, nDelta)
		local n = math.min(nMax, math.max(nMin, nValue + nDelta))
		n = math.floor(n / nStep + 0.5) * nStep
		if n == nValue then return end
		nValue = n
		wnd:GetParent():FindChild("Value"):SetText(fmt(nValue))
		onChange(nValue)
	end
	return { name = name, anchor = anchor, attrs = { IgnoreMouse = true }, children = {
		G.Text("Label", { 0, 0, 1, 1, 0, 0, -150, 0 }, label, { color = theme.text }),
		G.Button("Minus", { 1, 0, 1, 1, -150, 2, -122, -2 }, "-", theme, function(wnd) Change(wnd, -nStep) end),
		G.Text("Value", { 1, 0, 1, 1, -120, 0, -32, 0 }, fmt(nValue), { center = true, color = theme.accent }),
		G.Button("Plus", { 1, 0, 1, 1, -30, 2, -2, -2 }, "+", theme, function(wnd) Change(wnd, nStep) end),
	} }
end

-- A value picked from a list: click for the next one, right-click for the previous one.
-- values: { {value, label}, ... }. onChange(value).
function G.Cycle(name, anchor, label, theme, current, values, onChange)
	local nIndex = 1
	for i, v in ipairs(values) do if v[1] == current then nIndex = i end end
	local button = G.Button("Choice", { 1, 0, 1, 1, -150, 2, -2, -2 }, values[nIndex] and values[nIndex][2] or "?", theme, function() end)
	button.on.MouseButtonUp = function(wnd, wndControl, eButton)
		if wnd ~= wndControl then return end
		local nStep = IsLeft(eButton) and 1 or (eButton == GameLib.CodeEnumInputMouse.Right and -1 or 0)
		if nStep == 0 or #values == 0 then return end
		nIndex = (nIndex - 1 + nStep) % #values + 1
		G.Find(wnd, "Label"):SetText(values[nIndex][2])
		onChange(values[nIndex][1])
	end
	return { name = name, anchor = anchor, attrs = { IgnoreMouse = true }, children = {
		G.Text("Label", { 0, 0, 1, 1, 0, 0, -160, 0 }, label, { color = theme.text }),
		button,
	} }
end

-- A text input on a flat panel. opts: multiLine, readOnly, onChange(text), onReturn(text).
function G.Input(name, anchor, theme, text, opts)
	opts = opts or {}
	local box = { class = "EditBox", name = "Edit", anchor = G.Fill(4), attrs = {
		Text = text or "", Font = E.Media.font, TextColor = theme.text, BGColor = "00000000",
		MultiLine = opts.multiLine or false, VScroll = opts.multiLine or false, WantReturn = opts.multiLine or false,
		ReadOnly = opts.readOnly or false, DT_VCENTER = not opts.multiLine, DT_WORDBREAK = opts.multiLine or false,
	}, on = {} }
	if opts.onChange then box.on.EditBoxChanged = function(wnd) opts.onChange(wnd:GetText()) end end
	if opts.onReturn then box.on.EditBoxReturn = function(wnd) opts.onReturn(wnd:GetText()) end end
	local spec = G.Panel(name, anchor, { edge = theme.edge, bg = theme.bgLight }, { box })
	return spec
end
