-- Eldan UI: the settings window (/eui). A tree of option groups on the left, the selected group's options
-- on the right. Modules add groups with E:RegisterOptions(id, label, order, options).
--
-- An option is a table: type ("header", "text", "toggle", "range", "select", "execute", "input", "copy"), label,
-- path (a dotted path in the profile, like "general.theme"), and per type: min/max/step/format (range),
-- values (select: { {value, label} } or a function returning them), func (execute), get/set functions that
-- replace the path, onChange(value), rebuild (redraw the window after a change, for theme and profile
-- options), height (input), hidden (a function). A copy option is a button that puts get() on the clipboard
-- (an ActionConfirmButton: the client only copies on a real click).

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local G = E.Gui
local U = E.Util

E.optionGroups = {}

function E:RegisterOptions(id, label, order, options)
	self.optionGroups[id] = { id = id, label = label, order = order or 100, options = options }
end

local function SortedGroups()
	local list = {}
	for _, g in pairs(E.optionGroups) do list[#list + 1] = g end
	table.sort(list, function(a, b) return a.order < b.order end)
	return list
end

local function Get(opt)
	if opt.get then return opt.get() end
	return U.Get(E.db.profile, opt.path)
end

local function Set(opt, value)
	if opt.set then
		opt.set(value)
	else
		U.Set(E.db.profile, opt.path, value)
	end
	if opt.onChange then opt.onChange(value) end
	E:Fire("OptionChanged", opt.path, value)
	if opt.rebuild then E:RefreshConfig() end
end

local ROW = 30

-- The specs for one group's options, stacked from the top, and the total height.
local function OptionSpecs(group, theme)
	local specs, y, copies = {}, 0, {}
	for i, opt in ipairs(group.options) do
		if not (opt.hidden and opt.hidden()) then
			local name = opt.name or ("Opt" .. i)
			local a = { 0, 0, 1, 0, 0, y, -12, y + ROW - 4 }
			local h = ROW
			if opt.type == "header" then
				a = { 0, 0, 1, 0, 0, y + 6, -12, y + ROW }
				specs[#specs + 1] = G.Text(name, a, opt.label, { font = E.Media.fontHeader, color = theme.accent })
				specs[#specs + 1] = G.Flat(name .. "Rule", { 0, 0, 1, 0, 0, y + ROW, -12, y + ROW + 1 }, theme.edge)
				h = ROW + 8
			elseif opt.type == "text" then
				h = opt.height or ROW
				specs[#specs + 1] = G.Text(name, { 0, 0, 1, 0, 0, y, -12, y + h - 4 }, opt.label, { color = theme.textDim, wrap = true })
			elseif opt.type == "toggle" then
				specs[#specs + 1] = G.Toggle(name, a, opt.label, theme, Get(opt) and true or false, function(b) Set(opt, b) end)
			elseif opt.type == "range" then
				specs[#specs + 1] = G.Stepper(name, a, opt.label, theme, Get(opt) or opt.min, opt.min, opt.max, opt.step or 1, opt.format, function(n) Set(opt, n) end)
			elseif opt.type == "select" then
				local values = type(opt.values) == "function" and opt.values() or opt.values
				specs[#specs + 1] = G.Cycle(name, a, opt.label, theme, Get(opt), values, function(v) Set(opt, v) end)
			elseif opt.type == "execute" then
				specs[#specs + 1] = G.Button(name, { 0, 0, 0, 0, 0, y, opt.width or 200, y + ROW - 4 }, opt.label, theme, function() opt.func() end)
			elseif opt.type == "copy" then
				local w = opt.width or 200
				specs[#specs + 1] = { class = "ActionConfirmButton", name = name, anchor = { 0, 0, 0, 0, 0, y, w, y + ROW - 4 },
					attrs = { ButtonType = "PushButton", Base = "", Text = "" },
					children = { G.Flat("Edge", G.Fill(0), theme.edge, {
						G.Flat("Fill", G.Fill(1), theme.bg, { G.Text("Label", G.Fill(0), opt.label, { center = true, color = theme.text }) }),
					}) },
					on = {
						MouseEnter = function(wnd) wnd:FindChild("Edge"):SetBGColor(theme.accent) end,
						MouseExit = function(wnd) wnd:FindChild("Edge"):SetBGColor(theme.edge) end,
					} }
				copies[#copies + 1] = { name = name, opt = opt }
			elseif opt.type == "input" then
				h = opt.height or ROW
				if opt.label and opt.label ~= "" then
					specs[#specs + 1] = G.Text(name .. "Label", { 0, 0, 1, 0, 0, y, -12, y + 20 }, opt.label, { color = theme.text })
					y = y + 22
				end
				specs[#specs + 1] = G.Input(name, { 0, 0, 1, 0, 0, y, -12, y + h - 4 }, theme, opt.get and opt.get() or "", {
					multiLine = opt.multiLine, readOnly = opt.readOnly,
					onChange = opt.onChange, onReturn = opt.onReturn,
				})
			end
			y = y + h
		end
	end
	return specs, y, copies
end

function E:ToggleConfig()
	if self.wndConfig then
		self.wndConfig:Destroy()
		self.wndConfig = nil
		return
	end
	self:BuildConfig()
end

-- Redraw in place: same spot on screen, and the same scroll position while the page stays the same.
function E:RefreshConfig()
	if not self.wndConfig then return end
	local old, strGroup = self.wndConfig, self.builtGroup
	local content = G.Find(old, "Content")
	local nScroll = content and content:GetVScrollPos() or 0
	local l, t, r, b = old:GetAnchorOffsets()
	old:Destroy()
	self.wndConfig = nil
	self:BuildConfig()
	self.wndConfig:SetAnchorOffsets(l, t, r, b)
	if self.configGroup == strGroup then
		content = G.Find(self.wndConfig, "Content")
		if content then content:SetVScrollPos(nScroll) end
	end
end

function E:BuildConfig()
	self:Fire("ConfigOpening")
	local theme = self:Theme()
	local groups = SortedGroups()
	if not self.configGroup or not self.optionGroups[self.configGroup] then
		self.configGroup = groups[1] and groups[1].id
	end
	local tree = {}
	for i, g in ipairs(groups) do
		local selected = g.id == self.configGroup
		local b = G.Button("Group" .. g.id, { 0, 0, 1, 0, 4, 4 + (i - 1) * 28, -4, 4 + (i - 1) * 28 + 24 }, g.label,
			setmetatable({ edge = selected and theme.accent or theme.edge, bg = selected and theme.bgLight or theme.bg,
				bgLight = selected and theme.edge or theme.bgLight }, { __index = theme }),
			function()
				self.configGroup = g.id
				self:RefreshConfig()
			end)
		tree[#tree + 1] = b
	end
	self.builtGroup = self.configGroup
	local group = self.optionGroups[self.configGroup]
	local content, _, copies = {}, 0, {}
	if group then content, _, copies = OptionSpecs(group, theme) end
	local spec = G.Window("EldanUIConfig", { 0.5, 0.5, 0.5, 0.5, -380, -270, 380, 270 }, theme, {
		G.Text("Title", { 0, 0, 1, 0, 12, 6, -60, 32 }, E.L.AddonName .. "  " .. E.version, { font = E.Media.fontHeader, color = theme.title }),
		G.Button("Close", { 1, 0, 1, 0, -30, 6, -6, 28 }, "x", theme, function() self:ToggleConfig() end),
		G.Panel("Tree", { 0, 0, 0, 1, 8, 40, 190, -8 }, { edge = theme.edge, bg = theme.bg }, tree),
		{ name = "Content", anchor = { 0, 0, 1, 1, 204, 44, -8, -8 }, attrs = { VScroll = true, IgnoreMouse = false }, children = content },
	}, { Moveable = true, Escapable = true }, { header = 36 })
	-- Escape closes the window.
	spec.on = { WindowClosed = function(wnd, wndControl)
		if wnd == wndControl and self.wndConfig == wnd then
			self.wndConfig = nil
			wnd:Destroy()
		end
	end }
	self.wndConfig = G.Create(spec, nil)
	for _, c in ipairs(copies) do
		local wnd = G.Find(self.wndConfig, c.name)
		if wnd then wnd:SetActionData(GameLib.CodeEnumConfirmButtonType.CopyToClipboard, c.opt.get() or "") end
	end
	local wndContent = G.Find(self.wndConfig, "Content")
	if wndContent then wndContent:RecalculateContentExtents() end
end

E:On("ProfileChanged", function() E:RefreshConfig() end)
