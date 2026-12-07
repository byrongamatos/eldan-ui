-- Eldan UI action bars: the 8-slot ability bar, three extra bars, a utility bar (innate, gadget, path,
-- potion, mount, recall), the vehicle bar and the pet and floating shortcut bars, and the sprint and dash
-- meter. Buttons are the client's ActionBarButton, which draws the icon, cooldown, charges and keybind
-- itself; every bar is a mover (/eui move). Right-clicking the path button picks the path ability in that
-- slot. Replaces ActionBarFrame, ActionBarShortcut, SprintMeter, RecallFrame and PathFrame (which needs
-- ActionBarFrame and fails without it).

local AB = {}
local E, G, L

local STRINGS = {
	ActionBars = "Action bars", ActionBarsGeneral = "All action bars",
	BarMain = "Ability bar", Bar2 = "Bar 2", Bar3 = "Bar 3", Bar4 = "Bar 4", BarUtility = "Utility bar",
	BarVehicle = "Vehicle bar", BarShortcut = "Pet and shortcut bar", SprintMeter = "Sprint and dash",
	ShowBar = "Show", Buttons = "Buttons", PerRow = "Buttons per row", ButtonSize = "Button size", Spacing = "Spacing",
	Fade = "Visible", FadeNever = "Always", FadeCombat = "In combat or on mouse-over", FadeHover = "Only on mouse-over",
	ShowHotkeys = "Keybind text", ShowCooldowns = "Cooldown numbers", ShowSprint = "Sprint and dash meter",
	ABError = "Eldan UI action bars stopped after an error: %s",
	KbHint = "Hover over a button and press a key to bind it. Escape clears the button's key. Save applies.",
	CooldownTracker = "Cooldown tracker", IconSize = "Icon size",
	PathNone = "You have no path abilities yet.", PathInCombat = "You can't change your path ability in combat.",
	PathFailed = "The path ability could not be changed (%s).",
	KbBound = "%s: %s (Save to apply)", KbCleared = "%s: no key (Save to apply)", Save = "Save", Cancel = "Cancel",
}

