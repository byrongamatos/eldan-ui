-- Eldan UI panels: ElvUI-style bottom-left and bottom-right panels, each with a strip of data texts
-- (durability, credits, FPS / latency / time, XP and path, friends, guild, bags), the menu button that
-- replaces InterfaceMenuList (other addons list their windows in it with InterfaceMenuList_NewAddOn),
-- and the data bars that replace XPBar: XP with rested XP (Elder Points after the level cap), path XP
-- and the reputation last changed. Every panel and bar is a mover (/eui move).

local P = {}
local E, G, L, T

local STRINGS = {
	Panels = "Panels and data texts", PanelLeft = "Left panel", PanelRight = "Right panel",
	ShowPanel = "Show", Backdrop = "Backdrop", Width = "Width", Height = "Height", Slot = "Data text %d",
	DataBars = "Data bars", BarXp = "XP bar", BarPath = "Path bar", BarRep = "Reputation bar", BarHeight = "Bar height",
	Clock24 = "24-hour clock", Menu = "Menu", MenuOptions = "Game options", MenuStore = "Store", MenuKey = "Key: %s",
	DtNone = "(empty)", DtDurability = "Durability", DtCredits = "Credits", DtSystem = "FPS, latency and time",
	DtProgress = "XP and path", DtFriends = "Friends", DtGuild = "Guild", DtBags = "Bags",
	Durability = "Dur %s", DurabilityAll = "All equipped items are fully repaired.",
	Fps = "%d fps", Ms = "%d ms", Friends = "Friends: %d", Guild = "Guild: %d", NoGuild = "No guild", Bags = "Bags: %d/%d",
	NobodyOnline = "Nobody online.", ClickToWhisper = "Click for a list to whisper from.",
	Xp = "XP %s", Ep = "Gems %d", Path = "Path %s", PathMax = "Path max",
	XpTip = "Level %d\nXP: %s / %s (%s)\nRested: %s", EpTip = "Elder Points today: %s / %s\nRested: %s\nElder Gems: %d",
	PathTip = "Path level %d\nPath XP: %s / %s", RepTip = "%s\n%s: %s", NoRep = "No reputation change yet.",
	CurrencyTip = "%s: %s",
	CurrencyElderGems = "Elder Gems", CurrencyRenown = "Renown", CurrencyPrestige = "Prestige", CurrencyGlory = "Glory",
	CurrencyCraftingVouchers = "Crafting Vouchers",
}

-- Currencies shown under the credits (Money.CodeEnumCurrencyType names; labels in STRINGS as Currency<name>).
local CURRENCIES = { { "ElderGems" }, { "Renown" }, { "Prestige" }, { "Glory" }, { "CraftingVouchers" } }
local LEVEL_CAP = 50 -- ponytail: the retail cap; read it from the client if Bezgelor ever changes it
local STRIP = 22

local function Cfg() return E.db.profile.panels end
local function Player() return GameLib.GetPlayerUnit() end

local function Currency(strName)
	local e = Money.CodeEnumCurrencyType[strName]
	local m = e and GameLib.GetPlayerCurrency(e)
	return m and m:GetAmount() or 0
end

-- Each data text: text() for the strip, tip() for its tooltip, click(wnd) optional; open() optional: a left click
-- opens a window and the right click does click(wnd).
local DT = {}
P.DT = DT

