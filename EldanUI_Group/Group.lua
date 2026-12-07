-- Eldan UI group and raid frames. A party (up to 5) is a column of frames; a raid is a grid, one column per
-- group of five. Each frame shows health, shield and absorb from the group member data (which the client
-- keeps even for members out of range), the class colour, role, leader, target marker, ready check state and
-- a highlight on a debuff the group can cleanse. Members out of range or offline fade out. Left-click targets,
-- Shift-click sets focus, right-click opens the player menu. /eui group [n] shows n test members.
-- Replaces GroupFrame, RaidFrameBase and RaidFrameReady (Dialogs.lua has the rest of what they did).

local GF = {}
EldanUI_Group = GF
local E, G, L, T, B

local STRINGS = {
	GroupFrames = "Group and raid frames", PartyFrames = "Party", RaidFrames = "Raid",
	GroupShowPlayer = "Show yourself in the party", GroupWidth = "Width", GroupHeight = "Height",
	GroupHealthText = "Health text", GroupRangeFade = "Fade members out of range",
	GroupClassHealth = "Health bars in class colours",
	GroupOffline = "Offline", GroupDead = "Dead",
	GroupTestOn = "Showing %d test group members. Type /eui group again to hide them.",
	GroupTestOff = "Test group members hidden.",
	GroupError = "Eldan UI group frames stopped after an error: %s",
	GroupMenu = "Group",
}

local GAP, ROW, MAX_PARTY, MAX_RAID, PER_GROUP = 3, 3, 5, 40, 5
local RANGE = 35
local MARKERS = { "Bomb", "Ghost", "Mask", "Octopus", "Pig", "Chicken", "Toaster", "UFO" }
local COLORS = {
	tank = "ff5aa0ff", healer = "ff6bd36b", leader = "ffe8c84d", dispel = "ffb04df0", target = "ffffffff",
	ready = "ff4ac24a", notReady = "ffcc3a3a", pending = "fff2d24a",
}

local function Cfg(key) return E.db.profile.group[key] end

