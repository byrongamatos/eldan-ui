-- Eldan UI salvage and item preview, which lived in the stock Inventory addon. Salvage: other windows fire
-- RequestSalvageAll; this lists every item you can salvage, best first, and salvages the one you pick through
-- the client's confirm button (salvage is only possible through it). Item preview: GenericEvent_LoadItemPreview
-- (the item right-click menu) shows your character wearing the item. ponytail: no spin buttons; the model
-- did not turn under any spin call (ToggleLeftSpin, SetSpin) in testing.

local BG = EldanUI_Bags
local E, G, L

local STRINGS = {
	SalvageTitle = "Salvage", SalvageNone = "Nothing in your bags can be salvaged.", SalvageBtn = "Salvage",
	SalvageCount = "%d items", PreviewTitle = "Preview",
	PreviewSpinLeft = "Hold to turn left", PreviewSpinRight = "Hold to turn right",
}

local MAX_BAG_SLOTS = 256 -- ponytail: scan this many bag slots; no call gives the total without a BagWindow
local ROW = 30

local function SalvageItems()
	local list = {}
	for i = 1, MAX_BAG_SLOTS do
		local item = GameLib.GetBagItem(i)
		if item and item:CanSalvage() and not item:CanAutoSalvage() then list[#list + 1] = item end
	end
	table.sort(list, function(a, b)
		local qa, qb = a:GetItemQuality() or 0, b:GetItemQuality() or 0
		if qa ~= qb then return qa > qb end
		return (a:GetName() or "") < (b:GetName() or "")
	end)
	return list
end

function BG:OpenSalvage()
	if self.wndSalvage and self.wndSalvage:IsValid() then self.wndSalvage:Destroy() end
	local theme = E:Theme()
	local spec = G.Window("EldanSalvage", { 0.5, 0.5, 0.5, 0.5, -170, -220, 170, 220 }, theme, {
		G.Text("Title", { 0, 0, 1, 0, 10, 4, -40, 26 }, L.SalvageTitle, { font = E.Media.fontHeader, color = theme.title }),
		G.Button("Close", { 1, 0, 1, 0, -28, 4, -6, 24 }, "x", theme, function(w) w:GetParent():GetParent():Close() end),
		{ name = "List", anchor = { 0, 0, 1, 1, 8, 32, -8, -48 }, attrs = { VScroll = true, IgnoreMouse = false } },
		G.Text("Count", { 0, 1, 0.5, 1, 10, -40, 0, -10 }, "", { color = theme.textDim }),
		-- A button draws no sprite of its own once its stock art (Base) is gone, so the colour is a box behind it.
		G.Flat("SalvageBg", { 1, 1, 1, 1, -130, -40, -10, -10 }, theme.accent),
		{ class = "ActionConfirmButton", name = "SalvageBtn", anchor = { 1, 1, 1, 1, -130, -40, -10, -10 }, attrs = {
			Base = "", ButtonType = "PushButton", Text = L.SalvageBtn, Font = E.Media.fontBold,
			NormalTextColor = "ff000000", PressedTextColor = "ff000000", FlybyTextColor = "ff000000", PressedFlybyTextColor = "ff000000",
			DisabledTextColor = "ff555555", DT_CENTER = true, DT_VCENTER = true,
		} },
	}, { Moveable = true, Escapable = true })
	spec.on = { WindowClosed = function(wnd, wndControl)
		if wnd == wndControl then self.wndSalvage = nil wnd:Destroy() end
	end }
	self.wndSalvage = G.Create(spec, nil, self)
	self.salvagePick = 1
	self:FillSalvage()
	self.wndSalvage:ToFront()
end

function BG:FillSalvage()
	local wnd = self.wndSalvage
	if not (wnd and wnd:IsValid()) then return end
	local theme = E:Theme()
	local list = SalvageItems()
	local wndList = G.Find(wnd, "List")
	wndList:DestroyChildren()
	self.salvagePick = math.max(1, math.min(self.salvagePick or 1, #list))
	for i, item in ipairs(list) do
		local bPicked = i == self.salvagePick
		local q = item:GetItemQuality()
		local row = G.Button("Row" .. i, { 0, 0, 1, 0, 0, (i - 1) * ROW, -4, i * ROW - 2 }, "", {
			edge = bPicked and theme.accent or theme.edge, bg = bPicked and theme.bgLight or theme.bg, text = theme.text, accent = theme.accent,
		}, function() self.salvagePick = i self:FillSalvage() end)
		row.children[1].children = {
			{ name = "Icon", anchor = G.Box(2, 2, ROW - 6, ROW - 6), attrs = { Sprite = item:GetIcon(), Picture = true, IgnoreMouse = true } },
			G.Text("Name", { 0, 0, 1, 1, ROW + 2, 0, -4, 0 }, item:GetName() or "", { color = BG.QualityColor(q) or theme.text }),
		}
		G.Create(row, wndList)
	end
	G.Find(wnd, "Count"):SetText(#list == 0 and L.SalvageNone or string.format(L.SalvageCount, #list))
	local btn = G.Find(wnd, "SalvageBtn")
	local item = list[self.salvagePick]
	btn:Enable(item ~= nil)
	if item then btn:SetActionData(GameLib.CodeEnumConfirmButtonType.SalvageItem, item:GetInventoryId()) end
end

-- A button that turns the preview model while it is held: strToggle is the CostumeWindow's ToggleLeftSpin or ToggleRightSpin.
local function Spin(name, anchor, icon, theme, tip, strToggle)
	local spec = G.IconButton(name, anchor, icon, theme, tip, function() end)
	local function Set(wnd, bOn)
		local wndCostume = wnd:GetParent():FindChild("Costume")
		if wndCostume then wndCostume[strToggle](wndCostume, bOn) end
	end
	local exit = spec.on.MouseExit
	spec.on.MouseButtonDown = function(wnd, wndControl, eButton)
		if wnd == wndControl and eButton == GameLib.CodeEnumInputMouse.Left then Set(wnd, true) end
	end
	spec.on.MouseButtonUp = function(wnd, wndControl) if wnd == wndControl then Set(wnd, false) end end
	spec.on.MouseExit = function(wnd, wndControl) exit(wnd, wndControl) if wnd == wndControl then Set(wnd, false) end end
	return spec
end

function BG:OpenPreview(item)
	if not item then return end
	if self.wndPreview and self.wndPreview:IsValid() then self.wndPreview:Destroy() end
	local theme = E:Theme()
	local spec = G.Window("EldanPreview", { 0.5, 0.5, 0.5, 0.5, -160, -240, 160, 240 }, theme, {
		G.Text("Title", { 0, 0, 1, 0, 10, 4, -40, 26 }, item:GetName() or L.PreviewTitle, { font = E.Media.fontHeader, color = BG.QualityColor(item:GetItemQuality()) or theme.title }),
		G.Button("Close", { 1, 0, 1, 0, -28, 4, -6, 24 }, "x", theme, function(w) w:GetParent():GetParent():Close() end),
		{ class = "CostumeWindow", name = "Costume", anchor = { 0, 0, 1, 1, 6, 32, -6, -6 }, attrs = { IgnoreMouse = false, Animated = true } },
		Spin("SpinLeft", { 0.5, 1, 0.5, 1, -30, -34, -4, -8 }, "rotleft", theme, L.PreviewSpinLeft, "ToggleLeftSpin"),
		Spin("SpinRight", { 0.5, 1, 0.5, 1, 4, -34, 30, -8 }, "rotright", theme, L.PreviewSpinRight, "ToggleRightSpin"),
	}, { Moveable = true, Escapable = true })
	spec.on = { WindowClosed = function(wnd, wndControl)
		if wnd == wndControl then self.wndPreview = nil wnd:Destroy() end
	end }
	self.wndPreview = G.Create(spec, nil)
	local wndCostume = G.Find(self.wndPreview, "Costume")
	wndCostume:SetCostume(GameLib.GetPlayerUnit())
	wndCostume:SetCamera("Paperdoll") -- the whole body; the default frames the head
	wndCostume:SetItem(item)
	self.wndPreview:ToFront()
end

function BG:OnSalvageLoad()
	E, G, L = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	Apollo.RegisterEventHandler("RequestSalvageAll", "OpenSalvage", self)
	Apollo.RegisterEventHandler("GenericEvent_LoadItemPreview", "OpenPreview", self)
end
