-- Eldan UI levelling guide: accepting and handing in route quests when you talk to the NPC. Only a quest the route
-- wants now (the current step or the next three) is touched; Shift held stops it; a hand-in with a reward choice is
-- never picked: the dialog stays open and the step frame says to pick the reward. The face-to-face dialog is still
-- the stock Dialog addon's window; this only selects its responses (DialogResponse:Select, as a click does).

local LV = EldanUI_Levelling

-- The quests the route wants at this moment: { [quest] = "accept" | "turnin" }; `extra`, more steps (the side
-- content while under-level).
function LV.Wanted(route, states, current, n, extra)
	local out = {}
	if not (route and current) then return out end
	local list = LV.Next(states, current, n)
	table.insert(list, 1, current)
	for _, i in ipairs(extra or {}) do list[#list + 1] = i end
	for _, i in ipairs(list) do
		local s = route.steps[i]
		if s.q and (s.k == "accept" or s.k == "turnin") and not out[s.q] then out[s.q] = s.k end
	end
	return out
end

-- The response to select, or "reward" (with its quest) when the only hand-in is a reward choice, or nil. `viewing`:
-- the dialog already shows a quest's accept or hand-in screen, so a View response is not taken (selecting it there
-- talks to the NPC again and the server closes the window: client check, the reward screen shut as it opened).
-- `left`: quests whose screen the player left in this dialog; their View is not taken again.
function LV.PickResponse(responses, wanted, cfg, viewing, left)
	local R = DialogResponse
	local reward
	for _, r in ipairs(responses or {}) do
		local q, t = r:GetQuestId(), r:GetType()
		local want, view = wanted[q], not viewing and not (left and left[q])
		if want == "accept" and cfg.autoAccept and (t == R.DialogResponseType_QuestAccept or (t == R.DialogResponseType_ViewQuestAccept and view)) then
			return r
		end
		if want == "turnin" and cfg.autoTurnin then
			if t == R.DialogResponseType_ViewQuestComplete and view then return r end
			if t == R.DialogResponseType_QuestComplete then
				local id = r:GetRewardId()
				if not id or id == 0 then return r end
				reward = q -- one of several rewards: the player picks
			end
		end
	end
	if reward then return "reward", reward end
	return nil
end

function LV:OnDialog_ShowState(eState, queCurrent)
	self.pendingSelect = nil -- a new state: what was picked on the last one is for a screen no longer shown
	local idQuest = queCurrent and queCurrent:GetId() or 0
	local viewing = eState ~= nil and (eState == DialogSys.DialogState_QuestAccept or eState == DialogSys.DialogState_QuestComplete)
	-- A quest's accept or hand-in screen left without the guide's pick (Nevermind, Escape, a reward still to pick): its
	-- View is not taken again until the dialog closes (client check: the reward screen reopened 0.05 s after Nevermind).
	-- ponytail: the screen's quest is queCurrent; a screen shown without one is not tracked.
	local was = self.viewed
	self.viewed = viewing and idQuest ~= 0 and idQuest or nil
	self.left = self.left or {}
	if was and was ~= self.viewed and self.picked ~= was then self.left[was] = true end
	if was ~= self.viewed then self.picked = nil end
	local cfg = LV.E.db.profile.levelling
	if not (cfg.enabled and self.route and self.current) then return end
	if not (cfg.autoAccept or cfg.autoTurnin) or Apollo.IsShiftKeyDown() then return end
	local r, q = LV.PickResponse(DialogSys.GetResponses(idQuest), LV.Wanted(self.route, self.states, self.current, 3, self.side), cfg, viewing, self.left)
	if r == "reward" then
		self.rewardPending = q
		if self.Draw then self:Draw() end
	elseif r then
		-- Selected a moment after the event, never inside it: a Select there talks to the NPC again and the server shuts
		-- the window (client check: an NPC that opens on its topic list, the hand-in's View). Then the response is looked
		-- up again; a dialog closed meanwhile (Dialog_Close) drops it.
		self.rewardPending = nil
		self.pendingSelect = { idQuest, r:GetQuestId(), r:GetType(), eState }
		self.timerSelect = ApolloTimer.Create(0.05, false, "OnSelectLater", self)
	end
end

function LV:OnSelectLater()
	local p = self.pendingSelect
	self.pendingSelect = nil
	if not p or DialogSys.GetState() ~= p[4] then return end -- the dialog moved on meanwhile
	for _, r in ipairs(DialogSys.GetResponses(p[1]) or {}) do
		if r:GetQuestId() == p[2] and r:GetType() == p[3] then
			self.picked = p[2] -- the guide acted on this quest's screen: moving on from it is not leaving it
			return r:Select()
		end
	end
end

function LV:OnDialogClose() self.pendingSelect, self.viewed, self.picked, self.left = nil, nil, nil, {} end

function LV:OnLoadDialog()
	Apollo.RegisterEventHandler("Dialog_ShowState", "OnDialog_ShowState", self)
	Apollo.RegisterEventHandler("Dialog_Close", "OnDialogClose", self)
end
