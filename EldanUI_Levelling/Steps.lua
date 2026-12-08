-- Eldan UI levelling guide: the step model, with no window and no client calls of its own. Everything it asks of the
-- game goes through `rt` (Levelling.lua gives the real one; the tests give their own):
--   rt.state(q)          "none", "accepted", "achieved", "completed" or "botched"
--   rt.objective(q, i)   completed, needed (the client's GetObjectiveCompleted / GetObjectiveNeeded, index i)
--   rt.level(), rt.path() (PlayerPathType), rt.race(name) (true when the character is of that race), rt.class()
--   rt.mission(m)        true when the path mission is done; rt.pos() x, y, z; rt.world() the world id
-- A route is { steps = { step, ... } }; a step's fields are in tools/levelling (build.py, check.py).
-- `st` is the character's saved record: { done = { [sig] = true }, skipped = { [sig] = true }, q = { [quest] = true },
-- ev = { [event] = true } } (q: quests seen completed, kept because the client may not report a quest finished long
-- ago; ev: public events seen won, which the client keeps no record of).

EldanUI_Levelling = EldanUI_Levelling or {}
local LV = EldanUI_Levelling

-- A step's key in the saved record: its kind and what it is about, and its place for steps about nothing.
function LV.Sig(s, i)
	local what = s.q or s.m or s.e or s.lv or ("#" .. i)
	local part = s.obj or (s.objs and table.concat(s.objs, ",")) or ""
	return s.k .. ":" .. tostring(what) .. ":" .. tostring(part)
end

-- Whether a step is for this character and these settings: race, path, class, optional kinds.
function LV.Applies(s, rt, cfg)
	if s.race then
		local any = false
		for _, name in ipairs(s.race) do if rt.race(name) then any = true end end
		if not any then return false end
	end
	if s.path and s.path ~= rt.path() then return false end
	if s.cls and s.cls ~= rt.class() then return false end
	if s.k == "path" and not cfg.paths then return false end
	if s.k == "event" and not cfg.events then return false end
	if s.k == "challenge" and not cfg.challenges then return false end
	if s.k == "group" and not cfg.group then return false end
	return true
end

-- The quests done, as far as anyone can tell: the client says so, the saved record says so, or a quest that needs
-- them is in the log or done (a chain is done in order, so a later quest proves the earlier ones).
function LV.Completed(route, rt, st)
	local done, needs = {}, {}
	for _, s in ipairs(route.steps) do
		if s.q then
			if rt.state(s.q) == "completed" or st.q[s.q] then done[s.q] = true end
			if s.pre then needs[s.q] = s end
		end
	end
	local function Prove(q, depth)
		local s = needs[q]
		if not s or s.pany or depth > 50 then return end -- one of several is enough: which one is not known
		for _, p in ipairs(s.pre) do
			if not done[p] then done[p] = true Prove(p, depth + 1) end
		end
	end
	for q in pairs(needs) do
		local state = rt.state(q)
		if done[q] or state == "accepted" or state == "achieved" then Prove(q, 0) end
	end
	return done
end

-- Whether a step is done. `done` is LV.Completed's answer.
function LV.Done(s, i, rt, st, done)
	local k = s.k
	if st.done[LV.Sig(s, i)] then return true end
	if k == "turnin" then return done[s.q] == true end
	if k == "accept" or k == "call" or k == "item" then
		local state = rt.state(s.q)
		return done[s.q] == true or state == "accepted" or state == "achieved"
	end
	if k == "obj" or k == "group" then
		if done[s.q] or rt.state(s.q) == "achieved" then return true end
		if rt.state(s.q) ~= "accepted" then return false end
		for _, o in ipairs(s.objs or { s.obj }) do
			local n, need = rt.objective(s.q, o)
			if not need or need == 0 or (n or 0) < need then return false end
		end
		return true
	end
	if k == "path" then return rt.mission(s.m) == true end
	if k == "event" then return (st.ev or {})[s.e] == true end
	if k == "level" then return rt.level() >= (s.lv or 0) end
	return false -- goto, note, train...: done when the player gets there or says so (st.done)
end

