-- Eldan UI group dialogs: what the stock GroupDisplay and RaidFrameReady did besides the frames. Invite,
-- join-request and referral dialogs, the ready check, mentoring, the leave/disband confirm, the group's
-- result messages (in the System channel) and the group menu (loot, join and referral methods, difficulty,
-- convert to raid, ready check, raid tools, leave and disband). Kick and promote are on the player menu.

local D = {}
EldanUI_Group.dialogs = D
local E, G, L

local STRINGS = {
	GroupMenu = "Group", GroupInviteTitle = "Group invitation", GroupInvitedBy = "%s invites you to a group.",
	GroupMember = "%s  (level %d)", GroupLeaderTag = "%s  (level %d, leader)", GroupExpires = "%ds",
	GroupAccept = "Accept", GroupDecline = "Decline", GroupJoinTitle = "Join request",
	GroupJoinWants = "%s asks to join your group.", GroupReferralTitle = "Invite suggestion",
	GroupReferralText = "A member suggests inviting %s.", GroupReadyTitle = "Ready check",
	GroupReadyAsk = "%s asks: are you ready?", GroupReadyYes = "Ready", GroupReadyNo = "Not ready",
	GroupReadyAll = "Ready check: everyone is ready.", GroupReadyResult = "Ready check: %s.",
	GroupReadyNotReady = "not ready: %s", GroupReadyNoAnswer = "no answer: %s", GroupMentorTitle = "Mentoring",
	GroupMentorText = "Pick a member to mentor (you drop to their level).", GroupMentorStop = "Stop mentoring",
	GroupMentorLeft = "Your mentee is out of range: mentoring ends in %d seconds.", GroupClose = "Close",
	GroupLeaveTitle = "Leave group", GroupLeaveText = "Leave the group?", GroupDisbandTitle = "Disband group",
	GroupDisbandText = "Disband the group for everyone?", GroupLeave = "Leave", GroupDisband = "Disband",
	GroupCancel = "Cancel", GroupJoined = "You joined a group.", GroupAdded = "%s joined the group.",
	GroupNewLeader = "%s is now the group leader.", GroupYouLeader = "You are now the group leader.",
	GroupLootRules = "Loot: %s; %s and better: %s; harvesting: %s.",
	GroupFailed = "Group action failed (%s).",
	-- The menu
	GroupReadyCheck = "Ready check", GroupConvertRaid = "Convert to raid", GroupLoot = "Loot",
	GroupThreshold = "Quality for the threshold rule", GroupThresholdRule = "Threshold rule",
	GroupHarvest = "Harvesting", GroupJoinMethod = "Join requests", GroupReferralMethod = "Invite suggestions",
	GroupDifficulty = "Instance difficulty", GroupMyRole = "My role", GroupRaidLeader = "Raid leader options",
	GroupMasterLoot = "Master loot", GroupBag = "Group bag", GroupResetInstances = "Reset instances",
	GroupGoToInstance = "Go to the group's instance", GroupLeaderOnly = "Only the leader can change these.",
	RoleDps = "DPS", RoleTank = "Tank", RoleHealer = "Healer",
	LootFreeForAll = "Free for all", LootRoundRobin = "Round robin", LootNeedBeforeGreed = "Need before greed",
	LootMaster = "Master loot", HarvestFirstTagger = "First to tag", HarvestRoundRobin = "Round robin",
	QualityInferior = "Inferior", QualityAverage = "Average", QualityGood = "Good", QualityExcellent = "Excellent",
	QualitySuperb = "Superb", QualityLegendary = "Legendary", QualityArtifact = "Artifact",
	MethodOpen = "Accept automatically", MethodNeutral = "Ask the leader", MethodClosed = "Refuse",
	DifficultyNormal = "Normal", DifficultyVeteran = "Veteran",
}

