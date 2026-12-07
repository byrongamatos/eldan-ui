-- Eldan UI unit tooltips. The stock ToolTips addon stays for items, spells and buffs; only its tooltip for
-- units in the world is turned off (the hud.unitTooltipDisplay setting, which the game's own options also
-- show) and this one is drawn instead: the name in class or reaction colour, guild or faction, level and
-- class or rank, a player's item level, and what the unit is targeting. It follows the cursor or sits where you put it.

local TT = {}
local E, G, L, B

local STRINGS = {
	Tooltips = "Tooltips", TooltipUnit = "Unit tooltips", TooltipAnchor = "Show the tooltip",
	TooltipAtCursor = "At the cursor", TooltipFixed = "At a fixed spot (Move frames)", TooltipMover = "Unit tooltip",
	TooltipLevel = "Level %s", TooltipItemLevel = "Item level %d", TooltipTarget = "Targeting: %s", TooltipYou = "you",
}

local CVAR, CVAR_OFF = "hud.unitTooltipDisplay", 3 -- values: 0 always, 1 in combat, 2 out of combat, 3 off
local W, LINE, PAD = 230, 15, 6
local LINES = { "Name", "Guild", "Level", "ItemLevel", "Target" }

local function Cfg(key) return E.db.profile.tooltips[key] end

-- Enum key for a value: class and rank names come from the client's own enums.
local function KeyOf(tEnum, value)
	for k, v in pairs(tEnum or {}) do if v == value then return k end end
end