-- The quests skipped, and the ones that cannot be done because of them (with the quest they need). A quest done
-- (`done`, LV.Completed's answer) counts as done even when the player skipped it: its follow-ups are open.
function LV.Blocked(route, st, done)
	local skipped, blocked = {}, {}
	for i, s in ipairs(route.steps) do
		if s.q and st.skipped[LV.Sig(s, i)] and not (done and done[s.q]) then skipped[s.q] = true end
	end
	local changed = true
	while changed do
		changed = false
		for _, s in ipairs(route.steps) do
			if s.q and s.pre and not skipped[s.q] and not blocked[s.q] then
				local gone, n = nil, 0
				for _, p in ipairs(s.pre) do
					if skipped[p] or blocked[p] then gone, n = gone or p, n + 1 end
				end
				if gone and (not s.pany or n == #s.pre) then blocked[s.q], changed = gone, true end
			end
		end
	end
	return skipped, blocked
end

-- Each quest's facts from its first step that has them: ql (its level), ml (the level it needs), opt (a side quest).
function LV.QuestInfo(route)
	if route.info then return route.info end
	local info = {}
	for _, s in ipairs(route.steps) do
		if s.q then
			local qi = info[s.q] or {}
			qi.ql, qi.ml, qi.opt = qi.ql or s.ql, qi.ml or s.ml, qi.opt or s.opt
			info[s.q] = qi
		end
	end
	route.info = info
	return info
end

-- Every step's state: "done", "skipped" (by the player, or `auto` "outlevelled"), "blocked" (with the quest it
-- needs), "hidden" (not for this character), or "open" (`grey` when outlevelled but kept: the chain needs it); and
-- the current step, the first open one. Outlevelled: the quest is more than cfg.outlevel levels below the player
-- (0: never); a side quest not yet taken is skipped then, a quest the chain needs is kept. A public event above the
-- player's level (its ml) is skipped ("underlevel") until the player reaches it, so neither the route nor the side
-- list offers it before.
function LV.States(route, rt, st, cfg)
	local done = LV.Completed(route, rt, st)
	local skipped, blocked = LV.Blocked(route, st, done)
	local info, gap, level = LV.QuestInfo(route), cfg.outlevel or 0, rt.level()
	local out, current = {}, nil
	for i, s in ipairs(route.steps) do
		local state, why, auto, grey
		local qi = s.q and info[s.q]
		local over = gap > 0 and qi and qi.ql and level - qi.ql > gap
		if not LV.Applies(s, rt, cfg) then state = "hidden"
		elseif LV.Done(s, i, rt, st, done) then state = "done"
		elseif st.skipped[LV.Sig(s, i)] or (s.q and skipped[s.q]) then state = "skipped"
		elseif s.q and blocked[s.q] then state, why = "blocked", blocked[s.q]
		elseif over and qi.opt and rt.state(s.q) == "none" then state, auto = "skipped", "outlevelled"
		elseif s.k == "event" and s.ml and level < s.ml then state, auto = "skipped", "underlevel"
		else state, grey = "open", over or nil end
		out[i] = { state = state, needs = why, auto = auto, grey = grey }
		if state == "open" and not current then current = i end
	end
	return out, current, done
end

-- Under-level: the level the current step's quest needs before it can be taken, when the player is below it (and has
-- not said to go on anyway: st.done["under:<quest>"]).
function LV.UnderLevel(route, current, rt, st)
	local s = current and route.steps[current]
	if not (s and s.q and (s.k == "accept" or s.k == "item" or s.k == "call")) then return nil end
	local qi = LV.QuestInfo(route)[s.q]
	if qi.ml and rt.level() < qi.ml and not st.done["under:" .. s.q] then return qi.ml end
	return nil
end

