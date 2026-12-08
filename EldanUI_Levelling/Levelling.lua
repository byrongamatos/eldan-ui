-- Eldan UI levelling guide: the route for this character, its progress (saved per character), the game's events, the
-- settings page and /eui levelling. Steps.lua holds the step model; Window.lua the step frame; Arrow.lua the pointer;
-- Dialog.lua accepts and hands in route quests; Recorder.lua logs a play-through. The routes are
-- EldanUI_Levelling_Data, written by tools/levelling/build.py: ids, positions and text ids only, every word the
-- player reads comes from the game.

EldanUI_Levelling = EldanUI_Levelling or {}
local LV = EldanUI_Levelling
local E, L

local STRINGS = {
	Levelling = "Levelling", LvlGuideTitle = "Levelling", LvlGuideMover = "Levelling steps", LvlArrowMover = "Levelling arrow",
	LvlAccept = "Accept: %s", LvlTurnin = "Turn in: %s", LvlFrom = "from %s", LvlTo = "to %s",
	LvlObjective = "%s", LvlObjectiveN = "Objective %d: %s", LvlItem = "A drop starts it: %s", LvlCall = "Answer the call: %s",
	LvlPathStep = "Path: %s", LvlEventStep = "Public event: %s", LvlEventN = "#%d", LvlLevel = "Reach level %d", LvlGoto = "Go there", LvlNote = "Read and press Done",
	LvlQuestN = "Quest %d", LvlMissionN = "Path mission %d", LvlStep = "%s step",
	LvlNeeds = "needs %s", LvlRetry = "failed: accept it again", LvlPathRetry = "failed: start it again", LvlReward = "Pick your reward.",
	LvlDistance = "%d m", LvlDoneAll = "Route finished.", LvlNoRoute = "No route for this character yet.",
	LvlWaiting = "Waiting for the quest log...", LvlProgress = "%d%%",
	LvlXp = "Lv %d · %d%% · %s XP/h", LvlXpEta = "Lv %d · %d%% · %s XP/h · next level %d min",
	LvlSkip = "Skip", LvlDone = "Done", LvlBack = "Back",
	LvlSkipQuest = "Skip this quest", LvlDoneBefore = "Everything before here is done", LvlPointHere = "Point here", LvlAbandon = "Drop from the quest log",
	LvlFix = "Works on Bezgelor with %s; if it does not advance on your server, skip it.",
	LvlUntested = "Not yet played through on Bezgelor.", LvlBroken = "Broken on Bezgelor: skip it if it does not advance.",
	LvlBlocked = "Blocked: the quests left need one you skipped. Back undoes the skip.", LvlGuess = "A guess, not yet played.",
	-- Settings.
	LvlEnabled = "Show the levelling guide", LvlPointer = "Pointer",
	LvlPointerArrow = "Our arrow", LvlPointerNav = "The game's waypoint", LvlPointerBoth = "Both", LvlPointerNone = "None",
	LvlAutoAccept = "Accept route quests by themselves (hold Shift to stop it)",
	LvlAutoTurnin = "Hand in route quests by themselves (never a reward choice)",
	LvlPaths = "Your path's missions as side steps", LvlEvents = "Public events as side steps",
	LvlChallenges = "Challenges as side steps",
	LvlGroup = "Group quests", LvlXpLine = "XP line", LvlFade = "Fade in combat", LvlCompact = "Compact (one line)",
	LvlUnderXp = "%d XP to go; side content nearby meanwhile", LvlUnderLevels = "%d levels to go; side content nearby meanwhile",
	LvlPins = "Pins on the zone map and the minimap",
	LvlOutlevel = "Skip side quests this many levels below you (0: never)",
	LvlGrey = "Below your level: kept, the quests after it need it.",
	LvlRecorder = "Recorder (logs a play-through for the route tools)",
	LvlReset = "Reset this character's progress", LvlResetDone = "Levelling progress reset.",
	LvlSyncDone = "Levelling: on step %d of %d.",
	LvlHelp = "/eui levelling [sync | skip | back | way <x> <z> | way clear | record start|stop|mark <note> | dump]",
}

