-- Eldan UI character sheet: your gear with item level and durability (the slots are the client's own, so drag,
-- drop and right-click work as usual), your model, your stats, and your title. A second tab hosts the stock
-- Reputation addon, which the stock sheet used to host. Replaces Character.

require "CharacterTitle"

local W = EldanUI_Windows
local CH = { key = "character", defaults = {} }
W.parts[#W.parts + 1] = CH
local E, G, L

local STRINGS = {
	CharTitle = "Character", CharReputation = "Reputation", CharLevel = "Level %d", CharItemLevel = "Item level %d",
	CharItemInfo = "Item level %d   %d%%", CharItemInfoNoDur = "Item level %d", CharEmpty = "Empty",
	CharNoTitle = "No title", CharTitleLabel = "Title",
	CharOffense = "Offense", CharDefense = "Defense",
	StatAssault = "Assault Power", StatSupport = "Support Power", StatStrikethrough = "Strikethrough",
	StatCrit = "Critical Hit Chance", StatCritSev = "Critical Hit Severity", StatMultiHit = "Multi-Hit Chance",
	StatPierce = "Armor Pierce", StatVigor = "Vigor", StatIntensity = "Intensity", StatLifesteal = "Lifesteal",
	StatHealth = "Max Health", StatShield = "Max Shield", StatPhysical = "Physical Mitigation",
	StatTech = "Tech Mitigation", StatMagic = "Magic Mitigation", StatDeflect = "Deflect Chance",
	StatCritMit = "Critical Mitigation", StatGlance = "Glance Chance",
}

local WIDTH, HEIGHT, ROW = 680, 520, 30
-- GameLib.CodeEnumEquippedItems names, in the order shown.
local SLOTS = { "WeaponPrimary", "Shields", "Head", "Shoulder", "Chest", "Hands", "Legs", "Feet",
	"WeaponAttachment", "System", "Augment", "Implant", "Gadget" }
-- { label key, Unit method, "pct" for a fraction shown as a percentage }; a header has no method.
local STATS = {
	{ "CharOffense" }, { "StatAssault", "GetAssaultPower" }, { "StatSupport", "GetSupportPower" },
	{ "StatStrikethrough", "GetStrikethroughChance", "pct" }, { "StatCrit", "GetCritChance", "pct" },
	{ "StatCritSev", "GetCritSeverity", "pct" }, { "StatMultiHit", "GetMultiHitChance", "pct" },
	{ "StatPierce", "GetArmorPierce", "pct" }, { "StatVigor", "GetVigor", "pct" },
	{ "StatIntensity", "GetIntensity", "pct" }, { "StatLifesteal", "GetLifesteal", "pct" },
	{ "CharDefense" }, { "StatHealth", "GetMaxHealth" }, { "StatShield", "GetShieldCapacityMax" },
	{ "StatPhysical", "GetPhysicalMitigation", "pct" }, { "StatTech", "GetTechMitigation", "pct" },
	{ "StatMagic", "GetMagicMitigation", "pct" }, { "StatDeflect", "GetDeflectChance", "pct" },
	{ "StatCritMit", "GetCriticalMitigation", "pct" }, { "StatGlance", "GetGlanceChance", "pct" },
}

local function ItemLevel(item)
	local t = item and item:GetDetailedInfo()
	return t and t.tPrimary and t.tPrimary.nItemLevel
end

function CH:Build()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	local theme = E:Theme()
	local gear = {}
	for i, name in ipairs(SLOTS) do
		local y = (i - 1) * ROW
		gear[#gear + 1] = { name = "Slot" .. name, anchor = { 0, 0, 1, 0, 0, y, 0, y + ROW - 2 }, attrs = { IgnoreMouse = true }, children = {
			G.Flat("Edge", G.Box(0, 0, ROW - 2, ROW - 2), theme.edge, {
				{ class = "ItemSlotWindow", name = "Item", anchor = G.Fill(1), attrs = {
					EquipmentSlot = GameLib.CodeEnumEquippedItems[name] or 0, WhenEmpty = "", Picture = true, Sprite = "",
					BGColor = "ffffffff", TooltipType = "OnCursor", IgnoreMouse = false,
				} },
			}),
			G.Text("Name", { 0, 0, 1, 0.55, ROW + 4, 0, 0, 0 }, "", {}),
			G.Text("Info", { 0, 0.5, 1, 1, ROW + 4, 0, 0, 0 }, "", { color = theme.textDim }),
		} }
	end
	local stats = {}
	for i, s in ipairs(STATS) do
		local y = (i - 1) * 20
		local bHeader = s[2] == nil
		stats[#stats + 1] = { name = "Stat" .. i, anchor = { 0, 0, 1, 0, 0, y, 0, y + 20 }, attrs = { IgnoreMouse = true }, children = {
			G.Text("Label", G.Fill(0), L[s[1]], { color = bHeader and theme.accent or theme.textDim, font = bHeader and E.Media.fontBold or nil }),
			G.Text("Value", G.Fill(0), "", { right = true, color = theme.text }),
		} }
	end
	-- Click for the next title, right-click for the one before.
	local titlePick = G.Button("TitlePick", { 0, 1, 0, 1, 258, -20, 452, 0 }, "", theme, function() end)
	titlePick.on.MouseButtonUp = function(w, wndControl, eButton)
		if w ~= wndControl then return end
		if eButton == GameLib.CodeEnumInputMouse.Left then self:NextTitle(1)
		elseif eButton == GameLib.CodeEnumInputMouse.Right then self:NextTitle(-1) end
	end
	local kids = {
		G.Text("Title", { 0, 0, 0.5, 0, 10, 4, 0, 26 }, "", { font = E.Media.fontHeader, color = theme.accent }),
		G.Text("Level", { 0.5, 0, 1, 0, 0, 4, -40, 26 }, "", { right = true, color = theme.textDim }),
		G.Button("Close", { 1, 0, 1, 0, -28, 4, -6, 24 }, "x", theme, function(w) w:GetParent():GetParent():Close() end),
		G.Button("TabSheet", { 0, 0, 0, 0, 8, 32, 128, 56 }, L.CharTitle, theme, function() self:ShowTab("sheet") end),
		G.Button("TabRep", { 0, 0, 0, 0, 132, 32, 252, 56 }, L.CharReputation, theme, function() self:ShowTab("rep") end),
		{ name = "Sheet", anchor = { 0, 0, 1, 1, 8, 64, -8, -8 }, attrs = { IgnoreMouse = true }, children = {
			{ name = "Gear", anchor = { 0, 0, 0, 1, 0, 0, 250, 0 }, attrs = { IgnoreMouse = true }, children = gear },
			G.Text("ItemLevel", { 0, 0, 0, 0, 258, 0, 452, 20 }, "", { center = true, font = E.Media.fontBold, color = theme.accent }),
			{ class = "CostumeWindow", name = "Model", anchor = { 0, 0, 0, 1, 258, 24, 452, -40 }, attrs = { IgnoreMouse = false } },
			G.Text("TitleLabel", { 0, 1, 0, 1, 258, -34, 452, -20 }, L.CharTitleLabel, { center = true, color = theme.textDim }),
			titlePick,
			{ name = "Stats", anchor = { 0, 0, 1, 1, 462, 0, 0, 0 }, attrs = { IgnoreMouse = true }, children = stats },
		} },
		{ name = "Rep", anchor = { 0, 0, 1, 1, 8, 64, -8, -8 }, attrs = { IgnoreMouse = false } },
	}
	local spec = G.Window("EldanCharacter", { 0.5, 0.5, 0.5, 0.5, -WIDTH / 2 - 200, -HEIGHT / 2, WIDTH / 2 - 200, HEIGHT / 2 }, theme, kids,
		{ Moveable = true, Escapable = true })
	spec.on = { WindowClosed = function(wnd, wndControl)
		if wnd == wndControl then
			self.wnd = nil
			wnd:Destroy()
			Event_FireGenericEvent("CharacterWindowHasBeenClosed")
		end
	end }
	self.wnd = G.Create(spec, nil)
	self.repLoaded = false
	self:ShowTab(self.tab or "sheet")