-- Side content while under-level: open steps of side quests, path missions and public events in this world that the player can do
-- now, nearest first, at most n.
function LV.Side(route, states, rt, n)
	local info, level, world = LV.QuestInfo(route), rt.level(), rt.world()
	local x, _, z = rt.pos()
	local out = {}
	for i, s in ipairs(route.steps) do
		local qi = s.q and info[s.q]
		local side = s.k == "path" or s.k == "event" or s.k == "challenge" or (qi and qi.opt)
		if states[i].state == "open" and side and s.at and s.w == world and not (qi and qi.ml and qi.ml > level) then
			out[#out + 1] = i
		end
	end
	if x then
		local function D(i) local a = route.steps[i].at return LV.Distance(x, z, a[1], a[3]) end
		table.sort(out, function(a, b) return D(a) < D(b) end)
	end
	while #out > n do out[#out] = nil end
	return out
end

-- Whether the route is finished for this character, once no step is open: not when its last quest is for another
-- race, path or class (the route goes on elsewhere for them: an Aurin after the New Player Experience).
function LV.Finished(route, states)
	for i = #route.steps, 1, -1 do
		if route.steps[i].q then return states[i].state ~= "hidden" end
	end
	return true
end

-- The open steps after the current one, at most n.
function LV.Next(states, current, n)
	local out = {}
	if not current then return out end
	for i = current + 1, #states do
		if states[i].state == "open" then
			out[#out + 1] = i
			if #out >= n then break end
		end
	end
	return out
end

-- The rows under the current step, at most n: the first quest blocked before it (the player skipped past its chain),
-- then the steps after it that are open or blocked, a blocked quest once. Blocked rows show "needs X". With no current
-- step (nothing open), the blocked quests from the start.
function LV.Rows(route, states, current, n)
	local out, seen = {}, {}
	local function Add(i)
		local q = route.steps[i].q
		if states[i].state == "blocked" and not seen[q] then
			seen[q] = true
			out[#out + 1] = i
		elseif states[i].state == "open" then out[#out + 1] = i end
	end
	local c = current or 0
	local blocked
	for i = 1, c - 1 do
		if states[i].state == "blocked" then blocked = i break end
	end
	-- The current quest's objectives already done stay in view, marked, until it is handed in (the latest ones, room
	-- left for the blocked row and one step ahead).
	local q = current and route.steps[current].q
	local done = {}
	for i = 1, c - 1 do
		local s = route.steps[i]
		if q and s.q == q and (s.k == "obj" or s.k == "group") and states[i].state == "done" then done[#done + 1] = i end
	end
	for i = math.max(1, #done - (n - 1 - (blocked and 1 or 0)) + 1), #done do out[#out + 1] = done[i] end
	if blocked then Add(blocked) end
	for i = c + 1, #states do
		if #out >= n then break end
		Add(i)
	end
	return out
end

-- With nothing open: the first step of the quest the first blocked step waits for (Back takes its skip back). In
-- route order that is the skipped quest itself: a chain's earlier quests come first.
function LV.Blocker(route, states)
	local q
	for i = 1, #states do if states[i].state == "blocked" then q = states[i].needs break end end
	for i, s in ipairs(route.steps) do if q and s.q == q then return i end end
	return nil
end

-- Skip a step: for a quest, every step of that quest (its follow-ups then show "needs").
function LV.Skip(route, st, i)
	local s = route.steps[i]
	if not s then return end
	for j, t in ipairs(route.steps) do
		if j == i or (s.q and t.q == s.q) then st.skipped[LV.Sig(t, j)] = true end
	end
end

-- Undo a skip (the "back" command): the quest's steps are open again.
function LV.Unskip(route, st, i)
	local s = route.steps[i]
	if not s then return end
	for j, t in ipairs(route.steps) do
		if j == i or (s.q and t.q == s.q) then st.skipped[LV.Sig(t, j)] = nil end
	end
end

-- "Mark everything before here done" (the player's answer when the client forgot old quests): the keys to mark.
function LV.SigsBefore(route, i)
	local sigs = {}
	for j = 1, i - 1 do sigs[#sigs + 1] = LV.Sig(route.steps[j], j) end
	return sigs
end

-- The arrow: the angle (degrees, clockwise on screen, 0 = straight ahead) from the player at (px, pz) facing (fx, fz)
-- to (tx, tz). Bearings are taken from north (-z) towards east (+x), as the map draws them, for both the target and
-- the facing, so the convention cancels out.
function LV.Angle(px, pz, fx, fz, tx, tz)
	local bearing = math.atan2(tx - px, -(tz - pz))
	local heading = math.atan2(fx, -fz)
	return math.deg(bearing - heading) % 360
end

function LV.Distance(px, pz, tx, tz) return math.sqrt((tx - px) ^ 2 + (tz - pz) ^ 2) end
