-- Eldan UI communicator: our Datachron (the call bar) and CommDisplay (the window callers talk in). Replaces Datachron
-- and CommDisplay. The player's answers to a comm call (accept, complete, goodbye) stay in the stock Dialog window.
--
-- The call bar shows only when there is a call: incoming (Answer rings the caller back, Ignore declines), missed, or
-- calls pending (the quests a missed or ignored call left Mentioned; click the bar for the list, each with Call and
-- Ignore). The window shows talking heads (queued, each for its own time, also posted to chat) and comm dialogs:
-- the caller's portrait talking, their name, the text typed out, the quest's item rewards. It fades out at the end.
-- Fires DatachronCallIncoming, DatachronCallMissed and DatachronCallCleared as the stock bar did (HUDAlerts' pulse).

require "CommunicatorLib"
require "DialogSys"
require "Quest"

local W = EldanUI_Windows
local C = { key = "comm", defaults = { typing = 80 } }
W.parts[#W.parts + 1] = C
local E, G, L

local STRINGS = {
	WindowsComm = "Communicator", CommBar = "Datachron", CommWindow = "Communicator", CommMissed = "Missed call",
	CommPending = "Calls pending", CommAnswer = "Answer", CommIgnore = "Ignore", CommCall = "Call", CommQueued = "+%d",
	CommCalls = "Calls", CommTyping = "Typing speed (characters a second; 0: all at once)",
	CommBarTip = "Click: the calls you missed or ignored.",
}

local BAR_H, BAR_W, WIN_W, WIN_H, HEAD, PORTRAIT, ICON, ROW, ROWS = 24, 300, 470, 190, 22, 128, 30, 24, 6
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
	}, { Tooltip = L.CommBarTip }, { small = true })
	bar.on = { MouseButtonUp = function(wnd, wndControl) if wnd == wndControl then self:ToggleList() end end }
	self.wndBar = G.Create(bar, nil)
	E:RegisterMover("datachron", self.wndBar, L.CommBar, BarDefault)

	local x = PORTRAIT + 16
	local kids = {
		G.Text("Name", { 0, 0, 1, 0, 8, 0, -70, HEAD }, "", { color = theme.title }),
		G.Text("Queue", { 1, 0, 1, 0, -66, 0, -28, HEAD }, "", { right = true, color = theme.textDim }),
		G.Button("Close", { 1, 0, 1, 0, -24, 3, -4, HEAD - 3 }, "x", theme, function() self:Ignore() end),
		{ class = "CostumeWindow", name = "Portrait", anchor = { 0, 0, 0, 0, 8, HEAD + 6, 8 + PORTRAIT, HEAD + 6 + PORTRAIT },
			attrs = { Camera = "Portrait", Animated = true, IgnoreMouse = true } },
		{ class = "MLWindow", name = "Text", anchor = { 0, 0, 1, 1, x, HEAD + 6, -8, -ICON - 10 }, attrs = { VScroll = true, IgnoreMouse = false } },
	}
	for i = 1, 8 do
		local l = x + (i - 1) * (ICON + 4)
		local icon = { name = "Reward" .. i, anchor = { 0, 1, 0, 1, l, -ICON - 6, l + ICON, -6 }, attrs = { Picture = true, IgnoreMouse = false, BGColor = "ffffffff" } }
		icon.on = { GenerateTooltip = function(w, wndControl)
			local item = self.rewards and self.rewards[i]
			if w == wndControl and item then Tooltip.GetItemTooltipForm(self, w, item, { bPrimary = true }) end
		end }
		kids[#kids + 1] = icon
	end
	self.wndWin = G.Create(G.Window("EldanCommWindow", { 0.5, 0, 0.5, 0, -WIN_W / 2, 110, WIN_W / 2, 110 + WIN_H }, theme, kids, nil, { header = HEAD }), nil)
	E:RegisterMover("communicator", self.wndWin, L.CommWindow, { 0.5, 0, 0.5, 0, -WIN_W / 2, 110, WIN_W / 2, 110 + WIN_H })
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

-- m: { creature, text, rewards (items), vo (bool) }.
function C:ShowMsg(m)
	self.msg, self.rewards, self.typed = m, m.rewards or {}, 0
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
	self:Type()
	if self.typed < #m.text then self.timerType = ApolloTimer.Create(0.05, true, "Type", self) end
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
	self.timerEnd = ApolloTimer.Create(layout and layout.fDuration or SPAM_TIME, false, "SpamDone", self)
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

-- A comm call's dialog: the caller's text and the quest's item rewards (the choices are made when handing in).
function C:OnDialog_ShowState(eState, queCurr)
	local idCreature = DialogSys.GetCommCreatureId()
	if not idCreature then return end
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
	local items, q = {}, idQuest ~= 0 and DialogSys.GetViewableQuest(idQuest)
	local data = q and q:GetRewardData() or {}
	local lists = { data.arFixedRewards }
	if eState ~= DialogSys.DialogState_QuestComplete then lists[2] = data.arRewardChoices end
	for _, list in ipairs(lists) do
		for _, r in ipairs(list) do
			if r.eType == Quest.Quest2RewardType_Item and r.itemReward then items[#items + 1] = r.itemReward end
		end
	end
	self:ShowMsg({ creature = idCreature, text = text, rewards = items, vo = vo })
end

function C:OnDialog_Close()
	if self.state ~= "dialog" then return end
	self:HideMsg()
	self.state = nil
	self:Next()
end

function C:OnQuestStateChanged()
	if self.state == "pending" or self.state == "missed" or self.wndList then self:Next() end
end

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
		"Dialog_ShowState", "Dialog_Close", "QuestStateChanged" }) do
		Apollo.RegisterEventHandler(ev, "On" .. ev, self)
	end
end