LV.defaults = {
	enabled = true, pointer = "arrow", autoAccept = true, autoTurnin = true, paths = true, events = true, challenges = false,
	group = false, xp = true, fade = true, compact = false, record = false, outlevel = 3, pins = true,
}

local function Cfg() return E.db.profile.levelling end

-- The character's record, in the Character save level.
function LV.Store(tChar)
	tChar.levelling = tChar.levelling or {}
	local s = tChar.levelling
	s.done, s.skipped, s.q, s.ev = s.done or {}, s.skipped or {}, s.q or {}, s.ev or {}
	return s
end

-- The client's quests by id. QuestLib.GetQuest(id) gives nil in the client, for accepted and completed quests alike
-- (a client check): they come from the episodes, completed ones included. Made again on each Refresh, which the quest
-- events call.
local quests = {}
function LV.Quests()
	quests = {}
	local ok, eps = pcall(QuestLib.GetAllEpisodes, true)
	for _, ep in ipairs(ok and eps or {}) do
		for _, q in ipairs(ep:GetAllQuests() or {}) do quests[q:GetId()] = q end
	end
end
function LV.Quest(id) return quests[id] end

-- The game, as Steps.lua asks for it.
local STATES
LV.rt = {
	state = function(q)
		local quest = LV.Quest(q)
		if not quest then return "none" end
		STATES = STATES or {
			[Quest.QuestState_Accepted] = "accepted", [Quest.QuestState_Achieved] = "achieved",
			[Quest.QuestState_Completed] = "completed", [Quest.QuestState_Botched] = "botched",
		}
		return STATES[quest:GetState()] or "none"
	end,
	objective = function(q, i)
		local quest = LV.Quest(q)
		if not quest then return 0, nil end
		return quest:GetObjectiveCompleted(i), quest:GetObjectiveNeeded(i)
	end,
	level = function()
		local unit = GameLib.GetPlayerUnit()
		return unit and unit:GetLevel() or 0
	end,
	path = function()
		local ok, n = pcall(PlayerPathLib.GetPlayerPathType)
		return ok and n or nil
	end,
	race = function(name)
		local unit = GameLib.GetPlayerUnit()
		return unit ~= nil and GameLib.CodeEnumRace[name] ~= nil and unit:GetRaceId() == GameLib.CodeEnumRace[name]
	end,
	class = function()
		local unit = GameLib.GetPlayerUnit()
		return unit and unit:GetClassId()
	end,
	mission = function(m) return LV.Missions()[m] == true end,
	-- "exile" or "dominion" (the player unit's faction), nil before the player is in the world.
	faction = function()
		local unit = GameLib.GetPlayerUnit()
		local n = unit and unit:GetFaction()
		return n == 167 and "exile" or n == 166 and "dominion" or nil
	end,
	pos = function()
		local unit = GameLib.GetPlayerUnit()
		local p = unit and unit:GetPosition()
		if not p then return nil end
		local f = unit:GetFacing() or { x = 0, z = -1 }
		return p.x, p.y, p.z, f.x, f.z
	end,
	world = function() return GameLib.GetCurrentWorldId() end,
}

-- The player's path missions done (only your own path's are known to the client); kept until a mission changes.
local tMissions
function LV.Missions()
	if tMissions then return tMissions end
	tMissions = {}
	local ok, eps = pcall(PlayerPathLib.GetEpisodes)
	for _, ep in ipairs(ok and eps or {}) do
		for _, pm in ipairs(ep:GetMissions() or {}) do
			tMissions[pm:GetId()] = pm:GetMissionState() == PathMission.PathMissionState_Complete
		end
	end
	return tMissions
end

-- The route for this character: its faction's band for its level (the pilot ships Exile 1-15).
function LV.RouteFor(faction, level, data)
	for key, route in pairs(data or EldanUI_Levelling_Data or {}) do
		local f, lo, hi = key:match("^(%a+):(%d+)%-(%d+)$")
		if f == faction and level >= tonumber(lo) and level <= tonumber(hi) then return key, route end
	end
	return nil, nil
end

