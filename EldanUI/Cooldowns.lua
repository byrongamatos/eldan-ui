-- Eldan UI: other players' cooldowns, for the group interrupt tracker and the enemy cooldowns on the arena frames.
--
-- Guessed: a spell we see a group member or an enemy player use in the combat log is cooling for its base
-- cooldown (Spell:GetCooldownTime, so AMPs and other reductions are not counted). A spell that lands a crowd
-- control that interrupts (or takes interrupt armor) counts as an interrupt. Exact: Eldan UI users send their own
-- interrupts on the group addon channel (ICCommLib, a Group channel), which replaces the guess.
--
--   E.cooldowns[name][spellId] = { spl, ends (game time), interrupt, exact }
--   E:On("CooldownsChanged", fn(name))  a spell was added or restarted

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local Addon = E.addon

local CHANNEL, MIN_CD, MAX_CD = "EldanUI", 5, 600
E.cooldowns = {}
-- The crowd control that interrupts a cast and uses up interrupt armor (the ones that take control or stop casting).
local INTERRUPTS = {}
for _, name in ipairs({ "Stun", "Sleep", "Silence", "Polymorph", "Fear", "Hold", "Knockdown", "Disorient", "Disable",
	"Blind", "Knockback", "Pushback", "Pull", "PositionSwitch", "Interrupt", "Subdue" }) do
	local e = Unit.CodeEnumCCState[name]
	if e then INTERRUPTS[e] = true end
end

local function Note(strName, spl, nSeconds, bInterrupt, bExact)
	if not strName or nSeconds < 1 then return end
	local t = E.cooldowns[strName] or {}
	E.cooldowns[strName] = t
	local id, now = spl:GetId(), GameLib.GetGameTime()
	local old = t[id]
	bInterrupt = bInterrupt or (old and old.interrupt) or false
	-- ponytail: one cast logs a line per target and per tick, so a guess never restarts a running cooldown; a
	-- damage-over-time tick after the cooldown ends restarts it wrongly.
	if old and old.ends > now and not bExact then
		old.interrupt = bInterrupt
		return
	end
	t[id] = { spl = spl, ends = now + nSeconds, interrupt = bInterrupt, exact = bExact }
	E:Fire("CooldownsChanged", strName)
end

-- The cooldowns a player has running, soonest ready first; interrupts only if bInterrupts.
function E:CooldownsOf(strName, bInterrupts, bReadyToo)
	local list, now = {}, GameLib.GetGameTime()
	for _, c in pairs(self.cooldowns[strName or ""] or {}) do
		if (bReadyToo or c.ends > now) and (c.interrupt or not bInterrupts) then list[#list + 1] = c end
	end
	table.sort(list, function(a, b) return a.ends < b.ends end)
	return list
end

-- CombatLogCCState, CombatLogDamage, CombatLogHeal, ...: one table with unitCaster and the spell.
function Addon:OnCooldownLog(t)
	local unit = t and t.unitCaster
	local spl = t and (t.splInterruptingSpell or t.splCallingSpell)
	local me = GameLib.GetPlayerUnit()
	if not (unit and spl and me) or unit:GetType() ~= "Player" then return end
	if t.bRemoved then return end
	local bInterrupt = (t.nInterruptArmorHit or 0) > 0 or t.splInterruptingSpell ~= nil or INTERRUPTS[t.eState or -1] ~= nil
	local nBase = spl:GetCooldownTime() or 0
	if nBase < MIN_CD then return end
	if unit:IsThePlayer() then
		if not bInterrupt then return end
		local n = spl:GetCooldownRemaining() or 0
		if n <= 0 then n = nBase end
		Note(unit:GetName(), spl, n, true, true)
		E:SendComm(string.format("cd:%d:%.1f", spl:GetId(), n))
	elseif unit:IsInYourGroup() or unit:GetDispositionTo(me) == Unit.CodeEnumDisposition.Hostile then
		Note(unit:GetName(), spl, nBase, bInterrupt, false)
	end
end

function E:JoinComm()
	if self.comm or not GroupLib.InGroup() then return end
	self.comm = ICCommLib.JoinChannel(CHANNEL, ICCommLib.CodeEnumICCommChannelType.Group)
	if self.comm then self.comm:SetReceivedMessageFunction("OnCommMessage", Addon) end
end

function E:SendComm(strMessage)
	self:JoinComm()
	if self.comm and self.comm:IsReady() then self.comm:SendMessage(strMessage) end
end

-- Other players' messages: checked, since anyone in the group can send anything.
function Addon:OnCommMessage(_, strMessage, strSender)
	local id, n = tostring(strMessage):match("^cd:(%d+):(%d+%.?%d*)$")
	n = tonumber(n)
	local spl = id and GameLib.GetSpell(tonumber(id))
	if spl and n and n <= MAX_CD then Note(strSender, spl, n, true, true) return end
	E:Fire("Comm", tostring(strMessage), strSender) -- other modules' messages (the meter's "m:")
end

function Addon:OnGroupJoin() E:JoinComm() end

function E:InitCooldowns()
	for _, ev in ipairs({ "CombatLogCCState", "CombatLogDamage", "CombatLogMultiHit", "CombatLogHeal", "CombatLogInterrupted",
		"CombatLogDeflect", "CombatLogAbsorption" }) do
		Apollo.RegisterEventHandler(ev, "OnCooldownLog", Addon)
	end
	Apollo.RegisterEventHandler("Group_Join", "OnGroupJoin", Addon)
	self:JoinComm()
end
