-- Eldan UI chat: replaces the stock ChatLog. One window with tabs (General, Combat, Whispers, Loot), short
-- channel names ([G], [P]), class-coloured names, timestamps, clickable item / quest / article links and
-- web addresses, copy chat, history kept across /reloadui, and a sound on whispers.
--
-- What other windows expect from ChatLog is kept: slash commands (ChatSystemLib.SplitInput / Command),
-- the GenericEvent_LinkItemToChat / QuestLink / ArchiveArticleLink / ChatLogWhisper events, the reply key,
-- chat bubbles over speakers, and the loot, crafting and XP lines (posted to the Loot channel).

local C = {}
local E, G, L, T

local STRINGS = {
	LootOther = "%s receives %s",
	Chat = "Chat", ChatTabs = "Tabs", TabGeneral = "General", TabCombat = "Combat", TabWhispers = "Whispers", TabLoot = "Loot",
	ChatFont = "Font", FontSmall = "Small", FontMedium = "Medium", FontLarge = "Large", ChatTimestamps = "Timestamps",
	ChatWhisperSound = "Sound on whispers", ChatHeight = "Height", ChatSide = "Dock above", SideLeft = "Left panel",
	SideRight = "Right panel", ChatLines = "Lines kept per tab", Copy = "Copy", CopyTitle = "Select the text and press Ctrl+C.",
	UrlTitle = "Copy the address with Ctrl+C and paste it into your browser.", Close = "Close",
	WhisperTo = "To ", WhisperFrom = "From ", ChatUnknownCommand = "Unknown command: /%s",
	TellFailed = "%s is not online.", ChatJoined = "Joined channel %s.", ChatLeft = "Left channel %s.",
	ChatError = "Chat: %s refused the message (error %d).",
	StepChat = "Chat", StepChatText = "Pick the chat tabs, the text size and where the chat sits. You can change all of it later in the settings, and drag the chat in move mode.",
}

local TABS = { "general", "combat", "whispers", "loot" }
local TAB_LABEL = { general = "TabGeneral", combat = "TabCombat", whispers = "TabWhispers", loot = "TabLoot" }
local FONTS = { small = "CRB_InterfaceSmall", medium = "CRB_InterfaceMedium", large = "CRB_InterfaceLarge" }
local TABROW, INPUT, MAXLINKS = 20, 22, 1000

local function Cfg() return E.db.profile.chat end

