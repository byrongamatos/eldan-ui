-- Plain Lua 5.1 checks for the parts of Eldan UI that need no client: lua5.1 tests/run.lua
dofile("EldanUI/Util.lua")
dofile("EldanUI/Tags.lua")
local U = EldanUI_Shared.Util

local function eq(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do if not eq(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local profile = {
	general = { theme = "holo", uiScale = 1.25, autoScale = false, name = "a:b;c=d\n\"x\"" },
	movers = { Player = { 0.5, 1, 0.5, 1, -300, -250, -60, -200 } },
	list = { "one", "two", 3 }, [7] = true, empty = {},
}
assert(eq(U.Deserialize(U.Serialize(profile)), profile), "serialize round trip")
for _, s in ipairs({ "", "a", "f", "M", "Ma", "Man", "Many bytes \0\255 here" }) do
	assert(U.Base64Decode(U.Base64Encode(s)) == s, "base64 round trip: " .. s)
end
assert(U.Base64Encode("Man") == "TWFu" and U.Base64Encode("Ma") == "TWE=", "base64 known values")
assert(eq(U.Import(U.Export(profile)), profile), "export/import round trip")
assert(eq(U.Import("  " .. U.Export(profile) .. "\n"), profile), "import trims spaces")
for _, bad in ipairs({ "", "hello", "EUI1:", "EUI1:!!!!", "EUI1:" .. U.Base64Encode("t s5:abc"), "EUI1:" .. U.Base64Encode("n12"), "EUI1:" .. U.Base64Encode("s3:abcX") }) do
	assert(U.Import(bad) == nil, "rejects bad import: " .. bad)
end
assert(U.Import("EUI1:" .. U.Base64Encode("s3:abc")) == nil, "rejects a non-table")
assert(eq(U.Import("EUI1:" .. U.Base64Encode(U.Serialize(profile))), profile), "still imports old EUI1 strings")
-- Compression: round trips, including the code that refers to the entry being made (cScSc), and all bytes.
math.randomseed(7)
local samples = { "", "a", "ab", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "abababababababab", "cScScScSc", U.Serialize(profile) }
local all = {}
for i = 0, 255 do all[#all + 1] = string.char(i) end
samples[#samples + 1] = table.concat(all)
for _ = 1, 30 do
	local t = {}
	for i = 1, math.random(1, 3000) do t[i] = string.char(math.random(0, math.random(1, 3) == 1 and 255 or 6)) end
	samples[#samples + 1] = table.concat(t)
end
local big = {}
for i = 1, 6000 do big[i] = "alert" .. (i % 97) .. ";" end
samples[#samples + 1] = table.concat(big) -- over 4096 dictionary entries: 3-digit codes
for i, str in ipairs(samples) do
	local c = U.Compress(str)
	assert(not c:find("[^%w%+/]"), "compressed text is Base64 characters " .. i)
	assert(U.Decompress(c) == str, "compress round trip " .. i)
end
assert(#U.Compress(samples[#samples]) < #U.Base64Encode(samples[#samples]) / 4, "repetitive text shrinks well below plain Base64")
assert(U.Decompress("!!") == nil and U.Decompress("A") == nil and U.Decompress("//") == nil, "rejects damaged compressed text")
assert(U.Export(profile):sub(1, 5) == "EUI2:" and eq(U.Import(U.Export(profile, "EUA1:"), "EUA1:"), profile), "prefixes")
assert(U.Import(U.Export(profile, "EUA1:")) == nil, "a profile import refuses another kind")

local t = { a = { b = 1 } }
U.MergeDefaults(t, { a = { b = 2, c = 3 }, d = { e = 4 } })
assert(t.a.b == 1 and t.a.c == 3 and t.d.e == 4, "merge defaults")
U.Set(t, "x.y.z", 5)
assert(U.Get(t, "x.y.z") == 5 and U.Get(t, "a.b") == 1 and U.Get(t, "nope.no") == nil, "get/set paths")
local T = EldanUI_Shared.Tags
assert(T.Short(950) == "950" and T.Short(12345) == "12.3k" and T.Short(4500000) == "4.5m", "short numbers")
assert(T.Format("percent", 1, 3) == "33%" and T.Format("percent", 5, 0) == "0%", "percent")
assert(T.Format("deficit", 900, 1000) == "-100" and T.Format("deficit", 5, 5) == "", "deficit")
assert(T.Format("curmax", 12345, 20000) == "12.3k / 20.0k", "current / max")
assert(T.Format("curpct", 50, 100) == "50 | 50%" and T.Format("none", 1, 2) == "", "curpct and none")
assert(T.Money(0) == "0c" and T.Money(1234567) == "1p 23g 45s 67c" and T.Money(10005) == "1g 0s 5c", "money")
assert(T.Fraction(150, 100, 200) == 0.5 and T.Fraction(5, 10, 10) == 0 and T.Fraction(300, 100, 200) == 1, "fraction")
assert(T.Clock(20, 5, true) == "20:05" and T.Clock(20, 5) == "8:05 pm" and T.Clock(0, 0) == "12:00 am" and T.Clock(12, 30) == "12:30 pm", "clock")
local u = T.SplitUrls("see https://example.org/a, or www.test.com.")
assert(#u == 5 and u[5][1] == "." and u[1][1] == "see " and u[2][1] == "https://example.org/a" and u[2].url and u[3][1] == ", or " and u[4][1] == "www.test.com" and u[4].url, "urls")
assert(#T.SplitUrls("no links here") == 1 and #T.SplitUrls("") == 0, "no urls")
assert(T.ReplaceLinks("a [Sword] b [Quest]", { { iMin = 3, iLim = 10, data = "S" }, { iMin = 13, iLim = 20, data = "Q" } },
	function(d) return "<" .. d .. ">" end) == "a <S> b <Q>", "links")
assert(T.WhisperTarget("Whisper Bot hi there") == "Whisper Bot" and T.WhisperTarget("Pal hi", true) == "Pal"
	and T.WhisperTarget("Solo") == nil, "whisper target")
-- Alerts: text tokens, fractions, sharing strings and the checks on imports (no client needed for these).
dofile("EldanUI/Locale.lua")
Apollo = { RegisterAddon = function() end }
for _, f in ipairs({ "Triggers", "Displays", "Editor", "Alerts" }) do dofile("EldanUI_Alerts/" .. f .. ".lua") end
local AL = EldanUI_Alerts
for _, fn in ipairs(AL.inits) do fn() end
for _, t in ipairs(AL.strings) do for k, v in pairs(t) do rawset(EldanUI_Shared.L, k, v) end end
EldanUI_Shared.db = { profile = { alerts = { list = {}, order = {}, nextId = 1 }, movers = {} } }
-- No client here: building windows and redrawing the settings do nothing.
AL.Build = function() end
EldanUI_Shared.RefreshConfig = function() end
EldanUI_Shared.Print = function() end
local st = { name = "Clarity", stacks = 3, value = 250, max = 1000, expires = 12.5, duration = 10 }
assert(AL.Format("%n x%s %t %p %v/%m %c 100%%", st, 10, "hi") == "Clarity x3 2.5 25% 250/1000 hi 100%", "alert text tokens")
assert(AL.Format("%s", { stacks = 1 }, 0) == "" and AL.Format("%t", {}, 0) == "", "empty tokens")
assert(AL.Fraction(st, 10) == 0.25 and AL.Fraction({ value = 5, max = 10 }, 0) == 0.5 and AL.Fraction({}, 0) == 1, "fractions")
local function NewAlert(kind, extra)
	local x = { kind = kind, name = kind, triggers = { { type = "aura", names = "Clarity" } } }
	for k, v in pairs(extra or {}) do x[k] = v end
	return AL:Add(x)
end
local g = NewAlert("group", { triggers = {} })
local c1 = NewAlert("icon", { parent = g.id })
NewAlert("bar", { parent = g.id, triggers = { { type = "custom", code = "return true" } } })
local list, err, bCode = AL.ReadString(AL:ExportString(g))
assert(list and #list == 3 and list[1].kind == "group" and list[2].parent == g.id and bCode, "group export carries its alerts and flags code: " .. tostring(err))
local one, _, bCode1 = AL.ReadString(AL:ExportString(c1))
assert(one and #one == 1 and one[1].triggers[1].names == "Clarity" and not bCode1, "single export, no code")
AL:ImportList(list)
local db = EldanUI_Shared.db.profile.alerts
assert(#db.order == 6 and db.list[db.order[5]].parent == db.order[4], "import gets new ids and keeps the group")
assert(AL.ReadString("EUA1:" .. U.Compress(U.Serialize({ v = 1, alerts = { { kind = "rocket" } } }))) == nil, "rejects an unknown kind")
local odd = AL.ReadString("EUA1:" .. U.Compress(U.Serialize({ v = 1, alerts = { { kind = "icon", triggers = { { type = "nope" } }, display = 5 } } })))
assert(odd and #odd[1].triggers == 0 and odd[1].display == nil, "drops unknown triggers and malformed parts")
assert(AL.ReadString(U.Export(profile)) == nil, "an alert import refuses a profile string")
-- Custom code: its own globals, errors caught.
_G.leak = nil
local a = AL.Fill({ id = "t1", kind = "text", name = "t" })
local ok, r = AL:RunCode(a, "leak = 5 return string.upper('x')", {}, 0)
assert(ok and r == "X" and _G.leak == nil, "custom code reads globals but keeps its own")
E_printed = nil
EldanUI_Shared.Print = function(_, s) E_printed = s end
local ok2 = AL:RunCode(a, "error('boom')", {}, 0)
assert(not ok2 and E_printed and E_printed:find("boom") and AL:CodeError(a), "a code error is reported")
-- Big alerts go out in parts that import in any order; parts of two different strings do not mix.
math.randomseed(7)
local junk = {}
for i = 1, 60000 do junk[i] = string.char(math.random(97, 122)) end
local big = AL:Add({ kind = "text", name = "big", triggers = { { type = "custom", code = "return '" .. table.concat(junk) .. "'" } } })
local parts = AL:ExportParts(big)
assert(#parts >= 2, "a big alert splits")
for _, p in ipairs(parts) do assert(#p <= U.MaxPaste, "each part fits an edit box") end
local got, msg, bCodeBig, bPartial
for i = #parts, 1, -1 do got, msg, bCodeBig, bPartial = AL.ReadString(parts[i]) if i > 1 then assert(not got and bPartial, "waits for the rest") end end
assert(got and got[1].name == "big" and bCodeBig, "parts in reverse order import: " .. tostring(msg))
local bad = parts[1]:gsub(":(%d+):", ":1:", 1)
assert(AL.ReadString(bad) == nil and select(4, AL.ReadString(parts[2])) == true, "a part from another string starts over")
assert(#AL:ExportParts(c1) == 1, "a small alert is one string")

-- Group buff trigger: active when any member has it; value and max count them.
local function U_(name, buffs) return { GetName = function() return name end, GetId = function() return #name end,
	GetBuffs = function() return { arBeneficial = buffs, arHarmful = {} } end } end
local spl = { GetName = function() return "Clarity" end, GetId = function() return 5 end, GetIcon = function() return "i" end }
local members = { U_("Ann", {}), U_("Bob", { { splEffect = spl, nCount = 1, fTimeRemaining = 4 } }), U_("Cy", {}) }
GroupLib = { GetMemberCount = function() return #members end, GetUnitForGroupMember = function(i) return members[i] end }
local tr = { type = "aura", unit = "group", names = "clarity", filter = "help", mine = false, missing = false, minStacks = 0 }
local on, st = AL.triggers.aura.Check(tr, 100)
assert(on and st.unit == "Bob" and st.value == 1 and st.max == 3 and st.expires == 104, "group aura finds Bob")
tr.missing = true
on, st = AL.triggers.aura.Check(tr, 100)
assert(on and st.unit == "Ann" and AL.Format("%u lacks %n", st, 100) == "Ann lacks clarity", "group aura missing names who lacks it")
-- No time from the game (Bezgelor's Lightning Rod): `seconds` counts from when it was first seen, and starts over.
members[2] = U_("Bob", { { splEffect = spl, nCount = 1, fTimeRemaining = 0 } })
tr.missing, tr.seconds = false, 15
on, st = AL.triggers.aura.Check(tr, 100)
assert(on and st.expires == 115 and st.duration == 15, "a buff with no time gets `seconds` from when it appeared")
on, st = AL.triggers.aura.Check(tr, 104)
assert(st.expires == 115, "and keeps counting down")
members[2] = U_("Bob", {})
assert(not AL.triggers.aura.Check(tr, 106), "gone")
members[2] = U_("Bob", { { splEffect = spl, nCount = 1, fTimeRemaining = 0 } })
on, st = AL.triggers.aura.Check(tr, 200)
assert(st.expires == 215, "a new one starts over")

-- Fights, timers, units and NPC lines, with a fake clock and fake units.
local clock, inCombat = 1000, true
GameLib = { GetGameTime = function() return clock end,
	GetPlayerUnit = function() return { IsInCombat = function() return inCombat end } end }
local function Npc(id, name, cast, bIdle)
	return { GetId = function() return id end, GetName = function() return name end, IsValid = function() return true end,
		IsDead = function() return false end, IsInCombat = function() return inCombat and not bIdle end, IsACharacter = function() return false end, GetHealth = function() return 40 end,
		GetMaxHealth = function() return 100 end, IsCasting = function() return cast[1] ~= nil end,
		GetCastName = function() return cast[1] or "" end, GetCastElapsed = function() return 500 end,
		GetCastDuration = function() return 10000 end }
end
local storm = {}
local boss = Npc(9, "Stormtalon", storm)
AL:OnUnitCreated(boss)
AL:OnUnitCreated(Npc(10, "Trash", {}))
AL:OnUnitCreated(Npc(11, "Blade-Wind the Invoker", {}, true)) -- alive, in sight, not fighting
local function Tick() AL.tick = AL.tick + 1 end
Tick()
local wave = { triggers = {}, load = { encounter = "stormtalon" } }
local tm = { type = "timer", label = "Static Wave", first = 20, every = 30, restart = "Static Wave", before = 0 }
on, st = AL.triggers.timer.Check(tm, clock, wave)
assert(on and st.expires == 1020 and st.duration == 20 and st.name == "Static Wave", "timer: first one after the pull")
clock = 1025 Tick()
on, st = AL.triggers.timer.Check(tm, clock, wave)
assert(on and st.expires == 1050 and st.duration == 30, "timer: then every 30 s")
storm[1] = "Static Wave" AL:ScanCasts(clock)
clock = 1030 Tick()
on, st = AL.triggers.timer.Check(tm, clock, wave)
assert(on and st.expires == 1024.5 + 30, "timer: restarts from the cast's start: " .. tostring(st and st.expires))
tm.before = 5
assert(not AL.triggers.timer.Check(tm, clock, wave), "timer: shown only in the last seconds")
clock = 1050 Tick()
assert(AL.triggers.timer.Check(tm, clock, wave), "timer: in its last 5 s")
tm.before, tm.every = 0, 0
assert(not AL.triggers.timer.Check(tm, clock, wave), "timer: a one-off ends once the cast is seen")
local pulse = { type = "timer", label = "Pulse", first = 0, every = 25, restart = "Electrostatic Pulse", before = 0 }
assert(not AL.triggers.timer.Check(pulse, clock, wave), "first 0: nothing before the first cast")
storm[1] = "Electrostatic Pulse" AL:ScanCasts(clock) Tick()
on, st = AL.triggers.timer.Check(pulse, clock, wave)
assert(on and st.expires == clock - 0.5 + 25, "first 0: then every 25 s from it")
-- A spell with no cast bar counts when it lands; one with a cast bar keeps its cast's start.
local npc = { IsACharacter = function() return false end }
local function Hit(name) AL:OnCombatEvent("damage", { unitCaster = npc, splCallingSpell = { GetName = function() return name end } }) end
local bolt = { type = "timer", label = "Bolt", first = 0, every = 32, restart = "Thunderbolt", before = 0 }
Hit("Thunderbolt")
on, st = AL.triggers.timer.Check(bolt, clock, wave)
assert(on and st.expires == clock + 32, "a landed Thunderbolt starts its timer")
clock = clock + 1.5 Hit("Thunderbolt")
assert(AL.castSeen.thunderbolt == clock - 1.5, "the next pulse of the same cast does not move it")
local seenPulse = AL.castSeen["electrostatic pulse"]
clock = clock + 5 Hit("Electrostatic Pulse")
assert(AL.castSeen["electrostatic pulse"] == seenPulse, "a spell seen as a cast keeps its cast's start")
storm[1] = "Static Wave" AL:ScanCasts(clock)
inCombat = false Tick()
assert(not AL.FightStart("stormtalon", clock), "out of combat: no fight")
inCombat = true clock = 2000 Tick()
assert(AL.FightStart("stormtalon", clock) == 2000 and not AL.FightStart("aethros", clock), "a new pull starts again; other bosses are not here")
assert(not AL.FightStart("blade-wind the invoker", clock), "a boss in sight but out of combat is not this fight")
on, st = AL.triggers.stat.Check({ unit = "named", unitNames = "Stormtalon", stat = "health", op = "below", number = 50, percent = true })
assert(on and st.value == 40, "health of a unit found by name")
on, st = AL.triggers.cast.Check({ unit = "named", unitNames = "stormtalon, trash", names = "static wave" }, clock)
assert(on and st.name == "Static Wave" and st.expires == clock + 9.5, "cast by a unit found by name")
on, st = AL.triggers.unit.Check({ names = "Trash", when = "present", seconds = 5 }, clock)
assert(on and st.name == "Trash", "unit there")
AL:OnUnitDestroyed(AL.tracked[10]) Tick()
assert(not AL.triggers.unit.Check({ names = "Trash", when = "present", seconds = 5 }, clock), "unit gone")
local corpse = Npc(12, "Gust", {})
corpse.IsDead = function() return true end
AL:OnUnitCreated(corpse) Tick()
assert(not AL.triggers.unit.Check({ names = "Gust", when = "present", seconds = 5 }, clock), "a dead unit is not there")
AL:OnUnitDestroyed(corpse)
on, st = AL.triggers.unit.Check({ names = "trash", when = "leave", seconds = 5 }, clock + 1)
assert(on and st.expires == clock + 5, "unit left a moment ago")
ChatSystemLib = { ChatChannel_NPCSay = 1, ChatChannel_NPCYell = 2, ChatChannel_Datachron = 3 }
local function Ch(n) return { GetType = function() return n end } end
AL:OnChatMessage(Ch(2), { strSender = "Stormtalon", arMessageSegments = { { strText = "The storm " }, { strText = "answers me!" } } })
AL:OnChatMessage(Ch(9), { strSender = "Ann", arMessageSegments = { { strText = "storm" } } })
on, st = AL.triggers.chat.Check({ text = "STORM ANSWERS", seconds = 5 }, clock + 2)
assert(on and st.unit == "Stormtalon", "an NPC yell; a player's line is not one")
assert(not AL.triggers.chat.Check({ text = "storm", seconds = 5 }, clock + 6), "the line is old")

-- Packs: installed once; an update replaces what the player left alone and keeps what they changed or deleted.
EldanUI_Shared.UnregisterMover = function() end
local function Pack(v, wave, extra)
	local p = { id = "T", name = "Test", version = v, alerts = {
		{ key = "g", kind = "group", name = "Boss", pos = { 10, 20 } },
		{ key = "wave", parent = "g", kind = "bar", name = "Wave", triggers = { { type = "timer", label = "Wave", first = wave, every = 35 } } },
		{ key = "rod", parent = "g", kind = "icon", name = "Rod", triggers = { { type = "aura", names = "Lightning Rod" } } },
		{ key = "old", kind = "text", name = "Old", triggers = { { type = "custom", code = "return false" } } },
	} }
	for _, a in ipairs(extra or {}) do p.alerts[#p.alerts + 1] = a end
	return p
end
local pdb = EldanUI_Shared.db.profile.alerts
local n0 = #pdb.order
local res = AL:SyncPack(Pack(1, 14))
local ids = pdb.packs.T.ids
assert(res.added == 4 and #pdb.order == n0 + 4, "a pack installs its alerts")
assert(pdb.list[ids.wave].parent == ids.g and EldanUI_Shared.db.profile.movers["alert_" .. ids.g][5] == 10, "in its group, at its place")
assert(AL:SyncPack(Pack(1, 99)) == nil, "the same version again changes nothing")
pdb.list[ids.rod].display.w = 64 -- the player makes Rod bigger
AL:Delete(ids.old) -- and deletes Old
AL:Build() -- (the client fills in defaults again on a build)
res = AL:SyncPack(Pack(2, 13, { { key = "storm", parent = "g", kind = "bar", name = "Storm" } }))
assert(res.replaced == 2 and res.added == 1 and res.kept == 1 and res.removed == 0, "update counts")
assert(pdb.list[ids.wave].triggers[1].first == 13 and pdb.list[ids.wave].parent == ids.g, "an untouched alert takes the new numbers, same id and group")
assert(pdb.list[ids.rod].display.w == 64, "the player's change stays")
assert(pdb.list[ids.storm].parent == ids.g and pdb.list[ids.old] == nil, "a new alert comes in; a deleted one stays deleted")
ids = U.Copy(ids)
local p3 = Pack(3, 12)
table.remove(p3.alerts, 3) -- Rod is gone from the pack, but the player changed it
table.remove(p3.alerts, 2) -- Wave is gone and untouched
res = AL:SyncPack(p3)
assert(res.removed == 2 and pdb.list[ids.rod] and not pdb.list[ids.wave] and not pdb.list[ids.storm], "dropped alerts go unless the player changed them")
assert(pdb.packs.T.ids.rod == nil and pdb.packs.T.version == 3, "the pack forgets what it no longer has")

-- Ask first: a pack is pending until installed; "Not now" holds it back until asked again.
EldanUI_Packs = { T = Pack(4, 11), U = { id = "U", name = "Other", version = 1, alerts = { { key = "x", kind = "text", name = "X" } } } }
local pend = AL:PendingPacks()
assert(#pend == 2 and pend[1].id == "T" and pend[2].id == "U", "a newer version and a new pack wait, in order")
AL.declined["U:1"] = true
assert(#AL:PendingPacks() == 1, "Not now holds a pack back")
AL:InstallPack(AL:PendingPacks()[1])
assert(pdb.packs.T.version == 4 and #AL:PendingPacks() == 0, "installed, nothing waits")
AL.declined = {}
assert(#AL:PendingPacks() == 1, "asked again, the declined pack is back")

-- The pack folders: each loads, installs, and uses only known kinds and triggers.
for dir in io.popen("ls -d EldanUI_Pack_*"):lines() do
	EldanUI_Packs = nil
	dofile(dir .. "/Pack.lua")
	for id, p in pairs(EldanUI_Packs) do
		assert(type(p.version) == "number" and p.name and #p.alerts > 0, dir .. ": id, name, version, alerts")
		local keys = {}
		for _, a in ipairs(p.alerts) do
			assert(a.key and not keys[a.key], dir .. ": unique keys " .. tostring(a.key))
			keys[a.key] = a
			assert(AL.kindLabel[a.kind], dir .. ": kind of " .. a.key)
			assert(not a.parent or (keys[a.parent] and keys[a.parent].kind == "group"), dir .. ": " .. a.key .. "'s group comes first")
			for _, t in ipairs(a.triggers or {}) do assert(AL.triggers[t.type], dir .. ": trigger of " .. a.key) end
			assert(a.kind == "group" or (a.load and a.load.encounter ~= ""), dir .. ": " .. a.key .. " loads only in its fight")
		end
		local res = AL:SyncPack(p)
		assert(res.added == #p.alerts, dir .. " installs")
		local db2 = EldanUI_Shared.db.profile.alerts
		for _, a in ipairs(p.alerts) do
			local got = db2.list[db2.packs[id].ids[a.key]]
			assert(got and (got.parent ~= nil) == (a.parent ~= nil), dir .. ": " .. a.key .. " in its group")
		end
	end
end

-- Alert strings must not reuse another module's keys: the last module to load would win.
local mine = {}
for _, t in ipairs(AL.strings) do for k in pairs(t) do mine[k] = true end end
for file in io.popen("ls EldanUI*/*.lua | grep -v EldanUI_Alerts"):lines() do
	for k in io.open(file):read("*a"):gmatch("([%a][%w]*) = \"") do assert(not mine[k], "alert string key " .. k .. " is also in " .. file) end
end
-- The Adventure Guide's data (tools/guide/build.py): every file loads, zones and instances have their shape.
EldanUI_GuideData = nil
dofile("EldanUI_Guide/Data/Index.lua")
local GD = EldanUI_GuideData
for _, f in ipairs(GD.index.files) do dofile("EldanUI_Guide/Data/" .. f) end
local STATUS = { implemented = true, partial = true, missing = true, guess = true }
local function okStatus(s)
	if type(s) == "table" then for _, v in pairs(s) do if not STATUS[v] then return false end end return true end
	return s == nil or STATUS[s]
end
local nZones, nEntries = 0, 0
for cont, ids in pairs(GD.index.continents) do
	for _, id in ipairs(ids) do
		local z = GD.zones[id]
		assert(z and z.id == id and z.continent == cont, "zone " .. id .. " is loaded under its continent")
		nZones = nZones + 1
		for cat, list in pairs(z) do
			if type(list) == "table" and list[1] then
				for _, e in ipairs(list) do
					nEntries = nEntries + 1
					assert(e.id or e.slug, cat .. " entry has an id")
					assert(e.at == nil or (type(e.at[1]) == "number" and type(e.at[2]) == "number"), cat .. " pin is x, z")
					assert(okStatus(e.status), cat .. " status is one of the four")
				end
			end
		end
	end
end
assert(nZones > 0 and nEntries > 0, "the guide has zones and entries")
local st = GD.instances["stormtalons-lair"]
assert(st and st.bosses[1].name and st.bosses[1].ids.normal and #st.bosses[1].abilities > 0, "an instance lists its bosses with ids and abilities")
for _, inst in pairs(GD.instances) do for _, b in ipairs(inst.bosses) do assert(okStatus(b.status), inst.slug .. " boss status") end end
dofile("EldanUI_Guide/Guide.lua")
local sub, top
for k, v in pairs(GD.top) do if k ~= v then sub, top = k, v break end end
local c1, c2 = EldanUI_Guide.Counts(sub), EldanUI_Guide.Counts(top)
assert(c1 and c2 and eq(c1, c2), "a sub-zone shows its top zone's guide")
assert(EldanUI_Guide.Counts(-1) == nil, "a zone the guide lacks has nothing")
-- The guide's pure parts, on a small made-up guide (names here are made up, not the game's).
local GU = EldanUI_Guide
local FD = {
	top = { [100] = 10, [10] = 10, [20] = 20 },
	zones = {
		[10] = { id = 10, world = 1, text = 900,
			mobs = { { id = 501, at = { 100, 100 }, text = 901, status = { spawned = "implemented" } },
				{ id = 502, at = { 300, 300 }, status = { spawned = "missing" } },
				{ id = 503, at = { 900, 900 } },
				{ id = 504, retail = { name = "Retail Name" }, name = "Data Name", text = 902, at = { 1, 1 } } },
			challenges = { { id = 7, at = { 5, 5 }, status = "implemented" }, { id = 8, status = "missing", text = 903 } },
			lore = { { id = 70, type = 0 } },
			vendors = { { id = 601, name = "Trader Tib", at = { 50, 50 }, status = {} } },
		},
		[20] = { id = 20, world = 2, mobs = { { id = 701, name = "Faraway Beast", at = { 0, 0 } } } },
	},
	instances = { cave = { name = "The Cave", slug = "cave", world = 5, bosses = {
		{ name = "Cave Lord", ids = { normal = 801 }, abilities = {}, status = {} },
		{ name = "Trader Tib", ids = { normal = 802 }, abilities = {}, status = {} } } } },
}
local seen = {}
local rt = {
	text = function(id) return ({ [900] = "Mossy Vale", [901] = "Gnasher", [902] = "Text Name", [903] = "Text Challenge" })[id] end,
	lookup = function(list, id, top)
		if list == "challenges" and id == 7 then return "Listed Challenge" end
		if list == "lore" and id == 70 and top == 10 then return "Datacube: Old Roots" end
	end,
	seen = function(top) return seen[top] end,
}
local zt = FD.zones[10]
-- Name order: retail facts, the shipped name, the client's text id, the runtime lists, a unit seen there, the kind.
assert(GU.Name(zt.mobs[4], "mobs", 10, rt) == "Retail Name", "retail facts name first")
zt.mobs[4].retail = nil
assert(GU.Name(zt.mobs[4], "mobs", 10, rt) == "Data Name", "then the shipped name")
zt.mobs[4].name = nil
assert(select(2, GU.Name(zt.mobs[4], "mobs", 10, rt)) == "game" and GU.Name(zt.mobs[4], "mobs", 10, rt) == "Text Name", "then the text id")
assert(GU.Name(zt.challenges[1], "challenges", 10, rt) == "Listed Challenge", "then the challenge list")
assert(GU.Name(zt.challenges[2], "challenges", 10, rt) == "Text Challenge", "a challenge's text id")
assert(GU.Name(zt.lore[1], "lore", 10, rt) == "Datacube: Old Roots", "the zone's datacubes")
local n, src = GU.Name(zt.mobs[2], "mobs", 10, rt)
assert(n == "Creature 502" and src == "none", "unnamed: kind and id")
-- Units seen, per character: saved in the Character-level table, and they name a mob at their pin.
local char = {}
local store = GU.Store(char)
assert(GU.RecordSeen(store, 10, "Bristleback", 310.2, 295.7) == true, "a new unit is recorded")
assert(GU.RecordSeen(store, 10, "Bristleback", 311, 296) == false, "seen twice is not new")
assert(not GU.RecordSeen(store, 10, "", 0, 0) and not GU.RecordSeen(store, nil, "X", 0, 0), "no name or zone: nothing")
seen = store.seen
n, src = GU.Name(zt.mobs[2], "mobs", 10, rt)
assert(n == "Bristleback" and src == "seen", "a unit seen near the pin names it")
assert(GU.Name(zt.mobs[3], "mobs", 10, rt) == "Creature 503", "a unit seen far away does not")
assert(GU.Name(zt.challenges[1], "challenges", 10, { text = rt.text, lookup = function() end, seen = rt.seen }) == "Challenge 7",
	"units seen name only units")
local ApolloWas = Apollo
Apollo = setmetatable({ GetString = function() return "Dominion Swordsman{p:Dominion Swordsmen}" end }, { __index = ApolloWas })
assert(GU.rt.text(1) == "Dominion Swordsman", "the game's text markup (a plural form) is stripped")
Apollo = ApolloWas
local nwOn6 = false
for _, top in ipairs(GD.index.continents[6] or {}) do nwOn6 = nwOn6 or top == 35 end
assert(nwOn6, "Northern Wilds (zone 35) is on Alizar (6), not on its adventure copy's continent")
-- Toggles and hidden entries, saved per character (they live in the Character save table).
assert(GU.IsOn(store, "mobs") and GU.Shown(store, "mobs", zt.mobs[1]), "everything is on at first")
GU.SetOn(store, "mobs", false)
GU.SetHidden(store, GU.Key("vendors", zt.vendors[1]), true)
assert(not GU.Shown(store, "mobs", zt.mobs[1]) and not GU.Shown(store, "vendors", zt.vendors[1]) and GU.Shown(store, "challenges", zt.challenges[1]),
	"a category off and an entry hidden")
assert(GU.CAT_OF.taxis.key == "travel" and GU.CAT_OF.teleporters.key == "travel" and GU.CAT_OF.services.key == "pois", "toggle groups")
local back = GU.Store(U.Deserialize(U.Serialize(char)))
assert(not GU.IsOn(back, "mobs") and GU.IsHidden(back, "vendors:601") and back.seen[10].Bristleback[1] == 311, "toggles survive a save")
GU.SetOn(back, "mobs", true)
GU.SetHidden(back, "vendors:601", false)
assert(GU.IsOn(back, "mobs") and not GU.IsHidden(back, "vendors:601") and next(back.off) == nil and next(back.hidden) == nil, "turned back on")
for _, c in ipairs(GU.CATS) do for _, l in ipairs(c.lists) do
	for _, z in pairs(GD.zones) do assert(z[l] == nil or type(z[l]) == "table", "toggle list " .. l) end
end end
for _, z in pairs(GD.zones) do for k, v in pairs(z) do
	if type(v) == "table" and v[1] and k ~= "rating" then assert(GU.CAT_OF[k], "every list has a toggle: " .. k) end
end end
-- Search: zones, entries and bosses, any case; nothing for under two letters.
local function kinds(hits) local t = {} for _, h in ipairs(hits) do t[#t + 1] = h.kind .. ":" .. h.name end table.sort(t) return table.concat(t, ",") end
assert(kinds(GU.Search(FD, "mossy", rt)) == "zone:Mossy Vale", "search finds a zone by its client name")
assert(kinds(GU.Search(FD, "  GNASH", rt)) == "entry:Gnasher", "search ignores case and spaces")
assert(kinds(GU.Search(FD, "tib", rt)) == "boss:Trader Tib,entry:Trader Tib", "search finds entries and bosses")
assert(kinds(GU.Search(FD, "cave", rt)) == "boss:Cave Lord,instance:The Cave", "search finds instances")
assert(#GU.Search(FD, "a", rt) == 0 and #GU.Search(FD, "zzzz", rt) == 0, "short or unknown: nothing")
-- Path missions: your own path is on at first, the other three off; the other faction's never listed; "hide done".
local prt = { path = function() return 2 end, faction = function() return 1 end, done = function(id) return id == 31 end }
local ps = GU.Store({})
assert(GU.IsOn(ps, "scientist", prt) and not GU.IsOn(ps, "soldier", prt) and GU.IsOn(ps, "mobs", prt), "own path on, others off")
GU.SetOn(ps, "soldier", true, prt) GU.SetOn(ps, "scientist", false, prt)
assert(GU.IsOn(ps, "soldier", prt) and not GU.IsOn(ps, "scientist", prt) and ps.off.soldier == false, "turned on and off")
GU.SetOn(ps, "soldier", false, prt) GU.SetOn(ps, "scientist", true, prt)
assert(next(ps.off) == nil, "back to the default: nothing saved")
local mine, theirs, both, done = { id = 30, faction = 1 }, { id = 32, faction = 2 }, { id = 33 }, { id = 31, faction = 1 }
assert(GU.Listed(ps, "scientist", mine, prt) and GU.Listed(ps, "scientist", both, prt) and not GU.Listed(ps, "scientist", theirs, prt),
	"the other faction's missions are left out")
assert(GU.Listed(ps, "scientist", done, prt) and GU.Shown(ps, "scientist", done, prt), "a done mission shows by default")
ps.hideDone = true
assert(not GU.Shown(ps, "scientist", done, prt) and GU.Shown(ps, "scientist", mine, prt) and GU.Listed(ps, "mobs", { id = 31 }, prt),
	"hide done: done missions only")
assert(not GU.Shown(ps, "soldier", mine, prt), "a path that is off shows nothing")
assert(GU.CAT_OF.explorer.path == 3 and GU.KIND.settler == "Settler mission", "path categories")
-- The spoiler option: off, everything; on, only what this character has discovered.
local sp = GU.Store({})
local srt = { text = rt.text, lookup = rt.lookup, seen = function(top) return sp.seen[top] end, path = prt.path, faction = prt.faction,
	done = prt.done, known = function(id) return id == 30 end, store = function() return sp end }
assert(GU.Discovered(sp, "mobs", zt.mobs[1], 10, srt) and GU.Listed(sp, "vendors", zt.vendors[1], srt, 10), "off: everything")
sp.spoilers = true
assert(not GU.ZoneKnown(sp, 10) and not GU.Listed(sp, "vendors", zt.vendors[1], srt, 10), "on: a zone never entered shows nothing")
assert(#GU.Search(FD, "mossy", srt) == 0 and #GU.Search(FD, "tib", srt) == 0, "on: search finds nothing undiscovered")
sp.zones[10] = true
assert(GU.Discovered(sp, "vendors", zt.vendors[1], 10, srt), "entered: its services and travel")
assert(not GU.Discovered(sp, "mobs", zt.mobs[1], 10, srt), "entered: a mob not yet seen stays hidden")
GU.RecordSeen(sp, 10, "Gnasher", 100, 100)
assert(GU.Discovered(sp, "mobs", zt.mobs[1], 10, srt), "a mob seen (by its name) shows")
GU.RecordSeen(sp, 10, "Bristleback", 300, 300)
assert(GU.Discovered(sp, "mobs", zt.mobs[2], 10, srt) and not GU.Discovered(sp, "mobs", zt.mobs[3], 10, srt), "an unnamed mob: a unit seen at its pin")
assert(GU.Discovered(sp, "challenges", zt.challenges[1], 10, srt) and not GU.Discovered(sp, "challenges", zt.challenges[2], 10, srt),
	"a challenge once the client lists it")
assert(GU.Discovered(sp, "lore", zt.lore[1], 10, srt) and not GU.Discovered(sp, "lore", zt.lore[1], 20, srt), "lore once collected")
assert(GU.Listed(sp, "scientist", mine, srt, 10) and not GU.Listed(sp, "scientist", both, srt, 10), "a path mission once the client has it")
assert(GU.ZoneKnown(sp, 20) == false and GU.ZoneKnown(GU.Store({ guide = { spoilers = true, seen = { [20] = {} } } }), 20),
	"a unit seen in a zone (an older record) counts as entered")
assert(kinds(GU.Search(FD, "tib", srt)) == "entry:Trader Tib", "on: the boss of a dungeon never entered is not found")
sp.worlds[5] = true
assert(kinds(GU.Search(FD, "tib", srt)) == "boss:Trader Tib,entry:Trader Tib" and kinds(GU.Search(FD, "mossy", srt)) == "zone:Mossy Vale",
	"a dungeon once entered: its bosses")
local spBack = GU.Store(U.Deserialize(U.Serialize({ guide = sp })))
assert(spBack.spoilers and spBack.zones[10] and spBack.worlds[5], "the record survives a save")
assert(#GU.Search(FD, "e", rt, 3) == 0 and #GU.Search(FD, "er", rt, 1) == 1, "at most nMax")
local tibHits = GU.Search(FD, "tib", rt, 1)
assert(#tibHits == 1 and tibHits[1].kind == "boss", "places and bosses come before entries, even at the cap")
-- The target button: by name in this zone, then a boss of this world's instance, then anywhere.
local r = GU.FindUnit(FD, 100, 1, "gnasher", rt)
assert(r and r.kind == "entry" and r.zone == 10 and r.entry.id == 501, "a sub-zone's unit by name")
r = GU.FindUnit(FD, 10, 1, "Trader Tib", rt)
assert(r and r.kind == "entry" and r.list == "vendors", "this zone before an instance")
r = GU.FindUnit(FD, 999, 5, "Trader Tib", rt)
assert(r and r.kind == "boss" and r.slug == "cave" and r.index == 2, "in an instance: its boss")
r = GU.FindUnit(FD, 10, 1, "Faraway Beast", rt)
assert(r and r.zone == 20, "else any zone")
assert(GU.FindUnit(FD, 10, 1, "Nobody", rt) == nil and GU.FindUnit(FD, 10, 1, nil, rt) == nil, "no match: nil")
-- The real data: every zone and boss finds itself by name.
local nFound = 0
for t, z in pairs(GD.zones) do for _, e in ipairs(z.worldBosses or {}) do
	local hit = GU.FindUnit(GD, t, z.world, e.name, { text = function() end, lookup = function() end, seen = function() end })
	assert(hit and hit.entry and hit.entry.name == e.name, "world boss found by name: " .. e.name)
	nFound = nFound + 1
end end
assert(nFound > 0, "world bosses found")

dofile("tests/meter.lua")
dofile("tests/guide_window.lua")
dofile("tests/meter_window.lua")
dofile("tests/communicator.lua")
dofile("tests/levelup.lua")
dofile("tests/levelling.lua")
dofile("tests/social.lua")
dofile("tests/skin.lua")
dofile("tests/strings.lua")
dofile("tests/mover_defaults.lua")
print("all tests passed")
