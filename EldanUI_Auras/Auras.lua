-- Eldan UI auras: your buffs and your debuffs as two movable grids of icons with stack counts and timers
-- (debuffs you can cleanse get a purple edge), and big icons in the middle of the screen for the procs and
-- buffs you name in the settings. Hovering an icon shows the aura's name and text. The client has no call to
-- cancel a buff, so right-click does nothing. /eui auras fills the grids with test icons for placing them.

local AU = {}
local E, G, L

local STRINGS = {
	Auras = "Auras", AurasBuffs = "Your buffs", AurasDebuffs = "Your debuffs", AurasProcs = "Highlighted procs and buffs",
	AuraSize = "Icon size", AuraPerRow = "Icons per row", AuraMax = "Most icons", AuraGrow = "Fill from",
	AuraGrowRight = "Left", AuraGrowLeft = "Right",
	AuraProcList = "Names of the buffs to highlight, separated by commas (for example: Clarity, Bolster)",
	AuraError = "Eldan UI auras stopped after an error: %s",
	AuraTestOn = "Showing test auras. Type /eui auras again to hide them.", AuraTestOff = "Test auras hidden.",
}

local TIME_H, GAP, MAX_PROCS = 13, 3, 6
local COLORS = { debuff = "ffcc3a3a", dispel = "ffb04df0", proc = "fff2d24a" }

local function Cfg(key) return E.db.profile.auras[key] end

local function AuraTime(n)
	if not n or n <= 0 then return "" end
	if n >= 3600 then return math.floor(n / 3600 + 0.5) .. "h" end
	if n >= 60 then return math.floor(n / 60 + 0.5) .. "m" end
	if n < 10 then return string.format("%.1f", n) end
	return tostring(math.floor(n))
end

