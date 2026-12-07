-- The level-up window (EldanUI_Windows/LevelUp.lua) against the guide test's stub client (run after
-- tests/communicator.lua): a level shows its abilities, points, stat gains and unlocks; an unlock click fires its
-- event and marks it seen; the arrows page levels; the timer hides it (not under the mouse); path levels; the
-- setting turns it off; a painted look's spark follows the Animations setting.
local E, G = EldanUI_Shared, EldanUI_Shared.Gui
local fired, viewed, printed = {}, {}, {}
Event_FireGenericEvent = function(s) fired[#fired + 1] = s end
local timers = {}
ApolloTimer = { Create = function(n, bRepeat, fn) timers[fn] = n return { Stop = function() timers[fn] = nil end } end }
local hp = 1000
local unit = { GetMaxHealth = function() return hp end, GetAssaultPower = function() return 50 end, GetSupportPower = function() return 40 end }
local function Sp(id) return { GetIcon = function() return "Icon" .. id end } end
GameLib.LevelUpUnlockSystem = { Level = 1, Path = 2 }
GameLib.GetPlayerUnit = function() return unit end
GameLib.GetPlayerLevel = function() return 10 end
GameLib.GetLevelCap = function() return 50 end
GameLib.MarkLevelUpUnlockViewed = function(id) viewed[#viewed + 1] = id or "nil" end
GameLib.GetUnlocksForLevel = function(n, sys)
	if sys == 1 and n == 10 then
		return { { nLevel = 10, strHeader = "AMP point", strDescription = "Spend it in the builder", strIcon = "AmpIcon", nId = 5, nType = 2 },
			{ nLevel = 10, strDescription = "Costume slot 2" }, { strHeader = "New Class Ability!", strDescription = "New one", strIcon = "Missing", nId = 1, nType = 3 },
			{ strHeader = "Contracts", nId = 7, nType = 2, strIcon = "IconSprites:X" } }
	end
	if sys == 2 and n == 3 then return { { strHeader = "Scanbot", strDescription = "New look" } } end
	if n == 13 then error("no data for this level") end
	return {}
end
GameLib.LevelUpUnlock = { Builder_AMPPoint = 5, WorldMapDungeon_Stormtalon = 1, Contracts = 7, Tradeskills = 11, GroupFinder_Dungeons = 12 }
PlayerPathLib = { GetPathLevelCap = function() return 30 end }
GameLib.LevelUpUnlockType = { Class_Feature = 2, Class_Ability = 3 }
Spell = { CodeEnumSpellTag = { Path = 7 } }
AbilityBook = { GetAvailablePower = function() return 2 end, GetAbilitiesList = function(tag)
	if tag == 7 then return { { strName = "Summon", tTiers = { { nLevelReq = 1, splObject = Sp(1) }, { nLevelReq = 3, splObject = Sp(2) } } } } end
	return { { strName = "New one", tTiers = { { nLevelReq = 10, splObject = Sp(3) } } },
		{ strName = "Old one", tTiers = { { nLevelReq = 2, splObject = Sp(4) }, { nLevelReq = 10, splObject = Sp(5) } } } }
end }
E.Print = function(_, s) printed[#printed + 1] = s end
-- Loaded as the client does, through Windows.lua, with a profile saved before the level-up window existed (no
-- windows.levelup) and a player unit at load (a /reloadui in the world): the defaults must be in before it reads them.
local registerDefaults, registerMover = E.RegisterDefaults, E.RegisterMover
E.RegisterDefaults = function(_, k, d) E.Util.MergeDefaults(E.db.profile, { [k] = d }) end
E.db.profile.windows = { comm = { typing = 80 } }
local movers = {}
E.RegisterMover = function(_, k, _, _, d) movers[k] = d end
dofile("EldanUI_Windows/Windows.lua")
dofile("EldanUI_Windows/LevelUp.lua")
local LU = EldanUI_Windows.parts[1]
EldanUI_Windows:OnLoad()
assert(E.db.profile.windows.levelup.time == 15 and E.db.profile.windows.comm.typing == 80, "an old profile gets the level-up defaults")

local mouse, fades = false, {}
local function Hook(w)
	w.GetAnchorOffsets = function() return -220, 150, 220, 250 end
	w.ContainsMouse = function() return mouse end
	w.IsVisible = function(self) return self.shown end
	local function Rec(x)
		x.shown, x.text, x.sprite, x.progress = false, false, false, false
		x.Show = function(self, b) self.shown = b end
		x.SetText = function(self, s) self.text = s end
		x.SetSprite = function(self, s) self.sprite = s end
		x.SetOpacity = function(_, f) fades[#fades + 1] = f end
		x.SetAnchorOffsets = function(self, l, t, r, b) self.top, self.height = t, b - t end
		x.SetProgress = function(self, f) self.progress = f end
		for _, k in ipairs(x.kids or {}) do Rec(k) end
	end
	Rec(w)
end
Hook(LU.wnd)
-- Every rebuild (a new look or profile) gets the same recording window.
local create = G.Create
G.Create = function(...) local w = create(...) if w.name == "EldanLevelUp" then Hook(w) end return w end
local function F(name) return G.Find(LU.wnd, name) end

-- A level: after a second, with the stats that came just before it (as in the client), against the reading kept.
hp = 900
LU:OnPlayerEquippedItemChanged()
hp = 1000
LU:OnPlayerLevelChange(10, 0, 1)
assert(timers.OnLevelReady == 1 and not LU.wnd.shown, "drawn a second later")
LU:OnLevelReady()
assert(LU.wnd.shown and F("Title").text == "Level 10" and F("Sub").text == "You reached level 10!", "level and title")
assert(F("Points").text == "+1 tier points   2 AMP power to spend", "points: " .. F("Points").text)
assert(F("Stats").text == "Max health +100", "stat gains: " .. F("Stats").text)
assert(F("Abil1").shown and F("Abil1").sprite == "Icon3" and not F("Abil2").shown, "a new ability only (not another's later tier)")
assert(F("Row4").shown and not F("Row5").shown, "four unlocks")
assert(G.Find(F("Row1"), "Icon").sprite == "ClientSprites:AmpIcon" and G.Find(F("Row4"), "Icon").sprite == "IconSprites:X", "icons get their sprite set")
assert(G.Find(F("Row3"), "Icon").sprite == "Icon3", "a new ability's unlock takes the ability's own icon")
assert(G.Find(F("Row1"), "Header").text == "AMP point" and G.Find(F("Row2"), "Header").text == "Costume slot 2", "an unlock with no header shows its description")
assert(timers.OnTick and F("Timer").shown and F("Timer").progress == 1, "the timer runs")
-- The lines stack: points at 56, gains under them, the abilities, four rows; the window fits them (342 px).
assert(F("Points").top == 56 and F("Stats").top == 76 and F("AbilLabel").top == 100 and F("Abil1").top == 118 and F("Row1").top == 162, "the lines stack")
assert(LU.wnd.height == 342, "the window fits its rows: " .. tostring(LU.wnd.height))
-- Move mode's handle and putting it back use the drawn size, not the 100 px of the first build.
local d = movers.levelup()
assert(d[8] - d[6] == 342, "the mover is the window's height: " .. (d[8] - d[6]))

-- A click on an unlock does what the stock one did.
LU:Open(1)
assert(fired[#fired] == "LevelUpUnlock_AMPPoint" and viewed[1] == 5, "fires the unlock's event and marks it seen")
LU:Open(2)
assert(#viewed == 1, "no id, nothing to mark: " .. tostring(viewed[2]))
LU:Open(3)
assert(fired[#fired] == "LevelUpUnlock_Class_Ability", "a class ability goes by its type (its id is not an unlock's)")
LU:Open(4)
assert(fired[#fired] == "LevelUpUnlock_PvE_Contracts", "Contracts")
LU:OpenBuilder()
assert(fired[#fired] == "ToggleAbilitiesWindow", "the Action Set Builder button")

-- An unlock no client addon has an event for (Tradeskills, a group finder queue): no event, only marked seen.
local m = LU.Map({ { nId = 11, strHeader = "Tradeskills" }, { nId = 12, strHeader = "Dungeons" }, { nId = 1 } })
assert(m[1].event == nil and m[2].event == nil and m[3].event == "LevelUpUnlock_WorldMapDungeon_Stormtalon", "only events the client knows: " .. tostring(m[1].event))

-- Escape: the window is Escapable; the client closes it, and the timer stops on the next tick.
assert(LU.wnd.node.Escapable == "1", "Escape closes it")
LU.wnd.shown = false
LU:OnTick()
assert(not timers.OnTick, "closed with Escape, the timer stops")
LU:OnPlayerLevelChange(10, 0, 1)
LU:OnLevelReady()

-- The timer: held under the mouse, hides at the end.
mouse = true
for _ = 1, 200 do LU:OnTick() end
assert(LU.wnd.shown, "stays while the mouse is on it")
mouse = false
for _ = 1, 151 do if timers.OnTick then LU:OnTick() end end
assert(not LU.wnd.shown and not timers.OnTick, "hides when its time is up")

-- Paging: another level, nothing new there, no timer.
LU:OnToggleLevelUpUnlockWindow()
assert(LU.wnd.shown and F("Sub").text == "Unlocked at level 10" and not timers.OnTick and not F("Timer").shown, "the browser at your level")
LU:Page(1)
assert(F("Title").text == "Level 11" and G.Find(F("Row1"), "Header").text == "Nothing new unlocks at this level." and not F("Row2").shown, "an empty level")
assert(F("Points").shown == false and F("Stats").shown == false and F("AbilLabel").shown == false, "empty lines hidden")
assert(F("Row1").top == 60 and LU.wnd.height == 138, "an empty level: one row at 60, a 138 px window: " .. tostring(LU.wnd.height))
-- A level whose unlocks cannot be read (the call throws): nothing new, no error.
LU:Page(2)
assert(F("Title").text == "Level 13" and G.Find(F("Row1"), "Header").text == "Nothing new unlocks at this level.", "a level that throws")
-- The ends: no < at level 2 (and paging stops there), no > at the cap.
LU:Show({ kind = "level", level = 3, browse = true })
assert(F("Prev").shown, "< above level 2")
LU:Page(-1)
assert(F("Title").text == "Level 2" and not F("Prev").shown, "no < at level 2")
LU:Page(-1)
assert(F("Title").text == "Level 2", "paging stops at 2")
LU:Show({ kind = "level", level = 49, browse = true })
assert(F("Next").shown, "> under the cap")
LU:Page(1)
assert(not F("Next").shown, "no > at 50")
LU:Show({ kind = "level", level = 10, browse = true })
-- A new look or profile rebuilds the window: an open one stays open, with what it showed.
LU:Build()
assert(LU.wnd.shown and F("Title").text == "Level 10", "a rebuild keeps it open")
LU:OnToggleLevelUpUnlockWindow()
assert(not LU.wnd.shown, "toggles shut")

-- A path level: the path's unlocks and its ability's new tier.
-- Path levels page up to the path's cap (30), not the character's.
LU:Show({ kind = "path", level = 29, browse = true })
assert(F("Next").shown, "> under the path cap")
LU:Page(1)
assert(F("Title").text == "Path level 30" and not F("Next").shown, "no > at path level 30")
-- No GetPathLevelCap (an API older than the list): 30, not the character's 50.
local getCap = PlayerPathLib.GetPathLevelCap
PlayerPathLib.GetPathLevelCap = nil
assert(LU.Cap(true) == 30 and LU.Cap(false) == 50, "the path cap's fallback: " .. LU.Cap(true))
PlayerPathLib.GetPathLevelCap = getCap
LU:Hide()
LU:OnPathLevelUp(3, "You are now a Scanner")
assert(F("Title").text == "Path level 3" and F("Sub").text == "You are now a Scanner" and F("Abil1").sprite == "Icon2", "path level")
assert(G.Find(F("Row1"), "Header").text == "Scanbot", "path unlocks")
LU:Hide()

-- Turned off: nothing shows.
E.db.profile.windows.levelup.enabled = false
timers.OnLevelReady = nil
LU:OnPlayerLevelChange(11, 0, 1)
assert(not timers.OnLevelReady and not LU.pending, "off")
E.db.profile.windows.levelup.enabled = true
E.db.profile.windows.levelup.path = false
LU:OnPathLevelUp(4, "")
assert(not LU.wnd.shown, "path levels off")

-- The slash commands: a preview at the nearest level with unlocks, the fields of an unlock.
-- From level 12 (nothing there, 11 neither) down to 10.
GameLib.GetPlayerLevel = function() return 12 end
E.slash.levelup("test")
GameLib.GetPlayerLevel = function() return 10 end
assert(LU.wnd.shown and F("Title").text == "Level 10" and F("Stats").text:find("Max health %+812"), "the preview, at the nearest level with unlocks: " .. F("Title").text)
E.slash.levelup("dump")
assert(#printed >= 4 and printed[#printed - 3]:find("AMP point | Spend it in the builder | AmpIcon | type 2 id 5", 1, true), "dump: " .. tostring(printed[#printed - 3]))

-- The Menu entry opens the browser.
assert(fired[1] == "InterfaceMenuList_NewAddOn", "listed in the Menu at load")
LU:Hide()
LU:OnEldanLevelUp_Toggle()
assert(LU.wnd.shown and F("Sub").text == "Unlocked at level 10", "the Menu entry opens the browser")
LU:Hide()

-- Once at login: the unseen unlocks, then marked seen; not again.
GameLib.GetPendingLevelUpUnlocks = function() return { { nLevel = 6, strHeader = "Gloves", strDescription = "Gear slot", nId = 9 } } end
LU.reminded = nil
viewed = {}
LU:OnCharacterCreated()
assert(LU.wnd.shown and F("Sub").text == "Unlocks you have not seen yet" and G.Find(F("Row1"), "Header").text == "Gloves" and not F("Row2").shown, "the reminder")
assert(viewed[1] == 9, "shown, so seen")
LU:Hide()
LU:Remind()
assert(not LU.wnd.shown, "once")
-- Ten pending (a jump over several levels): the eight rows shown are marked seen, the other two wait for next time.
local ten = {}
for i = 1, 10 do ten[i] = { strHeader = "Unlock " .. i, nId = 100 + i } end
GameLib.GetPendingLevelUpUnlocks = function() return ten end
LU.reminded, viewed = nil, {}
LU:Remind()
assert(F("Row8").shown and #viewed == 8 and viewed[8] == 108, "only what it showed is marked seen: " .. #viewed)
LU:Hide()
-- No player unit yet (a /reloadui loading before it, with no CharacterCreated after): it tries again a second later.
-- Load could not read the stats either: the retry takes them, so the next level (max health 1000 to 1100) has gains.
GameLib.GetPlayerUnit = function() return nil end
LU.reminded, timers.Remind, LU.stats = nil, nil, nil
LU:Remind()
assert(timers.Remind == 1 and not LU.reminded and not LU.wnd.shown, "no unit: again later")
GameLib.GetPlayerUnit = function() return unit end
hp = 1000
LU:Remind()
assert(LU.wnd.shown and G.Find(F("Row1"), "Header").text == "Unlock 1", "the reminder once the unit is there")
LU:Hide()
hp = 1100
LU:OnPlayerLevelChange(11, 0, 1)
LU:OnLevelReady()
assert(F("Stats").text == "Max health +100", "gains after a reload with no unit at load: " .. F("Stats").text)
LU:Hide()
LU:Page(1)
assert(G.Find(F("Row1"), "Header").text == "Nothing new unlocks at this level.", "paging leaves the reminder's list")
LU:Hide()

-- The fade in: with Animations on from 0 to 1; off, none.
fades = {}
LU:Show({ kind = "level", level = 10, browse = true })
assert(fades[1] == 0 and fades[2] == 1, "fades in with Animations on")
E.db.profile.general.skin = { border = "full", anim = false }
fades = {}
LU:Show({ kind = "level", level = 10, browse = true })
assert(#fades == 0, "no fade with Animations off")
LU:Hide()

-- A painted look: the spark behind the level, still with Animations off.
dofile("EldanUI/Looks.lua")
LU.view = nil
E.db.profile.general.skin = { border = "crystal", bar = "look", panel = "look", accent = "cyan", anim = false }
LU:Build()
local burst = G.Find(LU.wnd, "Burst")
assert(burst and burst.node.Sprite == "EldanLook_crystal_spark_still", "the spark, still: " .. tostring(burst and burst.node.Sprite))
E.db.profile.general.skin.anim = true
LU:Build()
assert(G.Find(LU.wnd, "Burst").node.Sprite == "EldanLook_crystal_spark", "the spark, animated")
-- Drawn last, over the painted frame and the title strip; the timer in the title colour, not the frame's purple.
local fill = G.Find(LU.wnd, "Fill").kids
assert(fill[#fill].name == "Burst", "the spark is the last child: " .. tostring(fill[#fill].name))
assert(F("Timer").node.BarColor == "ffffffff" and E:Theme().accent == "ffb044ff", "the timer is not the frame's colour: " .. tostring(F("Timer").node.BarColor))
E.db.profile.general.skin = nil
G.Create, E.RegisterDefaults, E.RegisterMover = create, registerDefaults, registerMover
print("level-up tests passed")
