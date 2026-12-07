-- The damage meter's log reading, fight splitting, deaths, sharing and report, without a client.
local saved = { GameLib = GameLib, EldanUI_Packs = EldanUI_Packs }
GameLib = { GetServerTime = function() return { nHour = 23, nMinute = 59, nSecond = 50 } end }
EldanUI_Packs = { P = { alerts = { { load = { encounter = "Big Boss; Other Boss" } } } } }
dofile("EldanUI_Meter/Meter.lua")
local M = EldanUI_Meter
local E = { db = { char = {} } }
M.Init(E)
M.bosses = nil

local function Unit(name, opts)
	opts = opts or {}
	return {
		GetName = function() return name end, GetClassId = function() return opts.class or 1 end,
		GetType = function() return opts.pet and "Pet" or (opts.npc and "NonPlayer" or "Player") end,
		IsThePlayer = function() return opts.me or false end, IsInYourGroup = function() return opts.group or false end,
	}
end
local function Spell(id, name) return { GetId = function() return id end, GetName = function() return name end } end
local me, pal = Unit("Me", { me = true, class = 2 }), Unit("Pal", { group = true, class = 3 })
local pet = Unit("Bot", { pet = true, group = true })
local mob, boss, stranger = Unit("Yeti", { npc = true }), Unit("Big Boss", { npc = true }), Unit("Stranger")
local bolt, mend, kick, claw = Spell(10, "Bolt"), Spell(20, "Mend"), Spell(30, "Kick"), Spell(40, "Claw")

