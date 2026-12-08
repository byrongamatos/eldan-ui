-- Eldan UI levelling guide: the recorder. While on, it logs a play-through for tools/levelling/recording.py: quests
-- accepted, objectives advanced and quests done, with where you stood; level-ups, world changes, deaths, path missions
-- done, public events won, and your own marks. Saved per character; the settings page shows the log as text to copy out.
--
-- One event per line: "<seconds> <kind> <numbers...>", positions as x y z w (world):
--   accept <q> x y z w | obj <q> <index> <count> x y z w | done <q> x y z w | level <n> | world <w> | death x y z w
--   path <mission> x y z w | event <public event> x y z w | mark x y z w <note: the rest of the line, your words>

local LV = EldanUI_Levelling

function LV:Rec()
	local c = LV.E.db.char
	c.levellingRec = c.levellingRec or {}
	return c.levellingRec
end

-- Log one event while recording: the time since the recording began, the kind, then numbers (and a note last).
function LV:Log(kind, ...)
	local cfg = LV.E.db.profile.levelling
	if not cfg.record then return end
	local rec = self:Rec()
	rec.start = rec.start or os.time()
	local out = { tostring(os.time() - rec.start), kind }
	for _, v in ipairs({ ... }) do out[#out + 1] = type(v) == "number" and string.format("%.0f", v) or tostring(v) end
	rec[#rec + 1] = table.concat(out, " ")
end

local function Here(self)
	local x, y, z = self.rt.pos()
	return x or 0, y or 0, z or 0, self.rt.world() or 0
end

function LV:OnQuestRecord(quest, eState)
	if not quest then return end
	if eState == Quest.QuestState_Accepted then self:Log("accept", quest:GetId(), Here(self))
	elseif eState == Quest.QuestState_Completed then self:Log("done", quest:GetId(), Here(self)) end
end

function LV:OnRecObjective(quest, nIndex)
	if not quest then return end
	self:Log("obj", quest:GetId(), nIndex or 0, quest:GetObjectiveCompleted(nIndex or 0) or 0, Here(self))
end

function LV:OnRecLevel(nLevel) self:Log("level", nLevel or self.rt.level()) end
function LV:OnRecWorld() self:Log("world", self.rt.world() or 0) end
-- CombatLogDeath: the client's event for the player's death (its unitCaster is the player).
function LV:OnDeath(tInfo)
	local unit = tInfo and tInfo.unitCaster
	if unit and unit ~= GameLib.GetPlayerUnit() then return end
	self:Log("death", Here(self))
end
function LV:OnRecMission(mission) if mission and mission.GetId then self:Log("path", mission:GetId(), Here(self)) end end
function LV:OnRecEvent(peEvent) self:Log("event", peEvent:GetId(), Here(self)) end

-- /eui levelling record start | stop | mark <note>
function LV:Record(str)
	local cmd, rest = (str or ""):match("^(%S*)%s*(.-)$")
	local cfg = LV.E.db.profile.levelling
	if cmd == "start" then
		LV.E.db.char.levellingRec = { start = os.time() }
		cfg.record = true
	elseif cmd == "stop" then
		cfg.record = false
	elseif cmd == "mark" then
		local x, y, z, w = Here(self)
		self:Log("mark", x, y, z, w, rest)
	end
end

-- The log as text (the settings page shows it to copy out).
function LV:RecText()
	local rec = self:Rec()
	local out = {}
	for _, line in ipairs(rec) do out[#out + 1] = line end
	return table.concat(out, "\n")
end

-- (Levelling.lua's handlers call the OnRec* functions: one handler per event and object.)
function LV:OnLoadRecorder()
	Apollo.RegisterEventHandler("CombatLogDeath", "OnDeath", self)
end
