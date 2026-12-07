-- The meter window against the guide test's stub client (run after tests/guide_window.lua): it builds, draws every
-- mode, a breakdown, a death's hits and overall, and posts the report.
local E = EldanUI_Shared
local W
Apollo.RegisterAddon = function(a) W = a end
local now = 0
GameLib.GetGameTime = function() return now end
GameLib.GetServerTime = function() return { nHour = 1, nMinute = 0, nSecond = 0 } end
GameLib.CodeEnumInputMouse.Right = 1
GameLib.CodeEnumClass = { Warrior = 1 }
GameLib.GetPlayerUnit = function() return nil end
GroupLib = { InGroup = function() return false end, GetMemberCount = function() return 0 end }
Tooltip = { GetSpellTooltipForm = function() end }
E.db.profile.panels = { barHeight = 8 }
E.db.profile.movers = {}
E.movers = E.movers or {}
for _, f in ipairs({ "RegisterDefaults", "RegisterOptions", "RegisterMover", "UnregisterMover", "SendComm" }) do E[f] = E[f] or function() end end
E.RegisterDefaults = function(_, k, d) E.db.profile[k] = d end
E.On = E.On or function() end
dofile("EldanUI/Tags.lua")
dofile("EldanUI_Meter/Meter.lua")
dofile("EldanUI_Meter/Window.lua")
W:OnLoad()
local M = EldanUI_Meter
M.Reset()
local function U(n, me) return { GetName = function() return n end, GetClassId = function() return 1 end, GetType = function() return "Player" end,
	IsThePlayer = function() return me end, IsInYourGroup = function() return true end } end
local mob = { GetName = function() return "Yeti" end, GetType = function() return "NonPlayer" end, IsThePlayer = function() return false end, IsInYourGroup = function() return false end }
local spl = { GetId = function() return 2 end, GetName = function() return "Bolt" end }
now = 10
M.OnDamage({ unitCaster = U("Me", true), unitTarget = mob, nDamageAmount = 100, splCallingSpell = spl }, now)
M.OnDamage({ unitCaster = mob, unitTarget = U("Me", true), nDamageAmount = 100, bTargetKilled = true, splCallingSpell = spl }, now)
local printed = {}
E.Print = function(_, s) printed[#printed + 1] = s end
for _, mode in ipairs(M.MODES) do W.mode = mode W.who = nil W:Draw() W:Open(1) W:Draw() W:Close() end
W:OnTimer()
W:Step(1) W:Draw() W:Step(1)
W.mode = "d"
W:Post()
assert(#printed == 2 and printed[1]:find("Yeti") and printed[2] == "1. Me 100 (100/s)", "posts to you outside a group: " .. tostring(printed[2]))
-- More players than rows: the wheel scrolls, and stops at either end.
M.Reset()
now = 20
for i = 1, W.nRows + 3 do
	M.OnDamage({ unitCaster = U("P" .. i, i == 1), unitTarget = mob, nDamageAmount = 1000 - i, splCallingSpell = spl }, now)
end
W.fight, W.mode, W.who = 1, "d", nil
W:Draw()
local function First() return W.rows[1] and W.rows[1].left end
assert(First() == "1. P1", "top row before scrolling: " .. tostring(First()))
W:Scroll(1)
assert(First() == "2. P2", "one down: " .. tostring(First()))
W:Scroll(10)
assert(First() == "4. P4", "stops at the last row: " .. tostring(First()))
W:Scroll(-10)
assert(First() == "1. P1", "stops at the top")
W:Scroll(2) W:Back(1)
assert(W.top == 0, "a new mode starts at the top")
M.Reset()
print("meter window tests passed")