function TT:Build()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	local theme = E:Theme()
	local children = {}
	for i, name in ipairs(LINES) do
		children[i] = G.Text(name, G.Box(PAD, PAD + (i - 1) * LINE, W - 2 * PAD, LINE), "",
			{ font = i == 1 and E.Media.fontBold or E.Media.font, color = theme.text })
	end
	self.wnd = G.Create(G.Window("EldanTooltip", G.Box(0, 0, W, 2 * PAD + #LINES * LINE), theme, children, { IgnoreMouse = true }, { small = true }), nil)
	self.wnd:SetStyle("IgnoreMouse", true)
	self.lines = {}
	for _, name in ipairs(LINES) do self.lines[name] = G.Find(self.wnd, name) end
	self.theme = theme
	E:RegisterMover("tooltip", self.wnd, L.TooltipMover, { 1, 1, 1, 1, -250 - W, -260, -250, -260 + 2 * PAD + #LINES * LINE })
	self.wnd:Show(false)
end

function TT:Fill(unit)
	local player = GameLib.GetPlayerUnit()
	local bPlayer = unit:GetType() == "Player"
	local tLines = {}
	local color
	if bPlayer then color = E:ClassColor(unit:GetClassId())
	elseif unit:IsDead() then color = B.dead
	else
		local eDisp = player and unit:GetDispositionTo(player)
		color = eDisp == Unit.CodeEnumDisposition.Hostile and B.hostile
			or eDisp == Unit.CodeEnumDisposition.Friendly and B.friendly or B.neutral
	end
	tLines.Name = { unit:GetName() or "", color }
	local strGuild = bPlayer and unit:GetGuildName() or unit:GetAffiliationName()
	-- No <angle brackets>: the text window reads "<Guild>" as a markup tag and draws nothing.
	if strGuild and strGuild ~= "" then tLines.Guild = { strGuild, self.theme.textDim } end
	local nLevel = unit:GetLevel()
	local strKind = bPlayer and KeyOf(GameLib.CodeEnumClass, unit:GetClassId())
		or KeyOf(Unit.CodeEnumRank, unit:GetRank())
	if strKind == "Standard" then strKind = nil end
	if nLevel or strKind then
		tLines.Level = { (nLevel and string.format(L.TooltipLevel, nLevel) or "") .. (strKind and " " .. strKind or ""), self.theme.text }
	end
	local nItemLevel = bPlayer and unit:GetEffectiveItemLevel()
	if nItemLevel and nItemLevel > 0 then
		tLines.ItemLevel = { string.format(L.TooltipItemLevel, math.floor(nItemLevel + 0.5)), self.theme.text }
	end
	local target = unit:GetTarget()
	if target then
		local bMe = player and target:GetId() == player:GetId()
		tLines.Target = { string.format(L.TooltipTarget, bMe and L.TooltipYou or target:GetName() or ""), bMe and B.hostile or self.theme.textDim }
	end
	-- Shown lines stack up from the top; the panel shrinks to fit.
	local n = 0
	for _, name in ipairs(LINES) do
		local wnd, t = self.lines[name], tLines[name]
		wnd:Show(t ~= nil)
		if t then
			wnd:SetAnchorOffsets(PAD, PAD + n * LINE, W - PAD, PAD + (n + 1) * LINE)
			wnd:SetText(t[1])
			wnd:SetTextColor(t[2])
			n = n + 1
		end
	end
	self.height = 2 * PAD + n * LINE
	if Cfg("anchor") ~= "cursor" then
		local l, t = self.wnd:GetAnchorOffsets()
		self.wnd:SetAnchorOffsets(l, t, l + W, t + self.height)
	end
end

-- Beside the cursor, flipped to the other side near the right and bottom edges.
function TT:FollowCursor()
	local m, d = Apollo.GetMouse(), Apollo.GetDisplaySize()
	local nScale = Apollo.GetConsoleVariable("ui.Scale") or 1
	local x, y = m.x / nScale + 24, m.y / nScale + 24
	local sw, sh = d.nWidth / nScale, d.nHeight / nScale
	if x + W > sw then x = x - W - 36 end
	if y + self.height > sh then y = y - self.height - 36 end
	self.wnd:SetAnchorPoints(0, 0, 0, 0)
	self.wnd:SetAnchorOffsets(x, y, x + W, y + self.height)
end

-- The client knows another player's item level only after inspecting them (the server answers with their
-- equipped items). Ask once per player at most every INSPECT_EVERY seconds; the refresh picks the answer up.
local INSPECT_EVERY = 30

function TT:Inspect(unit)
	if unit:GetType() ~= "Player" or unit:IsThePlayer() or (unit:GetEffectiveItemLevel() or 0) > 0 then return end
	local id, now = unit:GetId(), GameLib.GetGameTime()
	self.inspected = self.inspected or {}
	if now - (self.inspected[id] or -INSPECT_EVERY) < INSPECT_EVERY then return end
	self.inspected[id] = now
	unit:Inspect()
end

function TT:OnMouseOverUnitChanged(unit)
	self.unit = unit
	if not unit or E:IsMoveMode() then
		if not E:IsMoveMode() then self.wnd:Show(false) end
		return
	end
	pcall(self.Inspect, self, unit)
	self:Refresh()
end

function TT:Refresh()
	local unit = self.unit
	if not unit or not unit:IsValid() then
		self.unit = nil
		self.wnd:Show(false)
		return
	end
	self:Fill(unit)
	if Cfg("anchor") == "cursor" then self:FollowCursor() end
	self.wnd:Show(true)
end

function TT:OnNextFrame()
	if not self.unit or E:IsMoveMode() then return end
	self.nFrame = (self.nFrame or 0) + 1
	if Cfg("anchor") == "cursor" then pcall(self.FollowCursor, self) end
	if self.nFrame % 10 == 0 then pcall(self.Refresh, self) end
end

function TT:OnLoad()
	E, G = EldanUI_Shared, EldanUI_Shared.Gui
	L, B = E.L, E.Media.bars
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	E:RegisterDefaults("tooltips", { anchor = "cursor" })
	E:RegisterOptions("tooltips", L.Tooltips, 70, {
		{ type = "header", label = L.TooltipUnit },
		{ type = "select", label = L.TooltipAnchor, path = "tooltips.anchor",
			values = { { "cursor", L.TooltipAtCursor }, { "fixed", L.TooltipFixed } } },
	})
	if Apollo.GetConsoleVariable(CVAR) ~= CVAR_OFF then Apollo.SetConsoleVariable(CVAR, CVAR_OFF) end
	self.height = 2 * PAD + #LINES * LINE
	self:Build()
	E:On("ProfileChanged", function() self:Build() end)
	E:On("ThemeChanged", function() self:Build() end)
	E:On("OptionChanged", function(strPath)
		if strPath == "tooltips.anchor" then self:Build() end
	end)
	Apollo.RegisterEventHandler("MouseOverUnitChanged", "OnMouseOverUnitChanged", self)
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
end

Apollo.RegisterAddon(TT, false, "", { "EldanUI" })
