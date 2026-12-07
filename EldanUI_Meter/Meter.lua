-- Eldan UI damage meter: what the group did, per fight and overall, from the combat log. MIT, our own work.
--
-- A fight starts with the first hit between the group and anything else, and ends when nobody in the group has
-- been in combat for 3 s. A boss from an installed encounter pack (EldanUI_Packs) starts a fight of its own: the
-- trash before the pull stays in the fight before. Pets count for their owner.
--
-- Sharing: Eldan UI users send their own totals for the running fight on the group addon channel every 3 s, and
-- once when it ends ("m:<start>:<damage>:<healing>:<interrupts>:<deaths>", start = server time of day in seconds).
-- A shared total replaces what our own log saw of that player, since a log only sees so much; the ability
-- breakdown and the death recap stay our own log's.
--
-- Saved per character: the last 20 fights (E.db.char.meter.fights, newest first).

EldanUI_Meter = EldanUI_Meter or {}
local M = EldanUI_Meter
local E

M.KEEP, M.END_AFTER, M.SHARE_EVERY, M.HITS = 20, 3, 3, 5
M.MODES = { "d", "h", "i", "x" } -- damage, healing, interrupts, deaths
M.recent = {} -- name -> the last hits taken (not saved)

function M.Init(e) E = e end

function M.Store()
	local c = E.db.char
	c.meter = c.meter or { fights = {} }
	return c.meter
end

function M.Fights() return M.Store().fights end
function M.Live()
	local f = M.Fights()[1]
	return f and f.live and f or nil
end

local function IsGroup(u) return u ~= nil and (u:IsThePlayer() or u:IsInYourGroup()) end

-- The group player credited for what `unit` did: the owner of a pet, or the unit itself.
function M.Source(unit, owner)
	if IsGroup(owner) then return owner end
	if IsGroup(unit) and unit:GetType() == "Player" then return unit end
end

-- Server time of day in seconds: the same on every client, so fights can be matched across the group.
function M.Clock()
	local t = GameLib.GetServerTime and GameLib.GetServerTime()
	if type(t) == "table" and t.nHour then return t.nHour * 3600 + (t.nMinute or 0) * 60 + (t.nSecond or 0) end
	return os.time() % 86400
end

