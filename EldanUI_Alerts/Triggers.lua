-- Eldan UI alerts: the trigger types. Each type has a label, its default fields, the fields the editor shows, and
-- Check(t, now, alert) that returns whether it is active and a state: name, icon, stacks, value, max, expires
-- (game time), duration, cooling. Buff triggers scan the unit's buff list: the client only raises BuffAdded for
-- units in the player's group, and never when the player is alone.

EldanUI_Alerts = EldanUI_Alerts or { inits = {}, strings = {} }
local AL = EldanUI_Alerts
local E, L

table.insert(AL.strings, {
	TrigAura = "Buff or debuff", TrigCooldown = "Ability cooldown", TrigStat = "Health, shield or resource",
	TrigCast = "Cast", TrigStatus = "Status", TrigEvent = "Combat event", TrigCustom = "Custom code",
	TrigUnit = "Unit", AlUnitPlayer = "You", AlUnitTarget = "Target", AlUnitFocus = "Focus", AlUnitTargetTarget = "Target's target",
	AlUnitGroup = "Your group (anyone in it)",
	TrigNames = "Names or spell ids, separated by commas", TrigFilter = "Kind",
	FilterHelp = "Buffs", FilterHarm = "Debuffs", FilterAny = "Either",
	TrigMine = "Only ones you cast", TrigMissing = "Show when it is missing", TrigMinStacks = "At least this many stacks", TrigAuraSeconds = "Its time, if the game gives none (s)",
	TrigAbility = "Ability name", TrigShow = "Show when",
	ShowReady = "Ready", ShowCooling = "Cooling down", ShowAlways = "Always",
	TrigStatKind = "What", AlStatHealth = "Health", AlStatShield = "Shield", StatAbsorb = "Absorb", StatFocus = "Focus",
	StatResource = "Class resource", StatArmor = "Interrupt armor", TrigResource = "Resource number",
	TrigOp = "Show when it is", OpBelow = "Below", OpAbove = "Above", OpAlways = "Any value",
	TrigNumber = "Number", TrigPercent = "Compare the percent",
	TrigCastNames = "Spell names (empty: any cast)",
	TrigStatusKind = "When", StatusCombat = "You are in combat", StatusTarget = "You have a target",
	StatusHostile = "Your target is an enemy", StatusDead = "You are dead", StatusMounted = "You are mounted",
	StatusGroup = "You are in a group", TrigInvert = "Turn it around (show when not)",
	TrigEventKind = "Event", EvDamage = "Damage", EvHeal = "Heal", EvDeflect = "Deflect", EvCC = "Crowd control",
	EvInterrupt = "Interrupt", TrigFrom = "Done by", TrigTo = "Done to", WhoAnyone = "Anyone", WhoMe = "You",
	WhoTarget = "Your target", TrigSpellNames = "Spell names (empty: any spell)", TrigSeconds = "Show for (seconds)",
	AlUnitNamed = "A unit by name", TrigUnitNames = "Unit names, separated by commas",
	TrigUnitSeen = "Unit appears or leaves", TrigUnitWhen = "Show when", WhenPresent = "It is there", WhenAppear = "It appears",
	WhenLeave = "It leaves",
	TrigChat = "NPC says or yells", TrigChatText = "Text it contains (empty: any line)",
	TrigTimer = "Timer", TrigTimerLabel = "Name to show", TrigTimerFirst = "First one after (seconds from the pull; 0: wait for the first cast)",
	TrigTimerEvery = "Then every (seconds; 0: once)", TrigTimerRestart = "Restart when a unit casts (spell names)",
	TrigTimerBefore = "Show only in the last (seconds; 0: all along)",
	TrigCode = "Lua code: return true to show. It gets state (set state.name, state.icon, state.stacks, state.value, "
		.. "state.max, state.expires, state.duration) and now (the game time).",
})

table.insert(AL.inits, function() E, L = EldanUI_Shared, EldanUI_Shared.L end)