DT.durability = {
	label = "DtDurability",
	text = function()
		local unit = Player()
		local nLow = 1
		for _, item in ipairs(unit and unit:GetEquippedItems() or {}) do
			local nMax = item:GetMaxDurability() or 0
			if nMax > 0 then nLow = math.min(nLow, (item:GetDurability() or 0) / nMax) end
		end
		return string.format(L.Durability, T.Percent(nLow, 1))
	end,
	tip = function()
		local lines = {}
		local unit = Player()
		for _, item in ipairs(unit and unit:GetEquippedItems() or {}) do
			local nMax = item:GetMaxDurability() or 0
			if nMax > 0 and (item:GetDurability() or 0) < nMax then
				lines[#lines + 1] = item:GetName() .. ": " .. T.Percent(item:GetDurability(), nMax)
			end
		end
		return #lines > 0 and table.concat(lines, "\n") or L.DurabilityAll
	end,
}

DT.credits = {
	label = "DtCredits",
	text = function() return T.Money(Currency("Credits")) end,
	tip = function()
		local lines = {}
		for _, c in ipairs(CURRENCIES) do
			lines[#lines + 1] = string.format(L.CurrencyTip, L["Currency" .. c[1]], Currency(c[1]))
		end
		return table.concat(lines, "\n")
	end,
}

DT.system = {
	label = "DtSystem",
	text = function()
		local t = GameLib.GetLocalTime() or {}
		local h, m = t.nHour or 0, t.nMinute or 0
		local strTime = T.Clock(h, m, Cfg().clock24)
		return string.format(L.Fps, GameLib.GetFrameRate() or 0) .. "  " .. string.format(L.Ms, GameLib.GetLatency() or 0) .. "  " .. strTime
	end,
}

-- XP in the current level (or today's Elder Points at the cap) and path XP in the current path level.
local function XpState()
	if (GameLib.GetPlayerLevel() or 0) >= LEVEL_CAP then
		return { ep = true, cur = GetPeriodicElderPoints() or 0, max = GameLib.ElderPointsDailyMax or 0, rest = GetRestXp() or 0 }
	end
	local nBase = GetXpToCurrentLevel() or 0
	return { cur = (GetXp() or 0) - nBase, max = GetXpToNextLevel() or 0, rest = GetRestXp() or 0 }
end

local function PathState()
	local nLevel = PlayerPathLib.GetPathLevel() or 0
	local nLow = PlayerPathLib.GetPathXPAtLevel(nLevel) or 0
	local nHigh = PlayerPathLib.GetPathXPAtLevel(nLevel + 1) or 0
	return { level = nLevel, xp = PlayerPathLib.GetPathXP() or 0, low = nLow, high = nHigh }
end

local function PathText(p)
	if p.high <= p.low then return L.PathMax end
	return string.format(L.Path, T.Percent(p.xp - p.low, p.high - p.low))
end

local function XpTip(x)
	if x.ep then
		return string.format(L.EpTip, T.Short(x.cur), T.Short(x.max), T.Short(x.rest), Currency("ElderGems"))
	end
	return string.format(L.XpTip, GameLib.GetPlayerLevel() or 0, T.Short(x.cur), T.Short(x.max), T.Percent(x.cur, x.max), T.Short(x.rest))
end

local function PathTip(p)
	return string.format(L.PathTip, p.level, T.Short(p.xp - p.low), T.Short(math.max(0, p.high - p.low)))
end

DT.progress = {
	label = "DtProgress",
	text = function()
		local x = XpState()
		local strXp = x.ep and string.format(L.Ep, Currency("ElderGems")) or string.format(L.Xp, T.Percent(x.cur, x.max))
		return strXp .. "  " .. PathText(PathState())
	end,
	tip = function() return XpTip(XpState()) .. "\n\n" .. PathTip(PathState()) end,
}

-- Names online, for the friends and guild lists.
local function OnlineFriends()
	local names = {}
	for _, f in ipairs(FriendshipLib.GetList() or {}) do
		if f.bFriend and f.fLastOnline == 0 then names[#names + 1] = f.strCharacterName end
	end
	table.sort(names)
	return names
end

local function MyGuild()
	for _, guild in ipairs(GuildLib.GetGuilds() or {}) do
		if guild:GetType() == GuildLib.GuildType_Guild then return guild end
	end
end

local function OnlineGuild()
	local names = {}
	for _, m in ipairs(P.roster or {}) do
		if m.fLastOnline == 0 and m.strName then names[#names + 1] = m.strName end
	end
	table.sort(names)
	return names
end

local function NameList(names)
	return #names > 0 and table.concat(names, "\n") .. "\n\n" .. L.ClickToWhisper or L.NobodyOnline
end

local function Whisper(strName) Event_FireGenericEvent("GenericEvent_ChatLogWhisper", strName) end

DT.friends = {
	label = "DtFriends",
	text = function() return string.format(L.Friends, #OnlineFriends()) end,
	tip = function() return NameList(OnlineFriends()) end,
	click = function(wnd) P:ShowList(wnd, OnlineFriends(), Whisper) end,
	open = function() Event_FireGenericEvent("GenericEvent_OpenFriendsPanel") end,
}

DT.guild = {
	label = "DtGuild",
	text = function()
		local guild = MyGuild()
		return guild and string.format(L.Guild, guild:GetOnlineMemberCount() or 0) or L.NoGuild
	end,
	tip = function()
		local guild = MyGuild()
		if not guild then return L.NoGuild end
		guild:RequestMembers() -- the roster comes back in GuildRoster
		return guild:GetName() .. "\n\n" .. NameList(OnlineGuild())
	end,
	click = function(wnd) P:ShowList(wnd, OnlineGuild(), Whisper) end,
	open = function() Event_FireGenericEvent("GenericEvent_OpenGuildPanel") end,
}

DT.bags = {
	label = "DtBags",
	text = function()
		local nTotal = GameLib.GetTotalInventorySlots() or 0
		return string.format(L.Bags, nTotal - (GameLib.GetEmptyInventorySlots() or 0), nTotal)
	end,
}

P.dtOrder = { "durability", "credits", "system", "progress", "friends", "guild", "bags" }

-- Panel layout ---------------------------------------------------------------------------------

-- A click on a data text: left opens its window (else its click), right its click when the left opens a window.
function P.Click(dt, wnd, eButton)
	local M = GameLib.CodeEnumInputMouse
	if eButton == M.Left then
		if dt.open then dt.open() elseif dt.click then dt.click(wnd) end
	elseif eButton == M.Right and dt.open and dt.click then
		dt.click(wnd)
	end
end

local function PanelDefault(strSide)
	return function()
		local c = Cfg()[strSide]
		local h = c.backdrop and c.height or STRIP
		if strSide == "left" then return { 0, 1, 0, 1, 8, -8 - h, 8 + c.width, -8 } end
		return { 1, 1, 1, 1, -8 - c.width, -8 - h, -8, -8 }
	end
end

-- Data bars sit on top of their panel by default: XP (and reputation above it) on the left, path on the right.
local function BarDefault(strKey)
	return function()
		local c, h = Cfg(), Cfg().barHeight
		local a = E:MoverAnchor(strKey == "pathbar" and "panelRight" or "panelLeft")
		local nTop = a[6] - 3 - h
		if strKey == "repbar" then nTop = nTop - h - 3 end
		return { a[1], a[2], a[3], a[2], a[5], nTop, a[7], nTop + h }
	end
end

function P:BuildPanel(strSide, theme)
	local c = Cfg()[strSide]
	local strKey = strSide == "left" and "panelLeft" or "panelRight"
	local slots, children = {}, {}
	local nMenu = strSide == "left" and 50 or 0
	local nSlots = #c.slots
	if c.backdrop then
		children[#children + 1] = theme.skin.border and G.Window("Backdrop", { 0, 0, 1, 1, 0, 0, 0, -STRIP - 2 }, theme, {}, { IgnoreMouse = true })
			or G.Flat("Backdrop", { 0, 0, 1, 1, 0, 0, 0, -STRIP - 2 }, theme.bg)
	end
	local strip = G.Window("Strip", { 0, 1, 1, 1, 0, -STRIP, 0, 0 }, theme, {}, nil, { small = true })
	local stripFill = strip.children[#strip.children]
	children[#children + 1] = strip
	if nMenu > 0 then
		local menu = G.Button("Menu", { 0, 0, 0, 1, 0, 0, nMenu, 0 }, L.Menu, theme, function(wnd) self:ShowMenu(wnd) end)
		table.insert(stripFill.children, menu)
	end
	for i, strId in ipairs(c.slots) do
		local fFrom, fTo = (i - 1) / nSlots, i / nSlots
		local nL, nR = i == 1 and nMenu or 0, 0
		local dt = DT[strId]
		local slot = { name = "Slot" .. i, anchor = { fFrom, 0, fTo, 1, nL, 0, nR, 0 }, attrs = { IgnoreMouse = not dt }, children = {
			G.Text("Text", G.Fill(2), "", { center = true, color = theme.text }),
		} }
		if dt then
			slot.on = {
				MouseEnter = function(wnd, wndControl)
					if wnd == wndControl and dt.tip then wnd:SetTooltip(dt.tip()) end
				end,
				MouseButtonUp = function(wnd, wndControl, eButton)
					if wnd == wndControl then P.Click(dt, wnd, eButton) end
				end,
			}
		end
		table.insert(stripFill.children, slot)
		slots[i] = strId
	end
	local wnd = G.Create({ name = "EldanUIPanel_" .. strSide, anchor = PanelDefault(strSide)(), attrs = { IgnoreMouse = true }, children = children }, nil)
	E:RegisterMover(strKey, wnd, L[strSide == "left" and "PanelLeft" or "PanelRight"], PanelDefault(strSide))
	return { wnd = wnd, slots = slots }
end

function P:BuildBar(strKey, strLabel, theme)
	local spec = G.Flat("EldanUIBar_" .. strKey, BarDefault(strKey)(), theme.edge, {
		G.Flat("Bg", G.Fill(1), E.Media.bars.empty, {
			G.Flat("Rest", { 0, 0, 0, 1, 0, 0, 0, 0 }, "604d7ff2"),
			G.FillBar("Fill", { 0, 0, 0, 1, 0, 0, 0, 0 }, theme.accent, theme.skin, 8),
		}),
	})
	spec.attrs.IgnoreMouse = false
	spec.on = { MouseEnter = function(wnd, wndControl)
		if wnd == wndControl and self.barTips[strKey] then wnd:SetTooltip(self.barTips[strKey]()) end
	end }
	local wnd = G.Create(spec, nil)
	E:RegisterMover(strKey, wnd, L[strLabel], BarDefault(strKey))
	return wnd
end

local function SetFill(wnd, strName, f)
	local fill = G.Find(wnd, strName)
	if fill then G.SetFill(fill, math.max(0, math.min(1, f))) end
end

-- The reputation last changed (ReputationChanged), with its level band from GameLib.GetReputationLevels.
local function RepState()
	if not P.repName then return nil end
	for _, r in ipairs(GameLib.GetReputationInfo() or {}) do
		if r.strName == P.repName then
			local band = (GameLib.GetReputationLevels() or {})[r.nLevel] or {}
			return { name = r.strName, cur = r.nCurrent or 0, level = band.strName or "", low = band.nMin, high = band.nMax }
		end
	end
end

P.barTips = {
	xpbar = function() return XpTip(XpState()) end,
	pathbar = function() return PathTip(PathState()) end,
	repbar = function()
		local r = RepState()
		return r and string.format(L.RepTip, r.name, r.level, T.Short(r.cur)) or L.NoRep
	end,
}

function P:UpdateBars()
	local b = self.bars
	if b.xpbar then
		local x = XpState()
		SetFill(b.xpbar, "Fill", T.Fraction(x.cur, 0, x.max))
		SetFill(b.xpbar, "Rest", T.Fraction(x.cur + x.rest, 0, x.max))
	end
	if b.pathbar then
		local p = PathState()
		SetFill(b.pathbar, "Fill", p.high > p.low and T.Fraction(p.xp, p.low, p.high) or 1)
	end
	if b.repbar then
		local r = RepState()
		b.repbar:Show(r ~= nil)
		if r then SetFill(b.repbar, "Fill", r.low and T.Fraction(r.cur, r.low, r.high) or 1) end
	end
end

function P:UpdateTexts()
	for _, panel in pairs(self.panels) do
		for i, strId in ipairs(panel.slots) do
			local dt = DT[strId]
			local wnd = G.Find(panel.wnd, "Slot" .. i)
			if dt and wnd then
				local ok, text = pcall(dt.text)
				wnd:FindChild("Text"):SetText(ok and text or "?")
			end
		end
	end
end

function P:OnTimer()
	if not Player() then return end
	self:UpdateTexts()
	self:UpdateBars()
end

-- Popups: the menu and the friends / guild lists, a column of buttons above the clicked window. -----

function P:ClosePopup()
	if self.popup and self.popup:IsValid() then self.popup:Destroy() end
	self.popup = nil
end

-- rows: { {label, fn, tooltip}, ... } shown above `wndFrom` (left edges lined up).
function P:ShowPopup(wndFrom, rows)
	local bWasOpen = self.popup ~= nil and self.popupFrom == wndFrom
	self:ClosePopup()
	if bWasOpen or #rows == 0 then return end
	local theme = E:Theme()
	local nRow, nWidth = 20, 180
	local children = {}
	for i, row in ipairs(rows) do
		local btn = G.Button("Row" .. i, G.Box(2, 2 + (i - 1) * nRow, nWidth - 4, nRow - 2), row[1], theme, function()
			self:ClosePopup()
			row[2]()
		end)
		btn.attrs.Tooltip = row[3] or ""
		children[#children + 1] = btn
	end
	local nH = #rows * nRow + 4
	local x, y = self:ScreenPos(wndFrom)
	self.popup = G.Create(G.Window("EldanUIPopup", G.Box(x, y - nH - 2, nWidth, nH), theme, children), nil)
	self.popupFrom = wndFrom
end

-- The top left of `wnd` on screen, in UI units.
function P:ScreenPos(wnd)
	local x, y = 0, 0
	while wnd do
		local l, t = wnd:GetAnchorOffsets()
		local pl, pt = wnd:GetAnchorPoints()
		local parent = wnd:GetParent()
		local nW, nH
		if parent then
			nW, nH = parent:GetWidth(), parent:GetHeight()
		else
			local d = Apollo.GetDisplaySize() -- in UI units already (nRawWidth is the screen's)
			nW, nH = d.nWidth, d.nHeight
		end
		x, y = x + l + pl * nW, y + t + pt * nH
		wnd = parent
	end
	return x, y
end

function P:ShowList(wndFrom, names, fn)
	local rows = {}
	for _, strName in ipairs(names) do rows[#rows + 1] = { strName, function() fn(strName) end } end
	self:ShowPopup(wndFrom, rows)
end

-- The key bound to a Menu entry's binding (its second parameter, as the stock menu reads it), or nil when it has
-- none or it is unbound.
function P.Key(strBinding)
	if type(strBinding) ~= "string" or strBinding == "" then return nil end
	local strKey = GameLib.GetKeyBinding(strBinding)
	if not strKey or strKey == "" or strKey == Apollo.GetString("HUDAlert_Unbound") then return nil end
	return strKey
end

function P:ShowMenu(wndFrom)
	local names = {}
	for strName in pairs(self.menu) do names[#names + 1] = strName end
	table.sort(names)
	local rows = {}
	for _, strName in ipairs(names) do
		local entry, alert = self.menu[strName], self.alerts[strName]
		local strLabel = strName
		if alert and alert[1] and (alert[3] or 0) > 0 then strLabel = strLabel .. " (" .. alert[3] .. ")" end
		local strKey = P.Key(entry[2])
		rows[#rows + 1] = { strLabel, function() Event_FireGenericEvent(entry[1]) end, strKey and string.format(L.MenuKey, strKey) }
	end
	rows[#rows + 1] = { L.MenuOptions, function() InvokeOptionsScreen() end }
	rows[#rows + 1] = { L.MenuStore, function() GameLib.OpenStore() end }
	self:ShowPopup(wndFrom, rows)
end

-- InterfaceMenuList_NewAddOn(name, {toggleEvent, keybind, icon}) and _AlertAddOn(name, {show, text, count}).
function P:OnNewAddon(strName, tParams)
	if type(strName) == "string" and type(tParams) == "table" and tParams[1] then self.menu[strName] = tParams end
end

function P:OnAlertAddon(strName, tParams)
	if type(strName) ~= "string" or type(tParams) ~= "table" then return end
	self.alerts[strName] = tParams
	local bAny = false
	for _, a in pairs(self.alerts) do if a[1] then bAny = true end end
	local menu = self.panels.left and G.Find(self.panels.left.wnd, "Menu")
	if menu then G.SetEdge(menu, bAny and E:Theme().accent or E:Theme().edge) end
end

function P:OnGuildRoster(guild, tRoster)
	if guild and guild:GetType() == GuildLib.GuildType_Guild then self.roster = tRoster end
end

function P:OnReputationChanged(strName)
	if type(strName) == "string" then self.repName = strName end
	self:UpdateBars()
end

-- Build ------------------------------------------------------------------------------------------

function P:Destroy()
	self:ClosePopup()
	for _, panel in pairs(self.panels or {}) do if panel.wnd:IsValid() then panel.wnd:Destroy() end end
	for _, wnd in pairs(self.bars or {}) do if wnd:IsValid() then wnd:Destroy() end end
	self.panels, self.bars = {}, {}
end

function P:Build()
	self:Destroy()
	local theme, c = E:Theme(), Cfg()
	for _, strSide in ipairs({ "left", "right" }) do
		if c[strSide].enabled then self.panels[strSide] = self:BuildPanel(strSide, theme) end
	end
	for _, b in ipairs({ { "xpbar", "BarXp", "xp" }, { "pathbar", "BarPath", "path" }, { "repbar", "BarRep", "rep" } }) do
		if c[b[3]] then self.bars[b[1]] = self:BuildBar(b[1], b[2], theme) end
	end
	self:OnTimer()
end

local function Options()
	local dts = { { "none", L.DtNone } }
	for _, strId in ipairs(P.dtOrder) do dts[#dts + 1] = { strId, L[DT[strId].label] } end
	local opts = {}
	for _, strSide in ipairs({ "left", "right" }) do
		local p = "panels." .. strSide .. "."
		opts[#opts + 1] = { type = "header", label = L[strSide == "left" and "PanelLeft" or "PanelRight"] }
		opts[#opts + 1] = { type = "toggle", label = L.ShowPanel, path = p .. "enabled" }
		opts[#opts + 1] = { type = "toggle", label = L.Backdrop, path = p .. "backdrop" }
		opts[#opts + 1] = { type = "range", label = L.Width, path = p .. "width", min = 200, max = 800, step = 10 }
		opts[#opts + 1] = { type = "range", label = L.Height, path = p .. "height", min = STRIP, max = 500, step = 10 }
		for i = 1, 3 do
			opts[#opts + 1] = { type = "select", label = string.format(L.Slot, i), path = p .. "slots." .. i, values = dts }
		end
	end
	opts[#opts + 1] = { type = "toggle", label = L.Clock24, path = "panels.clock24" }
	opts[#opts + 1] = { type = "header", label = L.DataBars }
	opts[#opts + 1] = { type = "toggle", label = L.BarXp, path = "panels.xp" }
	opts[#opts + 1] = { type = "toggle", label = L.BarPath, path = "panels.path" }
	opts[#opts + 1] = { type = "toggle", label = L.BarRep, path = "panels.rep" }
	opts[#opts + 1] = { type = "range", label = L.BarHeight, path = "panels.barHeight", min = 4, max = 20 }
	return opts
end

function P:OnLoad()
	E, G, T = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.Tags
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.panels, self.bars, self.menu, self.alerts = {}, {}, {}, {}
	-- Backdrops start off: windows can only be brought to the front, so a backdrop would cover the stock
	-- chat in its corner. The Chat module docks into the left one.
	E:RegisterDefaults("panels", {
		left = { enabled = true, backdrop = false, width = 420, height = 200, slots = { "friends", "guild", "progress" } },
		right = { enabled = true, backdrop = false, width = 420, height = 200, slots = { "durability", "credits", "system" } },
		clock24 = true, xp = true, path = true, rep = true, barHeight = 8,
	})
	E:RegisterOptions("panels", L.Panels, 30, Options())
	Apollo.RegisterEventHandler("InterfaceMenuList_NewAddOn", "OnNewAddon", self)
	Apollo.RegisterEventHandler("InterfaceMenuList_AlertAddOn", "OnAlertAddon", self)
	Apollo.RegisterEventHandler("GuildRoster", "OnGuildRoster", self)
	Apollo.RegisterEventHandler("ReputationChanged", "OnReputationChanged", self)
	self:Build()
	E:On("ProfileChanged", function() self:Build() end)
	E:On("ThemeChanged", function() self:Build() end)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^panels%.") then self:Build() end
	end)
	self.timer = ApolloTimer.Create(1.0, true, "OnTimer", self)
	-- Addons that loaded before us list their windows again.
	Event_FireGenericEvent("InterfaceMenuListHasLoaded")
end

Apollo.RegisterAddon(P, false, "", { "EldanUI" })
