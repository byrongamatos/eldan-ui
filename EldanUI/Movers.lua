-- Eldan UI: move mode (/eui move). Every frame a module registers gets a labelled handle; dragging the
-- handle moves the frame, snapped to the grid, and saves its place in the profile (profile.movers).
--
--   E:RegisterMover(key, wnd, label, anchor)   anchor: the default {lp, tp, rp, bp, lo, to, ro, bo}, or a
--                                             function returning it (defaults that follow the role layout)
--   E:ApplyMover(key)                         put the frame where the profile says
--   E:UnregisterMover(key)                    forget a frame (a deleted alert)

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local G = E.Gui

E.movers = {}
E.moverOrder = {}
local GRID = 16

-- fit (optional): takes the place worked out and returns where the frame goes (a frame kept on the screen); the frame,
-- its handle and a drag all go through it.
function E:RegisterMover(key, wnd, label, anchor, fit)
	if not self.movers[key] then table.insert(self.moverOrder, key) end
	self.movers[key] = { wnd = wnd, label = label, default = anchor, fit = fit }
	self:ApplyMover(key)
end

function E:UnregisterMover(key)
	local m = self.movers[key]
	if not m then return end
	if m.handle then m.handle:Destroy() end
	self.movers[key] = nil
	for i, k in ipairs(self.moverOrder) do if k == key then table.remove(self.moverOrder, i) break end end
end

function E:MoverAnchor(key)
	local m = self.movers[key]
	local d = m.default
	if type(d) == "function" then d = d() end
	local a = self.db.profile.movers[key] or d
	-- A saved place keeps its top left; the size is the frame's current one (resized in the settings).
	if a ~= d and d and a[1] == a[3] and a[2] == a[4] then
		a = { a[1], a[2], a[3], a[4], a[5], a[6], a[5] + d[7] - d[5], a[6] + d[8] - d[6] }
	end
	-- A fit that errors (a profile's place missing numbers, no display size) leaves the place unfitted, never the
	-- frame unbuilt or Move mode without its later handles.
	if m.fit and a then
		local ok, f = pcall(m.fit, a)
		if ok and f then a = f end
	end
	return a
end

function E:ApplyMover(key)
	local m = self.movers[key]
	if not (m and m.wnd and m.wnd:IsValid()) then return end
	local a = self:MoverAnchor(key)
	m.wnd:SetAnchorPoints(a[1], a[2], a[3], a[4])
	m.wnd:SetAnchorOffsets(a[5], a[6], a[7], a[8])
end

function E:ApplyAllMovers()
	for _, key in ipairs(self.moverOrder) do self:ApplyMover(key) end
end

function E:ResetMover(key)
	self.db.profile.movers[key] = nil
	self:ApplyMover(key)
end

local function Snap(n)
	return math.floor(n / GRID + 0.5) * GRID
end

function E:IsMoveMode()
	return self.wndGrid ~= nil
end

function E:ToggleMoveMode(bOn)
	if bOn == nil then bOn = not self:IsMoveMode() end
	if not bOn then
		for _, key in ipairs(self.moverOrder) do
			local m = self.movers[key]
			if m.handle then m.handle:Destroy() m.handle = nil end
		end
		if self.wndGrid then self.wndGrid:Destroy() self.wndGrid = nil end
		if self.wndMoveBar then self.wndMoveBar:Destroy() self.wndMoveBar = nil end
		return
	end
	local theme = self:Theme()
	self:BuildGrid(theme)
	for _, key in ipairs(self.moverOrder) do self:BuildHandle(key, theme) end
	self.wndMoveBar = G.Create(G.Window("EldanUIMoveBar", { 0.5, 0, 0.5, 0, -170, 80, 170, 120 }, theme, {
		G.Text("Hint", { 0, 0, 1, 1, 10, 0, -100, 0 }, E.L.MoveHint, { color = theme.text }),
		G.Button("Done", { 1, 0, 1, 1, -90, 6, -6, -6 }, E.L.Done, theme, function() self:ToggleMoveMode(false) end),
	}), nil)
	if #self.moverOrder == 0 then self:Print(E.L.NoMovers) end
end

function E:BuildGrid(theme)
	local d = Apollo.GetDisplaySize()
	local lines = {}
	for x = 0, d.nWidth, GRID * 4 do
		lines[#lines + 1] = G.Flat("V" .. x, { 0, 0, 0, 1, x, 0, x + 1, 0 }, "28ffffff")
	end
	for y = 0, d.nHeight, GRID * 4 do
		lines[#lines + 1] = G.Flat("H" .. y, { 0, 0, 1, 0, 0, y, 0, y + 1 }, "28ffffff")
	end
	-- Centre lines.
	lines[#lines + 1] = G.Flat("CX", { 0.5, 0, 0.5, 1, 0, 0, 1, 0 }, "80ff4040")
	lines[#lines + 1] = G.Flat("CY", { 0, 0.5, 1, 0.5, 0, 0, 0, 1 }, "80ff4040")
	self.wndGrid = G.Create({ name = "EldanUIGrid", anchor = G.Fill(0), attrs = { IgnoreMouse = true }, children = lines }, nil)
end

function E:BuildHandle(key, theme)
	local m = self.movers[key]
	local a = self:MoverAnchor(key)
	local spec = G.Panel("Mover_" .. key, a, { edge = theme.accent, bg = "a0000000" }, {
		-- A fixed-height label centred on the handle, allowed to spill out of short frames (class resource).
		G.Text("Label", { 0, 0.5, 1, 0.5, 2, -8, -2, 8 }, m.label, { center = true, color = theme.text }),
	}, { Moveable = true, NoClip = true })
	spec.children[1].attrs.NoClip = true
	spec.on = {
		WindowMove = function(wnd, wndControl)
			if wnd ~= wndControl then return end
			local l, t, r, b = wnd:GetAnchorOffsets()
			local sl, st = Snap(l), Snap(t)
			local nl, nt, nr, nb = sl, st, r + (sl - l), b + (st - t)
			if nl ~= l or nt ~= t then wnd:SetAnchorOffsets(nl, nt, nr, nb) end
			local p1, p2, p3, p4 = wnd:GetAnchorPoints()
			self.db.profile.movers[key] = { p1, p2, p3, p4, nl, nt, nr, nb }
			self:ApplyMover(key)
			-- The handle follows the frame where a fit moved it.
			local f = self:MoverAnchor(key)
			if f[5] ~= nl or f[6] ~= nt then wnd:SetAnchorOffsets(f[5], f[6], f[7], f[8]) end
		end,
		MouseButtonUp = function(wnd, wndControl, eButton)
			if wnd == wndControl and eButton == GameLib.CodeEnumInputMouse.Right then
				self:ResetMover(key)
				local d = self:MoverAnchor(key)
				wnd:SetAnchorPoints(d[1], d[2], d[3], d[4])
				wnd:SetAnchorOffsets(d[5], d[6], d[7], d[8])
			end
		end,
	}
	m.handle = G.Create(spec, nil)
end

E:On("ProfileChanged", function()
	E:ApplyAllMovers()
	if E:IsMoveMode() then
		E:ToggleMoveMode(false)
		E:ToggleMoveMode(true)
	end
end)

-- Frames left at their default place follow the role layout.
E:On("RoleChanged", function() E:ApplyAllMovers() end)
