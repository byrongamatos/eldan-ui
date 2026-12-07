-- The social window (EldanUI_Windows/Social.lua) against the guide test's stub client (run after tests/levelup.lua):
-- the friends rows (online first, no ignores), account friends by presence, ignores and rivals, requests (respond,
-- seen, the Menu alert), the chat lines (online and offline, a request's result, a new request), adding by name and
-- by email, whisper and the friend menu, removing an account friend, your note and name, the open events and keys, the
-- hosted stock panes, Who, and a new look keeping it open.
local E, G = EldanUI_Shared, EldanUI_Shared.Gui
local fired, posted, sounds, calls = {}, {}, 0, {}
local function Call(name) return function(...) calls[#calls + 1] = { name, ... } end end
local function Called(name) for _, c in ipairs(calls) do if c[1] == name then return c end end end
Event_FireGenericEvent = function(...) fired[#fired + 1] = { ... } end
local function Fired(name) for i = #fired, 1, -1 do if fired[i][1] == name then return fired[i] end end end
ChatSystemLib.ChatChannel_System = 9
ChatSystemLib.PostOnChannel = function(_, s) posted[#posted + 1] = s end
Sound = { PlayUISocialFriendAlert = 5, Play = function() sounds = sounds + 1 end }
String_GetWeaselString = function(s, a) return (s:gsub("%$1n", a or "")) end
local getString = Apollo.GetString
local STR = { Friends_HasComeOnline = "$1n has come online.", Friends_HasGoneOffline = "$1n has gone offline.",
	Friends_PlayerNotFound = "Player not found.", Friends_AlreadyFriendsMsg = "Already friends." }
Apollo.GetString = function(k) return STR[k] or "" end
GameLib.CodeEnumInputMouse = { Left = 0, Right = 1 }
GameLib.CodeEnumClass = GameLib.CodeEnumClass or {}

local list = {
	{ nId = 1, strCharacterName = "Abe", bFriend = true, fLastOnline = 3.5, nLevel = 20, nClassId = 1, strNote = "met in Algoroc" },
	{ nId = 2, strCharacterName = "Zed", bFriend = true, fLastOnline = 0, nLevel = 50, nClassId = 2, strWorldZone = "Thayd" },
	{ nId = 3, strCharacterName = "bob", bFriend = true, fLastOnline = 0, nLevel = 49, nClassId = 3, strWorldZone = "" },
	{ nId = 4, strCharacterName = "Ian", bFriend = true, bIgnore = true, fLastOnline = 0 },
	{ nId = 5, strCharacterName = "Rex", bRival = true, fLastOnline = 0, nLevel = 30 },
}
local invites = { { nId = 7, strCharacterName = "Newt", nLevel = 12, bIsNew = true, fDaysUntilExpired = 6.2, strNote = "hi" } }
local accInvites = {}
local loaded = true
FriendshipLib = {
	CharacterFriendshipType_Friend = 1, CharacterFriendshipType_Ignore = 2, CharacterFriendshipType_Rival = 3,
	AccountPresenceState_Available = 0, AccountPresenceState_Away = 1, AccountPresenceState_Busy = 2, AccountPresenceState_Invisible = 3,
	FriendshipResponse_Mutual = 0, FriendshipResponse_Accept = 1, FriendshipResponse_Decline = 2, FriendshipResponse_Ignore = 3,
	FriendshipResult_PlayerNotFound = 0, FriendshipResult_PlayerAlreadyFriend = 3, FriendshipResult_MaxFriends = 11,
	IsLoaded = function() return loaded end,
	GetList = function() return list end,
	GetById = function(id) for _, f in ipairs(list) do if f.nId == id then return f end end end,
	GetAccountList = function() return {
		{ nId = 21, strCharacterName = "Ada#1", fLastOnline = 0, nPresenceState = 1, strPublicNote = "brb",
			arCharacters = { { strCharacterName = "Adah", nLevel = 50, strWorldZone = "Illium" } } },
		{ nId = 22, strCharacterName = "Bo#2", fLastOnline = 0, nPresenceState = 2 },
		{ nId = 23, strCharacterName = "Cy#3", fLastOnline = 12 },
	} end,
	GetInviteList = function() return invites end,
	GetAccountInviteList = function() return accInvites end,
	GetPersonalStatus = function() return { nPresenceState = 0, strPublicNote = "", strDisplayName = "Me", bIgnoreStrangerInvites = false } end,
	AddByName = Call("AddByName"), AccountAddByEmail = Call("AccountAddByEmail"), Remove = Call("Remove"),
	RespondToInvite = Call("RespondToInvite"), AccountInviteRespond = Call("AccountInviteRespond"),
	InviteMarkSeen = Call("InviteMarkSeen"), AccountInviteMarkSeen = Call("AccountInviteMarkSeen"),
	SetPersonalPresenceState = Call("SetPersonalPresenceState"), SetPersonalIgnoreStrangersState = Call("SetPersonalIgnoreStrangersState"),
	SetPublicNote = Call("SetPublicNote"), SetPublicDisplayName = Call("SetPublicDisplayName"), AccountRemove = Call("AccountRemove"),
}
-- No guild, circle, community or house until the hosted tabs' checks.
local function Guild(e, name) return { GetType = function() return e end, GetName = function() return name end } end
local guilds, house = {}, false
GuildLib = { GuildType_Guild = 1, GuildType_Circle = 2, GuildType_Community = 7, GetGuilds = function() return guilds end }
HousingLib = { IsResidenceOwner = function() return house end }
local timers = {}
ApolloTimer = { Create = function(n, _, fn, h) timers[#timers + 1] = { n = n, fn = fn, h = h } return {} end }
local function RunTimers() local t = timers timers = {} for _, x in ipairs(t) do x.h[x.fn](x.h) end end
local registerMover, applyMover, moverAnchor = E.RegisterMover, E.ApplyMover, E.MoverAnchor
-- The real movers (EldanUI/Movers.lua: the saved place, the default's size), with the profile's table.
if not E.ApplyMover then dofile("EldanUI/Movers.lua") end
local realRegister = E.RegisterMover
E.db.profile.movers = E.db.profile.movers or {}
local movers, brokenFit = {}, nil
E.RegisterMover = function(self, k, w, l, d, f) movers[k] = d return realRegister(self, k, w, l, d, brokenFit or f) end
local display = { nWidth = 1920, nHeight = 1080 }
local getDisplaySize = Apollo.GetDisplaySize
Apollo.GetDisplaySize = function() return display end
E.db.profile.windows.social = { lines = true, sound = true, offline = true, openOnInvite = false }

-- Every build of the window records what is shown and written in it.
local function Hook(w)
	w.IsVisible = function(self) return self.shown end
	w.Close = function(self) self.shown = false end
	w.offsets, w.points = { -520, -260, -60, 260 }, { 0.5, 0.5, 0.5, 0.5 }
	w.GetAnchorOffsets = function(self) return unpack(self.offsets) end
	w.SetAnchorOffsets = function(self, l, t, r, b) self.offsets = { l, t, r, b } end
	w.GetAnchorPoints = function(self) return unpack(self.points) end
	w.SetAnchorPoints = function(self, a, b, c, d) self.points = { a, b, c, d } end
	local function Rec(x)
		x.shown = false
		x.Show = function(self, b) self.shown = b end
		x.SetText = function(self, s) self.text = s end
		x.GetText = function(self) return self.text or "" end
		x.Enable = function(self, b) self.enabled = b end
		x.SetTextColor = function(self, c) self.color = c end
		for _, k in ipairs(x.kids or {}) do Rec(k) end
	end
	Rec(w)
	w.shown = true -- a new form shows until hidden
end
local create = G.Create
G.Create = function(spec, parent, ...) local w = create(spec, parent, ...) if w.name == "EldanSocial" then Hook(w) end return w end
-- Each form keeps its handler table, so a test can send a window the client's own events (Signal).
local loadForm = Apollo.LoadForm
Apollo.LoadForm = function(xml, name, parent, h) local w = loadForm(xml, name, parent, h) w.handler = h return w end
local function Signal(w, strEvent, ...)
	local root = w
	while not rawget(root, "handler") do root = rawget(root, "parent") end
	for _, n in ipairs(w.node) do
		if n.__XmlNode == "Event" and n.Name == strEvent then return root.handler[n.Function](root.handler, ...) end
	end
	error("no " .. strEvent .. " on " .. tostring(w.name))
end
local registerEvent, registered = Apollo.RegisterEventHandler, {}
Apollo.RegisterEventHandler = function(ev, fn) registered[ev] = fn end

EldanUI_Windows = { parts = {} }
dofile("EldanUI_Windows/Social.lua")
local S = EldanUI_Windows.parts[1]
S:OnLoad(E)
Apollo.RegisterEventHandler = registerEvent
local function F(name) return G.Find(S.wnd, name) end
local function Rows() return F("List").kids end
local function Text(row, name) return G.Find(row, name).node.Text end

-- The rows: online first, then by name (case aside); an ignore is never a friend.
local rows = S.FriendRows(list, true)
assert(#rows == 3 and rows[1].name == "bob" and rows[2].name == "Zed" and rows[3].name == "Abe", "online first, then by name: " .. rows[1].name .. rows[2].name .. rows[3].name)
assert(rows[3].info == "3 days ago" and rows[2].info == "Thayd" and rows[1].light ~= rows[3].light, "zone online, days ago offline")
assert(#S.FriendRows(list, false) == 2, "offline friends hidden when the setting is off")
-- An online friend with no zone in the list takes it from FriendshipLocation.
S:OnFriendshipLocation({ { nId = 3, strWorldZone = "Wilderrun" } })
assert(S.FriendRows(list, true, S.zones)[1].info == "Wilderrun", "the zone from FriendshipLocation")

-- Account friends: the light follows the presence (away, busy), offline grey with how long ago.
local acc = S.AccountRows(FriendshipLib.GetAccountList(), true)
assert(acc[1].name == "Ada#1" and acc[1].info == "Adah (50) Illium" and acc[1].account, "an account friend's characters under the name")
assert(acc[1].light == "ffe0a030" and acc[2].light == "ffe04848" and acc[3].light == "ff6e6e6e" and acc[3].info == "12 days ago", "lights: away amber, busy red, offline grey")
-- Invisible (nPresenceState 3, fLastOnline 0, a character: what the client sends) shows as offline: grey, no character,
-- and hidden with offline friends off.
local ghost = { nId = 24, strCharacterName = "Gil#5", fLastOnline = 0, nPresenceState = FriendshipLib.AccountPresenceState_Invisible,
	arCharacters = { { strCharacterName = "Gilly", nLevel = 50, strWorldZone = "Thayd" } } }
local inv = S.AccountRows({ ghost }, true)
assert(#inv == 1 and not inv[1].online and inv[1].light == "ff6e6e6e" and not inv[1].info:find("Gilly", 1, true), "invisible: offline, grey, no character")
assert(#S.AccountRows({ ghost }, false) == 0, "invisible: hidden with offline friends off")

-- Ignored: ignores and rivals, each marked; Remove removes that type.
local ign = S.IgnoredRows(list, function(id, e) calls[#calls + 1] = { "Remove", id, e } end)
assert(#ign == 2 and ign[1].name == "Ian" and ign[1].mark == "Ignored" and ign[2].name == "Rex" and ign[2].mark == "Rival", "ignores and rivals marked")
ign[2].buttons[1][2]()
assert(Called("Remove")[2] == 5 and Called("Remove")[3] == 3, "Remove takes the rival type")

-- The window: the Social key opens it on Friends, in the order above.
S:OnToggleSocialWindow()
assert(S.wnd.shown and S.tab == "Friends" and #Rows() == 3, "opens on Friends")
assert(Text(Rows()[1], "Info") == "Wilderrun", "an empty zone in the list is no zone: " .. Text(Rows()[1], "Info"))
assert(Text(Rows()[1], "Name") == "bob" and Text(Rows()[3], "Info"):find("met in Algoroc", 1, true), "rows drawn with the note")
assert(S.wnd.node.Escapable == "1", "Escape closes it")
assert(F("Count").text == "2 online", "online count in the title: " .. tostring(F("Count").text))
-- A double-click whispers; a right-click opens the client's friend menu.
local r1 = Rows()[1]
S:Row(1, S.rows[1], E:Theme()).on.MouseButtonDown(r1, r1, 0, 0, 0, true)
assert(Fired("GenericEvent_ChatLogWhisper")[2] == "bob", "double-click whispers")
S:Row(1, S.rows[1], E:Theme()).on.MouseButtonDown(r1, r1, 1, 0, 0, false)
assert(Fired("GenericEvent_NewContextMenuFriend")[3] == 3, "right-click: the friend menu")
local nWhispers = #fired
S:Row(1, S.rows[1], E:Theme()).on.MouseButtonDown(r1, r1, 0, 0, 0, false)
assert(#fired == nWhispers, "a single click does not whisper")
-- Account: an account friend's whisper goes to the account.
S:ShowTab("Account")
assert(#Rows() == 3, "account rows")
S:Whisper(S.rows[1])
assert(Fired("Event_EngageAccountWhisper")[2] == "Ada#1", "account whisper")
-- Removing an account friend: the client's menu asks the friends list (us) to confirm; Cancel sends nothing.
assert(registered.EventGeneric_ConfirmRemoveAccountFriend == "OnEventGeneric_ConfirmRemoveAccountFriend", "the confirm event is ours")
S:OnEventGeneric_ConfirmRemoveAccountFriend(22)
assert(G.Find(S.wndConfirm, "Question").node.Text == "Remove Bo#2 from your account friends?" and not Called("AccountRemove"), "asks first")
local no = G.Find(S.wndConfirm, "No")
Signal(no, "MouseButtonUp", no, no, 0)
assert(not Called("AccountRemove"), "Cancel removes nothing")
S:OnEventGeneric_ConfirmRemoveAccountFriend(22)
local yes = G.Find(S.wndConfirm, "Yes")
timers = {}
Signal(yes, "MouseButtonUp", yes, yes, 0)
assert(#timers == 1 and timers[1].fn == "Fill", "Remove: the list drawn again a moment later")
assert(Called("AccountRemove") and Called("AccountRemove")[2] == 22, "Remove removes that account friend")
-- Offline friends hidden by the setting.
E.db.profile.windows.social.offline = false
S:ShowTab("Friends")
assert(#Rows() == 2, "offline friends hidden")
E.db.profile.windows.social.offline = true

-- Requests: the Menu alert counts the new ones; the tab marks them seen; Accept answers Accept.
S:Alert()
assert(Fired("InterfaceMenuList_AlertAddOn")[3][1] == true and Fired("InterfaceMenuList_AlertAddOn")[3][3] == 1, "the alert lit with one new request")
S:ShowTab("Requests")
assert(Called("InviteMarkSeen")[2] == 7 and Fired("EventGeneric_FriendInviteSeen") and Fired("InterfaceMenuList_AlertAddOn")[3][1] == false and Fired("InterfaceMenuList_AlertAddOn")[3][3] == 0, "seen when the tab opens: the alert out")
assert(Text(Rows()[1], "Info"):find("7 days left", 1, true), "days left: " .. Text(Rows()[1], "Info"))
-- A double-click on a request or an ignore whispers nobody.
local nFired = #fired
Signal(Rows()[1], "MouseButtonDown", Rows()[1], Rows()[1], 0, 0, 0, true)
S:ShowTab("Ignored")
Signal(Rows()[1], "MouseButtonDown", Rows()[1], Rows()[1], 0, 0, 0, true)
assert(#fired == nFired, "no whisper from Requests or Ignored")
-- Every row action draws the list again a moment later (the client's list lags it).
local function Later(what) assert(#timers == 1 and timers[1].fn == "Fill", what .. ": drawn again a moment later") timers = {} end
timers = {}
S.rows[1].buttons[1][2]()
Later("Remove on Ignored")
S:ShowTab("Requests")
S.rows[1].buttons[1][2]()
local c = Called("RespondToInvite")
assert(c[2] == 7 and c[3] == FriendshipLib.FriendshipResponse_Accept, "Accept answers Accept")
Later("Accept")
S.rows[1].buttons[2][2]()
assert(calls[#calls - 1][1] == "RespondToInvite" and calls[#calls - 1][3] == FriendshipLib.FriendshipResponse_Mutual, "Add back answers Mutual")
-- An account request: Accept answers true.
accInvites = { { nId = 8, strDisplayName = "Dee#4", bIsNew = true } }
S:ShowTab("Requests")
assert(Called("AccountInviteMarkSeen")[2] == 8 and #Rows() == 2, "account request seen and listed")
timers = {}
S.rows[2].buttons[1][2]()
assert(Called("AccountInviteRespond")[2] == 8 and Called("AccountInviteRespond")[3] == true, "account Accept")
Later("the account Accept")
-- The client's list lags its events: Decline, then FriendshipInviteRemoved while the invite is still listed; a moment
-- later the list is right and the row goes (a client check: 1 entry at the event, 0 after 0.2 s).
local fresh = invites
invites = { invites[1] }
S:ShowTab("Requests")
local nRows = #Rows()
timers = {}
S.rows[1].buttons[3][2]()
assert(calls[#calls - 1][1] == "RespondToInvite" and calls[#calls - 1][3] == FriendshipLib.FriendshipResponse_Decline, "Decline answers Decline")
S[registered.FriendshipInviteRemoved](S)
assert(#Rows() == nRows, "at the event the client still lists it")
invites = {}
RunTimers()
assert(#Rows() == nRows - 1, "a moment later: drawn again without it (" .. #Rows() .. " rows)")
-- The same after every list event: the account Accept (FriendshipAccountInviteRemoved), Remove Friend (FriendshipRemove)
-- and Remove Account Friend (FriendshipAccountFriendRemoved).
for _, ev in ipairs({ "FriendshipAccountInviteRemoved", "FriendshipRemove", "FriendshipAccountFriendRemoved" }) do
	timers = {}
	S[registered[ev]](S)
	assert(#timers == 1 and timers[1].fn == "Fill" and timers[1].n >= 0.2 and timers[1].n <= 1, ev .. ": drawn again after the 0.2 s lag, within a second")
end
invites = fresh

-- A new request: a line in chat, the alert; with the setting, the window opens on Requests.
S.wnd:Close()
invites[2] = { nId = 9, strCharacterName = "Ola", bIsNew = true }
S:OnFriendshipInvitesRecieved({ invites[2] })
assert(posted[#posted] == "Ola wants to be your friend: /eui social" and Fired("InterfaceMenuList_AlertAddOn")[3][3] == 1 and not S.wnd.shown, "a new request: line and alert")
E.db.profile.windows.social.openOnInvite = true
invites[3] = { nId = 10, strCharacterName = "Pip", bIsNew = true }
S:OnFriendshipInvitesRecieved({ invites[3] })
assert(S.wnd.shown and S.tab == "Requests", "opens on Requests with the setting")
E.db.profile.windows.social.openOnInvite = false

-- Online and offline: one line each, with the sound; none when the setting is off; an ignore's says nothing.
posted = {}
S:OnFriendshipUpdateOnline(2)
list[2].fLastOnline = 0.01
S:OnFriendshipUpdateOnline(2)
assert(#posted == 2 and posted[1] == "Zed has come online." and posted[2] == "Zed has gone offline." and sounds == 2, "online and offline lines: " .. #posted)
S:OnFriendshipUpdateOnline(4)
assert(#posted == 2, "no line for an ignore")
E.db.profile.windows.social.lines = false
S:OnFriendshipUpdateOnline(2)
assert(#posted == 2 and sounds == 2, "none when off")
E.db.profile.windows.social.lines = true
E.db.profile.windows.social.sound = false
S:OnFriendshipUpdateOnline(2)
assert(#posted == 3 and sounds == 2, "a line without the sound")
E.db.profile.windows.social.sound = true
list[2].fLastOnline = 0

-- A request's result, in the client's words (a name that differs from the result's: AlreadyFriendsMsg).
S:OnFriendshipResult("0", FriendshipLib.FriendshipResult_PlayerNotFound)
S:OnFriendshipResult("0", FriendshipLib.FriendshipResult_PlayerAlreadyFriend)
S:OnFriendshipResult("0", FriendshipLib.FriendshipResult_MaxFriends)
assert(posted[4] == "Player not found." and posted[5] == "Already friends." and posted[6] == "Friends: MaxFriends", "result texts: " .. tostring(posted[6]))

-- Adding: an invalid name sends nothing; a valid one sends AddByName with the type; an email for an account friend.
local nCalls = #calls
for _, bad in ipairs({ "", "x1!", "  ", "a@b" }) do
	S:Entry():SetText(bad)
	S:Add(FriendshipLib.CharacterFriendshipType_Friend)
end
assert(#calls == nCalls, "an invalid name sends nothing")
S:Entry():SetText("  Mira Vale ")
S:Add(FriendshipLib.CharacterFriendshipType_Rival)
c = calls[#calls]
assert(c[1] == "AddByName" and c[2] == 3 and c[3] == "Mira Vale" and S:Entry():GetText() == "", "adds a rival by name")
S:Entry():SetText("Mira")
S:AddAccount()
assert(calls[#calls][1] == "AddByName", "not an email: nothing sent")
S:Entry():SetText("mira@example.com")
S:AddAccount()
assert(calls[#calls][1] == "AccountAddByEmail" and calls[#calls][2] == "mira@example.com", "account friend by email")

-- Your note and name: sent when changed and the client's check passes; never an unchanged one or an empty name.
nCalls = #calls
S:SetStatus("strPublicNote", "  ")
S:SetStatus("strDisplayName", " Me ")
S:SetStatus("strDisplayName", "")
assert(#calls == nCalls, "unchanged or empty: nothing sent")
local userText, isValid, filter = GameLib.CodeEnumUserText, GameLib.IsTextValid, GameLib.CodeEnumUserTextFilterClass
GameLib.CodeEnumUserText = { FriendshipAccountPublicNote = 1, FriendshipAccountName = 2 }
GameLib.CodeEnumUserTextFilterClass = { Strict = 0 }
local checked
GameLib.IsTextValid = function(str, e) checked = e return not str:find("bad", 1, true) and e ~= nil end
S:SetStatus("strPublicNote", "bad words")
S:SetStatus("strDisplayName", "bad")
assert(#calls == nCalls, "the client refuses: nothing sent")
local edit = G.Find(G.Find(F("PublicNote"), "Input"), "Edit")
edit:SetText(" back soon ")
Signal(edit, "EditBoxReturn", edit, edit)
assert(calls[#calls][1] == "SetPublicNote" and calls[#calls][2] == "back soon" and checked == 1, "the note field sends a new note, checked as a note")
S:SetStatus("strDisplayName", "Mia")
assert(calls[#calls][1] == "SetPublicDisplayName" and calls[#calls][2] == "Mia" and checked == 2, "a new name, checked as a name")
GameLib.CodeEnumUserText, GameLib.IsTextValid, GameLib.CodeEnumUserTextFilterClass = userText, isValid, filter

-- Every setting has its entry.
for k in pairs(S.defaults) do
	local found = false
	for _, o in ipairs(S:Options()) do if o.path == "windows.social." .. k then found = true end end
	assert(found, "a settings entry for " .. k)
end

-- Loading: until the list is in, a line says so.
loaded = false
S:ShowTab("Friends")
assert(#Rows() == 1 and Rows()[1].node.Text == "The friends list is loading.", "loading")
loaded = true

-- Opening events: each on its tab; the Menu entry; /eui social toggles.
S:OnGenericEvent_OpenFriendsPanel()
assert(S.tab == "Friends" and S.wnd.shown, "the friends panel event")
assert(Fired("InterfaceMenuList_NewAddOn")[3][1] == "ToggleSocialWindow" and Fired("InterfaceMenuList_NewAddOn")[3][2] == "Social", "listed in the Menu, with the Social key")
E.slash.social("")
assert(not S.wnd.shown, "/eui social toggles it shut")
-- A new look rebuilds it: open, it stays open on its tab.
S:Open("Account")
S:Build()
assert(S.wnd.shown and S.tab == "Account" and #Rows() == 3, "a rebuild keeps it open")
local d = movers.social()
assert(d[7] - d[5] == 460 and d[8] - d[6] == 520, "the mover is the window's size")
S.wnd:Close()

-- The hosted tabs: a guild, two circles, a community; no house.
local guild, c1, c2, comm = Guild(1, "The Guild"), Guild(2, "Crafters"), Guild(2, "Raiders"), Guild(7, "Hilltop")
guilds = { guild, c1, Guild(4, "An arena team"), c2, comm }
local function Count(name) local n = 0 for _, f in ipairs(fired) do if f[1] == name then n = n + 1 end end return n end
-- How many panes a stock addon holds: each Initialize without a Destroy before the next adds its rows again.
local function Live(x) return Count("GenericEvent_Initialize" .. x) - Count("GenericEvent_Destroy" .. x) end
fired = {}
S:OnGenericEvent_OpenGuildPanel()
local init = Fired("GenericEvent_InitializeGuild")
assert(S.tab == "Guild" and init and init[2] == F("PaneGuild") and init[3] == guild, "the Guild tab: the stock pane in ours, with the guild")
assert(F("PaneGuild").shown and not F("List").shown and not F("Footer").shown and not F("PaneCircle").shown, "only the pane shows")
-- The stock panes are laid out for about 880 px: the window widens while one shows, from where it stands, and goes
-- back on our own tabs (a client check: the Guild Info news column and the Roster's Class column were cut off).
local o = S.wnd.offsets
assert(o[3] - o[1] == 900 and o[1] == -520, "a stock pane: 900 px wide, the left edge kept (" .. (o[3] - o[1]) .. ")")
-- Move mode: the handle is the frame's width now, and moving it keeps that width.
local ma = E:MoverAnchor("social")
assert(ma[7] - ma[5] == 900, "the mover's handle is 900 wide while a stock pane shows")
E.db.profile.movers.social = { 0.5, 0.5, 0.5, 0.5, -400, -260, 60, 260 } -- dragged by the handle
E:ApplyMover("social")
o = S.wnd.offsets
assert(o[1] == -400 and o[3] - o[1] == 900, "dragged: still 900 wide (" .. (o[3] - o[1]) .. ")")
S:ShowTab("Friends")
o = S.wnd.offsets
assert(o[3] - o[1] == 460 and o[1] == -400, "our own tab: back to 460 px at its place (" .. (o[3] - o[1]) .. ")")
-- Placed at the right of a 1920 px screen (left edge at 1460): widened, it moves left to fit; back, it returns.
E.db.profile.movers.social = { 0.5, 0.5, 0.5, 0.5, 500, -260, 960, 260 }
S:ShowTab("Guild")
o = S.wnd.offsets
assert(o[3] == 960 and o[1] == 60, "widened at the screen's right: right edge on the screen's (" .. o[1] .. ", " .. o[3] .. ")")
assert(o[2] == -260 and o[4] == 260, "moved left only: the top and bottom stay (" .. o[2] .. ", " .. o[4] .. ")")
S:ShowTab("Friends")
o = S.wnd.offsets
assert(o[1] == 500 and o[3] == 960, "back on Friends: where the player put it")
-- Move mode there with the Guild tab open: the handle is on the window (1020..1920), not at the saved place
-- (1460..2360); a drag that leaves it off the right edge puts both back on the screen.
S:ShowTab("Guild")
local hspec, gCreate = nil, G.Create
G.Create = function(spec) hspec = spec
	local h = { offsets = {}, GetAnchorPoints = function() return 0.5, 0.5, 0.5, 0.5 end }
	h.GetAnchorOffsets = function(self) return unpack(self.offsets) end
	h.SetAnchorOffsets = function(self, l, t, r, b) self.offsets = { l, t, r, b } end
	return h
end
E:BuildHandle("social", E:Theme())
G.Create = gCreate
assert(hspec.anchor[5] == 60 and hspec.anchor[7] == 960, "Move mode while shifted: the handle over the window (" .. hspec.anchor[5] .. ", " .. hspec.anchor[7] .. ")")
local h = E.movers.social.handle
h.offsets = { 480, -260, 1380, 260 } -- dragged: its left edge at 1440, 420 px off the right
hspec.on.WindowMove(h, h)
o = S.wnd.offsets
assert(o[1] == 60 and o[3] == 960, "dragged off the edge: the window on the screen (" .. o[1] .. ", " .. o[3] .. ")")
assert(h.offsets[1] == 60 and h.offsets[3] == 960, "dragged off the edge: the handle follows the window (" .. h.offsets[1] .. ")")
E.movers.social.handle = nil
-- The resolution drops from 1920 to 1280 while wide: the window moves to fit the new screen.
E.db.profile.movers.social = { 0.5, 0.5, 0.5, 0.5, 500, -260, 960, 260 }
S:ShowTab("Guild")
display = { nWidth = 1280, nHeight = 720 }
S[registered.ResolutionChanged](S, 1280, 720)
o = S.wnd.offsets
assert(o[3] == 640 and o[1] == -260, "1920 to 1280: right edge on the new screen's (" .. o[1] .. ", " .. o[3] .. ")")
display = { nWidth = 1920, nHeight = 1080 }
S:ShowTab("Friends")
display = { nWidth = 800, nHeight = 600 } -- a screen narrower than the frame: no further than its left edge
S:ShowTab("Guild")
assert(S.wnd.offsets[1] == -400, "never past the screen's left edge (" .. S.wnd.offsets[1] .. ")")
display = { nWidth = 1920, nHeight = 1080 }
E.db.profile.movers.social = nil
S:ShowTab("Guild")
S:ShowTab("Guild")
S:Refresh()
assert(Count("GenericEvent_InitializeGuild") == 1, "built once only")
-- The second row: Guild, the two circles by name, Neighbors (greyed, no house), Community; no third circle.
assert(F("TabCircle1").shown and F("TabCircle2").shown and not F("TabCircle3").shown and F("TabCommunity").shown, "the tabs you have")
assert(G.Find(F("TabCircle2"), "Label").text == "Raiders" and F("TabNeighbors").enabled == false, "circle names; Neighbors greyed")
local seven = {}
for i = 1, 7 do seven[i] = Guild(2, "C" .. i) end
local keep = guilds
guilds = seven
assert(#S.Guilds().circles == 5, "five circles at most (a sixth has no tab)")
guilds = keep
-- Circles: one pane, built again for another circle.
S:ShowTab("Circle", 2)
assert(Fired("GenericEvent_InitializeCircles")[3] == c2 and Fired("GenericEvent_InitializeCircles")[2] == F("PaneCircle"), "the second circle")
assert(Live("Circles") == 1, "one circle pane")
S:ShowTab("Circle", 1)
assert(Live("Circles") == 1 and fired[#fired - 1][1] == "GenericEvent_DestroyCircles", "another circle: the old one let go first")
S:ShowTab("Circle", 1)
S:ShowTab("Circle", 2)
S:ShowTab("Circle", 1)
assert(Count("GenericEvent_InitializeCircles") == 4 and Live("Circles") == 1 and Fired("GenericEvent_InitializeCircles")[3] == c1, "circle 2, 1, 2, 1: one pane at a time")
-- Only the circle showing is in the accent; on another tab neither is (a client check: both stayed blue).
local function Colour(tab) return G.Find(F("Tab" .. tab), "Label").color end
local theme = E:Theme()
assert(Colour("Circle1") == theme.accent and Colour("Circle2") == theme.text, "circle 1 showing: circle 2 not selected")
S:ShowTab("Circle", 2)
assert(Colour("Circle2") == theme.accent and Colour("Circle1") == theme.text, "circle 2 showing: circle 1 not selected")
S:ShowTab("Account")
assert(Colour("Circle1") == theme.text and Colour("Circle2") == theme.text and Colour("Account") == theme.accent, "the Account tab: no circle selected")
S:ShowTab("Circle", 1)
-- Neighbors without a house: back to Friends, nothing built.
S:ShowTab("Neighbors")
assert(S.tab == "Friends" and Count("GenericEvent_InitializeNeighbors") == 0 and F("List").shown, "no house: no Neighbors")
house = true
S:ShowTab("Neighbors")
assert(Count("GenericEvent_InitializeNeighbors") == 1 and F("TabNeighbors").enabled == true, "with a house")
-- Closed: the built panes are told (not the others); opened again, built again.
-- (The client's own close: Escape or x send WindowClosed.)
S.wnd:Close()
Signal(S.wnd, "WindowClosed", S.wnd, S.wnd)
assert(Live("Guild") == 0 and Live("Circles") == 0 and Live("Neighbors") == 0 and Count("GenericEvent_DestroyCommunities") == 0,
	"closing destroys what was built")
S:OnToggleGuild()
assert(S.wnd.shown and Count("GenericEvent_InitializeGuild") == 2, "the guild key opens it on Guild, built again")
S:OnToggleGuild()
assert(not S.wnd.shown, "and toggles it shut")
-- Open on another tab, the guild key switches to Guild.
S:Open("Friends")
S:OnToggleGuild()
assert(S.wnd.shown and S.tab == "Guild", "the guild key on Friends shows Guild")
-- Another guild while its tab is open: the old pane let go first; the same guild (a new object) is not built again.
local nInit = Count("GenericEvent_InitializeGuild")
guilds = { Guild(1, "The Guild"), c1, c2, comm }
S:Refresh()
assert(Count("GenericEvent_InitializeGuild") == nInit, "the same guild: not built again")
guilds = { Guild(1, "New Guild"), c1, c2, comm }
S:Refresh()
assert(Live("Guild") == 1 and Count("GenericEvent_InitializeGuild") == nInit + 1, "a new guild: built once, the old one let go")
S.wnd:Close()
-- No guild: the Guild key opens on Friends, and a second press closes it.
guilds = { c1, c2, comm }
S:OnToggleGuild()
assert(S.wnd.shown and S.tab == "Friends", "no guild: the guild key opens Friends")
S:OnToggleGuild()
assert(not S.wnd.shown, "no guild: the guild key again closes it")
guilds = { guild, c1, c2, comm }
-- Leaving the guild while on its tab: back to Friends.
S:Open("Guild")
guilds = { c1, c2, comm }
S:Refresh()
assert(S.tab == "Friends" and not F("TabGuild").shown and F("List").shown, "no guild: Friends")
-- A rebuild (a new look) on a hosted tab: the old pane is let go, the new one built.
S:ShowTab("Community")
local nDestroy = Count("GenericEvent_DestroyCommunities")
S:Build()
assert(Count("GenericEvent_DestroyCommunities") == nDestroy + 1 and Fired("GenericEvent_InitializeCommunities")[2] == F("PaneCommunity"), "a rebuild moves the pane")
S.wnd:Close()

-- Who: a /who answer (from the tab or typed in chat) opens the window on Who with its rows, by name.
local commands = {}
ChatSystemLib.Command = function(str) commands[#commands + 1] = str end
S:OnWhoResponse({ { strName = "Zia", nLevel = 22, eClassId = 2, strZone = "Galeras", strRace = "Aurin", strClass = "Esper", strPath = "Explorer" },
	{ strName = "Ana", nLevel = 50, eClassId = 3, strZone = "Thayd" } })
assert(S.wnd.shown and S.tab == "Who" and #Rows() == 2 and Text(Rows()[1], "Name") == "Ana" and Text(Rows()[2], "Info") == "Galeras", "a /who answer opens Who")
assert(F("WhoBar").shown and not F("Footer").shown and S.rows[2].tip == "Aurin Esper Explorer", "the search bar, not the footer")
-- The search goes to the server as /who; an empty one asks for your zone.
S:WhoEntry():SetText(" 20-30 ")
S:Who(S:WhoEntry():GetText())
S:Who("")
assert(commands[1] == "/who 20-30" and commands[2] == "/who", "search: " .. tostring(commands[1]))
-- A click whispers; a right-click opens the client's player menu.
local who1 = Rows()[1]
S:Row(1, S.rows[1], E:Theme()).on.MouseButtonUp(who1, who1, 0)
assert(Fired("GenericEvent_ChatLogWhisper")[2] == "Ana", "a click on a Who row whispers")
S:Row(1, S.rows[1], E:Theme()).on.MouseButtonDown(who1, who1, 1, 0, 0, false)
local m = Fired("GenericEvent_NewContextMenuPlayerDetailed")
assert(m and m[3] == "Ana", "right-click: the player menu")
-- The Who key toggles it on Who; on another tab it switches to Who.
S:OnToggleWhoWindow()
assert(not S.wnd.shown, "the Who key closes it")
S:OnToggleWhoWindow()
assert(S.wnd.shown and S.tab == "Who", "and opens it on Who")
S:ShowTab("Friends")
S:OnToggleWhoWindow()
assert(S.wnd.shown and S.tab == "Who", "the Who key on Friends shows Who")
S:OnToggleSocialWindow()
assert(not S.wnd.shown, "the Social key closes it on any tab")

-- The Panels data texts: a left click opens the window on Friends or Guild, a right click keeps the whisper list.
local registerAddon, P = Apollo.RegisterAddon, nil
Apollo.RegisterAddon = function(a) P = a end
dofile("EldanUI_Panels/Panels.lua")
Apollo.RegisterAddon = registerAddon
local listed = 0
P.ShowList = function() listed = listed + 1 end
P.Click(P.DT.friends, nil, GameLib.CodeEnumInputMouse.Left)
assert(Fired("GenericEvent_OpenFriendsPanel") and listed == 0, "Friends: left click opens the window")
P.Click(P.DT.guild, nil, GameLib.CodeEnumInputMouse.Left)
assert(Fired("GenericEvent_OpenGuildPanel") and listed == 0, "Guild: left click opens the window")
P.Click(P.DT.friends, nil, GameLib.CodeEnumInputMouse.Right)
P.Click(P.DT.guild, nil, GameLib.CodeEnumInputMouse.Right)
assert(listed == 2, "right click: the whisper list")
local nClick = 0
P.Click({ click = function() nClick = nClick + 1 end }, nil, GameLib.CodeEnumInputMouse.Left)
P.Click({ click = function() nClick = nClick + 1 end }, nil, GameLib.CodeEnumInputMouse.Right)
assert(nClick == 1, "a data text with no window: left click as before, right click nothing")
-- The Menu: every entry shows its key on hover (its binding, the entry's second parameter); none when unbound or
-- without a binding (a client check: hovering Social showed no key).
STR.HUDAlert_Unbound = "<Unbound>"
local keyBinding = GameLib.GetKeyBinding
GameLib.GetKeyBinding = function(s) -- a binding name it does not know gives a key too: only P.Key's guard stops it
	if s == nil or s == "" then return "Ctrl+X" end
	return ({ Social = "O", ToggleBags = "B", Blank = "" })[s] or "<Unbound>"
end
Apollo.GetDisplaySize = Apollo.GetDisplaySize or function() return { nWidth = 1920, nHeight = 1080 } end
P.Build = function() end -- only the Menu here: no panels or bars
P:OnLoad()
P.menu = {}
P:OnNewAddon("Social", { "ToggleSocialWindow", "Social", "icon" })
P:OnNewAddon("Bags", { "ToggleBags", "ToggleBags", "icon" })
P:OnNewAddon("Map", { "ToggleMap", "ToggleMap", "icon" })
P:OnNewAddon("Mail", { "ToggleMail", "", "icon" })
P:OnNewAddon("Note", { "ToggleNote" })
P:OnNewAddon("Odd", { "ToggleOdd", "Blank", "icon" })
local from = { GetAnchorOffsets = function() return 10, 900 end, GetAnchorPoints = function() return 0, 0 end, GetParent = function() return nil end }
P.popup = nil
P:ShowMenu(from)
local tips = {}
for i = 1, 8 do
	local row = G.Find(P.popup, "Row" .. i)
	tips[G.Find(row, "Label").node.Text] = row.node.Tooltip
end
assert(tips.Social == "Key: O" and tips.Bags == "Key: B", "a bound entry shows its key: " .. tostring(tips.Social) .. ", " .. tostring(tips.Bags))
assert(tips.Map == "" and tips.Mail == "" and tips.Note == "" and tips.Odd == "",
	"unbound, no binding, or an empty key: no key (" .. table.concat({ tostring(tips.Map), tostring(tips.Mail), tostring(tips.Note), tostring(tips.Odd) }, ", ") .. ")")
P:ClosePopup()
GameLib.GetKeyBinding = keyBinding

-- A fit that errors: Social is still built and hidden at load, and Move mode still gives a later frame its handle and
-- makes the Done bar.
S.wnd:Close()
brokenFit = function() error("a broken fit") end
assert(pcall(S.Build, S) and not S.wnd.shown, "a fit that errors: the window is built, hidden")
local un = E:MoverAnchor("social")
assert(type(un) == "table" and un[5] == -520 and un[7] == -60, "a fit that errors: the place unfitted")
local laterWnd = { IsValid = function() return true end, SetAnchorPoints = function() end, SetAnchorOffsets = function() end }
E:RegisterMover("later", laterWnd, "Later", { 0, 0, 0, 0, 0, 0, 10, 10 })
assert(pcall(E.ToggleMoveMode, E, true), "a fit that errors: Move mode still turns on")
assert(E.movers.later.handle and E.wndMoveBar, "a fit that errors: the frame after it has its handle, and the Done bar is made")
E:ToggleMoveMode(false)
E:UnregisterMover("later")
brokenFit = nil
S:Build()
G.Create, E.RegisterMover, Apollo.GetString, Apollo.LoadForm, Apollo.GetDisplaySize = create, registerMover, getString, loadForm, getDisplaySize
E.ApplyMover, E.MoverAnchor = applyMover, moverAnchor
print("social tests passed")