-- Content type and id per button. ABar ids are the client's extra bars (12-23, 24-35, 36-47); LASBar 8 and
-- 9 are the gadget and path slots; GCBar 2 is the class innate, 27 the potion and 26 the mount shortcut.
local function Range(strType, nFirst, nCount)
	local t = {}
	for i = 0, nCount - 1 do t[#t + 1] = { strType, nFirst + i } end
	return t
end

-- The keybinding action a button casts (GameLib.GetKeyBindings names); nil for buttons without one.
local function ActionFor(strType, nId)
	if type(nId) ~= "number" then return nil end
	if strType == "LASBar" then
		if nId < 8 then return "LimitedActionSet" .. (nId + 1) end
		return ({ [8] = "CastGadgetAbility", [9] = "CastPathAbility" })[nId]
	elseif strType == "ABar" and nId >= 12 and nId < 48 then
		return "ActionBar" .. math.floor(nId / 12) .. "_Slot" .. (nId % 12 + 1)
	elseif strType == "GCBar" then
		return ({ [2] = "CastInnateAbility", [26] = "Mount", [27] = "UsePotion" })[nId]
	elseif strType == "SBar" and nId >= 12 and nId < 18 then
		return "PrimaryPetActionBar_Slot" .. (nId - 11)
	end
end

-- The recall button's id is the recall the player picked last (GameLib.CodeEnumRecallCommand).
local function Recall()
	return GameLib.GetDefaultRecallCommand and GameLib.GetDefaultRecallCommand() or 0
end

AB.bars = {
	{ key = "main", label = "BarMain", slots = Range("LASBar", 0, 8), size = 40, perRow = 8 },
	{ key = "bar2", label = "Bar2", slots = Range("ABar", 12, 12), size = 32, perRow = 12 },
	{ key = "bar3", label = "Bar3", slots = Range("ABar", 24, 12), size = 32, perRow = 12 },
	{ key = "bar4", label = "Bar4", slots = Range("ABar", 36, 12), size = 32, perRow = 1, off = true },
	{ key = "utility", label = "BarUtility", size = 32, perRow = 6, collapse = true,
		slots = { { "GCBar", 2 }, { "LASBar", 8 }, { "LASBar", 9 }, { "GCBar", 27 }, { "GCBar", 26 }, { "GCBar", Recall } } },
	-- Shown by the client (ShowActionBarShortcut): set 0 is the vehicle, the others pet and floating bars.
	{ key = "vehicle", label = "BarVehicle", slots = Range("RMSBar", 0, 6), size = 40, perRow = 6, shortcut = true, collapse = true },
	{ key = "shortcut", label = "BarShortcut", slots = Range("SBar", 12, 8), size = 32, perRow = 8, shortcut = true, collapse = true },
}

local GAP_DEFAULT, BOTTOM = 2, -16
local SPRINT_W, SPRINT_H = 160, 8

local function Cfg(key) return E.db.profile.actionbars[key] end

local function Count(def) return math.min(Cfg(def.key).buttons or #def.slots, #def.slots) end

-- Width and height of a bar with `n` buttons.
local function Size(def, n)
	local c = Cfg(def.key)
	local per = math.max(1, math.min(c.perRow, n or Count(def)))
	local rows = math.ceil((n or Count(def)) / per)
	return per * (c.size + c.spacing) - c.spacing, rows * (c.size + c.spacing) - c.spacing
end

-- Default places: the ability bar bottom centre, bars 2 and 3 stacked above it, the utility bar to its
-- left, the sprint meter to its right, bar 4 down the right edge.
local function Defaults()
	local function At(x, bottom, w, h) return { 0.5, 1, 0.5, 1, x, bottom - h, x + w, bottom } end
	local byKey = AB.byKey
	local mw, mh = Size(byKey.main)
	local w2, h2 = Size(byKey.bar2)
	local w3, h3 = Size(byKey.bar3)
	local w4, h4 = Size(byKey.bar4)
	local uw, uh = Size(byKey.utility)
	local vw, vh = Size(byKey.vehicle)
	local sw, sh = Size(byKey.shortcut)
	local tc = E.db.profile.actionbars.tracker
	local top2 = BOTTOM - mh - 4
	local top3 = top2 - h2 - 4
	return {
		main = At(-mw / 2, BOTTOM, mw, mh),
		bar2 = At(-w2 / 2, top2, w2, h2),
		bar3 = At(-w3 / 2, top3, w3, h3),
		bar4 = { 1, 0.5, 1, 0.5, -8 - w4, -h4 / 2, -8, h4 / 2 },
		utility = At(-mw / 2 - 8 - uw, BOTTOM, uw, uh),
		vehicle = At(-vw / 2, BOTTOM, vw, vh),
		shortcut = At(-sw / 2, top3 - h3 - 4, sw, sh),
		sprint = At(mw / 2 + 8, BOTTOM - (mh - SPRINT_H) / 2, SPRINT_W, SPRINT_H),
		tracker = At(w2 / 2 + 8, top2, math.max(1, AB.nTracked or 1) * (tc.size + 2) - 2, tc.size),
	}
end

local function DefaultOf(key) return function() return Defaults()[key] end end

-- The font the client draws a button's cooldown number in; "Blank" hides it.
local function CooldownFont(nSize)
	if not E.db.profile.actionbars.cooldowns then return "Blank" end
	return nSize >= 36 and "CRB_HeaderSmall_O" or "CRB_InterfaceMedium_BO"
end

-- The button asks for its tooltip; spells and items get the stock tooltip forms, commands their name.
local function ButtonTooltip(wnd, wndControl, eType, arg1, arg2)
	local T = Tooltip
	if eType == T.TooltipGenerateType_Spell then
		T.GetSpellTooltipForm(AB, wndControl, arg1)
	elseif eType == T.TooltipGenerateType_ItemInstance or eType == T.TooltipGenerateType_ItemData then
		T.GetItemTooltipForm(AB, wndControl, arg1, {})
	elseif eType == T.TooltipGenerateType_GameCommand or eType == T.TooltipGenerateType_PetCommand or eType == T.TooltipGenerateType_Macro then
		local xml = XmlDoc.new()
		xml:AddLine(eType == T.TooltipGenerateType_Macro and arg1 or arg2)
		wndControl:SetTooltipDoc(xml)
	end
end

local function ButtonSpec(strName, x, y, nSize, strType, nId, theme)
	return G.Flat(strName, G.Box(x, y, nSize, nSize), theme.edge, {
		{ class = "ActionBarButton", name = "Btn", anchor = G.Fill(1), on = { GenerateTooltip = ButtonTooltip }, attrs = {
			ContentType = strType, ContentId = nId, Base = "Button_ActionBarBlank",
			DrawHotkey = E.db.profile.actionbars.hotkeys, DrawShortcutBottom = false,
			ShortHotkeyFontAttribute = "CRB_Pixel_O", LongHotkeyFontAttribute = "CRB_Pixel_O",
			CountFontAttribute = "CRB_Pixel_O", CooldownFontAttribute = CooldownFont(nSize),
			ProcessRightClick = true, IfHoldNoSignal = true, NeverBringToFront = true,
			WindowSoundTemplate = "ActionBarButton", IgnoreTooltipDelay = true,
			RechargeBarEmptyColorAttribute = "Black", RechargeBarFullColorAttribute = "ffffffff",
			RechargeBarEmptyAttribute = "WhiteFill", RechargeBarFullAttribute = "WhiteFill",
		} },
	})
end

-- Places button `i` (1-based) of a bar in its grid.
local function Cell(def, i)
	local c = Cfg(def.key)
	local per = math.max(1, math.min(c.perRow, Count(def)))
	local col, row = (i - 1) % per, math.floor((i - 1) / per)
	return col * (c.size + c.spacing), row * (c.size + c.spacing)
end

function AB:BuildBar(def, theme, slots)
	local c = Cfg(def.key)
	slots = slots or def.slots
	local n = Count(def)
	local children = {}
	for i = 1, n do
		local x, y = Cell(def, i)
		local id = slots[i][2]
		if type(id) == "function" then id = id() end
		children[i] = ButtonSpec("Slot" .. i, x, y, c.size, slots[i][1], id, theme)
		if slots[i][1] == "LASBar" and id == 9 then
			-- The path button: right-click opens the picker instead of casting.
			local btn = children[i].children[1]
			btn.attrs.ProcessRightClick = false
			btn.on.MouseButtonUp = function(wnd, _, eButton)
				-- The client sends this button's mouse-up twice in the same tick: act on the first.
				local nTick = Apollo.GetTickCount()
				if eButton ~= GameLib.CodeEnumInputMouse.Right or nTick == self.pathTick then return end
				self.pathTick = nTick
				self:TogglePathPicker(wnd:GetParent())
			end
			children[i].attrs.NoClip = true
		end
	end
	local w, h = Size(def)
	local bar = { def = def, slots = {} }
	bar.wnd = G.Create({ name = "EldanBar_" .. def.key, anchor = G.Box(0, 0, w, h), attrs = { IgnoreMouse = true, NoClip = true }, children = children }, nil)
	for i = 1, n do
		local slot = G.Find(bar.wnd, "Slot" .. i)
		bar.slots[i] = { wnd = slot, btn = G.Find(slot, "Btn"), shown = true, getId = type(slots[i][2]) == "function" and slots[i][2] or nil,
			action = ActionFor(slots[i][1], slots[i][2]), path = slots[i][1] == "LASBar" and slots[i][2] == 9 }
	end
	E:RegisterMover(def.key, bar.wnd, L[def.label], DefaultOf(def.key))
	return bar
end

-- The path abilities you have unlocked, as a column of buttons above the path button. The one in the slot
-- (action set index 10) is outlined; picking another swaps it in.
local PATH_INDEX = 10

-- Unlocked path abilities, cached until the ability book changes.
function AB:PathAbilities()
	if not self.paths then
		self.paths = {}
		for _, a in ipairs(AbilityBook.GetAbilitiesList(Spell.CodeEnumSpellTag.Path) or {}) do
			if a.bIsActive then self.paths[#self.paths + 1] = a end
		end
	end
	return self.paths
end

function AB:OnAbilityBookChange() self.paths = nil end

function AB:TogglePathPicker(wndSlot)
	if self.wndPath and self.wndPath:IsValid() then
		self.wndPath:Destroy()
		self.wndPath = nil
		return
	end
	local player = GameLib.GetPlayerUnit()
	if player and player:IsInCombat() then E:Print(L.PathInCombat) return end
	local list = self:PathAbilities()
	if #list == 0 then E:Print(L.PathNone) return end
	local theme = E:Theme()
	local nCurrent = (ActionSetLib.GetCurrentActionSet() or {})[PATH_INDEX]
	local W, H = 180, 26
	local rows = {}
	for i, a in ipairs(list) do
		local y = (i - 1) * (H + 2)
		local t = { edge = a.nId == nCurrent and theme.accent or theme.edge, bg = theme.bg, text = theme.text, accent = theme.accent }
		rows[i] = G.Button("Path" .. i, { 0, 0, 1, 0, 0, y, 0, y + H }, a.strName or "", t, function()
			local tSet = ActionSetLib.GetCurrentActionSet()
			if not tSet then self:TogglePathPicker() return end
			tSet[PATH_INDEX] = a.nId
			local r = ActionSetLib.RequestActionSetChanges(tSet)
			local eOk = ActionSetLib.CodeEnumLimitedActionSetResult.Ok
			if r and r.eResult ~= eOk then
				local strReason = tostring(r.eResult)
				for k, v in pairs(ActionSetLib.CodeEnumLimitedActionSetResult) do if v == r.eResult then strReason = k end end
				E:Print(string.format(L.PathFailed, strReason))
			end
			self:TogglePathPicker()
		end)
	end
	local h = #list * (H + 2) - 2
	self.wndPath = G.Create({ name = "EldanPathPicker", anchor = { 0, 0, 0, 0, 0, -h - 4, W, -4 }, attrs = { IgnoreMouse = true, NoClip = true }, children = rows }, wndSlot)
end

function AB:BuildSprint(theme)
	local spec = G.Flat("EldanSprint", G.Box(0, 0, SPRINT_W, SPRINT_H), theme.edge, {
		G.Flat("Track", G.Fill(1), E.Media.bars.empty, { G.Flat("Bar", { 0, 0, 1, 1, 0, 0, 0, 0 }, theme.accent) }),
	})
	local s = { wnd = G.Create(spec, nil), dashes = {} }
	s.bar = G.Find(s.wnd, "Bar")
	E:RegisterMover("sprint", s.wnd, L.SprintMeter, DefaultOf("sprint"))
	return s
end

-- The cooldown tracker: the Utility abilities on the action set (the ability book's own category for
-- interrupts, crowd control, defensives and mobility) as a row of icons, shaded with a countdown while
-- they cool down. Dashes are the ticks on the sprint meter.
local function TrackedSpells()
	local inSet = {}
	for i, id in ipairs(ActionSetLib.GetCurrentActionSet() or {}) do
		if i <= 8 and id ~= 0 then inSet[id] = true end
	end
	local spells, ids = {}, {}
	for _, a in ipairs(AbilityBook.GetAbilitiesList(Spell.CodeEnumSpellTag.Utility) or {}) do
		local tier = inSet[a.nId] and a.tTiers and (a.tTiers[a.nCurrentTier or 1] or a.tTiers[1])
		if tier and tier.splObject then
			spells[#spells + 1] = tier.splObject
			ids[#ids + 1] = tier.splObject:GetId()
		end
	end
	return spells, table.concat(ids, ",")
end

local function CooldownText(n)
	if n >= 60 then return math.floor(n / 60 + 0.5) .. "m" end
	return tostring(math.ceil(n))
end

function AB:BuildTracker(theme)
	if self.tracker and self.tracker.wnd:IsValid() then self.tracker.wnd:Destroy() end
	self.tracker = nil
	local c = E.db.profile.actionbars.tracker
	if not c.enabled then return end
	local spells, strKey = TrackedSpells()
	AB.nTracked = #spells
	local children = {}
	for i, spl in ipairs(spells) do
		children[i] = G.Flat("Cd" .. i, G.Box((i - 1) * (c.size + 2), 0, c.size, c.size), theme.edge, {
			-- The shade is the icon's child: a sibling drawn after an icon picture still shows under it.
			{ name = "Icon", anchor = G.Fill(1), attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff", Sprite = spl:GetIcon() },
				children = { G.Flat("Shade", G.Fill(0), "b0000000") } },
			G.Text("Time", G.Fill(0), "", { center = true, font = E.Media.fontBold }),
		})
	end
	local d = Defaults().tracker
	local t = { key = strKey, icons = {}, wnd = G.Create({ name = "EldanCooldowns", anchor = G.Box(0, 0, d[7] - d[5], d[8] - d[6]),
		attrs = { IgnoreMouse = true }, children = children }, nil) }
	for i, spl in ipairs(spells) do
		local wnd = G.Find(t.wnd, "Cd" .. i)
		t.icons[i] = { spl = spl, shade = G.Find(wnd, "Shade"), time = G.Find(wnd, "Time") }
	end
	E:RegisterMover("tracker", t.wnd, L.CooldownTracker, DefaultOf("tracker"))
	self.tracker = t
end

function AB:UpdateTracker()
	-- The action set or a tier changed (no event covers every way): rebuild.
	if self.nFrame % 180 == 0 and select(2, TrackedSpells()) ~= self.tracker.key then return self:BuildTracker(self.theme) end
	for _, icon in ipairs(self.tracker.icons) do
		local n = icon.spl:GetCooldownRemaining() or 0
		local bCooling = n > 0
		if icon.cooling ~= bCooling then icon.cooling = bCooling icon.shade:Show(bCooling) end
		local s = bCooling and CooldownText(n) or ""
		if icon.text ~= s then icon.text = s icon.time:SetText(s) end
	end
end

function AB:Destroy()
	for _, bar in pairs(self.built or {}) do if bar.wnd:IsValid() then bar.wnd:Destroy() end end
	if self.sprint and self.sprint.wnd:IsValid() then self.sprint.wnd:Destroy() end
	if self.tracker and self.tracker.wnd:IsValid() then self.tracker.wnd:Destroy() end
	self.built, self.sprint, self.tracker = {}, nil, nil
end

function AB:Build()
	self:Destroy()
	local theme = E:Theme()
	self.theme = theme
	for _, def in ipairs(self.bars) do
		if def.key == "shortcut" then
			if self.shortcutSet then
				self.built.shortcut = self:BuildBar(def, theme, Range("SBar", self.shortcutSet * 12, 8))
			end
		elseif def.key == "vehicle" then
			if self.vehicle then self.built.vehicle = self:BuildBar(def, theme) end
		elseif Cfg(def.key).enabled and not (self.vehicle and def.key == "main") then
			self.built[def.key] = self:BuildBar(def, theme)
		end
	end
	if E.db.profile.actionbars.sprint then self.sprint = self:BuildSprint(theme) end
	self:BuildTracker(theme)
	-- Stock addons look for the action bar through these.
	g_wndActionBarResources = self.built.main and self.built.main.wnd
	g_ActionBarLoaded = true
	self.failed = nil
	if self.kb then self.kb.hover = nil end
end

-- The utility, vehicle and pet bars close up around empty slots (no path ability yet, no potions, a
-- vehicle with four abilities). The recall button follows the recall the player picked last.
function AB:Collapse(bar)
	local nShown = 0
	for i, s in ipairs(bar.slots) do
		if s.getId then
			local id = s.getId()
			if id ~= s.id then s.id = id s.btn:SetContentId(id) end
		end
		local content = s.btn:GetContent()
		local bShow = content ~= nil and content.strIcon ~= nil and content.strIcon ~= ""
		-- An empty path slot stays while there is a path ability to pick for it.
		if not bShow and s.path then bShow = #self:PathAbilities() > 0 end
		if bShow then
			nShown = nShown + 1
			local x, y = Cell(bar.def, nShown)
			local size = Cfg(bar.def.key).size
			s.wnd:SetAnchorOffsets(x, y, x + size, y + size)
		end
		if bShow ~= s.shown then s.wnd:Show(bShow) s.shown = bShow end
	end
end

-- Fading: "never" always shows the bar; "combat" shows it in combat or under the mouse; "hover" only
-- under the mouse. Move mode shows everything.
function AB:Fade(bar, bInCombat)
	local mode = Cfg(bar.def.key).fade or "never"
	local bShow = mode == "never" or E:IsMoveMode() or self.kb or bar.wnd:ContainsMouse() or (mode == "combat" and bInCombat)
	local nOpacity = bShow and 1 or 0
	if bar.opacity ~= nOpacity then
		bar.opacity = nOpacity
		bar.wnd:SetOpacity(nOpacity)
	end
end

-- Sprint fills the bar; dashes are a row of ticks on it, one per 100 dash energy. Hidden when both are full.
function AB:UpdateSprint(unit)
	local s = self.sprint
	local nSprint, nSprintMax = unit:GetResource(0) or 0, unit:GetMaxResource(0) or 0
	local nDash, nDashMax = unit:GetResource(7) or 0, unit:GetMaxResource(7) or 0
	local frac = nSprintMax > 0 and math.max(0, math.min(1, nSprint / nSprintMax)) or 0
	if s.frac ~= frac then s.frac = frac s.bar:SetAnchorPoints(0, 0, frac, 1) end
	local nDashes = math.floor(nDashMax / 100)
	if s.nDashes ~= nDashes then
		for _, w in ipairs(s.dashes) do w:Destroy() end
		s.dashes = {}
		for i = 1, nDashes do
			local x = (i - 1) * 18
			s.dashes[i] = G.Create(G.Flat("Dash" .. i, { 0, 0, 0, 0, x, -6, x + 16, -2 }, self.theme.edge, nil, { NoClip = true }), s.wnd)
		end
		s.nDashes = nDashes
	end
	for i, w in ipairs(s.dashes) do
		w:SetBGColor(nDash >= i * 100 and E.Media.bars.focus or E.Media.bars.empty)
	end
	local bShow = E:IsMoveMode() or frac < 1 or nDash < nDashMax
	if s.shown ~= bShow then s.shown = bShow s.wnd:Show(bShow) end
end

function AB:OnNextFrame()
	if self.failed or not self.built then return end
	self.nFrame = (self.nFrame or 0) + 1
	if self.nFrame % 6 ~= 0 then return end
	local ok, err = pcall(function()
		local unit = GameLib.GetPlayerUnit()
		if not unit then return end
		local bInCombat = unit:IsInCombat()
		for key, bar in pairs(self.built) do
			if bar.def.collapse then self:Collapse(bar) end
			if not bar.def.shortcut then self:Fade(bar, bInCombat) end
		end
		if self.sprint then self:UpdateSprint(unit) end
		if self.tracker then self:UpdateTracker() end
		if self.kb then self:UpdateKeybindHover() end
	end)
	if not ok then
		self.failed = true
		E:Print(string.format(L.ABError, tostring(err)))
	end
end

-- The client shows and hides the vehicle bar (set 0) and the pet and floating bars (other sets).
function AB:OnShowActionBarShortcut(nSet, bShow, nShortcuts)
	if nSet == 0 then
		if (bShow or nil) == self.vehicle then return end
		self.vehicle = bShow or nil
	else
		if bShow then
			self.shortcutSet = nSet
		elseif self.shortcutSet == nSet then
			self.shortcutSet = nil
		else
			return
		end
	end
	self:Build()
end

-- Keybind mode (/eui kb): the bars stay shown, the button under the mouse is outlined, and a key pressed
-- binds it to that button's action, taking the key off whatever had it. The changes go to the client
-- through its protected Save button (an ActionConfirmButton the player clicks), as the stock
-- keybinding window does; Cancel or Escape drops them.
function AB:ToggleKeybind(bOn)
	if bOn == nil then bOn = not self.kb end
	if not bOn then
		if self.kb then
			if self.kb.wnd:IsValid() then self.kb.wnd:Destroy() end
			self.kb = nil
			GameLib.PauseGameActionInput(false)
			self:Build()
		end
		return
	end
	if self.kb then return end
	local theme = E:Theme()
	local save = G.Button("Save", { 1, 0, 1, 1, -180, 8, -96, -8 }, L.Save, theme, function() end)
	save.class, save.attrs.ButtonType = "ActionConfirmButton", "PushButton"
	save.on.MouseButtonUp = nil
	local spec = G.Window("EldanUIKeybind", { 0.5, 0, 0.5, 0, -330, 80, 330, 128 }, theme, {
		G.Text("Hint", { 0, 0, 1, 1, 10, 0, -186, 0 }, L.KbHint, { color = theme.text }),
		save,
		G.Button("Cancel", { 1, 0, 1, 1, -90, 8, -6, -8 }, L.Cancel, theme, function() self:ToggleKeybind(false) end),
	})
	spec.on = spec.on or {}
	spec.on.WindowKeyDown = function(wnd, wndControl, strKey, nCode, eModifier) self:OnKeybindKey(strKey, nCode, eModifier) end
	self.kb = { wnd = G.Create(spec, nil), binds = GameLib.GetKeyBindings() }
	self.kb.save = G.Find(self.kb.wnd, "Save")
	self.kb.save:SetActionData(GameLib.CodeEnumConfirmButtonType.SaveKeyBinding, self.kb.binds)
	GameLib.PauseGameActionInput(true)
	self.kb.wnd:SetFocus()
end

function AB:UpdateKeybindHover()
	local kb, hover = self.kb, nil
	if not kb.wnd:IsValid() then return end
	for _, bar in pairs(self.built) do
		for _, s in ipairs(bar.slots) do
			if s.action and s.shown and s.wnd:ContainsMouse() then hover = s end
		end
	end
	if hover ~= kb.hover then
		if kb.hover and kb.hover.wnd:IsValid() then kb.hover.wnd:SetBGColor(self.theme.edge) end
		if hover then hover.wnd:SetBGColor(self.theme.accent) end
		kb.hover = hover
	end
	-- A click on a bar takes the keyboard focus; give it back.
	kb.wnd:SetFocus()
end

function AB:OnKeybindKey(strKey, nCode, eModifier)
	local s = self.kb and self.kb.hover
	local bEscape = tostring(strKey):lower():find("^esc") ~= nil
	if not s then
		if bEscape then self:ToggleKeybind(false) end
		return
	end
	if not bEscape and not GameLib.IsKeyBindable(nCode, eModifier) then return end
	local kbd = GameLib.CodeEnumInputDevice.Keyboard
	local binds = self.kb.binds
	for _, b in ipairs(binds) do
		for _, input in ipairs(b.arInputs or {}) do
			local bSameKey = not bEscape and input.eDevice == kbd and input.nCode == nCode and input.eModifier == eModifier
			if bSameKey or (bEscape and b.strAction == s.action) then input.nCode, input.eModifier = 0, 0 end
		end
		if not bEscape and b.strAction == s.action and b.arInputs and b.arInputs[1] then
			b.arInputs[1].eDevice, b.arInputs[1].nCode, b.arInputs[1].eModifier = kbd, nCode, eModifier
		end
	end
	self.kb.save:SetActionData(GameLib.CodeEnumConfirmButtonType.SaveKeyBinding, binds)
	local m = GameLib.CodeEnumInputModifier
	local strMod = ({ [m.Shift] = "Shift-", [m.Control] = "Ctrl-", [m.Alt] = "Alt-" })[eModifier] or ""
	E:Print(bEscape and string.format(L.KbCleared, s.action) or string.format(L.KbBound, s.action, strMod .. strKey))
end

-- The client applied a key set (our Save, its own keybinding window): leave keybind mode and redraw the
-- keybind text.
function AB:OnKeyBindingUpdated()
	if self.kb then self:ToggleKeybind(false) else self:Build() end
end

local function BarOptions()
	local fades = { { "never", L.FadeNever }, { "combat", L.FadeCombat }, { "hover", L.FadeHover } }
	local opts = {
		{ type = "header", label = L.ActionBarsGeneral },
		{ type = "toggle", label = L.ShowHotkeys, path = "actionbars.hotkeys" },
		{ type = "toggle", label = L.ShowCooldowns, path = "actionbars.cooldowns" },
		{ type = "toggle", label = L.ShowSprint, path = "actionbars.sprint" },
		{ type = "header", label = L.CooldownTracker },
		{ type = "toggle", label = L.ShowBar, path = "actionbars.tracker.enabled" },
		{ type = "range", label = L.IconSize, path = "actionbars.tracker.size", min = 20, max = 64, step = 2 },
	}
	for _, def in ipairs(AB.bars) do
		local p = "actionbars." .. def.key .. "."
		opts[#opts + 1] = { type = "header", label = L[def.label] }
		if not def.shortcut then
			opts[#opts + 1] = { type = "toggle", label = L.ShowBar, path = p .. "enabled" }
			opts[#opts + 1] = { type = "range", label = L.Buttons, path = p .. "buttons", min = 1, max = #def.slots }
			opts[#opts + 1] = { type = "select", label = L.Fade, path = p .. "fade", values = fades }
		end
		opts[#opts + 1] = { type = "range", label = L.PerRow, path = p .. "perRow", min = 1, max = #def.slots }
		opts[#opts + 1] = { type = "range", label = L.ButtonSize, path = p .. "size", min = 20, max = 64, step = 2 }
		opts[#opts + 1] = { type = "range", label = L.Spacing, path = p .. "spacing", min = 0, max = 12 }
	end
	return opts
end

function AB:OnLoad()
	E, G = EldanUI_Shared, EldanUI_Shared.Gui
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.byKey, self.built = {}, {}
	local defaults = { hotkeys = true, cooldowns = true, sprint = true, tracker = { enabled = true, size = 32 } }
	for _, def in ipairs(self.bars) do
		self.byKey[def.key] = def
		defaults[def.key] = { enabled = not def.off, buttons = #def.slots, perRow = def.perRow, size = def.size,
			spacing = GAP_DEFAULT, fade = "never" }
	end
	E:RegisterDefaults("actionbars", defaults)
	E:RegisterOptions("actionbars", L.ActionBars, 20, BarOptions())
	-- Bars the client already shows (a vehicle or a pet bar at login or after /reloadui).
	local nSets = ActionSetLib.CodeEnumShortcutSet and ActionSetLib.CodeEnumShortcutSet.Count or 10
	for nSet = 0, nSets - 1 do
		if GameLib.IsActionBarSetVisible and GameLib.IsActionBarSetVisible(nSet) then
			if nSet == 0 then self.vehicle = true elseif not self.shortcutSet then self.shortcutSet = nSet end
		end
	end
	self:Build()
	E:On("ProfileChanged", function() self:Build() end)
	E:On("ThemeChanged", function() self:Build() end)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^actionbars%.") then self:Build() end
	end)
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
	Apollo.RegisterEventHandler("AbilityBookChange", "OnAbilityBookChange", self)
	Apollo.RegisterEventHandler("ShowActionBarShortcut", "OnShowActionBarShortcut", self)
	E:On("KeybindMode", function() self:ToggleKeybind() end)
	Apollo.RegisterEventHandler("KeyBindingKeyChanged", "OnKeyBindingUpdated", self)
	Apollo.RegisterEventHandler("KeyBindingUpdated", "OnKeyBindingUpdated", self)
	Event_FireGenericEvent("ActionBarLoaded")
	Event_FireGenericEvent("ActionBarReady", self.built.main and self.built.main.wnd)
end

Apollo.RegisterAddon(AB, false, "", { "EldanUI" })