-- A grid of `max` icons; per-row `per`; "right" fills from the left edge, "left" from the right edge.
function AU:BuildGrid(key, label, c, theme, nTimeH, default)
	local s, per = c.size, math.max(1, math.min(c.perRow, c.max))
	local rows = math.ceil(c.max / per)
	local cellH = s + nTimeH + GAP
	local w, h = per * (s + GAP) - GAP, rows * cellH - GAP
	local slots = {}
	for i = 1, c.max do
		local col, row = (i - 1) % per, math.floor((i - 1) / per)
		local x = c.grow == "left" and (w - (col + 1) * (s + GAP) + GAP) or col * (s + GAP)
		local y = row * cellH
		-- The timer sits under the icon, outside it, so it needs NoClip too.
		local time = G.Text("Time", { 0, 1, 1, 1, -5, 2, 5, 2 + nTimeH }, "", { center = true, font = E.Media.fontBold, color = theme.text })
		time.attrs.NoClip = true
		local slot = G.Window("Aura" .. i, G.Box(x, y, s, s), theme, {
			{ name = "Icon", anchor = G.Fill(0), attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" } },
			G.Text("Count", { 0, 0, 1, 0, 0, 0, -1, 13 }, "", { right = true, font = E.Media.fontBold }),
			time,
		}, { IgnoreMouse = false, NoClip = true }, { small = true })
		local n = i
		slot.on = { GenerateTooltip = function(wnd, wndControl)
			local grid = self.grids[key]
			local spl = grid and grid.spells[n]
			if wnd ~= wndControl or not spl then return end
			local strFlavor = spl:GetFlavor() or ""
			wnd:SetTooltip((spl:GetName() or "") .. (strFlavor ~= "" and "\n" .. strFlavor or ""))
		end }
		slots[i] = slot
	end
	local grid = { key = key, spells = {}, slots = {} }
	grid.wnd = G.Create({ name = "EldanAuras_" .. key, anchor = G.Box(0, 0, w, h), attrs = { IgnoreMouse = true, NoClip = true }, children = slots }, nil)
	for i = 1, c.max do
		local wnd = G.Find(grid.wnd, "Aura" .. i)
		grid.slots[i] = { wnd = wnd, icon = wnd:FindChild("Icon"), count = G.Find(wnd, "Count"), time = G.Find(wnd, "Time") }
		wnd:Show(false)
	end
	E:RegisterMover(key, grid.wnd, label, default(w, h))
	return grid
end

function AU:Destroy()
	for _, grid in pairs(self.grids or {}) do
		if grid.wnd and grid.wnd:IsValid() then grid.wnd:Destroy() end
	end
	self.grids = {}
end

function AU:Build()
	self:Destroy()
	local theme = E:Theme()
	-- Buffs and debuffs start at the top right, left of the minimap; the procs above the middle.
	self.grids.buffs = self:BuildGrid("buffs", L.AurasBuffs, Cfg("buffs"), theme, TIME_H, function(w, h)
		return { 1, 0, 1, 0, -240 - w, 12, -240, 12 + h }
	end)
	self.grids.debuffs = self:BuildGrid("debuffs", L.AurasDebuffs, Cfg("debuffs"), theme, TIME_H, function(w, h)
		return { 1, 0, 1, 0, -240 - w, 12 + 160, -240, 12 + 160 + h }
	end)
	local p = Cfg("procs")
	self.grids.procs = self:BuildGrid("procs", L.AurasProcs, { size = p.size, perRow = MAX_PROCS, max = MAX_PROCS, grow = "right" }, theme, 16,
		function(w, h) return { 0.5, 0.5, 0.5, 0.5, -w / 2, -260, w / 2, -260 + h } end)
	self:ParseProcs()
end

function AU:ParseProcs()
	self.procNames = {}
	for strName in (Cfg("procs").names or ""):gmatch("[^,]+") do
		strName = strName:match("^%s*(.-)%s*$"):lower()
		if strName ~= "" then self.procNames[strName] = true end
	end
end

local function Fill(grid, list, edgeFor)
	local n = 0
	for _, b in ipairs(list) do
		if n == #grid.slots then break end
		n = n + 1
		local s = grid.slots[n]
		grid.spells[n] = b.splEffect
		s.icon:SetSprite(b.splEffect:GetIcon())
		s.count:SetText((b.nCount or 1) > 1 and tostring(b.nCount) or "")
		s.time:SetText(AuraTime(b.fTimeRemaining))
		if edgeFor then s.wnd:SetBGColor(edgeFor(b)) end
		if not s.shown then s.shown = true s.wnd:Show(true) end
	end
	for i = n + 1, #grid.slots do
		grid.spells[i] = nil
		local s = grid.slots[i]
		if s.shown then s.shown = false s.wnd:Show(false) end
	end
end

local function DebuffEdge(b)
	return b.splEffect:GetClass() == Spell.CodeEnumSpellClass.DebuffDispellable and COLORS.dispel or COLORS.debuff
end

-- Made-up auras from your own ability icons, with running timers, for /eui auras.
function AU:TestAuras()
	local t, now = { arBeneficial = {}, arHarmful = {} }, GameLib.GetGameTime()
	local i = 0
	for _, nId in ipairs(ActionSetLib.GetCurrentActionSet() or {}) do
		local spl = nId ~= 0 and GameLib.GetSpell(nId)
		if spl and (spl:GetIcon() or "") ~= "" then
			i = i + 1
			local b = { splEffect = spl, nCount = i % 4 == 0 and 3 or 1, fTimeRemaining = (i * 37 - now) % 90 + 1 }
			table.insert(i % 3 == 0 and t.arHarmful or t.arBeneficial, b)
		end
	end
	return t
end

function AU:Update()
	local player = GameLib.GetPlayerUnit()
	if not player then return end
	local t = self.test and self:TestAuras() or player:GetBuffs() or {}
	local buffs = t.arBeneficial or {}
	Fill(self.grids.buffs, buffs)
	Fill(self.grids.debuffs, t.arHarmful or {}, DebuffEdge)
	local procs = {}
	if next(self.procNames) then
		for _, b in ipairs(buffs) do
			if self.procNames[(b.splEffect:GetName() or ""):lower()] then procs[#procs + 1] = b end
		end
	end
	Fill(self.grids.procs, procs, function() return COLORS.proc end)
end

function AU:OnNextFrame()
	if self.failed then return end
	self.nFrame = (self.nFrame or 0) + 1
	if self.nFrame % 5 ~= 0 then return end
	local ok, err = pcall(self.Update, self)
	if not ok then
		self.failed = true
		E:Print(string.format(L.AuraError, tostring(err)))
	end
end

local function GridOptions(key, label)
	local p = "auras." .. key .. "."
	return {
		{ type = "header", label = label },
		{ type = "range", label = L.AuraSize, path = p .. "size", min = 16, max = 64, step = 2 },
		{ type = "range", label = L.AuraPerRow, path = p .. "perRow", min = 1, max = 32 },
		{ type = "range", label = L.AuraMax, path = p .. "max", min = 1, max = 40 },
		{ type = "select", label = L.AuraGrow, path = p .. "grow", values = { { "right", L.AuraGrowRight }, { "left", L.AuraGrowLeft } } },
	}
end

local function Options()
	local opts = {}
	for _, o in ipairs(GridOptions("buffs", L.AurasBuffs)) do opts[#opts + 1] = o end
	for _, o in ipairs(GridOptions("debuffs", L.AurasDebuffs)) do opts[#opts + 1] = o end
	opts[#opts + 1] = { type = "header", label = L.AurasProcs }
	opts[#opts + 1] = { type = "range", label = L.AuraSize, path = "auras.procs.size", min = 32, max = 96, step = 4 }
	opts[#opts + 1] = { type = "input", label = L.AuraProcList, height = 60, multiLine = true,
		get = function() return Cfg("procs").names end,
		onChange = function(strText) Cfg("procs").names = strText AU:ParseProcs() end }
	return opts
end

function AU:OnLoad()
	E, G = EldanUI_Shared, EldanUI_Shared.Gui
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.grids = {}
	E:RegisterDefaults("auras", {
		buffs = { size = 30, perRow = 12, max = 24, grow = "left" },
		debuffs = { size = 36, perRow = 8, max = 16, grow = "left" },
		procs = { size = 56, names = "" },
	})
	E:RegisterOptions("auras", L.Auras, 60, Options())
	self:Build()
	local function Rebuild() self:Build() end
	E:On("ProfileChanged", Rebuild)
	E:On("ThemeChanged", Rebuild)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^auras%.") and not strPath:find("names$") then self:Build() end
	end)
	E.slash.auras = function()
		self.test = not self.test
		E:Print(self.test and L.AuraTestOn or L.AuraTestOff)
	end
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
end

Apollo.RegisterAddon(AU, false, "", { "EldanUI" })
