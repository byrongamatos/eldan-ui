-- Eldan UI alerts: the editor (the Alerts page of /eui) and sharing. The page is rebuilt from the alerts each time
-- the settings window draws: the list, then every part of the selected alert. Shared strings start with EUA1:
-- and hold the alert and, for a group, its alerts. An import that carries Lua code asks first.

EldanUI_Alerts = EldanUI_Alerts or { inits = {}, strings = {} }
local AL = EldanUI_Alerts
local E, L, U

table.insert(AL.strings, {
	AlertsHelp = "Alerts show an icon, bar, text, texture or 3D model when their triggers are active. The alert you "
		.. "select here shows a preview while this page is open. Place alerts with /eui move.",
	AlertNewKind = "Kind of the new alert", AlertCreate = "Create the alert", AlertsYours = "Your alerts",
	AlertsNone = "No alerts yet: pick a kind above and create one.", AlertOff = "off", AlertInGroup = "in %s",
	AlertImport = "Import", AlertImportHelp = "Paste an alert string (it starts with EUA1:) and import it:",
	AlertPasteImport = "Paste and import", AlertImported = "Imported %d alert(s).", AlertImportFailed = "That alert string could not be imported: %s.",
	AlertCodeWarning = "This string has Lua code in it. Code can do anything an addon can. Only import it from someone you trust.",
	AlertImportCode = "Import it with the code", AlertImportCancel = "Cancel",
	AlertName = "Name (press Enter)", AlertEnabled = "On", AlertGroup = "Group", AlertNoGroup = "None",
	AlertMove = "Move alerts", AlertExport = "Copy as a string", AlertParts = "This alert is too big for one string (the game pastes at most 31,744 characters), so it is in %d parts. Copy and import them one by one, in any order.",
	AlertExportPart = "Copy part %d of %d", AlertPartRead = "Read part %d of %d: now copy and import the next one.",
	AlertDuplicate = "Duplicate", AlertDelete = "Delete", AlertDeleteSure = "Click again to delete",
	AlertTrigger = "Trigger %d", AlertTriggerType = "Type", AlertAddTrigger = "Add a trigger", AlertRemoveTrigger = "Remove this trigger",
	AlertNeed = "Show when", NeedAll = "All triggers are active", NeedAny = "Any trigger is active",
	AlertDisplay = "Display", AlertWidth = "Width", AlertHeight = "Height", AlertColor = "Colour", AlertTextColor = "Text colour",
	AlertText1 = "Text", AlertText2 = "Second text", AlertFont = "Font", AlertSprite = "Sprite (empty: the trigger's icon)",
	AlertTexSprite = "Sprite name", AlertRotation = "Rotation", AlertShade = "Darken as time runs out",
	AlertShowIcon = "Show the icon", AlertInverse = "Fill up instead of draining", AlertModelUnit = "Whose model",
	AlertGrow = "Grow", GrowRight = "Right", GrowLeft = "Left", GrowDown = "Down", GrowUp = "Up",
	AlertSpacing = "Spacing", AlertSort = "Order", SortNone = "As listed", SortTime = "Soonest to end first",
	AlertWorld = "Show over a unit's head", WorldNone = "No: where move mode puts it", AlertWorldY = "Height above the head",
	AlertTokens = "In texts: %n name, %u who has it, %t time left, %s stacks, %v value, %m maximum, %p percent, %c the custom text.",
	AlertTextCode = "Custom text (%c): Lua code that returns a string. It gets state and now.",
	AlertAnim = "Animation", AnimStart = "When it shows", AnimMain = "While shown", AnimFinish = "When it hides",
	AlertConditions = "Conditions", AlertCondition = "Condition %d", CondWhen = "When", CondTime = "Time left",
	CondStacks = "Stacks", CondValue = "Value", CondPercent = "Percent", CondIs = "Is", OpEqual = "Equal to",
	CondNumber = "Number", CondColor = "Change the colour to", CondPulse = "Pulse", CondHide = "Hide it",
	AlertAddCondition = "Add a condition", AlertRemoveCondition = "Remove this condition",
	AlertActions = "Sounds and messages", ActShowSound = "Sound when it shows", ActShowChat = "Message in your chat when it shows",
	ActHideSound = "Sound when it hides", SoundNone = "None",
	AlertLoad = "Load", LoadCombat = "Combat", LoadAny = "Any", LoadIn = "In combat", LoadOut = "Out of combat",
	LoadGroup = "Group", LoadSolo = "Alone", LoadInGroup = "In a group", LoadRaid = "In a raid",
	LoadPvp = "PvP", LoadPvpOn = "In PvP (flagged or in a match)", LoadPvpOff = "Not in PvP",
	LoadClass = "Class", LoadZone = "Zone name contains (empty: anywhere)",
	LoadEncounter = "Only in a fight against (unit names, separated by commas; empty: always)",
	ActCountdown = "Countdown sound (3, 2, 1 seconds before it runs out)", AlertCodeError = "Error in this alert's code: %s",
})

