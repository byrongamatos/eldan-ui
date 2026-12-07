-- Eldan UI bags: one window for all your bags, and the bank in the same style. Replaces Inventory and
-- BankViewer. The client's own bag grid (BagWindow) draws the items and does everything with them: drag and
-- drop, use, equip, split. A layer above it adds quality borders, item level and search dimming; to know which
-- item sits in each cell it lays the items out the same way the grid does (bag order, or our sort, which is a
-- total order so both agree). Also: sort, search, the four bag slots, sell junk at a vendor, delete by
-- dropping an item on the bin or on the world, and stack splitting. Salvage and item preview: Salvage.lua.

local BG = {}
EldanUI_Bags = BG
local E, G, L

local STRINGS = {
	BagsTitle = "Bags", BankTitle = "Bank", BagsSettings = "Bags",
	BagsSearch = "Search", BagsFree = "%d of %d free",
	BagsSort = "Sort by quality and name (click again for bag order)", BagsSatchel = "Supply satchel",
	BagsSalvage = "Salvage items", BagsJunk = "Sell junk (at a vendor)", BagsTrash = "Drop an item here to delete it",
	BagsDeleteQ = "Delete %s?", BagsDelete = "Delete", BagsCancel = "Cancel",
	BagsSplit = "Split %s", BagsSplitOk = "Split", BagsEmptySlot = "Empty bag slot",
	BagsSize = "Icon size", BagsPerRow = "Icons per row", BagsItemLevel = "Show item level",
	BagsQuality = "Quality borders", BagsBankSlot = "Bank bag slot %d",
}

local PAD, HEAD, TOOL, SLOT_H = 8, 26, 26, 40
local BAG_SLOTS = { 17, 18, 19, 20 } -- equipment slots of the four bags
local FIRST_BANK_SLOT = 21

local function Cfg(key) return E.db.profile.bags[key] end

local QUALITY_RANK = { Inferior = 1, Average = 2, Good = 3, Excellent = 4, Superb = 5, Legendary = 6, Artifact = 7 }
local tQualityRank = {}

function BG.QualityColor(eQuality) return E:QualityColor(eQuality) end

local function ItemLevel(item)
	if not item:IsEquippable() then return nil end
	local t = item:GetDetailedInfo()
	return t and t.tPrimary and t.tPrimary.nItemLevel
end

-- Sort: best quality first, then by name, then by item id, so no two items tie.
local function Compare(a, b)
	if a == b then return 0 end
	if a and not b then return -1 end
	if b and not a then return 1 end
	local qa, qb = tQualityRank[a:GetItemQuality()] or 0, tQualityRank[b:GetItemQuality()] or 0
	if qa ~= qb then return qa > qb and -1 or 1 end
	local na, nb = a:GetName() or "", b:GetName() or ""
	if na ~= nb then return na < nb and -1 or 1 end
	local ia, ib = a:GetInventoryId() or 0, b:GetInventoryId() or 0
	if ia ~= ib then return ia < ib and -1 or 1 end
	return 0
end

---------------------------------------------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------------------------------------------

function BG:Theme() return E:Theme() end

-- Bag slot buttons: the client's ItemSlotWindow equips, swaps and removes bags by drag and drop itself.
local function BagSlot(i, nSlot, x, theme, size)
	return G.Flat("BagSlot" .. i, G.Box(x, 0, size, size), theme.edge, {
		{ class = "ItemSlotWindow", name = "Slot", anchor = G.Fill(1), attrs = {
			EquipmentSlot = nSlot, WhenEmpty = "", Picture = true, Sprite = "", BGColor = "ffffffff",
			TooltipType = "OnCursor", IgnoreMouse = false,
		}, children = {
			G.Text("Count", { 0, 1, 1, 1, 0, -12, -2, 0 }, "", { right = true, font = E.Media.fontBold }),
		} },
	})
end

