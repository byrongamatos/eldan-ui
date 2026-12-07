-- Eldan UI alerts: your own icons, bars, texts, textures and 3D models that show when something happens, in the
-- spirit of WeakAuras (our own design and code). An alert has triggers (all or any must be active), a display,
-- conditions that change its look, animations, sounds and chat lines on show and hide, and load conditions.
-- Groups lay their alerts out in a row or column. Custom Lua code runs in its own environment: it reads the game's
-- functions but its globals stay its own. Alerts are shared as text strings (EUA1:, compressed).
--
-- Saved in the profile: alerts.list[id] = alert, alerts.order = { ids }. Edited in /eui (Alerts); /eui alerts
-- opens it there.

EldanUI_Alerts = EldanUI_Alerts or { inits = {}, strings = {} }
local AL = EldanUI_Alerts
local E, G, L, U
table.insert(AL.inits, function() E, G, U = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.Util L = E.L end)

table.insert(AL.strings, {
	Alerts = "Custom alerts", AlertError = "Alert '%s' has an error: %s",
	PackInstalled = "Installed the %s pack: %d alerts.",
	PackUpdated = "Updated the %s pack to version %d: %d alerts replaced, %d added, %d removed; %d you changed were kept as they are.",
	PackError = "The %s pack could not be installed: %s",
	PackTitle = "Encounter pack", PackNew = "%s: %d alerts.", PackUpdate = "%s: version %d is here.",
	PackKeeps = "Alerts you changed are kept.", PackInstall = "Install", PackDoUpdate = "Update", PackLater = "Not now",
	PackNone = "No encounter packs are waiting.",
	AnimNone = "None", AnimFade = "Fade", AnimPulse = "Pulse", AnimFlash = "Flash", AnimSpin = "Spin",
})

local SOUNDS = { "", "PlayUISocialWhisper", "PlayUISocialFriendAlert", "PlayUI55ErrorVirtual", "PlayUIAchievementGranted",
	"PlayUIWindowNeedVsGreedOpen", "PlayUIDatachronEnd", "PlayUIVendorRepair", "PlayUI16BuyVirtual", "PlayUI45LiftVirtual" }
AL.sounds = SOUNDS

local FADE = 0.25
AL.views, AL.errors, AL.codeStatus = {}, {}, {}

local function DB() return E.db.profile.alerts end

-- Defaults of the parts every alert has.
local BASE = {
	enabled = true, need = "all",
	anim = { start = "fade", main = "none", finish = "fade" },
	conditions = {},
	actions = { showSound = "", showChat = "", hideSound = "", countdown = "" },
	load = { combat = "any", group = "any", class = "any", zone = "", pvp = "any", encounter = "" },
}
local CONDITION = { var = "time", op = "below", num = 3, color = "ffe04040", pulse = false, hide = false }
AL.conditionDefaults = CONDITION

-- What a new alert of each kind starts with.
local STARTER = {
	icon = { "aura" }, bar = { "cast" }, text = { "stat" }, texture = { "status" }, model = { "status" }, group = {},
}

-- Fill in whatever an alert (new, old or imported) lacks.
function AL.Fill(a)
	U.MergeDefaults(a, BASE)
	a.display = U.MergeDefaults(a.display or {}, AL.displayDefaults[a.kind])
	a.display.kind = nil -- older versions wrote it here while building; an alert holds only what the player set
	a.triggers = a.triggers or {}
	for _, t in ipairs(a.triggers) do
		local def = AL.triggers[t.type]
		if def then U.MergeDefaults(t, def.defaults) end
	end
	for _, c in ipairs(a.conditions) do U.MergeDefaults(c, CONDITION) end
	return a
end

function AL:NewId()
	local db = DB()
	db.nextId = (db.nextId or 1) + 1
	return "a" .. db.nextId
end

