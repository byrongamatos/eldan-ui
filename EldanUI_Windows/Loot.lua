-- Eldan UI loot: Need, Greed or Pass on group loot (one row per item, with a timer), small notifications for
-- what you loot, and the roll results in the chat's loot channel. Replaces NeedVsGreed and LootNotificationWindow.

local W = EldanUI_Windows
local LT = { key = "loot", defaults = { toasts = true, toastTime = 6 } }
W.parts[#W.parts + 1] = LT
local E, G, L

local STRINGS = {
	LootRolls = "Loot rolls", LootToasts = "Loot notifications", LootNeed = "Need", LootGreed = "Greed", LootPass = "Pass",
	LootNeedNo = "Your class can't use this; a Need counts as Greed.", LootTime = "%ds",
	LootRolled = "%s rolled %d (%s) for %s", LootWon = "%s won %s (%s)", LootAllPassed = "Everyone passed on %s.",
	LootChose = "%s chose %s for %s", LootShowToasts = "Show what you loot", LootToastTime = "Seconds on screen",
	WindowsLoot = "Loot",
}

local ROLLS, ROLL_H, ROLL_W = 4, 54, 320
local TOASTS, TOAST_H, TOAST_W = 6, 30, 260

local function Cfg() return E.db.profile.windows.loot end

-- Roll events come as one table (itemLoot, strPlayer, bNeed, nRoll) or as separate arguments.
local function RollArgs(a, b, c, d)
	if type(a) == "table" then return a.itemLoot or a.itemWon or a.itemPassed or a.item, a.strPlayer or a.strWinnerName, a.bNeed, a.nRoll end
	return a, b, c, d
end
local function ItemName(item) return item and item.GetName and item:GetName() or "?" end
local function Say(s) Event_FireGenericEvent("GenericEvent_LootChannelMessage", s) end

function LT:Build()
	for _, w in ipairs({ self.wndRolls, self.wndToasts }) do if w and w:IsValid() then w:Destroy() end end
	local theme = E:Theme()
	local rows = {}
	for i = 1, ROLLS do
		local y = (i - 1) * (ROLL_H + 4)
		local function Btn(name, x, label, fn)
			return G.Button(name, { 1, 1, 1, 1, x, -24, x + 60, -4 }, label, theme, function(w) fn(i, w) end)
		end
		local icon = { name = "Icon", anchor = G.Box(6, 6, ROLL_H - 14, ROLL_H - 14), attrs = { Picture = true, IgnoreMouse = false, BGColor = "ffffffff" } }
		icon.on = { GenerateTooltip = function(w, wndControl)
			local r = self.shown and self.shown[i]
			if w == wndControl and r then
				Tooltip.GetItemTooltipForm(self, w, r.itemDrop, { bPrimary = true, itemCompare = r.itemDrop:IsEquippable() and r.itemDrop:GetEquippedItemForItemType() or nil })
			end
		end }
		local need = Btn("Need", -196, L.LootNeed, function(n) self:Roll(n, "need") end)
		rows[i] = G.Window("Roll" .. i, { 0, 0, 1, 0, 0, y, 0, y + ROLL_H }, theme, {
			icon,
			G.Text("Name", { 0, 0, 1, 0, ROLL_H - 2, 4, -40, 22 }, "", {}),
			G.Text("Time", { 1, 0, 1, 0, -40, 4, -6, 22 }, "", { right = true, color = theme.textDim }),
			G.Flat("Bar", { 0, 1, 1, 1, 1, -3, -1, -1 }, theme.accent),
			need,
			Btn("Greed", -132, L.LootGreed, function(n) self:Roll(n, "greed") end),
			Btn("Pass", -68, L.LootPass, function(n) self:Roll(n, "pass") end),
		}, nil, { small = true })
	end
	local hRolls = ROLLS * (ROLL_H + 4)
	self.wndRolls = G.Create({ name = "EldanLootRolls", anchor = G.Box(0, 0, ROLL_W, hRolls), attrs = { IgnoreMouse = true }, children = rows }, nil)
	E:RegisterMover("lootrolls", self.wndRolls, L.LootRolls, { 0.5, 0, 0.5, 0, -ROLL_W / 2, 180, ROLL_W / 2, 180 + hRolls })

	local toasts = {}
	for i = 1, TOASTS do
		local y = (i - 1) * (TOAST_H + 2)
		toasts[i] = G.Window("Toast" .. i, { 0, 0, 1, 0, 0, y, 0, y + TOAST_H }, theme, {
			{ name = "Icon", anchor = G.Box(3, 3, TOAST_H - 8, TOAST_H - 8), attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" } },
			G.Text("Name", { 0, 0, 1, 1, TOAST_H, 0, -6, 0 }, "", {}),
		}, { IgnoreMouse = true }, { small = true })
	end
	local hToasts = TOASTS * (TOAST_H + 2)
	self.wndToasts = G.Create({ name = "EldanLootToasts", anchor = G.Box(0, 0, TOAST_W, hToasts), attrs = { IgnoreMouse = true }, children = toasts }, nil)
	E:RegisterMover("loottoasts", self.wndToasts, L.LootToasts, { 1, 0.5, 1, 0.5, -TOAST_W - 260, 40, -260, 40 + hToasts })
	self:Update()
end

function LT:Roll(i, strChoice)
	local r = self.shown and self.shown[i]
	if not r then return end
	if strChoice == "pass" then GameLib.PassOnLoot(r.nLootId) else GameLib.RollOnLoot(r.nLootId, strChoice == "need") end
	self.done[r.nLootId] = true
	self:Update()
end

function LT:Update()
	if not (self.wndRolls and self.wndRolls:IsValid()) then return end
	local theme, bMove = E:Theme(), E:IsMoveMode()
	-- Rolls: soonest to end first; one we answered stays hidden until the server drops it.
	local list, seen = {}, {}
	for _, r in ipairs(GameLib.GetLootRolls() or {}) do
		seen[r.nLootId] = true
		if not self.done[r.nLootId] and r.itemDrop then list[#list + 1] = r end
	end
	for id in pairs(self.done) do if not seen[id] then self.done[id] = nil end end
	table.sort(list, function(a, b) return (a.nTimeLeft or 0) < (b.nTimeLeft or 0) end)
	self.shown = list
	for i = 1, ROLLS do
		local wnd = G.Find(self.wndRolls, "Roll" .. i)
		local r = list[i]
		wnd:Show(r ~= nil)
		if r then
			local item = r.itemDrop
			G.Find(wnd, "Icon"):SetSprite(item:GetIcon())
			local name = G.Find(wnd, "Name")
			name:SetText(item:GetName() or "")
			name:SetTextColor(E:QualityColor(item:GetItemQuality()) or theme.text)
			local nLeft = (r.nTimeLeft or 0) / 1000
			G.Find(wnd, "Time"):SetText(string.format(L.LootTime, math.ceil(nLeft)))
			self.rollMax[r.nLootId] = math.max(self.rollMax[r.nLootId] or 0, nLeft)
			G.Find(wnd, "Bar"):SetAnchorPoints(0, 1, self.rollMax[r.nLootId] > 0 and nLeft / self.rollMax[r.nLootId] or 0, 1)
			local bNeed = GameLib.IsNeedRollAllowed(r.nLootId)
			local need = G.Find(wnd, "Need")
			need:SetTooltip(bNeed and "" or L.LootNeedNo)
			G.Find(need, "Label"):SetTextColor(bNeed and theme.text or theme.textDim)
		end
	end
	self.wndRolls:Show(#list > 0 or bMove)

	-- Toasts: newest on top, each for toastTime seconds.
	local now = GameLib.GetGameTime()
	for i = #self.toasts, 1, -1 do
		if now - self.toasts[i].at > Cfg().toastTime then table.remove(self.toasts, i) end
	end
	for i = 1, TOASTS do
		local wnd = G.Find(self.wndToasts, "Toast" .. i)
		local t = self.toasts[#self.toasts - i + 1]
		wnd:Show(t ~= nil)
		if t then
			G.Find(wnd, "Icon"):SetSprite(t.icon or "")
			local name = G.Find(wnd, "Name")
			name:SetText(t.text)
			name:SetTextColor(t.color or theme.text)
		end
	end
	self.wndToasts:Show(#self.toasts > 0 or bMove)
end

function LT:OnNextFrame()
	self.nFrame = (self.nFrame or 0) + 1
	if self.nFrame % 10 == 0 then self:Update() end
end

function LT:Toast(icon, text, color)
	if not Cfg().toasts then return end
	self.toasts[#self.toasts + 1] = { icon = icon, text = text, color = color, at = GameLib.GetGameTime() }
	while #self.toasts > TOASTS do table.remove(self.toasts, 1) end
	self:Update()
end

function LT:OnChannelUpdate_Loot(eType, t)
	t = t or {}
	if t.unitLooter and not t.unitLooter:IsThePlayer() then return end
	if eType == GameLib.ChannelUpdateLootType.Item and t.itemNew and (t.nCount or 0) > 0 then
		local item = t.itemNew
		local text = (item:GetName() or "") .. ((t.nCount or 1) > 1 and " x" .. t.nCount or "")
		self:Toast(item:GetIcon(), text, E:QualityColor(item:GetItemQuality()))
	elseif eType == GameLib.ChannelUpdateLootType.Currency and t.monNew then
		self:Toast("", "+ " .. t.monNew:GetMoneyString(), E:Theme().accent)
	end
end

local function Choice(bNeed) return bNeed and L.LootNeed or L.LootGreed end

function LT:OnLootRoll(...)
	local item, strPlayer, bNeed, nRoll = RollArgs(...)
	Say(string.format(L.LootRolled, strPlayer or "?", nRoll or 0, Choice(bNeed), ItemName(item)))
end
function LT:OnLootRollWon(...)
	local item, strPlayer, bNeed = RollArgs(...)
	Say(string.format(L.LootWon, strPlayer or "?", ItemName(item), Choice(bNeed)))
end
function LT:OnLootRollAllPassed(...)
	Say(string.format(L.LootAllPassed, ItemName((RollArgs(...)))))
end
function LT:OnLootRollSelected(...)
	local item, strPlayer, bNeed = RollArgs(...)
	Say(string.format(L.LootChose, strPlayer or "?", Choice(bNeed), ItemName(item)))
end
function LT:OnLootRollPassed(...)
	local item, strPlayer = RollArgs(...)
	Say(string.format(L.LootChose, strPlayer or "?", L.LootPass, ItemName(item)))
end

function LT:Options()
	return {
		{ type = "header", label = L.WindowsLoot },
		{ type = "toggle", label = L.LootShowToasts, path = "windows.loot.toasts" },
		{ type = "range", label = L.LootToastTime, path = "windows.loot.toastTime", min = 2, max = 20 },
	}
end

function LT:OnLoad(e)
	E, G, L = e, e.Gui, e.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.done, self.rollMax, self.toasts = {}, {}, {}
	self:Build()
	E:On("ThemeChanged", function() self:Build() end)
	E:On("ProfileChanged", function() self:Build() end)
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
	for _, ev in ipairs({ "ChannelUpdate_Loot", "LootRoll", "LootRollWon", "LootRollAllPassed", "LootRollSelected", "LootRollPassed" }) do
		Apollo.RegisterEventHandler(ev, "On" .. ev, self)
	end
	Apollo.RegisterEventHandler("LootRollUpdate", "Update", self)
end