local UNITS = { { "player", "AlUnitPlayer" }, { "target", "AlUnitTarget" }, { "focus", "AlUnitFocus" }, { "targettarget", "AlUnitTargetTarget" } }
local NAMED = { "named", "AlUnitNamed" }
local TRIG_UNITS = { UNITS[1], UNITS[2], UNITS[3], UNITS[4], NAMED }
local AURA_UNITS = { UNITS[1], UNITS[2], UNITS[3], UNITS[4], { "group", "AlUnitGroup" }, NAMED }

function AL.Unit(strKey)
	local me = GameLib.GetPlayerUnit()
	if strKey == "player" then return me end
	local target = GameLib.GetTargetUnit()
	if strKey == "target" then return target end
	if strKey == "focus" then return me and me:GetAlternateTarget() end
	if strKey == "targettarget" then return target and target:GetTarget() end
end

-- "Clarity, 1234" as a set of lower-case names and ids; cached per text.
local sets = {}
local function NameSet(str)
	str = str or ""
	local s = sets[str]
	if s then return s end
	s = { n = 0, list = {} }
	for part in str:gmatch("[^,]+") do
		part = part:match("^%s*(.-)%s*$"):lower()
		if part ~= "" then
			s[tonumber(part) or part] = true
			s.n = s.n + 1
			s.list[s.n] = part
			s.first = s.first or part
		end
	end
	sets[str] = s
	return s
end
AL.NameSet = NameSet

local function Matches(set, spl)
	return set[(spl:GetName() or ""):lower()] or set[spl:GetId()]
end

-- A buff's full duration is not in its table: the longest time left we have seen, renewed when it is refreshed.
local seen = setmetatable({}, { __mode = "k" })
-- When an aura with no time of its own was first seen, by trigger (`seconds`).
local since = setmetatable({}, { __mode = "k" })
local function Duration(t, key, nRemaining)
	local d = seen[t] or {}
	seen[t] = d
	local s = d[key]
	if not s or nRemaining > s.last + 0.5 then s = { total = nRemaining } d[key] = s end
	s.last = nRemaining
	return s.total
end

-- The player's abilities by lower-case name, as the spell of the tier in use; rebuilt when the book changes.
local abilities
function AL.ResetAbilities() abilities = nil end
local function Ability(strName)
	if not abilities then
		abilities = {}
		for _, a in ipairs(AbilityBook.GetAbilitiesList() or {}) do
			local tier = a.tTiers and (a.tTiers[a.nCurrentTier or 1] or a.tTiers[1])
			if tier and tier.splObject then abilities[(a.strName or tier.splObject:GetName() or ""):lower()] = tier.splObject end
		end
		local innate = GameLib.GetCurrentClassInnateAbilitySpell and GameLib.GetCurrentClassInnateAbilitySpell()
		if innate then abilities[(innate:GetName() or ""):lower()] = innate end
	end
	local n = tonumber(strName)
	if n then return GameLib.GetSpell(n) end
	return abilities[(strName or ""):lower():match("^%s*(.-)%s*$")]
end

local STATS = {
	health = function(u) return u:GetHealth(), u:GetMaxHealth() end,
	shield = function(u) return u:GetShieldCapacity(), u:GetShieldCapacityMax() end,
	absorb = function(u) return u:GetAbsorptionValue(), u:GetAbsorptionMax() end,
	focus = function(u) return u:GetFocus(), u:GetMaxFocus() end,
	resource = function(u, n) return u:GetResource(n), u:GetMaxResource(n) end,
	armor = function(u) return u:GetInterruptArmorValue(), u:GetInterruptArmorMax() end,
}

local STATUS = {
	combat = function(me) return me:IsInCombat() end,
	target = function() return GameLib.GetTargetUnit() ~= nil end,
	hostile = function(me)
		local t = GameLib.GetTargetUnit()
		return t ~= nil and t:GetDispositionTo(me) == Unit.CodeEnumDisposition.Hostile
	end,
	dead = function(me) return me:IsDead() end,
	mounted = function(me) return me:IsMounted() end,
	group = function() return GroupLib.InGroup() end,
}

