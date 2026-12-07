-- Eldan UI quests: a compact quest section in the objective tracker (the stock container keeps the path,
-- event and challenge sections) and our own quest log: your quests by episode, the picked quest's text and
-- objectives, and track, share and abandon. Shared quests offered to you get an accept / decline notice.
-- Replaces QuestTracker and QuestLog.

require "Quest"
require "QuestLib"

local W = EldanUI_Windows
local Q = { key = "quests", defaults = { maxTracked = 10 } }
W.parts[#W.parts + 1] = Q
local E, G, L

local STRINGS = {
	QuestsTitle = "Quests", QuestsLog = "Quest log", QuestsCount = "%d / %d", QuestsLevel = "Level %d",
	QuestsTrack = "Track", QuestsUntrack = "Untrack", QuestsShare = "Share", QuestsAbandon = "Abandon",
	QuestsAbandonSure = "Click again to abandon", QuestsNone = "No quests.", QuestsReady = "Ready to turn in",
	QuestsFailed = "Failed", QuestsObjectives = "Objectives", QuestsPick = "Pick a quest on the left.",
	QuestsShared = "%s shares a quest: %s", QuestsAccept = "Accept", QuestsDecline = "Decline",
	QuestsTracker = "Objective tracker", QuestsTrackerTip = "Click a quest to open it in the log; right-click to stop tracking it.",
	QuestsMaxTracked = "Most quests in the tracker", WindowsQuests = "Quests",
}

local WIDTH, HEIGHT, LIST_W, LINE = 640, 520, 230, 18
local SECTION = "EldanUI Quests"
local RED, GREEN = "ffe05050", "ff4ac24a"

local function Cfg() return E.db.profile.windows.quests end

local function Live(quest)
	local e = quest:GetState()
	return e == Quest.QuestState_Accepted or e == Quest.QuestState_Achieved or e == Quest.QuestState_Botched
end

-- Visible objectives: { text, done }. bShort: the short description (for the tracker). The text carries
-- link tags (<text Link="Location:...">), which we drop.
local function Objectives(quest, bShort)
	local list = {}
	for _, o in ipairs(quest:GetVisibleObjectiveData() or {}) do
		local i = o.nIndex or 0
		local nNeed, nDone = o.nNeeded or 0, o.nCompleted or 0
		local str = bShort and quest:GetObjectiveShortDescription(i) or ""
		if str == "" then str = o.strDescription or "" end
		str = str:gsub("<[^>]*>", "")
		if quest:DisplayObjectiveProgressBar(i) and nNeed > 0 then
			str = string.format("%d%%  %s", math.floor(math.min(nDone, nNeed) / nNeed * 100), str)
		elseif nNeed > 1 then
			str = string.format("%d/%d  %s", math.min(nDone, nNeed), nNeed, str)
		end
		list[#list + 1] = { text = str, done = nNeed > 0 and nDone >= nNeed }
	end
	return list
end

local function StateText(quest)
	local e = quest:GetState()
	if e == Quest.QuestState_Achieved then return L.QuestsReady, GREEN end
	if e == Quest.QuestState_Botched then return L.QuestsFailed, RED end
end

---------------------------------------------------------------------------------------------------------------
-- The tracker section
---------------------------------------------------------------------------------------------------------------

function Q:OnObjectiveTrackerLoaded(wndForm)
	if not wndForm or (self.wndSection and self.wndSection:IsValid()) then return end
	-- The stock tracker sits flush against the right edge; it gets a mover like our own frames.
	local wndTracker = wndForm:GetParent()
	while wndTracker and wndTracker:GetParent() do wndTracker = wndTracker:GetParent() end
	if wndTracker and wndTracker:GetName() == "ObjectiveTrackerForm" then
		E:RegisterMover("objectives", wndTracker, L.QuestsTracker, { 1, 0, 1, 0, -340, 208, -20, 808 })
	end
	self.wndSection = G.Create({ name = "EldanQuestSection", anchor = { 0, 0, 1, 0, 0, 0, 0, 0 }, attrs = { IgnoreMouse = true } }, wndForm)
	self.wndSection:SetData("000" .. SECTION)
	Event_FireGenericEvent("ObjectiveTracker_NewAddOn", { strAddon = SECTION, strIcon = "", strDefaultSort = "000" .. SECTION, bNoBtn = true, bShow = false })
	self:DrawSection()
end

function Q:TrackedQuests()
	local list = {}
	for _, epi in ipairs(QuestLib.GetTrackedEpisodes(true) or {}) do
		for _, quest in ipairs(epi:GetTrackedQuests(0, true) or {}) do
			if Live(quest) and #list < Cfg().maxTracked then list[#list + 1] = quest end
		end
	end
	return list
end

function Q:DrawSection()
	local wnd = self.wndSection
	if not (wnd and wnd:IsValid()) or not QuestLib.IsInitialized() then return end
	local theme = E:Theme()
	wnd:DestroyChildren()
	local y, nWidth = 0, wnd:GetWidth()
	-- Long lines wrap (the client would shrink their text to fit): as many lines as the text needs, plus a
	-- little for the words that do not fill a line.
	local function Line(text, color, x, quest)
		local nAvail = math.max(40, nWidth - x - 4)
		local h = LINE * math.max(1, math.ceil(Apollo.GetTextWidth(E.Media.font, text) * 1.1 / nAvail))
		local spec = G.Text("Line", { 0, 0, 1, 0, x, y, -4, y + h }, text, { color = color, wrap = true })
		if quest then
			spec.attrs.IgnoreMouse = false
			spec.attrs.Tooltip = L.QuestsTrackerTip
			spec.on = { MouseButtonUp = function(w, wndControl, eButton)
				if w ~= wndControl then return end
				if eButton == GameLib.CodeEnumInputMouse.Right then quest:SetTracked(false) else self:OpenLog(quest) end
			end }
		end
		G.Create(spec, wnd)
		y = y + h
	end
	local quests = self:TrackedQuests()
	if #quests > 0 then Line(L.QuestsTitle, theme.accent, 0) end
	for _, quest in ipairs(quests) do
		Line(quest:GetTitle() or "", theme.text, 4, quest)
		local strState, color = StateText(quest)
		if strState then
			Line(strState, color, 14)
		else
			for _, o in ipairs(Objectives(quest, true)) do Line(o.text, o.done and theme.textDim or "ffcfcfcf", 14) end
		end
		y = y + 4
	end
	local l, t, r = wnd:GetAnchorOffsets()
	wnd:SetAnchorOffsets(l, t, r, t + y)
	wnd:Show(#quests > 0)
	Event_FireGenericEvent("ObjectiveTracker_UpdateAddOn", { strAddon = SECTION, strText = tostring(#quests), bShow = #quests > 0 })
end

---------------------------------------------------------------------------------------------------------------
-- The quest log
---------------------------------------------------------------------------------------------------------------

-- The Codex's Quest Log tab (ProgressLog keeps its window in this global), if there is one.
local function CodexTab()
	local wnd = rawget(_G, "g_wndProgressLog")
	return wnd and wnd:IsValid() and wnd:FindChild("ContentWnd_1") or nil
end

function Q:Build()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	local theme = E:Theme()
	local host = CodexTab()
	local top = host and 4 or 32
	local detail = {
		G.Text("QTitle", { 0, 0, 1, 0, 0, 0, 0, 22 }, "", { font = E.Media.fontHeader, color = theme.accent }),
		G.Text("QLevel", { 0, 0, 1, 0, 0, 22, 0, 40 }, "", { color = theme.textDim }),
		G.Input("QText", { 0, 0, 1, 0.55, 0, 44, 0, 0 }, theme, "", { multiLine = true, readOnly = true }),
		G.Text("QObjHead", { 0, 0.55, 1, 0.55, 0, 6, 0, 24 }, L.QuestsObjectives, { font = E.Media.fontBold, color = theme.accent }),
		{ name = "QObj", anchor = { 0, 0.55, 1, 1, 0, 26, 0, -34 }, attrs = { VScroll = true, IgnoreMouse = false } },
		G.Button("QTrack", { 0, 1, 0.33, 1, 0, -28, -4, 0 }, L.QuestsTrack, theme, function() self:Act("track") end),
		G.Button("QShare", { 0.33, 1, 0.66, 1, 0, -28, -4, 0 }, L.QuestsShare, theme, function() self:Act("share") end),
		G.Button("QAbandon", { 0.66, 1, 1, 1, 0, -28, 0, 0 }, L.QuestsAbandon, theme, function() self:Act("abandon") end),
		G.Text("QNone", G.Fill(0), L.QuestsPick, { center = true, color = theme.textDim }),
	}
	local content = {
		{ name = "List", anchor = { 0, 0, 0, 1, 8, top, 8 + LIST_W, -28 }, attrs = { VScroll = true, IgnoreMouse = false } },
		G.Text("Count", { 0, 1, 0, 1, 10, -24, 8 + LIST_W, -4 }, "", { color = theme.textDim }),
		{ name = "Detail", anchor = { 0, 0, 1, 1, 20 + LIST_W, top, -10, -8 }, attrs = { IgnoreMouse = true }, children = detail },
	}
	if host then
		self.wnd = G.Create(G.Flat("EldanQuestLog", G.Fill(0), theme.bg, content, { IgnoreMouse = false }), host)
		return
	end
	table.insert(content, G.Text("Title", { 0, 0, 0.5, 0, 10, 4, 0, 26 }, L.QuestsLog, { font = E.Media.fontHeader, color = theme.accent }))
	table.insert(content, G.Button("Close", { 1, 0, 1, 0, -28, 4, -6, 24 }, "x", theme, function(w) w:GetParent():GetParent():Close() end))
	local spec = G.Window("EldanQuestLog", { 0.5, 0.5, 0.5, 0.5, -WIDTH / 2, -HEIGHT / 2, WIDTH / 2, HEIGHT / 2 }, theme, content,
		{ Moveable = true, Escapable = true })
	spec.on = { WindowClosed = function(wnd, wndControl)
		if wnd == wndControl then self.wnd = nil wnd:Destroy() end
	end }
	self.wnd = G.Create(spec, nil)
end

function Q:FillList()
	local wnd = self.wnd
	if not (wnd and wnd:IsValid()) then return end
	local theme = E:Theme()
	local wndList = G.Find(wnd, "List")
	local nScroll = wndList:GetVScrollPos()
	wndList:DestroyChildren()
	local y, nQuests = 0, 0
	for _, epi in ipairs(QuestLib.GetAllEpisodes(false, true) or {}) do
		local quests = {}
		for _, quest in ipairs(epi:GetAllQuests() or {}) do if Live(quest) then quests[#quests + 1] = quest end end
		if #quests > 0 then
			G.Create(G.Text("Epi", { 0, 0, 1, 0, 2, y, -4, y + 20 }, epi:GetTitle() or "", { font = E.Media.fontBold, color = theme.accent }), wndList)
			y = y + 20
			for _, quest in ipairs(quests) do
				nQuests = nQuests + 1
				local bPicked = self.picked and self.picked:GetId() == quest:GetId()
				local strState, color = StateText(quest)
				local row = G.Button("Q", { 0, 0, 1, 0, 6, y, -4, y + 24 }, "", {
					edge = bPicked and theme.accent or theme.edge, bg = bPicked and theme.bgLight or theme.bg, text = theme.text, accent = theme.accent,
				}, function() self.picked = quest self.confirmAbandon = false self:FillList() self:FillDetail() end)
				row.children[1].children = {
					G.Text("Name", { 0, 0, 1, 1, 6, 0, -14, 0 }, quest:GetTitle() or "", { color = color or (quest:IsTracked() and theme.text or theme.textDim) }),
					G.Text("Mark", { 1, 0, 1, 1, -14, 0, -4, 0 }, quest:IsTracked() and "*" or "", { color = theme.accent }),
				}
				G.Create(row, wndList)
				y = y + 26
			end
		end
	end
	if nQuests == 0 then G.Create(G.Text("None", { 0, 0, 1, 0, 4, 4, -4, 24 }, L.QuestsNone, { color = theme.textDim }), wndList) end
	wndList:SetVScrollPos(nScroll)
	G.Find(wnd, "Count"):SetText(string.format(L.QuestsCount, QuestLib.GetCount() or nQuests, QuestLib.GetMaxCount() or 0))
end

function Q:FillDetail()
	local wnd = self.wnd
	if not (wnd and wnd:IsValid()) then return end
	local theme, quest = E:Theme(), self.picked
	if quest and not Live(quest) then quest, self.picked = nil, nil end
	for _, name in ipairs({ "QTitle", "QLevel", "QText", "QObjHead", "QObj", "QTrack", "QShare", "QAbandon" }) do
		G.Find(wnd, name):Show(quest ~= nil)
	end
	G.Find(wnd, "QNone"):Show(quest == nil)
	if not quest then return end
	G.Find(wnd, "QTitle"):SetText(quest:GetTitle() or "")
	local strState, color = StateText(quest)
	local level = G.Find(wnd, "QLevel")
	level:SetText(string.format(L.QuestsLevel, quest:GetConLevel() or 0) .. (strState and "   " .. strState or ""))
	level:SetTextColor(color or theme.textDim)
	local strText = quest:GetState() == Quest.QuestState_Achieved and quest:GetCompletedSummary() or quest:GetSummary()
	G.Find(G.Find(wnd, "QText"), "Edit"):SetText((strText or ""):gsub("<[^>]*>", ""))
	local wndObj = G.Find(wnd, "QObj")
	wndObj:DestroyChildren()
	for i, o in ipairs(Objectives(quest)) do
		local y = (i - 1) * 20
		G.Create(G.Text("O", { 0, 0, 1, 0, 4, y, -4, y + 20 }, o.text, { color = o.done and theme.textDim or theme.text }), wndObj)
	end
	G.Find(G.Find(wnd, "QTrack"), "Label"):SetText(quest:IsTracked() and L.QuestsUntrack or L.QuestsTrack)
	local share = G.Find(wnd, "QShare")
	G.Find(share, "Label"):SetTextColor(quest:CanShare() and theme.text or theme.textDim)
	local abandon = G.Find(wnd, "QAbandon")
	G.Find(abandon, "Label"):SetText(self.confirmAbandon and L.QuestsAbandonSure or L.QuestsAbandon)
	G.Find(abandon, "Label"):SetTextColor(quest:CanAbandon() and (self.confirmAbandon and RED or theme.text) or theme.textDim)
end

function Q:Act(strWhat)
	local quest = self.picked
	if not quest then return end
	if strWhat == "track" then
		quest:SetTracked(not quest:IsTracked())
	elseif strWhat == "share" and quest:CanShare() then
		quest:Share()
	elseif strWhat == "abandon" and quest:CanAbandon() then
		-- Abandon needs a second click.
		if self.confirmAbandon then quest:Abandon() self.confirmAbandon = false else self.confirmAbandon = true end
	end
	self:FillDetail()
end

-- From the tracker: through the Codex when there is one (it opens on its Quest Log tab and fires ShowQuestLog).
function Q:OpenLog(quest)
	if quest then self.picked = quest end
	if CodexTab() then Event_ShowQuestLog(quest and quest:GetId() or nil) return end
	self:Show()
end

function Q:Show()
	if not (self.wnd and self.wnd:IsValid()) then self:Build() end
	self:FillList()
	self:FillDetail()
	if not CodexTab() then self.wnd:ToFront() end
end

-- Only without a Codex: with one, ProgressLog handles the key and fires ShowQuestLog.
function Q:ToggleLog()
	if CodexTab() then return end
	if self.wnd and self.wnd:IsValid() then self.wnd:Close() else self:Show() end
end

function Q:OnShowQuestLog(idQuest)
	local quest = type(idQuest) == "number" and QuestLib.GetQuest(idQuest) or nil
	if quest then self.picked = quest end
	self:Show()
end

---------------------------------------------------------------------------------------------------------------
-- Shared quests
---------------------------------------------------------------------------------------------------------------

function Q:OnDialog_QuestShare(quest, unit)
	if not quest then return end
	if self.wndShare and self.wndShare:IsValid() then self.wndShare:Destroy() end
	local theme = E:Theme()
	local strWho = unit and unit:GetName() or "?"
	local function Done(bAccept)
		if bAccept then quest:AcceptShare() else quest:RejectShare() end
		if self.wndShare and self.wndShare:IsValid() then self.wndShare:Destroy() end
		self.wndShare = nil
	end
	self.wndShare = G.Create(G.Window("EldanQuestShare", { 0.5, 0, 0.5, 0, -180, 140, 180, 220 }, theme, {
		G.Text("Text", { 0, 0, 1, 0, 10, 6, -10, 44 }, string.format(L.QuestsShared, strWho, quest:GetTitle() or ""), { wrap = true, center = true }),
		G.Button("Accept", { 0, 1, 0.5, 1, 10, -30, -4, -6 }, L.QuestsAccept, theme, function() Done(true) end),
		G.Button("Decline", { 0.5, 1, 1, 1, 4, -30, -10, -6 }, L.QuestsDecline, theme, function() Done(false) end),
	}), nil)
	self.wndShare:ToFront()
	-- The offer runs out on the server after kQuestShareAcceptTimeoutMs; the notice goes with it.
	self.shareUntil = GameLib.GetGameTime() + (Quest.kQuestShareAcceptTimeoutMs or 30000) / 1000
end

---------------------------------------------------------------------------------------------------------------

function Q:OnQuestChanged()
	self.dirty = true
end

function Q:OnNextFrame()
	self.nFrame = (self.nFrame or 0) + 1
	if self.nFrame % 15 ~= 0 then return end
	if self.wndShare and self.shareUntil and GameLib.GetGameTime() > self.shareUntil then
		if self.wndShare:IsValid() then self.wndShare:Destroy() end
		self.wndShare = nil
	end
	if not self.dirty then return end
	self.dirty = false
	self:DrawSection()
	if self.wnd and self.wnd:IsValid() then self:FillList() self:FillDetail() end
end

function Q:OnInterfaceMenuListHasLoaded()
	Event_FireGenericEvent("InterfaceMenuList_NewAddOn", Apollo.GetString("InterfaceMenu_QuestLog"),
		{ "ToggleQuestLog", "QuestLog", "Icon_Windows32_UI_CRB_InterfaceMenu_QuestLog" })
end

function Q:Options()
	return {
		{ type = "header", label = L.WindowsQuests },
		{ type = "range", label = L.QuestsMaxTracked, path = "windows.quests.maxTracked", min = 1, max = 25 },
	}
end

function Q:OnLoad(e)
	E, G, L = e, e.Gui, e.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	Apollo.RegisterEventHandler("ObjectiveTrackerLoaded", "OnObjectiveTrackerLoaded", self)
	Event_FireGenericEvent("ObjectiveTracker_RequestParent")
	for _, ev in ipairs({ "QuestStateChanged", "QuestObjectiveUpdated", "QuestTrackedChanged", "QuestInit", "EpisodeStateChanged", "SubZoneChanged" }) do
		Apollo.RegisterEventHandler(ev, "OnQuestChanged", self)
	end
	Apollo.RegisterEventHandler("ToggleQuestLog", "ToggleLog", self)
	for _, ev in ipairs({ "ShowQuestLog", "GenericEvent_ShowQuestLog" }) do Apollo.RegisterEventHandler(ev, "OnShowQuestLog", self) end
	Apollo.RegisterEventHandler("Dialog_QuestShare", "OnDialog_QuestShare", self)
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
	Apollo.RegisterEventHandler("InterfaceMenuListHasLoaded", "OnInterfaceMenuListHasLoaded", self)
	self:OnInterfaceMenuListHasLoaded()
	self.dirty = true
	E:On("ThemeChanged", function()
		self.dirty = true
		if self.wnd and self.wnd:IsValid() then self:Build() end
	end)
end
