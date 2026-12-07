-- The social window (EldanUI_Windows/Social.lua) against the guide test's stub client (run after tests/levelup.lua):
-- the friends rows (online first, no ignores), account friends by presence, ignores and rivals, requests (respond,
-- seen, the Menu alert), the chat lines (online and offline, a request's result, a new request), adding by name and
-- by email, whisper and the friend menu, the open events, and a new look keeping it open.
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
	{ nId = 3, strCharacterName = "bob", bFriend = true, fLastOnline = 0, nLevel = 49, nClassId = 3 },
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
	SetPublicNote = Call("SetPublicNote"), SetPublicDisplayName = Call("SetPublicDisplayName"),
}
local registerMover = E.RegisterMover
local movers = {}
E.RegisterMover = function(_, k, _, _, d) movers[k] = d end
E.db.profile.windows.social = { lines = true, sound = true, offline = true, openOnInvite = false }

-- Every build of the window records what is shown and written in it.
local function Hook(w)
	w.IsVisible = function(self) return self.shown end
	w.Close = function(self) self.shown = false end
	local function Rec(x)
		x.shown = false
		x.Show = function(self, b) self.shown = b end
		x.SetText = function(self, s) self.text = s end
		x.GetText = function(self) return self.text or "" end
		for _, k in ipairs(x.kids or {}) do Rec(k) end
	end
	Rec(w)
end
local create = G.Create
G.Create = function(spec, parent, ...) local w = create(spec, parent, ...) if w.name == "EldanSocial" then Hook(w) end return w end

EldanUI_Windows = { parts = {} }
dofile("EldanUI_Windows/Social.lua")
local S = EldanUI_Windows.parts[1]
S:OnLoad(E)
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

-- Ignored: ignores and rivals, each marked; Remove removes that type.
local ign = S.IgnoredRows(list, function(id, e) calls[#calls + 1] = { "Remove", id, e } end)
assert(#ign == 2 and ign[1].name == "Ian" and ign[1].mark == "Ignored" and ign[2].name == "Rex" and ign[2].mark == "Rival", "ignores and rivals marked")
ign[2].buttons[1][2]()
assert(Called("Remove")[2] == 5 and Called("Remove")[3] == 3, "Remove takes the rival type")

-- The window: the Social key opens it on Friends, in the order above.
S:OnToggleSocialWindow()
assert(S.wnd.shown and S.tab == "Friends" and #Rows() == 3, "opens on Friends")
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
-- Offline friends hidden by the setting.
E.db.profile.windows.social.offline = false
S:ShowTab("Friends")
assert(#Rows() == 2, "offline friends hidden")
E.db.profile.windows.social.offline = true

-- Requests: the Menu alert counts the new ones; the tab marks them seen; Accept answers Accept.
S:Alert()
assert(Fired("InterfaceMenuList_AlertAddOn")[3][3] == 1, "the alert counts one new request")
S:ShowTab("Requests")
assert(Called("InviteMarkSeen")[2] == 7 and Fired("EventGeneric_FriendInviteSeen") and Fired("InterfaceMenuList_AlertAddOn")[3][3] == 0, "seen when the tab opens")
assert(Text(Rows()[1], "Info"):find("7 days left", 1, true), "days left: " .. Text(Rows()[1], "Info"))
S.rows[1].buttons[1][2]()
local c = Called("RespondToInvite")
assert(c[2] == 7 and c[3] == FriendshipLib.FriendshipResponse_Accept, "Accept answers Accept")
S.rows[1].buttons[2][2]()
assert(calls[#calls - 1][1] == "RespondToInvite" and calls[#calls - 1][3] == FriendshipLib.FriendshipResponse_Mutual, "Add back answers Mutual")
-- An account request: Accept answers true.
accInvites = { { nId = 8, strDisplayName = "Dee#4", bIsNew = true } }
S:ShowTab("Requests")
assert(Called("AccountInviteMarkSeen")[2] == 8 and #Rows() == 2, "account request seen and listed")
S.rows[2].buttons[1][2]()
assert(Called("AccountInviteRespond")[2] == 8 and Called("AccountInviteRespond")[3] == true, "account Accept")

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

-- Loading: until the list is in, a line says so.
loaded = false
S:ShowTab("Friends")
assert(#Rows() == 1 and Rows()[1].node.Text == "The friends list is loading.", "loading")
loaded = true

-- Opening events: each on its tab; the Menu entry; /eui social toggles.
S:OnGenericEvent_OpenFriendsPanel()
assert(S.tab == "Friends" and S.wnd.shown, "the friends panel event")
assert(Fired("InterfaceMenuList_NewAddOn")[3][1] == "ToggleSocialWindow", "listed in the Menu")
E.slash.social("")
assert(not S.wnd.shown, "/eui social toggles it shut")
-- A new look rebuilds it: open, it stays open on its tab.
S:Open("Account")
S:Build()
assert(S.wnd.shown and S.tab == "Account" and #Rows() == 3, "a rebuild keeps it open")
local d = movers.social()
assert(d[7] - d[5] == 460 and d[8] - d[6] == 520, "the mover is the window's size")
S.wnd:Close()

G.Create, E.RegisterMover, Apollo.GetString = create, registerMover, getString
print("social tests passed")