-- kind: "bags" or "bank".
function BG:BuildWindow(kind)
	local theme = self:Theme()
	local bBank = kind == "bank"
	local size, perRow = Cfg("size"), Cfg("perRow")
	-- +2: the panel's inner fill is inset 1 pixel on each side, and the grid draws only whole cells.
	local w = perRow * size + 2 * PAD + 2
	local yTool = HEAD
	local ySlots = bBank and HEAD or HEAD + TOOL
	local yGrid = ySlots + SLOT_H
	local children = {
		G.Text("Title", { 0, 0, 1, 0, PAD, 4, -120, HEAD }, bBank and L.BankTitle or L.BagsTitle, { font = E.Media.fontHeader, color = theme.title }),
		{ class = "CashWindow", name = "Cash", anchor = { 1, 0, 1, 0, -200, 6, -36, HEAD - 2 }, attrs = {
			Font = E.Media.fontBold, TextColor = theme.text, DT_RIGHT = true, IgnoreMouse = true,
		} },
		G.Button("Close", { 1, 0, 1, 0, -28, 4, -6, 24 }, "x", theme, function() self:Close(kind) end),
	}
	if not bBank then
		local nButtons = 5
		local xButtons = w - PAD - nButtons * 26
		children[#children + 1] = G.Input("Search", { 0, 0, 0, 0, PAD, yTool, xButtons - 4, yTool + 22 }, theme, "", {
			onChange = function(strText) self.search = strText:lower() self:UpdateOverlay() end,
		})
		local function Btn(i, name, icon, tip, fn)
			children[#children + 1] = G.IconButton(name, G.Box(xButtons + (i - 1) * 26, yTool, 22, 22), icon, theme, tip, fn)
		end
		Btn(1, "Sort", "sort", L.BagsSort, function() self:ToggleSort() end)
		Btn(2, "Satchel", "bag", L.BagsSatchel, function() ToggleTradeSkillsInventory() end)
		Btn(3, "Salvage", "salvage", L.BagsSalvage, function() Event_FireGenericEvent("RequestSalvageAll") end)
		Btn(4, "Junk", "junk", L.BagsJunk, function() if self.bVendor then SellJunkToVendor() end end)
		local trash = G.IconButton("Trash", G.Box(xButtons + 4 * 26, yTool, 22, 22), "trash", theme, L.BagsTrash, function() end)
		trash.on.QueryDragDrop = function(wnd, wndControl, nX, nY, wndSource, strType)
			return strType == "DDBagItem" and Apollo.DragDropQueryResult.Accept or Apollo.DragDropQueryResult.Ignore
		end
		trash.on.DragDrop = function(wnd, wndControl, nX, nY, wndSource, strType, iData)
			if strType == "DDBagItem" then self:ConfirmDelete(iData) end
			return false
		end
		children[#children + 1] = trash
	end
	-- Bag slots, then how many cells are free.
	local slots = {}
	if bBank then
		for i = 1, GameLib.knMaxBankBagSlots or 0 do
			slots[i] = BagSlot(i, FIRST_BANK_SLOT + i - 1, (i - 1) * 36, theme, 32)
		end
	else
		for i, nSlot in ipairs(BAG_SLOTS) do slots[i] = BagSlot(i, nSlot, (i - 1) * 36, theme, 32) end
	end
	children[#children + 1] = { name = "BagSlots", anchor = { 0, 0, 1, 0, PAD, ySlots + 2, -PAD, ySlots + 36 }, attrs = { IgnoreMouse = true }, children = slots }
	children[#children + 1] = G.Text("Free", { 1, 0, 1, 0, -150, ySlots + 2, -PAD, ySlots + 34 }, "", { right = true, color = theme.textDim })
	-- The grid is a second form, bare, laid over the bottom of this one, whose frame reaches down around it (Layout,
	-- PlaceGrid): one frame, no seam where two framed windows met. The client's BagWindow
	-- draws its items only near the top left of its form (placed lower down it draws nothing), and over any
	-- later sibling, so the overlay cells are children of the grid itself.
	local grid = { class = "BagWindow", name = "Grid", anchor = G.Box(PAD, PAD, perRow * size, 12 * size), attrs = {
		SquareSize = size, BoxesPerRow = perRow, IsBank = bBank or nil, SwallowMouseClicks = true, IgnoreTooltipDelay = true,
		NewQuestOverlaySprite = "ClientSprites:sprItem_NewQuest", IgnoreMouse = false,
	}, on = {
		GenerateTooltip = function(wnd, wndControl, eType, item)
			if wnd ~= wndControl then return end
			wnd:SetTooltipDoc(nil)
			if item then
				Tooltip.GetItemTooltipForm(self, wnd, item, { bPrimary = true, bSelling = self.bVendor, itemCompare = item:GetEquippedItemForItemType() })
			end
		end,
		DragDropNothingCursor = function(wnd, wndControl, strType, iData)
			if strType == "DDBagItem" then self:ConfirmDelete(iData) end
		end,
	} }

	local pos = Cfg(kind .. "Pos")
	local x, y = pos and pos[1] or (bBank and 60 or -1), pos and pos[2] or 160
	-- A rule where the grid starts, as the two framed windows' shared edge used to draw.
	children[#children + 1] = G.Flat("GridRule", { 0, 0, 1, 0, -1, yGrid, 1, yGrid + 1 }, theme.edge)
	-- NeverBringToFront: a click on it must not lift it over the grid form lying on it.
	local spec = G.Window(bBank and "EldanBank" or "EldanBags", { 0, 0, 0, 0, 0, 0, w, yGrid + 2 }, theme, children,
		{ Moveable = true, Escapable = true, NeverBringToFront = true })
	spec.on = {
		WindowMove = function(wnd, wndControl)
			if wnd ~= wndControl then return end
			local l, t = wnd:GetAnchorOffsets()
			E.db.profile.bags[kind .. "Pos"] = { l, t }
			local win = self.windows[kind]
			if win then win.x, win.y = l, t self:PlaceGrid(win) end
		end,
		WindowClosed = function(wnd, wndControl)
			if wnd == wndControl then self:OnClosed(kind) end
		end,
	}
	local wnd = G.Create(spec, nil)
	-- New windows open at the right edge, above the right panel.
	if x < 0 then
		local d = Apollo.GetDisplaySize()
		x = d.nWidth / (Apollo.GetConsoleVariable("ui.Scale") or 1) - w - 260
	end
	-- Made tall enough for any bag; Layout fits it to the rows.
	local gridSpec = { name = "EldanGrid_" .. kind, anchor = G.Box(0, 0, w, 12 * size + 2 * PAD + 2), attrs = { Escapable = true, IgnoreMouse = false },
		children = { grid } }
	gridSpec.on = { WindowClosed = function(w2, wndControl) if w2 == wndControl then self:Close(kind) end end }
	local gridWnd = G.Create(gridSpec, nil, self)
	local win = { kind = kind, wnd = wnd, gridWnd = gridWnd, grid = G.Find(gridWnd, "Grid"), x = x, y = y, w = w, yGrid = yGrid }
	win.overlay = not bBank and win.grid or nil
	win.grid:SetNewItemOverlaySprite("EldanNewItem")
	-- Items you cannot use yet get a red wash (without a sprite the grid draws a white blob).
	win.grid:SetCannotUseSprite(E.Media.flat)
	win.grid:SetCannotUseColor("60ff2020")
	-- Set in code: the XML attributes alone leave the grid with its own spacing.
	win.grid:SetSquareSize(size, size)
	win.grid:SetBoxesPerRow(perRow)
	if not bBank and Cfg("sort") then
		win.grid:SetItemSortComparer(Compare)
		win.grid:SetSort(true)
	end
	win.cash = G.Find(wnd, "Cash")
	win.free = G.Find(wnd, "Free")
	win.slots = {}
	for i = 1, #slots do
		local s = G.Find(wnd, "BagSlot" .. i)
		win.slots[i] = { wnd = s, slot = s:FindChild("Slot"), count = G.Find(s, "Count") }
	end
	return win
end

-- The grid panel hangs from the bottom of the header panel, sharing its bottom edge.
local function GridHeight(win) return (win.rows or 1) * Cfg("size") + 2 * PAD + 2 end

function BG:PlaceGrid(win)
	local size = Cfg("size")
	local l, t, r = win.wnd:GetAnchorOffsets()
	local top = t + win.yGrid + 1
	win.gridWnd:SetAnchorOffsets(l, top, r, top + GridHeight(win))
	win.gridWnd:ToFront()
	win.grid:SetAnchorOffsets(PAD, PAD, PAD + Cfg("perRow") * size, PAD + (win.rows or 1) * size)
end

-- Fit the window to the grid's rows, build the overlay cells, refresh everything.
function BG:Layout(win)
	local size, perRow = Cfg("size"), Cfg("perRow")
	local nCap = win.grid:GetBagCapacity() or 0
	local rows = math.max(1, math.ceil(nCap / perRow))
	win.nCap = nCap
	win.rows = rows
	win.wnd:SetAnchorOffsets(win.x, win.y, win.x + win.w, win.y + win.yGrid + 1 + GridHeight(win))
	self:PlaceGrid(win)
	if win.overlay and win.nCells ~= nCap then
		for _, c in ipairs(win.cells or {}) do c.wnd:Destroy() end
		win.cells = {}
		for i = 1, nCap do
			local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
			local cell = G.Create({ name = "Cell", anchor = G.Box(col * size, row * size, size, size), attrs = { IgnoreMouse = true }, children = {
				{ name = "Border", anchor = G.Fill(0), attrs = { Sprite = "EldanBorder2", Picture = true, IgnoreMouse = true, BGColor = "00000000" } },
				G.Text("Level", { 0, 1, 1, 1, 2, -12, -3, -1 }, "", { right = true, font = E.Media.fontBold }),
				G.Flat("Dim", G.Fill(0), "b0000000"),
			} }, win.overlay)
			win.cells[i] = { wnd = cell, border = cell:FindChild("Border"), level = cell:FindChild("Level"), dim = cell:FindChild("Dim") }
		end
		win.nCells = nCap
	end
	self:Refresh(win)
end

function BG:Refresh(win)
	if not (win and win.wnd:IsValid()) then return end
	win.cash:SetAmount(GameLib.GetPlayerCurrency(), true)
	local nCap = win.grid:GetBagCapacity() or 0
	win.free:SetText(string.format(L.BagsFree, win.grid:GetTotalEmptyBagSlots() or 0, nCap))
	local nOpenBank = win.kind == "bank" and (GameLib.GetNumBankBagSlots() or 0) or #win.slots
	for i, s in ipairs(win.slots) do
		local item = s.slot:GetItem()
		s.count:SetText(item and item.GetBagSlots and ("+" .. (item:GetBagSlots() or 0)) or "")
		s.wnd:SetBGColor(i <= nOpenBank and self:Theme().edge or "ff200000")
		s.slot:Enable(i <= nOpenBank)
		if not item then s.slot:SetTooltip(win.kind == "bank" and string.format(L.BagsBankSlot, i) or L.BagsEmptySlot) end
	end
	if nCap ~= win.nCap then self:Layout(win) return end
	if win.overlay then self:UpdateOverlay() end
end

-- The item in each grid cell, in the order the grid draws them.
function BG:CellItems(nCap)
	local list = {}
	if not Cfg("sort") then
		for i = 1, nCap do list[i] = GameLib.GetBagItem(i) or false end
		return list
	end
	for i = 1, nCap do
		local item = GameLib.GetBagItem(i)
		if item then list[#list + 1] = item end
	end
	table.sort(list, function(a, b) return Compare(a, b) < 0 end)
	return list
end

function BG:UpdateOverlay()
	local win = self.windows.bags
	if not (win and win.wnd:IsValid() and win.cells) then return end
	local list = self:CellItems(#win.cells)
	local bLevel, bQuality, strSearch = Cfg("itemLevel"), Cfg("quality"), self.search or ""
	for i, c in ipairs(win.cells) do
		local item = list[i]
		local strColor = item and bQuality and E:QualityColor(item:GetItemQuality())
		c.border:SetBGColor(strColor or "00000000")
		local nLevel = item and bLevel and ItemLevel(item)
		c.level:SetText(nLevel and nLevel > 1 and tostring(nLevel) or "")
		c.level:SetTextColor(strColor or "ffffffff")
		c.dim:Show(strSearch ~= "" and not (item and (item:GetName() or ""):lower():find(strSearch, 1, true)))
	end
end

---------------------------------------------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------------------------------------------

function BG:Open(kind)
	local win = self.windows[kind]
	if not (win and win.wnd:IsValid()) then
		win = self:BuildWindow(kind)
		self.windows[kind] = win
		self:Layout(win)
	else
		self:Refresh(win)
	end
	for _, w in ipairs({ win.wnd, win.gridWnd }) do
		w:Show(true)
		w:ToFront()
	end
end

function BG:Close(kind)
	local win = self.windows[kind]
	if win and win.wnd:IsValid() then win.wnd:Close() end
end

function BG:OnClosed(kind)
	local win = self.windows[kind]
	if not win then return end
	if kind == "bags" then
		win.grid:MarkAllItemsAsSeen()
		self.search = nil
	else
		Event_CancelBanking()
	end
	win.wnd:Destroy()
	if win.gridWnd:IsValid() then win.gridWnd:Destroy() end
	self.windows[kind] = nil
end

function BG:Toggle()
	local win = self.windows.bags
	if win and win.wnd:IsValid() and win.wnd:IsShown() then self:Close("bags") else self:Open("bags") end
end

function BG:Rebuild()
	local kinds = {}
	for kind, win in pairs(self.windows) do
		if win.wnd:IsValid() then win.wnd:Destroy() end
		if win.gridWnd:IsValid() then win.gridWnd:Destroy() end
		kinds[#kinds + 1] = kind
	end
	self.windows = {}
	for _, kind in ipairs(kinds) do self:Open(kind) end
end

function BG:ToggleSort()
	E.db.profile.bags.sort = not Cfg("sort")
	local win = self.windows.bags
	if win then
		win.grid:SetItemSortComparer(Compare)
		win.grid:SetSort(Cfg("sort"))
		self:UpdateOverlay()
	end
end

---------------------------------------------------------------------------------------------------------------
-- Dialogs: delete and split
---------------------------------------------------------------------------------------------------------------

function BG:Dialog(name, text, w, h, extra)
	if self.wndDialog and self.wndDialog:IsValid() then self.wndDialog:Destroy() end
	local theme = self:Theme()
	local children = { G.Text("Question", { 0, 0, 1, 0, 10, 8, -10, 40 }, text, { center = true, wrap = true, color = theme.text }) }
	for _, c in ipairs(extra(theme)) do children[#children + 1] = c end
	local spec = G.Window(name, { 0.5, 0.5, 0.5, 0.5, -w / 2, -h / 2 - 120, w / 2, h / 2 - 120 }, theme, children, { Escapable = true, Moveable = true })
	spec.on = { WindowClosed = function(wnd, wndControl) if wnd == wndControl then wnd:Destroy() end end }
	self.wndDialog = G.Create(spec, nil, self)
	self.wndDialog:ToFront()
	return self.wndDialog
end

function BG:CloseDialog()
	if self.wndDialog and self.wndDialog:IsValid() then self.wndDialog:Close() end
end

-- The client only deletes through its own confirm button (ActionConfirmButton), so the Delete button is one.
function BG:ConfirmDelete(iData)
	local item = Item.GetItemFromInventoryLoc(iData)
	if not item or not item:CanDelete() then return end
	local wnd = self:Dialog("EldanBagsDelete", string.format(L.BagsDeleteQ, item:GetName() or ""), 300, 90, function(theme)
		return {
			-- A button draws no sprite of its own once its stock art (Base) is gone, so the colour is a box behind it.
			G.Flat("DeleteBg", { 0.5, 1, 0.5, 1, -130, -34, -10, -10 }, "ffaa2a2a"),
			{ class = "ActionConfirmButton", name = "DeleteBtn", anchor = { 0.5, 1, 0.5, 1, -130, -34, -10, -10 }, attrs = {
				Base = "", ButtonType = "PushButton", Text = L.BagsDelete, Font = E.Media.fontBold,
				NormalTextColor = "ffffffff", PressedTextColor = "ffffffff", FlybyTextColor = "ffffffff", PressedFlybyTextColor = "ffffffff",
				DT_CENTER = true, DT_VCENTER = true,
			}, on = { ButtonSignal = function() self:CloseDialog() end } },
			G.Button("Cancel", { 0.5, 1, 0.5, 1, 10, -34, 130, -10 }, L.BagsCancel, theme, function() self:CloseDialog() end),
		}
	end)
	G.Find(wnd, "DeleteBtn"):SetActionData(GameLib.CodeEnumConfirmButtonType.DeleteItem, iData)
end

function BG:OnSplitItemStack(item)
	if not item or (item:GetStackCount() or 0) < 2 then return end
	local nMax = item:GetStackCount() - 1
	local n = math.max(1, math.floor(nMax / 2 + 0.5))
	self:Dialog("EldanBagsSplit", string.format(L.BagsSplit, item:GetName() or ""), 300, 110, function(theme)
		return {
			G.Stepper("Amount", { 0, 0, 1, 0, 70, 44, -70, 66 }, "", theme, n, 1, nMax, 1, nil, function(v) n = v end),
			G.Button("Ok", { 0.5, 1, 0.5, 1, -130, -34, -10, -10 }, L.BagsSplitOk, theme, function()
				local win = self.windows.bags
				if win then win.grid:StartSplitStack(item, n) end
				self:CloseDialog()
			end),
			G.Button("Cancel", { 0.5, 1, 0.5, 1, 10, -34, 130, -10 }, L.BagsCancel, theme, function() self:CloseDialog() end),
		}
	end)
end

---------------------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------------------

function BG:OnUpdate()
	for _, win in pairs(self.windows) do self:Refresh(win) end
	self:FillSalvage()
end

function BG:OnVendor() self.bVendor = true self:Open("bags") end
function BG:OnVendorClosed() self.bVendor = false end
function BG:OnShowBank() self:Open("bank") self:Open("bags") end
function BG:OnHideBank() self:Close("bank") end

function BG:OnInterfaceMenuListHasLoaded()
	Event_FireGenericEvent("InterfaceMenuList_NewAddOn", Apollo.GetString("InterfaceMenu_Inventory"),
		{ "InterfaceMenu_ToggleInventory", "Inventory", "Icon_Windows32_UI_CRB_InterfaceMenu_Inventory" })
end

local function Options()
	return {
		{ type = "header", label = L.BagsTitle },
		{ type = "range", label = L.BagsSize, path = "bags.size", min = 28, max = 56, step = 2 },
		{ type = "range", label = L.BagsPerRow, path = "bags.perRow", min = 6, max = 20 },
		{ type = "toggle", label = L.BagsQuality, path = "bags.quality" },
		{ type = "toggle", label = L.BagsItemLevel, path = "bags.itemLevel" },
	}
end

function BG:OnLoad()
	E, G = EldanUI_Shared, EldanUI_Shared.Gui
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	for name, v in pairs(Item.CodeEnumItemQuality or {}) do
		tQualityRank[v] = QUALITY_RANK[name]
	end
	self.windows = {}
	E:RegisterDefaults("bags", { size = 40, perRow = 10, sort = false, quality = true, itemLevel = true })
	E:RegisterOptions("bags", L.BagsSettings, 80, Options())
	E:On("ProfileChanged", function() self:Rebuild() end)
	E:On("ThemeChanged", function() self:Rebuild() end)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^bags%.") then self:Rebuild() end
	end)
	for _, ev in ipairs({ "ToggleInventory", "InterfaceMenu_ToggleInventory" }) do
		Apollo.RegisterEventHandler(ev, "Toggle", self)
	end
	Apollo.RegisterEventHandler("ShowInventory", "OnShowInventory", self)
	Apollo.RegisterEventHandler("GuildBank_ShowPersonalInventory", "OnShowInventory", self)
	Apollo.RegisterEventHandler("InvokeVendorWindow", "OnVendor", self)
	Apollo.RegisterEventHandler("CloseVendorWindow", "OnVendorClosed", self)
	Apollo.RegisterEventHandler("ShowBank", "OnShowBank", self)
	Apollo.RegisterEventHandler("ToggleBank", "OnShowBank", self)
	Apollo.RegisterEventHandler("HideBank", "OnHideBank", self)
	for _, ev in ipairs({ "UpdateInventory", "PlayerEquippedItemChanged", "ItemModified", "PlayerCurrencyChanged" }) do
		Apollo.RegisterEventHandler(ev, "OnUpdate", self)
	end
	Apollo.RegisterEventHandler("GenericEvent_SplitItemStack", "OnSplitItemStack", self)
	Apollo.RegisterEventHandler("InterfaceMenuListHasLoaded", "OnInterfaceMenuListHasLoaded", self)
	self:OnInterfaceMenuListHasLoaded()
	self:OnSalvageLoad()
end

function BG:OnShowInventory() self:Open("bags") end

Apollo.RegisterAddon(BG, false, "", { "EldanUI" })
