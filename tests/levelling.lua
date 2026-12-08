-- The levelling guide (EldanUI_Levelling) against the guide test's stub client (run after tests/levelup.lua): the step
-- model (accept, objectives, turn-in, out of order, abandoned, skipped and blocked, a login part way, filters), the
-- arrow's angle and its fallback to the game's waypoint, the dialog automation (Shift, reward choices, quests not on
-- the route), the step frame's buttons, the recorder and the shipped route data.
local E, G = EldanUI_Shared, EldanUI_Shared.Gui

-- A made-up route: quest 1 (accept, two objectives at one place, turn in), quest 2 needs 1, quest 3 needs 1 or 9,
-- a Soldier path mission, a Human-only step, a level gate, a "go there".
local route = { steps = {
	{ k = "accept", q = 1, npc = 10, nt = 501, t = 601, w = 7, at = { 0, 0, 0 } },
	{ k = "obj", q = 1, objs = { 0, 1 }, w = 7, at = { 100, 0, 0 } },
	{ k = "turnin", q = 1, npc = 10, w = 7, at = { 0, 0, 0 }, fix = "#900@abcdef1" },
	{ k = "accept", q = 2, pre = { 1 }, npc = 11, w = 7, at = { 0, 0, 50 } },
	{ k = "path", m = 33, path = 0, t = 700, w = 7, at = { 10, 0, 10 }, opt = 1 },
	{ k = "turnin", q = 2, npc = 11, w = 7, at = { 0, 0, 50 } },
	{ k = "accept", q = 3, pre = { 1, 9 }, pany = 1, race = { "Human" }, w = 7, at = { 5, 0, 5 } },
	{ k = "turnin", q = 3, race = { "Human" }, w = 7, at = { 5, 0, 5 } },
	{ k = "level", lv = 5 },
	{ k = "goto", w = 7, at = { 200, 0, 0 }, r = 30 },
} }

-- The game: quest states, objective counts, the player.
local states, objectives, missions = {}, {}, {}
local me = { level = 3, path = 0, race = "Human", class = 1, x = 0, z = 0, fx = 0, fz = -1, world = 7 }
local rt = {
	state = function(q) return states[q] or "none" end,
	objective = function(q, i) local o = (objectives[q] or {})[i] return o and o[1] or 0, o and o[2] or 1 end,
	level = function() return me.level end, path = function() return me.path end, class = function() return me.class end,
	race = function(name) return name == me.race end, mission = function(m) return missions[m] == true end,
	faction = function() return "exile" end, world = function() return me.world end,
	pos = function() return me.x, 0, me.z, me.fx, me.fz end,
}
local cfg = { paths = true, events = true, challenges = false, group = false, autoAccept = true, autoTurnin = true }
local function St() return { done = {}, skipped = {}, q = {} } end

dofile("EldanUI_Levelling/Steps.lua")
local LV = EldanUI_Levelling
local function Current(st) local _, c = LV.States(route, rt, st or St(), cfg) return c end

-- Accept: only its own quest moves it on.
assert(Current() == 1, "a new character starts on the first step")
states[3] = "accepted"
assert(Current() == 1, "an accept advances only on its own quest (quest 3 accepted, step 1 still open)")
states[3] = nil
states[1] = "accepted"
assert(Current() == 2, "accepting quest 1 moves on to its objectives")
-- Objectives: every listed objective counts, or the quest achieved.
objectives[1] = { [0] = { 3, 3 }, [1] = { 1, 4 } }
assert(Current() == 2, "one objective of two done: still on it")
objectives[1][1] = { 4, 4 }
assert(Current() == 3, "both objectives done: the turn-in")
objectives[1] = nil
states[1] = "achieved"
assert(Current() == 3, "achieved: the objectives are done")
-- Out of order: a later quest done first marks its steps; the pointer stays on the first open one.
states[3] = "completed"
local all = LV.States(route, rt, St(), cfg)
assert(all[7].state == "done" and all[8].state == "done" and Current() == 3, "quest 3 done out of order: its steps done, still on step 3")
states[3] = nil
-- A quest done that needs quest 1 proves quest 1 done (a chain is done in order), even if the client forgot it.
states[2] = "completed"
assert(LV.States(route, rt, St(), cfg)[3].state == "done", "quest 2 done proves quest 1's turn-in")
states[2] = nil
-- Abandoned (the client forgets it): its accept is open again.
states[1] = nil
assert(Current() == 1, "an abandoned quest reopens its accept")
-- Failed: back to its accept.
states[1] = "botched"
assert(Current() == 1, "a failed quest: accept it again")
states[1] = nil

-- A login part way: the client reports what is done; a quest it forgot is proved by a later one in the log.
states[1], states[2] = "completed", "completed"
assert(Current() == 5, "a login with quests 1 and 2 done lands on the path mission between them")
states[1] = nil
states[2] = "accepted"
local st = St()
local _, c, done = LV.States(route, rt, st, cfg)
assert(done[1] and c == 5, "quest 1 forgotten by the client, proved by quest 2 in the log: on the path mission (" .. tostring(c) .. ")")
-- The saved record keeps quests the client no longer reports.
states[2] = nil
st.q[1] = true
assert(Current(st) == 4, "a quest done long ago, kept in the saved record: on quest 2's accept")

-- Filters: another race, another path, path missions off.
states[1], states[2] = "completed", "completed"
missions[33] = true
assert(Current() == 7, "a Human gets the Human-only step")
me.race = "Aurin"
assert(Current() == 9, "an Aurin does not: on to the level gate")
me.race, missions[33] = "Human", nil
me.path = 1
assert(LV.States(route, rt, St(), cfg)[5].state == "hidden", "another path's mission is hidden")
me.path = 0
cfg.paths = false
assert(LV.States(route, rt, St(), cfg)[5].state == "hidden", "path missions off: hidden")
cfg.paths = true

-- Skipped and blocked: skipping quest 1 skips its steps and blocks quest 2 (needs 1), not quest 3 (1 or 9).
states, missions = {}, {}
st = St()
LV.Skip(route, st, 2)
local s = LV.States(route, rt, st, cfg)
assert(s[1].state == "skipped" and s[3].state == "skipped", "skipping a step skips its whole quest")
assert(s[4].state == "blocked" and s[4].needs == 1 and s[6].state == "blocked", "a skipped quest blocks the quests that need it")
assert(s[7].state == "open", "one of several needed is still possible: not blocked")
-- The rows under the current step (5, past quest 2's accept): quest 2 once, as its first blocked step, then the open ones.
local _, cur = LV.States(route, rt, st, cfg)
local rows = LV.Rows(route, s, cur, 3)
assert(cur == 5 and rows[1] == 4 and rows[2] == 7, "the blocked quest skipped past comes first, once: " .. table.concat(rows, ","))
-- The current quest's objectives done come first, marked by their state, the latest two of them (room for one step
-- ahead); another quest's done objectives (quest 41, taken at the same hub) are not shown.
local hub = { steps = { { k = "obj", q = 41, obj = 0 }, { k = "obj", q = 40, obj = 0 }, { k = "obj", q = 40, obj = 1 },
	{ k = "obj", q = 40, obj = 2 }, { k = "obj", q = 40, obj = 3 }, { k = "turnin", q = 40 }, { k = "turnin", q = 41 } } }
local hs = {}
for i = 1, 7 do hs[i] = { state = i <= 4 and "done" or "open" } end
local hr = LV.Rows(hub, hs, 5, 3)
assert(table.concat(hr, ",") == "3,4,6", "quest 40's latest two objectives done, then its hand-in: " .. table.concat(hr, ","))
hr = LV.Rows(hub, hs, 7, 3)
assert(table.concat(hr, ",") == "1", "on quest 41's hand-in: its objective done; quest 40's are not its own: " .. table.concat(hr, ","))
-- A quest blocked earlier: its row, the latest done objective and still one step ahead (the hand-in).
local bl = { steps = { { k = "obj", q = 9, obj = 0 }, { k = "obj", q = 40, obj = 0 }, { k = "obj", q = 40, obj = 1 },
	{ k = "obj", q = 40, obj = 2 }, { k = "turnin", q = 40 } } }
local bs = { { state = "blocked", needs = 8 }, { state = "done" }, { state = "done" }, { state = "open" }, { state = "open" } }
hr = LV.Rows(bl, bs, 4, 3)
assert(table.concat(hr, ",") == "3,1,5", "blocked row, latest done, hand-in still in view: " .. table.concat(hr, ","))
-- Only done objectives and group steps: a skipped objective is not shown as done; a done group step is.
local gr = { steps = { { k = "group", q = 40, obj = 0 }, { k = "obj", q = 40, obj = 1 }, { k = "obj", q = 40, obj = 2 },
	{ k = "turnin", q = 40 } } }
hr = LV.Rows(gr, { { state = "done" }, { state = "skipped" }, { state = "open" }, { state = "open" } }, 3, 3)
assert(table.concat(hr, ",") == "1,4", "the done group step, not the skipped objective: " .. table.concat(hr, ","))
-- Skipped, then done anyway: its follow-ups are open again, whether the client says it is done or a follow-up in the
-- log proves it.
states[1] = "completed"
s = LV.States(route, rt, st, cfg)
assert(s[4].state == "open" and s[6].state == "open", "quest 1 skipped but completed: quest 2 open, not " .. s[4].state)
states[1], states[2] = nil, "accepted"
s = LV.States(route, rt, st, cfg)
assert(s[1].state == "done" and s[6].state == "open", "quest 1 skipped, quest 2 taken: quest 2's steps open, not " .. s[6].state)
states[2] = nil
LV.Unskip(route, st, 2)
assert(LV.States(route, rt, st, cfg)[4].state == "open", "back: unskipped, the follow-up opens")
-- Everything before here done.
for _, sig in ipairs(LV.SigsBefore(route, 4)) do st.done[sig] = true end
assert(Current(st) == 4 and not st.q[1], "marking everything before step 4 done (in st.done only: Back can undo it)")