table.insert(AL.inits, function() E, L, U = EldanUI_Shared, EldanUI_Shared.L, EldanUI_Shared.Util end)

local PREFIX = "EUA1:"

local function Vals(list)
	local v = {}
	for i, x in ipairs(list) do v[i] = { x[1], L[x[2]] } end
	return v
end

-- After a change: rebuild the alerts, and the page when its shape changes.
local function Changed(bPage)
	AL:Build()
	if bPage then E:RefreshConfig() end
end

-- An option bound to a field of a table.
local function Field(tbl, key, kind, label, extra)
	local o = { type = kind, label = label, get = function() return tbl[key] end,
		set = function(v) tbl[key] = v Changed(kind == "select" or kind == "toggle") end }
	if kind == "number" then
		o.type, o.set = "input", nil
		o.get = function() return tostring(tbl[key]) end
		o.onChange = function(v) local n = tonumber(v) if n then tbl[key] = n Changed(false) end end
	elseif kind == "input" or kind == "code" then
		o.type, o.set = "input", nil
		o.onChange = function(v) tbl[key] = v Changed(false) end
		if kind == "code" then o.multiLine, o.height = true, 100 end
	end
	for k, v in pairs(extra or {}) do o[k] = v end
	return o
end

-- A code box and the line under it that shows the code's error as you type. AL.codeStatus maps the code to
-- that line, so an error while it runs shows there too instead of in chat.
local function CodeError(str)
	if not str or str == "" then return "" end
	local _, err = loadstring(str)
	return err and string.format(L.AlertCodeError, err) or ""
end

