-- The communicator (EldanUI_Windows/Communicator.lua) against the guide test's stub client (run after
-- tests/guide_window.lua): talking heads queue and type out, a call rings, is answered, opens a comm dialog with its
-- rewards and answers (the stock Dialog stays shut), is missed and then pending, the calls pending list calls and
-- ignores, and a world change drops the queued talking heads.
local E, G = EldanUI_Shared, EldanUI_Shared.Gui
local fired, called, chat = {}, {}, {}
local function Did(s) return called[s] or 0 end
local function Count(s) local n = 0 for _, f in ipairs(fired) do if f == s then n = n + 1 end end return n end
Event_FireGenericEvent = function(s) fired[#fired + 1] = s end
local timers = {}
ApolloTimer = { Create = function(n, _, fn) timers[fn] = n return { Stop = function() end } end }
Chat_PostDatachronMsg = function(id, s) chat[#chat + 1] = s end
Creature_GetName = function(id) return "Caller" .. id end
local function Q(id, state) return { id = id, state = state, GetId = function(self) return self.id end, GetState = function(self) return self.state end,
	GetTitle = function(self) return "Quest " .. self.id end, ToggleIgnored = function(self) self.state = 9 end } end
local callbacks = {}
Quest = { QuestState_Achieved = 2, QuestState_Mentioned = 5, Quest2RewardType_Item = 1, Quest2RewardType_Reputation = 2, Quest2RewardType_Money = 3,
	GetCallbackList = function() return callbacks end }
Money = { new = function(e) return { SetAmount = function(self, n) self.n = n end, GetMoneyString = function(self) return self.n .. "c" end } end }
local function Lib(name) return function(...) called[name] = (called[name] or 0) + 1 end end
CommunicatorLib = { CallbackLastContact = Lib("Callback"), IgnoreCallback = Lib("Ignore"), QueueNextCall = Lib("Next"), CallContact = Lib("CallContact"),
	GetPathMissionDelivered = function(id) return id == 99 end, GetMessageLayoutForSpam = function(id) return { fDuration = id == 1 and 0 or 5 } end,
	PlaySpamVO = function() return false end }
local item = function(n) return { GetIcon = function() return "Icon" .. n end } end
local npcText = { GetText = function() return "Help us, cadet!" end, HasVO = function() return true end, PlayVO = Lib("VO") }
local function Resp(text, idReward) return { GetText = function() return text end, GetRewardId = function() return idReward end, Select = Lib(text) } end
local responses = { Resp("Accept", 0), Resp("Goodbye", 0) }
local commCreature = 7
DialogSys = { DialogState_Inactive = 0, DialogState_QuestAccept = 2, DialogState_QuestComplete = 3, End = Lib("End"),
	GetCommCreatureId = function() return commCreature end, GetResponses = function() return responses end, GetNPCText = function() return npcText end,
	GetViewableQuest = function() return { CalcRewardXP = function() return 1200 end, GetRewardData = function() return {
		arFixedRewards = { { eType = 1, itemReward = item(1) }, { eType = 2, nAmount = 250, strFactionName = "Exiles" }, { eType = 3, nAmount = 4500 } },
		arRewardChoices = { { eType = 1, itemReward = item(2) } } } end } end }
-- The stock Dialog addon: counts the times it would draw, and its response window.
local stockDraws = 0
local stock = { wndPlayer = { IsValid = function() return true end, Show = function(self, b) self.shown = b end } }
stock.OnDialog_ShowState = function() stockDraws = stockDraws + 1 end
Apollo.GetAddon = function(s) return s == "Dialog" and stock or nil end
E.db.profile.windows = { comm = { typing = 80 } }
for _, lib in ipairs({ "CommunicatorLib", "DialogSys", "Quest", "Money" }) do package.loaded[lib] = true end
EldanUI_Windows = { parts = {} }
dofile("EldanUI_Windows/Communicator.lua")
local C = EldanUI_Windows.parts[1]
C:OnLoad(E)
-- Capture what the window shows.
local function Hook()
	local text = G.Find(C.wndWin, "Text")
	text.SetAML = function(self, s) self.aml = s end
	for _, w in ipairs({ C.wndBar, C.wndWin }) do w.Show = function(self, b) self.shown = b end end
	C.wndBar.GetAnchorPoints = function() return 1, 1, 1, 1 end
	C.wndBar.GetAnchorOffsets = function() return -300, -100, -8, -76 end
	C.wndWin.GetAnchorOffsets = function() return -260, 110, 260, 278 end
	C.wndWin.SetAnchorOffsets = function(self, l, t, r, b) self.height = b - t end
	for i = 1, 8 do G.Find(C.wndWin, "Reward" .. i).Show = function(self, b) self.shown = b end end
	for i = 1, 6 do
		local btn = G.Find(C.wndWin, "Reply" .. i)
		btn.Show = function(self, b) self.shown = b end
		G.Find(btn, "Label").SetText = function(self, t) self.text = t end
	end
	return text
end
local text = Hook()
local function TypeAll() for _ = 1, 100 do C:Type() end end

-- Typing never cuts a letter in half.
assert(C.Typed("h\195\169llo", 2) == "h" and C.Typed("h\195\169llo", 3) == "h\195\169" and C.Typed("abc", 9) == "abc", "typed by letters")

-- Talking heads: shown one by one, a priority one first, typed out, escaped, posted to chat.
C:OnCommunicator_ShowSpamMsg(99, 1, "path mission", false)
assert(C.state == nil, "a path mission's call is skipped")
C:OnCommunicator_ShowSpamMsg(1, 1, "Hello <there> & you", false)
assert(C.state == "spam" and C.wndWin.shown and chat[1] == "Hello <there> & you", "a talking head shows and goes to chat")
assert(timers.SpamDone == 9.5, "a row with no time of its own gets the stock 9.5 s")
assert(not text.aml:find("you"), "typed out, not all at once: " .. text.aml)
TypeAll()
assert(text.aml:find("Hello &lt;there&gt; &amp; you", 1, true), "all typed, escaped: " .. text.aml)
C:OnCommunicator_ShowSpamMsg(2, 2, "second", false)
C:OnCommunicator_ShowSpamMsg(3, 3, "urgent", true)
assert(C.spam[1].id == 3 and C.spam[2].id == 2, "priority first")
C:Ignore()
assert(Did("Next") == 1 and C.state == "spam" and C.msg.text == "urgent", "closing one plays the next")

-- A call rings over a talking head, is answered and becomes a comm dialog with the quest's items.
C:OnCommunicator_ShowQuestMsg(10, 7, Q(500, 1))
assert(C.state == "incoming" and Count("DatachronCallIncoming") == 1 and C.wndBar.shown and not C.msg, "a call rings on the bar")
C:OnCommunicator_ShowQuestMsg(11, 8, Q(501, Quest.QuestState_Achieved))
assert(C.caller == 7, "a call for a quest ready to hand in does not ring")
C:Answer()
assert(Did("Callback") == 1, "answer rings the caller back")
C:OnDialog_ShowState(DialogSys.DialogState_QuestAccept, Q(500, 1))
assert(C.state == "dialog" and not C.wndBar.shown and Did("VO") == 1, "the dialog shows in the window")
assert(#C.rewards == 2 and G.Find(C.wndWin, "Reward2").shown and not G.Find(C.wndWin, "Reward3").shown, "fixed and choice items")
assert(C.msg.gains == "1200 XP   +250 Exiles   4500c", "XP, reputation and money: " .. C.msg.gains)
assert(G.Find(C.wndWin, "Reply2").shown and not G.Find(C.wndWin, "Reply3").shown and C.wndWin.height == 168 + 2 * 26 + 6, "two answers, window taller")
assert(stock.wndPlayer.shown == false, "the stock Dialog's window is shut")
stock:OnDialog_ShowState()
assert(stockDraws == 0, "the stock Dialog skips a call")
commCreature = nil stock:OnDialog_ShowState() commCreature = 7
assert(stockDraws == 1, "but draws a face-to-face talk")
C:Reply(1)
assert(Did("Accept") == 1, "an answer is sent at once")
responses = { Resp("Sword", 5), Resp("Shield", 6) }
C:OnDialog_ShowState(DialogSys.DialogState_QuestComplete, Q(500, 1))
assert(#C.rewards == 1, "no choices when handing in")
C:Reply(1)
assert(Did("Sword") == 0 and G.Find(G.Find(C.wndWin, "Reply1"), "Label").text == "Take: Sword", "a reward choice is picked first")
C:Reply(2) C:Reply(2)
assert(Did("Shield") == 1 and Did("Sword") == 0, "then sent")
responses = { Resp("Goodbye", 0) }
C:OnCommunicator_ShowSpamMsg(4, 4, "later", false)
assert(C.state == "dialog", "a talking head waits for the dialog")
C:Ignore()
assert(Did("End") == 1, "closing the window ends the dialog")
C:OnDialog_Close()
assert(C.state == "spam" and C.msg.text == "second", "then the talking heads go on")
C:Ignore() C:Ignore()
assert(C.state == nil and not C.wndBar.shown, "nothing left: the bar hides")

-- A missed call, then the calls pending list: Call and Ignore.
callbacks = { Q(600, Quest.QuestState_Mentioned), Q(601, 1) }
C:OnCommunicator_ShowQuestMsg(12, 9, Q(600, 1))
C:OnCommunicator_EndIncoming()
assert(C.state == "missed" and Count("DatachronCallMissed") == 1, "a missed call")
C:Answer()
assert(C.state == "pending" and C.wndList, "the bar opens the calls pending")
local row = G.Find(C.wndList, "Row1")
assert(row and not G.Find(C.wndList, "Row2"), "one call pending (the other quest is not Mentioned)")
callbacks[1]:ToggleIgnored()
C:OnQuestStateChanged()
assert(C.state == nil and not C.wndList, "ignored: nothing pending")

-- Ignore on the bar declines a ringing call.
C:OnCommunicator_ShowQuestMsg(13, 9, Q(602, 1))
C:Ignore()
assert(Did("Ignore") == 1 and C.state == nil, "ignore declines")

-- A world change drops the talking heads still waiting.
C:OnCommunicator_ShowSpamMsg(5, 5, "one", false)
C:OnCommunicator_ShowSpamMsg(6, 6, "two", false)
C:OnChangeWorld()
assert(C.state == nil and #C.spam == 0, "world change clears the queue")
-- A long talking head stays until typed and read.
C:OnCommunicator_ShowSpamMsg(7, 1, string.rep("x", 800), false)
assert(C.state == "spam" and timers.SpamDone == 800 / 80 + 3, "a long text stays until typed and read: " .. timers.SpamDone)
C:Ignore()
-- At login the calls pending show on the bar.
callbacks = { Q(700, Quest.QuestState_Mentioned) }
C:OnQuestInit()
assert(C.state == "pending" and C.wndBar.shown, "calls pending at login")
print("communicator tests passed")