-- A chain: skipping A blocks B (needs A) and C (needs B).
local chain = { steps = { { k = "accept", q = 50, w = 7 }, { k = "accept", q = 51, pre = { 50 }, w = 7 }, { k = "accept", q = 52, pre = { 51 }, w = 7 } } }
st = St()
LV.Skip(chain, st, 1)
s = LV.States(chain, rt, st, cfg)
assert(s[2].state == "blocked" and s[3].state == "blocked" and s[3].needs == 51, "a skipped quest blocks the whole chain after it")
-- Class, group quests and challenges.
local kinds = { steps = { { k = "accept", q = 60, cls = 2, w = 7 }, { k = "group", q = 61, obj = 0, w = 7 }, { k = "challenge", w = 7 } } }
s = LV.States(kinds, rt, St(), cfg)
assert(s[1].state == "hidden" and s[2].state == "hidden" and s[3].state == "hidden", "another class's step, group quests and challenges off: hidden")
me.class, cfg.group, cfg.challenges = 2, true, true
s = LV.States(kinds, rt, St(), cfg)
assert(s[1].state == "open" and s[2].state == "open" and s[3].state == "open", "that class, group quests and challenges on: shown")
me.class, cfg.group, cfg.challenges = 1, false, false
-- A public event: a side step, done when the character's record has it won (the client keeps none); hidden when off.
local evRoute = { steps = { { k = "event", e = 154, t = 213800, w = 7, at = { 0, 0, 0 }, opt = 1 } } }
st = St()
s = LV.States(evRoute, rt, st, cfg)
assert(s[1].state == "open", "a public event not yet won: open")
st.ev = { [154] = true }
s = LV.States(evRoute, rt, st, cfg)
assert(s[1].state == "done", "a public event won: done")
assert(LV.Sig(evRoute.steps[1], 1) == "event:154:", "an event step's key names its event: " .. LV.Sig(evRoute.steps[1], 1))
cfg.events = false
s = LV.States(evRoute, rt, St(), cfg)
assert(s[1].state == "hidden", "public events off: hidden")
cfg.events = true
-- A public event that needs level 47: kept, but skipped (and not side content) below 47; open from 47 on.
local bossRoute = { steps = { { k = "event", e = 169, ml = 47, w = 7, at = { 1, 0, 0 }, opt = 1 } } }
local lv0 = me.level
me.level = 6
s = LV.States(bossRoute, rt, St(), cfg)
assert(s[1].state == "skipped" and s[1].auto == "underlevel", "an event for level 47 at level 6: skipped, got " .. s[1].state)
assert(#LV.Side(bossRoute, s, rt, 3) == 0, "an event for level 47 at level 6: not side content")
me.level = 47
s = LV.States(bossRoute, rt, St(), cfg)
assert(s[1].state == "open" and #LV.Side(bossRoute, s, rt, 3) == 1, "an event for level 47 at level 47: open, side content")
me.level = lv0

-- Look-ahead and the level gate.
s = LV.States(route, rt, St(), cfg)
local nexts = LV.Next(s, 1, 3)
assert(#nexts == 3 and nexts[1] == 2 and nexts[3] == 4, "the next three open steps")
me.level = 5
assert(LV.Done(route.steps[9], 9, rt, St(), {}), "the level gate at level 5")
me.level = 3

-- Outlevelled: a side quest more than cfg.outlevel levels below the player is skipped (not once taken); a quest the
-- chain needs is kept, grey.
local low = { steps = {
	{ k = "accept", q = 20, ql = 2, w = 7, at = { 0, 0, 0 } }, { k = "turnin", q = 20, w = 7, at = { 0, 0, 0 } },
	{ k = "accept", q = 22, ql = 2, opt = 1, w = 7, at = { 0, 0, 0 } }, { k = "turnin", q = 22, w = 7, at = { 0, 0, 0 } },
	{ k = "accept", q = 21, ql = 9, pre = { 20 }, w = 7, at = { 0, 0, 0 } },
} }
states = {}
cfg.outlevel = 3
me.level = 5
s = LV.States(low, rt, St(), cfg)
assert(s[3].state == "open" and not s[3].grey and not s[1].grey, "3 levels above a level 2 quest at gap 3 is not outlevelled (level 5)")
me.level = 7
s = LV.States(low, rt, St(), cfg)
assert(s[3].state == "skipped" and s[4].state == "skipped" and s[3].auto == "outlevelled", "a side quest 5 levels below: skipped")
assert(s[1].state == "open" and s[1].grey and s[2].grey, "a quest the chain needs, 5 levels below: kept, grey")
assert(s[5].state == "open" and not s[5].grey, "a quest at your level is not grey")
states[22] = "accepted"
assert(LV.States(low, rt, St(), cfg)[4].state == "open", "an outlevelled side quest already taken is kept")
states[22] = nil
cfg.outlevel = 0
assert(LV.States(low, rt, St(), cfg)[3].state == "open", "gap 0: never skipped")
cfg.outlevel, me.level = nil, 3

-- Under-level: the next quest needs level 5 at level 3: a level step before it, with side content nearby (the path
-- mission at 10 m before the side quest at 50 m; not one that is gated too, not one in another world).
local gated = { steps = {
	{ k = "accept", q = 30, ql = 3, w = 7, at = { 0, 0, 0 } },
	{ k = "accept", q = 31, ql = 6, ml = 5, pre = { 30 }, w = 7, at = { 0, 0, 100 } },
	{ k = "accept", q = 32, ql = 4, opt = 1, w = 7, at = { 50, 0, 0 } },
	{ k = "path", m = 34, path = 0, opt = 1, w = 7, at = { 10, 0, 0 } },
	{ k = "accept", q = 33, ql = 6, ml = 6, opt = 1, w = 7, at = { 5, 0, 0 } },
	{ k = "accept", q = 35, ql = 4, opt = 1, w = 8, at = { 1, 0, 0 } },
} }
states = { [30] = "completed" }
local gs, gc = LV.States(gated, rt, St(), cfg)
assert(gc == 2 and LV.UnderLevel(gated, gc, rt, St()) == 5, "quest 31 needs level 5 at level 3: under-level")
local side = LV.Side(gated, gs, rt, 3)
assert(#side == 2 and side[1] == 4 and side[2] == 3, "side content nearest first, not gated, this world: " .. table.concat(side, ","))
me.level = 5
assert(LV.UnderLevel(gated, gc, rt, St()) == nil, "at level 5: not under-level")
me.level = 3
local past = St()
past.done["under:31"] = true
assert(LV.UnderLevel(gated, gc, rt, past) == nil, "the player went on anyway: no level step")
states = {}

-- The arrow's angle: facing north (-z), a target east is 90 degrees clockwise, west 270, behind 180; facing east,
-- north is 270.
local function near(a, b) return math.abs(a - b) < 0.001 end
assert(near(LV.Angle(0, 0, 0, -1, 10, 0), 90), "facing north, east: 90, got " .. LV.Angle(0, 0, 0, -1, 10, 0))
assert(near(LV.Angle(0, 0, 0, -1, -10, 0), 270), "facing north, west: 270")
assert(near(LV.Angle(0, 0, 0, -1, 0, 10), 180), "facing north, south: 180")
assert(near(LV.Angle(0, 0, 0, -1, 0, -10), 0), "facing north, north: straight ahead")
assert(near(LV.Angle(0, 0, 1, 0, 0, -10), 270), "facing east, north: 270")
assert(near(LV.Angle(100, 100, 0, -1, 110, 90), 45), "from (100, 100) facing north, north-east: 45")
assert(near(LV.Distance(0, 0, 30, 40), 50), "distance")
-- The addon, loaded as the client does --------------------------------------------------------------------------
local nav, printed, selected, shift, art = {}, {}, {}, false, false
local registerDefaults, registerMover, registerOptions, on, print_ = E.RegisterDefaults, E.RegisterMover, E.RegisterOptions, E.On, E.Print
E.RegisterDefaults = function(_, k, d) E.Util.MergeDefaults(E.db.profile, { [k] = d }) end
local movers, options = {}, nil
E.RegisterMover = function(_, k, _, _, d) movers[k] = d end
E.RegisterOptions = function(_, id, _, _, o) options = o end
local handlers = {}
E.On = function(_, name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
E.Print = function(_, str) printed[#printed + 1] = str end
E.db.char = {}
local timers = {}
ApolloTimer = { Create = function(n, _, fn) timers[fn] = n return {} end }
Apollo.IsShiftKeyDown = function() return shift end
Apollo.IsSpriteLoaded = function(name) return art and name == "EldanArrow_holo" end
Apollo.GetString = function(id) return "T" .. id end
Apollo.GetTextWidth = function(_, str) return #str * 6 end -- 6 px a character
local uiScale = 1
Apollo.GetConsoleVariable = function(name) return name == "ui.Scale" and uiScale or nil end
GameLib.SetNavPoint = function(p, zone) nav[#nav + 1] = { "set", p.x, p.z, zone } end
GameLib.ShowNavPointHintArrow = function() nav[#nav + 1] = { "hint" } end
GameLib.ClearNavPoint = function() nav[#nav + 1] = { "clear" } end
GameLib.GetCurrentZoneMap = function() return { id = 35 } end
GameLib.GetCurrentWorldId = function() return me.world end
GameLib.CodeEnumRace = { Human = 1, Aurin = 4 }
GameLib.CodeEnumInputMouse = GameLib.CodeEnumInputMouse or { Left = 0, Right = 1 }
GameLib.CodeEnumInputMouse.Right = GameLib.CodeEnumInputMouse.Right or 1
local unit = { GetLevel = function() return me.level end, GetRaceId = function() return me.race == "Human" and 1 or 4 end,
	GetClassId = function() return me.class end, GetFaction = function() return me.factionId or 167 end,
	GetPosition = function() return { x = me.x, y = 0, z = me.z } end, GetFacing = function() return { x = me.fx, y = 0, z = me.fz } end }
GameLib.GetPlayerUnit = function() return unit end
Quest = { QuestState_Accepted = 1, QuestState_Achieved = 2, QuestState_Completed = 3, QuestState_Botched = 4, QuestState_Abandoned = 5 }
local CODE = { accepted = 1, achieved = 2, completed = 3, botched = 4 }
local abandoned, canAbandon, objText = {}, true, nil
local function QuestObj(q)
	return { GetState = function() return CODE[states[q]] or 0 end, GetId = function() return q end, GetTitle = function() return nil end,
		GetObjectiveCompleted = function(_, i) local o = (objectives[q] or {})[i] return o and o[1] or 0 end,
		GetObjectiveNeeded = function(_, i) local o = (objectives[q] or {})[i] return o and o[2] or 1 end,
		GetObjectiveDescription = function(_, i) return objText or "Do thing " .. i end,
		CanAbandon = function() return canAbandon end, Abandon = function() abandoned[#abandoned + 1] = q end }
end
-- As the client: GetQuest gives nil for every quest; the quests the player has met (here, those with a state) are in
-- the episodes, the completed ones only when asked for them (true).
local episodeArgs = {}
QuestLib = { GetQuest = function() return nil end, IsInitialized = function() return true end,
	GetAllEpisodes = function(bAll)
		episodeArgs[#episodeArgs + 1] = bAll
		local list = {}
		for q, st in pairs(states) do
			if bAll == true or st ~= "completed" then list[#list + 1] = QuestObj(q) end
		end
		return { { GetAllQuests = function() return list end } }
	end }
PlayerPathLib.GetPlayerPathType = function() return me.path end
PlayerPathLib.GetEpisodes = function() return {} end
DialogResponse = { DialogResponseType_ViewQuestAccept = 1, DialogResponseType_QuestAccept = 2, DialogResponseType_ViewQuestComplete = 3,
	DialogResponseType_QuestComplete = 4, DialogResponseType_Goodbye = 5 }
local responses = {}
local dialogState = 0
DialogSys = { GetResponses = function() return responses end, GetState = function() return dialogState end, DialogState_TopicChoice = 1, DialogState_QuestAccept = 2, DialogState_QuestComplete = 3 }
-- The dialog event as the client sends it: nothing is selected inside it (client check: a Select there made the
-- server shut the window); the Select comes on the timer, once.
local function Show(eState, quest)
	local n = #selected
	dialogState = eState
	LV:OnDialog_ShowState(eState, quest)
	assert(#selected == n, "no Select inside the dialog event")
	LV:OnSelectLater()
	local m = #selected
	LV:OnSelectLater()
	assert(#selected == m, "the timer's Select runs once")
end
local function Response(q, t, reward)
	return { GetQuestId = function() return q end, GetType = function() return t end, GetRewardId = function() return reward or 0 end,
		Select = function() selected[#selected + 1] = { q, t, reward } end }
end

-- Every build of the step frame and the arrow records what it shows.
local function Hook(w)
	w.IsVisible = function(self) return self.shown end
	local function Rec(x)
		x.shown, x.text = false, ""
		x.Show = function(self, b) self.shown = b end
		x.SetText = function(self, str) self.text = str end
		if x.node and x.node.Class == "MLWindow" then -- the client has SetAML on an MLWindow (and an EditBox) only
			x.SetAML = function(self, aml) -- the text it shows, a line a paragraph, as SetText would have put it
				self.aml = aml
				self.text = aml:gsub("</P><P[^>]*>", "\n"):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&")
			end
		else
			x.SetAML = function(self) error("SetAML on a " .. tostring(self.node and self.node.Class) .. ": " .. tostring(self.name)) end
		end
		x.SetData = function(self, d) self.data = d end
		x.GetData = function(self) return self.data end
		x.SetRotation = function(self, deg) self.rotation = deg end
		x.SetTextColor = function(self, c) self.color = c end
		x.SetTooltip = function(self, str) self.tip = str end
		x.SetOpacity = function(self, n) self.opacity = n end
		for _, k in ipairs(x.kids or {}) do Rec(k) end
	end
	Rec(w)
end
local create = G.Create
G.Create = function(...) local w = create(...) if w.name == "EldanLevelling" or w.name == "EldanLevellingArrow" then Hook(w) end return w end

EldanUI_Levelling_Data = { ["exile:1-15"] = route }
for _, f in ipairs({ "Levelling", "Arrow", "Window", "Dialog", "Recorder", "Pins" }) do dofile("EldanUI_Levelling/" .. f .. ".lua") end
local realRt = LV.rt
LV.rt = setmetatable({}, { __index = function(_, k) return LV._rt[k] end })
LV._rt = {}
for k, v in pairs(rt) do LV._rt[k] = v end
states, objectives, missions = {}, {}, {}
local events, registerEvent = {}, Apollo.RegisterEventHandler
Apollo.RegisterEventHandler = function(ev, fn) events[ev] = fn end
LV:OnLoad()
Apollo.RegisterEventHandler = registerEvent
for ev, fn in pairs({ QuestInit = "Refresh", QuestStateChanged = "OnQuestStateChanged", QuestObjectiveUpdated = "OnObjective",
	PlayerLevelChange = "OnLevel", ChangeWorld = "OnWorld", PlayerPathMissionComplete = "OnMission", CombatLogDeath = "OnDeath", PublicEventEnd = "OnEventEnd", SoldierHoldoutEnd = "OnHoldoutEnd",
	UnitEnteredCombat = "OnUnitEnteredCombat", Dialog_ShowState = "OnDialog_ShowState", Dialog_Close = "OnDialogClose" }) do
	assert(events[ev] == fn and LV[fn], "the event " .. ev .. " goes to " .. fn)
end
assert(E.db.profile.levelling.pointer == "arrow" and E.db.profile.levelling.autoAccept == true, "the defaults are in")
assert(timers.OnTick == 0.5, "the half-second tick")
assert(movers.levelling and movers.levellingArrow, "both windows are movable")
local function F(name) return G.Find(LV.wnd, name) end
-- The arrow's art per look: the holo set (tinted with the accent) for Full holo, Clean, Tactical and Flat; the painted
-- looks their own, untinted. Every sprite named in Sprites.xml, its texture in the media folder.
local want = { full = "holo", clean = "holo", tactical = "holo", flat = "holo", crystal = "crystal", neon = "neon", obsidian = "obsidian" }
local xml = io.open("EldanUI/Sprites.xml"):read("*a")
for border, set in pairs(want) do
	local arrow, ring, tint = LV.ArrowArt(E:Skin({ border = border, bar = "look", panel = "look", accent = "cyan", anim = true }))
	assert(arrow == "EldanArrow_" .. set and ring == "EldanRing_" .. set, "look " .. border .. " uses the " .. set .. " arrow, not " .. arrow)
	assert((tint == nil) == (set == "holo"), "look " .. border .. ": " .. (set == "holo" and "tinted with the accent" or "untinted"))
	for _, sprite in ipairs({ arrow, ring }) do
		local file = xml:match('Name="' .. sprite .. '".-Texture="EldanUI\\media\\([^"]+)"')
		assert(file and io.open("EldanUI/media/" .. file:gsub("\\", "/")), "sprite " .. sprite .. " in Sprites.xml with its texture")
	end
end
for border in pairs(E.SkinBorders) do assert(want[border], "the arrow test knows the look " .. border) end
-- Which pointer: ours by default, the game's waypoint without the arrow's art; the settings.
local a, n = LV.Pointers("arrow", true)
assert(a and not n, "the arrow by default")
a, n = LV.Pointers("arrow", false)
assert(not a and n, "the arrow's sprite missing: the game's waypoint")
a, n = LV.Pointers("nav", true)
assert(not a and n, "the waypoint setting")
a, n = LV.Pointers("both", true)
assert(a and n, "both")
a, n = LV.Pointers("none", true)
assert(not a and not n, "none")


-- The frame on the first step: the game's words (the quest title text id, the giver's name), the next three.
assert(LV.key == "exile:1-15" and LV.current == 1, "the route for an Exile at level 3")
assert(F("Current").text == "Accept: T601" and F("Sub").text == "from T501", "the step's words from the game: " .. F("Current").text)
-- Quest 1 is not met yet, so the client has no quest object for it: each objective by number, with the quest's title
-- from its accept step in the route.
assert(F("Next1").text:find("Objective 1: T601", 1, true) and F("Next1").text:find("Objective 2: T601", 1, true), "the next step: both objectives, by number: " .. F("Next1").text)
-- A row is one line: the objectives joined with spaces, each on its own line in the tooltip (client check: 10520's
-- second objective ran below the third row into the buttons).
assert(not F("Next1").text:find("\n") and F("Next1").text:find("T601  Objective 2", 1, true), "a row: one line: " .. F("Next1").text)
assert(F("Next1").tip:sub(1, #LV.Text(route.steps[2])) == LV.Text(route.steps[2]) and F("Next1").tip:find("\n"), "a row's tooltip: each objective on its line: " .. F("Next1").tip)
-- A row too long for its 280 px keeps the font's size and is cut with "..." (client check: 10520's joined objectives
-- shrank to half size). Here 20 px a character.
assert(F("Next1").node.AutoScaleTextOff == "1", "a row: the client does not shrink it")
local textWidth0 = Apollo.GetTextWidth
Apollo.GetTextWidth = function(_, str) return #str * 20 end
LV:Refresh()
assert(F("Next1").text:sub(-3) == "..." and #F("Next1").text * 20 <= 280, "a long row: cut to 280 px: " .. F("Next1").text)
assert(F("Next1").tip:sub(1, #LV.Text(route.steps[2])) == LV.Text(route.steps[2]), "a cut row: the whole step in its tooltip: " .. F("Next1").tip)
Apollo.GetTextWidth = textWidth0
LV:Refresh()
-- The game's markup is not shown: a link tag keeps only its words (client check: 4526's objective).
assert(LV.Plain('Investigate <text Link="Location:9706">ship wreckage</text> near') == "Investigate ship wreckage near" and LV.Plain("a < b") == "a < b",
	"markup stripped: " .. LV.Plain('Investigate <text Link="Location:9706">ship wreckage</text> near'))
states[1] = "accepted"
LV:Refresh()
assert(F("Current").text:find("Do thing 0", 1, true) and F("Current").text:find("Do thing 1", 1, true), "accepted: both objectives in the game's words, from the episodes: " .. F("Current").text)
assert(episodeArgs[#episodeArgs] == true, "the episodes with the completed quests (true)")
objText = 'Investigate <text Link="Location:9706">ship wreckage</text> near'
LV:Refresh()
assert(F("Current").text:find("Investigate ship wreckage near", 1, true) and not F("Current").text:find("<"), "an objective's markup stripped: " .. F("Current").text)
objText = nil
states[1] = nil
LV:Refresh()
-- The arrow without its art: the game's waypoint, once, at the step's place.
assert(not LV.wndArrow.shown and nav[1][1] == "set" and nav[1][2] == 0 and nav[1][4] == 35 and nav[2][1] == "hint", "no arrow art: the waypoint")
local nNav = #nav
LV:Point()
assert(#nav == nNav, "the waypoint is set once per place, not every tick")
-- With the art: our arrow turns to the place; the waypoint is let go.
art = true
me.x, me.z = 0, 0
states[1] = "accepted"
LV:Refresh()
assert(LV.wndArrow.shown and nav[#nav][1] == "clear", "with the art: our arrow, the waypoint cleared")
assert(near(G.Find(LV.wndArrow, "Arrow").rotation, 90), "the arrow points east to the objectives: " .. tostring(G.Find(LV.wndArrow, "Arrow").rotation))
assert(G.Find(LV.wndArrow, "Distance").text == "100 m" and F("Distance").text == "100 m", "the distance, in the arrow and the frame")
me.x = 95
LV:Tick()
assert(G.Find(LV.wndArrow, "Ring").shown and not G.Find(LV.wndArrow, "Arrow").shown, "there: the ring")
me.x = 0
-- The live count: a step of two objectives counts the objectives done, not their counts added (client check: a done
-- objective of 1 and one of 100 showed "1 / 101"); one objective shows its own count.
objectives[1] = { [0] = { 1, 1 }, [1] = { 0, 100 } }
LV:Refresh()
assert(F("Count").text == "1 / 2", "the live count, objectives done: " .. F("Count").text)
assert(LV.Count({ k = "obj", q = 1, obj = 1 }) == "0 / 100", "one objective: its own count")
objectives[1][2] = { 0, 0 }
assert(LV.Count({ k = "obj", q = 1, obj = 2 }) == nil, "one objective the log does not count: no count, not 0 / 0")
objectives[1][2] = nil
-- Each objective of the current step marked done or open, live from QuestObjectiveUpdated (client check: three open
-- marks and nothing done).
assert(F("Current").text == "+  Do thing 0\no  Do thing 1", "the current step's objectives marked: " .. F("Current").text)
assert(LV.HeadAml("+  A & B <x>\nC", "ff010203") == '<P Font="' .. E.Media.fontBold .. '" TextColor="ff6fcf6f">+  A &amp; B &lt;x&gt;</P>'
	.. '<P Font="' .. E.Media.fontBold .. '" TextColor="ff010203">C</P>', "the header's text escaped for AML: " .. LV.HeadAml("+  A & B <x>\nC", "ff010203"))
-- Client check: the done line of the header kept the look's colour; only the rows below were green.
assert(F("Current").aml:find('TextColor="ff6fcf6f">+  Do thing 0</P>', 1, true)
	and F("Current").aml:find('TextColor="' .. E:Theme().accent .. '">o  Do thing 1</P>', 1, true), "the done line green, the open one the look's: " .. F("Current").aml)
objectives[1] = { [0] = { 1, 1 }, [1] = { 37, 100 } }
LV:OnObjective(QuestObj(1), 1)
assert(F("Current").text == "+  Do thing 0\no  Do thing 1" and F("Count").text == "1 / 2", "37 of 100: still open")
objectives[1] = { [0] = { 2, 3 }, [1] = { 0, 4 } }
LV:Refresh()
assert(F("Current").text == "o  Do thing 0\no  Do thing 1" and F("Count").text == "0 / 2", "none done: both open")
objectives[1] = { [0] = { 0, 0 }, [1] = { 0, 0 } }
LV:Refresh()
assert(F("Current").text == "o  Do thing 0\no  Do thing 1" and F("Count").text == "0 / 2", "an objective needing 0 is not done")
objectives[1] = { [0] = { 2, 3 }, [1] = { 0, 4 } }

-- Dialog: Shift held, a quest not on the route, a reward choice; then the hand-in.
objectives[1] = { [0] = { 3, 3 }, [1] = { 4, 4 } }
LV:Refresh()
assert(LV.current == 3, "on the turn-in")
-- On the hand-in, the quest's objectives done stay in view, marked done in green, until it is handed in.
assert(F("Next1").text == "+  Do thing 0  Do thing 1" and F("Next1").color == "ff6fcf6f", "the objectives done, shown done: " .. F("Next1").text)
assert(F("Next2").text:sub(1, 3) == "o  " and F("Next2").color == E:Theme().textDim, "the next step still open: " .. F("Next2").text)
-- On the hand-in screen itself the client still lists the View response (reward id 0): it is not selected (client
-- check: selecting it talked to the NPC again and the server shut the reward screen as it opened).
responses = { Response(1, DialogResponse.DialogResponseType_ViewQuestComplete, 0), Response(1, DialogResponse.DialogResponseType_QuestComplete, 5),
	Response(1, DialogResponse.DialogResponseType_QuestComplete, 6) }
Show(DialogSys.DialogState_QuestComplete, QuestObj(1))
assert(#selected == 0 and F("Sub").text == "Pick your reward.", "a reward choice is never picked, nor its View on its own screen: the frame says so")
-- Another quest done leaves the line; its own quest done (the reward picked by hand) clears it.
LV:OnQuestStateChanged(QuestObj(98), Quest.QuestState_Completed)
assert(LV.rewardPending == 1, "another quest done: still pick your reward")
local rewardWas = LV.rewardPending
LV.rewardPending = 99
LV:OnQuestStateChanged(QuestObj(99), Quest.QuestState_Completed)
assert(LV.rewardPending == nil, "the quest done: 'Pick your reward' cleared")
for _, st in ipairs({ "Abandoned", "Botched" }) do
	LV.rewardPending = 99
	LV:OnQuestStateChanged(QuestObj(99), Quest["QuestState_" .. st])
	assert(LV.rewardPending == nil, "the quest " .. st:lower() .. ": 'Pick your reward' cleared")
end
LV.rewardPending = 99
LV:OnQuestStateChanged(QuestObj(99), Quest.QuestState_Achieved)
assert(LV.rewardPending == 99, "the quest only achieved: still pick your reward")
LV.rewardPending = rewardWas
-- 'Nevermind' (or Escape) on the reward screen goes back to the topic list: the guide does not open that screen again
-- in this dialog (client check: it reopened 0.05 s later and the player could not get out), even after other screens.
Show(DialogSys.DialogState_TopicChoice, QuestObj(1))
assert(#selected == 0, "the reward screen left: its View is not selected again")
Show(DialogSys.DialogState_TopicChoice, nil)
assert(#selected == 0, "the reward screen left, a screen later: its View is still not selected")
-- A new dialog: from the topic list the View response is what opens that screen.
LV:OnDialogClose()
Show(DialogSys.DialogState_TopicChoice, QuestObj(1))
assert(#selected == 1 and selected[1][2] == DialogResponse.DialogResponseType_ViewQuestComplete, "the topic list: the hand-in's View is selected")
-- A screen the guide acted on is not left: the same quest's View is still taken in that dialog (a quest taken and
-- handed in at one NPC).
LV:OnDialogClose()
selected = {}
local viewAndDone = responses
responses = { Response(1, DialogResponse.DialogResponseType_QuestComplete, 0) }
Show(DialogSys.DialogState_QuestComplete, QuestObj(1))
assert(#selected == 1, "the hand-in with no reward choice, selected on its screen")
responses = viewAndDone
Show(DialogSys.DialogState_TopicChoice, QuestObj(1))
assert(#selected == 2 and selected[2][2] == DialogResponse.DialogResponseType_ViewQuestComplete, "the guide's own screen moved on from: its View is still taken")
-- That quest's screen shown again, now with a reward choice, and left: left this time (the guide's earlier pick is
-- for an earlier screen).
Show(DialogSys.DialogState_QuestComplete, QuestObj(1))
Show(DialogSys.DialogState_TopicChoice, QuestObj(1))
assert(#selected == 2, "the quest's screen shown again and left: its View not taken")
-- The same screen's event twice before the guide's pick: still the guide's screen, not one left.
LV:OnDialogClose()
selected = {}
responses = { Response(1, DialogResponse.DialogResponseType_QuestComplete, 0) }
dialogState = DialogSys.DialogState_QuestComplete
LV:OnDialog_ShowState(DialogSys.DialogState_QuestComplete, QuestObj(1))
Show(DialogSys.DialogState_QuestComplete, QuestObj(1))
responses = viewAndDone
Show(DialogSys.DialogState_TopicChoice, QuestObj(1))
assert(#selected == 2 and selected[2][2] == DialogResponse.DialogResponseType_ViewQuestComplete, "one screen's event twice, then the guide's pick: not left")
-- The View picked on the topic list is dropped when the hand-in screen comes before the timer (with a reward choice,
-- or Shift held, it picks nothing itself): selecting it there would shut that screen.
selected = {}
dialogState = DialogSys.DialogState_TopicChoice
LV:OnDialog_ShowState(DialogSys.DialogState_TopicChoice, QuestObj(1))
dialogState = DialogSys.DialogState_QuestComplete
LV:OnDialog_ShowState(DialogSys.DialogState_QuestComplete, QuestObj(1))
LV:OnSelectLater()
assert(#selected == 0, "a pick from the last screen is not applied to the next")
LV:OnDialogClose() -- a new dialog (the reward screen above was left)
dialogState = DialogSys.DialogState_TopicChoice
LV:OnDialog_ShowState(DialogSys.DialogState_TopicChoice, QuestObj(1))
dialogState = DialogSys.DialogState_QuestComplete -- the screen changed, no event seen yet
LV:OnSelectLater()
assert(#selected == 0, "the dialog's state moved on by the timer: nothing selected")
-- A second event in the same state with Shift held: the guide stands back, the first pick too.
LV:OnDialogClose()
dialogState = DialogSys.DialogState_TopicChoice
LV:OnDialog_ShowState(DialogSys.DialogState_TopicChoice, QuestObj(1))
shift = true
LV:OnDialog_ShowState(DialogSys.DialogState_TopicChoice, QuestObj(1))
shift = false
LV:OnSelectLater()
assert(#selected == 0, "Shift held on the next event: the earlier pick is dropped")
local cfgOn = { autoAccept = true, autoTurnin = true }
assert(LV.PickResponse({ Response(1, DialogResponse.DialogResponseType_ViewQuestAccept) }, { [1] = "accept" }, cfgOn, true) == nil,
	"on the accept screen: its View is not selected")
selected = {}
-- On the accept screen of the next quest (step 4) the View is listed before the accept: the accept is selected.
responses = { Response(2, DialogResponse.DialogResponseType_ViewQuestAccept), Response(2, DialogResponse.DialogResponseType_QuestAccept) }
Show(DialogSys.DialogState_QuestAccept, nil)
assert(#selected == 1 and selected[1][2] == DialogResponse.DialogResponseType_QuestAccept, "the accept screen: the accept, not its View")
-- Nevermind on a wanted quest's accept screen (Shift held there, so the guide stood back), then the topic list: its
-- View is not picked again in this dialog; in the next one it is.
LV:OnDialogClose()
selected = {}
shift = true
Show(DialogSys.DialogState_QuestAccept, QuestObj(2))
shift = false
responses = { Response(2, DialogResponse.DialogResponseType_ViewQuestAccept) }
Show(DialogSys.DialogState_TopicChoice, nil)
assert(#selected == 0, "the accept screen left: its View is not selected again")
LV:OnDialogClose()
Show(DialogSys.DialogState_TopicChoice, nil)
assert(#selected == 1 and selected[1][2] == DialogResponse.DialogResponseType_ViewQuestAccept, "a new dialog: the accept's View is selected")
LV:OnDialogClose()
selected = {}
dialogState = DialogSys.DialogState_QuestAccept
-- On the timer the picked quest's response is taken, not the first of that type (another quest's listed first).
selected = {}
responses = { Response(2, DialogResponse.DialogResponseType_QuestAccept) }
LV:OnDialog_ShowState(DialogSys.DialogState_QuestAccept, nil)
responses = { Response(77, DialogResponse.DialogResponseType_QuestAccept), Response(2, DialogResponse.DialogResponseType_QuestAccept) }
LV:OnSelectLater()
assert(#selected == 1 and selected[1][1] == 2, "the picked quest's response, not another quest's: " .. tostring(selected[1] and selected[1][1]))
selected = {}
responses = { Response(1, DialogResponse.DialogResponseType_QuestComplete, 0) }
shift = true
Show(0, QuestObj(1))
assert(#selected == 0, "Shift held stops it")
shift = false
responses = { Response(77, DialogResponse.DialogResponseType_ViewQuestAccept), Response(1, DialogResponse.DialogResponseType_Goodbye) }
Show(0, nil)
assert(#selected == 0, "a quest not on the route is not touched")
responses = { Response(1, DialogResponse.DialogResponseType_QuestComplete, 0) }
Show(0, QuestObj(1))
assert(#selected == 1 and selected[1][1] == 1, "the hand-in with no reward choice is selected")
-- Deferred: on a 0.05 s timer; a dialog closed first, or a response gone by then, is not selected.
selected = {}
LV:OnDialog_ShowState(0, QuestObj(1))
assert(timers.OnSelectLater == 0.05, "the Select on a 0.05 s timer")
LV:OnDialogClose()
LV:OnSelectLater()
assert(#selected == 0, "the dialog closed before the timer: nothing selected")
LV:OnDialog_ShowState(0, QuestObj(1))
responses = { Response(1, DialogResponse.DialogResponseType_Goodbye) }
LV:OnSelectLater()
assert(#selected == 0, "the response gone by the timer: nothing selected")
responses = { Response(1, DialogResponse.DialogResponseType_QuestComplete, 0) }
selected = {}
Show(0, QuestObj(1))
E.db.profile.levelling.autoTurnin = false
Show(0, QuestObj(1))
assert(#selected == 1, "auto hand-in off: nothing")
E.db.profile.levelling.autoTurnin = true
-- A quest the route wants next (look-ahead) is accepted too.
responses = { Response(2, DialogResponse.DialogResponseType_ViewQuestAccept) }
Show(0, nil)
assert(#selected == 2 and selected[2][1] == 2, "the next quest's accept, from the look-ahead")
-- The progress figure counts only this character's steps: another race's are not done.
assert(LV.Progress({ { state = "done" }, { state = "open" }, { state = "hidden" }, { state = "hidden" } }) == 50, "progress: hidden steps are not counted")
me.race = "Aurin"
LV:Refresh()
assert(F("Progress").text == "25%", "an Aurin with 2 of its 8 steps done: 25% (another race's 2 steps not counted): " .. F("Progress").text)
me.race = "Human"
LV:Refresh()
-- An Aurin at the end of the shared part of a route that goes on for Humans only: no route yet, not "finished".
keep = LV.route
LV.route = { steps = { { k = "accept", q = 40, w = 7, at = { 0, 0, 0 } }, { k = "accept", q = 41, race = { "Human" }, w = 7, at = { 0, 0, 0 } } } }
states[40], me.race = "accepted", "Aurin"
LV:Refresh()
assert(LV.current == nil and F("Current").text == E.L.LvlNoRoute, "the route goes on for another race: no route yet: " .. F("Current").text)
me.race = "Human"
states[41] = "accepted"
LV:Refresh()
assert(F("Current").text == E.L.LvlDoneAll, "every quest done: finished")
states[40], states[41], LV.route = nil, nil, keep
LV:Refresh()
-- The step menu: skip, everything before, point here; abandon only for a quest in the log.
local function Labels(items) local out = {} for _, it in ipairs(items) do out[#out + 1] = it[1] end return table.concat(out, "|") end
states[2] = nil
assert(Labels(LV:MenuItems(4)) == table.concat({ E.L.LvlSkipQuest, E.L.LvlDoneBefore, E.L.LvlPointHere }, "|"), "a quest not taken: no abandon")
states[2] = "accepted"
LV:OnQuestStateChanged(QuestObj(2), Quest.QuestState_Accepted) -- the quest's event makes the lookup again
local items = LV:MenuItems(4)
assert(items[4] and items[4][1] == E.L.LvlAbandon, "a quest in the log: abandon")
items[4][2]()
assert(abandoned[1] == 2, "abandon abandons that quest")
states[2] = nil
LV:Menu(4)
assert(LV.wndMenu, "the menu opens")
-- The step's tooltip names the Bezgelor fix it needs.
assert(LV.Tip(route.steps[3]):find("with #900;", 1, true), "a step with a fix names its pull request, not its commit")
assert(LV.Tip({ fix = "abcdef1" }):find("with abcdef1;", 1, true), "a fix with no pull request: its commit")

-- A step the route marks broken (its Bezgelor fix not in yet): said under the step, in its tooltip, and with "!" in the
-- rows; one marked untested carries none of it.
states[1] = nil
local ok1, ok2 = route.steps[1].ok, route.steps[2].ok
route.steps[1].ok, route.steps[2].ok = "broken:K9", "broken:K9"
LV:Refresh()
assert(LV.current == 1 and F("Sub").text == E.L.LvlBroken, "the current step broken: said under it, not " .. F("Sub").text)
assert(F("Current").tip:find(E.L.LvlBroken, 1, true) and F("Next1").tip:find(E.L.LvlBroken, 1, true), "broken: in the tooltips")
assert(F("Next1").text:sub(1, 3) == "!  ", "a broken step in the rows: marked " .. F("Next1").text)
route.steps[1].ok, route.steps[2].ok = "untested", "untested"
LV:Refresh()
assert(F("Sub").text ~= E.L.LvlBroken and not F("Current").tip:find(E.L.LvlBroken, 1, true) and F("Next1").text:sub(1, 3) == "o  ",
	"an untested step: no broken mark")
route.steps[1].ok, route.steps[2].ok = ok1, ok2
-- Skipping quest 1 blocks quest 2: the current step moves past it, and a row shows it with what it needs.
states[1] = nil
LV:Refresh()
LV:SkipStep()
assert(F("Next1").text == "x  " .. LV.Text(route.steps[4]) .. "  ·  " .. string.format(E.L.LvlNeeds, Apollo.GetString(601)),
	"quest 2 blocked by the skip of quest 1: needs it, by its title: " .. F("Next1").text)
LV:Back()
-- Only blocked quests left: quest 71, 72 needing 71, 73 needing 72; skip 71. Not "Route finished.": "Blocked", with
-- the blocked quests and what they need; Back takes the skip back, also after a reload (no undo).
local data, chain3 = EldanUI_Levelling_Data, { steps = { { k = "accept", q = 71, t = 771, w = 7, at = { 0, 0, 0 } },
	{ k = "accept", q = 72, pre = { 71 }, w = 7, at = { 0, 0, 0 } }, { k = "accept", q = 73, pre = { 72 }, w = 7, at = { 0, 0, 0 } } } }
EldanUI_Levelling_Data, LV.key = { ["exile:1-15"] = chain3 }, nil
LV:Refresh()
LV:SkipStep()
assert(LV.current == nil and F("Current").text == E.L.LvlBlocked, "only blocked quests left: blocked, not " .. F("Current").text)
assert(F("Progress").text ~= string.format(E.L.LvlProgress, 100), "blocked quests are still to do: not 100%: " .. F("Progress").text)
assert(F("Next1").text:find(string.format(E.L.LvlNeeds, Apollo.GetString(771)), 1, true) and F("Next2").text:find(string.format(E.L.LvlNeeds, LV.Title(72)), 1, true),
	"the blocked quests, each with what it needs: " .. F("Next1").text .. " / " .. F("Next2").text)
LV.undo = nil -- a reload
LV:Back()
assert(LV.current == 1 and F("Current").text == string.format(E.L.LvlAccept, Apollo.GetString(771)), "back after a reload: the skip taken back")
EldanUI_Levelling_Data, LV.key = data, nil
LV:Refresh()
-- The buttons: Skip, Back, Done.
states[1] = "completed"
LV:Refresh()
assert(LV.current == 4, "quest 1 done: on quest 2")
LV:SkipStep()
assert(LV.current == 5 and LV.states[6].state == "skipped", "skip quest 2: both its steps skipped, on the path mission")
LV:Back()
assert(LV.current == 4, "back undoes the skip")
LV:MarkDone(4)
assert(LV.current == 5, "Done marks a step done")
LV:Back()
assert(LV.current == 4, "back undoes the Done")
-- Done on a turn-in by mistake, then Back: the quest is open again (the client never said it was done).
states[1], LV.st.q[1] = "achieved", nil
LV:Refresh()
assert(LV.current == 3, "on quest 1's turn-in")
LV:MarkDone()
assert(LV.current == 4 and not LV.st.q[1], "Done on the turn-in: the saved record keeps only the client's word")
LV:Back()
assert(LV.current == 3, "back after Done on a turn-in: the turn-in again (" .. tostring(LV.current) .. ")")
-- Everything before here (the step menu), then Back.
states[1] = nil
LV:Refresh()
LV:DoneBefore(4)
assert(LV.current == 4, "everything before step 4 done")
LV:Back()
assert(LV.current == 1, "back undoes everything before here")
-- Back after playing on: the last action is stale and is not undone.
states = { [1] = "completed", [2] = "accepted" }
LV:Refresh()
assert(LV.current == 5, "quest 1 done, quest 2 taken: on the path mission")
LV:SkipStep()
states[2], states[3] = "completed", "accepted"
LV:Refresh()
assert(LV.current == 8, "quest 2 handed in, quest 3 taken: on its turn-in")
LV:Back()
assert(LV.states[5].state == "skipped" and LV.current == 8, "back after playing on: the old skip stays (" .. tostring(LV.current) .. ")")
LV.Unskip(route, LV.st, 5)
states = {}
LV:Refresh()
-- The client's word is kept: a quest it reports done goes into the saved record.
states[1] = "completed"
LV:Refresh()
assert(LV.st.q[1], "a quest the client reports done is kept in the saved record")
LV.st.q[1], states[1] = nil, nil
LV:OnQuestStateChanged(QuestObj(1), Quest.QuestState_Completed)
assert(LV.st.q[1], "the completed event is kept, even when the client no longer reports the quest")
states[1] = "completed"
LV:MarkDone(4)
-- A pointed place lasts until the step changes, or the world does; "way clear" lets go.
LV:Slash("way 500 500")
assert(LV:Target()[1] == 500, "/eui levelling way points there")
LV:Slash("way clear")
assert(LV:Target()[1] ~= 500, "way clear: back to the step")
LV:Slash("way 500 500")
LV:SkipStep()
assert(LV.way == nil and LV:Target()[1] ~= 500, "the step changed: the pointed place is let go")
LV:Back()
assert(LV.current == 5, "back on the path mission")
-- A holdout that fails says so on its step; one that succeeds, or a fail on another kind of step, does not (client
-- check: after "Holdout Failed" the step stayed as it was).
-- Only the step's own holdout counts (the event comes for any holdout the player took part in).
local pathMission, episodes = PathMission, PlayerPathLib.GetEpisodes
PathMission = { PlayerPathSoldierResult_Success = 0, PlayerPathSoldierResult_FailDeath = 2 }
local holdout33, other = {}, {}
PlayerPathLib.GetEpisodes = function()
	-- Mission 34 first, its holdout the other one: the step's mission is found by its id, not by its place.
	return { { GetMissions = function() return { { GetId = function() return 34 end, GetMissionState = function() return 0 end,
		GetSoldierHoldout = function() return other end }, { GetId = function() return 33 end, GetMissionState = function() return 0 end,
		GetSoldierHoldout = function() return holdout33 end } } end } }
end
LV:OnHoldoutEnd(other, PathMission.PlayerPathSoldierResult_FailDeath)
assert(F("Sub").text ~= "failed: start it again", "another holdout failed: not this step's")
LV:OnHoldoutEnd(holdout33, PathMission.PlayerPathSoldierResult_FailDeath)
assert(F("Sub").text == "failed: start it again", "its holdout failed: start it again: " .. F("Sub").text)
LV:OnHoldoutEnd(other, PathMission.PlayerPathSoldierResult_Success)
assert(F("Sub").text == "failed: start it again", "another holdout's success: the line stays")
LV:OnHoldoutEnd(holdout33, PathMission.PlayerPathSoldierResult_Success)
assert(F("Sub").text ~= "failed: start it again", "its holdout succeeds: no retry line")
PathMission, PlayerPathLib.GetEpisodes = pathMission, episodes
LV:Slash("way 500 500")
LV:OnWorld()
assert(LV.way == nil, "another world: let go")

-- A "go there" step is done within its radius, on the tick.
local st2 = LV.st
for i = 1, 9 do st2.done[LV.Sig(route.steps[i], i)] = true end
LV:Refresh()
assert(LV.current == 10, "on the go-there step")
me.x = 160
LV:OnTick()
assert(LV.current == 10, "40 m from it (radius 30): not there yet")
me.x, me.world = 190, 8
LV:OnTick()
assert(LV.current == 10, "the same x and z in another world: not there")
me.world = 7
LV:OnTick()
assert(LV.current == nil and F("Current").text == "Route finished.", "within 30 m: done, the route finished")
-- Finished is 100%, not the last step's 99% left on the frame (client check: 'Route finished.' at 99%).
assert(F("Progress").text == string.format(E.L.LvlProgress, 100), "the route finished: 100%: " .. F("Progress").text)
me.x = 0

-- The recorder: nothing while off; on, one line per event with where you stood; a mark keeps your words.
LV:OnQuestStateChanged(QuestObj(5), Quest.QuestState_Accepted)
assert(#LV:Rec() == 0, "the recorder off: nothing logged")
LV:Slash("record start")
me.x, me.z = 12.4, -7.6
LV:OnQuestStateChanged(QuestObj(5), Quest.QuestState_Accepted)
LV:OnObjective(QuestObj(5), 0)
LV:Slash("record mark the cave is closed")
LV:Slash("record stop")
LV:OnQuestStateChanged(QuestObj(5), Quest.QuestState_Completed)
local lines = LV:Rec()
assert(#lines == 3 and lines[1]:match("^%d+ accept 5 12 0 %-8 7$") and lines[2]:match("^%d+ obj 5 0 0 12 0 %-8 7$")
	and lines[3]:match("^%d+ mark 12 0 %-8 7 the cave is closed$"), "the recorder's lines: " .. tostring(lines[1]))

-- The recorder logs a death with where it happened.
LV:Slash("record start")
LV:OnDeath({ unitCaster = {} })
LV:OnDeath({ unitCaster = GameLib.GetPlayerUnit() })
LV:Slash("record stop")
assert(#LV:Rec() == 1 and LV:Rec()[1]:match("^%d+ death 12 0 %-8 7$"), "the death line, the player's only: " .. tostring(LV:Rec()[1]))
-- A public event won is kept and logged; one failed or left is not.
local publicEvent = PublicEvent
PublicEvent = { PublicEventParticipantRemoveReason_CompleteSuccess = 0, PublicEventParticipantRemoveReason_CompleteFailure = 1 }
local function PE(id) return { GetId = function() return id end } end
LV:Slash("record start")
LV:OnEventEnd(PE(155), PublicEvent.PublicEventParticipantRemoveReason_CompleteFailure)
assert(not LV.st.ev[155] and #LV:Rec() == 0, "a public event failed: not done, not logged")
LV:OnEventEnd(PE(154), PublicEvent.PublicEventParticipantRemoveReason_CompleteSuccess)
LV:Slash("record stop")
assert(LV.st.ev[154] == true, "a public event won: kept in the character's record")
assert(#LV:Rec() == 1 and LV:Rec()[1]:match("^%d+ event 154 12 0 %-8 7$"), "the event line: " .. tostring(LV:Rec()[1]))
LV.st.ev[154], PublicEvent = nil, publicEvent
-- Its words: the event's name from the game, else its number.
assert(LV.Text({ k = "event", e = 154, t = 213800 }) == "Public event: T213800", "an event step's text: " .. LV.Text({ k = "event", e = 154, t = 213800 }))
assert(LV.Text({ k = "event", e = 154 }) == "Public event: #154", "an event step with no name: its number: " .. LV.Text({ k = "event", e = 154 }))
me.x, me.z = 0, 0

-- Tests that each guard can fail.
states, objectives, missions = {}, {}, {}
LV.st.done, LV.st.skipped, LV.st.q, LV.undo = {}, {}, {}, nil
LV:Refresh()
assert(LV.current == 1, "back on the first step")
-- The pointer leaves a step in another world alone.
me.world = 8
assert(LV:Target() == nil, "a step in another world: nothing to point at")
me.world = 7
assert(LV:Target() ~= nil, "in its world: pointed at")
-- Dialog: the guide off, accepting off, a response that is not an accept.
selected = {}
responses = { Response(1, DialogResponse.DialogResponseType_ViewQuestAccept) }
E.db.profile.levelling.enabled = false
Show(0, nil)
assert(#selected == 0, "the guide off: no automation")
E.db.profile.levelling.enabled, E.db.profile.levelling.autoAccept = true, false
Show(0, nil)
assert(#selected == 0, "accepting off: nothing accepted")
E.db.profile.levelling.autoAccept = true
responses = { Response(1, DialogResponse.DialogResponseType_Goodbye), Response(1, DialogResponse.DialogResponseType_ViewQuestComplete) }
Show(0, nil)
assert(#selected == 0, "a route quest's goodbye or hand-in is not taken as its accept")
responses = { Response(1, DialogResponse.DialogResponseType_QuestAccept) }
Show(0, nil)
assert(#selected == 1, "the accept itself is")
selected = {}
-- A failed quest: its accept again, with the retry line.
states[1] = "botched"
LV:Refresh()
assert(LV.current == 1 and F("Sub").text == E.L.LvlRetry, "failed: the retry line")
states[1] = nil
-- The quest log not loaded yet: waiting.
QuestLib.IsInitialized = function() return false end
LV:Refresh()
assert(F("Current").text == E.L.LvlWaiting, "the quest log not loaded: waiting")
QuestLib.IsInitialized = function() return true end
-- The faction: 167 Exile, 166 Dominion; a Dominion character has no route in the pilot.
assert(realRt.faction() == "exile", "faction 167 is the Exile")
me.factionId = 166
assert(realRt.faction() == "dominion", "faction 166 is the Dominion")
me.factionId = nil
LV._rt.faction = function() return "dominion" end
LV:Refresh()
assert(LV.route == nil and F("Current").text == E.L.LvlNoRoute, "a Dominion character: no route (the pilot is Exile)")
LV._rt.faction = rt.faction
LV:Refresh()
assert(LV.key == "exile:1-15", "the Exile route again")
-- The real quest reads (not the swapped-in ones) against the client-like stub, where GetQuest gives nil: an accepted,
-- an achieved, a failed and a completed quest are read from the episodes, with their objectives; one never met reads
-- "none". A quest that leaves the episodes (abandoned) reads "none" after the next Refresh, not its old object.
states, objectives = { [21] = "accepted", [22] = "achieved", [23] = "botched", [24] = "completed" }, { [21] = { { 2, 5 } } }
LV:Refresh()
for q, want in pairs({ [21] = "accepted", [22] = "achieved", [23] = "botched", [24] = "completed", [25] = "none" }) do
	assert(realRt.state(q) == want, "the real state read of quest " .. q .. " (GetQuest gives nil): " .. want .. ", not " .. realRt.state(q))
end
local done, needed = realRt.objective(21, 1)
assert(done == 2 and needed == 5, "the real objective read of quest 21 from the episodes: 2 of 5, not " .. tostring(done) .. " of " .. tostring(needed))
done, needed = realRt.objective(25, 1)
assert(done == 0 and needed == nil, "a quest never met: no objective")
states[21] = nil
LV:Refresh()
assert(realRt.state(21) == "none" and realRt.objective(21, 1) == 0, "quest 21 abandoned: it left the episodes, so it reads none")
states, objectives = {}, {}
LV:Refresh()
-- A quest not in the log: its turn-in (no title id of its own) takes the title id of its accept step in the route.
assert(LV.Text(route.steps[3]) == string.format(E.L.LvlTurnin, Apollo.GetString(601)), "the turn-in of quest 1 not taken: " .. LV.Text(route.steps[3]))
-- A long objective starts at the top of a box three lines high, so its first line is not cut (client check: 10513).
local cur = F("Current").node
assert(cur.DT_VCENTER == "0" and cur.BAnchorOffset - cur.TAnchorOffset >= 48, "the step's text from the top, three lines high")
assert(F("Next" .. 3).node.BAnchorOffset <= 220 - 52, "the rows end above the buttons")
-- The guide's own strings, not the level-up window's keys of similar names (loaded before this test): the title and a
-- path step.
assert(F("Title").node.Text == E.L.LvlGuideTitle and E.L.LvlGuideTitle ~= E.L.LvlTitle,
	"the guide's title is its own key, not " .. tostring(F("Title").node.Text))
local pathStep
for _, s in ipairs(route.steps) do if s.k == "path" and s.t == 700 then pathStep = s end end
assert(LV.Text(pathStep) == string.format(E.L.LvlPathStep, Apollo.GetString(700)) and E.L.LvlPathStep ~= E.L.LvlPath,
	"the path step's text is the guide's own key: " .. LV.Text(pathStep))
-- The tooltip marks a step not yet played, not one that was.
assert(LV.Tip({ ok = "untested" }):find(E.L.LvlUntested, 1, true) and not LV.Tip({ ok = "run@abcdef12" }):find(E.L.LvlUntested, 1, true),
	"untested is marked, a played step is not")
-- Fade in combat (the player only, and only with the setting).
LV:OnUnitEnteredCombat(unit, true)
assert(LV.wnd.opacity == 0.35, "in combat: faded")
LV:OnUnitEnteredCombat(unit, false)
assert(LV.wnd.opacity == 1, "out of combat: back")
LV:OnUnitEnteredCombat({}, true)
assert(LV.wnd.opacity == 1, "another unit in combat: no fade")
E.db.profile.levelling.fade = false
LV:OnUnitEnteredCombat(unit, true)
assert(LV.wnd.opacity == 1, "the fade setting off: no fade")
E.db.profile.levelling.fade = true
-- Compact: the setting rebuilds the frame as one line.
-- As Config's Set does it: the toggle's onChange (Refresh) on the old window, then OptionChanged rebuilds it.
E.db.profile.levelling.compact = true
LV:Refresh()
for _, fn in ipairs(handlers.OptionChanged or {}) do fn("levelling.compact") end
assert(F("Title") == nil and F("Current") ~= nil, "compact: one line, no title row")
assert(F("Current").color == E:Theme().accent, "compact: the step in the look's colour: " .. tostring(F("Current").color))
-- On the one line the step, the count and the distance each have their own part (client check: the count and the
-- distance overlapped at the right edge).
local parts = { F("Current").node, F("Count").node, F("Distance").node }
for k = 1, 2 do -- edges in pixels from the left of the 300-wide window
	local a, b = parts[k], parts[k + 1]
	local aEnd = a.RAnchorPoint == 1 and 300 + a.RAnchorOffset or a.RAnchorOffset
	local bStart = b.LAnchorPoint == 1 and 300 + b.LAnchorOffset or b.LAnchorOffset
	assert(aEnd <= bStart, "compact: " .. a.Name .. " ends at " .. aEnd .. ", past where " .. b.Name .. " starts, " .. bStart)
end
-- A step too long for the one line keeps the font's size (no shrinking by the client) and is cut with "...", the whole
-- of it in the tooltip (client check: 10540's objective shrank until it could not be read). Here 20 px a character.
local textWidth = Apollo.GetTextWidth
Apollo.GetTextWidth = function(_, str) return #str * 20 end
LV:Refresh()
local whole = LV.Text(LV:Step())
local line = F("Current").text
assert(F("Current").node.AutoScaleTextOff == "1", "compact: the client does not shrink the step's text")
assert(#whole * 20 > 170 and line:sub(-3) == "..." and #line * 20 <= 170 and whole:sub(1, #line - 3) == line:sub(1, -4),
	"compact: a long step cut to its 170 px with '...': " .. line)
assert(F("Current").tip:sub(1, #whole) == whole, "compact: the whole step in the tooltip: " .. F("Current").tip)
-- A UI scale change alone measures the step again on the tick (client check: back from 1.25 to 1 the line kept the
-- 1.25 cut). Here the text is wider at 1.25.
Apollo.GetTextWidth = function(_, str) return #str * 20 * uiScale end
uiScale = 1.25
LV:Refresh()
assert(#F("Current").text < #line, "at 1.25: cut shorter: " .. F("Current").text)
uiScale = 1
LV:OnTick()
assert(F("Current").text == line, "back at 1: the 1.0 cut again, on the tick: " .. F("Current").text)
-- At a steady scale the tick does not redraw: neither Draw nor a measure on two ticks (a redraw every tick, or a Draw
-- that does not record the scale, fails this).
local draws, measures, draw, measure = 0, 0, LV.Draw, Apollo.GetTextWidth
LV.Draw = function(...) draws = draws + 1 return draw(...) end
Apollo.GetTextWidth = function(...) measures = measures + 1 return measure(...) end
LV:OnTick()
LV:OnTick()
LV.Draw, Apollo.GetTextWidth = draw, measure
assert(draws == 0 and measures == 0, "a steady scale: no redraw on the tick: " .. draws .. " draws, " .. measures .. " measures")
Apollo.GetTextWidth = function(_, str) return #str * 20 end
assert(LV.Fit("short", "f", 170) == "short" and select(2, LV.Fit("short", "f", 170)) == false, "a step that fits: not cut")
-- 120 px: six bytes fit, which would end inside the é (bytes 3-4).
assert(LV.Fit("ab\195\169cdef", "f", 120) == "ab...", "never cut inside a letter (UTF-8 é): " .. LV.Fit("ab\195\169cdef", "f", 120))
Apollo.GetTextWidth = textWidth
E.db.profile.levelling.compact = false
LV:Refresh() -- the compact window still up: drawn as it was built (client: no SetAML on a plain window)
for _, fn in ipairs(handlers.OptionChanged or {}) do fn("levelling.compact") end
assert(F("Current").node.AutoScaleTextOff == "0", "not compact: three wrapped lines, as before")
assert(F("Title") ~= nil, "back to the full frame")
-- An objective the client says needs nothing (0) is not done by that.
states[1], objectives[1] = "accepted", { [0] = { 0, 0 }, [1] = { 0, 0 } }
LV:Refresh()
assert(LV.current == 2, "an objective needing 0: not done")
-- The hand-in from the look-ahead while still on the objectives.
selected = {}
responses = { Response(1, DialogResponse.DialogResponseType_QuestComplete, 0) }
Show(0, QuestObj(1))
assert(#selected == 1, "the hand-in next after the objectives is taken")
selected, states[1], objectives[1] = {}, nil, nil
-- The XP line: shown with the setting, empty without.
-- GetXp is the character's total, GetXpToCurrentLevel the total at this level's start, GetXpToNextLevel the level's
-- span (client check: read as the level's XP and what is left, the line said 38% and a next level 6495 min away).
GetXp, GetXpToCurrentLevel, GetXpToNextLevel = function() return 1300 end, function() return 1000 end, function() return 1000 end
LV:Refresh()
assert(F("Xp").text:find("30%", 1, true), "the XP line: 300 of the level's 1000: " .. F("Xp").text)
GetXp = function() return 1336 end -- client check: 33.6% read 33 where the game's bar said 34
LV:Refresh()
assert(F("Xp").text:find("34%", 1, true), "the XP line rounds to the nearest, as the game's bar: " .. F("Xp").text)
GetXp = function() return 1334 end
LV:Refresh()
assert(F("Xp").text:find("33%", 1, true), "33.4% reads 33, not rounded up: " .. F("Xp").text)
GetXp = function() return 1300 end
LV.xp0 = { lv = me.level, xp = 1000, t = os.time() - 3600 } -- 300 XP in the last hour
LV:Refresh()
assert(F("Xp").text == string.format(E.L.LvlXpEta, me.level, 30, 300, 140), "700 XP left at 300 an hour: 140 min: " .. F("Xp").text)
E.db.profile.levelling.xp = false
LV:Refresh()
assert(F("Xp").text == "", "the XP line off")
E.db.profile.levelling.xp, GetXp, GetXpToCurrentLevel, GetXpToNextLevel = true, nil, nil, nil
-- Path missions: only complete ones count; the list is read again when a mission changes.
PathMission = { PathMissionState_Complete = 3 }
local mstate = { [33] = 3, [34] = 1 }
local function Mission(id) return { GetId = function() return id end, GetMissionState = function() return mstate[id] end } end
PlayerPathLib.GetEpisodes = function() return { { GetMissions = function() return { Mission(33), Mission(34) } end } } end
LV:OnPathChanged()
assert(realRt.mission(33) and not realRt.mission(34), "mission 33 complete, 34 not")
mstate[34] = 3
assert(not realRt.mission(34), "kept until a mission changes")
LV:OnPathChanged()
assert(realRt.mission(34), "a mission changed: read again")
PlayerPathLib.GetEpisodes = function() return {} end
LV:OnPathChanged()
-- Reset progress: this character's record is emptied.
LV.st.done["x"] = true
for _, o in ipairs(options) do if o.label == E.L.LvlReset then o.func() end end
assert(next(LV.st.done) == nil and LV.st ~= nil, "reset: the record is empty")
-- The chat line already names the addon (E:Print posts as it): the messages do not name it again (client check:
-- "Eldan UI: Eldan UI: levelling: ...").
LV:Sync()
for _, str in ipairs({ printed[#printed - 1], printed[#printed] }) do
	assert(not str:find(E.L.AddonName, 1, true), "the addon's name twice: " .. str)
end
assert(printed[#printed] == string.format(E.L.LvlSyncDone, LV.current, #LV.route.steps) and printed[#printed - 1] == E.L.LvlResetDone, "reset, then sync")

-- Map pins: the current step (larger) and the next three on the stock zone map and our minimap, in this world only.
local function FakeMap()
	local m = { types = 0, objs = {}, adds = 0, valid = true }
	function m:IsValid() return self.valid end
	function m:CreateOverlayType() self.types = self.types + 1 return 100 + self.types end
	function m:RemoveObjectsByType(ty) for k = #self.objs, 1, -1 do if self.objs[k].ty == ty then table.remove(self.objs, k) end end end
	function m:AddObject(ty, pos, name, info, opt, hidden, data)
		self.adds = self.adds + 1
		self.objs[#self.objs + 1] = { ty = ty, pos = pos, name = name, info = info, opt = opt, data = data }
	end
	return m
end
local getAddon, colour = Apollo.GetAddon, CColor
CColor = { new = function(r, g, b, a) return { r, g, b, a } end }
local zm = { wndZoneMap = FakeMap(), tPOITypes = {}, tButtonChecks = {} }
Apollo.GetAddon = function(name) return name == "ZoneMap" and zm or nil end
E.minimap = FakeMap()
LV:Refresh()
LV:Pins(true)
for _, m in ipairs({ zm.wndZoneMap, E.minimap }) do
	local o = m.objs
	assert(#o == 4 and o[1].data.step == 1 and o[2].data.step == 2 and o[4].data.step == 4, "the current step and the next three: " .. #o)
	assert(o[1].opt.bFixedSizeMedium and not o[1].opt.bFixedSizeSmall and o[2].opt.bFixedSizeSmall, "the current one larger")
	assert(o[1].pos.x == 0 and o[2].pos.x == 100 and o[1].name == "Accept: T601", "at the step's place, with the game's words")
end
assert(zm.tPOITypes[zm.wndZoneMap.objs[1].ty] and zm.tButtonChecks[98], "our type known to the stock map's hover and filters")
local adds = E.minimap.adds
LV:Refresh()
assert(E.minimap.adds == adds, "nothing changed: not pinned again")
me.world = 8
LV:Refresh()
assert(#E.minimap.objs == 0 and #zm.wndZoneMap.objs == 0, "another world: no pins")
me.world = 7
E.db.profile.levelling.pins = false
LV:Refresh()
assert(#E.minimap.objs == 0, "pins off: none")
E.db.profile.levelling.pins = true
LV:Refresh()
assert(#E.minimap.objs == 4, "pins on again")
E.minimap = FakeMap()
for _, fn in ipairs(handlers.MinimapBuilt or {}) do fn(E.minimap) end
assert(#E.minimap.objs == 4 and E.minimap.types == 1, "the minimap made again: pinned again, one overlay type")
Apollo.GetAddon, CColor, E.minimap = getAddon, colour, nil
LV:Refresh()

-- The settings page: an entry for every setting.
for k in pairs(LV.defaults) do
	local found = false
	for _, o in ipairs(options) do if o.path == "levelling." .. k then found = true end end
	assert(found, "a settings entry for " .. k)
end
-- The frame on a kept outlevelled quest: dim, with the reason.
local keep = LV.route
LV.route, me.level, E.db.profile.levelling.outlevel = low, 7, 3
LV:Refresh()
assert(LV.current == 1 and F("Sub").text == E.L.LvlGrey and F("Current").aml:find('TextColor="' .. E:Theme().textDim .. '"', 1, true), "outlevelled, kept: grey with the reason")
E.db.profile.levelling.compact = true -- compact: the same dim, on its plain one-line window
for _, fn in ipairs(handlers.OptionChanged or {}) do fn("levelling.compact") end
assert(F("Current").color == E:Theme().textDim, "compact, outlevelled: grey: " .. tostring(F("Current").color))
E.db.profile.levelling.compact = false
for _, fn in ipairs(handlers.OptionChanged or {}) do fn("levelling.compact") end
me.level = 3
LV:Refresh()
assert(F("Sub").text ~= E.L.LvlGrey and F("Current").aml:find('TextColor="' .. E:Theme().accent .. '"', 1, true), "at its level: not grey")
LV.route = keep
LV:Refresh()
-- The frame while under-level: a level step first, the side content below it, the pointer at the nearest; Skip goes on.
keep = LV.route
states = { [30] = "completed" }
LV.route = gated
LV:Refresh()
assert(LV.current == 2 and LV:Step().under and F("Current").text == "Reach level 5", "the inserted level step: " .. F("Current").text)
assert(F("Sub").text == string.format(E.L.LvlUnderLevels, 2), "two levels to go: " .. F("Sub").text)
assert(F("Next1").data == 4 and F("Next2").data == 3, "the side content under it")
local at = LV:Target()
assert(at and at[1] == 10 and at[3] == 0, "the pointer at the nearest side content")
assert(LV.Wanted(LV.route, LV.states, LV.current, 3, LV.side)[32] == "accept", "the side quest is accepted by itself too")
-- The map pins while under-level: the nearest side content large (where the arrow points), the rest small; not the
-- gated quest's giver.
local colour2 = CColor
CColor = { new = function(r, g, b, a) return { r, g, b, a } end }
E.minimap = FakeMap()
LV:Pins(true)
local pins = E.minimap.objs
assert(#pins == 2 and pins[1].data.step == 4 and pins[1].opt.bFixedSizeMedium and pins[2].data.step == 3 and pins[2].opt.bFixedSizeSmall,
	"under-level pins: the side content, the nearest large (" .. #pins .. ")")
E.minimap, CColor = nil, colour2
me.level = 4
GetXp, GetXpToCurrentLevel, GetXpToNextLevel = function() return 1300 end, function() return 1000 end, function() return 1200 end
LV:Refresh()
assert(F("Sub").text == string.format(E.L.LvlUnderXp, 900), "one level to go: the XP left (1200 - 300): " .. F("Sub").text)
GetXp, GetXpToCurrentLevel, GetXpToNextLevel = nil, nil, nil
-- A place pointed at while under-level is let go when the level step goes.
LV:Way({ 50, 0, 0 })
me.level = 5
LV:Refresh()
at = LV:Target()
assert(not LV.under and at[1] == 0 and at[3] == 100, "level reached: the pointer at quest 31's giver, not the pointed place")
me.level = 4
LV:Refresh()
LV:Way({ 50, 0, 0 })
LV:SkipStep()
assert(LV.current == 2 and not LV.under and not LV:Step().under and LV.st.done["under:31"], "skip: on to the quest anyway")
at = LV:Target()
assert(at[1] == 0 and at[3] == 100, "skip on the level step: the pointed place let go")
LV.st.done["under:31"], me.level, states = nil, 3, {}
LV.route = keep
LV:Refresh()
-- Off: the frame hides, the pointer lets go.
E.db.profile.levelling.enabled = false
LV:Refresh()
assert(not LV.wnd.shown and not LV.wndArrow.shown, "off: nothing shown")
E.db.profile.levelling.enabled = true

-- Tests that each guard can fail ---------------------------------------------------------------
LV.st = St()
states, me.level = {}, 3
LV:Refresh()
-- Back with nothing to undo reopens the step before (one the player marked done).
states = { [1] = "completed" }
LV.st.done[LV.Sig(route.steps[4], 4)] = true
LV:Refresh()
assert(LV.current == 5 and LV.undo == nil, "step 4 marked done: on step 5, nothing to undo")
LV:Back()
assert(LV.current == 4, "back with nothing to undo: step 4 again (" .. tostring(LV.current) .. ")")
-- The undo of "everything before here" keeps a step that was done before it.
LV.st, states = St(), {}
LV.st.done[LV.Sig(route.steps[1], 1)] = true
LV:Refresh()
LV:DoneBefore(4)
LV:Back()
assert(LV.current == 2 and LV.st.done[LV.Sig(route.steps[1], 1)], "back: step 1, done before, stays done")
-- Done on the level step goes on to the quest; Back takes that back.
LV.route, LV.st, states = gated, St(), { [30] = "completed" }
LV:Refresh()
assert(LV.under == 5, "under-level")
LV:MarkDone()
assert(not LV.under and LV.st.done["under:31"], "Done on the level step: on to the quest anyway")
LV:Back()
assert(LV.under == 5 and not LV.st.done["under:31"], "back: the level step again")
-- The level step names no fix and no "not yet played" on hover.
assert(LV.Tip(LV:Step()) == "" and F("Current").tip == "", "the level step's tooltip is empty")
LV.route, states = route, {}
LV:Refresh()
-- Only a step that takes the quest (accept, item, call) waits for its level: not its objectives.
assert(LV.UnderLevel({ steps = { { k = "obj", q = 31, ql = 6, ml = 5, obj = 0, w = 7, at = { 0, 0, 0 } } } }, 1, rt, St()) == nil,
	"an objective of a quest above your level: no level step")
-- Side content: only open steps, at most n.
local done4 = {}
for i, v in ipairs(gs) do done4[i] = v end
done4[4] = { state = "done" }
side = LV.Side(gated, done4, rt, 3)
assert(#side == 1 and side[1] == 3, "a done side step is not side content")
side = LV.Side(gated, gs, rt, 1)
assert(#side == 1 and side[1] == 4, "at most n: the nearest")
-- An open public event step in this world is side content too (the setting calls them side steps).
side = LV.Side({ steps = { { k = "event", e = 154, t = 213800, opt = 1, w = 7, at = { 1, 0, 0 } } } }, { { state = "open" } }, rt, 3)
assert(#side == 1 and side[1] == 1, "an open event step 1 m away: side content")
-- The dialog takes the side content as wanted too, beyond the look-ahead.
assert(LV.Wanted(gated, gs, 5, 3, { 3 })[32] == "accept" and LV.Wanted(gated, gs, 5, 3)[32] == nil, "side quest 32 wanted only as side content")
-- Abandon only when the client allows it.
states[2], canAbandon = "accepted", false
assert(#LV:MenuItems(4) == 3, "a quest the client will not let go: no abandon")
states[2], canAbandon = nil, true
-- Right-click on the current step opens its menu (the client's own event on the window).
local loadForm = Apollo.LoadForm
Apollo.LoadForm = function(xml, name, parent, h) local w = loadForm(xml, name, parent, h) w.handler = h return w end
LV:Rebuild()
Apollo.LoadForm = loadForm
local function Signal(w, strEvent, ...)
	local root = w
	while not rawget(root, "handler") do root = rawget(root, "parent") end
	for _, n in ipairs(w.node) do
		if n.__XmlNode == "Event" and n.Name == strEvent then return root.handler[n.Function](root.handler, ...) end
	end
	error("no " .. strEvent .. " on " .. tostring(w.name))
end
local opened
local menu = LV.Menu
LV.Menu = function(_, i) opened = i end
Signal(F("Current"), "MouseButtonUp", F("Current"), F("Current"), GameLib.CodeEnumInputMouse.Right)
assert(opened == LV.current, "right-click on the current step: its menu (" .. tostring(opened) .. ")")
LV.Menu = menu
-- The arrow takes the look's tint: the painted looks' white, else the accent.
local arrowArt = LV.ArrowArt
LV.ArrowArt = function() return "EldanArrow_neon", "EldanRing_neon", "ff123456" end
LV:Rebuild()
assert(G.Find(LV.wndArrow, "Arrow").node.BGColor == "ff123456", "the look's tint on the arrow")
LV.ArrowArt = arrowArt
LV:Rebuild()
assert(G.Find(LV.wndArrow, "Arrow").node.BGColor == E:Theme().accent, "the holo set: the accent")
-- Pins: none while the guide is off; the stock map opened: pinned again a moment later, even with nothing changed.
CColor = { new = function(r, g, b, a) return { r, g, b, a } end }
E.minimap = FakeMap()
E.db.profile.levelling.enabled = false
LV:Pins(true)
assert(#E.minimap.objs == 0, "the guide off: no pins")
E.db.profile.levelling.enabled = true
zm = { wndZoneMap = FakeMap(), tPOITypes = {}, tButtonChecks = {} }
Apollo.GetAddon = function(name) return name == "ZoneMap" and zm or nil end
LV:Pins(true)
assert(events.ToggleZoneMap == "OnToggleZoneMap", "the stock map's key is listened to")
timers.OnPinsAgain = nil
LV:OnToggleZoneMap()
assert(timers.OnPinsAgain, "the stock map opened: pins again in a moment")
zm.wndZoneMap = FakeMap() -- the stock map makes its window when first opened
LV:OnPinsAgain()
assert(#zm.wndZoneMap.objs > 0, "the new stock map window is pinned, though nothing else changed")
Apollo.GetAddon, CColor, E.minimap = getAddon, colour, nil
LV:Refresh()

-- The shipped route: every step a known kind with a number for its quest, mission, public event or level; Exile 1-15
-- only.
EldanUI_Levelling_Data = nil
dofile("EldanUI_Levelling/Data/Exile_01-15.lua")
local key, shipped = LV.RouteFor("exile", 1)
assert(key == "exile:1-15" and #shipped.steps > 50, "the pilot route ships")
assert(LV.RouteFor("exile", 20) == nil and LV.RouteFor("dominion", 3) == nil, "no route past 15 or for the Dominion yet")
for i, step in ipairs(shipped.steps) do
	assert(type(step.k) == "string" and (step.q or step.m or step.e or step.lv),
		"shipped step " .. i .. " is about a quest, mission, public event or level")
end
-- A new Exile character starts on 10513, then 10527 and 10529, before 10518 (Bezgelor's new-player order; client
-- check: the route began at 10518).
local order = {}
for _, step in ipairs(shipped.steps) do if step.q and order[#order] ~= step.q then order[#order + 1] = step.q end end
assert(table.concat(order, ",", 1, 4) == "10513,10527,10529,10518", "the route's first quests: " .. table.concat(order, ",", 1, 4))
-- Skip 10518, then do everything still open: its follow-ups are what is left, blocked; the first needs 10518, and Back
-- would take back 10518's skip.
local sst, at10518 = St(), nil
for i, step in ipairs(shipped.steps) do if step.q == 10518 and not at10518 then at10518 = i end end
LV.Skip(shipped, sst, at10518)
local sStates, sCur = LV.States(shipped, rt, sst, cfg)
for i, x in ipairs(sStates) do if x.state == "open" then sst.done[LV.Sig(shipped.steps[i], i)] = true end end
sStates, sCur = LV.States(shipped, rt, sst, cfg)
local sRows = LV.Rows(shipped, sStates, sCur, 3)
assert(sCur == nil and #sRows == 3 and sStates[sRows[1]].needs == 10518, "10518 skipped, the rest done: its follow-ups shown, needing it")
assert(shipped.steps[LV.Blocker(shipped, sStates)].q == 10518, "Back takes back 10518's skip")
-- 10529 points where its NPC gives it, not at his later place for 10525 (client check).
for _, step in ipairs(shipped.steps) do
	if step.q == 10529 then assert(step.at[1] == -174 and step.at[3] == 275, "10529's place: " .. step.at[1] .. ", " .. step.at[3]) end
end
-- Every quest has a title text id on one of its steps, so a quest not yet taken shows its name, not its number
-- (client check: "Quest 10527").
local titled = {}
for _, step in ipairs(shipped.steps) do if step.q and step.t then titled[step.q] = true end end
for _, q in ipairs(order) do assert(titled[q], "shipped quest " .. q .. " has no title text id on any step") end

G.Create = create
E.RegisterDefaults, E.RegisterMover, E.RegisterOptions, E.On, E.Print = registerDefaults, registerMover, registerOptions, on, print_
print("levelling tests passed")
