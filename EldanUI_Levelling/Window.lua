-- Eldan UI levelling guide: the step frame. The current step (its words from the game, the live count, the distance),
-- the next three, Skip / Done / Back, the route's progress and an XP line; compact mode is one line. Hovering a step
-- shows its marks (a Bezgelor fix it needs, not yet played); right-click a step: skip its quest, mark everything before
-- it done, or point there.

local LV = EldanUI_Levelling
local E, G, L

local WIDTH, HEIGHT, HEAD, NEXT, ROWH, CUR = 300, 220, 24, 3, 18, 50
local LINE = WIDTH - 130 -- compact mode: the step's width on its one line (8 to -122, below)
local ROW = WIDTH - 20 -- a row under the step (12 to -8)
local DONE_COLOR = "ff6fcf6f" -- a done row: green in every look (all of them are dark)
LV.DONE, LV.OPEN = "+  ", "o  " -- the marks of a done and an open step or objective
local function Cfg() return E.db.profile.levelling end
local function Default() return { 1, 0.5, 1, 0.5, -WIDTH - 20, -40, -20, -40 + HEIGHT } end

-- Whether the route marks a step broken on Bezgelor (ok "broken:<card>": its server fix is not in yet).
function LV.Broken(s) return type(s.ok) == "string" and s.ok:find("^broken") ~= nil end