-- Trash: damage by me, my pet and a group member; a stranger's damage is not ours; heals inside the fight only.
M.OnHeal({ unitCaster = me, unitTarget = me, nHealAmount = 50, splCallingSpell = mend }, 0)
assert(#M.Fights() == 0, "a heal does not start a fight")
M.OnDamage({ unitCaster = me, unitTarget = mob, nDamageAmount = 100, nShield = 20, splCallingSpell = bolt }, 1)
M.OnDamage({ unitCaster = pet, unitCasterOwner = me, unitTarget = mob, nDamageAmount = 30, splCallingSpell = claw }, 2)
M.OnDamage({ unitCaster = pal, unitTarget = mob, nDamageAmount = 60, splCallingSpell = bolt }, 2)
M.OnDamage({ unitCaster = me, unitTarget = mob, nDamageAmount = 100 }, 2) -- the same hit again without its spell (Bezgelor)
M.OnDamage({ unitCaster = me, unitTarget = mob, nDamageAmount = 100, splCallingSpell = Spell(0, nil) }, 2) -- or with a nameless id 0
M.OnDamage({ unitCaster = stranger, unitTarget = mob, nDamageAmount = 999, splCallingSpell = bolt }, 2)
M.OnHeal({ unitCaster = pal, unitTarget = me, nHealAmount = 40, splCallingSpell = mend }, 3)
M.OnHeal({ unitCaster = pal, unitTarget = mob, nHealAmount = 40, splCallingSpell = mend }, 3)
M.OnInterrupt({ unitCaster = pal, unitTarget = mob, splInterruptingSpell = kick }, 3)
local trash = M.Live()
assert(trash and trash.players.Me.d == 150 and trash.players.Pal.d == 60 and not trash.players.Stranger, "damage by source, pets to owner, shields count")
assert(trash.players.Pal.h == 40 and trash.players.Pal.i == 1 and M.Name(trash) == "Yeti", "heals on the group, interrupts, fight name")
local rows = M.Rows(trash, "d", 4)
assert(rows[1].name == "Me" and rows[1].value == 150 and rows[1].perSec == 50 and rows[2].name == "Pal", "rows biggest first, per second")
M.OnDamage({ unitCaster = me, unitTarget = mob, nDamageAmount = 10, splCallingSpell = Spell(11, "Bolt") }, 3) -- Bolt under another id
local ab = M.Abilities(trash, "Me", "d")
assert(#ab == 2, "one row per ability name")
assert(ab[1].name == "Bolt" and ab[1].value == 130 and ab[2].name == "Claw" and math.abs(ab[1].share - 130 / 160) < 1e-9, "breakdown by ability")

-- A boss pull splits the fight; the trash keeps its numbers.
M.OnDamage({ unitCaster = me, unitTarget = boss, nDamageAmount = 500, splCallingSpell = bolt }, 5)
local f = M.Live()
assert(f ~= trash and not trash.live and trash.dur == 2 and f.boss == "Big Boss" and f.players.Me.d == 500, "boss pull starts its own fight")
-- A hit on the group, then a killing blow: one death with its last hits (a second report of it is ignored).
for i = 1, 7 do M.OnDamage({ unitCaster = boss, unitTarget = pal, nDamageAmount = i, splCallingSpell = claw }, 5 + i) end
M.OnDamage({ unitCaster = boss, unitTarget = pal, nDamageAmount = 80, bTargetKilled = true, splCallingSpell = claw }, 13)
M.Death(pal, 13.5)
assert(#f.deaths == 1 and f.players.Pal.x == 1 and #f.deaths[1].hits == M.HITS and f.deaths[1].hits[M.HITS].n == 80 and f.deaths[1].hits[M.HITS].ago == 0 and f.deaths[1].hits[1].ago == 4, "death with its last hits")
-- The fight ends once nobody is in combat for END_AFTER seconds.
M.Tick(14, function() return false end)
assert(M.Live() == f, "not ended too soon")
M.Tick(17, function() return true end)
assert(M.Live() == f, "not ended while someone fights")
local busy = true
boss.IsValid = function() return true end
boss.IsDead = function() return false end
boss.IsInCombat = function() return busy end
M.Tick(30, function() return false end)
assert(M.Live() == f, "a boss fight goes on while the boss fights")
busy = false
local ended
M.OnEnd = function(x) ended = x end
M.Tick(31, function() return false end)
assert(not M.Live() and ended == f and f.dur == 8, "ended after the quiet")

-- Sharing: our own message, a member's totals replace the log's, strangers and bad messages are ignored.
assert(M.Message(f, "Me") == "m:86390:500:0:0:0", "share message")
local function member(n) return n == "Pal" or n == "Far" end
assert(M.OnShare("m:5:900:10:2:0", "Pal", member, "Me"), "a member's totals near midnight match (clock wraps)")
assert(not M.OnShare("m:20:900:10:2:0", "Stranger", member, "Me"), "non-group sender ignored")
assert(not M.OnShare("m:86390:1:1:1:1", "Me", member, "Me"), "our own echo ignored")
assert(not M.OnShare("m:x:1", "Pal", member, "Me") and not M.OnShare("m:40000:1:1:1:1", "Pal", member, "Me"), "bad or unmatched message ignored")
assert(M.OnShare("m:86391:300:0:0:1", "Far", member, "Me"), "a member our log never saw")
rows = M.Rows(f, "d")
assert(rows[1].name == "Pal" and rows[1].value == 900 and rows[2].name == "Me" and rows[3].name == "Far" and rows[3].value == 300, "shared totals merged")
local over = M.Rows("overall", "d")
assert(over[1].name == "Pal" and over[1].value == 960 and over[2].name == "Me" and over[2].value == 660, "overall sums the fights")

-- The report: the top five with per-second numbers.
local lines = M.Report(f, "d", "Damage", tostring)
assert(lines[1] == "Eldan UI Damage: Big Boss (0:08)" and lines[2] == "1. Pal 900 (112.5/s)" and #lines == 4, "report lines")

local hit = M.Start(50)
M.OnDamage({ unitCaster = mob, unitTarget = me, nDamageAmount = 5, splCallingSpell = claw }, 51)
assert(M.Name(hit) == "Yeti", "a fight we only took hits in is named after the attacker")
M.End(hit)
M.OnDamage({ unitCaster = boss, unitTarget = me, nDamageAmount = 5, splCallingSpell = claw }, 60)
local pulled = M.Live()
M.OnDamage({ unitCaster = me, unitTarget = boss, nDamageAmount = 5, splCallingSpell = bolt }, 61)
assert(pulled.boss == "Big Boss" and M.Live() == pulled, "a boss that hits first starts the boss fight, no split after")
M.End(pulled)
-- Twenty fights kept; a fight still running at a reload ends.
for i = 1, 25 do M.End(M.Start(100 + i)) end
assert(#M.Fights() == M.KEEP, "keeps the last 20")
local live = M.Start(200)
live.last = 230
M.Restore()
assert(not live.live and live.dur == 30, "restore ends a running fight")
M.Reset()
assert(#M.Fights() == 0, "reset")

GameLib, EldanUI_Packs = saved.GameLib, saved.EldanUI_Packs
print("meter tests passed")
