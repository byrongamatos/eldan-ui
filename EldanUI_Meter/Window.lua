-- Eldan UI damage meter: the window (docked above the right panel, or wherever move mode puts it) and the glue.

local M = EldanUI_Meter
local W = {}
local E, G, L, T

local STRINGS = {
	Meter = "Damage meter", MeterShow = "Show the damage meter", MeterHeight = "Height", MeterShare = "Share my numbers with the group",
	MeterDock = "Dock above the right panel", MeterReset = "Forget all fights", MeterHelp = "Move it with /eui move to float it; dock it again here.",
	MeterModed = "Damage", MeterModeh = "Healing", MeterModei = "Interrupts", MeterModex = "Deaths",
	MeterOverall = "Overall", MeterNone = "No fights yet.", MeterPost = "Post", MeterPostTip = "The top five to group chat (or to you when not in a group).",
	MeterFightTip = "Click: an older fight. Right-click: a newer one.", MeterModeTip = "Click: the next mode. Right-click: the one before.",
	MeterDeath = "%s  %s  %s", MeterHit = "-%.1fs  %s  %s  (%s)", MeterBack = "Back: %s", MeterShared = "%s (shared)",
	MeterResetTip = "Forget all fights",
}

local HEAD, ROW = 22, 18

local function Cfg() return E.db.profile.meter end
local function Now() return GameLib.GetGameTime() end

-- Above the right panel, like the chat above the left one.
local function Default()
	local nGap = 2 * (E.db.profile.panels and E.db.profile.panels.barHeight or 8) + 12
	local a = E.movers.panelRight and E:MoverAnchor("panelRight") or { 1, 1, 1, 1, -428, -30, -8, -8 }
	return { a[1], a[2], a[3], a[2], a[5], a[6] - nGap - Cfg().height, a[7], a[6] - nGap }
end

-- The fight on show: view.fight is an index into the kept fights (1 = newest) or "overall".
function W:Fight()
	if self.fight == "overall" then return "overall" end
	return M.Fights()[self.fight or 1]
end