-- Result messages by enum name: GroupLib.Result (invites and requests), GroupLib.ActionResult (actions)
-- and GroupLib.RemoveReason (someone else / you). false: nothing to say (another event says it).
local RESULT = {
	Sent = "You invited %s to the group.", Declined = "%s declined your invitation.", Accepted = false,
	NoPermissions = "You don't have permission to do that.", PlayerNotFound = "%s was not found.",
	Grouped = "%s is already in a group.", Pending = "%s already has an invitation pending.",
	ExpiredInviter = "Your invitation to %s expired.", IsInvited = "%s is already invited.",
	ExpiredInvitee = "The group invitation expired.", InvitedYou = false, RealmNotFound = "That realm was not found.",
	Full = "The group is full.", RoleFull = "That role is full.", NoInvitingSelf = "You can't invite yourself.",
	ServerControlled = "This group is run by the server.", GroupNotFound = "That group no longer exists.",
	NotAcceptingRequests = "%s's group isn't taking requests.", Busy = "%s is busy.",
	SentToLeader = "Your request went to the group leader.", LeaderOffline = "The group leader is offline.",
	WrongFaction = "%s is in the other faction.", PrivilegeRestricted = "Your account can't do that.",
	PvPFlagRestriction = "Your PvP flag doesn't allow that.",
}
local ACTION = {
	LeaveFailed = "You couldn't leave the group.", DisbandSuccess = false, DisbandFailed = "The group couldn't be disbanded.",
	KickFailed = "%s couldn't be removed.", PromoteFailed = "%s couldn't be made leader.",
	FlagsFailed = "The group settings couldn't be changed.", MemberFlagsFailed = "That member's settings couldn't be changed.",
	ChangeSettingsFailed = "The group settings couldn't be changed.", InvalidGroup = "That group no longer exists.",
	ReadyCheckFailed = "A ready check can't be started right now.", MarkingNotPermitted = "You can't place markers in this group.",
	InvalidMarkIndex = "That marker can't be placed.", InvalidMarkTarget = "That can't be marked.",
	MentoringSelf = "You can't mentor yourself.", MentoringNotAllowed = "Mentoring isn't allowed here.",
	MentoringInCombat = "You can't start mentoring in combat.", MentoringLowestLevel = "You can only mentor a lower-level member.",
	AlreadyInGroupInstance = "You are already in the group's instance.",
}
local REMOVED = {
	Kicked = { "%s was removed from the group.", "You were removed from the group." },
	VoteKicked = { "%s was voted out of the group.", "You were voted out of the group." },
	Left = { "%s left the group.", "You left the group." },
	Disconnected = { "%s was disconnected.", "You were disconnected from the group." },
	Disband = { "The group was disbanded.", "The group was disbanded." },
	RemovedByServer = { "%s was removed by the server.", "The server removed you from the group." },
	RemovedByServerForPvPFlag = { "%s was removed for their PvP flag.", "You were removed from the group for your PvP flag." },
}

local function NameOf(tEnum, value)
	for k, v in pairs(tEnum or {}) do if v == value then return k end end
	return tostring(value)
end

local function Say(str)
	ChatSystemLib.PostOnChannel(ChatSystemLib.ChatChannel_System, str, "")
end

local function SayResult(tTexts, strName, value, tEnum)
	local key = NameOf(tEnum, value)
	local text = tTexts[key]
	if text == false then return end
	if text == nil then
		if key:find("Success$") or key:find("NoAction$") then return end
		text = string.format(L.GroupFailed, key)
	end
	Say(string.format(text, strName or ""))
end