-- Channel types, read at load (the ChatChannel_* names are not in the client's documentation).
local CH = {}
local function InitChannels()
	for _, strName in ipairs({ "Command", "System", "Debug", "Loot", "Combat", "Whisper", "AccountWhisper", "Say", "Emote",
			"AnimatedEmote", "Society" }) do
		CH[strName] = ChatSystemLib["ChatChannel_" .. strName]
	end
end

-- Which tabs a channel type goes to. General takes everything but combat and loot while those tabs are on.
function C:TabsFor(eType)
	local tabs, c = {}, Cfg().tabs
	if eType == CH.Combat then
		if c.combat then tabs[#tabs + 1] = "combat" end
		return tabs
	end
	if eType == CH.Loot and c.loot then
		tabs[#tabs + 1] = "loot"
	else
		tabs[#tabs + 1] = "general"
	end
	if (eType == CH.Whisper or eType == CH.AccountWhisper) and c.whispers then tabs[#tabs + 1] = "whispers" end
	return tabs
end

-- Colours -----------------------------------------------------------------------------------------

local QUALITY = {}
local function QualityColor(item)
	if not next(QUALITY) then
		for strName, n in pairs(Item.CodeEnumItemQuality or {}) do QUALITY[n] = "ItemQuality_" .. strName end
	end
	return QUALITY[item:GetItemQuality() or 0] or "ffffffff"
end

-- Channel colours: the client's own named colours where it has them.
local CHANNEL_COLOR = { Whisper = "ffff80ff", AccountWhisper = "ff80c0ff", Say = "ffffffff", Emote = "ffff9040",
	AnimatedEmote = "ffff9040", Loot = "ff60c060", System = "ffffd040", Command = "ffffd040", Debug = "ff9a9a9a",
	Combat = "ffc0c0c0", Society = "ff80ff80" }

function C:ChannelColor(eType)
	for strName, n in pairs(CH) do
		if n == eType and CHANNEL_COLOR[strName] then return CHANNEL_COLOR[strName] end
	end
	return "ffa0d0ff"
end

-- Class of a name, from the units seen speaking (whispers and far-away speakers have none).
function C:NameColor(strName, unit)
	if unit and unit.GetClassId and unit:IsACharacter() then self.classes[strName] = unit:GetClassId() end
	local id = self.classes[strName]
	return id and E:ClassColor(id) or "ffd0d0d0"
end

-- Lines ------------------------------------------------------------------------------------------
-- A line is plain data (so it can be saved): { stamp, label, name, nameColor, prefix, parts = { {text, color,
-- link} } }. A link is a number into self.links; after a reload the links are gone and show as text.

function C:SaveLink(tLink)
	self.nextLink = self.nextLink + 1
	self.links[self.nextLink] = tLink
	self.links[self.nextLink - MAXLINKS] = nil
	return self.nextLink
end

local function Stamp()
	local t = GameLib.GetLocalTime() or {}
	local p = E.db.profile.panels
	return T.Clock(t.nHour or 0, t.nMinute or 0, not p or p.clock24 ~= false) .. " "
end

-- Text parts of one message segment, web addresses split out as links.
function C:TextParts(parts, strText, strColor)
	for _, p in ipairs(T.SplitUrls(strText)) do
		if p.url then
			parts[#parts + 1] = { p[1], "ff4fb3ff", self:SaveLink({ url = p[1] }) }
		else
			parts[#parts + 1] = { p[1], strColor }
		end
	end
end

function C:BuildLine(channel, tMessage)
	local eType = channel:GetType()
	local strColor = self:ChannelColor(eType)
	local line = { parts = {}, color = strColor }
	if Cfg().timestamps then line.stamp = Stamp() end
	local bQuiet = eType == CH.System or eType == CH.Command or eType == CH.Loot or eType == CH.Combat or eType == CH.Debug
	local bEmote = eType == CH.Emote or eType == CH.AnimatedEmote
	if not bQuiet and not bEmote then
		local strAbbr = channel:GetAbbreviation()
		line.label = "[" .. ((strAbbr and strAbbr ~= "") and strAbbr or channel:GetName()) .. "] "
	end
	local strName = tMessage.strSender or ""
	if strName ~= "" then
		if (tMessage.strRealmName or "") ~= "" then strName = strName .. "@" .. tMessage.strRealmName end
		line.name, line.nameColor = strName, self:NameColor(tMessage.strSender, tMessage.unitSource)
		if eType == CH.Whisper or eType == CH.AccountWhisper then line.prefix = tMessage.bSelf and L.WhisperTo or L.WhisperFrom end
		line.sep = bEmote and " " or ": "
	end
	-- The combat log posts ready-made markup (<P ...>You die</P>): keep it whole and draw it as markup, as the stock chat does.
	if eType == CH.Combat then
		local t = {}
		for _, seg in ipairs(tMessage.arMessageSegments or {}) do t[#t + 1] = seg.strText or "" end
		local strAml = table.concat(t)
		if strAml:find("^%s*<") then line.aml = strAml; return line end
	end
	for _, seg in ipairs(tMessage.arMessageSegments or {}) do
		if seg.uItem then
			line.parts[#line.parts + 1] = { "[" .. seg.uItem:GetName() .. "]", QualityColor(seg.uItem), self:SaveLink({ uItem = seg.uItem }) }
		elseif seg.uQuest then
			line.parts[#line.parts + 1] = { "[" .. seg.uQuest:GetTitle() .. "]", "ff40e040", self:SaveLink({ uQuest = seg.uQuest }) }
		elseif seg.uArchiveArticle then
			line.parts[#line.parts + 1] = { "[" .. seg.uArchiveArticle:GetTitle() .. "]", "ff40e0e0", self:SaveLink({ uArchiveArticle = seg.uArchiveArticle }) }
		else
			self:TextParts(line.parts, seg.strText or "", strColor)
		end
	end
	return line
end

local function Plain(line)
	if line.aml then return (line.stamp or "") .. (line.aml:gsub("<[^>]*>", "")) end
	local out = { line.stamp or "", line.label or "", line.prefix or "", line.name or "", line.name and line.sep or "" }
	for _, p in ipairs(line.parts) do out[#out + 1] = p[1] end
	return table.concat(out)
end

function C:LineDoc(line)
	local strFont = FONTS[Cfg().font] or FONTS.medium
	local xml = XmlDoc.new()
	xml:AddLine(line.stamp or "", "ff9a9a9a", strFont, "Left")
	if line.label then xml:AppendText(line.label, line.color, strFont) end
	if line.prefix then xml:AppendText(line.prefix, line.color, strFont) end
	if line.name then
		xml:AppendText(line.name, line.nameColor, strFont, { CharacterName = line.name, nReportId = line.reportId }, "Source")
		xml:AppendText(line.sep, line.color, strFont)
	end
	for _, p in ipairs(line.parts) do
		if p[3] and self.links[p[3]] then
			xml:AppendText(p[1], p[2], strFont, { strIndex = tostring(p[3]) }, "Link")
		else
			xml:AppendText(p[1], p[2], strFont)
		end
	end
	return xml
end

-- Adds a line to a tab: its history (saved) and, if built, its window.
function C:AddLine(strTab, line)
	local h = self.history[strTab]
	h[#h + 1] = line
	while #h > Cfg().lines do table.remove(h, 1) end
	self:ShowLine(strTab, line)
end

function C:ShowLine(strTab, line)
	local wndList = self.lists and self.lists[strTab]
	if not wndList then return end
	local nRange = wndList:GetVScrollRange()
	local bAtBottom = wndList:GetVScrollPos() >= nRange - 4
	local wnd = G.Create({ class = "MLWindow", name = "Line", anchor = { 0, 0, 1, 0, 4, 0, -4, 16 }, attrs = { IgnoreMouse = false },
		on = { MLNodeClick = function(wndHandler, _, strNode, tAttributes, eButton) self:OnNodeClick(wndHandler, strNode, tAttributes, eButton) end } },
		wndList)
	if line.aml then
		-- Our font, and the timestamp inside the first paragraph so it stays on the same line.
		local strAml = line.aml:gsub('Font="[^"]*"', 'Font="' .. (FONTS[Cfg().font] or FONTS.medium) .. '"')
		wnd:SetAML(line.stamp and strAml:gsub("^(%s*<P[^>]*>)", "%1" .. line.stamp, 1) or strAml)
	else
		wnd:SetDoc(self:LineDoc(line))
	end
	wnd:SetHeightToContentHeight()
	local children = wndList:GetChildren()
	if #children > Cfg().lines then children[1]:Destroy() end
	wndList:ArrangeChildrenVert(0)
	wndList:RecalculateContentExtents()
	if bAtBottom then wndList:SetVScrollPos(wndList:GetVScrollRange()) end
end

-- Messages ---------------------------------------------------------------------------------------

function C:OnChatMessage(channel, tMessage)
	if not channel or not tMessage then return end
	local eType = channel:GetType()
	local line = self:BuildLine(channel, tMessage)
	line.reportId = tMessage.nReportId
	for _, strTab in ipairs(self:TabsFor(eType)) do self:AddLine(strTab, line) end
	if (eType == CH.Whisper or eType == CH.AccountWhisper) and not tMessage.bSelf then
		self.lastWhisper = { name = line.name, account = eType == CH.AccountWhisper }
		if Cfg().whisperSound then Sound.Play(Sound.PlayUISocialWhisper) end
		self:FlashTab("whispers")
	end
	if tMessage.bShowChatBubble and tMessage.unitSource then
		local xml = XmlDoc.new()
		xml:AddLine("", "ffffffff", "CRB_Dialog", "Center")
		for _, p in ipairs(line.parts) do xml:AppendText(p[1], "ffffffff", "CRB_Dialog") end
		tMessage.unitSource:AddTextBubble(xml)
	end
end

local function Post(eChannel, strText) ChatSystemLib.PostOnChannel(eChannel, strText, "") end
local function Weasel(strKey, ...) return String_GetWeaselString(Apollo.GetString(strKey), ...) end

-- Loot, crafting and progress lines: the stock chat wrote these to the Loot channel, in the client's own words.
-- A group member's loot fires this too, with unitLooter set to them.
function C:OnChannelUpdate_Loot(eType, t)
	local k = GameLib.ChannelUpdateLootType
	local unit = t.unitLooter
	local function Got(strWhat)
		if unit and not unit:IsThePlayer() then return string.format(L.LootOther, unit:GetName() or "?", strWhat) end
		return Weasel("CombatLog_LootReceived", strWhat)
	end
	if eType == k.Currency and t.monNew then
		Post(CH.Loot, Got(t.monNew:GetMoneyString()))
	elseif eType == k.Item and t.itemNew then
		local strItem = t.itemNew:GetChatLinkString()
		if (t.nCount or 1) > 1 then strItem = Weasel("CombatLog_MultiItem", t.nCount, strItem) end
		Post(CH.Loot, Got(strItem))
	elseif eType == k.ItemDestroy and t.itemDestroyed then
		Post(CH.Loot, Weasel("ChatLog_DestroyItem", t.itemDestroyed:GetChatLinkString()))
	end
end

function C:OnChannelUpdate_Crafting(eType, t)
	if eType == GameLib.ChannelUpdateCraftingType.Item and t.itemNew then
		Post(CH.Loot, Weasel("ChatLog_CraftItem", t.itemNew:GetChatLinkString()))
	end
end

local PROGRESS = { Experience = "CombatLog_XPGain", RestExperience = "CombatLog_RestXPGain", ElderPoints = "CombatLog_ElderPointsGained",
	RestElderPoints = "CombatLog_RestEPGain", SignatureExperience = "CombatLog_SignatureXPGain",
	SignatureElderPoints = "CombatLog_SignatureEPGain" }

function C:OnChannelUpdate_Progress(eType, t)
	for strName, strKey in pairs(PROGRESS) do
		if eType == GameLib.ChannelUpdateProgressType[strName] and t.nGain then Post(CH.Loot, Weasel(strKey, t.nGain)) return end
	end
end

function C:OnPlayedTime(strCreation, strTotal, strLevel, strSession)
	for _, s in ipairs({ strCreation, strTotal, strLevel, strSession }) do
		if type(s) == "string" and s ~= "" then Post(CH.System, s) end
	end
end

function C:OnChatTellFailed(_, strName) Post(CH.Command, string.format(L.TellFailed, tostring(strName))) end
function C:OnChatJoin(channel) if channel then Post(CH.Command, string.format(L.ChatJoined, channel:GetName())) end end
function C:OnChatLeave(channel) if channel then Post(CH.Command, string.format(L.ChatLeft, channel:GetName())) end end
function C:OnChatResult(channel, eResult)
	if channel then Post(CH.Command, string.format(L.ChatError, channel:GetName(), eResult or 0)) end
end
function C:OnLootChannelMessage(strText) if type(strText) == "string" then Post(CH.Loot, strText) end end
function C:OnSystemChannelMessage(strText) if type(strText) == "string" then Post(CH.System, strText) end end

-- Links and names ---------------------------------------------------------------------------------

function C:OnNodeClick(wndHandler, strNode, tAttributes, eButton)
	local bLeft = eButton == GameLib.CodeEnumInputMouse.Left
	if strNode == "Source" and tAttributes.CharacterName then
		if bLeft then
			self:StartWhisper(tAttributes.CharacterName)
		elseif eButton == GameLib.CodeEnumInputMouse.Right and tAttributes.nReportId then
			-- The player menu needs the message's report id (it comes back from the line as text, as the menu takes it).
			Event_FireGenericEvent("GenericEvent_NewContextMenuPlayer", wndHandler, tAttributes.CharacterName, nil, tAttributes.nReportId)
		end
		return
	end
	local tLink = strNode == "Link" and self.links[tonumber(tAttributes.strIndex) or 0]
	if not tLink or not bLeft then return end
	if tLink.url then return self:ShowText(L.UrlTitle, tLink.url) end
	if Apollo.IsShiftKeyDown() then return self:InsertLink(tLink) end
	if tLink.uItem then
		self:ShowItem(tLink.uItem)
	elseif tLink.uQuest then
		Event_ShowQuestLog(tLink.uQuest:GetId()) -- opens the Codex on the quest (a generic ShowQuestLog event does not)
		Event_FireGenericEvent("GenericEvent_ShowQuestLog", tLink.uQuest)
	elseif tLink.uArchiveArticle then
		Event_FireGenericEvent("HudAlert_ToggleLoreWindow") -- opens the lore window; the next event picks the article
		Event_FireGenericEvent("GenericEvent_ShowGalacticArchive", tLink.uArchiveArticle)
	end
end

-- Tooltips don't show on the chat lines themselves, so a clicked item's tooltip goes on the tab's list
-- window (under the mouse right after the click); it goes when the mouse leaves the list.
function C:ShowItem(item)
	local wndList = self.lists[self.current]
	if not wndList then return end
	Tooltip.GetItemTooltipForm(self, wndList, item, { bPrimary = true, bSelling = false,
		itemCompare = item:GetEquippedItemForItemType() })
end

function C:InsertLink(tLink)
	local wndEdit = self:Edit()
	if not wndEdit then return end
	local strText = tLink.uItem and tLink.uItem:GetName() or tLink.uQuest and tLink.uQuest:GetTitle()
		or tLink.uArchiveArticle and tLink.uArchiveArticle:GetTitle()
	if not strText then return end
	wndEdit:AddLink(wndEdit:GetSel().cpCaret, "[" .. strText .. "]", tLink)
	wndEdit:SetFocus()
end

function C:OnLinkItem(item) if item then self:InsertLink({ uItem = item }) end end
function C:OnLinkQuest(quest) if quest then self:InsertLink({ uQuest = quest }) end end
function C:OnLinkArticle(article) if article then self:InsertLink({ uArchiveArticle = article }) end end

-- Input ------------------------------------------------------------------------------------------

function C:Edit() return self.wnd and G.Find(self.wnd, "Edit") end

function C:SetInput(strText)
	local wndEdit = self:Edit()
	if not wndEdit then return end
	wndEdit:SetText(strText)
	wndEdit:SetFocus()
	wndEdit:SetSel(#strText, #strText)
end

function C:StartWhisper(strName, bAccount)
	if type(strName) == "string" and strName ~= "" then self:SetInput((bAccount and "/aw " or "/w ") .. strName .. " ") end
end

function C:OnWhisperEvent(strName) self:StartWhisper(strName) end
function C:OnAccountWhisperEvent(strName) self:StartWhisper(strName, true) end
function C:OnReply()
	if self.lastWhisper then self:StartWhisper(self.lastWhisper.name, self.lastWhisper.account) end
end

local function LinkCode(data)
	local o = data and (data.uItem or data.uQuest or data.uArchiveArticle)
	return o and o:GetChatLinkString()
end

function C:UpdatePrompt()
	local wndType = self.wnd and G.Find(self.wnd, "InputType")
	if wndType and self.channel then
		local strType = self.channel:GetCommand() ~= "" and ("/" .. self.channel:GetCommand()) or self.channel:GetName()
		wndType:SetText(self.target and (strType .. " " .. self.target) or strType)
		-- The label grows to fit a whisper target; the edit box starts after it.
		local nWidth = math.max(56, Apollo.GetTextWidth(E.Media.font, wndType:GetText()) + 8)
		wndType:SetAnchorOffsets(4, 0, 4 + nWidth, 0)
		G.Find(self.wnd, "Edit"):SetAnchorOffsets(6 + nWidth, 0, -4, 0)
		wndType:SetTextColor(self:ChannelColor(self.channel:GetType()))
	end
end

function C:OnInputReturn(wndEdit)
	local strText = T.ReplaceLinks(wndEdit:GetText(), wndEdit:GetAllLinks(), LinkCode)
	wndEdit:SetText("")
	wndEdit:ClearFocus()
	if strText:find("^%s*$") then return end
	local tInput = ChatSystemLib.SplitInput(strText)
	local channel = tInput.channelCommand or self.channel
	if not channel then return end
	if channel:GetType() == CH.Command then
		if tInput.bValidCommand then
			ChatSystemLib.Command(strText)
		else
			Post(CH.Command, string.format(L.ChatUnknownCommand, tostring(tInput.strCommand)))
		end
		return
	end
	-- A whisper channel stays on its target: the line that names it sets the target, later lines get it put back in front.
	local eType, strMessage = channel:GetType(), tInput.strMessage
	if eType ~= CH.Whisper and eType ~= CH.AccountWhisper then
		self.target = nil
	elseif tInput.channelCommand or not self.target then
		self.target = T.WhisperTarget(strMessage, eType == CH.AccountWhisper)
	else
		strMessage = self.target .. " " .. strMessage
	end
	self.channel = channel
	channel:Send(strMessage)
	self:UpdatePrompt()
end

function C:DefaultChannel()
	for _, channel in ipairs(ChatSystemLib.GetChannels() or {}) do
		if channel:GetType() == CH.Say then return channel end
	end
end

-- Tabs and windows --------------------------------------------------------------------------------

function C:SelectTab(strTab)
	self.current = strTab
	local theme = E:Theme()
	for t, wndList in pairs(self.lists) do
		wndList:Show(t == strTab)
		local btn = G.Find(self.wnd, "Tab_" .. t)
		if btn then btn:FindChild("Fill"):FindChild("Label"):SetTextColor(t == strTab and theme.accent or theme.text) end
	end
	local wndList = self.lists[strTab]
	if wndList then wndList:SetVScrollPos(wndList:GetVScrollRange()) end
end

function C:FlashTab(strTab)
	if self.current == strTab or not self.wnd then return end
	local btn = G.Find(self.wnd, "Tab_" .. strTab)
	if btn then btn:FindChild("Fill"):FindChild("Label"):SetTextColor("ffff80ff") end
end

-- A small window with selectable text (copy chat, web addresses).
function C:ShowText(strTitle, strText)
	if self.wndText and self.wndText:IsValid() then self.wndText:Destroy() end
	local theme = E:Theme()
	self.wndText = G.Create(G.Window("EldanUIChatText", { 0.5, 0.5, 0.5, 0.5, -300, -200, 300, 200 }, theme, {
		G.Text("Title", { 0, 0, 1, 0, 8, 4, -90, 24 }, strTitle, { color = theme.text }),
		G.Button("Close", { 1, 0, 1, 0, -80, 4, -6, 24 }, L.Close, theme, function() self.wndText:Destroy() end),
		G.Input("Text", { 0, 0, 1, 1, 6, 30, -6, -6 }, theme, strText, { multiLine = true }),
	}, { Moveable = true }), nil)
	local wndEdit = G.Find(self.wndText, "Edit")
	if wndEdit then
		wndEdit:SetFocus()
		wndEdit:SetSel(0, #strText)
	end
end

function C:CopyTab()
	local out = {}
	for _, line in ipairs(self.history[self.current] or {}) do out[#out + 1] = Plain(line) end
	self:ShowText(L.CopyTitle, table.concat(out, "\n"))
end

local function Default()
	local c = Cfg()
	local nGap = 2 * (E.db.profile.panels and E.db.profile.panels.barHeight or 8) + 12
	local strPanel = c.side == "right" and "panelRight" or "panelLeft"
	-- The panels may load after us; the movers place the chat again once everything has loaded.
	local a = E.movers[strPanel] and E:MoverAnchor(strPanel)
		or (c.side == "right" and { 1, 1, 1, 1, -428, -30, -8, -8 } or { 0, 1, 0, 1, 8, -30, 428, -8 })
	return { a[1], a[2], a[3], a[2], a[5], a[6] - nGap - c.height, a[7], a[6] - nGap }
end

function C:Build()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	local c, theme = Cfg(), E:Theme()
	self.lists = {}
	local tabs, lists = {}, {}
	local shown = {}
	for _, t in ipairs(TABS) do if c.tabs[t] or t == "general" then shown[#shown + 1] = t end end
	for i, t in ipairs(shown) do
		tabs[#tabs + 1] = G.Button("Tab_" .. t, { 0, 0, 0, 0, (i - 1) * 74, 0, (i - 1) * 74 + 72, TABROW }, L[TAB_LABEL[t]], theme,
			function() self:SelectTab(t) end)
		lists[#lists + 1] = { name = "List_" .. t, anchor = { 0, 0, 1, 1, 0, TABROW + 2, 0, -INPUT - 2 },
			attrs = { VScroll = true, IgnoreMouse = false, Template = "Default", Border = false },
			on = { MouseExit = function(wnd)
				if not wnd:ContainsMouse() then wnd:SetTooltip("") end -- drops a clicked item's tooltip
			end } }
	end
	tabs[#tabs + 1] = G.Button("Copy", { 1, 0, 1, 0, -60, 0, 0, TABROW }, L.Copy, theme, function() self:CopyTab() end)
	local input = G.Panel("Input", { 0, 1, 1, 1, 0, -INPUT, 0, 0 }, { edge = theme.edge, bg = theme.bgLight or theme.bg }, {
		G.Text("InputType", { 0, 0, 0, 1, 4, 0, 60, 0 }, "", { color = theme.text }),
		{ class = "EditBox", name = "Edit", anchor = { 0, 0, 1, 1, 62, 0, -4, 0 }, attrs = {
			Font = FONTS[c.font] or FONTS.medium, TextColor = theme.text, BGColor = "00000000", DT_VCENTER = true,
			-- DefaultTarget: Enter puts the cursor here. KeepStringList: up and down walk the history.
			DefaultTarget = true, KeepStringList = true, ClearOnEscape = true,
		}, on = {
			EditBoxReturn = function(wndHandler) self:OnInputReturn(wndHandler) end,
			-- Typing the client's reply text ("/r ") turns into a whisper to whoever whispered last.
			EditBoxChanged = function(wndHandler, _, strText)
				if self.lastWhisper and Apollo.StringToLower(strText or "") == Apollo.StringToLower(Apollo.GetString("ChatLog_Reply")) then
					self:OnReply()
				end
			end,
			EditBoxEscape = function(wndHandler) wndHandler:ClearFocus() end,
		} },
	})
	local children = { G.Flat("Bg", { 0, 0, 1, 1, 0, TABROW + 2, 0, -INPUT - 2 }, c.bg) }
	for _, s in ipairs(tabs) do children[#children + 1] = s end
	for _, s in ipairs(lists) do children[#children + 1] = s end
	children[#children + 1] = input
	self.wnd = G.Create({ name = "EldanUIChat", anchor = Default(), attrs = { IgnoreMouse = true }, children = children }, nil)
	E:RegisterMover("chat", self.wnd, L.Chat, Default)
	for _, t in ipairs(shown) do
		self.lists[t] = G.Find(self.wnd, "List_" .. t)
		for _, line in ipairs(self.history[t] or {}) do self:ShowLine(t, line) end
	end
	self.channel = self.channel or self:DefaultChannel()
	self:UpdatePrompt()
	self:SelectTab(self.lists[self.current or ""] and self.current or "general")
end

-- Settings, wizard, saving -------------------------------------------------------------------------

local FONT_VALUES, SIDE_VALUES
local function Options()
	FONT_VALUES = { { "small", L.FontSmall }, { "medium", L.FontMedium }, { "large", L.FontLarge } }
	SIDE_VALUES = { { "left", L.SideLeft }, { "right", L.SideRight } }
	return {
		{ type = "header", label = L.ChatTabs },
		{ type = "toggle", label = L.TabCombat, path = "chat.tabs.combat" },
		{ type = "toggle", label = L.TabWhispers, path = "chat.tabs.whispers" },
		{ type = "toggle", label = L.TabLoot, path = "chat.tabs.loot" },
		{ type = "header", label = L.Chat },
		{ type = "select", label = L.ChatFont, path = "chat.font", values = FONT_VALUES },
		{ type = "toggle", label = L.ChatTimestamps, path = "chat.timestamps" },
		{ type = "toggle", label = L.ChatWhisperSound, path = "chat.whisperSound" },
		{ type = "select", label = L.ChatSide, path = "chat.side", values = SIDE_VALUES },
		{ type = "range", label = L.ChatHeight, path = "chat.height", min = 100, max = 500, step = 10 },
		{ type = "range", label = L.ChatLines, path = "chat.lines", min = 50, max = 500, step = 50 },
	}
end

local function WizardStep(theme)
	local c = Cfg()
	local function Changed() E:Fire("OptionChanged", "chat.") end
	local specs = { G.Text("StepChatText", { 0, 0, 1, 0, 0, 0, 0, 40 }, L.StepChatText, { color = theme.textDim, wrap = true }) }
	for i, t in ipairs({ "combat", "whispers", "loot" }) do
		specs[#specs + 1] = G.Toggle("Tab" .. t, { 0, 0, 0, 0, (i - 1) * 170, 48, (i - 1) * 170 + 160, 68 }, L[TAB_LABEL[t]], theme,
			c.tabs[t], function(b) c.tabs[t] = b Changed() end)
	end
	specs[#specs + 1] = G.Cycle("Font", { 0, 0, 1, 0, 0, 84, 0, 108 }, L.ChatFont, theme, c.font, FONT_VALUES,
		function(v) c.font = v Changed() end)
	specs[#specs + 1] = G.Toggle("Stamps", { 0, 0, 0, 0, 0, 120, 240, 140 }, L.ChatTimestamps, theme, c.timestamps,
		function(b) c.timestamps = b Changed() end)
	specs[#specs + 1] = G.Cycle("Side", { 0, 0, 1, 0, 0, 152, 0, 176 }, L.ChatSide, theme, c.side, SIDE_VALUES,
		function(v) c.side = v Changed() end)
	return specs
end

function C:OnSave(eLevel)
	if eLevel ~= GameLib.CodeEnumAddonSaveLevel.Character then return end
	-- Links can't be saved: drop their numbers, keep the text.
	local out = {}
	for t, h in pairs(self.history) do
		out[t] = {}
		for i, line in ipairs(h) do
			local copy = {}
			for k, v in pairs(line) do copy[k] = v end
			copy.parts = {}
			for j, p in ipairs(line.parts) do copy.parts[j] = { p[1], p[2] } end
			out[t][i] = copy
		end
	end
	return { history = out, current = self.current }
end

function C:OnRestore(eLevel, tData)
	if eLevel ~= GameLib.CodeEnumAddonSaveLevel.Character or type(tData) ~= "table" then return end
	self.history = self.history or {} -- OnRestore can come before OnLoad
	for _, t in ipairs(TABS) do
		self.history[t] = self.history[t] or {}
		local saved = tData.history and tData.history[t] or {}
		-- Lines that arrived before the saved ones were read come after them.
		for _, line in ipairs(self.history[t]) do saved[#saved + 1] = line end
		self.history[t] = saved
	end
	self.current = tData.current
	if self.wnd and E then self:Build() end
end

function C:OnLoad()
	E, G, T = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.Tags
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	InitChannels()
	self.links, self.nextLink, self.classes = {}, 0, {}
	self.history = self.history or {}
	for _, t in ipairs(TABS) do self.history[t] = self.history[t] or {} end
	E:RegisterDefaults("chat", {
		tabs = { combat = true, whispers = true, loot = true }, font = "medium", timestamps = true, whisperSound = true,
		side = "left", height = 200, lines = 200, bg = "a0101418",
	})
	E:RegisterOptions("chat", L.Chat, 32, Options())
	E:RegisterWizardStep({ id = "chat", order = 40, title = L.StepChat, build = WizardStep })
	for strEvent, strFn in pairs({
		ChatMessage = "OnChatMessage", ChatTellFailed = "OnChatTellFailed", ChatAccountTellFailed = "OnChatTellFailed",
		ChatJoin = "OnChatJoin", ChatLeave = "OnChatLeave", ChatResult = "OnChatResult", PlayedTime = "OnPlayedTime",
		ChannelUpdate_Loot = "OnChannelUpdate_Loot", ChannelUpdate_Crafting = "OnChannelUpdate_Crafting",
		ChannelUpdate_Progress = "OnChannelUpdate_Progress",
		GenericEvent_LootChannelMessage = "OnLootChannelMessage", GenericEvent_SystemChannelMessage = "OnSystemChannelMessage",
		GenericEvent_LinkItemToChat = "OnLinkItem", GenericEvent_QuestLink = "OnLinkQuest",
		GenericEvent_ArchiveArticleLink = "OnLinkArticle", GenericEvent_ChatLogWhisper = "OnWhisperEvent",
		Event_EngageWhisper = "OnWhisperEvent", Event_EngageAccountWhisper = "OnAccountWhisperEvent", ChatReply = "OnReply",
	}) do
		Apollo.RegisterEventHandler(strEvent, strFn, self)
	end
	self:Build()
	E:On("ProfileChanged", function() self:Build() end)
	E:On("ThemeChanged", function() self:Build() end)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and (strPath:find("^chat%.") or strPath:find("^panels%.")) then self:Build() end
	end)
end

Apollo.RegisterAddon(C, false, "", { "EldanUI" })
