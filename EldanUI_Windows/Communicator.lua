-- Eldan UI communicator: our Datachron (the call bar) and CommDisplay (the window callers talk in). Replaces Datachron
-- and CommDisplay. A comm call's answers (accept, complete, goodbye...) are buttons in our window; the stock Dialog
-- window keeps face-to-face talks only (it is told to stay shut while a call is on).
--
-- The call bar shows only when there is a call: incoming (Answer rings the caller back, Ignore declines), missed, or
-- calls pending (the quests a missed or ignored call left Mentioned; its Calls button opens the list, each with Call
-- and Ignore). The window shows talking heads (queued, each for its own time, also posted to chat) and comm dialogs:
-- the caller's portrait talking, their name, the text typed out, the quest's rewards and your answers. It fades out
-- at the end. A world change drops the talking heads still queued.
-- Fires DatachronCallIncoming, DatachronCallMissed and DatachronCallCleared as the stock bar did (HUDAlerts' pulse).

require "CommunicatorLib"
require "DialogSys"
require "Quest"
require "Money"

local W = EldanUI_Windows
local C = { key = "comm", defaults = { typing = 80 } }
W.parts[#W.parts + 1] = C
local E, G, L

local STRINGS = {
	WindowsComm = "Communicator", CommBar = "Datachron", CommWindow = "Communicator", CommMissed = "Missed call",
	CommPending = "Calls pending", CommAnswer = "Answer", CommIgnore = "Ignore", CommCall = "Call", CommQueued = "+%d",
	CommCalls = "Calls", CommTyping = "Typing speed (characters a second; 0: all at once)",
	CommTake = "Take: %s", CommXP = "%d XP", CommRep = "+%d %s",
	CommTradeXP = "+%d %s XP",
}

local BAR_H, BAR_W, WIN_W, BASE, HEAD, PORTRAIT, ICON, ROW, ROWS, REPLIES = 24, 300, 520, 168, 22, 128, 30, 24, 6, 6
local SPAM_TIME, MISSED_TIME = 9.5, 60
local COLOR = { incoming = "ff40ff80", missed = "ffff4040" }

local function Cfg() return E.db.profile.windows.comm end
local function Fire(s) Event_FireGenericEvent(s) end
local function Play(s) if Sound and Sound.Play and Sound[s] then Sound.Play(Sound[s]) end end

-- The first n bytes of s, cut at a character's end (UTF-8), so a half-typed text never shows half a letter.
function C.Typed(s, n)
	if n >= #s then return s end
	while n > 0 and n < #s do
		local b = s:byte(n + 1)
		if b < 0x80 or b >= 0xC0 then break end
		n = n - 1
	end
	return s:sub(1, n)
end

local function Aml(s, color)
	s = s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub("\n", "<BR />")
	return string.format('<P Font="%s" TextColor="%s">%s</P>', E.Media.font, color, s)
end

-- Quests a missed or ignored call left Mentioned: the calls you can still return.
function C.Pending()
	local out = {}
	for _, q in ipairs(Quest.GetCallbackList(true) or {}) do
		if q:GetState() == Quest.QuestState_Mentioned then out[#out + 1] = q end
	end
	return out
end

-- Build ------------------------------------------------------------------------------------------------------------

-- Above the damage meter, else above the right panel's bars.
local function BarDefault()
	local nGap, a = 4, E.movers.meter and E:MoverAnchor("meter")
	if not a then
		nGap = 2 * (E.db.profile.panels and E.db.profile.panels.barHeight or 8) + 12
		a = E.movers.panelRight and E:MoverAnchor("panelRight") or { 1, 1, 1, 1, -428, -30, -8, -8 }
	end
	return { a[1], a[2], a[1], a[2], a[7] - BAR_W, a[6] - nGap - BAR_H, a[7], a[6] - nGap }
end

function C:Build()
	for _, w in ipairs({ self.wndBar, self.wndWin, self.wndList }) do if w and w:IsValid() then w:Destroy() end end
	self.wndList = nil
	local theme = E:Theme()
	local bar = G.Window("EldanCommBar", BarDefault(), theme, {
		G.Flat("Light", { 0, 0.5, 0, 0.5, 6, -4, 14, 4 }, theme.accent),
		G.Text("Who", { 0, 0, 1, 1, 20, 0, -150, 0 }, "", { color = theme.text }),
		G.Text("Count", { 1, 0, 1, 1, -148, 0, -124, 0 }, "", { right = true, color = theme.textDim }),
		G.Button("Answer", { 1, 0, 1, 1, -120, 2, -62, -2 }, L.CommAnswer, theme, function() self:Answer() end),
		G.Button("Ignore", { 1, 0, 1, 1, -60, 2, -2, -2 }, L.CommIgnore, theme, function() self:Ignore() end),
	}, nil, { small = true })
	self.wndBar = G.Create(bar, nil)
	E:RegisterMover("datachron", self.wndBar, L.CommBar, BarDefault)

	local x = PORTRAIT + 16
	local kids = {
		G.Text("Name", { 0, 0, 1, 0, 8, 0, -70, HEAD }, "", { color = theme.title }),
		G.Text("Queue", { 1, 0, 1, 0, -66, 0, -28, HEAD }, "", { right = true, color = theme.textDim }),
		G.Button("Close", { 1, 0, 1, 0, -24, 3, -4, HEAD - 3 }, "x", theme, function() self:Ignore() end),
		{ class = "CostumeWindow", name = "Portrait", anchor = { 0, 0, 0, 0, 8, HEAD + 6, 8 + PORTRAIT, HEAD + 6 + PORTRAIT },
			attrs = { Camera = "Portrait", Animated = true, IgnoreMouse = true } },
		{ class = "MLWindow", name = "Text", anchor = { 0, 0, 1, 0, x, HEAD + 6, -8, BASE - ICON - 30 }, attrs = { VScroll = true, IgnoreMouse = false } },
		G.Text("Gains", { 0, 0, 1, 0, x, BASE - 24, -8, BASE - 4 }, "", { color = theme.textDim }),
	}
	for i = 1, REPLIES do
		local y = BASE + (i - 1) * (ROW + 2)
		kids[#kids + 1] = G.Button("Reply" .. i, { 0, 0, 1, 0, 8, y, -8, y + ROW }, "", theme, function() self:Reply(i) end)
	end
	for i = 1, 8 do
		local l = x + (i - 1) * (ICON + 4)
		local icon = { name = "Reward" .. i, anchor = { 0, 0, 0, 0, l, BASE - ICON - 26, l + ICON, BASE - 26 }, attrs = { Picture = true, IgnoreMouse = false, BGColor = "ffffffff" } }
		icon.on = { GenerateTooltip = function(w, wndControl)
			local item = self.rewards and self.rewards[i]
			if w == wndControl and item then Tooltip.GetItemTooltipForm(self, w, item, { bPrimary = true }) end
		end }
		kids[#kids + 1] = icon
	end
	self.wndWin = G.Create(G.Window("EldanCommWindow", { 0.5, 0, 0.5, 0, -WIN_W / 2, 110, WIN_W / 2, 110 + BASE }, theme, kids, nil, { header = HEAD }), nil)
	E:RegisterMover("communicator", self.wndWin, L.CommWindow, { 0.5, 0, 0.5, 0, -WIN_W / 2, 110, WIN_W / 2, 110 + BASE })
	self.wndWin:Show(false, true)
	self:DrawBar()
	if self.msg then self:ShowMsg(self.msg) end
end

-- The call bar ------------------------------------------------------------------------------------------------------

-- state: nil, "incoming", "missed", "pending" (the bar), "spam" or "dialog" (the window).
function C:SetState(s)
	self.state = s
	Fire("DatachronCallCleared")
	if s == "incoming" then Fire("DatachronCallIncoming") end
	if s == "missed" then Fire("DatachronCallMissed") self.timerMissed = ApolloTimer.Create(MISSED_TIME, false, "OnMissedDone", self) end
	self:DrawBar()
end

function C:DrawBar()
	if not (self.wndBar and self.wndBar:IsValid()) then return end
	local s, theme = self.state, E:Theme()
	local bShow = s == "incoming" or s == "missed" or s == "pending"
	self.wndBar:Show(bShow, true)
	if not bShow then self:ToggleList(false) return end
	local n = #C.Pending()
	G.Find(self.wndBar, "Light"):SetBGColor(COLOR[s] or theme.accent)
	G.Find(self.wndBar, "Who"):SetText(s == "incoming" and (Creature_GetName(self.caller) or "") or s == "missed" and L.CommMissed or L.CommPending)
	G.Find(self.wndBar, "Count"):SetText(n > 0 and tostring(n) or "")
	G.Find(G.Find(self.wndBar, "Answer"), "Label"):SetText(s == "incoming" and L.CommAnswer or L.CommCalls)
	G.Find(self.wndBar, "Ignore"):Show(s == "incoming")
	if self.wndList then self:ToggleList(true) end
end

-- After the calls settle: the next talking head, else the calls pending, else nothing.
function C:Next()
	if self.state == "incoming" or self.state == "dialog" or self.state == "spam" then return end
	local m = table.remove(self.spam, 1)
	if m then return self:Spam(m) end
	if self.state == "missed" then return self:DrawBar() end
	self:SetState(#C.Pending() > 0 and "pending" or nil)
end

function C:Answer()
	if self.state == "incoming" then
		CommunicatorLib.CallbackLastContact()
	else
		self:ToggleList()
	end
end

-- Ignore on the bar declines the call; the window's close ends what it shows.
function C:Ignore()
	if self.state == "incoming" then
		CommunicatorLib.IgnoreCallback()
		Play("PlayUIDatachronEnd")
		self.state = nil
		self:Next()
	elseif self.state == "spam" then
		self:SpamDone()
	elseif self.state == "dialog" then
		DialogSys.End()
	end
end

-- The list of calls pending, above the bar: bOpen nil toggles.
function C:ToggleList(bOpen)
	if bOpen == nil then bOpen = not self.wndList end
	if self.wndList then self.wndList:Destroy() self.wndList = nil end
	if not bOpen then return end
	if self.state == "missed" then self:SetState("pending") end
	local list = C.Pending()
	if #list == 0 then return self:Next() end
	local theme, rows = E:Theme(), {}
	for i = 1, math.min(#list, ROWS) do
		local q, y = list[i], (i - 1) * ROW + 4
		rows[i] = { name = "Row" .. i, anchor = { 0, 0, 1, 0, 4, y, -4, y + ROW - 2 }, children = {
			G.Text("Title", { 0, 0, 1, 1, 4, 0, -124, 0 }, q:GetTitle() or "", { color = theme.text }),
			G.Button("Call", { 1, 0, 1, 1, -120, 1, -62, -1 }, L.CommCall, theme, function() CommunicatorLib.CallContact(q) self:ToggleList(false) end),
			G.Button("Ignore", { 1, 0, 1, 1, -60, 1, -2, -1 }, L.CommIgnore, theme, function() q:ToggleIgnored() end),
		} }
	end
	local h = math.min(#list, ROWS) * ROW + 8
	local lp, tp = self.wndBar:GetAnchorPoints()
	local l, t, r = self.wndBar:GetAnchorOffsets()
	self.wndList = G.Create(G.Window("EldanCommList", { lp, tp, lp, tp, l, t - 4 - h, r, t - 4 }, theme, rows, nil, { small = true }), nil)
end

-- The window ---------------------------------------------------------------------------------------------------------

-- m: { creature, text, rewards (items), gains (text), replies (DialogResponses), vo (bool) }.
function C:ShowMsg(m)
	self.msg, self.rewards, self.replies, self.picked, self.typed = m, m.rewards or {}, m.replies or {}, nil, 0
	if self.timerFade then self.timerFade:Stop() end
	if self.timerType then self.timerType:Stop() self.timerType = nil end
	local wnd = self.wndWin
	wnd:SetOpacity(1)
	wnd:Show(true, true)
	G.Find(wnd, "Name"):SetText(m.creature and Creature_GetName(m.creature) or "")
	G.Find(wnd, "Queue"):SetText(#self.spam > 0 and string.format(L.CommQueued, #self.spam) or "")
	local portrait = G.Find(wnd, "Portrait")
	if m.creature then portrait:SetCostumeToCreatureId(m.creature) end
	portrait:PlayTalkSequence()
	for i = 1, 8 do
		local item, icon = self.rewards[i], G.Find(wnd, "Reward" .. i)
		icon:Show(item ~= nil)
		if item then icon:SetSprite(item:GetIcon()) end
	end
	G.Find(wnd, "Gains"):SetText(m.gains or "")
	self:DrawReplies()
	-- Taller by the answers, from where the window is.
	local n = math.min(#self.replies, REPLIES)
	local l, t, r = wnd:GetAnchorOffsets()
	wnd:SetAnchorOffsets(l, t, r, t + BASE + n * (ROW + 2) + (n > 0 and 6 or 0))
	self:Type()
	if self.typed < #m.text then self.timerType = ApolloTimer.Create(0.05, true, "Type", self) end
end

function C:DrawReplies()
	for i = 1, REPLIES do
		local r, btn = self.replies[i], G.Find(self.wndWin, "Reply" .. i)
		btn:Show(r ~= nil)
		if r then
			local picked = self.picked and r:GetRewardId() == self.picked
			G.Find(btn, "Label"):SetText(picked and string.format(L.CommTake, r:GetText()) or r:GetText())
			G.Find(btn, "Label"):SetTextColor(picked and E:Theme().accent or E:Theme().text)
		end
	end
end

-- An answer: picked and sent at once, except a reward choice when handing in: the first click picks it ("Take: ..."),
-- the second sends it.
function C:Reply(i)
	local r = self.replies and self.replies[i]
	if not r then return end
	local id = r:GetRewardId()
	if id and id ~= 0 and id ~= self.picked then
		self.picked = id
		return self:DrawReplies()
	end
	r:Select()
end

function C:Type()
	local m = self.msg
	if not m then return end
	local cps = Cfg().typing or 0
	self.typed = cps > 0 and math.min(#m.text, self.typed + math.max(1, math.floor(cps * 0.05 + 0.5))) or #m.text
	G.Find(self.wndWin, "Text"):SetAML(Aml(C.Typed(m.text, self.typed), E:Theme().text))
	if self.typed >= #m.text then
		if self.timerType then self.timerType:Stop() self.timerType = nil end
		if not m.vo then self:StopTalking() end
	end
end

function C:StopTalking()
	if self.wndWin and self.wndWin:IsValid() then G.Find(self.wndWin, "Portrait"):StopTalkSequence() end
end

function C:HideMsg()
	self.msg = nil
	if self.timerType then self.timerType:Stop() self.timerType = nil end
	if self.timerEnd then self.timerEnd:Stop() self.timerEnd = nil end
	self:StopTalking()
	self.wndWin:SetOpacity(0, 4)
	self.timerFade = ApolloTimer.Create(0.4, false, "OnFaded", self)
end

function C:OnFaded()
	if not self.msg then self.wndWin:Show(false, true) end
end

-- A talking head: its own time on screen, its voice if it has one, a line in chat.
function C:Spam(m)
	self.idSpam = m.id
	self:SetState("spam")
	local layout = CommunicatorLib.GetMessageLayoutForSpam(m.id)
	local fnVO = CommunicatorLib.PlaySpamVO or CommunicatorLib.PlaySpamVo
	m.vo = fnVO and fnVO(m.id) or false
	Play(m.vo and "PlayUIDatachronSpam" or "PlayUIDatachronSpamNoVO")
	Chat_PostDatachronMsg(m.creature, m.text)
	self:ShowMsg(m)
	-- fDuration is 0 for most rows (seen in the client): then the stock time; and never shorter than the typing
	-- plus a few seconds to read the end.
	local dur, cps = layout and layout.fDuration or 0, Cfg().typing or 0
	dur = math.max(dur > 0 and dur or SPAM_TIME, (cps > 0 and #m.text / cps or 0) + 3)
	self.timerEnd = ApolloTimer.Create(dur, false, "SpamDone", self)
end

function C:SpamDone()
	if self.state ~= "spam" then return end
	self:HideMsg()
	CommunicatorLib.QueueNextCall(self.idSpam)
	self.state = nil
	self:Next()
end

-- Events -------------------------------------------------------------------------------------------------------------

function C:OnCommunicator_ShowQuestMsg(idMsg, idCreature, queSource)
	if self.state == "dialog" or (self.state == "incoming" and self.caller == idCreature) then return end
	if queSource and queSource:GetState() == Quest.QuestState_Achieved then return end
	-- A talking head gives way to the call; it is not heard again (nor does its chain go on, as with the stock one).
	if self.state == "spam" then self:HideMsg() end
	self.caller = idCreature
	self:SetState("incoming")
end

function C:OnCommunicator_EndIncoming()
	if self.state ~= "incoming" then return end
	self.state = nil
	if #C.Pending() > 0 then self:SetState("missed") end
	self:Next()
end

function C:OnMissedDone()
	if self.state == "missed" then self.state = nil self:Next() end
end

function C:OnCommunicator_ShowSpamMsg(idMsg, idCreature, strText, bPriority)
	if CommunicatorLib.GetPathMissionDelivered(idMsg) then return end
	table.insert(self.spam, bPriority and 1 or #self.spam + 1, { id = idMsg, creature = idCreature, text = strText or "" })
	if self.state == "spam" then G.Find(self.wndWin, "Queue"):SetText(string.format(L.CommQueued, #self.spam)) end
	self:Next()
end

function C:OnCommunicator_SpamVOEnded()
	if self.msg then self.msg.vo = false end
	if self.state == "spam" then self:StopTalking() end
end

-- What a quest gives: item rewards (icons) and the rest as one line (XP, money, reputation, tradeskill). The choices
-- are left out when handing in: they are the answers then.
-- ponytail: account items and currencies are not shown; add them if a call ever offers one.
function C.Rewards(q, bChoices)
	local items, gains = {}, {}
	local xp = q.CalcRewardXP and q:CalcRewardXP() or 0
	if xp > 0 then gains[1] = string.format(L.CommXP, xp) end
	local data = q:GetRewardData() or {}
	for _, list in ipairs({ data.arFixedRewards or {}, bChoices and data.arRewardChoices or {} }) do
		for _, r in ipairs(list) do
			local t = r.eType
			if t == Quest.Quest2RewardType_Item and r.itemReward then items[#items + 1] = r.itemReward
			elseif t == Quest.Quest2RewardType_Money then
				local mon = Money.new(r.eCurrencyType)
				mon:SetAmount(r.nAmount or 0)
				gains[#gains + 1] = mon:GetMoneyString()
			elseif t == Quest.Quest2RewardType_Reputation then gains[#gains + 1] = string.format(L.CommRep, r.nAmount or 0, r.strFactionName or "")
			elseif t == Quest.Quest2RewardType_TradeSkillXp then gains[#gains + 1] = string.format(L.CommTradeXP, r.nXP or 0, r.strTradeskill or "")
			elseif t == Quest.Quest2RewardType_GrantTradeskill then gains[#gains + 1] = r.strTradeskill
			end
		end
	end
	return items, table.concat(gains, "   ")
end

-- The stock Dialog window stays shut during a call: its handler skips comm dialogs (and, should the client call the
-- handler it registered rather than the one on the addon, its windows are hidden right after it drew them).
function C:HushDialog()
	local d = Apollo.GetAddon("Dialog")
	if not d then return end
	if not d.eldanHushed then
		local fn = d.OnDialog_ShowState
		d.OnDialog_ShowState = function(dlg, ...)
			if DialogSys.GetCommCreatureId() then return end
			return fn(dlg, ...)
		end
		d.eldanHushed = true
	end
	for _, w in ipairs({ d.wndPlayer, d.wndNpc, d.wndItem }) do if w and w:IsValid() then w:Show(false, true) end end
end

-- A comm call's dialog: the caller's text, the quest's rewards and the answers.
function C:OnDialog_ShowState(eState, queCurr)
	local idCreature = DialogSys.GetCommCreatureId()
	if not idCreature then return end
	self:HushDialog()
	self.timerHush = ApolloTimer.Create(0.05, false, "HushDialog", self)
	local idQuest = queCurr and queCurr:GetId() or 0
	local resp = DialogSys.GetResponses(idQuest)
	if eState == DialogSys.DialogState_Inactive or not resp or #resp == 0 then return self:OnDialog_Close() end
	if self.state == "spam" then self:HideMsg() end
	self:ToggleList(false)
	self:SetState("dialog")
	local cd, text, vo = DialogSys.GetNPCText(idQuest), "", false
	if type(cd) == "string" then text = cd
	elseif cd then
		text = cd:GetText() or ""
		vo = cd:HasVO()
		if vo then cd:PlayVO() end
	end
	local q = idQuest ~= 0 and DialogSys.GetViewableQuest(idQuest)
	local items, gains = {}, ""
	if q then items, gains = C.Rewards(q, eState ~= DialogSys.DialogState_QuestComplete) end
	self:ShowMsg({ creature = idCreature, text = text, rewards = items, gains = gains, replies = resp, vo = vo })
end

function C:OnDialog_Close()
	if self.state ~= "dialog" then return end
	self:HideMsg()
	self.state = nil
	self:Next()
end

function C:OnChangeWorld()
	self.spam = {}
	if self.state == "spam" then self:HideMsg() self.state = nil end
	self:Next()
end

-- The calls pending follow the quest log: at login (QuestInit), after a reload (OnLoad) and as quests change.
function C:OnQuestStateChanged() self:Next() end
C.OnQuestInit = C.OnQuestStateChanged

function C:Options()
	return {
		{ type = "header", label = L.WindowsComm },
		{ type = "range", label = L.CommTyping, path = "windows.comm.typing", min = 0, max = 200, step = 10 },
	}
end

function C:OnLoad(e)
	E, G, L = e, e.Gui, e.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.spam = {}
	self:Build()
	E:On("ThemeChanged", function() self:Build() end)
	E:On("ProfileChanged", function() self:Build() end)
	for _, ev in ipairs({ "Communicator_ShowQuestMsg", "Communicator_EndIncoming", "Communicator_ShowSpamMsg", "Communicator_SpamVOEnded",
		"Dialog_ShowState", "Dialog_Close", "QuestStateChanged", "QuestInit", "ChangeWorld" }) do
		Apollo.RegisterEventHandler(ev, "On" .. ev, self)
	end
	self:Next()
end