local function CodeOptions(opts, tbl, key)
	local name = "AlertCodeStatus" .. #opts
	local o = Field(tbl, key, "code", "")
	o.onChange = function(v)
		tbl[key] = v
		AL.codeStatus[v] = name
		Changed(false)
		local w = E.Gui.Find(E.wndConfig, name)
		if w then w:SetText(CodeError(v)) end
	end
	-- ponytail: one entry per text typed this session; small, cleared on /reloadui.
	AL.codeStatus[tbl[key] or ""] = name
	opts[#opts + 1] = o
	opts[#opts + 1] = { type = "text", name = name, label = CodeError(tbl[key]), height = 30 }
end

-- Export: the alert, and a group's alerts with it.
function AL:ExportString(a)
	local list = { a }
	if a.kind == "group" then for _, c in ipairs(self:Children(a.id)) do list[#list + 1] = c end end
	return U.Export({ v = 1, alerts = list }, PREFIX)
end

local function HasCode(list)
	for _, a in ipairs(list) do
		if type(a.display) == "table" and (a.display.code or "") ~= "" then return true end
		for _, t in ipairs(a.triggers or {}) do
			if t.type == "custom" and (t.code or "") ~= "" then return true end
		end
	end
	return false
end

-- A string longer than an edit box holds goes out in parts: EUA1:<i>/<n>:<check>:<piece>.
local function Check(str)
	local c = 0
	for i = 1, #str do c = (c * 31 + str:byte(i)) % 16777213 end
	return tostring(c)
end

function AL:ExportParts(a)
	local str = self:ExportString(a)
	if #str <= U.MaxPaste then return { str } end
	local body, size = str:sub(#PREFIX + 1), U.MaxPaste - 40
	local n, check, parts = math.ceil(#body / size), Check(body), {}
	for i = 1, n do parts[i] = PREFIX .. i .. "/" .. n .. ":" .. check .. ":" .. body:sub((i - 1) * size + 1, i * size) end
	return parts
end

-- The parts read so far (of one string at a time).
local partial = {}

-- Read a string: the alerts it holds (checked), or nil and a reason. A part is kept until all have been read:
-- then the 4th return value is true and the reason says how many are in.
function AL.ReadString(str)
	str = (str or ""):match("^%s*(.-)%s*$")
	local i, n, check, piece = str:match("^EUA1:(%d+)/(%d+):(%d+):([%w+/]*)$")
	if i then
		i, n = tonumber(i), tonumber(n)
		if partial.check ~= check or partial.n ~= n then partial = { check = check, n = n, got = 0 } end
		if i >= 1 and i <= n and not partial[i] then partial[i] = piece partial.got = partial.got + 1 end
		if partial.got < n then return nil, string.format(L.AlertPartRead, partial.got, n), nil, true end
		local body = table.concat(partial, "", 1, n)
		partial = {}
		if Check(body) ~= check then return nil, "its parts do not fit together" end
		str = PREFIX .. body
	end
	local t, err = U.Import(str, PREFIX)
	if not t then return nil, err end
	if type(t.alerts) ~= "table" or #t.alerts == 0 then return nil, "no alerts in it" end
	local list = {}
	for _, a in ipairs(t.alerts) do
		if type(a) ~= "table" or not AL.kindLabel[a.kind] then return nil, "unknown kind of alert" end
		if type(a.name) ~= "string" then a.name = "?" end
		local triggers = {}
		for _, tr in ipairs(type(a.triggers) == "table" and a.triggers or {}) do
			if type(tr) == "table" and AL.triggers[tr.type] then triggers[#triggers + 1] = tr end
		end
		a.triggers = triggers
		for _, part in ipairs({ "display", "anim", "actions", "load" }) do
			if type(a[part]) ~= "table" then a[part] = nil end
		end
		if type(a.conditions) ~= "table" then a.conditions = nil end
		list[#list + 1] = a
	end
	return list, nil, HasCode(list)
end

function AL:ImportList(list)
	local ids = {}
	for _, a in ipairs(list) do
		local old = a.id
		self:Add(a)
		ids[old or ""] = a.id
	end
	for _, a in ipairs(list) do
		a.parent = a.parent and ids[a.parent] or nil
	end
	self.selected = list[1].id
	Changed(true)
	E:Print(string.format(L.AlertImported, #list))
end

local function ImportOptions(self, opts)
	opts[#opts + 1] = { type = "header", label = L.AlertImport }
	if self.pending then
		opts[#opts + 1] = { type = "text", label = L.AlertCodeWarning, height = 46 }
		opts[#opts + 1] = { type = "execute", label = L.AlertImportCode, func = function()
			local list = self.pending
			self.pending = nil
			self:ImportList(list)
		end }
		opts[#opts + 1] = { type = "execute", label = L.AlertImportCancel, func = function() self.pending = nil E:RefreshConfig() end }
		return
	end
	opts[#opts + 1] = { type = "text", label = L.AlertImportHelp }
	opts[#opts + 1] = { type = "input", name = "AlertImportBox", label = "", get = function() return "" end }
	opts[#opts + 1] = { type = "execute", label = L.AlertPasteImport, func = function()
		local edit = E.Gui.Find(E.Gui.Find(E.wndConfig, "AlertImportBox"), "Edit")
		if not edit then return end
		if edit:GetText() == "" then edit:PasteTextFromClipboard() end
		local list, err, bCode, bPartial = AL.ReadString(edit:GetText())
		edit:SetText("")
		if bPartial then return E:Print(err) end
		if not list then return E:Print(string.format(L.AlertImportFailed, tostring(err))) end
		if bCode then
			self.pending = list
			E:RefreshConfig()
		else
			self:ImportList(list)
		end
	end }
end

local function TriggerOptions(a, opts)
	for i, t in ipairs(a.triggers) do
		opts[#opts + 1] = { type = "header", label = string.format(L.AlertTrigger, i) }
		local types = {}
		for _, k in ipairs(AL.triggerOrder) do types[#types + 1] = { k, L[AL.triggers[k].label] } end
		opts[#opts + 1] = { type = "select", label = L.AlertTriggerType, values = types, get = function() return t.type end,
			set = function(v)
				for k in pairs(t) do t[k] = nil end
				for k, x in pairs(U.Copy(AL.triggers[v].defaults)) do t[k] = x end
				t.type = v
				Changed(true)
			end }
		for _, f in ipairs(AL.triggers[t.type].fields) do
			local key, kind, label = f[1], f[2], L[f[3]]
			local extra = { hidden = f[7] and function() return f[7](t) end }
			if kind == "select" then extra.values = f[4] end
			if kind == "range" and f[5] > 1000 then kind = "number" end
			if kind == "range" then extra.min, extra.max, extra.step = f[4], f[5], f[6] end
			if kind == "code" then
				opts[#opts + 1] = { type = "text", label = label, height = 46 }
				CodeOptions(opts, t, key)
			else
				opts[#opts + 1] = Field(t, key, kind, label, extra)
			end
		end
		if #a.triggers > 1 then
			opts[#opts + 1] = { type = "execute", label = L.AlertRemoveTrigger, func = function() table.remove(a.triggers, i) Changed(true) end }
		end
	end
	opts[#opts + 1] = { type = "execute", label = L.AlertAddTrigger, func = function()
		local t = U.Copy(AL.triggers.aura.defaults)
		t.type = "aura"
		a.triggers[#a.triggers + 1] = t
		Changed(true)
	end }
	if #a.triggers > 1 then
		opts[#opts + 1] = Field(a, "need", "select", L.AlertNeed, { values = Vals({ { "all", "NeedAll" }, { "any", "NeedAny" } }) })
	end
end

local UNIT_VALUES = { { "player", "AlUnitPlayer" }, { "target", "AlUnitTarget" }, { "focus", "AlUnitFocus" }, { "targettarget", "AlUnitTargetTarget" } }

local function DisplayOptions(a, opts)
	local d, k = a.display, a.kind
	opts[#opts + 1] = { type = "header", label = L.AlertDisplay .. ": " .. L[AL.kindLabel[k]] }
	opts[#opts + 1] = Field(d, "w", "range", L.AlertWidth, { min = 8, max = 800, step = 4 })
	opts[#opts + 1] = Field(d, "h", "range", L.AlertHeight, { min = 8, max = 600, step = 2 })
	local colors = Vals(AL.colors)
	if k ~= "model" and k ~= "group" then opts[#opts + 1] = Field(d, "color", "select", L.AlertColor, { values = colors }) end
	if k == "icon" or k == "bar" or k == "text" then
		opts[#opts + 1] = { type = "text", label = L.AlertTokens, height = 46 }
		opts[#opts + 1] = Field(d, "text1", "input", L.AlertText1)
		if k ~= "text" then
			opts[#opts + 1] = Field(d, "text2", "input", L.AlertText2)
			opts[#opts + 1] = Field(d, "textColor", "select", L.AlertTextColor, { values = colors })
		end
		opts[#opts + 1] = Field(d, "font", "select", L.AlertFont, { values = Vals(AL.fonts) })
	end
	if k == "icon" then
		opts[#opts + 1] = Field(d, "sprite", "input", L.AlertSprite)
		opts[#opts + 1] = Field(d, "shade", "toggle", L.AlertShade)
	elseif k == "bar" then
		opts[#opts + 1] = Field(d, "showIcon", "toggle", L.AlertShowIcon)
		opts[#opts + 1] = Field(d, "inverse", "toggle", L.AlertInverse)
	elseif k == "texture" then
		opts[#opts + 1] = Field(d, "sprite", "input", L.AlertTexSprite)
		opts[#opts + 1] = Field(d, "rotation", "range", L.AlertRotation, { min = 0, max = 345, step = 15 })
	elseif k == "model" then
		opts[#opts + 1] = Field(d, "unit", "select", L.AlertModelUnit, { values = Vals(UNIT_VALUES) })
	elseif k == "group" then
		opts[#opts + 1] = Field(d, "grow", "select", L.AlertGrow, { values = Vals({ { "right", "GrowRight" }, { "left", "GrowLeft" }, { "down", "GrowDown" }, { "up", "GrowUp" } }) })
		opts[#opts + 1] = Field(d, "spacing", "range", L.AlertSpacing, { min = 0, max = 40 })
		opts[#opts + 1] = Field(d, "sort", "select", L.AlertSort, { values = Vals({ { "none", "SortNone" }, { "time", "SortTime" } }) })
		return
	end
	local worlds = Vals(UNIT_VALUES)
	table.insert(worlds, 1, { "", L.WorldNone })
	opts[#opts + 1] = Field(d, "world", "select", L.AlertWorld, { values = worlds })
	opts[#opts + 1] = Field(d, "worldY", "range", L.AlertWorldY, { min = 0, max = 200, step = 5, hidden = function() return d.world == "" end })
	if k ~= "model" and k ~= "texture" then
		opts[#opts + 1] = { type = "text", label = L.AlertTextCode, height = 30 }
		CodeOptions(opts, d, "code")
	end
end

local function MoreOptions(a, opts)
	local anims = Vals({ { "none", "AnimNone" }, { "fade", "AnimFade" } })
	opts[#opts + 1] = { type = "header", label = L.AlertAnim }
	opts[#opts + 1] = Field(a.anim, "start", "select", L.AnimStart, { values = anims })
	opts[#opts + 1] = Field(a.anim, "main", "select", L.AnimMain, { values = Vals({ { "none", "AnimNone" }, { "pulse", "AnimPulse" }, { "flash", "AnimFlash" }, { "spin", "AnimSpin" } }) })
	opts[#opts + 1] = Field(a.anim, "finish", "select", L.AnimFinish, { values = anims })

	opts[#opts + 1] = { type = "header", label = L.AlertConditions }
	for i, c in ipairs(a.conditions) do
		opts[#opts + 1] = { type = "text", label = string.format(L.AlertCondition, i) }
		opts[#opts + 1] = Field(c, "var", "select", L.CondWhen, { values = Vals({ { "time", "CondTime" }, { "stacks", "CondStacks" }, { "value", "CondValue" }, { "percent", "CondPercent" } }) })
		opts[#opts + 1] = Field(c, "op", "select", L.CondIs, { values = Vals({ { "below", "OpBelow" }, { "above", "OpAbove" }, { "equal", "OpEqual" } }) })
		opts[#opts + 1] = Field(c, "num", "number", L.CondNumber)
		opts[#opts + 1] = Field(c, "color", "select", L.CondColor, { values = Vals(AL.colors) })
		opts[#opts + 1] = Field(c, "pulse", "toggle", L.CondPulse)
		opts[#opts + 1] = Field(c, "hide", "toggle", L.CondHide)
		opts[#opts + 1] = { type = "execute", label = L.AlertRemoveCondition, func = function() table.remove(a.conditions, i) Changed(true) end }
	end
	if #a.conditions < 4 then
		opts[#opts + 1] = { type = "execute", label = L.AlertAddCondition, func = function()
			a.conditions[#a.conditions + 1] = U.Copy(AL.conditionDefaults)
			Changed(true)
		end }
	end

	local sounds = {}
	for i, s in ipairs(AL.sounds) do sounds[i] = { s, s == "" and L.SoundNone or s:gsub("^PlayUI", ""):gsub("Virtual$", "") } end
	opts[#opts + 1] = { type = "header", label = L.AlertActions }
	opts[#opts + 1] = Field(a.actions, "showSound", "select", L.ActShowSound, { values = sounds,
		onChange = function(v) if v ~= "" and Sound[v] then Sound.Play(Sound[v]) end end })
	opts[#opts + 1] = Field(a.actions, "showChat", "input", L.ActShowChat)
	opts[#opts + 1] = Field(a.actions, "hideSound", "select", L.ActHideSound, { values = sounds,
		onChange = function(v) if v ~= "" and Sound[v] then Sound.Play(Sound[v]) end end })
	opts[#opts + 1] = Field(a.actions, "countdown", "select", L.ActCountdown, { values = sounds,
		onChange = function(v) if v ~= "" and Sound[v] then Sound.Play(Sound[v]) end end })

	opts[#opts + 1] = { type = "header", label = L.AlertLoad }
	opts[#opts + 1] = Field(a.load, "combat", "select", L.LoadCombat, { values = Vals({ { "any", "LoadAny" }, { "in", "LoadIn" }, { "out", "LoadOut" } }) })
	opts[#opts + 1] = Field(a.load, "group", "select", L.LoadGroup, { values = Vals({ { "any", "LoadAny" }, { "solo", "LoadSolo" }, { "group", "LoadInGroup" }, { "raid", "LoadRaid" } }) })
	local classes = { { "any", L.LoadAny } }
	for _, name in ipairs({ "Warrior", "Engineer", "Esper", "Medic", "Stalker", "Spellslinger" }) do classes[#classes + 1] = { name, name } end
	opts[#opts + 1] = Field(a.load, "class", "select", L.LoadClass, { values = classes })
	opts[#opts + 1] = Field(a.load, "pvp", "select", L.LoadPvp, { values = Vals({ { "any", "LoadAny" }, { "on", "LoadPvpOn" }, { "off", "LoadPvpOff" } }) })
	opts[#opts + 1] = Field(a.load, "zone", "input", L.LoadZone)
	opts[#opts + 1] = Field(a.load, "encounter", "input", L.LoadEncounter)
end

function AL:EditorOptions()
	local db = E.db.profile.alerts
	if self.selected and not db.list[self.selected] then self.selected = nil end
	local opts = {
		{ type = "header", label = L.Alerts },
		{ type = "text", label = L.AlertsHelp, height = 46 },
	}
	local kinds = {}
	for _, k in ipairs(AL.kindOrder) do kinds[#kinds + 1] = { k, L[AL.kindLabel[k]] } end
	self.newKind = self.newKind or "icon"
	opts[#opts + 1] = { type = "select", label = L.AlertNewKind, values = kinds, get = function() return self.newKind end, set = function(v) self.newKind = v end }
	opts[#opts + 1] = { type = "execute", label = L.AlertCreate, func = function()
		self.selected = self:New(self.newKind).id
		Changed(true)
	end }
	opts[#opts + 1] = { type = "header", label = L.AlertsYours }
	if #db.order == 0 then opts[#opts + 1] = { type = "text", label = L.AlertsNone } end
	for _, id in ipairs(db.order) do
		local a = db.list[id]
		if a then
			local p = a.parent and db.list[a.parent]
			local label = (id == self.selected and "> " or "") .. a.name .. "  (" .. L[AL.kindLabel[a.kind]]
				.. (p and ", " .. string.format(L.AlertInGroup, p.name) or "") .. (a.enabled and "" or ", " .. L.AlertOff) .. ")"
			opts[#opts + 1] = { type = "execute", label = label, width = 520, func = function()
				self.selected = id
				self.confirmDelete = nil
				E:RefreshConfig()
			end }
		end
	end
	ImportOptions(self, opts)
	local a = db.list[self.selected or ""]
	if not a then return opts end

	opts[#opts + 1] = { type = "header", label = a.name }
	local err = self:CodeError(a)
	if err then opts[#opts + 1] = { type = "text", label = string.format(L.AlertCodeError, tostring(err)), height = 46 } end
	opts[#opts + 1] = { type = "input", label = L.AlertName, get = function() return a.name end,
		onReturn = function(v) if v ~= "" then a.name = v Changed(true) end end }
	opts[#opts + 1] = Field(a, "enabled", "toggle", L.AlertEnabled)
	if a.kind ~= "group" then
		local groups = { { "", L.AlertNoGroup } }
		for _, id in ipairs(db.order) do
			local g = db.list[id]
			if g and g.kind == "group" then groups[#groups + 1] = { id, g.name } end
		end
		opts[#opts + 1] = { type = "select", label = L.AlertGroup, values = groups, get = function() return a.parent or "" end,
			set = function(v) a.parent = v ~= "" and v or nil Changed(true) end }
	end
	opts[#opts + 1] = { type = "execute", label = L.AlertMove, func = function() E:ToggleConfig() E:ToggleMoveMode(true) end }
	local parts = self:ExportParts(a)
	if #parts == 1 then
		opts[#opts + 1] = { type = "copy", label = L.AlertExport, get = function() return parts[1] end }
	else
		opts[#opts + 1] = { type = "text", label = string.format(L.AlertParts, #parts), height = 30 }
		for i, str in ipairs(parts) do
			opts[#opts + 1] = { type = "copy", label = string.format(L.AlertExportPart, i, #parts), get = function() return str end }
		end
	end
	opts[#opts + 1] = { type = "execute", label = L.AlertDuplicate, func = function()
		local list = AL.ReadString(self:ExportString(a))
		if list then
			for _, x in ipairs(list) do if x.id == a.id then x.name = x.name .. " 2" end end
			self:ImportList(list)
		end
	end }
	opts[#opts + 1] = { type = "execute", label = self.confirmDelete == a.id and L.AlertDeleteSure or L.AlertDelete, func = function()
		if self.confirmDelete ~= a.id then
			self.confirmDelete = a.id
		else
			self.confirmDelete, self.selected = nil, nil
			self:Delete(a.id)
			AL:Build()
		end
		E:RefreshConfig()
	end }
	if a.kind ~= "group" then TriggerOptions(a, opts) end
	DisplayOptions(a, opts)
	if a.kind ~= "group" then MoreOptions(a, opts) end
	return opts
end