-- A step's tooltip: broken, the fix it needs and how sure the route is of it.
function LV.Tip(s)
	if s.under then return "" end
	local out = {}
	if LV.Broken(s) then out[#out + 1] = L.LvlBroken end
	if s.fix then out[#out + 1] = string.format(L.LvlFix, s.fix:match("^(#%d+)@") or s.fix) end -- the PR, else the commit
	if s.ok == "untested" or s.ok == nil then out[#out + 1] = L.LvlUntested end
	if s.src == "guess" then out[#out + 1] = L.LvlGuess end
	return table.concat(out, "\n")
end

-- Compact mode: one line at the font's own size (left to the client, a line too long shrinks until it cannot be read),
-- cut to `width` with "..."; true when it was cut. ponytail: measures once per character removed; a halving search if a
-- step's text ever gets long enough to matter.
function LV.Fit(str, font, width)
	str = str:gsub("\n", "  ")
	if Apollo.GetTextWidth(font, str) <= width then return str, false end
	local n = #str - 1
	while n > 0 do
		local b = str:byte(n + 1)
		if not (b >= 0x80 and b < 0xC0) and Apollo.GetTextWidth(font, str:sub(1, n) .. "...") <= width then break end -- not inside a UTF-8 letter
		n = n - 1
	end
	return str:sub(1, n) .. "...", true
end

-- The route done, in percent, out of the steps for this character (hidden ones are not counted).
function LV.Progress(states)
	local n, nDone = 0, 0
	for _, st in ipairs(states) do
		if st.state ~= "hidden" then
			n = n + 1
			if st.state ~= "open" and st.state ~= "blocked" then nDone = nDone + 1 end -- blocked: still to do
		end
	end
	return n > 0 and math.floor(nDone / n * 100) or 100
end

-- The character's XP: its total, the level's share done (0 to 1) and the XP left to the next level. GetXp is the
-- total, GetXpToCurrentLevel the total at this level's start and GetXpToNextLevel the level's whole span (the Panels
-- XP bar reads them so).
function LV.Xp()
	local xp = GetXp and GetXp() or 0
	local into = xp - (GetXpToCurrentLevel and GetXpToCurrentLevel() or 0)
	local span = GetXpToNextLevel and GetXpToNextLevel() or 0
	return xp, span > 0 and into / span or 0, math.max(span - into, 0)
end

-- XP per hour since the window opened (or the level changed), and minutes to the next level. ponytail: the rate is
-- the average since then, idle time included; a moving window if players find it slow to follow.
function LV:XpLine()
	local lv, now = self.rt.level(), os.time()
	local xp, share, left = LV.Xp()
	if not self.xp0 or self.xp0.lv ~= lv then self.xp0 = { lv = lv, xp = xp, t = now } end
	local hours = (now - self.xp0.t) / 3600
	local rate = hours > 0.01 and (xp - self.xp0.xp) / hours or 0
	local pct = math.floor(share * 100 + 0.5) -- to the nearest, as the game's XP bar (client check)
	if rate > 0 then return string.format(L.LvlXpEta, lv, pct, math.floor(rate), math.ceil(left / rate * 60)) end
	return string.format(L.LvlXp, lv, pct, "-")
end

function LV:Draw()
	local wnd = self.wnd
	if not (wnd and wnd:IsValid()) then return end
	local cfg = Cfg()
	self.scale = Apollo.GetConsoleVariable("ui.Scale") -- the fit is measured at this scale (Tick redraws when it changes)
	wnd:Show(cfg.enabled, true)
	if not cfg.enabled then return end
	local theme = E:Theme()
	local current = G.Find(wnd, "Current")
	local sub, count = G.Find(wnd, "Sub"), G.Find(wnd, "Count")
	-- The step's text; in compact mode fitted to its line, the whole of it in the tooltip when cut. Else a line each,
	-- a done objective's green as its row's.
	local function Put(main, tip, color)
		local text, cut = main, false
		-- As the window was built: the compact toggle's Refresh draws before OptionChanged rebuilds it.
		if self.builtCompact then
			text, cut = LV.Fit(main, E.Media.font, LINE)
			current:SetText(text)
			current:SetTextColor(color or theme.accent)
		else
			current:SetAML(LV.HeadAml(text, color or theme.accent))
		end
		local lines = {}
		if cut then lines[1] = main end
		if tip and tip ~= "" then lines[#lines + 1] = tip end
		current:SetTooltip(table.concat(lines, "\n"))
	end
	local function Say(main, under)
		Put(main)
		sub:SetText(under or "")
		count:SetText("")
		for i = 1, NEXT do G.Find(wnd, "Next" .. i):SetText("") end
	end
	if not self.route then return Say(L.LvlNoRoute) end
	if not self.ready then return Say(L.LvlWaiting) end
	-- The progress first: a finished or blocked route returns below, and would keep the last step's figure.
	G.Find(wnd, "Progress"):SetText(string.format(L.LvlProgress, LV.Progress(self.states)))
	local s = self:Step()
	if not s then
		-- Nothing open: blocked quests left (shown, with what they need), or the route done.
		local rows = LV.Rows(self.route, self.states, nil, NEXT)
		if #rows == 0 then return Say(LV.Finished(self.route, self.states) and L.LvlDoneAll or L.LvlNoRoute) end
		Say(L.LvlBlocked)
		return self:DrawRows(rows)
	end
	local main, under = LV.Text(s, true)
	local state = self.rt.state(s.q or 0)
	if LV.Broken(s) then under = L.LvlBroken end
	if s.k == "accept" and state == "botched" then under = L.LvlRetry end
	if s.k == "path" and self.pathFailed == s.m then under = L.LvlPathRetry end
	local grey = not s.under and self.states[self.current].grey
	if grey then under = L.LvlGrey end
	if s.under then
		local gap = s.lv - self.rt.level()
		local need = gap == 1 and GetXpToNextLevel and select(3, LV.Xp()) or nil
		under = need and string.format(L.LvlUnderXp, need) or string.format(L.LvlUnderLevels, gap)
	end
	if self.rewardPending == s.q and s.k == "turnin" then under = L.LvlReward end
	Put(main, LV.Tip(s), grey and theme.textDim or theme.accent)
	sub:SetText(under or "")
	count:SetText(LV.Count(s) or "")
	self:DrawRows(s.under and self.side or LV.Rows(self.route, self.states, self.current, NEXT))
	G.Find(wnd, "Xp"):SetText(cfg.xp and self:XpLine() or "")
	self:DrawDistance()
end

-- The step header's lines in AML: each in `color`, a done objective's ("+  ") green.
function LV.HeadAml(text, color)
	local out = {}
	for line in (text .. "\n"):gmatch("(.-)\n") do
		local esc = line:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
		out[#out + 1] = string.format('<P Font="%s" TextColor="%s">%s</P>', E.Media.fontBold,
			line:sub(1, #LV.DONE) == LV.DONE and DONE_COLOR or color, esc)
	end
	return table.concat(out)
end

-- The rows under the step: open steps, and blocked ones with what they need.
function LV:DrawRows(nexts)
	local wnd = self.wnd
	for i = 1, NEXT do
		local row, j = G.Find(wnd, "Next" .. i), nexts[i]
		local needs = j and self.states[j].needs
		local done = j and self.states[j].state == "done"
		-- One line a row, fitted as the compact line is: a step's objectives joined (client check: 10520's second
		-- objective ran into the buttons, then shrank to half size); cut or joined, the whole of it in the tooltip, each
		-- objective on its own line.
		local text = j and LV.Text(self.route.steps[j]) or ""
		local need = needs and string.format(L.LvlNeeds, LV.Title(needs))
		local mark = done and LV.DONE or LV.Broken(self.route.steps[j] or {}) and "!  " or LV.OPEN
		local line, cut = LV.Fit(j and (needs and ("x  " .. text .. "  ·  " .. need) or (mark .. text)) or "", E.Media.font, ROW)
		row:SetText(line)
		row:SetTextColor(done and DONE_COLOR or E:Theme().textDim)
		local lines = {}
		if cut or text:find("\n") then lines = { text, need } end
		local tip = j and LV.Tip(self.route.steps[j]) or ""
		if tip ~= "" then lines[#lines + 1] = tip end
		row:SetTooltip(table.concat(lines, "\n"))
		row:SetData(j)
	end
end

function LV:DrawDistance()
	local wnd = self.wnd
	if not (wnd and wnd:IsValid()) then return end
	G.Find(wnd, "Distance"):SetText(self.dist and string.format(L.LvlDistance, self.dist) or "")
end

-- A step's menu entries: skip its quest, everything before it done, point there, and abandon its quest when it is in
-- the quest log. { { label, fn }, ... }
function LV:MenuItems(i)
	local s = self.route.steps[i]
	local items = {
		{ L.LvlSkipQuest, function() self:SkipStep(i) end },
		{ L.LvlDoneBefore, function() self:DoneBefore(i) end },
		{ L.LvlPointHere, function() self:Way(s.at and { s.at[1], s.at[2], s.at[3] } or nil) end },
	}
	local quest = s.q and LV.Quest(s.q)
	local state = s.q and self.rt.state(s.q)
	if quest and (state == "accepted" or state == "achieved" or state == "botched") and quest:CanAbandon() then
		-- ponytail: no confirmation, it is a deliberate right-click choice; add one if players abandon by mistake.
		items[#items + 1] = { L.LvlAbandon, function() quest:Abandon() end }
	end
	return items
end

-- The menu for a step (right-click the current step or one of the next three).
function LV:Menu(i)
	if self.wndMenu and self.wndMenu:IsValid() then self.wndMenu:Destroy() end
	local theme = E:Theme()
	local kids = {}
	for n, item in ipairs(self:MenuItems(i)) do
		kids[n] = G.Button("Item" .. n, { 0, 0, 1, 0, 4, 4 + (n - 1) * 26, -4, 4 + n * 26 - 2 }, item[1], theme, function()
			item[2]()
			if self.wndMenu and self.wndMenu:IsValid() then self.wndMenu:Close() end
		end)
	end
	local h = 8 + #kids * 26
	local spec = G.Window("EldanLevellingMenu", { 0.5, 0.5, 0.5, 0.5, -110, -h / 2, 110, h / 2 }, theme, kids, { Escapable = true })
	spec.on = { WindowClosed = function(w, c) if w == c then w:Destroy() end end }
	self.wndMenu = G.Create(spec, nil)
	self.wndMenu:ToFront()
end

-- Fade in combat (a setting).
function LV:OnUnitEnteredCombat(unit, bInCombat)
	if not (self.wnd and self.wnd:IsValid() and unit and unit == GameLib.GetPlayerUnit()) then return end
	self.wnd:SetOpacity((bInCombat and Cfg().fade) and 0.35 or 1, 4)
end

local function Build(self)
	E, G, L = LV.E, LV.E.Gui, LV.L
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	local theme = E:Theme()
	local compact = Cfg().compact
	self.builtCompact = compact
	local h = compact and HEAD + 8 or HEIGHT
	local function Default2() local d = Default() d[8] = d[6] + h return d end
	local kids = {
		G.Text("Title", { 0, 0, 1, 0, 8, 0, -90, HEAD }, L.LvlGuideTitle, { color = theme.title }),
		G.Button("Back", { 1, 0, 1, 0, -84, 3, -60, HEAD - 3 }, "<", theme, function() self:Back() end),
		G.Button("SkipTop", { 1, 0, 1, 0, -56, 3, -32, HEAD - 3 }, ">", theme, function() self:SkipStep() end),
		G.Button("Close", { 1, 0, 1, 0, -28, 3, -4, HEAD - 3 }, "x", theme, function() self:Toggle() end),
	}
	local y = compact and 0 or HEAD
	-- Room for three lines of an objective, from the top: a centred text that does not fit loses its first line.
	kids[#kids + 1] = G.Text("Current", { 0, 0, 1, 0, 8, y, compact and -122 or -70, y + (compact and HEAD or CUR) }, "", { color = theme.accent, wrap = not compact, font = not compact and E.Media.fontBold or nil })
	local cur = kids[#kids]
	-- ponytail: compact stays one plain line in the step's colour; a line each in AML needs room it does not have.
	if not compact then cur.class = "MLWindow" end
	cur.attrs.IgnoreMouse, cur.attrs.DT_VCENTER, cur.attrs.AutoScaleTextOff = false, compact, compact
	cur.on = { MouseButtonUp = function(w, c, eButton)
		if w == c and eButton == GameLib.CodeEnumInputMouse.Right and self.current then self:Menu(self.current) end
	end }
	-- Compact: the count and the distance side by side on the one line; else the distance under the count.
	kids[#kids + 1] = G.Text("Count", { 1, 0, 1, 0, compact and -120 or -70, y, compact and -66 or -8, y + (compact and HEAD or 20) }, "", { right = true, color = theme.text })
	kids[#kids + 1] = G.Text("Distance", { 1, 0, 1, 0, compact and -62 or -70, y + (compact and 0 or 18), -8, y + (compact and HEAD or 36) }, "", { right = true, color = theme.textDim })
	kids[#kids + 1] = G.Text("Sub", { 0, 0, 1, 0, 8, y + CUR, -8, y + CUR + 18 }, "", { color = theme.textDim })
	kids[#kids + 1] = G.Flat("Rule", { 0, 0, 1, 0, 8, y + CUR + 21, -8, y + CUR + 22 }, theme.edge)
	for i = 1, NEXT do
		local top = y + CUR + 24 + (i - 1) * ROWH
		local row = G.Text("Next" .. i, { 0, 0, 1, 0, 12, top, -8, top + ROWH }, "", { color = theme.textDim })
		row.attrs.IgnoreMouse, row.attrs.AutoScaleTextOff = false, true -- cut with "..." (LV.Fit), never shrunk
		row.on = { MouseButtonUp = function(w, c, eButton)
			if w == c and eButton == GameLib.CodeEnumInputMouse.Right and w:GetData() then self:Menu(w:GetData()) end
		end }
		kids[#kids + 1] = row
	end
	kids[#kids + 1] = G.Button("Skip", { 0, 1, 0, 1, 8, -52, 70, -30 }, L.LvlSkip, theme, function() self:SkipStep() end)
	kids[#kids + 1] = G.Button("Done", { 0, 1, 0, 1, 74, -52, 136, -30 }, L.LvlDone, theme, function() self:MarkDone() end)
	kids[#kids + 1] = G.Text("Progress", { 1, 1, 1, 1, -80, -52, -8, -30 }, "", { right = true, color = theme.textDim })
	kids[#kids + 1] = G.Text("Xp", { 0, 1, 1, 1, 8, -26, -8, -4 }, "", { color = theme.textDim })
	if compact then
		-- One line: the current step, the count and the distance; the rest is not built.
		kids = { kids[5], kids[6], kids[7] }
		kids[#kids + 1] = G.Text("Sub", { 0, 0, 0, 0, 0, 0, 0, 0 }, "", {})
		for i = 1, NEXT do kids[#kids + 1] = G.Text("Next" .. i, { 0, 0, 0, 0, 0, 0, 0, 0 }, "", {}) end
		kids[#kids + 1] = G.Text("Progress", { 0, 0, 0, 0, 0, 0, 0, 0 }, "", {})
		kids[#kids + 1] = G.Text("Xp", { 0, 0, 0, 0, 0, 0, 0, 0 }, "", {})
	end
	local spec = G.Window("EldanLevelling", Default2(), theme, kids, nil, { header = not compact and HEAD or nil })
	self.wnd = G.Create(spec, nil)
	E:RegisterMover("levelling", self.wnd, L.LvlGuideMover, Default2)
	self.wnd:Show(Cfg().enabled, true)
end
LV.builders[#LV.builders + 1] = Build

function LV:OnLoadParts()
	Apollo.RegisterEventHandler("UnitEnteredCombat", "OnUnitEnteredCombat", self)
	LV.E:On("OptionChanged", function(path) if path == "levelling.compact" then self:Rebuild() end end)
	if self.OnLoadDialog then self:OnLoadDialog() end
	if self.OnLoadRecorder then self:OnLoadRecorder() end
	if self.OnLoadPins then self:OnLoadPins() end
end