end

function CH:ShowTab(tab)
	self.tab = tab
	local wnd, theme = self.wnd, E:Theme()
	local bRep = Apollo.GetAddon("Reputation") ~= nil
	if not bRep then self.tab = "sheet" end
	G.Find(wnd, "TabRep"):Show(bRep)
	G.Find(wnd, "Sheet"):Show(self.tab == "sheet")
	G.Find(wnd, "Rep"):Show(self.tab == "rep")
	G.Find(G.Find(wnd, "TabSheet"), "Label"):SetTextColor(self.tab == "sheet" and theme.accent or theme.text)
	G.Find(G.Find(wnd, "TabRep"), "Label"):SetTextColor(self.tab == "rep" and theme.accent or theme.text)
	-- The stock Reputation addon builds itself into the window it is given, once.
	if self.tab == "rep" and not self.repLoaded then
		self.repLoaded = true
		Event_FireGenericEvent("GenericEvent_InitializeReputation", G.Find(wnd, "Rep"))
	end
	self:Fill()
end

-- Titles: none first, then the ones you have.
function CH:Titles()
	local list = { false }
	for _, t in ipairs(CharacterTitle.GetAvailableTitles() or {}) do list[#list + 1] = t end
	return list
end

function CH:NextTitle(nStep)
	local list, nCur = self:Titles(), 1
	for i, t in ipairs(list) do if t and CharacterTitle.IsActiveTitle(t) then nCur = i end end
	local t = list[(nCur - 1 + nStep) % #list + 1]
	CharacterTitle.SetTitle(t or nil)
	self.titleWanted = t or false
	self:Fill()
end

function CH:Fill()
	local ok, err = pcall(self.DoFill, self)
	if not ok then E:Print("Eldan UI character sheet: " .. tostring(err)) end
end

function CH:DoFill()
	local wnd, me = self.wnd, GameLib.GetPlayerUnit()
	if not (wnd and wnd:IsValid() and me) or self.tab ~= "sheet" then return end
	local theme = E:Theme()
	G.Find(wnd, "Title"):SetText(me:GetName() or "")
	G.Find(wnd, "Level"):SetText(string.format(L.CharLevel, me:GetLevel() or 0))
	local bySlot = {}
	for _, item in ipairs(me:GetEquippedItems() or {}) do bySlot[item:GetSlot()] = item end
	for _, name in ipairs(SLOTS) do
		local row = G.Find(wnd, "Slot" .. name)
		local item = bySlot[GameLib.CodeEnumEquippedItems[name]]
		local wndName, wndInfo = G.Find(row, "Name"), G.Find(row, "Info")
		wndName:SetText(item and item:GetName() or L.CharEmpty)
		wndName:SetTextColor(item and E:QualityColor(item:GetItemQuality()) or theme.textDim)
		local strInfo, color = "", theme.textDim
		if item then
			local nMax, nDur = item:GetMaxDurability() or 0, item:GetDurability() or 0
			local nPct = nMax > 0 and math.floor(nDur / nMax * 100) or nil
			strInfo = nPct and string.format(L.CharItemInfo, ItemLevel(item) or 0, nPct) or string.format(L.CharItemInfoNoDur, ItemLevel(item) or 0)
			if nPct and nPct < 25 then color = "ffe05050" end
		end
		wndInfo:SetText(strInfo)
		wndInfo:SetTextColor(color)
	end
	G.Find(wnd, "ItemLevel"):SetText(string.format(L.CharItemLevel, math.floor(me:GetEffectiveItemLevel() or 0)))
	local model = G.Find(wnd, "Model")
	model:SetCostume(me)
	model:SetCamera("Paperdoll") -- the whole body; the default frames the head
	for i, s in ipairs(STATS) do
		if s[2] then
			local fn = me[s[2]]
			local n = fn and fn(me) or 0
			-- Most ratings come as { nAmount, eDRState }: a percentage after diminishing returns. A plain number
			-- for a "pct" stat is a fraction.
			local nPct = type(n) == "table" and (n.nAmount or 0) or n * 100
			local str = s[3] == "pct" and string.format("%.2f%%", nPct) or E.Tags.Short(math.floor(type(n) == "table" and (n.nAmount or 0) or n))
			G.Find(G.Find(wnd, "Stat" .. i), "Value"):SetText(str)
		end
	end
	-- The server confirms a title later; show the one picked until it does.
	local strTitle = L.CharNoTitle
	for _, t in ipairs(self:Titles()) do
		if t and CharacterTitle.IsActiveTitle(t) then strTitle = t:GetTitle() end
	end
	if self.titleWanted ~= nil then strTitle = self.titleWanted and self.titleWanted:GetTitle() or L.CharNoTitle self.titleWanted = nil end
	G.Find(G.Find(wnd, "TitlePick"), "Label"):SetText(strTitle)
end

function CH:Toggle()
	if self.wnd and self.wnd:IsValid() then self.wnd:Close() return end
	self:Build()
	self.wnd:ToFront()
end

function CH:OnChanged()
	if self.wnd and self.wnd:IsValid() then self:Fill() end
end

function CH:OnInterfaceMenuListHasLoaded()
	Event_FireGenericEvent("InterfaceMenuList_NewAddOn", Apollo.GetString("InterfaceMenu_Character"),
		{ "ToggleCharacterWindow", "CharacterPanel", "Icon_Windows32_UI_CRB_InterfaceMenu_Character" })
end

function CH:Options() return {} end

function CH:OnLoad(e)
	E, G, L = e, e.Gui, e.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	Apollo.RegisterEventHandler("ToggleCharacterWindow", "Toggle", self)
	Apollo.RegisterEventHandler("GenericEvent_ToggleReputation", "OnToggleReputation", self)
	Apollo.RegisterEventHandler("ToggleReputationInterface", "OnToggleReputation", self)
	for _, ev in ipairs({ "PlayerEquippedItemChanged", "ItemDurabilityUpdate", "PersonaUpdateCharacterStats", "PlayerLevelChange",
		"PlayerTitleChange", "PlayerTitleUpdate", "UnitEnteredCombat" }) do
		Apollo.RegisterEventHandler(ev, "OnChanged", self)
	end
	Apollo.RegisterEventHandler("InterfaceMenuListHasLoaded", "OnInterfaceMenuListHasLoaded", self)
	self:OnInterfaceMenuListHasLoaded()
	E:On("ThemeChanged", function() if self.wnd and self.wnd:IsValid() then self:Build() end end)
end

function CH:OnToggleReputation()
	if not (self.wnd and self.wnd:IsValid()) then self:Build() end
	self:ShowTab("rep")
	self.wnd:ToFront()
end
