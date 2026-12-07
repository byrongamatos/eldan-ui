-- Eldan UI social window: replaces the stock Social frame (SocialPanel), its friends list (FriendsList) and the
-- /who window (Who). Tabs: Friends, Account (account friends and their characters), Requests (friend and account
-- invites), Ignored (ignores and rivals), Who (a search, and /who typed in chat, list here); then Guild, each Circle, Neighbors and Community, where the stock panes (the Guild, Circles,
-- NeighborList and Communities addons) build themselves inside our frame, as they did inside the stock one. Rows: a status light, the name in class colour, level, zone or how long ago, the note; a
-- double-click whispers, a right-click opens the client's friend menu (invite, remove, note, report...). The footer
-- adds friends, rivals, ignores and account friends, and sets your presence, "ignore strangers", your public note
-- and display name. We post the friends list's chat lines ourselves: friends coming online and going offline (with
-- the friend alert sound), the result of a request (the client's own words) and a new friend request.
-- Opens on the Social key, the stock events that opened the stock window, the Menu entry and /eui social.

local W = EldanUI_Windows
local S = { key = "social", defaults = { lines = true, sound = true, offline = true, openOnInvite = false } }
W.parts[#W.parts + 1] = S
local E, G, L

local STRINGS = {
	WindowsSocial = "Social", SocTitle = "Social", SocOnline = "%d online", SocMover = "Social",
	SocFriends = "Friends", SocAccount = "Account", SocRequests = "Requests", SocRequestsN = "Requests (%d)",
	SocIgnored = "Ignored", SocGuild = "Guild", SocNeighbors = "Neighbors", SocCommunity = "Community",
	SocNoResidence = "Neighbors need a house of your own.", SocWho = "Who", SocSearch = "Search",
	SocWhoEmpty = "Search for players by name, level range (20-30) or zone. Empty: your zone.",
	SocAddFriend = "Add friend", SocAddRival = "Add rival", SocIgnore = "Ignore", SocAddAccount = "Add by email",
	SocPresence = "Presence", SocAvailable = "Available", SocAway = "Away", SocBusy = "Busy", SocInvisible = "Invisible",
	SocStrangers = "Ignore strangers", SocNote = "Note", SocName = "Name",
	SocAccept = "Accept", SocMutual = "Add back", SocDecline = "Decline", SocRemove = "Remove",
	SocToday = "today", SocDaysAgo = "%d days ago", SocLevel = "%d", SocRival = "Rival", SocIgnoredMark = "Ignored",
	SocDaysLeft = "%d days left", SocAccountInvite = "Account friend request", SocEmpty = "Nobody here.",
	SocLoading = "The friends list is loading.", SocBadName = "Eldan UI: \"%s\" is not a character name.",
	SocBadEmail = "Eldan UI: \"%s\" is not an email address.",
	SocInvite = "%s wants to be your friend: /eui social", SocResult = "Friends: %s",
	SocTipNote = "Note: %s", SocTipRealm = "Realm: %s", SocTipLast = "Last online: %s", SocTipChars = "Online as:",
	SocEntry = "A character name, or an email for an account friend",
	SocLines = "Friends coming online and going offline, in chat", SocSound = "With the friend alert sound",
	SocShowOffline = "Show offline friends", SocOpenInvite = "Open on a new friend request",
	SocBadNote = "Eldan UI: the client refuses that note.", SocBadDisplayName = "Eldan UI: the client refuses that name.",
	SocRemoveAccount = "Remove %s from your account friends?", SocYes = "Remove", SocNo = "Cancel",
}

local WIDTH, HEIGHT, HEAD, ROW, TOP = 460, 520, 28, 38, 94
-- The stock Guild, Circle, Neighbors and Community panes are laid out for a wider frame (about 880 px inside): the
-- window widens to this while one shows (Default; OnScreen keeps it on screen), and goes back to WIDTH on our own tabs.
-- ponytail: one width for every stock pane, measured from a frame that hosts them; read each pane's own size if one
-- ever needs more.
local WIDE = 900
local TABS = { "Friends", "Account", "Requests", "Ignored", "Who" }
-- The tabs hosting a stock pane: the suffix of its GenericEvent_Initialize<X> / GenericEvent_Destroy<X> events.
local HOSTED = { Guild = "Guild", Circle = "Circles", Neighbors = "Neighbors", Community = "Communities" }
local CIRCLES = 5
-- The second row of tabs.
local SECOND = { "Guild" }
for i = 1, CIRCLES do SECOND[#SECOND + 1] = "Circle" .. i end
SECOND[#SECOND + 1] = "Neighbors"
SECOND[#SECOND + 1] = "Community"
local GREEN, AMBER, RED, GREY = "ff40d060", "ffe0a030", "ffe04848", "ff6e6e6e"

local function Cfg() return E.db.profile.windows.social end
local function Post(str) ChatSystemLib.PostOnChannel(ChatSystemLib.ChatChannel_System, str, "") end
local function Trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function Left(e) return e == GameLib.CodeEnumInputMouse.Left end
local function Right(e) return e == GameLib.CodeEnumInputMouse.Right end

-- Data ---------------------------------------------------------------------------------------------------------------

function S.Since(fDays)
	local n = math.floor(fDays or 0)
	return n < 1 and L.SocToday or string.format(L.SocDaysAgo, n)
end

local function Sort(rows)
	table.sort(rows, function(a, b)
		if a.online ~= b.online then return a.online end
		return (a.name or ""):lower() < (b.name or ""):lower()
	end)
	return rows
end

local function Tip(lines)
	local out = {}
	for _, l in ipairs(lines) do if l[2] and l[2] ~= "" then out[#out + 1] = string.format(l[1], l[2]) end end
	return table.concat(out, "\n")
end

-- A row: { id, name, online, light, class, level, info, note, tip, account, mark, buttons = { {label, fn} } }.
-- Friends: online first, then by name; an ignore never shows here (the client keeps the other flags on it).
-- zones: friends' zones from FriendshipLocation, for an entry without one.
function S.FriendRows(list, bOffline, zones)
	local rows = {}
	for _, f in ipairs(list or {}) do
		local on = f.fLastOnline == 0
		if f.bFriend and not f.bIgnore and (bOffline or on) then
			rows[#rows + 1] = { id = f.nId, name = f.strCharacterName, online = on, light = on and GREEN or GREY,
				class = f.nClassId, level = f.nLevel, info = on and ((f.strWorldZone ~= "" and f.strWorldZone) or (zones or {})[f.nId]) or S.Since(f.fLastOnline), note = f.strNote,
				tip = Tip({ { L.SocTipNote, f.strNote }, { L.SocTipRealm, f.strRealmName }, { L.SocTipLast, not on and S.Since(f.fLastOnline) } }) }
		end
	end
	return Sort(rows)
end

-- Account friends: the light follows their presence; online, the characters they play are listed under the name.
-- Invisible shows as offline (grey, no characters), as players expect from the stock list.
function S.AccountRows(list, bOffline)
	local P = FriendshipLib
	local rows = {}
	for _, f in ipairs(list or {}) do
		local on = f.fLastOnline == 0 and f.nPresenceState ~= P.AccountPresenceState_Invisible
		if bOffline or on then
			local chars = {}
			for _, c in ipairs(f.arCharacters or {}) do
				chars[#chars + 1] = string.format("%s (%s) %s", c.strCharacterName or "", tostring(c.nLevel or "?"), c.strWorldZone or "")
			end
			local light = not on and GREY or f.nPresenceState == P.AccountPresenceState_Away and AMBER
				or f.nPresenceState == P.AccountPresenceState_Busy and RED or GREEN
			rows[#rows + 1] = { id = f.nId, name = f.strCharacterName, online = on, light = light, account = true,
				info = on and table.concat(chars, ", ") or S.Since(f.fLastOnline), note = f.strPrivateNote or f.strPublicNote,
				tip = Tip({ { L.SocTipNote, f.strPublicNote }, { L.SocTipLast, not on and S.Since(f.fLastOnline) },
					{ "%s", #chars > 0 and L.SocTipChars .. "\n" .. table.concat(chars, "\n") } }) }
		end
	end
	return Sort(rows)
end

-- Ignores and rivals, each marked, with Remove.
function S.IgnoredRows(list, fnRemove)
	local P = FriendshipLib
	local rows = {}
	for _, f in ipairs(list or {}) do
		local eType = f.bIgnore and P.CharacterFriendshipType_Ignore or f.bRival and P.CharacterFriendshipType_Rival
		if eType then
			rows[#rows + 1] = { id = f.nId, name = f.strCharacterName, online = false, class = f.nClassId, level = f.nLevel,
				mark = f.bIgnore and L.SocIgnoredMark or L.SocRival, note = f.strNote,
				buttons = { { L.SocRemove, function() fnRemove(f.nId, eType) end } } }
		end
	end
	return Sort(rows)
end

-- Requests: character invites (Accept, Add back = mutual, Decline, Ignore) and account invites (Accept, Decline).
function S.RequestRows(invites, accountInvites, fnRespond, fnAccount)
	local P = FriendshipLib
	local rows = {}
	for _, t in ipairs(invites or {}) do
		local function R(e) return function() fnRespond(t.nId, e) end end
		rows[#rows + 1] = { id = t.nId, name = t.strCharacterName, class = t.nClassId, level = t.nLevel, note = t.strNote,
			info = t.fDaysUntilExpired and string.format(L.SocDaysLeft, math.ceil(t.fDaysUntilExpired)) or "",
			buttons = { { L.SocAccept, R(P.FriendshipResponse_Accept) }, { L.SocMutual, R(P.FriendshipResponse_Mutual) },
				{ L.SocDecline, R(P.FriendshipResponse_Decline) }, { L.SocIgnore, R(P.FriendshipResponse_Ignore) } } }
	end
	for _, t in ipairs(accountInvites or {}) do
		rows[#rows + 1] = { id = t.nId, name = t.strDisplayName, account = true, info = L.SocAccountInvite, note = t.strNote,
			buttons = { { L.SocAccept, function() fnAccount(t.nId, true) end }, { L.SocDecline, function() fnAccount(t.nId, false) end } } }
	end
	return rows
end

-- The new requests not seen yet, for the Menu alert.
function S:NewRequests()
	local n = 0
	for _, t in ipairs(FriendshipLib.GetInviteList() or {}) do if t.bIsNew and not self.seen[t.nId] then n = n + 1 end end
	for _, t in ipairs(FriendshipLib.GetAccountInviteList() or {}) do if t.bIsNew and not self.seen["a" .. t.nId] then n = n + 1 end end
	return n
end

-- A FriendshipResult in the client's own words: its string is Friends_<the result's name>, a few by other names.
local RESULT_KEYS = { PlayerAlreadyFriend = "AlreadyFriendsMsg", FriendshipNotFound = "NotFound", RequestTimedOut = "RequestTimeOut",
	Busy = "BusyMsg", UnableToProcess = "CannotProcess", PlayerNotFriend = "PlayerNotFound",
	PlayerConsideringOtherFriend = "MultipleRequests", PlayerAlreadyRival = "AlreadyRival", PlayerAlreadyNeighbor = "AlreadyNeighbor",
	PlayerAlreadyIgnored = "AlreadyIgnored", PlayerOnIgnored = "PlayerIgnored", PlayerNotRival = "NotRival",
	PlayerNotIgnored = "NotIgnored", PlayerNotNeighbor = "NotNeighbor", PlayerNotOfThisRealm = "NotOnRealm",
	FriendsBlocked = "BlockingRequests" }
function S.ResultText(eResult, strName)
	for name, v in pairs(FriendshipLib) do
		if v == eResult and type(name) == "string" and name:find("^FriendshipResult_") then
			local suffix = name:sub(18)
			local str = Apollo.GetString("Friends_" .. (RESULT_KEYS[suffix] or suffix))
			if str and str ~= "" then return String_GetWeaselString(str, strName or "") end
			return string.format(L.SocResult, suffix)
		end
	end
	return string.format(L.SocResult, tostring(eResult))
end

-- A character name: letters, spaces, apostrophes and hyphens, and the client's own check when it has one.
-- Without the client's check (an older client) the pattern alone decides.
-- Your public note and display name: sent only when changed and the client's check passes; a name is never empty.
function S:SetStatus(strField, str)
	local P, U = FriendshipLib, GameLib.CodeEnumUserText or {}
	str = Trim(str)
	local name = strField == "strDisplayName"
	if str == ((P.GetPersonalStatus and P.GetPersonalStatus() or {})[strField] or "") or (name and str == "") then return end
	local e = name and U.FriendshipAccountName or U.FriendshipAccountPublicNote
	if e and GameLib.IsTextValid and not GameLib.IsTextValid(str, e, GameLib.CodeEnumUserTextFilterClass.Strict) then
		return E:Print(name and L.SocBadDisplayName or L.SocBadNote)
	end
	if name then P.SetPublicDisplayName(str) else P.SetPublicNote(str) end
end

function S.ValidName(str)
	if not str:find("^%a[%a '%-]*$") or #str > 40 then return false end
	local e = GameLib.CodeEnumUserText and GameLib.CodeEnumUserText.CharacterName
	if e and GameLib.IsTextValid then return GameLib.IsTextValid(str, e, GameLib.CodeEnumUserTextFilterClass.Strict) end
	return true
end

-- Build --------------------------------------------------------------------------------------------------------------

-- The default place; its width is the window's current one (WIDE while a stock pane shows), so Move mode's handle and
-- a saved place (the mover keeps its top left and takes the size from here) follow the widen.
local function Default()
	local w = S.wide and WIDE or WIDTH
	return { 0.5, 0.5, 0.5, 0.5, -WIDTH - 60, -HEIGHT / 2, -WIDTH - 60 + w, HEIGHT / 2 }
end

-- Every place of the window goes through this (the mover's fit: the frame, Move mode's handle, a drag, the widen, a
-- resolution change). Widened, it may run off the right of the screen: it moves left until it fits, no further than
-- the left edge. Not saved: back to our own tabs, it is where the player left it.
local function OnScreen(a)
	local nW = Apollo.GetDisplaySize().nWidth
	local over = math.min(a[7] + a[3] * nW - nW, a[5] + a[1] * nW)
	if over <= 0 then return a end
	return { a[1], a[2], a[3], a[4], a[5] - over, a[6], a[7] - over, a[8] }
end

local function Field(name, anchor, label, theme, text, fn)
	return { name = name, anchor = anchor, attrs = { IgnoreMouse = true }, children = {
		G.Text("Label", { 0, 0, 0, 1, 0, 0, 40, 0 }, label, { color = theme.textDim }),
		G.Input("Input", { 0, 0, 1, 1, 42, 0, 0, 0 }, theme, text, { onReturn = fn }),
	} }
end

function S:Build()
	local open = self.wnd and self.wnd:IsValid() and self.wnd:IsVisible()
	if self.wnd and self.wnd:IsValid() then
		self:OnClosed() -- the stock panes let go of the old window
		self.wnd:Destroy()
	end
	local theme = E:Theme()
	local P = FriendshipLib
	local me = P.GetPersonalStatus and P.GetPersonalStatus() or {}
	local kids = {
		G.Text("Title", { 0, 0, 1, 0, 10, 0, -150, HEAD }, L.SocTitle, { color = theme.title }),
		G.Text("Count", { 1, 0, 1, 0, -150, 0, -34, HEAD }, "", { right = true, color = theme.textDim }),
		G.Button("Close", { 1, 0, 1, 0, -28, 3, -6, HEAD - 3 }, "x", theme, function() self.wnd:Close() end),
		{ name = "List", anchor = { 0, 0, 1, 1, 8, TOP, -8, -118 }, attrs = { VScroll = true, IgnoreMouse = false } },
		{ name = "Footer", anchor = { 0, 1, 1, 1, 8, -112, -8, -6 }, attrs = { IgnoreMouse = true }, children = {
			G.Input("Entry", { 0, 0, 1, 0, 0, 0, 0, 24 }, theme, ""),
			G.Button("AddFriend", { 0, 0, 0.25, 0, 0, 28, -2, 50 }, L.SocAddFriend, theme, function() self:Add(P.CharacterFriendshipType_Friend) end),
			G.Button("AddRival", { 0.25, 0, 0.5, 0, 2, 28, -2, 50 }, L.SocAddRival, theme, function() self:Add(P.CharacterFriendshipType_Rival) end),
			G.Button("AddIgnore", { 0.5, 0, 0.75, 0, 2, 28, -2, 50 }, L.SocIgnore, theme, function() self:Add(P.CharacterFriendshipType_Ignore) end),
			G.Button("AddAccount", { 0.75, 0, 1, 0, 2, 28, 0, 50 }, L.SocAddAccount, theme, function() self:AddAccount() end),
			G.Cycle("Presence", { 0, 0, 0.55, 0, 0, 54, -4, 78 }, L.SocPresence, theme, me.nPresenceState, {
				{ P.AccountPresenceState_Available, L.SocAvailable }, { P.AccountPresenceState_Away, L.SocAway },
				{ P.AccountPresenceState_Busy, L.SocBusy }, { P.AccountPresenceState_Invisible, L.SocInvisible },
			}, function(v) P.SetPersonalPresenceState(v) end),
			G.Toggle("Strangers", { 0.55, 0, 1, 0, 8, 54, 0, 78 }, L.SocStrangers, theme, me.bIgnoreStrangerInvites == true,
				function(b) P.SetPersonalIgnoreStrangersState(b) end),
			Field("PublicNote", { 0, 0, 0.55, 0, 0, 82, -4, 106 }, L.SocNote, theme, me.strPublicNote or "", function(s) self:SetStatus("strPublicNote", s) end),
			Field("DisplayName", { 0.55, 0, 1, 0, 4, 82, 0, 106 }, L.SocName, theme, me.strDisplayName or "", function(s) self:SetStatus("strDisplayName", s) end),
		} },
		{ name = "WhoBar", anchor = { 0, 1, 1, 1, 8, -112, -8, -6 }, attrs = { IgnoreMouse = true }, children = {
			G.Input("WhoEntry", { 0, 0, 1, 0, 0, 0, -90, 24 }, theme, "", { onReturn = function(str) self:Who(str) end }),
			G.Button("Search", { 1, 0, 1, 0, -86, 0, 0, 24 }, L.SocSearch, theme, function() self:Who(self:WhoEntry():GetText()) end),
			G.Text("WhoHint", { 0, 0, 1, 0, 0, 30, 0, 70 }, L.SocWhoEmpty, { color = theme.textDim, wrap = true }),
		} },
	}
	local w = (WIDTH - 16) / #TABS
	for i, tab in ipairs(TABS) do
		kids[#kids + 1] = G.Button("Tab" .. tab, { 0, 0, 0, 0, 8 + (i - 1) * w, HEAD + 6, 8 + i * w - 4, HEAD + 30 }, L["Soc" .. tab], theme,
			function() self:ShowTab(tab) end)
	end
	-- The second row: Guild, the circles, Neighbors, Community (Fill places the ones you have); a pane for each.
	for _, tab in ipairs(SECOND) do
		local n = tonumber(tab:match("%d+$"))
		kids[#kids + 1] = G.Button("Tab" .. tab, { 0, 0, 0, 0, 0, HEAD + 34, 0, HEAD + 58 }, L["Soc" .. tab] or "", theme,
			function() self:ShowTab(n and "Circle" or tab, n) end)
	end
	for key in pairs(HOSTED) do
		kids[#kids + 1] = { name = "Pane" .. key, anchor = { 0, 0, 1, 1, 8, TOP, -8, -6 }, attrs = { IgnoreMouse = false } }
	end
	local spec = G.Window("EldanSocial", Default(), theme, kids, { Escapable = true }, { header = HEAD })
	spec.on = { WindowClosed = function(wnd, wndControl) if wnd == wndControl then self:OnClosed() end end }
	self.wnd = G.Create(spec, nil)
	G.Find(G.Find(self.wnd, "Entry"), "Edit"):SetTooltip(L.SocEntry)
	E:RegisterMover("social", self.wnd, L.SocMover, Default, OnScreen)
	self.wnd:Show(false, true)
	if open then self:Open(self.tab) end
end

-- Rows ---------------------------------------------------------------------------------------------------------------

function S:Row(i, r, theme)
	-- A Who row whispers on a click; the others on a double-click (a click there is for the buttons).
	local row = G.Button("Row" .. i, { 0, 0, 1, 0, 0, (i - 1) * ROW, -4, i * ROW - 2 }, "", theme,
		function() if self.tab == "Who" then self:Whisper(r) end end)
	local nButtons = #(r.buttons or {})
	local right = nButtons > 0 and -(nButtons * 62 + 4) or -6
	local kids = {
		G.Text("Name", { 0, 0, 1, 0.5, 22, 2, right - 40, 0 }, r.name or "", { color = r.class and E:ClassColor(r.class) or theme.text }),
		G.Text("Level", { 1, 0, 1, 0.5, right - 40, 2, right, 0 }, r.level and string.format(L.SocLevel, r.level) or (r.mark or ""),
			{ right = true, color = theme.textDim }),
		G.Text("Info", { 0, 0.5, 1, 1, 22, 0, right, -2 }, Trim((r.mark and r.level and r.mark .. "  " or "") .. (r.info or "") .. "  " .. (r.note or "")),
			{ color = theme.textDim }),
	}
	if r.light then kids[#kids + 1] = G.Flat("Light", { 0, 0.5, 0, 0.5, 7, -4, 15, 4 }, r.light) end
	for j, b in ipairs(r.buttons or {}) do
		local x = -(nButtons - j + 1) * 62
		kids[#kids + 1] = G.Button("Act" .. j, { 1, 0.5, 1, 0.5, x, -11, x + 58, 11 }, b[1], theme, b[2])
	end
	row.children[1].children = kids
	row.attrs.Tooltip = r.tip or ""
	-- A double-click whispers, a right-click opens the client's menu for that player.
	local press = row.on.MouseButtonDown
	row.on.MouseButtonDown = function(w, wndControl, eButton, x, y, bDouble)
		if press then press(w, wndControl, eButton) end
		if w ~= wndControl then return end
		if Right(eButton) then self:Menu(w, r)
		elseif Left(eButton) and bDouble and self.tab ~= "Who" then self:Whisper(r) end
	end
	return row
end

function S:Whisper(r)
	if self.tab == "Requests" or self.tab == "Ignored" then return end
	Event_FireGenericEvent(r.account and "Event_EngageAccountWhisper" or "GenericEvent_ChatLogWhisper", r.name)
end

function S:Menu(w, r)
	if self.tab == "Requests" then return end
	if self.tab == "Who" then return Event_FireGenericEvent("GenericEvent_NewContextMenuPlayerDetailed", w, r.name, nil) end
	Event_FireGenericEvent("GenericEvent_NewContextMenuFriend", w, r.id)
end

function S:Rows(tab)
	local P = FriendshipLib
	if tab == "Friends" then return S.FriendRows(P.GetList(), Cfg().offline, self.zones) end
	if tab == "Account" then return S.AccountRows(P.GetAccountList(), Cfg().offline) end
	if tab == "Who" then return self.who or {} end
	if tab == "Ignored" then return S.IgnoredRows(P.GetList(), function(id, e) P.Remove(id, e) self:Refresh() end) end
	if tab == "Requests" then
		return S.RequestRows(P.GetInviteList(), P.GetAccountInviteList(),
			function(id, e) P.RespondToInvite(id, e) self:Seen(id) self:Refresh() end,
			function(id, b) P.AccountInviteRespond(id, b) self:Seen(id, true) self:Refresh() end)
	end
	return {}
end

-- Your guild, circles (at most five) and community, from the client's list.
function S.Guilds()
	local t = { circles = {} }
	for _, g in ipairs(GuildLib.GetGuilds() or {}) do
		local e = g:GetType()
		if e == GuildLib.GuildType_Guild then t.guild = g
		elseif e == GuildLib.GuildType_Community then t.community = g
		elseif e == GuildLib.GuildType_Circle and #t.circles < CIRCLES then t.circles[#t.circles + 1] = g end
	end
	return t
end

-- The second row of tabs: the ones you have, left to right (Neighbors always, greyed without a house).
function S:SecondRow(theme)
	local wnd, gs = self.wnd, S.Guilds()
	local shown = {}
	local function Tab(name, bShow, strLabel)
		local btn = G.Find(wnd, "Tab" .. name)
		btn:Show(bShow, true)
		if bShow then
			shown[#shown + 1] = btn
			if strLabel then G.Find(btn, "Label"):SetText(strLabel) end
		end
		return btn
	end
	Tab("Guild", gs.guild ~= nil)
	for i = 1, CIRCLES do Tab("Circle" .. i, gs.circles[i] ~= nil, gs.circles[i] and gs.circles[i]:GetName()) end
	local bHouse = HousingLib and HousingLib.IsResidenceOwner and HousingLib.IsResidenceOwner() or false
	local nb = Tab("Neighbors", true)
	nb:Enable(bHouse)
	nb:SetTooltip(bHouse and "" or L.SocNoResidence)
	Tab("Community", gs.community ~= nil)
	local w = (WIDTH - 16) / math.max(#TABS, #shown)
	for i, btn in ipairs(shown) do btn:SetAnchorOffsets(8 + (i - 1) * w, HEAD + 34, 8 + i * w - 4, HEAD + 58) end
	-- Every tab of the row coloured, the one showing in the accent (only the circle showing, of several).
	for _, name in ipairs(SECOND) do
		local on = name == self.tab or (self.tab == "Circle" and name == "Circle" .. (self.circle or 1))
		G.Find(G.Find(wnd, "Tab" .. name), "Label"):SetTextColor(on and theme.accent or theme.text)
	end
	return gs, bHouse
end

-- A hosted tab: the stock addon builds its pane into ours once. Another circle (or a new guild): the stock addon lets
-- go of the old one first, as the stock frame did, or it adds its rows a second time.
-- ponytail: a guild is known by its name, in case the client hands out a new object per call; a renamed guild is
-- built again, which is harmless.
function S:Host(key, gs)
	local g = key == "Guild" and gs.guild or key == "Community" and gs.community or key == "Circle" and gs.circles[self.circle or 1] or nil
	local data = g and g:GetName() or true
	if self.hosted[key] == data then return end
	if self.hosted[key] ~= nil then Event_FireGenericEvent("GenericEvent_Destroy" .. HOSTED[key]) end
	self.hosted[key] = data
	Event_FireGenericEvent("GenericEvent_Initialize" .. HOSTED[key], G.Find(self.wnd, "Pane" .. key), g)
end

function S:Fill()
	local wnd = self.wnd
	if not (wnd and wnd:IsValid() and wnd:IsVisible()) then return end
	local theme = E:Theme()
	local gs, bHouse = self:SecondRow(theme)
	-- A hosted tab whose guild, circle or house is gone: back to Friends.
	local key = HOSTED[self.tab] and self.tab
	if key and not ((key == "Guild" and gs.guild) or (key == "Community" and gs.community) or (key == "Circle" and gs.circles[self.circle or 1])
		or (key == "Neighbors" and bHouse)) then
		self.tab, key = "Friends", nil
	end
	self.wide = key ~= nil
	E:ApplyMover("social")
	for k in pairs(HOSTED) do G.Find(wnd, "Pane" .. k):Show(k == key, true) end
	G.Find(wnd, "List"):Show(not key, true)
	G.Find(wnd, "Footer"):Show(not key and self.tab ~= "Who", true)
	G.Find(wnd, "WhoBar"):Show(self.tab == "Who", true)
	if key then self:Host(key, gs) end
	local nNew = self:NewRequests()
	for _, tab in ipairs(TABS) do
		local btn = G.Find(wnd, "Tab" .. tab)
		G.Find(btn, "Label"):SetText(tab == "Requests" and nNew > 0 and string.format(L.SocRequestsN, nNew) or L["Soc" .. tab])
		G.Find(btn, "Label"):SetTextColor(tab == self.tab and theme.accent or theme.text)
	end
	local nOnline = 0
	for _, f in ipairs(FriendshipLib.GetList() or {}) do if f.bFriend and not f.bIgnore and f.fLastOnline == 0 then nOnline = nOnline + 1 end end
	G.Find(wnd, "Count"):SetText(string.format(L.SocOnline, nOnline))
	local list = G.Find(wnd, "List")
	local nScroll = list:GetVScrollPos()
	list:DestroyChildren()
	if FriendshipLib.IsLoaded and not FriendshipLib.IsLoaded() then
		G.Create(G.Text("Empty", { 0, 0, 1, 0, 4, 4, -4, 28 }, L.SocLoading, { color = theme.textDim }), list)
		return
	end
	local rows = self:Rows(self.tab)
	self.rows = rows
	for i, r in ipairs(rows) do G.Create(self:Row(i, r, theme), list) end
	if #rows == 0 and self.tab ~= "Who" then G.Create(G.Text("Empty", { 0, 0, 1, 0, 4, 4, -4, 28 }, L.SocEmpty, { color = theme.textDim }), list) end
	list:SetVScrollPos(nScroll)
end

-- Opening the Requests tab marks every request seen (the Menu alert goes out).
function S:Seen(id, bAccount)
	self.seen[bAccount and "a" .. id or id] = true
	if bAccount then FriendshipLib.AccountInviteMarkSeen(id) else FriendshipLib.InviteMarkSeen(id) end
	Event_FireGenericEvent("EventGeneric_FriendInviteSeen", id)
end

function S:ShowTab(tab, nCircle)
	self.tab = tab
	if nCircle then self.circle = nCircle end
	if tab == "Requests" then
		for _, t in ipairs(FriendshipLib.GetInviteList() or {}) do if t.bIsNew and not self.seen[t.nId] then self:Seen(t.nId) end end
		for _, t in ipairs(FriendshipLib.GetAccountInviteList() or {}) do if t.bIsNew and not self.seen["a" .. t.nId] then self:Seen(t.nId, true) end end
		self:Alert()
	end
	self:Fill()
end

function S:Open(tab, nCircle)
	if not (self.wnd and self.wnd:IsValid()) then self:Build() end
	self.wnd:Show(true, true)
	self.wnd:ToFront()
	self:ShowTab(tab or self.tab or "Friends", nCircle)
end

-- A key closes the window when it shows that key's tab, or the tab the key fell back to (the Guild key with no
-- guild: Friends); the Social key: any tab. On another tab it switches there.
function S:Toggle(tab)
	local shown = self.wnd and self.wnd:IsValid() and self.wnd:IsVisible()
	if shown and (not tab or tab == self.tab or (tab == self.asked and self.tab == self.landed)) then return self.wnd:Close() end
	self:Open(tab)
	self.asked, self.landed = tab, self.tab
end

-- Closed (Escape, x, a rebuild): the stock panes are told, as the stock frame told them, and built again next time.
function S:OnClosed()
	for key in pairs(self.hosted) do Event_FireGenericEvent("GenericEvent_Destroy" .. HOSTED[key]) end
	self.hosted = {}
end

-- Actions ------------------------------------------------------------------------------------------------------------

function S:Entry() return G.Find(G.Find(self.wnd, "Entry"), "Edit") end

function S:Add(eType)
	local str = Trim(self:Entry():GetText())
	if not S.ValidName(str) then return E:Print(string.format(L.SocBadName, str)) end
	FriendshipLib.AddByName(eType, str, nil, "")
	self:Entry():SetText("")
end

function S:AddAccount()
	local str = Trim(self:Entry():GetText())
	if not str:find("^[^@%s]+@[^@%s]+%.[^@%s]+$") then return E:Print(string.format(L.SocBadEmail, str)) end
	FriendshipLib.AccountAddByEmail(str, "")
	self:Entry():SetText("")
end

-- Who: the search goes to the server as the /who command (it reads names, level ranges and zones; nothing: your zone).
function S:WhoEntry() return G.Find(G.Find(self.wnd, "WhoEntry"), "Edit") end
function S:Who(str)
	str = Trim(str)
	ChatSystemLib.Command(str == "" and "/who" or "/who " .. str)
end

function S.WhoRows(tResults)
	local rows = {}
	for _, t in ipairs(tResults or {}) do
		rows[#rows + 1] = { name = t.strName, class = t.eClassId, level = t.nLevel, info = t.strZone or "",
			tip = Tip({ { "%s", table.concat({ t.strRace or "", t.strClass or "", t.strPath or "" }, " ") } }) }
	end
	table.sort(rows, function(a, b) return (a.name or "") < (b.name or "") end)
	return rows
end

-- The answer to a /who, from the tab or typed in chat: the window opens on Who with it.
function S:OnWhoResponse(tResults)
	self.who = S.WhoRows(tResults)
	self:Open("Who")
end

-- Events -------------------------------------------------------------------------------------------------------------

function S:Alert()
	local n = self:NewRequests()
	Event_FireGenericEvent("InterfaceMenuList_AlertAddOn", L.SocTitle, { n > 0, nil, n })
end

-- The client's lists lag its events: when FriendshipInviteRemoved fires the invite is still listed, and 0.2 s later it
-- is gone. Every change is drawn now and again a moment later.
function S:Refresh()
	self:Fill()
	self.timerFill = ApolloTimer.Create(0.5, false, "Fill", self)
end

function S:OnFriendshipUpdateOnline(id)
	local f = FriendshipLib.GetById(id)
	if f and f.bFriend and not f.bIgnore and Cfg().lines then
		Post(String_GetWeaselString(Apollo.GetString(f.fLastOnline == 0 and "Friends_HasComeOnline" or "Friends_HasGoneOffline"), f.strCharacterName))
		if Cfg().sound then Sound.Play(Sound.PlayUISocialFriendAlert) end
	end
	self:Fill()
end

function S:OnFriendshipLocation(arLocations)
	for _, t in ipairs(arLocations or {}) do self.zones[t.nId] = t.strWorldZone end
	self:Fill()
end

-- The client's player menu asks the friends list to confirm removing an account friend (we replace that list).
function S:OnEventGeneric_ConfirmRemoveAccountFriend(nId)
	local strName = tostring(nId)
	for _, f in ipairs(FriendshipLib.GetAccountList() or {}) do if f.nId == nId then strName = f.strCharacterName or strName end end
	if self.wndConfirm and self.wndConfirm:IsValid() then self.wndConfirm:Destroy() end
	local theme = E:Theme()
	local function Close() if self.wndConfirm and self.wndConfirm:IsValid() then self.wndConfirm:Close() end end
	local spec = G.Window("EldanSocialConfirm", { 0.5, 0.5, 0.5, 0.5, -150, -165, 150, -75 }, theme, {
		G.Text("Question", { 0, 0, 1, 0, 10, 8, -10, 46 }, string.format(L.SocRemoveAccount, strName), { center = true, wrap = true, color = theme.text }),
		G.Button("Yes", { 0.5, 1, 0.5, 1, -130, -34, -10, -10 }, L.SocYes, theme, function() FriendshipLib.AccountRemove(nId) Close() self:Refresh() end),
		G.Button("No", { 0.5, 1, 0.5, 1, 10, -34, 130, -10 }, L.SocNo, theme, Close),
	}, { Escapable = true, Moveable = true })
	spec.on = { WindowClosed = function(wnd, wndControl) if wnd == wndControl then wnd:Destroy() end end }
	self.wndConfirm = G.Create(spec, nil)
	self.wndConfirm:ToFront()
end

function S:OnFriendshipResult(strName, eResult) Post(S.ResultText(eResult, strName)) end

-- New requests: a line in chat, the Menu alert, and (a setting) the window on Requests.
function S:OnInvites(arInvites)
	local bNew = false
	for _, t in ipairs(arInvites or {}) do
		if t.bIsNew then
			bNew = true
			Post(string.format(L.SocInvite, t.strCharacterName or t.strDisplayName or ""))
		end
	end
	self:Alert()
	if bNew and Cfg().openOnInvite then self:Open("Requests") else self:Fill() end
end
S.OnFriendshipInvitesRecieved = S.OnInvites
S.OnFriendshipAccountInvitesRecieved = S.OnInvites

function S:OnInterfaceMenuListHasLoaded()
	Event_FireGenericEvent("InterfaceMenuList_NewAddOn", L.SocTitle, { "ToggleSocialWindow", "Social", "Icon_Windows32_UI_CRB_InterfaceMenu_Social" })
	self:Alert()
end

function S:Options()
	return {
		{ type = "header", label = L.WindowsSocial },
		{ type = "toggle", label = L.SocLines, path = "windows.social.lines" },
		{ type = "toggle", label = L.SocSound, path = "windows.social.sound" },
		{ type = "toggle", label = L.SocShowOffline, path = "windows.social.offline" },
		{ type = "toggle", label = L.SocOpenInvite, path = "windows.social.openOnInvite" },
	}
end

-- The stock window's keys and events, each on its tab (false: the last one).
local OPENS = { ToggleSocialWindow = false, InvokeFriendsList = "Friends", GenericEvent_OpenFriendsPanel = "Friends",
	EventGeneric_OpenSocialPanel = false, GenericEvent_OpenGuildPanel = "Guild", ToggleGuild = "Guild", InvokeNeighborsList = "Neighbors",
	ToggleWhoWindow = "Who" }

function S:OnLoad(e)
	E, G, L = e, e.Gui, e.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.seen, self.zones, self.hosted = {}, {}, {}
	self:Build()
	E:On("ThemeChanged", function() self:Build() end)
	E:On("ProfileChanged", function() self:Build() end)
	E.slash.social = function() self:Toggle() end
	for ev, tab in pairs(OPENS) do
		-- The keys toggle it (on their tab); the other events open it.
		self["On" .. ev] = function(s) if ev:find("^Toggle") then s:Toggle(tab or nil) else s:Open(tab or nil) end end
		Apollo.RegisterEventHandler(ev, "On" .. ev, self)
	end
	for _, ev in ipairs({ "FriendshipLoaded", "FriendshipAdd", "FriendshipRemove", "FriendshipUpdate",
		"FriendshipInviteRemoved", "FriendshipRequestWithdrawn", "FriendshipAccountFriendsRecieved", "FriendshipAccountDataUpdate",
		"FriendshipAccountFriendRemoved", "FriendshipAccountInviteRemoved", "FriendshipAccountPersonalStatusUpdate",
		"FriendshipAccountCharacterLevelUpdate", "GuildChange" }) do
		Apollo.RegisterEventHandler(ev, "Refresh", self)
	end
	for _, ev in ipairs({ "FriendshipUpdateOnline", "FriendshipResult", "FriendshipLocation", "WhoResponse", "EventGeneric_ConfirmRemoveAccountFriend", "FriendshipInvitesRecieved", "FriendshipAccountInvitesRecieved",
		"InterfaceMenuListHasLoaded" }) do
		Apollo.RegisterEventHandler(ev, "On" .. ev, self)
	end
	self:OnInterfaceMenuListHasLoaded()
	Apollo.RegisterEventHandler("ResolutionChanged", "OnResolutionChanged", self)
end

function S:OnResolutionChanged() E:ApplyMover("social") end