-- Member data: the client's, or made-up members in test mode.
local TEST_NAMES = { "Aldo", "Brisk", "Corva", "Dunmore", "Eshe", "Fenn", "Garra", "Holt", "Isk", "Jorun" }
local function TestMember(i)
	local classes = { "Warrior", "Engineer", "Esper", "Medic", "Stalker", "Spellslinger" }
	local nMax = 10000 + i * 500
	local fPhase = GameLib.GetGameTime() / 3 + i
	local bOffline, bDead = i % 11 == 0, i % 7 == 0
	return {
		strCharacterName = TEST_NAMES[(i - 1) % #TEST_NAMES + 1] .. (i > #TEST_NAMES and tostring(i) or ""),
		eClassId = GameLib.CodeEnumClass[classes[(i - 1) % #classes + 1]],
		nHealthMax = nMax, nHealth = bDead and 0 or math.floor(nMax * (0.55 + 0.45 * math.abs(math.sin(fPhase)))),
		nShieldMax = 2000, nShield = (i % 3) * 700, nAbsorptionMax = 1000, nAbsorption = i % 4 == 0 and 600 or 0,
		bIsOnline = not bOffline, bDisconnected = bOffline, bIsLeader = i == 1,
		bTank = i % 5 == 1, bHealer = i % 5 == 2, bDPS = i % 5 > 2,
		nMarkerId = i <= 8 and (i % 3 == 0) and i or 0, bHasSetReady = i % 2 == 0, bReady = i % 4 ~= 0,
		bTest = true,
	}
end

function GF:Count()
	if self.test then return self.test end
	return GroupLib.InGroup() and GroupLib.GetMemberCount() or 0
end

function GF:Member(i)
	if self.test then return TestMember(i) end
	return GroupLib.GetGroupMember(i)
end

function GF:UnitOf(i, m)
	if self.test then return i == 1 and GameLib.GetPlayerUnit() or nil end
	return GroupLib.GetUnitForGroupMember(i)
end

function GF:IsRaid()
	if self.test then return self.test > MAX_PARTY end
	return GroupLib.InRaid()
end

-- A ProgressBar, not a flat resized by its anchors: the client draws a window whose anchors change at run time
-- over its siblings, and a ProgressBar over its later siblings, icons and text included. Children of the bar draw
-- over it, so the icons and the texts are the health bar's children.
local function BarBox(name, anchor, color, kids)
	return G.Flat(name, anchor, B.empty, { G.Bar("Bar", G.Fill(0), color, kids) })
end

local function SetFrac(cell, wndBar, cur, max)
	local frac = (max and max > 0) and math.max(0, math.min(1, (cur or 0) / max)) or 0
	if cell.fracs[wndBar] ~= frac then
		cell.fracs[wndBar] = frac
		G.SetProgress(wndBar, frac)
	end
end

function GF:BuildCell(container, n, x, y, w, h, theme)
	local hp = h - 2 * ROW - 2
	local spec = G.Window("Cell" .. n, { 0, 0, 0, 0, x, y, x + w, y + h }, theme, {
		BarBox("Health", { 0, 0, 1, 0, 0, 0, 0, hp }, "ffffffff", {
			G.Icon("Role", G.Box(2, 2, 10, 10), "tank"),
			G.Icon("Leader", { 0, 1, 0, 1, 2, -11, 12, -1 }, "crown", COLORS.leader),
			{ name = "Marker", anchor = { 0.5, 0, 0.5, 0, -8, -7, 8, 9 }, attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff", NoClip = true } },
			G.Icon("Ready", { 1, 1, 1, 1, -12, -12, -2, -2 }, "pending", COLORS.pending),
			G.Text("Name", { 0, 0, 1, 1, 14, 0, -4, 0 }, "", { color = theme.text }),
			G.Text("Status", { 0, 0, 1, 1, 4, 0, -4, 0 }, "", { color = theme.text, right = true }),
		}),
		BarBox("Shield", { 0, 0, 1, 0, 0, hp + 1, 0, hp + ROW }, B.shield),
		BarBox("Absorb", { 0, 0, 1, 0, 0, hp + ROW + 1, 0, hp + 2 * ROW }, B.absorb),
	}, { NoClip = true }, { small = true })
	spec.attrs.IgnoreMouse = false
	local cell = { n = n, fracs = {} }
	spec.on = { MouseButtonUp = function(wnd, wndControl, eButton) self:OnCellClick(cell, wnd, wndControl, eButton) end }
	cell.wnd = G.Create(spec, container)
	cell.fill = cell.wnd:FindChild("Fill")
	for _, part in ipairs({ "Health", "Shield", "Absorb" }) do
		cell[part] = G.Find(cell.wnd, part):FindChild("Bar")
		cell[part]:SetMax(1)
	end
	for _, part in ipairs({ "Leader", "Role", "Name", "Status", "Marker", "Ready" }) do cell[part] = G.Find(cell.wnd, part) end
	cell.wnd:Show(false)
	return cell
end

function GF:OnCellClick(cell, wnd, wndControl, eButton)
	if wnd ~= wndControl or not cell.index or E:IsMoveMode() then return end
	local unit = self:UnitOf(cell.index)
	if eButton == GameLib.CodeEnumInputMouse.Left then
		if not unit then return end
		if Apollo.IsShiftKeyDown() then
			GameLib.GetPlayerUnit():SetAlternateTarget(unit)
		else
			GameLib.SetTargetUnit(unit)
		end
	elseif eButton == GameLib.CodeEnumInputMouse.Right and cell.name then
		Event_FireGenericEvent("GenericEvent_NewContextMenuPlayerDetailed", wnd, cell.name, unit)
	end
end

-- Default places: on the left for DPS and tanks; healers get them in the middle, near their own frame.
local function Default(key)
	return function()
		local healer = E.db.profile.general.role == "healer"
		local c = Cfg(key)
		local cols = key == "raid" and MAX_RAID / PER_GROUP or 1
		local w = cols * (c.width + GAP) - GAP
		local h = (key == "raid" and PER_GROUP or MAX_PARTY) * (c.height + GAP) - GAP
		if healer then
			local bottom = key == "raid" and -440 or -330
			return { 0.5, 1, 0.5, 1, -math.floor(w / 2), bottom - h, -math.floor(w / 2) + w, bottom }
		end
		return { 0, 0.3, 0, 0.3, 24, 0, 24 + w, h }
	end
end

function GF:BuildContainer(key, nCells, theme)
	local c = Cfg(key)
	local d = Default(key)()
	-- The group menu button sits just above the frames.
	local menu = G.Button("Menu", { 0, 0, 0, 0, 0, -20, 64, -3 }, L.GroupMenu, theme, function()
		if self.dialogs then self.dialogs:ToggleMenu() end
	end)
	menu.attrs.NoClip = true
	local box = {
		wnd = G.Create({ name = "EldanGroup_" .. key, anchor = { 0, 0, 0, 0, 0, 0, d[7] - d[5], d[8] - d[6] },
			attrs = { IgnoreMouse = true, NoClip = true }, children = { menu } }, nil),
		cells = {}, key = key,
	}
	for n = 1, nCells do
		local col, row = math.floor((n - 1) / PER_GROUP), (n - 1) % PER_GROUP
		if key ~= "raid" then col, row = 0, n - 1 end
		box.cells[n] = self:BuildCell(box.wnd, n, col * (c.width + GAP), row * (c.height + GAP), c.width, c.height, theme)
	end
	box.wnd:Show(false)
	E:RegisterMover(key, box.wnd, key == "raid" and L.RaidFrames or L.PartyFrames, Default(key))
	return box
end

function GF:Destroy()
	for _, box in pairs(self.boxes or {}) do if box.wnd:IsValid() then box.wnd:Destroy() end end
	self.boxes = {}
end

function GF:Build()
	self:Destroy()
	local theme = E:Theme()
	self.theme = theme
	self.boxes = { party = self:BuildContainer("party", MAX_PARTY, theme), raid = self:BuildContainer("raid", MAX_RAID, theme) }
	self.failed = nil
end

local function Distance(a, b)
	local pa, pb = a and a:GetPosition(), b and b:GetPosition()
	if not (pa and pb) then return math.huge end
	return math.sqrt((pa.x - pb.x) ^ 2 + (pa.y - pb.y) ^ 2 + (pa.z - pb.z) ^ 2)
end

-- A harmful effect on the unit that a cleanse removes.
local function HasDispellable(unit)
	local t = unit and unit:GetBuffs()
	for _, b in ipairs(t and t.arHarmful or {}) do
		if b.splEffect and b.splEffect:GetClass() == Spell.CodeEnumSpellClass.DebuffDispellable then return true end
	end
	return false
end

function GF:UpdateCell(cell, i, m, slow)
	local theme = self.theme
	local name = m.strCharacterName or ""
	local classColor = E:ClassColor(m.eClassId)
	local bOffline = m.bDisconnected or m.bIsOnline == false
	local bDead = not bOffline and (m.nHealth or 0) <= 0
	if cell.name ~= name or cell.index ~= i then
		cell.name, cell.index = name, i
		cell.Name:SetText(name)
		local bClass = Cfg("classHealth") or theme.health == "class"
		cell.Name:SetTextColor(bClass and theme.text or classColor)
		cell.Health:SetBarColor(bClass and classColor or theme.health)
	end
	SetFrac(cell, cell.Health, bDead and 0 or m.nHealth, m.nHealthMax)
	SetFrac(cell, cell.Shield, m.nShield, m.nShieldMax)
	SetFrac(cell, cell.Absorb, m.nAbsorption, m.nAbsorptionMax)
	local strStatus = bOffline and L.GroupOffline or bDead and L.GroupDead or T.Format(Cfg("healthText"), m.nHealth, m.nHealthMax)
	if strStatus ~= cell.status then
		cell.status = strStatus
		cell.Status:SetText(strStatus)
		-- The name stops short of the status, so a long name is cut off instead of running into it.
		local l, t, _, b = cell.Name:GetAnchorOffsets()
		cell.Name:SetAnchorOffsets(l, t, strStatus == "" and -4 or -Apollo.GetTextWidth(E.Media.font, strStatus) - 8, b)
	end
	if not slow and cell.shown then return end
	-- Role, leader, marker, ready check, range and debuffs change rarely: a few times a second is enough.
	local strRole = m.bTank and "tank" or m.bHealer and "healer" or nil
	cell.Role:Show(strRole ~= nil)
	if strRole then
		cell.Role:SetSprite("EldanIcon_" .. strRole)
		cell.Role:SetBGColor(COLORS[strRole])
	end
	cell.Leader:Show(m.bIsLeader == true)
	local marker = MARKERS[m.nMarkerId or 0]
	cell.Marker:SetSprite(marker and ("Icon_Windows_UI_CRB_Marker_" .. marker) or "")
	local bCheck = self.readyUntil and GameLib.GetGameTime() < self.readyUntil or m.bTest
	cell.Ready:Show(bCheck == true)
	if bCheck then
		local strState = not m.bHasSetReady and "pending" or m.bReady and "ready" or "notReady"
		cell.Ready:SetSprite("EldanIcon_" .. strState:lower())
		cell.Ready:SetBGColor(COLORS[strState])
	end
	local unit = self:UnitOf(i, m)
	local player = GameLib.GetPlayerUnit()
	local bFar = Cfg("rangeFade") and not m.bTest and Distance(unit, player) > RANGE
	local fOpacity = (bOffline or bFar) and 0.45 or 1
	if cell.opacity ~= fOpacity then cell.opacity = fOpacity cell.wnd:SetOpacity(fOpacity, 5) end
	-- The edge: purple for a debuff to cleanse, white for your target.
	local target = GameLib.GetTargetUnit()
	local bTarget = unit and target and unit:GetId() == target:GetId()
	local edge = HasDispellable(unit) and COLORS.dispel or bTarget and COLORS.target or (theme.skin and theme.skin.border and theme.skin.accent) or theme.edge
	if edge ~= cell.edge then cell.edge = edge G.SetEdge(cell.wnd, edge) end
	if not cell.shown then cell.shown = true cell.wnd:Show(true) end
end

function GF:HideCell(cell)
	if cell.shown then cell.shown = false cell.index = nil cell.wnd:Show(false) end
end

function GF:Update(slow)
	local nCount, bRaid = self:Count(), self:IsRaid()
	local player = GameLib.GetPlayerUnit()
	local strMe = player and player:GetName()
	local box, other = self.boxes[bRaid and "raid" or "party"], self.boxes[bRaid and "party" or "raid"]
	if other.wnd:IsShown() then
		for _, cell in ipairs(other.cells) do self:HideCell(cell) end
		other.wnd:Show(false)
	end
	local n = 0
	for i = 1, nCount do
		local m = self:Member(i)
		if m and (bRaid or Cfg("showPlayer") or m.strCharacterName ~= strMe) and box.cells[n + 1] then
			n = n + 1
			self:UpdateCell(box.cells[n], i, m, slow)
		end
	end
	for k = n + 1, #box.cells do self:HideCell(box.cells[k]) end
	local bShow = n > 0 and (bRaid or nCount > 1)
	if box.wnd:IsShown() ~= bShow then box.wnd:Show(bShow) end
end

function GF:OnNextFrame()
	if self.failed or not self.boxes then return end
	self.nFrame = (self.nFrame or 0) + 1
	if self.nFrame % 3 ~= 0 then return end
	local ok, err = pcall(self.Update, self, self.nFrame % 15 == 0)
	if ok and self.kicks and self.nFrame % 6 == 0 then ok, err = pcall(self.kicks.Update, self.kicks) end
	if not ok then
		self.failed = true
		E:Print(string.format(L.GroupError, tostring(err)))
	end
end

function GF:OnReadyCheck()
	-- The stock check lasts 16 seconds at most (RaidFrameReady's timers).
	self.readyUntil = GameLib.GetGameTime() + 16
end

local function Options()
	local tags = {}
	local names = { none = L.TagNone, current = L.TagCurrent, percent = L.TagPercent, deficit = L.TagDeficit, curmax = L.TagCurMax, curpct = L.TagCurPct }
	for _, s in ipairs(T.styles) do tags[#tags + 1] = { s, names[s] or s } end
	return {
		{ type = "header", label = L.GroupFrames },
		{ type = "toggle", label = L.GroupShowPlayer, path = "group.showPlayer" },
		{ type = "toggle", label = L.GroupRangeFade, path = "group.rangeFade" },
		{ type = "toggle", label = L.GroupClassHealth, path = "group.classHealth" },
		{ type = "select", label = L.GroupHealthText, path = "group.healthText", values = tags },
		{ type = "header", label = L.PartyFrames },
		{ type = "range", label = L.GroupWidth, path = "group.party.width", min = 80, max = 300, step = 4 },
		{ type = "range", label = L.GroupHeight, path = "group.party.height", min = 20, max = 80, step = 2 },
		{ type = "header", label = L.RaidFrames },
		{ type = "range", label = L.GroupWidth, path = "group.raid.width", min = 50, max = 200, step = 2 },
		{ type = "range", label = L.GroupHeight, path = "group.raid.height", min = 16, max = 60, step = 2 },
	}
end

function GF:OnLoad()
	E, G, T, B = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.Tags, EldanUI_Shared.Media.bars
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	E:RegisterDefaults("group", {
		showPlayer = true, rangeFade = true, healthText = "deficit", classHealth = true,
		party = { width = 180, height = 36 }, raid = { width = 88, height = 32 },
	})
	E:RegisterOptions("group", L.GroupFrames, 40, Options())
	self:Build()
	local function Rebuild() self:Build() end
	E:On("ProfileChanged", Rebuild)
	E:On("ThemeChanged", Rebuild)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^group%.") then self:Build() end
	end)
	E.slash.group = function(strRest)
		local n = tonumber(strRest)
		if self.test and not n then
			self.test = nil
			E:Print(L.GroupTestOff)
		else
			self.test = math.max(2, math.min(MAX_RAID, n or 5))
			E:Print(string.format(L.GroupTestOn, self.test))
		end
	end
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
	Apollo.RegisterEventHandler("Group_ReadyCheck", "OnReadyCheck", self)
	if self.dialogs then self.dialogs:OnLoad(E) end
	if self.kicks then
		self.kicks:OnLoad(E)
		E:On("ProfileChanged", function() self.kicks:Build() end)
		E:On("ThemeChanged", function() self.kicks:Build() end)
	end
end

Apollo.RegisterAddon(GF, false, "", { "EldanUI" })