-- Boss names from the installed packs (an alert's load.encounter; several names split by , or ;).
function M.Bosses()
	if M.bosses then return M.bosses end
	M.bosses = {}
	for _, p in pairs(EldanUI_Packs or {}) do
		for _, a in ipairs(p.alerts or {}) do
			for n in tostring(a.load and a.load.encounter or ""):gmatch("[^,;]+") do
				n = n:match("^%s*(.-)%s*$")
				if n ~= "" then M.bosses[n] = true end
			end
		end
	end
	return M.bosses
end

function M.Start(now, boss)
	local list = M.Fights()
	local f = { live = true, t0 = now, last = now, key = M.Clock(), boss = boss, players = {}, spells = {}, targets = {},
		deaths = {}, shared = {} }
	table.insert(list, 1, f)
	while #list > M.KEEP do table.remove(list) end
	M.dirty = true
	return f
end

function M.End(f)
	if not (f and f.live) then return end
	f.live, f.dur = nil, math.max(1, f.last - f.t0)
	M.dirty = true
	if M.OnEnd then M.OnEnd(f) end
end

local function Player(f, unit)
	local name = unit:GetName()
	local p = f.players[name]
	if not p then
		p = { c = unit:GetClassId(), d = 0, h = 0, i = 0, x = 0, s = { d = {}, h = {}, i = {} } }
		f.players[name] = p
	end
	return p, name
end

local function Add(f, p, mode, spl, n)
	p[mode] = p[mode] + n
	local id = spl and spl:GetId() or 0
	if spl and not f.spells[id] then f.spells[id] = spl:GetName() end
	p.s[mode][id] = (p.s[mode][id] or 0) + n
	M.dirty = true
end

-- A hit or heal without a real spell (none, or id 0) is skipped: Bezgelor's client log gets every hit twice, once
-- with a nameless spell of id 0 (seen 2026-12-06); retail damage always names its spell.
local function Real(spl) return spl ~= nil and (spl:GetId() or 0) ~= 0 end

-- CombatLogDamage / CombatLogMultiHit.
function M.OnDamage(t, now)
	if not Real(t.splCallingSpell) then return end
	local src = M.Source(t.unitCaster, t.unitCasterOwner)
	local tgt = t.unitTarget
	if not tgt then return end
	local bTgtGroup = IsGroup(tgt) or IsGroup(t.unitTargetOwner)
	local n = (t.nDamageAmount or 0) + (t.nShield or 0) + (t.nAbsorbtion or 0)
	local f = M.Live()
	if src and not bTgtGroup and n > 0 then
		local strTgt = tgt:GetName() or "?"
		local bBoss = M.Bosses()[strTgt]
		if not f then
			f = M.Start(now, bBoss and strTgt or nil)
		elseif bBoss and not f.boss then
			-- A boss pull: the fight so far was the trash before it.
			M.End(f)
			f = M.Start(now, strTgt)
		end
		f.last = now
		if f.boss == strTgt then M.bossUnit = tgt end
		Add(f, Player(f, src), "d", t.splCallingSpell, n)
		f.targets[strTgt] = (f.targets[strTgt] or 0) + n
	elseif bTgtGroup and tgt:GetType() == "Player" then
		local strFrom = t.unitCaster and t.unitCaster:GetName()
		if not f and n > 0 and strFrom and not IsGroup(t.unitCaster) then f = M.Start(now, M.Bosses()[strFrom] and strFrom or nil) end
		if not f then return end
		f.last = now
		if f.boss and f.boss == strFrom then M.bossUnit = t.unitCaster end
		if strFrom and not IsGroup(t.unitCaster) then f.targets[strFrom] = f.targets[strFrom] or 0 end -- names a fight we only took hits in
		local name = tgt:GetName()
		local hits = M.recent[name] or {}
		M.recent[name] = hits
		local spl = t.splCallingSpell
		hits[#hits + 1] = { id = spl and spl:GetId() or 0, name = spl and spl:GetName() or "?", n = n, from = strFrom or "?", t = now }
		while #hits > M.HITS do table.remove(hits, 1) end
		if t.bTargetKilled then M.Death(tgt, now) end
	end
end

-- CombatLogHeal / CombatLogMultiHeal: only inside a fight, and only on the group.
function M.OnHeal(t, now)
	local f = M.Live()
	local src = M.Source(t.unitCaster, t.unitCasterOwner)
	if not (f and src and (IsGroup(t.unitTarget) or IsGroup(t.unitTargetOwner))) then return end
	local n = t.nHealAmount or 0
	if n <= 0 or not Real(t.splCallingSpell) then return end
	f.last = now
	Add(f, Player(f, src), "h", t.splCallingSpell, n)
end

-- CombatLogInterrupted: the interrupter is the caster.
function M.OnInterrupt(t, now)
	local f = M.Live()
	local src = M.Source(t.unitCaster, t.unitCasterOwner)
	if not (f and src) then return end
	f.last = now
	Add(f, Player(f, src), "i", t.splInterruptingSpell or t.splCallingSpell, 1)
end

-- A group player died (a killing blow in the log, or CombatLogDeath for you): one death, with its last hits.
function M.Death(unit, now)
	local f = M.Live()
	if not (f and unit) then return end
	local p, name = Player(f, unit)
	local last = f.deaths[#f.deaths]
	if last and last.name == name and now - f.t0 - last.at < 2 then return end
	p.x = p.x + 1
	-- Each hit keeps how long before the death it landed (the hits can come from an earlier fight).
	local hits = {}
	for _, h in ipairs(M.recent[name] or {}) do hits[#hits + 1] = { id = h.id, name = h.name, n = h.n, from = h.from, ago = now - h.t } end
	f.deaths[#f.deaths + 1] = { name = name, at = now - f.t0, hits = hits }
	M.recent[name] = nil
	M.dirty = true
end

-- A boss fight goes on while its boss is alive and in combat (with whoever is tanking it), as Phase 9's encounter
-- state does.
local function BossBusy(f)
	local u = M.bossUnit
	return f.boss ~= nil and u ~= nil and u:IsValid() and u:GetName() == f.boss and not u:IsDead() and u:IsInCombat()
end

-- Ends the fight once nobody in the group is in combat; anyInCombat() is asked only after END_AFTER quiet seconds.
function M.Tick(now, anyInCombat)
	local f = M.Live()
	if f and now - f.last >= M.END_AFTER and not anyInCombat() and not BossBusy(f) then M.End(f) end
end

-- Sharing -------------------------------------------------------------------------------------------------------

function M.Message(f, strMe)
	local p = f.players[strMe]
	if not p then return nil end
	return string.format("m:%d:%d:%d:%d:%d", f.key, p.d, p.h, p.i, p.x)
end

-- A totals message from a group member: the fight it belongs to started within 20 s of ours.
function M.OnShare(strMsg, strSender, isMember, strMe)
	local key, d, h, i, x = tostring(strMsg):match("^m:(%d+):(%d+):(%d+):(%d+):(%d+)$")
	if not key or strSender == strMe or not isMember(strSender) then return false end
	key = tonumber(key)
	for n, f in ipairs(M.Fights()) do
		if n > 3 then break end
		local gap = math.abs(f.key - key) % 86400
		if math.min(gap, 86400 - gap) <= 20 then
			f.shared[strSender] = { d = tonumber(d), h = tonumber(h), i = tonumber(i), x = tonumber(x) }
			M.dirty = true
			return true
		end
	end
	return false
end

-- Reading ----------------------------------------------------------------------------------------------------

function M.Duration(f, now)
	if f.live then return math.max(1, (now or f.last) - f.t0) end
	return f.dur or 1
end

-- What a fight is called: its boss, or what the group hit hardest.
function M.Name(f)
	if f.boss then return f.boss end
	local best, n = nil, -1
	for name, v in pairs(f.targets) do if v > n then best, n = name, v end end
	return best or "?"
end

local function Value(f, name, p, mode)
	local s = f.shared[name]
	return s and s[mode] or (p and p[mode]) or 0
end

-- Rows for one fight (or all kept fights when f is "overall"): { name, class, value, perSec }, biggest first.
function M.Rows(f, mode, now)
	local fights = f == "overall" and M.Fights() or { f }
	local totals, classes, dur = {}, {}, 0
	for _, g in ipairs(fights) do
		dur = dur + M.Duration(g, now)
		for name, p in pairs(g.players) do
			totals[name] = (totals[name] or 0) + Value(g, name, p, mode)
			classes[name] = p.c
		end
		for name in pairs(g.shared) do
			if not g.players[name] then totals[name] = (totals[name] or 0) + Value(g, name, nil, mode) end
		end
	end
	local rows = {}
	for name, v in pairs(totals) do
		if v > 0 then rows[#rows + 1] = { name = name, class = classes[name], value = v, perSec = v / math.max(1, dur) } end
	end
	table.sort(rows, function(a, b) return a.value > b.value or (a.value == b.value and a.name < b.name) end)
	return rows, dur
end

-- One player's abilities in a mode, one row per name (a spell can log under several ids): { id, name, value, share },
-- biggest first.
function M.Abilities(f, name, mode)
	local fights = f == "overall" and M.Fights() or { f }
	local by, ids, total = {}, {}, 0
	for _, g in ipairs(fights) do
		local p = g.players[name]
		for id, v in pairs(p and p.s[mode] or {}) do
			local key = g.spells[id] or "?"
			by[key] = (by[key] or 0) + v
			ids[key] = ids[key] or id
			total = total + v
		end
	end
	local rows = {}
	for key, v in pairs(by) do rows[#rows + 1] = { id = ids[key], name = key, value = v, share = v / math.max(1, total) } end
	table.sort(rows, function(a, b) return a.value > b.value end)
	return rows
end

-- The top five as chat lines.
function M.Report(f, mode, label, short, now)
	local rows, dur = M.Rows(f, mode, now)
	local strFight = f == "overall" and "Overall" or M.Name(f)
	local lines = { string.format("Eldan UI %s: %s (%d:%02d)", label, strFight, math.floor(dur / 60), math.floor(dur % 60)) }
	for i = 1, math.min(5, #rows) do
		local r = rows[i]
		local per = (mode == "d" or mode == "h") and string.format(" (%s/s)", short(r.perSec)) or ""
		lines[#lines + 1] = string.format("%d. %s %s%s", i, r.name, short(r.value), per)
	end
	return lines
end

function M.Reset()
	M.Store().fights = {}
	M.recent = {}
	M.dirty = true
end

-- After a reload: a fight still marked running ended when the UI went away.
function M.Restore()
	for _, f in ipairs(M.Fights()) do
		if f.live then f.live, f.dur = nil, math.max(1, f.last - f.t0) end
	end
end
