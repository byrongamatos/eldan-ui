-- Eldan UI vendor: buy, sell, buyback and repair in one window. Click a row to buy, sell, buy back or repair
-- it (shift-click buys five). Repair all and sell junk are buttons, and both can run by themselves when a
-- vendor opens. In a guild whose rank may repair from the guild bank, the guild can pay for repair all.
-- The bag window opens next to it (EldanUI_Bags listens for the vendor too).

local W = EldanUI_Windows
local V = { key = "vendor", defaults = { autoRepair = true, autoJunk = false } }
W.parts[#W.parts + 1] = V
local E, G, L

local STRINGS = {
	VendorBuy = "Buy", VendorSell = "Sell", VendorBuyback = "Buyback", VendorRepair = "Repair",
	VendorRepairAll = "Repair all", VendorJunk = "Sell junk", VendorGuildRepair = "Guild repairs all",
	VendorGuildFunds = "Your guild can pay %s more for repairs today.", VendorEmpty = "Nothing here.",
	VendorAutoRepair = "Repair all when a vendor opens", VendorAutoJunk = "Sell junk when a vendor opens",
	VendorHintBuy = "Click to buy. Shift-click buys five.", VendorHintSell = "Click to sell the whole stack.",
	VendorHintBuyback = "Click to buy back.", VendorHintRepair = "Click to repair one item.",
	VendorStack = "x%d", VendorStock = "%d left", VendorTitle = "Vendor", WindowsVendor = "Vendor",
}

local TABS = { "Buy", "Sell", "Buyback", "Repair" }
local WIDTH, HEIGHT, ROW = 420, 540, 34

local function Cfg() return E.db.profile.windows.vendor end

-- A price table (tPriceInfo) or a Money object as currency type and amount.
local function Amount(n)
	if type(n) == "number" then return n end
	return n and n.GetAmount and n:GetAmount() or 0
end
local function Price(t)
	local p = t and t.tPriceInfo
	if not p then return nil, 0 end
	return p.eCurrencyType1, Amount(p.nAmount1)
end
local function MoneyPrice(mon)
	if not mon then return nil, 0 end
	return mon.GetMoneyType and mon:GetMoneyType() or nil, Amount(mon)
end

local function Credits() return Amount(GameLib.GetPlayerCurrency()) end

-- The rows of a tab: { item, name, sub, currency, amount, dim, act = function(bShift) }.
function V:Rows(tab)
	local u, rows = self.unit, {}
	if not (u and u:IsValid()) then return rows end
	if tab == "Buy" then
		for _, t in ipairs(u:GetVendorItems() or {}) do
			local cur, n = Price(t)
			local sub = (t.nStackSize or 1) > 1 and string.format(L.VendorStack, t.nStackSize) or ""
			if (t.nStockCount or 0) > 0 then sub = sub .. (sub ~= "" and "  " or "") .. string.format(L.VendorStock, t.nStockCount) end
			local bDim = t.bMeetsPrereq == false or (t.bFutureStock and (t.nStockCount or 0) == 0)
			rows[#rows + 1] = { item = t.itemData, name = t.strName or (t.itemData and t.itemData:GetName()), sub = sub,
				cur = cur, n = n, dim = bDim,
				act = function(bShift) if not bDim then BuyItemFromVendor(t.idUnique, bShift and 5 or 1) end end }
		end
	elseif tab == "Sell" then
		for _, t in ipairs(GameLib.GetPlayerUnit():GetInventoryItems() or {}) do
			local item = t.itemInBag
			local mon = item and item:GetSellPrice()
			local cur, n = MoneyPrice(mon)
			if n > 0 then
				local nCount = item:GetStackCount() or 1
				rows[#rows + 1] = { item = item, name = item:GetName(), sub = nCount > 1 and string.format(L.VendorStack, nCount) or "",
					cur = cur, n = n * nCount, act = function() SellItemToVendorById(item:GetInventoryId(), nCount) end }
			end
		end
		-- Junk (the lowest quality) first.
		table.sort(rows, function(a, b)
			local qa, qb = a.item:GetItemQuality() or 0, b.item:GetItemQuality() or 0
			if qa ~= qb then return qa < qb end
			return (a.name or "") < (b.name or "")
		end)
	elseif tab == "Buyback" then
		for _, t in ipairs(u:GetBuybackItems() or {}) do
			local cur, n = Price(t)
			rows[#rows + 1] = { item = t.itemData, name = t.itemData and t.itemData:GetName(),
				sub = (t.nStackSize or 1) > 1 and string.format(L.VendorStack, t.nStackSize) or "",
				cur = cur, n = n, act = function() BuybackItemFromVendor(t.idUnique) end }
		end
	elseif tab == "Repair" then
		for _, t in ipairs(u:GetRepairableItems() or {}) do
			local cur, n = Price(t)
			local item = t.itemData
			local nMax = item and item:GetMaxDurability() or 0
			local sub = nMax > 0 and string.format("%d%%", math.floor((item:GetDurability() or 0) / nMax * 100)) or ""
			rows[#rows + 1] = { item = item, name = t.strName or (item and item:GetName()), sub = sub,
				cur = cur, n = n, act = function() RepairItemVendor(t.idLocation) end }
		end
	end
	return rows
end

local function Cash(name, anchor, theme)
	return { class = "CashWindow", name = name, anchor = anchor, attrs = {
		Font = E.Media.fontBold, TextColor = theme.text, DT_RIGHT = true, DT_VCENTER = true, IgnoreMouse = true,
	} }
end

function V:Build()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	local theme = E:Theme()
	local kids = {
		G.Text("Title", { 0, 0, 1, 0, 10, 4, -200, 26 }, "", { font = E.Media.fontHeader, color = theme.accent }),
		Cash("Cash", { 1, 0, 1, 0, -200, 6, -36, 24 }, theme),
		G.Button("Close", { 1, 0, 1, 0, -28, 4, -6, 24 }, "x", theme, function(w) w:GetParent():GetParent():Close() end),
		{ name = "List", anchor = { 0, 0, 1, 1, 8, 62, -8, -100 }, attrs = { VScroll = true, IgnoreMouse = false } },
		G.Text("Hint", { 0, 1, 1, 1, 10, -96, -10, -76 }, "", { color = theme.textDim }),
		G.Toggle("AutoRepair", { 0, 1, 0.6, 1, 10, -72, 0, -52 }, L.VendorAutoRepair, theme, Cfg().autoRepair,
			function(b) Cfg().autoRepair = b end),
		G.Toggle("AutoJunk", { 0, 1, 0.6, 1, 10, -48, 0, -28 }, L.VendorAutoJunk, theme, Cfg().autoJunk,
			function(b) Cfg().autoJunk = b end),
		G.Button("Junk", { 0.6, 1, 1, 1, 6, -72, -10, -50 }, L.VendorJunk, theme, function() SellJunkToVendor() end),
		G.Button("RepairAll", { 0.6, 1, 1, 1, 6, -46, -10, -24 }, L.VendorRepairAll, theme, function() RepairAllItemsVendor() end),
		G.Button("GuildRepair", { 0.6, 1, 1, 1, 6, -72, -10, -50 }, L.VendorGuildRepair, theme, function()
			if self.guild then self.guild:RepairAllItemsVendor() end
		end),
		Cash("RepairCost", { 0, 1, 1, 1, 10, -22, -10, -4 }, theme),
	}
	local w = (WIDTH - 16) / #TABS
	for i, tab in ipairs(TABS) do
		kids[#kids + 1] = G.Button("Tab" .. tab, { 0, 0, 0, 0, 8 + (i - 1) * w, 32, 8 + i * w - 4, 56 }, L["Vendor" .. tab], theme,
			function() self.tab = tab self:Fill(true) end)
	end
	-- Left of the screen centre: the group frames sit on the left edge, the bags on the right.
	local spec = G.Window("EldanVendor", { 0.5, 0.5, 0.5, 0.5, -WIDTH - 60, -HEIGHT / 2, -60, HEIGHT / 2 }, theme, kids,
		{ Moveable = true, Escapable = true })
	spec.on = { WindowClosed = function(wnd, wndControl)
		if wnd ~= wndControl then return end
		self.wnd = nil
		wnd:Destroy()
		if self.unit then self.unit = nil Event_CancelVending() end
	end }
	self.wnd = G.Create(spec, nil)
end

-- Your guild, when your rank may repair from its bank, and what it can still pay today: the rank's daily
-- repair limit less what was used, at most the bank's money.
local function MoneyText(n)
	local mon = Money.new()
	mon:SetAmount(n)
	return mon:GetMoneyString(true)
end

local function GuildRepair()
	for _, guild in ipairs(GuildLib.GetGuilds() or {}) do
		if guild:GetType() == GuildLib.GuildType_Guild then
			local rank = (guild:GetRanks() or {})[guild:GetMyRank()]
			local nLimit = Amount(rank and rank.monBankRepairLimit)
			-- A negative limit means no limit (the server's -1 for the leader's rank).
			local nLeft = nLimit < 0 and math.huge or nLimit - Amount(guild:GetBankMoneyRepairToday())
			local nFunds = math.min(Amount(guild:GetMoney()), nLeft)
			if nFunds > 0 then return guild, nFunds end
		end
	end
end

function V:Fill(bTop)
	local wnd = self.wnd
	if not (wnd and wnd:IsValid()) then return end
	local theme = E:Theme()
	local bRepair = self.unit and IsRepairVendor(self.unit)
	if self.tab == "Repair" and not bRepair then self.tab = "Buy" end
	for _, tab in ipairs(TABS) do
		local btn = G.Find(wnd, "Tab" .. tab)
		btn:Show(tab ~= "Repair" or bRepair)
		G.Find(btn, "Label"):SetTextColor(tab == self.tab and theme.accent or theme.text)
	end
	G.Find(wnd, "Title"):SetText(self.unit and self.unit:GetName() or L.VendorTitle)
	G.Find(wnd, "Cash"):SetAmount(GameLib.GetPlayerCurrency(), true)
	local wndHint = G.Find(wnd, "Hint")
	wndHint:SetText(L["VendorHint" .. self.tab])
	wndHint:SetTextColor(theme.textDim)
	local nRepair = Amount(GameLib.GetRepairAllCost())
	G.Find(wnd, "RepairAll"):Show(bRepair)
	-- On the Repair tab the guild's button takes the place of Sell junk.
	local guild, nFunds = nil, 0
	if bRepair and self.tab == "Repair" and nRepair > 0 then guild, nFunds = GuildRepair() end
	local wndGuild = G.Find(wnd, "GuildRepair")
	wndGuild:Show(guild ~= nil)
	G.Find(wnd, "Junk"):Show(guild == nil)
	if guild then
		self.guild = guild
		wndGuild:SetTooltip(string.format(L.VendorGuildFunds, MoneyText(nFunds)))
	end
	local wndCost = G.Find(wnd, "RepairCost")
	wndCost:Show(bRepair and nRepair > 0)
	wndCost:SetAmount(nRepair, true)

	local wndList = G.Find(wnd, "List")
	local nScroll = bTop and 0 or wndList:GetVScrollPos()
	wndList:DestroyChildren()
	local rows = self:Rows(self.tab)
	for i, r in ipairs(rows) do
		local color = r.dim and theme.textDim or (r.item and E:QualityColor(r.item:GetItemQuality())) or theme.text
		local row = G.Button("Row" .. i, { 0, 0, 1, 0, 0, (i - 1) * ROW, -4, i * ROW - 2 }, "", theme,
			function() r.act(Apollo.IsShiftKeyDown()) end)
		row.children[1].children = {
			{ name = "Icon", anchor = G.Box(2, 2, ROW - 6, ROW - 6), attrs = { Sprite = r.item and r.item:GetIcon() or "", Picture = true, IgnoreMouse = true } },
			G.Text("Name", { 0, 0, 1, 0.6, ROW + 2, 1, -110, 0 }, r.name or "", { color = color }),
			G.Text("Sub", { 0, 0.55, 1, 1, ROW + 2, 0, -110, -1 }, r.sub or "", { color = theme.textDim }),
			Cash("Price", { 1, 0, 1, 1, -110, 0, -6, 0 }, theme),
		}
		row.on.GenerateTooltip = function(w, wndControl)
			if w == wndControl and r.item then
				Tooltip.GetItemTooltipForm(self, w, r.item, { bPrimary = true, bSelling = self.tab == "Sell",
					-- Compare only what you could buy: sold and repaired items are yours already.
					itemCompare = (self.tab == "Buy" or self.tab == "Buyback") and r.item:IsEquippable() and r.item:GetEquippedItemForItemType() or nil })
			end
		end
		local wndRow = G.Create(row, wndList)
		local cash = G.Find(wndRow, "Price")
		if r.cur then cash:SetMoneySystem(r.cur) end
		cash:SetAmount(r.n, true)
	end
	if #rows == 0 then
		G.Create(G.Text("Empty", { 0, 0, 1, 0, 4, 4, -4, 28 }, L.VendorEmpty, { color = theme.textDim }), wndList)
	end
	wndList:SetVScrollPos(nScroll)
end

function V:OnInvokeVendorWindow(unit)
	self.unit = unit
	self.tab = self.tab or "Buy"
	if Cfg().autoJunk then SellJunkToVendor() end
	local nRepair = Amount(GameLib.GetRepairAllCost())
	if Cfg().autoRepair and IsRepairVendor(unit) and nRepair > 0 and nRepair <= Credits() then RepairAllItemsVendor() end
	if not (self.wnd and self.wnd:IsValid()) then self:Build() end
	self:Fill(true)
	self.wnd:ToFront()
end

function V:OnCloseVendorWindow()
	self.unit = nil
	if self.wnd and self.wnd:IsValid() then self.wnd:Close() end
end

-- A refused purchase, sale or repair (no room, too expensive...): the reason in the hint line, in red.
function V:OnGenericError(_, strMessage)
	if not (self.unit and self.wnd and self.wnd:IsValid()) or (strMessage or "") == "" then return end
	local wndHint = G.Find(self.wnd, "Hint")
	wndHint:SetText(strMessage)
	wndHint:SetTextColor("ffe05050")
end

function V:OnChanged()
	if self.unit and self.wnd and self.wnd:IsValid() then self:Fill() end
end

function V:Options()
	return {
		{ type = "header", label = L.WindowsVendor },
		{ type = "toggle", label = L.VendorAutoRepair, path = "windows.vendor.autoRepair" },
		{ type = "toggle", label = L.VendorAutoJunk, path = "windows.vendor.autoJunk" },
	}
end

function V:OnLoad(e)
	E, G, L = e, e.Gui, e.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	Apollo.RegisterEventHandler("InvokeVendorWindow", "OnInvokeVendorWindow", self)
	Apollo.RegisterEventHandler("CloseVendorWindow", "OnCloseVendorWindow", self)
	Apollo.RegisterEventHandler("GenericError", "OnGenericError", self)
	for _, ev in ipairs({ "VendorItemsUpdated", "BuybackItemsUpdated", "UpdateInventory", "ItemDurabilityUpdate", "PlayerCurrencyChanged" }) do
		Apollo.RegisterEventHandler(ev, "OnChanged", self)
	end
	E:On("ThemeChanged", function() if self.wnd and self.wnd:IsValid() then self:Build() self:Fill(true) end end)
end
