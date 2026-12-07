-- Eldan UI level-up window: replaces the stock LevelUpUnlocks (its fanfare, reminders and "what unlocks at level N"
-- browser). It lists itself in the Menu ("Level unlocks", the browser) and, once at login, shows the unlocks not
-- seen yet. On a level (PlayerLevelChange) or a path level (PathLevelUp) it shows what is new: the abilities that
-- open at that level (icons with their tooltips), the points to spend, the stat gains, and the level's unlocks (gear
-- and costume slots, tiers, AMPs, zones, features). Clicking an unlock does what the stock one did: fires its event
-- (the Action Set Builder, the map...) and marks it seen. The arrows page through the other levels' unlocks, so the
-- stock browser is not missed. It hides after a while (not while the mouse is on it); a bar shows the time left.
-- /eui levelup: the browser at your level; /eui levelup test: a preview; /eui levelup dump: an unlock's fields.

local W = EldanUI_Windows
local LU = { key = "levelup", defaults = { enabled = true, path = true, time = 15 } }
W.parts[#W.parts + 1] = LU
local E, G, L

local STRINGS = {
	WindowsLevelUp = "Level up", LvlShow = "Show the level-up window", LvlPath = "Also for path levels",
	LvlTime = "Seconds on screen (0: until closed)", LvlMover = "Level up",
	LvlTitle = "Level %d", LvlPathTitle = "Path level %d", LvlReached = "You reached level %d!",
	LvlBrowse = "Unlocked at level %d", LvlNothing = "Nothing new unlocks at this level.",
	LvlAbilities = "New abilities", LvlPoints = "+%d tier points", LvlAmp = "%d AMP power to spend", LvlAttr = "Attribute points: %d",
	LvlHealth = "Max health +%d", LvlAssault = "Assault power +%d", LvlSupport = "Support power +%d",
	LvlBuilder = "Action Set Builder", LvlClose = "Close", LvlMenu = "Level unlocks", LvlUnseen = "Unlocks you have not seen yet",
}

-- ponytail: ROWS unlock rows and no scroll; the reminder marks seen only those it showed, so the rest come next time.
-- A scrolling list if a level ever has more.
local WIN_W, HEAD, ICON, ABILS, ROW, ROWS, PAD = 440, 26, 36, 9, 34, 8, 8
local Y_SUB, Y_POINTS, Y_STATS, Y_ABILS = HEAD + 8, HEAD + 30, HEAD + 50, HEAD + 74

local function Cfg() return E.db.profile.windows.levelup end

-- Data ---------------------------------------------------------------------------------------------------------------

-- The level's unlocks. Each (seen in the client): nId (a GameLib.LevelUpUnlock value), nType (a LevelUpUnlockType),
-- nLevel, nSystem, strHeader ("New Dungeon!"), strDescription ("Stormtalon's Lair"), strIcon (no sprite set in the
-- name), bViewed, nExtraData.
function LU.Unlocks(nLevel, eSystem)
	local ok, list = pcall(GameLib.GetUnlocksForLevel, nLevel, eSystem)
	return LU.Map(ok and list)
end

-- The event a click fires, as the stock window did (other addons open the builder, the map... on it):
-- LevelUpUnlock_<the unlock's name, less "Builder_">; four kinds go by their type (a class ability, an attribute, a
-- path item or title) and Contracts is PvE_Contracts. Only the LevelUpUnlock_* events the client's addons handle
-- (KNOWN, from the API list); the other unlocks (group finder queues, tradeskills, expeditions...) fire nothing.
local BY_TYPE = { Class_Ability = true, Class_Attribute = true, Path_Item = true, Path_Title = true }
local RENAME = { Contracts = "PvE_Contracts" }
local KNOWN = { "^AbilityTier%d$", "^AMP", "^Character_", "^GroupFinder_General$", "^Inventory_Salvage$", "^LASSlot%d$",
	"^NewTierPoint$", "^PvE_Contracts$", "^TierPointSystem$", "^WorldMap" }
local function Event(u)
	for name, val in pairs(GameLib.LevelUpUnlockType or {}) do
		if val == u.nType and BY_TYPE[name] then return "LevelUpUnlock_" .. name end
	end
	for name, val in pairs(GameLib.LevelUpUnlock or {}) do
		if val == u.nId then
			name = RENAME[name] or (name:gsub("^Builder_", ""))
			for _, k in ipairs(KNOWN) do if name:find(k) then return "LevelUpUnlock_" .. name end end
			return
		end
	end
end