function W:Build()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	E:UnregisterMover("meter")
	self.wnd = nil
	if not Cfg().enabled then return end
	local theme = E:Theme()
	local function Click(fnLeft, fnRight)
		return function(wnd, wndControl, eButton)
			if wnd ~= wndControl then return end
			if eButton == GameLib.CodeEnumInputMouse.Left then fnLeft() elseif eButton == GameLib.CodeEnumInputMouse.Right and fnRight then fnRight() end
		end
	end
	local head = {
		G.Button("Mode", { 0, 0, 0, 0, 0, 0, 110, HEAD }, "", theme, function() end),
		G.Button("Fight", { 0, 0, 1, 0, 112, 0, -76, HEAD }, "", theme, function() end),
		G.Button("Post", { 1, 0, 1, 0, -74, 0, -24, HEAD }, L.MeterPost, theme, function() self:Post() end),
		G.Button("Reset", { 1, 0, 1, 0, -22, 0, 0, HEAD }, "x", theme, function() M.Reset() self.fight, self.who = 1, nil end),
	}
	head[1].on.MouseButtonUp = Click(function() self:Back(1) end, function() self:Back(-1) end)
	head[2].on.MouseButtonUp = Click(function() self:Step(1) end, function() self:Step(-1) end)
	head[1].attrs.Tooltip, head[2].attrs.Tooltip, head[3].attrs.Tooltip, head[4].attrs.Tooltip = L.MeterModeTip, L.MeterFightTip, L.MeterPostTip, L.MeterResetTip
	local rows = {}
	self.nRows = math.max(1, math.floor((Cfg().height - HEAD - 4) / ROW))
	for i = 1, self.nRows do
		local y = HEAD + 2 + (i - 1) * ROW
		rows[i] = { name = "Row" .. i, anchor = { 0, 0, 1, 0, 0, y, 0, y + ROW - 1 }, attrs = { IgnoreMouse = false, TooltipType = "OnCursor" },
			on = {
				MouseButtonUp = Click(function() self:Open(i) end, function() self:Close() end),
				MouseEnter = function(wnd, wndControl) if wnd == wndControl then self:Tip(i, wnd) end end,
			},
			children = {
				G.FillBar("Fill", { 0, 0, 0, 1, 0, 0, 0, 0 }, theme.accent, theme.skin, ROW - 1),
				{ name = "Icon", anchor = { 0, 0, 0, 0, 1, 1, ROW - 2, ROW - 2 }, attrs = { Picture = true, IgnoreMouse = true, Sprite = "" } },
				G.Text("Left", { 0, 0, 1, 1, 4, 0, -110, 0 }, "", { color = theme.text }),
				G.Text("Right", { 1, 0, 1, 1, -150, 0, -4, 0 }, "", { right = true, color = theme.text }),
			} }
	end
	local children = head
	for _, r in ipairs(rows) do children[#children + 1] = r end
	local panel = G.Window("EldanUIMeter", Default(), theme, children)
	-- The wheel scrolls the rows when there are more than fit (row events bubble up to the panel).
	panel.on = { MouseWheel = function(_, _, _, _, fScroll) self:Scroll(fScroll > 0 and -1 or 1) end }
	self.wnd = G.Create(panel, nil)
	E:RegisterMover("meter", self.wnd, L.Meter, Default)
	self.rows = {}
	self:Draw()
end

function W:Scroll(nStep)
	self.top = (self.top or 0) + nStep
	self:Draw()
end

-- Left-click on the mode button: back from a breakdown, else the next mode.
function W:Back(nStep)
	if self.who then self.who = nil
	else
		local i = 1
		for n, m in ipairs(M.MODES) do if m == self.mode then i = n end end
		self.mode = M.MODES[(i - 1 + nStep) % #M.MODES + 1]
	end
	self.top = 0
	self:Draw()
end

-- Through the kept fights: 1 = newest ... n, then "overall".
function W:Step(nStep)
	local list = { }
	for i = 1, #M.Fights() do list[#list + 1] = i end
	list[#list + 1] = "overall"
	local at = 1
	for n, v in ipairs(list) do if v == (self.fight or 1) then at = n end end
	self.fight = list[(at - 1 + nStep) % #list + 1]
	self.who, self.top = nil, 0
	self:Draw()
end

function W:Open(i)
	local r = self.rows[i]
	if r and r.name and not self.who then self.who, self.top = r.name, 0 self:Draw() end
end

function W:Close()
	if self.who then self.who, self.top = nil, 0 self:Draw() end
end

function W:Tip(i, wnd)
	local r = self.rows[i]
	if r and r.spell then
		pcall(Tooltip.GetSpellTooltipForm, self, wnd, r.spell)
	else
		wnd:SetTooltip(r and r.tip or "")
	end
end

local function Clock(s) return string.format("%d:%02d", math.floor(s / 60), math.floor(s % 60)) end

-- The rows to show: players, one player's abilities, the deaths, or one death's last hits.
function W:Lines(f)
	local now, theme, out = Now(), E:Theme(), {}
	local mode = self.mode
	if mode == "x" and f ~= "overall" then
		if self.who then
			for _, d in ipairs(f.deaths) do
				if d.name .. d.at == self.who then
					for _, h in ipairs(d.hits) do
						out[#out + 1] = { left = string.format(L.MeterHit, h.ago or 0, h.name, h.from, T.Short(h.n)), fill = 0, color = theme.text, spell = h.id }
					end
				end
			end
		else
			for _, d in ipairs(f.deaths) do
				local last = d.hits[#d.hits]
				out[#out + 1] = { name = d.name .. d.at, left = string.format(L.MeterDeath, d.name, Clock(d.at), last and last.name or ""), fill = 1,
					color = E:ClassColor(f.players[d.name] and f.players[d.name].c) }
			end
		end
		return out
	end
	if self.who then
		local rows = M.Abilities(f, self.who, mode)
		for _, r in ipairs(rows) do
			out[#out + 1] = { left = r.name, right = string.format("%s  %d%%", T.Short(r.value), math.floor(r.share * 100 + 0.5)),
				fill = r.share / math.max(0.001, rows[1].share), color = theme.accent, spell = r.id }
		end
		return out
	end
	local rows = M.Rows(f, mode, now)
	for n, r in ipairs(rows) do
		local per = (mode == "d" or mode == "h") and string.format("%s (%s)", T.Short(r.value), T.Short(r.perSec)) or T.Short(r.value)
		local shared = f ~= "overall" and f.shared[r.name]
		out[#out + 1] = { name = r.name, left = n .. ". " .. r.name, right = per, fill = r.value / rows[1].value, color = E:ClassColor(r.class),
			tip = shared and string.format(L.MeterShared, r.name) or nil }
	end
	return out
end

function W:Draw()
	if not (self.wnd and self.wnd:IsValid()) then return end
	M.dirty = false
	local f = self:Fight()
	self.mode = self.mode or "d"
	local strMode = L["MeterMode" .. self.mode]
	G.Find(G.Find(self.wnd, "Mode"), "Label"):SetText(self.who and string.format(L.MeterBack, (self.who:gsub("[%d%.]+$", ""))) or strMode)
	G.Find(G.Find(self.wnd, "Fight"), "Label"):SetText(f == "overall" and L.MeterOverall or f and string.format("%d. %s", self.fight or 1, M.Name(f)) or L.MeterNone)
	local lines = f and self:Lines(f) or {}
	-- Flat fills stay see-through as before; a textured bar shows its texture.
	local fOpacity = E:Skin().bar == E.Media.flat and 0.45 or 0.85
	self.top = math.max(0, math.min(self.top or 0, #lines - self.nRows))
	for i = 1, self.nRows do
		local wnd, l = G.Find(self.wnd, "Row" .. i), lines[i + self.top]
		self.rows[i] = l
		wnd:Show(l ~= nil)
		if l then
			local fill = wnd:FindChild("Fill")
			G.SetFill(fill, math.max(0, math.min(1, l.fill or 0)))
			fill:SetBGColor(l.color or "ffffffff")
			fill:SetOpacity(fOpacity)
			local spl = l.spell and l.spell ~= 0 and GameLib.GetSpell(l.spell) or nil
			l.spell = spl
			wnd:FindChild("Icon"):SetSprite(spl and spl:GetIcon() or "")
			wnd:FindChild("Left"):SetAnchorOffsets(spl and ROW + 2 or 4, 0, -110, 0)
			wnd:FindChild("Left"):SetText(l.left or "")
			wnd:FindChild("Right"):SetText(l.right or "")
		end
	end
end

function W:Post()
	local f = self:Fight()
	if not f then return end
	local lines = M.Report(f, self.mode, L["MeterMode" .. self.mode], T.Short, Now())
	local party
	if GroupLib.InGroup() then
		-- ponytail: party chat, which a raid shares too
		for _, c in ipairs(ChatSystemLib.GetChannels() or {}) do if c:GetType() == ChatSystemLib.ChatChannel_Party then party = c end end
	end
	for _, s in ipairs(lines) do if party then party:Send(s) else E:Print(s) end end
end

-- Glue ---------------------------------------------------------------------------------------------------------

local function AnyInCombat()
	local me = GameLib.GetPlayerUnit()
	if me and me:IsInCombat() then return true end
	for i = 1, GroupLib.GetMemberCount() or 0 do
		local u = GroupLib.GetUnitForGroupMember(i)
		if u and u:IsInCombat() then return true end
	end
	return false
end

local function IsMember(strName)
	for i = 1, GroupLib.GetMemberCount() or 0 do
		local m = GroupLib.GetGroupMember(i)
		if m and m.strCharacterName == strName then return true end
	end
	return false
end

local function MyName()
	local me = GameLib.GetPlayerUnit()
	return me and me:GetName()
end

function W:Share(f, bFinal)
	if not Cfg().share or not GroupLib.InGroup() then return end
	local now = Now()
	if not bFinal and now - (self.sent or 0) < M.SHARE_EVERY then return end
	local msg = M.Message(f, MyName())
	if msg and msg ~= self.lastMsg then
		self.sent, self.lastMsg = now, msg
		E:SendComm(msg)
	end
end

function W:OnTimer()
	local now = Now()
	M.Tick(now, AnyInCombat)
	local f = M.Live()
	if f then self:Share(f) end
	if M.dirty or (f and (self.fight or 1) == 1) then self:Draw() end
end

function W:OnDamage(t) M.OnDamage(t, Now()) end
function W:OnHeal(t) M.OnHeal(t, Now()) end
function W:OnInterrupt(t) M.OnInterrupt(t, Now()) end
function W:OnDeath() M.Death(GameLib.GetPlayerUnit(), Now()) end
function W:Toggle()
	Cfg().enabled = not Cfg().enabled
	self:Build()
end
function W:OnInterfaceMenuListHasLoaded()
	Event_FireGenericEvent("InterfaceMenuList_NewAddOn", L.Meter, { "EldanMeter_Toggle", "", "" })
end

local function Options()
	return {
		{ type = "toggle", label = L.MeterShow, path = "meter.enabled" },
		{ type = "range", label = L.MeterHeight, path = "meter.height", min = 80, max = 500, step = 10 },
		{ type = "toggle", label = L.MeterShare, path = "meter.share" },
		{ type = "text", label = L.MeterHelp },
		{ type = "execute", label = L.MeterDock, func = function() E:ResetMover("meter") end },
		{ type = "execute", label = L.MeterReset, func = function() M.Reset() end },
	}
end

function W:OnLoad()
	E, G, T = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.Tags
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	M.Init(E)
	E:RegisterDefaults("meter", { enabled = true, height = 180, share = true })
	E:RegisterOptions("meter", L.Meter, 66, Options())
	M.Restore()
	M.OnEnd = function(f) self:Share(f, true) end
	for _, ev in ipairs({ "CombatLogDamage", "CombatLogMultiHit" }) do Apollo.RegisterEventHandler(ev, "OnDamage", self) end
	for _, ev in ipairs({ "CombatLogHeal", "CombatLogMultiHeal" }) do Apollo.RegisterEventHandler(ev, "OnHeal", self) end
	Apollo.RegisterEventHandler("CombatLogInterrupted", "OnInterrupt", self)
	Apollo.RegisterEventHandler("CombatLogDeath", "OnDeath", self)
	Apollo.RegisterEventHandler("EldanMeter_Toggle", "Toggle", self)
	Apollo.RegisterEventHandler("InterfaceMenuListHasLoaded", "OnInterfaceMenuListHasLoaded", self)
	E:On("Comm", function(strMsg, strSender)
		if M.OnShare(strMsg, strSender, IsMember, MyName()) then self:Draw() end
	end)
	E:On("ProfileChanged", function() M.Restore() self:Build() end)
	E:On("ThemeChanged", function() self:Build() end)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^meter%.") then self:Build() end
	end)
	E.slash.meter = function(strRest)
		if strRest == "reset" then M.Reset() else self:Toggle() end
	end
	self.mode, self.fight = "d", 1
	self:Build()
	self.timer = ApolloTimer.Create(0.5, true, "OnTimer", self)
end

Apollo.RegisterAddon(W, false, "", { "EldanUI" })