function AL:Add(a, bFront)
	local db = DB()
	a.id = self:NewId()
	db.list[a.id] = AL.Fill(a)
	table.insert(db.order, bFront and 1 or #db.order + 1, a.id)
	return a
end

function AL:New(strKind)
	local a = { kind = strKind, name = L[AL.kindLabel[strKind]] .. " " .. (#DB().order + 1), triggers = {} }
	for _, strType in ipairs(STARTER[strKind]) do
		a.triggers[#a.triggers + 1] = U.Copy(AL.triggers[strType].defaults)
		a.triggers[#a.triggers].type = strType
	end
	if strKind == "text" then a.display = { text1 = "%n %p" } end
	return self:Add(a)
end

function AL:Get(id) return DB().list[id or ""] end

function AL:Children(id)
	local list = {}
	for _, cid in ipairs(DB().order) do
		local c = DB().list[cid]
		if c and c.parent == id then list[#list + 1] = c end
	end
	return list
end

function AL:Delete(id)
	local db = DB()
	for _, c in ipairs(self:Children(id)) do c.parent = nil end
	db.list[id] = nil
	for i, x in ipairs(db.order) do if x == id then table.remove(db.order, i) break end end
	E:UnregisterMover("alert_" .. id)
	E.db.profile.movers["alert_" .. id] = nil
end

-- Custom code: compiled once per text, in an environment of its own that reads the game's globals.
local code = {}
function AL:RunCode(a, strCode, state, now)
	if not strCode or strCode == "" then return false end
	local byAlert = code[a.id] or {}
	code[a.id] = byAlert
	local c = byAlert[strCode]
	if not c then
		local fn, err = loadstring("local state, now = ...; " .. strCode, "alert " .. tostring(a.name))
		if fn then setfenv(fn, setmetatable({}, { __index = _G })) end
		c = { fn = fn, err = err }
		byAlert[strCode] = c
	end
	if c.err then return false end
	local ok, r = pcall(c.fn, state, now)
	if not ok then
		c.err = r
		AL.errors[a.id] = r
		-- While the code is being edited, its error shows under its box; otherwise in chat.
		local w = E.wndConfig and AL.codeStatus[strCode] and G.Find(E.wndConfig, AL.codeStatus[strCode])
		if w then w:SetText(string.format(L.AlertCodeError, tostring(r))) else E:Print(string.format(L.AlertError, tostring(a.name), tostring(r))) end
		return false
	end
	return true, r
end

function AL:CodeError(a)
	for _, c in pairs(code[a.id] or {}) do if c.err then return c.err end end
	return AL.errors[a.id]
end

-- Load conditions: is the alert in play right now?
local function Loaded(a, me, now)
	local l = a.load
	if l.encounter ~= "" and not AL.FightStart(l.encounter, now) then return false end
	if l.combat ~= "any" and (l.combat == "in") ~= (me:IsInCombat() and true or false) then return false end
	if l.group == "solo" and GroupLib.InGroup() then return false end
	if l.group == "group" and not GroupLib.InGroup() then return false end
	if l.group == "raid" and not GroupLib.InRaid() then return false end
	if l.pvp ~= "any" then
		local bPvp = me:IsPvpFlagged() or (MatchingGameLib and MatchingGameLib.IsInPvpGame())
		if (l.pvp == "on") ~= (bPvp and true or false) then return false end
	end
	if l.class ~= "any" and me:GetClassId() ~= GameLib.CodeEnumClass[l.class] then return false end
	if l.zone ~= "" then
		local z = GameLib.GetCurrentZoneMap()
		if not (z and z.strName and z.strName:lower():find(l.zone:lower(), 1, true)) then return false end
	end
	return true
end

-- The triggers: all or any active; the state is the first active trigger's.
local function Evaluate(a, now)
	local state, nActive = nil, 0
	for _, t in ipairs(a.triggers) do
		local def = AL.triggers[t.type]
		local active, s = false, nil
		if def then active, s = def.Check(t, now, a) end
		if active then
			nActive = nActive + 1
			state = state or s or {}
		elseif a.need == "all" then
			return false
		end
	end
	if #a.triggers == 0 or nActive == 0 then return false end
	return true, state
end

local function Var(c, s, now)
	if c.var == "time" then return s.expires and (s.expires - now) or nil end
	if c.var == "stacks" then return s.stacks or 0 end
	if c.var == "value" then return s.value end
	if c.var == "percent" then return (s.max and s.max > 0) and (s.value or 0) * 100 / s.max or nil end
end

local function Look(a, s, now)
	local look = {}
	for _, c in ipairs(a.conditions) do
		local x = Var(c, s, now)
		if x and ((c.op == "below" and x < c.num) or (c.op == "above" and x > c.num) or (c.op == "equal" and x == c.num)) then
			look.color = c.color ~= "" and c.color or look.color
			look.pulse = look.pulse or c.pulse
			look.hide = look.hide or c.hide
		end
	end
	return look
end

-- A made-up state for the alert being edited, so it can be seen and placed.
local previewIcon
local function Preview(a, now)
	previewIcon = previewIcon or AL.BarIcon()
	return { name = a.name, icon = previewIcon, stacks = 3, value = 60, max = 100, expires = now + 10 - now % 10, duration = 10 }
end

-- The icon of the first ability on the action bar (the bar holds ability ids, not spell ids).
function AL.BarIcon()
	local icon, byId = "", {}
	for _, x in ipairs(AbilityBook.GetAbilitiesList() or {}) do byId[x.nId] = x end
	for _, nId in ipairs(ActionSetLib.GetCurrentActionSet() or {}) do
		local x = byId[nId]
		local tier = x and x.tTiers and x.tTiers[x.nCurrentTier or 1]
		if tier and tier.splObject then icon = tier.splObject:GetIcon() break end
	end
	return icon
end

local function Act(a, bShow, s, now)
	local act = a.actions
	local strSound = bShow and act.showSound or act.hideSound
	if strSound ~= "" and Sound[strSound] then Sound.Play(Sound[strSound]) end
	if bShow and act.showChat ~= "" then E:Print(AL.Format(act.showChat, s or {}, now)) end
end

function AL:Destroy()
	for _, v in pairs(self.views or {}) do
		if v.wnd and v.wnd:IsValid() then v.wnd:Destroy() end
	end
	self.views = {}
end

function AL:Build()
	self:Destroy()
	self.errors = {}
	local theme = E:Theme()
	local db = DB()
	self.eventTriggers = {}
	for _, id in ipairs(db.order) do
		local a = db.list[id]
		if a then
			AL.Fill(a)
			local ok, v = pcall(self.BuildView, self, a, theme)
			if ok then
				self.views[id] = v
				local key = "alert_" .. id
				if a.parent and self:Get(a.parent) or v.world then
					E:UnregisterMover(key)
				else
					local w, h = a.display.w, a.display.h
					E:RegisterMover(key, v.wnd, a.name, { 0.5, 0.5, 0.5, 0.5, -w / 2, -h - 290, w / 2, -290 })
				end
			else
				self.errors[id] = v
			end
			for _, t in ipairs(a.enabled and a.triggers or {}) do
				if t.type == "event" then self.eventTriggers[#self.eventTriggers + 1] = t end
			end
		end
	end
end

-- Show or hide a view, with the start and finish animations.
local function SetShown(v, a, bShow, now)
	if bShow then
		v.hiding = nil
		if not v.shown then
			v.shown, v.shownAt = true, now
			v.wnd:Show(true)
			if a.anim.start == "fade" then v.wnd:SetOpacity(0) end
		end
	elseif v.shown and not v.hiding then
		if a.anim.finish == "fade" then v.hiding = now else v.shown = false v.wnd:Show(false) end
	end
end

-- Each frame: fades, pulse, flash and spin.
local function Animate(v, a, now)
	if not v.shown then return end
	local alpha = 1
	if v.hiding then
		alpha = 1 - (now - v.hiding) / FADE
		if alpha <= 0 then
			v.shown, v.hiding = false, nil
			v.wnd:Show(false)
			return
		end
	elseif a.anim.start == "fade" then
		alpha = math.min(1, (now - v.shownAt) / FADE)
	end
	local main = v.pulse and "pulse" or a.anim.main
	if main == "pulse" then
		alpha = alpha * (0.65 + 0.35 * math.cos((now - v.shownAt) * 2 * math.pi))
	elseif main == "flash" then
		alpha = alpha * (((now - v.shownAt) * 4) % 2 < 1 and 1 or 0.15)
	end
	if v.alpha ~= alpha then v.alpha = alpha v.wnd:SetOpacity(alpha) end
	local rot = main == "spin" and ((now - v.shownAt) * 180) % 360 or (a.display.rotation or 0)
	if v.rotation ~= rot then v.rotation = rot v.wnd:SetRotation(rot) end
end

-- Children of a group, placed one after another from the group's spot.
local function Layout(self, g, now)
	local gv = self.views[g.id]
	if not gv then return end
	local p1, p2, p3, p4 = gv.wnd:GetAnchorPoints()
	local l, t = gv.wnd:GetAnchorOffsets()
	local d = g.display
	local list = {}
	for _, c in ipairs(self:Children(g.id)) do
		local v = self.views[c.id]
		if v and v.shown and not v.world then list[#list + 1] = { v = v, s = v.state or {} } end
	end
	if d.sort == "time" then
		table.sort(list, function(x, y) return (x.s.expires or math.huge) < (y.s.expires or math.huge) end)
	end
	local x, y = l, t
	for _, e in ipairs(list) do
		local v = e.v
		local px, py = x, y
		if d.grow == "left" then px = x - v.w + gv.w end
		if d.grow == "up" then py = y - v.h + gv.h end
		if v.at ~= px .. ":" .. py then
			v.at = px .. ":" .. py
			v.wnd:SetAnchorPoints(p1, p2, p3, p4)
			v.wnd:SetAnchorOffsets(px, py, px + v.w, py + v.h)
		end
		if d.grow == "right" then x = x + v.w + d.spacing
		elseif d.grow == "left" then x = x - v.w - d.spacing
		elseif d.grow == "down" then y = y + v.h + d.spacing
		else y = y - v.h - d.spacing end
	end
end

function AL:UpdateOne(a, me, now, preview)
	local v = self.views[a.id]
	if not v or a.kind == "group" then return end
	local active, s = false, nil
	if a.enabled and Loaded(a, me, now) then active, s = Evaluate(a, now) end
	if not active and preview == a.id then active, s = true, Preview(a, now) end
	s = s or v.state or {}
	local look = active and Look(a, s, now) or {}
	local strCustom
	if active and a.display.code ~= "" then
		local ok, r = self:RunCode(a, a.display.code, s, now)
		strCustom = ok and r ~= nil and tostring(r) or nil
	end
	if active and not look.hide then
		active = self:Paint(v, a, s, now, look, strCustom)
	else
		active = false
	end
	v.pulse = look.pulse
	-- The countdown sound: at 3, 2 and 1 seconds left.
	local left = active and s.expires and math.ceil(s.expires - now)
	if left and left >= 1 and left <= 3 and v.count ~= left and Sound[a.actions.countdown] then Sound.Play(Sound[a.actions.countdown]) end
	v.count = left
	if active ~= (v.active or false) then
		Act(a, active, s, now)
		v.active = active
	end
	v.state = s
	SetShown(v, a, active, now)
end

function AL:Update()
	local me = GameLib.GetPlayerUnit()
	if not me then return end
	local now = GameLib.GetGameTime()
	local db = DB()
	AL.tick = AL.tick + 1
	if me:IsInCombat() then self:ScanCasts(now) end
	local preview = E.wndConfig and E.configGroup == "alerts" and self.selected or nil
	for _, id in ipairs(db.order) do
		local a = db.list[id]
		if a and not self.errors[id] then
			local ok, err = pcall(self.UpdateOne, self, a, me, now, preview)
			if not ok then
				self.errors[id] = err
				E:Print(string.format(L.AlertError, tostring(a.name), tostring(err)))
			end
		end
	end
	for _, id in ipairs(db.order) do
		local a = db.list[id]
		if a and a.kind == "group" then Layout(self, a, now) end
	end
end

-- Packs: an addon folder (EldanUI_Pack_<Instance>) sets EldanUI_Packs[id] = { id, name, version, alerts = { ... } },
-- each alert with a key, its group's key (parent) and, at the top, a place (pos = { x, y } from the screen centre).
-- The first time a pack is seen its alerts are copied in. A higher version replaces each alert the player has not
-- changed since, adds the new ones and drops the ones it no longer has; what the player changed or deleted stays so.
-- Saved in the profile: alerts.packs[id] = { version, ids = { [key] = alert id }, copies = { [key] = as installed } }.
local function Same(a, b, bTop)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not (bTop and (k == "id" or k == "parent")) and not Same(v, b[k]) then return false end end
	for k in pairs(b) do if not (bTop and (k == "id" or k == "parent")) and a[k] == nil then return false end end
	return true
end

function AL:SyncPack(p)
	local db = DB()
	db.packs = db.packs or {}
	local bNew = db.packs[p.id] == nil
	local rec = db.packs[p.id] or { version = 0, ids = {}, copies = {} }
	if rec.version >= p.version then return end
	local n, seen, added = { added = 0, replaced = 0, kept = 0, removed = 0 }, {}, {}
	for _, src in ipairs(p.alerts) do
		local key = src.key
		seen[key] = true
		local a = U.Copy(src)
		a.key, a.pos, a.parent, a.pack, a.packKey = nil, nil, nil, p.id, key
		AL.Fill(a)
		local id = rec.ids[key]
		local cur = id and db.list[id]
		if not id then
			self:Add(a)
			added[#added + 1] = { a, src.parent }
			rec.ids[key] = a.id
			if src.pos then
				local x, y = src.pos[1], src.pos[2]
				E.db.profile.movers["alert_" .. a.id] = { 0.5, 0.5, 0.5, 0.5, x, y, x + a.display.w, y + a.display.h }
			end
			n.added = n.added + 1
		elseif cur and Same(AL.Fill(U.Copy(rec.copies[key])), cur, true) then
			a.id, a.parent = id, cur.parent
			db.list[id] = a
			n.replaced = n.replaced + 1
		elseif cur then
			n.kept = n.kept + 1
		end
		-- ponytail: a deleted alert keeps its key (pointing nowhere), so updates do not bring it back.
		if not id or db.list[id] == a then rec.copies[key] = U.Copy(a) end
	end
	for _, x in ipairs(added) do x[1].parent = x[2] and rec.ids[x[2]] or nil end
	for key, id in pairs(rec.ids) do
		if not seen[key] then
			local cur = db.list[id]
			if cur and Same(AL.Fill(U.Copy(rec.copies[key])), cur, true) then self:Delete(id) n.removed = n.removed + 1 end
			rec.ids[key], rec.copies[key] = nil, nil
		end
	end
	rec.version = p.version
	db.packs[p.id] = rec
	if bNew then E:Print(string.format(L.PackInstalled, p.name, n.added))
	else E:Print(string.format(L.PackUpdated, p.name, p.version, n.replaced, n.added, n.removed, n.kept)) end
	return n
end

-- Packs are installed only when the player says so. "Not now" holds until the next login,
-- or until /eui packs asks again.
AL.declined = {}

function AL:PendingPacks()
	local packs, t = DB().packs or {}, {}
	for _, p in pairs(EldanUI_Packs or {}) do
		local rec = packs[p.id]
		if (rec and rec.version or 0) < p.version and not self.declined[p.id .. ":" .. p.version] then t[#t + 1] = p end
	end
	table.sort(t, function(a, b) return a.id < b.id end)
	return t
end

function AL:InstallPack(p)
	local ok, n = pcall(self.SyncPack, self, p)
	if not ok then E:Print(string.format(L.PackError, tostring(p.name), tostring(n))) end
	if ok and n then self:Build() end
end

-- One prompt at a time, for the first pack waiting; each answer moves on to the next.
function AL:AskPacks(bAgain, bSay)
	if bAgain then self.declined = {} end
	if self.wndPack and self.wndPack:IsValid() then self.wndPack:Destroy() end
	self.wndPack = nil
	local p = self:PendingPacks()[1]
	if not p then
		if bSay then E:Print(L.PackNone) end
		return
	end
	local rec = (DB().packs or {})[p.id]
	local theme = E:Theme()
	local lines = rec and { string.format(L.PackUpdate, p.name, p.version), L.PackKeeps } or { string.format(L.PackNew, p.name, #p.alerts) }
	local h = 34 + #lines * 18 + 40
	local children = { G.Text("Title", { 0, 0, 1, 0, 10, 4, -10, 26 }, L.PackTitle, { font = E.Media.fontHeader, color = theme.title }) }
	for i, line in ipairs(lines) do
		children[#children + 1] = G.Text("Line" .. i, { 0, 0, 1, 0, 12, 30 + (i - 1) * 18, -12, 48 + (i - 1) * 18 }, line, { color = theme.text })
	end
	local y = 34 + #lines * 18
	children[#children + 1] = G.Button("Yes", { 0, 0, 0, 0, 12, y, 162, y + 26 }, rec and L.PackDoUpdate or L.PackInstall, theme, function()
		self:InstallPack(p)
		self:AskPacks()
	end)
	children[#children + 1] = G.Button("Later", { 0, 0, 0, 0, 170, y, 320, y + 26 }, L.PackLater, theme, function()
		self.declined[p.id .. ":" .. p.version] = true
		self:AskPacks()
	end)
	self.wndPack = G.Create(G.Window("EldanAlertPack", { 0.5, 0, 0.5, 0, -166, 160, 166, 160 + h }, theme, children), nil)
end

function AL:OnNextFrame()
	if not self.nFrame then self:AskPacks() end
	self.nFrame = (self.nFrame or 0) + 1
	if self.nFrame % 2 == 0 then self:Update() end
	local now = GameLib.GetGameTime()
	local db = DB()
	for id, v in pairs(self.views) do
		local a = db.list[id]
		if a and v.shown then Animate(v, a, now) end
	end
end

function AL:OnLoad()
	for _, fn in ipairs(self.inits) do fn() end
	for _, t in ipairs(self.strings) do for k, v in pairs(t) do rawset(L, k, v) end end
	self.views, self.errors = {}, {}
	E:RegisterDefaults("alerts", { list = {}, order = {}, nextId = 1 })
	E:RegisterOptions("alerts", L.Alerts, 65, {})
	self:Build()
	local function Rebuild() self:Build() end
	E:On("ProfileChanged", function() self:AskPacks(true) self:Build() end)
	E:On("ThemeChanged", Rebuild)
	E:On("ConfigOpening", function() E.optionGroups.alerts.options = self:EditorOptions() end)
	E.slash.packs = function() self:AskPacks(true, true) end
	E.slash.alerts = function()
		E.configGroup = "alerts"
		if E.wndConfig then E:RefreshConfig() else E:ToggleConfig() end
	end
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
	Apollo.RegisterEventHandler("AbilityBookChange", "OnAbilityBookChange", self)
	Apollo.RegisterEventHandler("UnitCreated", "OnUnitCreated", self)
	Apollo.RegisterEventHandler("UnitDestroyed", "OnUnitDestroyed", self)
	Apollo.RegisterEventHandler("ChatMessage", "OnChatMessage", self)
	for strEvent, strKind in pairs(AL.eventKinds) do
		self["OnLog" .. strEvent] = function(_, t) self:OnCombatEvent(strKind, t) end
		Apollo.RegisterEventHandler(strEvent, "OnLog" .. strEvent, self)
	end
end

function AL:OnAbilityBookChange()
	AL.ResetAbilities()
	previewIcon = nil
end

Apollo.RegisterAddon(AL, false, "", { "EldanUI" })