function LU.Map(list)
	local out = {}
	for _, u in ipairs(list or {}) do
		local icon = u.strIcon or ""
		out[#out + 1] = {
			header = u.strHeader or u.strDescription or "",
			desc = u.strHeader and u.strDescription or "",
			icon = (icon == "" or icon:find(":")) and icon or "ClientSprites:" .. icon,
			event = Event(u),
			id = u.nId,
		}
	end
	return out
end

-- Abilities that open at nLevel: a class ability's first tier (its later tiers are bought with points), any tier of
-- a path ability (they come with path levels). tag: Spell.CodeEnumSpellTag.Path for the path's.
function LU.Abilities(nLevel, tag)
	local out = {}
	for _, a in ipairs(AbilityBook.GetAbilitiesList(tag) or {}) do
		for i, t in ipairs(a.tTiers or {}) do
			if i > 1 and not tag then break end
			if t.nLevelReq == nLevel and t.splObject then out[#out + 1] = { name = a.strName, spell = t.splObject } break end
		end
	end
	return out
end

-- The level cap: the path's for path levels.
function LU.Cap(path)
	local f = GameLib.GetLevelCap
	if path then f = PlayerPathLib and PlayerPathLib.GetPathLevelCap end
	local ok, n = pcall(f)
	return ok and tonumber(n) or (path and 30 or 50)
end

local function Stats()
	local u = GameLib.GetPlayerUnit()
	if not u then return nil end
	return { hp = u:GetMaxHealth() or 0, ap = u:GetAssaultPower() or 0, sp = u:GetSupportPower() or 0 }
end

-- What went up between two Stats() readings, as text (empty when nothing did or one is missing).
function LU.Gains(before, after)
	if not (before and after) then return "" end
	local out = {}
	for _, s in ipairs({ { "hp", L.LvlHealth }, { "ap", L.LvlAssault }, { "sp", L.LvlSupport } }) do
		local d = math.floor((after[s[1]] or 0) - (before[s[1]] or 0) + 0.5)
		if d > 0 then out[#out + 1] = string.format(s[2], d) end
	end
	return table.concat(out, "   ")
end

-- Build --------------------------------------------------------------------------------------------------------------

-- The mover's place and size: the window's height as last drawn, so move mode's handle covers it and putting it
-- back (move mode's Done, a profile change) keeps its size.
local function Default() return { 0.5, 0, 0.5, 0, -WIN_W / 2, 150, WIN_W / 2, 150 + (LU.height or Y_ABILS) } end

function LU:Build()
	-- A new look or profile rebuilds it: an open window stays open.
	local open = self.wnd and self.wnd:IsValid() and self.wnd:IsVisible()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	local theme = E:Theme()
	local skin = theme.skin
	local kids = {}
	local function Small(name, a, fn, text) return G.Button(name, a, text, theme, fn) end
	for _, k in ipairs({
		G.Text("Title", { 0, 0, 1, 0, 10, 0, -96, HEAD }, "", { color = theme.title }),
		Small("Prev", { 1, 0, 1, 0, -90, 3, -66, HEAD - 3 }, function() self:Page(-1) end, "<"),
		Small("Next", { 1, 0, 1, 0, -62, 3, -38, HEAD - 3 }, function() self:Page(1) end, ">"),
		Small("Close", { 1, 0, 1, 0, -28, 3, -6, HEAD - 3 }, function() self:Hide() end, "x"),
		G.Text("Sub", { 0, 0, 1, 0, PAD, Y_SUB, -PAD, Y_SUB + 20 }, "", { color = theme.text }),
		G.Text("Points", { 0, 0, 1, 0, PAD, Y_POINTS, -PAD, Y_POINTS + 18 }, "", { color = theme.accent }),
		G.Text("Stats", { 0, 0, 1, 0, PAD, Y_STATS, -PAD, Y_STATS + 18 }, "", { color = theme.textDim }),
		G.Text("AbilLabel", { 0, 0, 1, 0, PAD, Y_ABILS, -PAD, Y_ABILS + 16 }, L.LvlAbilities, { color = theme.textDim }),
	}) do kids[#kids + 1] = k end
	for i = 1, ABILS do
		local x = PAD + (i - 1) * (ICON + 6)
		kids[#kids + 1] = { name = "Abil" .. i, anchor = { 0, 0, 0, 0, x, 0, x + ICON, ICON },
			attrs = { Picture = true, IgnoreMouse = false, BGColor = "ffffffff" },
			on = { GenerateTooltip = function(w, wndControl)
				local a = self.view and self.view.abilities[i]
				if w == wndControl and a and Tooltip and Tooltip.GetSpellTooltipForm then Tooltip.GetSpellTooltipForm(self, w, a.spell) end
			end } }
	end
	for i = 1, ROWS do
		kids[#kids + 1] = { name = "Row" .. i, anchor = { 0, 0, 1, 0, PAD, 0, -PAD, ROW - 2 }, attrs = { IgnoreMouse = false },
			on = { MouseButtonUp = function(w, wndControl) if w == wndControl then self:Open(i) end end },
			children = {
				G.Flat("Back", G.Fill(0), theme.bgLight),
				{ name = "Icon", anchor = { 0, 0.5, 0, 0.5, 3, -14, 31, 14 }, attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" } },
				G.Text("Header", { 0, 0, 1, 0, 38, 1, -4, 17 }, "", { color = theme.text }),
				G.Text("Desc", { 0, 0, 1, 0, 38, 16, -4, ROW - 3 }, "", { color = theme.textDim }),
			} }
	end
	kids[#kids + 1] = G.Button("Builder", { 0, 1, 0, 1, PAD, -36, PAD + 160, -12 }, L.LvlBuilder, theme, function() self:OpenBuilder() end)
	kids[#kids + 1] = G.Button("Done", { 1, 1, 1, 1, -PAD - 90, -36, -PAD, -12 }, L.LvlClose, theme, function() self:Hide() end)
	-- The title colour: a look's accent is its frame's edge colour too (Astral Crystal), and the bar on it vanished.
	kids[#kids + 1] = G.Bar("Timer", { 0, 1, 1, 1, PAD, -8, -PAD, -4 }, theme.title, nil, theme)
	-- A painted look's spark flares at the level (its still twin with Animations off). The last child: as the first it
	-- was hidden under the painted frame (in the client).
	if skin.spark then
		kids[#kids + 1] = { name = "Burst", anchor = { 0, 0, 0, 0, -10, -18, 38, 30 }, attrs = { Sprite = skin.spark, Picture = true, BGColor = "ffffffff", IgnoreMouse = true, NoClip = true } }
	end
	self.wnd = G.Create(G.Window("EldanLevelUp", Default(), theme, kids, { Escapable = true }, { header = HEAD }), nil)
	E:RegisterMover("levelup", self.wnd, L.LvlMover, Default)
	G.Find(self.wnd, "Timer"):SetMax(1)
	self.wnd:Show(false, true)
	if self.view then self:Draw() end
	if open then self.wnd:Show(true, true) end
end

-- Show ----------------------------------------------------------------------------------------------------------------

-- v: { kind = "level" or "path", level, browse (no timer), sub, tier, amp, attr, before (Stats()) }.
function LU:Show(v)
	v.system = v.kind == "path" and GameLib.LevelUpUnlockSystem.Path or GameLib.LevelUpUnlockSystem.Level
	self.view = v
	self:Draw()
	local wnd = self.wnd
	local anim = E:Skin().anim
	if anim then wnd:SetOpacity(0) end
	wnd:Show(true, true)
	if anim then wnd:SetOpacity(1, 4) end
	local t = Cfg().time or 0
	self.left, self.total = t, t
	if self.timer then self.timer:Stop() self.timer = nil end
	if t > 0 and not v.browse then self.timer = ApolloTimer.Create(0.1, true, "OnTick", self) end
	G.Find(wnd, "Timer"):Show(self.timer ~= nil, true)
	if self.timer then G.SetProgress(G.Find(wnd, "Timer"), 1) end
end

function LU:Draw()
	local v, wnd = self.view, self.wnd
	local path = v.kind == "path"
	v.unlocks = v.list or LU.Unlocks(v.level, v.system)
	v.abilities = LU.Abilities(v.level, path and Spell.CodeEnumSpellTag.Path or nil)
	-- A new class ability's unlock names a sprite the client may not have (seen: Icon_SkillEngineer_Energy_Trail):
	-- the ability's own icon instead.
	local icons = {}
	for _, a in ipairs(v.abilities) do if a.name then icons[a.name] = a.spell:GetIcon() end end
	for _, u in ipairs(v.unlocks) do u.icon = icons[u.desc] or u.icon end
	G.Find(wnd, "Title"):SetText(string.format(path and L.LvlPathTitle or L.LvlTitle, v.level))
	G.Find(wnd, "Sub"):SetText(v.sub or string.format(L.LvlBrowse, v.level))
	local pts = {}
	if (v.tier or 0) > 0 then pts[#pts + 1] = string.format(L.LvlPoints, v.tier) end
	if (v.amp or 0) > 0 then pts[#pts + 1] = string.format(L.LvlAmp, v.amp) end
	if (v.attr or 0) > 0 then pts[#pts + 1] = string.format(L.LvlAttr, v.attr) end
	-- The lines stack up: the empty ones give their room away.
	local y = Y_POINTS
	for _, line in ipairs({ { "Points", table.concat(pts, "   ") }, { "Stats", v.gains or "" } }) do
		local w = G.Find(wnd, line[1])
		w:SetText(line[2])
		w:Show(line[2] ~= "", true)
		if line[2] ~= "" then w:SetAnchorOffsets(PAD, y, -PAD, y + 18) y = y + 20 end
	end
	y = y + 4
	local n = math.min(#v.abilities, ABILS)
	G.Find(wnd, "AbilLabel"):Show(n > 0, true)
	if n > 0 then
		G.Find(wnd, "AbilLabel"):SetAnchorOffsets(PAD, y, -PAD, y + 16)
		y = y + 18
	end
	for i = 1, ABILS do
		local a, icon = v.abilities[i], G.Find(wnd, "Abil" .. i)
		icon:Show(a ~= nil, true)
		if a then
			local x = PAD + (i - 1) * (ICON + 6)
			icon:SetAnchorOffsets(x, y, x + ICON, y + ICON)
			icon:SetSprite(a.spell:GetIcon())
		end
	end
	if n > 0 then y = y + ICON + 8 end
	local rows = math.max(1, math.min(#v.unlocks, ROWS))
	for i = 1, ROWS do
		local u, row = v.unlocks[i], G.Find(wnd, "Row" .. i)
		local bShow = i <= rows
		row:Show(bShow, true)
		if bShow then
			row:SetAnchorOffsets(PAD, y, -PAD, y + ROW - 2)
			G.Find(row, "Header"):SetText(u and u.header or L.LvlNothing)
			G.Find(row, "Desc"):SetText(u and u.desc or "")
			G.Find(row, "Icon"):SetSprite(u and u.icon or "")
			row:SetTooltip(u and u.desc or "")
			y = y + ROW
		end
	end
	G.Find(wnd, "Prev"):Show(v.level > 2, true)
	G.Find(wnd, "Next"):Show(v.level < LU.Cap(path), true)
	LU.height = y + 44 -- the buttons and the timer under the rows
	local l, t, r = wnd:GetAnchorOffsets()
	wnd:SetAnchorOffsets(l, t, r, t + LU.height)
end

function LU:Hide()
	if self.timer then self.timer:Stop() self.timer = nil end
	if self.wnd and self.wnd:IsValid() then self.wnd:Show(false, true) end
end

function LU:OnTick()
	if not self.wnd:IsVisible() then return self:Hide() end -- closed with Escape
	if self.wnd:ContainsMouse() then self.left = self.total else self.left = self.left - 0.1 end
	G.SetProgress(G.Find(self.wnd, "Timer"), math.max(0, self.left / self.total))
	if self.left <= 0 then self:Hide() end
end

-- The arrows: another level's unlocks and abilities, as the stock browser showed them (no timer while paging).
function LU:Page(d)
	local v = self.view
	if not v then return end
	self:Show({ kind = v.kind, level = math.max(2, v.level + d), browse = true })
end

-- An unlock's own action (what the stock window did on a click), and it is seen.
function LU:Open(i)
	local u = self.view and self.view.unlocks[i]
	if not u then return end
	if u.event then Event_FireGenericEvent(u.event) end
	if u.id and GameLib.MarkLevelUpUnlockViewed then GameLib.MarkLevelUpUnlockViewed(u.id, true) end
end

function LU:OpenBuilder() Event_FireGenericEvent("ToggleAbilitiesWindow") end

-- Events -------------------------------------------------------------------------------------------------------------

-- The stats came before the level (seen in the client: max health already up at PlayerLevelChange), so the gains are
-- against a reading kept from before: at load, after a change of gear and after each level. A second after the
-- level the new ones are surely in. ponytail: a buff changing max health between readings shows in the gains.
function LU:Keep() self.stats = Stats() end
LU.OnPlayerEquippedItemChanged = LU.Keep

function LU:OnPlayerLevelChange(nLevel, nAttributePoints, nAbilityPoints)
	if not Cfg().enabled then return end
	local amp = AbilityBook.GetAvailablePower and AbilityBook.GetAvailablePower() or 0
	self.pending = { kind = "level", level = nLevel, sub = string.format(L.LvlReached, nLevel), tier = nAbilityPoints,
		attr = nAttributePoints, amp = amp, before = self.stats or Stats() }
	self.timerLevel = ApolloTimer.Create(1, false, "OnLevelReady", self)
end

function LU:OnLevelReady()
	local v = self.pending
	if not v then return end
	self.pending = nil
	self.stats = Stats()
	v.gains = LU.Gains(v.before, self.stats)
	self:Show(v)
end

function LU:OnPathLevelUp(nLevel, strMessage)
	if not (Cfg().enabled and Cfg().path) then return end
	self:Show({ kind = "path", level = nLevel, sub = strMessage ~= "" and strMessage or nil })
end

-- Once at login: the unlocks not seen yet, if any; shown here, they count as seen (the stock reminder's job).
-- No player yet (a /reloadui can load before it, and no CharacterCreated follows): again a second later, and then the
-- stats reading the next level's gains need, which load could not take either.
function LU:Remind()
	if self.reminded then return end
	if not GameLib.GetPlayerUnit() then
		self.timerRemind = ApolloTimer.Create(1, false, "Remind", self)
		return
	end
	self.stats = self.stats or Stats()
	self.reminded = true
	local ok, raw = pcall(GameLib.GetPendingLevelUpUnlocks)
	local list = LU.Map(ok and raw)
	if not Cfg().enabled or #list == 0 then return end
	self:Show({ kind = "level", level = GameLib.GetPlayerLevel() or 1, sub = L.LvlUnseen, list = list })
	for i = 1, math.min(#list, ROWS) do
		if list[i].id then GameLib.MarkLevelUpUnlockViewed(list[i].id, true) end
	end
end
function LU:OnCharacterCreated() self:Keep() self:Remind() end

-- Our entry in the Menu: the browser.
function LU:OnInterfaceMenuListHasLoaded()
	Event_FireGenericEvent("InterfaceMenuList_NewAddOn", L.LvlMenu, { "EldanLevelUp_Toggle", "", "" })
end

-- What the stock window's menu entry and key sent, and our Menu entry.
function LU:OnToggleLevelUpUnlockWindow()
	if self.wnd:IsVisible() then return self:Hide() end
	self:Show({ kind = "level", level = GameLib.GetPlayerLevel() or 1, browse = true })
end
LU.OnToggleLevelUpUnlocks = LU.OnToggleLevelUpUnlockWindow
LU.OnEldanLevelUp_Toggle = LU.OnToggleLevelUpUnlockWindow

function LU:Slash(strRest)
	if strRest == "test" then
		-- The nearest level at or under yours with something to show, as a real level-up would draw it.
		local n = math.max(2, GameLib.GetPlayerLevel() or 2)
		while n > 2 and #LU.Unlocks(n, GameLib.LevelUpUnlockSystem.Level) == 0 do n = n - 1 end
		local s = Stats()
		local before = s and { hp = s.hp - 812, ap = s.ap - 24, sp = s.sp - 24 }
		return self:Show({ kind = "level", level = n, sub = string.format(L.LvlReached, n), tier = 1, amp = 1, gains = LU.Gains(before, s) })
	elseif strRest == "dump" then
		-- Every unlock of the level shown (else yours), its fields as the client gives them.
		local n = self.view and self.view.level or GameLib.GetPlayerLevel() or 2
		local ok, list = pcall(GameLib.GetUnlocksForLevel, n, GameLib.LevelUpUnlockSystem.Level)
		for _, u in ipairs(ok and list or {}) do
			E:Print(string.format("%d: %s | %s | %s | type %s id %s", n, tostring(u.strHeader), tostring(u.strDescription), tostring(u.strIcon), tostring(u.nType), tostring(u.nId)))
		end
		return
	end
	self:OnToggleLevelUpUnlockWindow()
end

function LU:Options()
	return {
		{ type = "header", label = L.WindowsLevelUp },
		{ type = "toggle", label = L.LvlShow, path = "windows.levelup.enabled" },
		{ type = "toggle", label = L.LvlPath, path = "windows.levelup.path" },
		{ type = "range", label = L.LvlTime, path = "windows.levelup.time", min = 0, max = 60, step = 5 },
	}
end

function LU:OnLoad(e)
	E, G, L = e, e.Gui, e.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self:Build()
	E:On("ThemeChanged", function() self:Build() end)
	E:On("ProfileChanged", function() self:Build() end)
	E.slash.levelup = function(s) self:Slash(s) end
	for _, ev in ipairs({ "PlayerLevelChange", "PathLevelUp", "ToggleLevelUpUnlockWindow", "ToggleLevelUpUnlocks", "EldanLevelUp_Toggle",
		"CharacterCreated", "InterfaceMenuListHasLoaded", "PlayerEquippedItemChanged" }) do
		Apollo.RegisterEventHandler(ev, "On" .. ev, self)
	end
	self:OnInterfaceMenuListHasLoaded()
	self:Keep()
	self:Remind()
end