-- The game's text without its markup: a tag such as <text Link="Location:9706">ship wreckage</text> keeps only its
-- words (client check: 4526's objective showed the raw tag).
function LV.Plain(str) return str and (str:gsub("</?%a[^<>]*>", "")) end

local function Get(id) local str = id and id ~= 0 and LV.Plain(Apollo.GetString(id)) or nil return str ~= "" and str or nil end

-- A quest's title: the client's when the quest is in the log, else the title text id `t` of its step, or of the first
-- step of that quest in the route that has one (a turn-in, a quest the game pushes), else its number.
function LV.Title(q, t)
	local quest = LV.Quest(q)
	local str = quest and LV.Plain(quest:GetTitle())
	if str and str ~= "" then return str end
	for _, s in ipairs(not t and LV.route and LV.route.steps or {}) do
		if s.q == q and s.t then t = s.t break end
	end
	return Get(t) or string.format(L.LvlQuestN, q)
end

-- Whether objective i of quest q is complete (the client's count reaches what it needs).
function LV.ObjDone(q, i)
	local n, need = LV.rt.objective(q, i)
	return (need or 0) > 0 and (n or 0) >= need
end

-- The words for a step, from the game: the quest's title and objective, the NPC's name, the mission's name. `marks`:
-- each objective of a step with several marked done or open, as the rows are.
function LV.Text(s, marks)
	local quest = s.q and LV.Quest(s.q)
	local title = s.q and LV.Title(s.q, s.t) or ""
	local npc = Get(s.nt)
	if s.k == "accept" then return string.format(L.LvlAccept, title), npc and string.format(L.LvlFrom, npc) end
	if s.k == "turnin" then return string.format(L.LvlTurnin, title), npc and string.format(L.LvlTo, npc) end
	if s.k == "item" then return string.format(L.LvlItem, title) end
	if s.k == "call" then return string.format(L.LvlCall, title) end
	if s.k == "obj" or s.k == "group" then
		local parts = {}
		local several = marks and s.objs and #s.objs > 1
		for _, i in ipairs(s.objs or { s.obj }) do
			local str = quest and LV.Plain(quest:GetObjectiveDescription(i))
			str = (str and str ~= "") and str or string.format(L.LvlObjectiveN, i + 1, title)
			parts[#parts + 1] = several and ((LV.ObjDone(s.q, i) and LV.DONE or LV.OPEN) .. str) or str
		end
		return table.concat(parts, "\n"), title
	end
	if s.k == "path" then return string.format(L.LvlPathStep, Get(s.t) or string.format(L.LvlMissionN, s.m or 0)) end
	if s.k == "event" then return string.format(L.LvlEventStep, Get(s.t) or string.format(L.LvlEventN, s.e or 0)) end
	if s.k == "level" then return string.format(L.LvlLevel, s.lv or 0) end
	if s.k == "goto" then return L.LvlGoto end
	if s.k == "note" then return Get(s.t) or L.LvlNote end
	return string.format(L.LvlStep, s.k)
end

-- A step's live count from the quest log: "5 / 8" for one objective; for several, how many of them are done ("1 / 2":
-- their counts are not added, one may count kills and another a percentage).
function LV.Count(s)
	if not (s.q and (s.obj or s.objs)) then return nil end
	local objs = s.objs or { s.obj }
	if #objs == 1 then
		local n, need = LV.rt.objective(s.q, objs[1])
		return (need or 0) > 0 and string.format("%d / %d", n or 0, need) or nil
	end
	local n = 0
	for _, i in ipairs(objs) do if LV.ObjDone(s.q, i) then n = n + 1 end end
	return string.format("%d / %d", n, #objs)
end

-- Recompute every step's state and the current step, then redraw.
function LV:Refresh()
	if not (E and self.st) then return end
	local faction = self.rt.faction()
	local key, route = nil, nil
	if faction then key, route = LV.RouteFor(faction, self.rt.level()) end
	if key ~= self.key then self.key, self.route = key, route end
	self.ready = QuestLib.IsInitialized == nil or QuestLib.IsInitialized()
	LV.Quests()
	if self.route and self.ready then
		self.states, self.current = LV.States(self.route, self.rt, self.st, Cfg())
		self.under = LV.UnderLevel(self.route, self.current, self.rt, self.st)
		self.side = self.under and LV.Side(self.route, self.states, self.rt, 3) or nil
		self.underStep = nil
		-- Quests the client now reports done are kept: it may forget them later. (Only the client's word: a Done
		-- pressed by the player stays in st.done, which Back can take back.)
		for _, s in ipairs(self.route.steps) do
			if s.k == "turnin" and self.rt.state(s.q) == "completed" then self.st.q[s.q] = true end
		end
	else
		self.states, self.current, self.under, self.side = nil, nil, nil, nil
	end
	-- Where the guide stands: the current step, and the level step put before it while under-level. When that moves,
	-- a place the player pointed at ("Point here", /eui levelling way) is dropped, and so is the undo of the last
	-- action unless that action moved it: Back undoes the last action, not what the player has played since.
	local at = self.current and (self.current .. (self.under and "u" or "")) or nil
	if at ~= self.at then
		self.at, self.way = at, nil
		if not self.acted then self.undo = nil end
	end
	self.acted = nil
	if self.Draw then self:Draw() end
	if self.Point then self:Point() end
	if self.Pins then self:Pins() end
end

-- The step the pointer and the frame show first: the current one, or while under-level a level step put before it
-- (pointing at the nearest side content).
function LV:Step()
	if not (self.route and self.current) then return nil end
	if self.under then
		local near = self.side and self.side[1] and self.route.steps[self.side[1]]
		self.underStep = self.underStep or { k = "level", lv = self.under, under = true, at = near and near.at, w = near and near.w }
		return self.underStep
	end
	return self.route.steps[self.current]
end

-- Skip or Done on the inserted level step: go on to the quest anyway (it is taken when the level is reached).
local function PastUnder(self)
	if not self.under then return false end
	local sig = "under:" .. self.route.steps[self.current].q
	self.st.done[sig] = true
	self.undo, self.acted = function() self.st.done[sig] = nil end, true
	self:Refresh()
	return true
end

-- Mark steps done, remembering how they were so that Back can undo it.
local function SetDone(self, sigs)
	local before = {}
	for _, sig in ipairs(sigs) do before[sig] = self.st.done[sig] or false self.st.done[sig] = true end
	self.undo, self.acted = function() for sig, was in pairs(before) do self.st.done[sig] = was or nil end end, true
	self:Refresh()
end

-- Point at a place until the step on screen changes (nil: back to the step's own place).
function LV:Way(at)
	self.way = at
	if self.Point then self:Point() end
end

-- Every half second: where the player is (the arrow, the distance, "go there" steps).
function LV:OnTick()
	local s = self:Step()
	if s and s.k == "goto" and s.at and (not s.w or s.w == self.rt.world()) then
		local x, _, z = self.rt.pos()
		if x and LV.Distance(x, z, s.at[1], s.at[3]) <= (s.r or 20) then
			self.st.done[LV.Sig(s, self.current)] = true
			return self:Refresh()
		end
	end
	if self.Tick then self:Tick() end
	-- The UI scale changed (the client's options or ours): redraw, so compact mode's cut is measured again.
	if self.Draw and self.scale ~= Apollo.GetConsoleVariable("ui.Scale") then self:Draw() end
end

-- Actions -------------------------------------------------------------------------------------------------------

function LV:SkipStep(i)
	if not i and PastUnder(self) then return end
	i = i or self.current
	if not (self.route and i) then return end
	local route = self.route
	LV.Skip(route, self.st, i)
	self.undo, self.acted = function() LV.Unskip(route, self.st, i) end, true
	self:Refresh()
end

-- Back: undo the last Skip, Done or "everything before here", or else reopen the step before the current one; with
-- nothing open but quests blocked, take back the skip that blocks them (after a reload there is no undo).
function LV:Back()
	if not self.route then return end
	local undo = self.undo
	self.undo = nil
	if undo then
		undo()
	elseif not self.current then
		local j = self.states and LV.Blocker(self.route, self.states)
		if not j then return end
		LV.Unskip(self.route, self.st, j)
	else
		local i = self.current - 1
		if i < 1 then return end
		self.st.done[LV.Sig(self.route.steps[i], i)] = nil
	end
	self:Refresh()
end

function LV:MarkDone(i)
	if not i and PastUnder(self) then return end
	i = i or self.current
	if not (self.route and i) then return end
	SetDone(self, { LV.Sig(self.route.steps[i], i) })
end

function LV:DoneBefore(i) SetDone(self, LV.SigsBefore(self.route, i)) end

function LV:Sync()
	STATES = nil
	tMissions = nil
	self:Refresh()
	if self.route then E:Print(string.format(L.LvlSyncDone, self.current or #self.route.steps, #self.route.steps)) end
end

-- /eui levelling ...
function LV:Slash(str)
	local cmd, rest = (str or ""):match("^%s*(%S*)%s*(.-)%s*$")
	if cmd == "" then return self:Toggle() end
	if cmd == "sync" then return self:Sync() end
	if cmd == "skip" then return self:SkipStep() end
	if cmd == "back" then return self:Back() end
	if cmd == "way" then
		local x, z = rest:match("^(-?[%d.]+)%s+(-?[%d.]+)$")
		if x then return self:Way({ tonumber(x), 0, tonumber(z) }) end
		if rest == "" or rest == "clear" then return self:Way(nil) end
	end
	if cmd == "record" and self.Record then return self:Record(rest) end
	if cmd == "dump" then
		local s = self:Step()
		if s then
			local out = {}
			for k, v in pairs(s) do out[#out + 1] = k .. "=" .. (type(v) == "table" and table.concat(v, ",") or tostring(v)) end
			table.sort(out)
			E:Print(string.format("%s #%d: %s", tostring(self.key), self.current, table.concat(out, " ")))
		end
		return
	end
	E:Print(L.LvlHelp)
end

function LV:Toggle()
	Cfg().enabled = not Cfg().enabled
	self:Refresh()
end

-- Settings ------------------------------------------------------------------------------------------------------

function LV:Options()
	local function Toggle(label, key) return { type = "toggle", label = label, path = "levelling." .. key, onChange = function() self:Refresh() end } end
	return {
		{ type = "header", label = L.Levelling },
		Toggle(L.LvlEnabled, "enabled"),
		{ type = "select", label = L.LvlPointer, path = "levelling.pointer", onChange = function() self:Refresh() end, values = {
			{ "arrow", L.LvlPointerArrow }, { "nav", L.LvlPointerNav }, { "both", L.LvlPointerBoth }, { "none", L.LvlPointerNone } } },
		Toggle(L.LvlAutoAccept, "autoAccept"),
		Toggle(L.LvlAutoTurnin, "autoTurnin"),
		Toggle(L.LvlPaths, "paths"),
		Toggle(L.LvlEvents, "events"),
		Toggle(L.LvlChallenges, "challenges"),
		Toggle(L.LvlGroup, "group"),
		Toggle(L.LvlPins, "pins"),
		{ type = "range", label = L.LvlOutlevel, path = "levelling.outlevel", min = 0, max = 10, step = 1, onChange = function() self:Refresh() end },
		Toggle(L.LvlXpLine, "xp"),
		Toggle(L.LvlFade, "fade"),
		Toggle(L.LvlCompact, "compact"),
		Toggle(L.LvlRecorder, "record"),
		{ type = "input", name = "RecLog", label = "", height = 80, multiLine = true, readOnly = true, get = function() return self:RecText() end },
		{ type = "copy", label = L.CopyToClipboard, get = function() return self:RecText() end },
		{ type = "execute", label = L.LvlReset, func = function()
			E.db.char.levelling = nil
			self.st = LV.Store(E.db.char)
			E:Print(L.LvlResetDone)
			self:Refresh()
		end },
	}
end

-- Events --------------------------------------------------------------------------------------------------------

function LV:OnQuestStateChanged(quest, eState)
	if quest and eState == Quest.QuestState_Completed and self.st then self.st.q[quest:GetId()] = true end
	-- Its reward picked by hand (completed), or the quest abandoned or botched: "Pick your reward" is done with (client
	-- check: it came back with the step after a quest reset).
	if quest and self.rewardPending == quest:GetId() and (eState == Quest.QuestState_Completed
		or eState == Quest.QuestState_Abandoned or eState == Quest.QuestState_Botched) then
		self.rewardPending = nil
	end
	if self.OnQuestRecord then self:OnQuestRecord(quest, eState) end
	self:Refresh()
end

function LV:OnPathChanged()
	tMissions = nil
	self:Refresh()
end

function LV:OnObjective(quest, nIndex)
	if self.OnRecObjective then self:OnRecObjective(quest, nIndex) end
	self:Refresh()
end

function LV:OnLevel(nLevel)
	if self.OnRecLevel then self:OnRecLevel(nLevel) end
	self:Refresh()
end

function LV:OnWorld()
	if self.OnRecWorld then self:OnRecWorld() end
	self.way = nil -- a place in the old world
	self:Refresh()
end

-- The player's path mission `m` (the client's object), or nil.
function LV.PathMission(m)
	local ok, eps = pcall(PlayerPathLib.GetEpisodes)
	for _, ep in ipairs(ok and eps or {}) do
		for _, pm in ipairs(ep:GetMissions() or {}) do
			if pm:GetId() == m then return pm end
		end
	end
end

-- A holdout ended (SoldierHoldoutEnd): when it is the current path step's own holdout, a failure says on that step to
-- start it again and a success clears that. ponytail: the line stays while a retried holdout runs; clear it on
-- SoldierHoldoutNextWave if that reads wrong.
function LV:OnHoldoutEnd(solHoldout, eReason)
	local s = self:Step()
	local pm = solHoldout ~= nil and s and s.k == "path" and LV.PathMission(s.m)
	if not (pm and pm.GetSoldierHoldout and pm:GetSoldierHoldout() == solHoldout) then return end
	self.pathFailed = eReason ~= PathMission.PlayerPathSoldierResult_Success and s.m or nil
	if self.Draw then self:Draw() end
end

-- A public event ended: won (CompleteSuccess), it is kept as done (the client has no record of events won).
function LV:OnEventEnd(peEvent, eReason)
	local won = PublicEvent and eReason == PublicEvent.PublicEventParticipantRemoveReason_CompleteSuccess
	if not (peEvent and self.st and won) then return end
	self.st.ev[peEvent:GetId()] = true
	if self.OnRecEvent then self:OnRecEvent(peEvent) end
	self:Refresh()
end

function LV:OnMission(mission)
	if self.OnRecMission then self:OnRecMission(mission) end
	self:OnPathChanged()
end

function LV:OnLoad()
	E = EldanUI_Shared
	L = E.L
	LV.E, LV.L = E, L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	E:RegisterDefaults("levelling", LV.defaults)
	self.st = LV.Store(E.db.char)
	E:On("ProfileChanged", function() self.st = LV.Store(E.db.char) self:Rebuild() end)
	E:On("ThemeChanged", function() self:Rebuild() end)
	E.slash.levelling = function(str) self:Slash(str) end
	E:RegisterOptions("levelling", L.Levelling, 80, self:Options())
	-- One handler per event (a second registration for the same event and object would replace the first).
	for _, ev in ipairs({ "QuestInit", "QuestTrackedChanged", "EpisodeStateChanged", "SubZoneChanged", "CharacterCreated" }) do
		Apollo.RegisterEventHandler(ev, "Refresh", self)
	end
	for ev, fn in pairs({ QuestStateChanged = "OnQuestStateChanged", QuestObjectiveUpdated = "OnObjective",
		PlayerLevelChange = "OnLevel", ChangeWorld = "OnWorld", PlayerPathMissionComplete = "OnMission",
		SoldierHoldoutEnd = "OnHoldoutEnd", PublicEventEnd = "OnEventEnd" }) do
		Apollo.RegisterEventHandler(ev, fn, self)
	end
	for _, ev in ipairs({ "PlayerPathMissionUpdate", "PlayerPathRefresh", "SetPlayerPath" }) do
		Apollo.RegisterEventHandler(ev, "OnPathChanged", self)
	end
	if self.OnLoadParts then self:OnLoadParts() end
	self.timer = ApolloTimer.Create(0.5, true, "OnTick", self)
	self:Rebuild()
end

-- Windows built again (a new look, another profile); the parts add themselves to LV.builders.
LV.builders = LV.builders or {}
function LV:Rebuild()
	for _, fn in ipairs(LV.builders) do fn(self) end
	self:Refresh()
end

Apollo.RegisterAddon(LV, false, "", { "EldanUI" })
