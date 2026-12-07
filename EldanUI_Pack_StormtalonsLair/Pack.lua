-- Eldan UI encounter pack: Stormtalon's Lair (MIT, our own work). EldanUI_Alerts copies these alerts in the first time
-- it sees the pack, and on a higher version replaces the ones you have not changed (see SyncPack in Alerts.lua).
--
-- Where the numbers come from: the boss scripts of the Bezgelor server (facts only) and the hits in old
-- wildstarlogs.com reports (boss numbers only). Neither has a packet capture behind it. Every timer restarts on the
-- cast it names, so it follows the server where the two differ:
-- - Blade-Wind: Lightning Strike ~8 s and Thunder Cross ~20 s are Bezgelor's guesses; the logs (Strike and Cross
--   2.5 s apart, mostly dodged) can neither confirm nor refute them. Electrostatic Pulse every ~25 s in phase 3 is
--   from the logs (165, 191, 217, 241 s); Bezgelor's phase-3 kit names the Pulse without a period. Shock every 4 s
--   in phase 2 is in both (Static Field). The logs' Arcane Bolt bursts (~11 s) are auto-attacks: no cast to follow,
--   so no timer.
-- - Aethros: Air Shift at 75% and 25% on Bezgelor's main branch, 75% and 35% with its PR #839. Thunderbolt ~10 s
--   after the Gusts, then every 30-35 s, is from the logs; Bezgelor casts it without a set period.
-- - Stormtalon: Thunder Call first at 13-15 s and every 33-39 s in the logs, Static Wave ~2.6 s after it. The client
--   shows no Thunder Call cast (an instant spell in the client's own data, so retail showed none either), so the bar is for Static Wave: 16 s, then 35 s, restarted by the Wave. Bezgelor's
--   main branch casts it twice by health above 50%; its PR #838 moves it to the logs' timer (14 s, then ~35 s).
--   Lightning Storm comes at 5 Static Charge stacks on both (the logs: about every 35-40 s). Lightning Rod: 4-7 s
--   after each Thunder Call from the second on in the logs, 5 s after each call in the Eye with PR #838.

local BW, AE, ST = "Blade-Wind the Invoker", "Aethros", "Stormtalon"
local function Fight(boss) return { combat = "any", group = "any", class = "any", zone = "", pvp = "any", encounter = boss } end
local RED, BLUE, GOLD, CYAN = "ffe04040", "ff3f8ff5", "fff2d24a", "ff31fcf6"
local BIG = "CRB_Header14_O"

-- A "next X in N s" bar in a boss's group.
local function Timer(key, boss, group, label, first, every, restart, color)
	return { key = key, parent = group, kind = "bar", name = label,
		triggers = { { type = "timer", label = label, first = first, every = every, restart = restart or label, before = 0 } },
		display = { text1 = "%n", text2 = "%t", showIcon = false, color = color or BLUE },
		load = Fight(boss), actions = { showSound = "", showChat = "", hideSound = "", countdown = "PlayUISocialWhisper" } }
end

-- A big warning in the middle of the screen.
local function Warn(key, boss, name, trigger, text, color, y)
	return { key = key, kind = "text", name = name, triggers = { trigger }, pos = { -300, y },
		display = { text1 = text, font = BIG, color = color, w = 600, h = 40 }, load = Fight(boss) }
end

EldanUI_Packs = EldanUI_Packs or {}
EldanUI_Packs.StormtalonsLair = { id = "StormtalonsLair", name = "Stormtalon's Lair", version = 2, alerts = {
	-- Blade-Wind the Invoker
	{ key = "bw", kind = "group", name = "Blade-Wind timers", pos = { -700, -320 }, display = { grow = "down", spacing = 4 } },
	Timer("bw.strike", BW, "bw", "Lightning Strike", 8, 8, nil, GOLD),
	Timer("bw.cross", BW, "bw", "Thunder Cross", 20, 20),
	Timer("bw.pulse", BW, "bw", "Electrostatic Pulse", 0, 25, nil, RED),
	-- The client does not see Blade-Wind's own Sonic Barrier or Static Field, so phase 2 is: under 60% while a
	-- Channeler still has its barrier (they all lose it for good once dead).
	{ key = "bw.phase2", kind = "text", name = "Blade-Wind phase 2", need = "all", pos = { -300, -420 },
		triggers = { { type = "aura", unit = "named", unitNames = "Thundercall Channeler", names = "Sonic Barrier", filter = "any", mine = false, missing = false, minStacks = 0 },
			{ type = "stat", unit = "named", unitNames = BW, stat = "health", op = "below", number = 60, percent = true } },
		display = { text1 = "Phase 2: lead Lightning Strikes onto the Channelers (Shock every 4 s)", font = BIG, color = GOLD, w = 600, h = 40 }, load = Fight(BW) },
	Warn("bw.wisps", BW, "Static Wisps", { type = "unit", names = "Static Wisp", when = "appear", seconds = 4 }, "Static Wisps: mind the rings", CYAN, -380),

	-- Aethros
	{ key = "ae", kind = "group", name = "Aethros timers", pos = { -700, -320 }, display = { grow = "down", spacing = 4 } },
	Timer("ae.bolt", AE, "ae", "Thunderbolt", 0, 32, nil, GOLD),
	Warn("ae.gusts", AE, "Aethros Air Shift", { type = "unit", names = "Gust of Aethros", when = "present" }, "Air Shift: kill the Gusts", CYAN, -420),
	Warn("ae.tempest", AE, "Interrupt Tempest", { type = "cast", unit = "named", unitNames = AE, names = "Tempest" }, "INTERRUPT Tempest  %t", RED, -380),

	-- Stormtalon
	{ key = "st", kind = "group", name = "Stormtalon timers", pos = { -700, -320 }, display = { grow = "down", spacing = 4 } },
	Timer("st.wave", ST, "st", "Static Wave", 16, 35),
	{ key = "st.charge", parent = "st", kind = "bar", name = "Static Charge (Lightning Storm at 5)",
		triggers = { { type = "aura", unit = "named", unitNames = ST, names = "Static Charge", filter = "any", mine = false, missing = false, minStacks = 0 } },
		display = { text1 = "Static Charge: Lightning Storm at 5", text2 = "%s", showIcon = false, color = "ff8a5cf5" },
		conditions = { { var = "stacks", op = "above", num = 3, color = RED, pulse = true, hide = false } }, load = Fight(ST) },
	Warn("st.wave.cast", ST, "Interrupt Static Wave", { type = "cast", unit = "named", unitNames = ST, names = "Static Wave" }, "INTERRUPT Static Wave  %t", RED, -420),
	Warn("st.rod", ST, "Lightning Rod", { type = "aura", unit = "group", names = "Lightning Rod", filter = "harm", mine = false, missing = false, minStacks = 0, seconds = 15 },
		"Lightning Rod on %u: stack on them  %t", GOLD, -380),
} }