-- Units the client has told us about (UnitCreated, UnitDestroyed), found by name; when each name last appeared
-- and left; when each spell name was last seen being cast by an NPC; the last NPC chat lines (newest first).
AL.tracked, AL.spawns, AL.castSeen, AL.chat, AL.tick = {}, {}, {}, {}, 0
AL.castBar = {} -- names seen as a cast bar: for those the cast's start counts, not its hits
local casting, named, namedTick, fights = {}, {}, nil, {}

local function Spawn(u, strWhen)
	local str = u:GetName() or ""
	if str == "" then return end
	local s = AL.spawns[str:lower()] or {}
	s.name, s[strWhen] = str, GameLib.GetGameTime()
	AL.spawns[str:lower()] = s
end

function AL:OnUnitCreated(u)
	if not u then return end
	self.tracked[u:GetId()] = u
	Spawn(u, "appear")
end

function AL:OnUnitDestroyed(u)
	if not u then return end
	self.tracked[u:GetId()] = nil
	casting[u:GetId()] = nil
	Spawn(u, "leave")
end

-- The units with one of these names; once per update.
function AL.NamedUnits(str)
	if namedTick ~= AL.tick then named, namedTick = {}, AL.tick end
	if named[str] then return named[str] end
	local set, list = NameSet(str), {}
	for id, u in pairs(AL.tracked) do
		if not u:IsValid() then AL.tracked[id] = nil
		elseif set[(u:GetName() or ""):lower()] then list[#list + 1] = u end
	end
	named[str] = list
	return list
end

-- When the fight began: you are in combat and a living unit with one of these names is in combat too (empty: any
-- combat). The boss's own combat counts because the next boss is often in sight of the one you are fighting.
-- A fight nobody asked about last update has ended.
-- ponytail: your own combat only; a fight goes on without you once you die (a battle res starts it again).
function AL.FightStart(str, now)
	local me = GameLib.GetPlayerUnit()
	local on = me and me:IsInCombat()
	if on and str ~= "" then
		on = false
		for _, u in ipairs(AL.NamedUnits(str)) do if not u:IsDead() and u:IsInCombat() then on = true break end end
	end
	if not on then fights[str] = nil return nil end
	local f = fights[str]
	if not f or f.tick < AL.tick - 1 then f = { start = now } fights[str] = f end
	f.tick = AL.tick
	return f.start
end

-- NPC casts, polled (there is no cast event): when each spell name was last begun.
-- ponytail: every known non-player unit every update in combat; a list of watched names if it ever shows up.
function AL:ScanCasts(now)
	for id, u in pairs(self.tracked) do
		local str = u:IsValid() and not u:IsACharacter() and u:IsCasting() and (u:GetCastName() or ""):lower() or nil
		if str and str ~= "" and casting[id] ~= str then
			self.castSeen[str], self.castBar[str] = now - (u:GetCastElapsed() or 0) / 1000, true
		end
		casting[id] = str
	end
end

-- The latest start, after since, of a cast with one of these names.
function AL.LastCast(str, since)
	local best
	for _, n in ipairs(NameSet(str).list) do
		local at = AL.castSeen[n]
		if at and at >= since and (not best or at > best) then best = at end
	end
	return best
end

function AL:OnChatMessage(channel, tMsg)
	local n = channel and channel:GetType()
	local C = ChatSystemLib
	if n ~= C.ChatChannel_NPCSay and n ~= C.ChatChannel_NPCYell and n ~= C.ChatChannel_Datachron then return end
	local parts = {}
	for _, seg in ipairs(tMsg.arMessageSegments or {}) do parts[#parts + 1] = seg.strText or "" end
	table.insert(self.chat, 1, { time = GameLib.GetGameTime(), sender = tMsg.strSender or "", text = table.concat(parts) })
	self.chat[11] = nil
end

-- The units a trigger looks at.
local function Units(t)
	if t.unit == "group" then return AL.GroupUnits() end
	if t.unit == "named" then return AL.NamedUnits(t.unitNames or "") end
	return { AL.Unit(t.unit) }
end

local function Values(list) return function() local v = {} for i, x in ipairs(list) do v[i] = { x[1], L[x[2]] } end return v end end

-- The first buff on a unit that the trigger matches.
local function FindBuff(t, set, u)
	local b = u:GetBuffs() or {}
	local lists = t.filter == "help" and { b.arBeneficial } or t.filter == "harm" and { b.arHarmful } or { b.arBeneficial, b.arHarmful }
	local idMe = t.mine and GameLib.GetPlayerUnit():GetId()
	for _, list in ipairs(lists) do
		for _, x in ipairs(list or {}) do
			if x.splEffect and Matches(set, x.splEffect) and (x.nCount or 1) >= (t.minStacks or 0)
				and (not idMe or (x.unitCaster and x.unitCaster:GetId() == idMe)) then
				return x
			end
		end
	end
end

-- You and your group members in range (just you when alone).
function AL.GroupUnits()
	local list, n = {}, GroupLib.GetMemberCount() or 0
	if n == 0 then return { GameLib.GetPlayerUnit() } end
	for i = 1, n do
		local u = GroupLib.GetUnitForGroupMember(i)
		if u then list[#list + 1] = u end
	end
	return list
end

AL.triggers = {
	aura = {
		label = "TrigAura",
		defaults = { unit = "player", unitNames = "", names = "", filter = "help", mine = false, missing = false, minStacks = 0, seconds = 0 },
		fields = {
			{ "unit", "select", "TrigUnit", Values(AURA_UNITS) },
			{ "unitNames", "input", "TrigUnitNames", nil, nil, nil, function(t) return t.unit ~= "named" end },
			{ "names", "input", "TrigNames" },
			{ "filter", "select", "TrigFilter", Values({ { "help", "FilterHelp" }, { "harm", "FilterHarm" }, { "any", "FilterAny" } }) },
			{ "mine", "toggle", "TrigMine" },
			{ "missing", "toggle", "TrigMissing" },
			{ "minStacks", "range", "TrigMinStacks", 0, 20, 1 },
			{ "seconds", "range", "TrigAuraSeconds", 0, 120, 1 },
		},
		-- "group": every group member (you too); active when any has it (or, with missing, any lacks it).
		-- The state's value and max count the members that have it.
		Check = function(t, now)
			local set = NameSet(t.names)
			if set.n == 0 then return false end
			local units = Units(t)
			local nHave, hit, lacking = 0, nil, nil
			for _, u in ipairs(units) do
				local x = FindBuff(t, set, u)
				if x then
					nHave = nHave + 1
					hit = hit or { u = u, x = x }
				else
					lacking = lacking or u
				end
			end
			if #units == 0 then return false end
			if t.missing then
				return lacking ~= nil, { name = set.first, unit = lacking and lacking:GetName(), value = nHave, max = #units }
			end
			if not hit then
				since[t] = nil
				return false
			end
			local spl, rem = hit.x.splEffect, hit.x.fTimeRemaining or 0
			local s = { name = spl:GetName(), icon = spl:GetIcon(), stacks = hit.x.nCount or 1, unit = hit.u:GetName(), value = nHave, max = #units }
			if rem > 0 then
				s.duration = Duration(t, hit.u:GetId() .. ":" .. (hit.x.idBuff or spl:GetId()), rem)
				s.expires = now + rem
			elseif (t.seconds or 0) > 0 then
				-- No time from the game (Bezgelor's Lightning Rod): count `seconds` from when we first saw it.
				since[t] = since[t] or now
				s.duration, s.expires = t.seconds, since[t] + t.seconds
			end
			return true, s
		end,
	},
	cooldown = {
		label = "TrigCooldown",
		defaults = { ability = "", show = "ready" },
		fields = {
			{ "ability", "input", "TrigAbility" },
			{ "show", "select", "TrigShow", Values({ { "ready", "ShowReady" }, { "cooling", "ShowCooling" }, { "always", "ShowAlways" } }) },
		},
		Check = function(t, now)
			local spl = Ability(t.ability)
			if not spl then return false end
			local rem, total, charges = spl:GetCooldownRemaining() or 0, spl:GetCooldownTime() or 0, nil
			local c = spl.GetAbilityCharges and spl:GetAbilityCharges()
			if c and (c.nChargesMax or 0) > 0 then
				charges = c.nChargesRemaining
				total = c.fRechargeTime or total
				rem = charges == 0 and (c.fRechargePercentRemaining or 0) * total or 0
			end
			local bCooling = rem > 0
			local s = { name = spl:GetName(), icon = spl:GetIcon(), stacks = charges, cooling = bCooling, value = bCooling and 1 or 0, max = 1 }
			if bCooling then s.expires, s.duration = now + rem, total end
			local active = t.show == "always" or (t.show == "cooling") == bCooling
			return active, s
		end,
	},
	stat = {
		label = "TrigStat",
		defaults = { unit = "player", unitNames = "", stat = "health", resource = 1, op = "below", number = 35, percent = true },
		fields = {
			{ "unit", "select", "TrigUnit", Values(TRIG_UNITS) },
			{ "unitNames", "input", "TrigUnitNames", nil, nil, nil, function(t) return t.unit ~= "named" end },
			{ "stat", "select", "TrigStatKind", Values({ { "health", "AlStatHealth" }, { "shield", "AlStatShield" }, { "absorb", "StatAbsorb" },
				{ "focus", "StatFocus" }, { "resource", "StatResource" }, { "armor", "StatArmor" } }) },
			{ "resource", "range", "TrigResource", 0, 10, 1, function(t) return t.stat ~= "resource" end },
			{ "op", "select", "TrigOp", Values({ { "below", "OpBelow" }, { "above", "OpAbove" }, { "always", "OpAlways" } }) },
			{ "number", "range", "TrigNumber", 0, 100000, 1, function(t) return t.op == "always" end },
			{ "percent", "toggle", "TrigPercent", nil, nil, nil, function(t) return t.op == "always" end },
		},
		Check = function(t)
			local u = Units(t)[1]
			if not u then return false end
			local v, m = STATS[t.stat](u, t.resource)
			v, m = v or 0, m or 0
			local x = t.percent and (m > 0 and v * 100 / m or 0) or v
			local active = t.op == "always" or (t.op == "below" and x < t.number) or (t.op == "above" and x > t.number)
			return active, { name = u:GetName(), value = v, max = m }
		end,
	},
	cast = {
		label = "TrigCast",
		defaults = { unit = "target", unitNames = "", names = "" },
		fields = {
			{ "unit", "select", "TrigUnit", Values(TRIG_UNITS) },
			{ "unitNames", "input", "TrigUnitNames", nil, nil, nil, function(t) return t.unit ~= "named" end },
			{ "names", "input", "TrigCastNames" },
		},
		Check = function(t, now)
			local set, u, strName = NameSet(t.names), nil, nil
			for _, x in ipairs(Units(t)) do
				strName = x:IsCasting() and x:GetCastName() or ""
				if strName ~= "" and (set.n == 0 or set[strName:lower()]) then u = x break end
			end
			if not u then return false end
			local nElapsed, nTotal = u:GetCastElapsed() or 0, u:GetCastDuration() or 0
			local s = { name = strName, value = nElapsed, max = nTotal }
			if nTotal > 0 then s.expires, s.duration = now + (nTotal - nElapsed) / 1000, nTotal / 1000 end
			return true, s
		end,
	},
	status = {
		label = "TrigStatus",
		defaults = { status = "combat", invert = false },
		fields = {
			{ "status", "select", "TrigStatusKind", Values({ { "combat", "StatusCombat" }, { "target", "StatusTarget" },
				{ "hostile", "StatusHostile" }, { "dead", "StatusDead" }, { "mounted", "StatusMounted" }, { "group", "StatusGroup" } }) },
			{ "invert", "toggle", "TrigInvert" },
		},
		Check = function(t)
			local me = GameLib.GetPlayerUnit()
			local b = STATUS[t.status](me) and true or false
			return b ~= (t.invert or false), { name = L["Status" .. t.status:sub(1, 1):upper() .. t.status:sub(2)] }
		end,
	},
	event = {
		label = "TrigEvent",
		defaults = { event = "damage", from = "me", to = "any", names = "", seconds = 3 },
		fields = {
			{ "event", "select", "TrigEventKind", Values({ { "damage", "EvDamage" }, { "heal", "EvHeal" }, { "deflect", "EvDeflect" },
				{ "cc", "EvCC" }, { "interrupt", "EvInterrupt" } }) },
			{ "from", "select", "TrigFrom", Values({ { "any", "WhoAnyone" }, { "me", "WhoMe" }, { "target", "WhoTarget" } }) },
			{ "to", "select", "TrigTo", Values({ { "any", "WhoAnyone" }, { "me", "WhoMe" }, { "target", "WhoTarget" } }) },
			{ "names", "input", "TrigSpellNames" },
			{ "seconds", "range", "TrigSeconds", 1, 30, 1 },
		},
		Check = function(t, now)
			local hit = AL.lastHits[t]
			if not hit or now - hit.time >= t.seconds then return false end
			return true, { name = hit.name, icon = hit.icon, value = hit.value, expires = hit.time + t.seconds, duration = t.seconds }
		end,
	},
	unit = {
		label = "TrigUnitSeen",
		defaults = { names = "", when = "present", seconds = 5 },
		fields = {
			{ "names", "input", "TrigUnitNames" },
			{ "when", "select", "TrigUnitWhen", Values({ { "present", "WhenPresent" }, { "appear", "WhenAppear" }, { "leave", "WhenLeave" } }) },
			{ "seconds", "range", "TrigSeconds", 1, 30, 1, function(t) return t.when == "present" end },
		},
		Check = function(t, now)
			if t.when == "present" then
				local u
				for _, x in ipairs(AL.NamedUnits(t.names)) do if not x:IsDead() then u = x break end end
				if not u then return false end
				return true, { name = u:GetName(), unit = u:GetName(), value = u:GetHealth(), max = u:GetMaxHealth() }
			end
			local best
			for _, n in ipairs(NameSet(t.names).list) do
				local s = AL.spawns[n]
				local at = s and s[t.when]
				if at and now - at < t.seconds and (not best or at > best.at) then best = { at = at, name = s.name } end
			end
			if not best then return false end
			return true, { name = best.name, unit = best.name, expires = best.at + t.seconds, duration = t.seconds }
		end,
	},
	chat = {
		label = "TrigChat",
		defaults = { text = "", seconds = 5 },
		fields = { { "text", "input", "TrigChatText" }, { "seconds", "range", "TrigSeconds", 1, 30, 1 } },
		Check = function(t, now)
			local want = (t.text or ""):lower()
			for _, m in ipairs(AL.chat) do
				if now - m.time >= t.seconds then return false end
				if want == "" or m.text:lower():find(want, 1, true) then
					return true, { name = m.text, unit = m.sender, expires = m.time + t.seconds, duration = t.seconds }
				end
			end
			return false
		end,
	},
	-- "Next X in N s": from the pull (the fight the alert loads on, else your combat), then every N s; a cast
	-- with one of the restart names starts the count again, so the bar follows the server when it drifts.
	timer = {
		label = "TrigTimer",
		defaults = { label = "", first = 10, every = 0, restart = "", before = 0 },
		fields = {
			{ "label", "input", "TrigTimerLabel" },
			{ "first", "number", "TrigTimerFirst" },
			{ "every", "number", "TrigTimerEvery" },
			{ "restart", "input", "TrigTimerRestart" },
			{ "before", "number", "TrigTimerBefore" },
		},
		Check = function(t, now, a)
			local start = AL.FightStart(a and a.load and a.load.encounter or "", now)
			if not start then return false end
			local seen = AL.LastCast(t.restart, start)
			if not seen and t.first <= 0 then return false end -- a phase's ability: counts from its first cast
			local nextAt, wait = start + t.first, t.first
			if seen then nextAt, wait = seen + t.every, t.every end
			if nextAt <= now then
				if t.every <= 0 then return false end
				nextAt, wait = nextAt + (math.floor((now - nextAt) / t.every) + 1) * t.every, t.every
			end
			local left = nextAt - now
			if t.before > 0 and left > t.before then return false end
			local set = NameSet(t.restart)
			return true, { name = t.label ~= "" and t.label or set.first or "", expires = nextAt, duration = wait, value = left, max = wait }
		end,
	},
	custom = {
		label = "TrigCustom",
		defaults = { code = "return GameLib.GetPlayerUnit():IsInCombat()" },
		fields = { { "code", "code", "TrigCode" } },
		Check = function(t, now, alert)
			local s = {}
			local ok, active = AL:RunCode(alert, t.code, s, now)
			return ok and active and true or false, s
		end,
	},
}
AL.triggerOrder = { "aura", "cooldown", "stat", "cast", "status", "event", "unit", "chat", "timer", "custom" }

-- Combat log events for the event trigger: which log event is which kind.
AL.eventKinds = {
	CombatLogDamage = "damage", CombatLogMultiHit = "damage", CombatLogHeal = "heal", CombatLogMultiHeal = "heal",
	CombatLogDeflect = "deflect", CombatLogCCState = "cc", CombatLogInterrupted = "interrupt",
}
AL.lastHits = setmetatable({}, { __mode = "k" })

local function Who(strWho, unit)
	if strWho == "any" then return true end
	if not unit then return false end
	local other = strWho == "me" and GameLib.GetPlayerUnit() or GameLib.GetTargetUnit()
	return other ~= nil and other:GetId() == unit:GetId()
end

-- One combat log table against every event trigger of the loaded alerts.
function AL:OnCombatEvent(strKind, tLog)
	if type(tLog) ~= "table" or tLog.bRemoved then return end
	local spl = tLog.splInterruptingSpell or tLog.splCallingSpell
	-- An NPC spell the client never shows as a cast (Thunder Call, Thunderbolt) counts as cast when it lands, for
	-- timers that restart on it. ponytail: the first hit in 3 s marks it, so one cast's pulses do not move the mark.
	local c = tLog.splCallingSpell and tLog.unitCaster
	if c and not c:IsACharacter() then
		local n, now = (tLog.splCallingSpell:GetName() or ""):lower(), GameLib.GetGameTime()
		if n ~= "" and not self.castBar[n] and not (self.castSeen[n] and now - self.castSeen[n] < 3) then self.castSeen[n] = now end
	end
	for _, t in ipairs(self.eventTriggers or {}) do
		if t.event == strKind and Who(t.from, tLog.unitCaster) and Who(t.to, tLog.unitTarget) then
			local set = NameSet(t.names)
			if set.n == 0 or (spl and Matches(set, spl)) then
				self.lastHits[t] = { time = GameLib.GetGameTime(), name = spl and spl:GetName() or "", icon = spl and spl:GetIcon() or "",
					value = tLog.nDamageAmount or tLog.nHealAmount or 0 }
			end
		end
	end
end