-- A popup: a title, lines of text and a row (or rows of three) of buttons. Each button closes the popup and
-- runs its function. nSeconds: a countdown; bAutoClose closes it at zero.
function D:Popup(key, title, lines, buttons, nSeconds, bAutoClose)
	self:Close(key)
	local theme = E:Theme()
	local nRows = math.ceil(#buttons / 3)
	local h = 34 + #lines * 18 + nRows * 32 + 8
	local children = {
		G.Text("Title", { 0, 0, 1, 0, 10, 4, -40, 26 }, title, { font = E.Media.fontHeader, color = theme.title }),
		G.Text("Timer", { 1, 0, 1, 0, -40, 4, -10, 26 }, "", { right = true, color = theme.textDim }),
	}
	for i, line in ipairs(lines) do
		children[#children + 1] = G.Text("Line" .. i, { 0, 0, 1, 0, 12, 30 + (i - 1) * 18, -12, 48 + (i - 1) * 18 }, line, { color = theme.text })
	end
	for i, b in ipairs(buttons) do
		local row, col = math.floor((i - 1) / 3), (i - 1) % 3
		local nInRow = math.min(3, #buttons - row * 3)
		local bw = math.floor((316 - (nInRow - 1) * 8) / nInRow)
		local x, y = 12 + col * (bw + 8), 34 + #lines * 18 + row * 32
		children[#children + 1] = G.Button("Button" .. i, { 0, 0, 0, 0, x, y, x + bw, y + 26 }, b[1], theme, function()
			self:Close(key)
			b[2]()
		end)
	end
	local nOpen = 0
	for _ in pairs(self.popups) do nOpen = nOpen + 1 end
	local top = 160 + nOpen * 24
	local wnd = G.Create(G.Window("EldanGroupPopup_" .. key, { 0.5, 0, 0.5, 0, -170, top, 170, top + h }, theme, children), nil)
	self.popups[key] = { wnd = wnd, timer = G.Find(wnd, "Timer"), ends = nSeconds and GameLib.GetGameTime() + nSeconds, autoClose = bAutoClose }
	self:OnTick()
end

function D:Close(key)
	local p = self.popups[key]
	if p and p.wnd:IsValid() then p.wnd:Destroy() end
	self.popups[key] = nil
end

function D:OnTick()
	local now = GameLib.GetGameTime()
	for key, p in pairs(self.popups) do
		if p.ends then
			local n = math.max(0, math.ceil(p.ends - now))
			p.timer:SetText(string.format(L.GroupExpires, n))
			if n == 0 and p.autoClose then self:Close(key) end
		end
	end
	if self.ready and now >= self.ready.ends then self:FinishReadyCheck() end
end

-- Invites, join requests and referrals.
function D:OnGroupInvited(strName)
	local lines = { string.format(L.GroupInvitedBy, strName or "") }
	for _, m in ipairs(GroupLib.GetInvite() or {}) do
		lines[#lines + 1] = string.format(m.bIsLeader and L.GroupLeaderTag or L.GroupMember, m.strCharacterName or "", m.nLevel or 0)
	end
	if Sound.PlayUISocialPartyInviteSent then Sound.Play(Sound.PlayUISocialPartyInviteSent) end
	-- The client never expires an invite itself: the server's ExpiredInvitee closes it (30 s, as the stock one shows).
	self:Popup("invite", L.GroupInviteTitle, lines, {
		{ L.GroupAccept, function() GroupLib.AcceptInvite() end },
		{ L.GroupDecline, function() GroupLib.DeclineInvite() end },
	}, 30)
end

function D:OnGroupJoinRequest(strName)
	self:Popup("request", L.GroupJoinTitle, { string.format(L.GroupJoinWants, strName or "") }, {
		{ L.GroupAccept, function() GroupLib.AcceptRequest() end },
		{ L.GroupDecline, function() GroupLib.DenyRequest() end },
	}, 30)
end

function D:OnGroupReferral(_, strTarget)
	self:Popup("request", L.GroupReferralTitle, { string.format(L.GroupReferralText, strTarget or "") }, {
		{ L.GroupAccept, function() GroupLib.AcceptRequest() end },
		{ L.GroupDecline, function() GroupLib.DenyRequest() end },
	}, 30)
end

function D:OnInviteClosed() self:Close("invite") end

function D:OnGroupInviteResult(strName, eResult)
	if eResult == GroupLib.Result.ExpiredInvitee then self:Close("invite") end
	SayResult(RESULT, strName, eResult, GroupLib.Result)
end

function D:OnGroupRequestResult(strName, eResult)
	SayResult(RESULT, strName, eResult, GroupLib.Result)
end

function D:OnGroupOperationResult(strName, eResult)
	SayResult(ACTION, strName, eResult, GroupLib.ActionResult)
end

function D:OnGroupJoin()
	self:Close("invite")
	Say(L.GroupJoined)
end

function D:OnGroupAdd(strName) Say(string.format(L.GroupAdded, strName or "")) end

function D:OnGroupRemove(strName, eReason)
	local t = REMOVED[NameOf(GroupLib.RemoveReason, eReason)]
	if t then Say(string.format(t[1], strName or "")) end
end

function D:OnGroupLeft(eReason)
	local t = REMOVED[NameOf(GroupLib.RemoveReason, eReason)]
	if t then Say(t[2]) end
	for _, key in ipairs({ "ready", "menu", "mentor", "confirm" }) do self:Close(key) end
	self.ready = nil
end

function D:OnGroupMemberPromoted(strName, bSelf)
	Say(bSelf and L.GroupYouLeader or string.format(L.GroupNewLeader, strName or ""))
end

local function Label(prefix, tEnum, value) return L[prefix .. NameOf(tEnum, value)] or NameOf(tEnum, value) end

function D:OnGroupLootRulesChanged()
	local r = GroupLib.GetLootRules()
	if not r then return end
	Say(string.format(L.GroupLootRules, Label("Loot", GroupLib.LootRule, r.eNormalRule),
		Label("Quality", GroupLib.LootThreshold, r.eThresholdQuality), Label("Loot", GroupLib.LootRule, r.eThresholdRule),
		Label("Harvest", GroupLib.HarvestLootRule, r.eHarvestRule)))
end

-- The ready check: a popup for 14 seconds, the answers on the frames, a summary when all have answered or
-- after 16 seconds (the stock RaidFrameReady's timings).
function D:OnGroupReadyCheck(nMemberIdx, strMessage)
	local m = GroupLib.GetGroupMember(nMemberIdx)
	local strFrom = m and m.strCharacterName or ""
	self.ready = { ends = GameLib.GetGameTime() + 16 }
	local me = GameLib.GetPlayerUnit()
	-- Whoever starts the check is ready.
	if me and strFrom == me:GetName() then GroupLib.SetReady(true) return end
	local lines = { string.format(L.GroupReadyAsk, strFrom) }
	if strMessage and strMessage ~= "" then lines[2] = strMessage end
	if Sound.PlayUIReadyCheck then Sound.Play(Sound.PlayUIReadyCheck) end
	self:Popup("ready", L.GroupReadyTitle, lines, {
		{ L.GroupReadyYes, function() GroupLib.SetReady(true) end },
		{ L.GroupReadyNo, function() GroupLib.SetReady(false) end },
	}, 14, true)
end

function D:CheckReadyDone()
	if not self.ready then return end
	for i = 1, GroupLib.GetMemberCount() do
		local m = GroupLib.GetGroupMember(i)
		if m and m.bIsOnline and not m.bHasSetReady then return end
	end
	self:FinishReadyCheck()
end

function D:FinishReadyCheck()
	self.ready = nil
	self:Close("ready")
	local tNot, tNone = {}, {}
	for i = 1, GroupLib.GetMemberCount() do
		local m = GroupLib.GetGroupMember(i)
		if m and m.bIsOnline then
			if not m.bHasSetReady then tNone[#tNone + 1] = m.strCharacterName
			elseif not m.bReady then tNot[#tNot + 1] = m.strCharacterName end
		end
	end
	if #tNot == 0 and #tNone == 0 then Say(L.GroupReadyAll) return end
	local parts = {}
	if #tNot > 0 then parts[1] = string.format(L.GroupReadyNotReady, table.concat(tNot, ", ")) end
	if #tNone > 0 then parts[#parts + 1] = string.format(L.GroupReadyNoAnswer, table.concat(tNone, ", ")) end
	Say(string.format(L.GroupReadyResult, table.concat(parts, "; ")))
end

-- Mentoring: the client sends the members one can mentor.
function D:OnGroupMentor(tMemberList, bCurrentlyMentoring, bUpdateOnly)
	if bUpdateOnly and not self.popups.mentor then return end
	local buttons = {}
	for _, t in ipairs(tMemberList or {}) do
		local unit = t.unitMentee
		local info = t.tMemberInfo or {}
		buttons[#buttons + 1] = { string.format(L.GroupMember, info.strCharacterName or "", info.nLevel or 0),
			function() GroupLib.AcceptMentoring(unit) end }
	end
	if bCurrentlyMentoring then buttons[#buttons + 1] = { L.GroupMentorStop, function() GroupLib.CancelMentoring() end } end
	buttons[#buttons + 1] = { L.GroupClose, function() GroupLib.CloseMentoringDialog() end }
	self:Popup("mentor", L.GroupMentorTitle, { L.GroupMentorText }, buttons)
end

function D:OnGroupMentorLeftAOI(nSeconds, bClearUI)
	if bClearUI then self:Close("mentor") return end
	Say(string.format(L.GroupMentorLeft, math.floor(nSeconds or 0)))
end

-- nType 1: leave, 0: disband (as the stock options menu and the player menu fire it).
function D:OnShowConfirmLeaveDisband(nType)
	if nType == 0 then
		self:Popup("confirm", L.GroupDisbandTitle, { L.GroupDisbandText }, {
			{ L.GroupDisband, function() GroupLib.DisbandGroup("") end }, { L.GroupCancel, function() end } })
	else
		self:Popup("confirm", L.GroupLeaveTitle, { L.GroupLeaveText }, {
			{ L.GroupLeave, function() GroupLib.LeaveGroup("") end }, { L.GroupCancel, function() end } })
	end
end

-- The group menu, opened from the button above the frames.
local function EnumValues(tEnum, prefix, order)
	local t = {}
	for _, k in ipairs(order) do if tEnum[k] then t[#t + 1] = { tEnum[k], L[prefix .. k] or k } end end
	return t
end

local function MyIndex()
	local me = GameLib.GetPlayerUnit()
	for i = 1, GroupLib.GetMemberCount() do
		local m = GroupLib.GetGroupMember(i)
		if m and me and m.strCharacterName == me:GetName() then return i, m end
	end
end

function D:ToggleMenu()
	if self.popups.menu then self:Close("menu") return end
	if not GroupLib.InGroup() then return end
	local theme = E:Theme()
	local bLeader, bRaid = GroupLib.AmILeader(), GroupLib.InRaid()
	local nIdx, me = MyIndex()
	local rules = GroupLib.GetLootRules() or {}
	local y, children = 32, {
		G.Text("Title", { 0, 0, 1, 0, 10, 4, -10, 26 }, L.GroupMenu, { font = E.Media.fontHeader, color = theme.title }),
	}
	local function Add(spec, h) spec.anchor = { 0, 0, 1, 0, 12, y, -12, y + (h or 26) } children[#children + 1] = spec y = y + (h or 26) + 4 end
	local function Btn(name, label, fn) Add(G.Button(name, nil, label, theme, function() self:Close("menu") fn() end)) end
	local function SetRules(k, v)
		local r = GroupLib.GetLootRules()
		r[k] = v
		GroupLib.SetLootRules(r.eNormalRule, r.eThresholdRule, r.eThresholdQuality, r.eHarvestRule)
	end
	if nIdx then
		local role = me.bTank and "Tank" or me.bHealer and "Healer" or "DPS"
		Add(G.Cycle("Role", nil, L.GroupMyRole, theme, role, { { "DPS", L.RoleDps }, { "Tank", L.RoleTank }, { "Healer", L.RoleHealer } }, function(v)
			GroupLib["SetRole" .. v](nIdx, true)
		end))
	end
	if bLeader or (me and me.bRaidAssistant) then Btn("Ready", L.GroupReadyCheck, function() GroupLib.ReadyCheck("") end) end
	if bLeader then
		local lootOrder = { "FreeForAll", "RoundRobin", "NeedBeforeGreed", "Master" }
		Add(G.Cycle("Loot", nil, L.GroupLoot, theme, rules.eNormalRule, EnumValues(GroupLib.LootRule, "Loot", lootOrder), function(v) SetRules("eNormalRule", v) end))
		Add(G.Cycle("Threshold", nil, L.GroupThreshold, theme, rules.eThresholdQuality, EnumValues(GroupLib.LootThreshold, "Quality",
			{ "Inferior", "Average", "Good", "Excellent", "Superb", "Legendary", "Artifact" }), function(v) SetRules("eThresholdQuality", v) end))
		Add(G.Cycle("ThresholdRule", nil, L.GroupThresholdRule, theme, rules.eThresholdRule, EnumValues(GroupLib.LootRule, "Loot", lootOrder), function(v) SetRules("eThresholdRule", v) end))
		Add(G.Cycle("Harvest", nil, L.GroupHarvest, theme, rules.eHarvestRule, EnumValues(GroupLib.HarvestLootRule, "Harvest", { "RoundRobin", "FirstTagger" }), function(v) SetRules("eHarvestRule", v) end))
		local methods = EnumValues(GroupLib.InvitationMethod, "Method", { "Open", "Neutral", "Closed" })
		Add(G.Cycle("JoinMethod", nil, L.GroupJoinMethod, theme, GroupLib.GetJoinRequestMethod(), methods, function(v) GroupLib.SetJoinRequestMethod(v) end))
		Add(G.Cycle("ReferralMethod", nil, L.GroupReferralMethod, theme, GroupLib.GetReferralMethod(), methods, function(v) GroupLib.SetReferralMethod(v) end))
		if not GroupLib.InInstance() then
			Add(G.Cycle("Difficulty", nil, L.GroupDifficulty, theme, GroupLib.GetInstanceDifficulty(),
				EnumValues(GroupLib.Difficulty, "Difficulty", { "Normal", "Veteran" }), function(v) GroupLib.SetInstanceDifficulty(v) end))
		end
		if not bRaid then Btn("Raid", L.GroupConvertRaid, function() GroupLib.ConvertToRaid() end) end
		if bRaid then Btn("RaidLeader", L.GroupRaidLeader, function() Event_FireGenericEvent("GenericEvent_Raid_ToggleLeaderOptions", true) end) end
		Btn("Reset", L.GroupResetInstances, function() ChatSystemLib.Command("/resetinstances") end)
	end
	if bRaid then Btn("MasterLoot", L.GroupMasterLoot, function() Event_FireGenericEvent("GenericEvent_Raid_ToggleMasterLoot", true) end) end
	Btn("Bag", L.GroupBag, function() Event_FireGenericEvent("GenericEvent_ToggleGroupBag") end)
	if GroupLib.CanGotoGroupInstance() then Btn("GoTo", L.GroupGoToInstance, function() GroupLib.GotoGroupInstance() end) end
	Btn("Leave", L.GroupLeave, function() self:OnShowConfirmLeaveDisband(1) end)
	if bLeader and not GroupLib.InInstance() then Btn("Disband", L.GroupDisband, function() self:OnShowConfirmLeaveDisband(0) end) end
	Btn("Close", L.GroupClose, function() end)
	local wnd = G.Create(G.Window("EldanGroupMenu", { 0.5, 0, 0.5, 0, -190, 140, 190, 140 + y + 6 }, theme, children), nil)
	self.popups.menu = { wnd = wnd }
end

local EVENTS = {
	Group_Invited = "OnGroupInvited", Group_JoinRequest = "OnGroupJoinRequest", Group_Referral = "OnGroupReferral",
	Group_AcceptInvite = "OnInviteClosed", Group_DeclineInvite = "OnInviteClosed", Group_Invite_Result = "OnGroupInviteResult",
	Group_Request_Result = "OnGroupRequestResult", Group_Operation_Result = "OnGroupOperationResult", Group_Join = "OnGroupJoin",
	Group_Add = "OnGroupAdd", Group_Remove = "OnGroupRemove", Group_Left = "OnGroupLeft", Group_MemberPromoted = "OnGroupMemberPromoted",
	Group_LootRulesChanged = "OnGroupLootRulesChanged", Group_ReadyCheck = "OnGroupReadyCheck", Group_MemberFlagsChanged = "CheckReadyDone",
	Group_Mentor = "OnGroupMentor", Group_MentorLeftAOI = "OnGroupMentorLeftAOI",
	GenericEvent_ShowConfirmLeaveDisband = "OnShowConfirmLeaveDisband",
}

function D:OnLoad(tE)
	E, G, L = tE, tE.Gui, tE.L
	for k, v in pairs(STRINGS) do if rawget(L, k) == nil then rawset(L, k, v) end end
	self.popups = {}
	for ev, fn in pairs(EVENTS) do
		-- Each handler is guarded: an error in one dialog never stops the others.
		self["Ev" .. fn .. ev] = function(_, ...)
			local ok, err = pcall(self[fn], self, ...)
			if not ok then E:Print("Eldan UI error (" .. ev .. "): " .. tostring(err)) end
		end
		Apollo.RegisterEventHandler(ev, "Ev" .. fn .. ev, self)
	end
	self.timer = ApolloTimer.Create(0.5, true, "OnTick", self)
	-- /readycheck [message] starts one, as the stock RaidFrameReady's command did.
	Apollo.RegisterSlashCommand("readycheck", "OnReadyCheckCommand", self)
end

function D:OnReadyCheckCommand(_, strMessage) GroupLib.ReadyCheck(strMessage or "") end
