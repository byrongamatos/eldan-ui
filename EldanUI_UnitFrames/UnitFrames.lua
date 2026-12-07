-- Eldan UI unit frames: player, target, target of target, focus, focus target, two pets, the mount or
-- vehicle, five boss frames (hostile elites in combat) and five enemy player frames (arena frames, with the
-- cooldowns we have seen each enemy use). Each frame has health, shield and absorb bars (and focus where the unit has it); player, target
-- and focus get a cast bar with interrupt armor pips; the player gets the class resource; player and target
-- get buff and debuff rows. Every part is a mover (/eui move). Replaces TargetFrame, CastBar, ClassResources.

local UF = {}
local E, G, L, T, B

local STRINGS = {
	UnitFrames = "Unit frames", UnitFramesGeneral = "All unit frames",
	UnitPlayer = "Player", UnitTarget = "Target", UnitTargetTarget = "Target of target", UnitFocus = "Focus",
	UnitFocusTarget = "Focus target", UnitPet1 = "Pet 1", UnitPet2 = "Pet 2", UnitMount = "Mount or vehicle",
	CastBarOf = "%s cast bar", ClassResource = "Class resource",
	ShowFrame = "Show", Width = "Width", UfHealthBarHeight = "Health bar height", HealthText = "Health text",
	ShowCastBars = "Cast bars", ShowAuras = "Buffs and debuffs on player and target", Portrait = "3D portrait",
	CCStun = "Stun", CCKnockdown = "Knockdown", CCFear = "Fear", CCSleep = "Sleep", CCPolymorph = "Polymorph",
	CCHold = "Hold", CCDisorient = "Disorient", CCBlind = "Blind", CCSilence = "Silence", CCDisarm = "Disarm",
	CCRoot = "Root", CCTether = "Tether", CCSubdue = "Subdue", CCDaze = "Daze", CCSnare = "Snare",
	CCVulnerability = "Vulnerable",
	TagNone = "None", TagCurrent = "Current", TagPercent = "Percent", TagDeficit = "Missing",
	TagCurMax = "Current / max", TagCurPct = "Current | percent",
	UFError = "Eldan UI unit frames stopped after an error: %s",
	UnitBoss = "Boss frames", UnitArena = "Enemy player frames",
	BossTestOn = "Showing test boss and enemy frames (you, five times). Type /eui boss again to hide them.",
	BossTestOff = "Test boss and enemy frames hidden.",
}

local function Player() return GameLib.GetPlayerUnit() end
local function Target() return GameLib.GetTargetUnit() end
local function Focus() local p = Player() return p and p:GetAlternateTarget() end
local function Pet(i) return function() local t = GameLib.GetPlayerPets() return t and t[i] end end
local function Mount()
	local v = GameLib.GetPlayerVehicleUnit()
	if v then return v end
	local p = Player()
	if p and p:IsMounted() and p:ShouldDisplayMountHealth() then return p:GetUnitMount() end
end

UF.units = {
	{ key = "player", label = "UnitPlayer", get = Player, width = 240, height = 28, power = true, cast = true, auras = true },
	{ key = "target", label = "UnitTarget", get = Target, width = 240, height = 28, power = true, cast = true, auras = true },
	{ key = "targettarget", label = "UnitTargetTarget", get = function() local t = Target() return t and t:GetTarget() end, width = 140, height = 18 },
	{ key = "focus", label = "UnitFocus", get = Focus, width = 180, height = 22, power = true, cast = true },
	{ key = "focustarget", label = "UnitFocusTarget", get = function() local f = Focus() return f and f:GetTarget() end, width = 140, height = 18 },
	{ key = "pet1", label = "UnitPet1", get = Pet(1), width = 116, height = 16 },
	{ key = "pet2", label = "UnitPet2", get = Pet(2), width = 116, height = 16 },
	{ key = "mount", label = "UnitMount", get = Mount, width = 140, height = 16 },
}
-- Boss and enemy frames: five each, stacked in one window per kind and moved as one; settings per kind.
UF.bosses, UF.enemies = {}, {}
for i = 1, 5 do
	table.insert(UF.units, { key = "boss" .. i, cfg = "boss", stack = "boss", index = i, label = "UnitBoss",
		get = function() return UF.bosses[i] end, width = 200, height = 22, cast = true })
end
for i = 1, 5 do
	table.insert(UF.units, { key = "arena" .. i, cfg = "arena", stack = "arena", index = i, label = "UnitArena",
		get = function() return UF.enemies[i] end, width = 200, height = 22, power = true, cast = true, cds = true })
end

-- Class resource index per class (Unit:GetResource): Stalker suit power is 3, Spellslinger spell power 4.
local RESOURCE = { Warrior = 1, Engineer = 1, Esper = 1, Medic = 1, Stalker = 3, Spellslinger = 4 }
local CAST_H, RES_H, ROW, AURA_H, PIPS = 18, 10, 4, 28, 8
-- Crowd control shown on the health bar, most limiting first (Unit.CodeEnumCCState names).
local CC_STATES = { "Stun", "Knockdown", "Fear", "Sleep", "Polymorph", "Hold", "Disorient", "Blind", "Silence",
	"Disarm", "Root", "Tether", "Subdue", "Daze", "Snare", "Vulnerability" }

local function Cfg(key) return E.db.profile.unitframes[key] end
local function C(def) return Cfg(def.cfg or def.key) end
local NCD = 5 -- enemy cooldown icons per enemy frame

-- Full frame height: health bar, a shield and an absorb row, a focus row, and the 1-pixel border.
local function FrameHeight(def)
	return C(def).height + ROW * (def.power and 3 or 2) + 2
end
-- One boss or enemy frame and its cast bar, with the gap to the next.
local function StackStep(def) return FrameHeight(def) + 4 + CAST_H + 10 end

-- Default places, bottom centre of the screen. Healers keep the middle free for group frames.
local function Defaults()
	local healer = E.db.profile.general.role == "healer"
	local gap, y = healer and 340 or 110, healer and -330 or -290
	local function W(k) return Cfg(k).width end
	local function H(k) return FrameHeight(UF.byKey[k]) end
	local function At(x, bottom, w, h) return { 0.5, 1, 0.5, 1, x, bottom - h, x + w, bottom } end
	local px, tx = -gap - W("player"), gap
	local below = y + 4 + CAST_H + 4
	return {
		player = At(px, y, W("player"), H("player")),
		target = At(tx, y, W("target"), H("target")),
		targettarget = At(tx + W("target") + 8, y, W("targettarget"), H("targettarget")),
		focus = At(px, y - H("player") - RES_H - 2 * AURA_H - 60, W("focus"), H("focus")),
		focustarget = At(px + W("focus") + 8, y - H("player") - RES_H - 2 * AURA_H - 60, W("focustarget"), H("focustarget")),
		pet1 = At(px, below + H("pet1"), W("pet1"), H("pet1")),
		pet2 = At(px + W("pet1") + 8, below + H("pet2"), W("pet2"), H("pet2")),
		mount = At(px - W("mount") - 8, y, W("mount"), H("mount")),
		playercast = At(px, y + 4 + CAST_H, W("player"), CAST_H),
		targetcast = At(tx, y + 4 + CAST_H, W("target"), CAST_H),
		focuscast = At(px, y - H("player") - RES_H - 2 * AURA_H - 60 + 4 + CAST_H, W("focus"), CAST_H),
		resource = At(px, y - H("player") - 4, W("player"), RES_H),
		-- Right side, left of the objective tracker (whose box is x -340 to -20); enemy frames leave room on their
		-- left for the cooldown icons.
		boss = { 1, 0.42, 1, 0.42, -360 - W("boss"), 0, -360, 5 * StackStep(UF.byKey.boss1) },
		arena = { 1, 0.42, 1, 0.42, -400 - W("boss") - W("arena"), 0, -400 - W("boss"), 5 * StackStep(UF.byKey.arena1) },
	}
end

local function DefaultOf(key) return function() return Defaults()[key] end end

-- A bar: a dark track with a coloured fill whose right edge is moved to show the value (in the skin's texture).
local function BarBox(name, y, h, color)
	return G.Track(name, { 0, 0, 1, 0, 0, y, 0, y + h }, color, E:Theme())
end

local function SetFrac(f, wndBar, cur, max)
	local frac = (max and max > 0) and math.max(0, math.min(1, (cur or 0) / max)) or 0
	if f.fracs[wndBar] ~= frac then
		f.fracs[wndBar] = frac
		G.SetFill(wndBar, frac)
	end
end

local function UnitColor(unit)
	if unit:IsDead() then return B.dead end
	if unit:GetType() == "Player" then return E:ClassColor(unit:GetClassId()) end
	local p = Player()
	local d = p and unit:GetDispositionTo(p)
	if d == Unit.CodeEnumDisposition.Hostile then return B.hostile end
	if d == Unit.CodeEnumDisposition.Friendly then return B.friendly end
	return B.neutral
end

-- A row of aura icons drawn from Unit:GetBuffs() (the client's BuffContainerWindow drew nothing for
-- us in testing). Slots fill from the left, or from the right for the target. Hovering an icon shows the
-- buff's name and text (the game's own buff tooltip needs a BuffWindow and fails on a plain window).
local function Auras(f, name, anchor, bRight, nSlots, theme)
	local slots = {}
	for i = 1, nSlots do
		local x = (i - 1) * (AURA_H + 2)
		local a = bRight and { 1, 0, 1, 1, -x - AURA_H, 0, -x, 0 } or { 0, 0, 0, 1, x, 0, x + AURA_H, 0 }
		local slot = G.Flat(name .. i, a, theme.edge, {
			{ name = "Icon", anchor = G.Fill(1), attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" } },
			G.Text("Count", { 0, 0, 1, 0, 0, 0, -2, 12 }, "", { right = true, font = E.Media.fontBold }),
			G.Text("Time", { 0, 1, 1, 1, 0, -12, 0, 0 }, "", { center = true, font = E.Media.fontBold }),
		}, { IgnoreMouse = false, NoClip = true })
		slot.on = { GenerateTooltip = function(wnd, wndControl)
			local spl = f.auraSpells[name .. i]
			if wnd ~= wndControl or not spl then return end
			local strFlavor = spl:GetFlavor() or ""
			wnd:SetTooltip((spl:GetName() or "") .. (strFlavor ~= "" and "\n" .. strFlavor or ""))
		end }
		slots[i] = slot
	end
	return { name = name, anchor = anchor, attrs = { NoClip = true, IgnoreMouse = true }, children = slots }
end

-- wndStack: the boss or enemy window the frame goes in (at its place in the stack), instead of a mover of its own.
function UF:BuildFrame(def, theme, wndStack)
	local c = C(def)
	local hp = c.height
	local children = {
		BarBox("Health", 0, hp, "ffffffff"),
		BarBox("Shield", hp + 1, ROW - 1, B.shield),
		BarBox("Absorb", hp + ROW + 1, ROW - 1, B.absorb),
		G.Text("Name", { 0, 0, 1, 0, 4, 0, -4, hp }, "", { color = theme.text }),
		G.Text("Value", { 0, 0, 1, 0, 4, 0, -4, hp }, "", { color = theme.text, right = true }),
		G.Text("CC", { 0, 0, 1, 0, 4, 0, -4, hp }, "", { color = B.neutral, center = true, font = E.Media.fontBold }),
	}
	if def.cast and c.portrait then
		-- A square to the left of the frame, as tall as the frame.
		local h = FrameHeight(def)
		-- NoClip goes on the window that sticks out of its parent.
		local box = G.Window("PortraitBox", { 0, 0, 0, 0, -h - 3, -1, -3, h - 1 }, theme, {
			{ class = "CostumeWindow", name = "Portrait", anchor = G.Fill(0), attrs = { Camera = "Portrait", Animated = true, IgnoreMouse = true, NoClip = true } },
		}, { NoClip = true }, { small = true })
		box.children[#box.children].attrs.NoClip = true
		children[#children + 1] = box
	end
	if def.power then children[#children + 1] = BarBox("Power", hp + 2 * ROW + 1, ROW - 1, B.focus) end
	if def.cds then
		-- The enemy's cooldowns, left of the frame (enemy frames sit on the right of the screen).
		local s = FrameHeight(def)
		for i = 1, NCD do
			local x = -i * (s + 2) - 2
			children[#children + 1] = G.Flat("Cd" .. i, { 0, 0, 0, 0, x, 0, x + s, s }, theme.edge, {
				{ name = "Icon", anchor = G.Fill(1), attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" } },
				G.Text("Time", G.Fill(0), "", { center = true, font = E.Media.fontBold }),
			}, { NoClip = true })
		end
	end
	local f = { def = def, fracs = {}, auraSpells = {}, auraRows = {} }
	if def.key == "target" then
		-- The adventure guide's button: opens the target's entry (EldanUI_Guide listens; without it, nothing happens).
		children[5].anchor[7] = -4 - hp
		local guide = G.Button("Guide", { 1, 0, 1, 0, -hp, 0, 0, hp }, "?", theme, function() if f.unit then E:Fire("GuideUnit", f.unit) end end)
		guide.attrs.Tooltip = L.GuideTarget or "Adventure guide"
		children[#children + 1] = guide
	end
	local nSlots = math.floor((c.width + 2) / (AURA_H + 2))
	if def.auras and E.db.profile.unitframes.auras then
		local bRight = def.key == "target"
		children[#children + 1] = Auras(f, "Debuffs", { 0, 0, 1, 0, 0, -AURA_H - 2, 0, -2 }, bRight, nSlots, theme)
		children[#children + 1] = Auras(f, "Buffs", { 0, 0, 1, 0, 0, -2 * AURA_H - 4, 0, -AURA_H - 4 }, bRight, nSlots, theme)
		if def.key == "player" then
			-- The class resource sits right above the player frame; the auras go above it.
			children[#children].anchor = { 0, 0, 1, 0, 0, -2 * AURA_H - RES_H - 8, 0, -AURA_H - RES_H - 8 }
			children[#children - 1].anchor = { 0, 0, 1, 0, 0, -AURA_H - RES_H - 6, 0, -RES_H - 6 }
		end
	end
	local spec = G.Window("EldanUF_" .. def.key, { 0, 0, 0, 0, 0, 0, c.width, FrameHeight(def) }, theme, children, { NoClip = true }, { small = true })
	spec.on = { MouseButtonUp = function(wnd, wndControl, eButton)
		if wnd ~= wndControl or not f.unit or E:IsMoveMode() then return end
		if eButton == GameLib.CodeEnumInputMouse.Left then
			GameLib.SetTargetUnit(f.unit)
		elseif eButton == GameLib.CodeEnumInputMouse.Right then
			Event_FireGenericEvent("GenericEvent_NewContextMenuPlayerDetailed", wnd, f.unit:GetName(), f.unit)
		end
	end }
	if wndStack then
		local y = (def.index - 1) * StackStep(def)
		spec.anchor = { 0, 0, 0, 0, 0, y, c.width, y + FrameHeight(def) }
	end
	f.wnd = G.Create(spec, wndStack)
	for _, part in ipairs({ "Health", "Shield", "Absorb", "Power" }) do
		local box = G.Find(f.wnd, part)
		if box then f[part] = box:FindChild("Bar") end
	end
	f.name, f.value = G.Find(f.wnd, "Name"), G.Find(f.wnd, "Value")
	for _, row in ipairs({ { "Buffs", "arBeneficial" }, { "Debuffs", "arHarmful" } }) do
		if G.Find(f.wnd, row[1]) then
			local r = { name = row[1], list = row[2], slots = {} }
			for i = 1, nSlots do
				local w = G.Find(f.wnd, row[1] .. i)
				r.slots[i] = { wnd = w, icon = w:FindChild("Icon"), count = w:FindChild("Count"), time = w:FindChild("Time") }
				w:Show(false)
			end
			f.auraRows[#f.auraRows + 1] = r
		end
	end
	f.cc, f.portrait = G.Find(f.wnd, "CC"), G.Find(f.wnd, "Portrait")
	if def.cds then
		f.cds = {}
		for i = 1, NCD do
			local w = G.Find(f.wnd, "Cd" .. i)
			f.cds[i] = { wnd = w, icon = w:FindChild("Icon"), time = G.Find(w, "Time") }
			w:Show(false)
		end
	end
	f.wnd:Show(false)
	if not wndStack then E:RegisterMover(def.key, f.wnd, L[def.label], DefaultOf(def.key)) end
	return f
end

function UF:BuildCast(def, theme, wndStack)
	local w = C(def).width
	local children = {
		BarBox("Cast", 0, CAST_H - 2, B.cast),
		G.Text("Spell", { 0, 0, 1, 1, 4, 0, -40, 0 }, "", { color = theme.text }),
		G.Text("Time", { 0, 0, 1, 1, 4, 0, -4, 0 }, "", { color = theme.text, right = true }),
	}
	-- Interrupt armor: one pip per point, at the top left of the bar.
	for i = 1, PIPS do
		children[#children + 1] = G.Flat("Pip" .. i, { 0, 0, 0, 0, 2 + (i - 1) * 7, -5, 7 + (i - 1) * 7, 0 }, B.armor, nil, { NoClip = true })
	end
	local c = { def = def, fracs = {}, pips = {} }
	local y = wndStack and (def.index - 1) * StackStep(def) + FrameHeight(def) + 4 or 0
	c.wnd = G.Create(G.Window("EldanUF_" .. def.key .. "Cast", { 0, 0, 0, 0, 0, y, w, y + CAST_H }, theme, children, { NoClip = true }, { small = true }), wndStack)
	c.bar = G.Find(c.wnd, "Cast"):FindChild("Bar")
	c.spell, c.time = G.Find(c.wnd, "Spell"), G.Find(c.wnd, "Time")
	for i = 1, PIPS do c.pips[i] = G.Find(c.wnd, "Pip" .. i) end
	c.wnd:Show(false)
	if not wndStack then
		E:RegisterMover(def.key .. "cast", c.wnd, string.format(L.CastBarOf, L[def.label]), DefaultOf(def.key .. "cast"))
	end
	return c
end

-- The class resource: pips when the maximum is small (psi points, actuators), a bar otherwise.
function UF:BuildResource(theme, nMax)
	if self.resource then self.resource.wnd:Destroy() end
	local children, r = {}, { fracs = {}, max = nMax, pips = {} }
	if nMax > 0 and nMax <= 6 then
		for i = 1, nMax do
			children[#children + 1] = G.Flat("Pip" .. i, { (i - 1) / nMax, 0, i / nMax, 1, i > 1 and 1 or 0, 0, 0, 0 }, B.empty)
		end
	else
		children[1] = BarBox("Res", 0, RES_H - 2, theme.accent)
	end
	r.wnd = G.Create(G.Window("EldanUF_Resource", { 0, 0, 0, 0, 0, 0, Cfg("player").width, RES_H }, theme, children, nil, { small = true }), nil)
	for i = 1, nMax do r.pips[i] = G.Find(r.wnd, "Pip" .. i) end
	local box = G.Find(r.wnd, "Res")
	r.bar = box and box:FindChild("Bar")
	r.wnd:Show(false)
	E:RegisterMover("resource", r.wnd, L.ClassResource, DefaultOf("resource"))
	self.resource = r
end

function UF:Destroy()
	for _, list in ipairs({ self.frames or {}, self.casts or {} }) do
		for _, f in pairs(list) do if f.wnd:IsValid() then f.wnd:Destroy() end end
	end
	if self.resource then self.resource.wnd:Destroy() self.resource = nil end
	for _, wnd in pairs(self.stacks or {}) do if wnd:IsValid() then wnd:Destroy() end end
	self.frames, self.casts, self.stacks = {}, {}, {}
end

-- The window a kind of stacked frames (boss, arena) goes in, made with the first of them.
function UF:Stack(def)
	if not def.stack then return nil end
	if not self.stacks[def.stack] then
		local d = Defaults()[def.stack]
		local wnd = G.Create({ name = "EldanUF_" .. def.stack, anchor = G.Box(0, 0, d[7] - d[5], d[8] - d[6]),
			attrs = { IgnoreMouse = true, NoClip = true } }, nil)
		E:RegisterMover(def.stack, wnd, L[def.label], DefaultOf(def.stack))
		self.stacks[def.stack] = wnd
	end
	return self.stacks[def.stack]
end

function UF:Build()
	self:Destroy()
	local theme = E:Theme()
	self.theme = theme
	for _, def in ipairs(self.units) do
		if C(def).enabled then
			local wndStack = self:Stack(def)
			self.frames[def.key] = self:BuildFrame(def, theme, wndStack)
			if def.cast and E.db.profile.unitframes.castBars then self.casts[def.key] = self:BuildCast(def, theme, wndStack) end
		end
	end
	self.failed = nil
end

local function ClassName(unit)
	for name, id in pairs(GameLib.CodeEnumClass) do
		if id == unit:GetClassId() then return name end
	end
end

function UF:UpdateFrame(f)
	local unit = f.def.get()
	if not unit then
		if f.unit then f.unit = nil f.id = nil f.wnd:Show(false) end
		return
	end
	local id = unit:GetId()
	local color = UnitColor(unit)
	if id ~= f.id or color ~= f.color then
		f.unit, f.id, f.color = unit, id, color
		local lvl = unit:GetLevel()
		f.name:SetText(((lvl and lvl > 0 and f.def.key ~= "player") and (lvl .. "  ") or "") .. (unit:GetName() or ""))
		f.name:SetTextColor(color)
		local health = self.theme.health == "class" and color or self.theme.health
		f.Health:SetBGColor(health)
		if f.portrait then f.portrait:SetCostume(unit) end
		f.newUnit = true
		f.wnd:Show(true)
	end
	f.unit = unit
	local cur, max = unit:GetHealth() or 0, unit:GetMaxHealth() or 0
	SetFrac(f, f.Health, cur, max)
	local strValue = T.Format(C(f.def).healthText, cur, max)
	if strValue ~= f.strValue then
		f.strValue = strValue
		f.value:SetText(strValue)
		-- The name stops short of the value, so a long name is cut off instead of running into it.
		local l, t, _, b = f.name:GetAnchorOffsets()
		f.name:SetAnchorOffsets(l, t, -Apollo.GetTextWidth(E.Media.font, strValue) - 10, b)
	end
	SetFrac(f, f.Shield, unit:GetShieldCapacity(), unit:GetShieldCapacityMax())
	SetFrac(f, f.Absorb, unit:GetAbsorptionValue(), unit:GetAbsorptionMax())
	if f.Power then SetFrac(f, f.Power, unit:GetFocus(), unit:GetMaxFocus()) end
	if self.slowTick or f.newUnit then
		f.newUnit = nil
		f.cc:SetText(self:CCText(unit))
		self:UpdateAuras(f, unit)
		if f.cds then self:UpdateCooldowns(f, unit) end
	end
end

-- The enemy's cooldowns we know of (EldanUI/Cooldowns.lua), soonest ready first.
function UF:UpdateCooldowns(f, unit)
	local list, now = E:CooldownsOf(unit:GetName()), GameLib.GetGameTime()
	for i, s in ipairs(f.cds) do
		local c = list[i]
		if c then
			s.icon:SetSprite(c.spl:GetIcon())
			local n = c.ends - now
			s.time:SetText(n >= 60 and (math.floor(n / 60 + 0.5) .. "m") or tostring(math.ceil(n)))
		end
		s.wnd:Show(c ~= nil)
	end
end

-- Bosses: hostile elite units in combat. Enemies: hostile players. Both in the order we first saw them.
function UF:OnUnitCreated(unit)
	if unit and not unit:IsThePlayer() and (unit:GetType() == "Player" or unit:GetType() == "NonPlayer") then
		self.nSeen = (self.nSeen or 0) + 1
		self.seen[unit:GetId()] = { unit = unit, n = self.nSeen }
	end
end

function UF:OnUnitDestroyed(unit)
	if unit then self.seen[unit:GetId()] = nil end
end

function UF:ScanUnits()
	local me = Player()
	if not me then return end
	if self.test then
		for i = 1, 5 do self.bosses[i], self.enemies[i] = me, me end
		return
	end
	local bosses, enemies = {}, {}
	for id, s in pairs(self.seen) do
		local u = s.unit
		if not u:IsValid() then
			self.seen[id] = nil
		elseif u:GetDispositionTo(me) == Unit.CodeEnumDisposition.Hostile then
			if u:GetType() == "Player" then
				enemies[#enemies + 1] = s
			elseif u:GetRank() == Unit.CodeEnumRank.Elite and u:IsInCombat() and not u:IsDead() then
				bosses[#bosses + 1] = s
			end
		end
	end
	local function First(a, b) return a.n < b.n end
	table.sort(bosses, First)
	table.sort(enemies, First)
	for i = 1, 5 do
		self.bosses[i] = bosses[i] and bosses[i].unit
		self.enemies[i] = enemies[i] and enemies[i].unit
	end
end

local function AuraTime(n)
	if not n or n <= 0 then return "" end
	if n >= 60 then return math.floor(n / 60 + 0.5) .. "m" end
	return tostring(math.ceil(n))
end

function UF:UpdateAuras(f, unit)
	if #f.auraRows == 0 then return end
	local t = unit:GetBuffs() or {}
	for _, row in ipairs(f.auraRows) do
		local list = t[row.list] or {}
		for i, slot in ipairs(row.slots) do
			local b = list[i]
			f.auraSpells[row.name .. i] = b and b.splEffect
			if b then
				slot.icon:SetSprite(b.splEffect:GetIcon())
				slot.time:SetText(AuraTime(b.fTimeRemaining))
				slot.count:SetText((b.nCount or 1) > 1 and tostring(b.nCount) or "")
			end
			slot.wnd:Show(b ~= nil)
		end
	end
end

-- "Stun 2.1" for the first crowd control state the unit is in, or "".
function UF:CCText(unit)
	for _, name in ipairs(CC_STATES) do
		local eState = Unit.CodeEnumCCState[name]
		local n = eState and unit:GetCCStateTimeRemaining(eState) or 0
		-- ponytail: the docs say milliseconds but the client gave seconds in testing; take either.
		if n > 0 then return string.format("%s %.1f", L["CC" .. name], n > 100 and n / 1000 or n) end
	end
	return ""
end

function UF:UpdateCast(c)
	local unit = c.def.get()
	if not (unit and unit:ShouldShowCastBar() and unit:IsCasting()) then
		if c.shown then c.shown = false c.wnd:Show(false) end
		return
	end
	local nDuration, nElapsed = unit:GetCastDuration() or 0, unit:GetCastElapsed() or 0
	local nArmor = unit:GetInterruptArmorValue() or 0
	SetFrac(c, c.bar, nElapsed, nDuration)
	c.bar:SetBGColor(nArmor ~= 0 and B.castLocked or B.cast)
	c.spell:SetText(unit:GetCastName() or "")
	c.time:SetText(string.format("%.1f", math.max(0, nDuration - nElapsed) / 1000))
	for i = 1, PIPS do c.pips[i]:Show(nArmor > 0 and i <= nArmor) end
	if not c.shown then c.shown = true c.wnd:Show(true) end
end

function UF:UpdateResource()
	local unit = Player()
	local nIndex = unit and RESOURCE[ClassName(unit) or ""]
	if not nIndex then
		if self.resource then self.resource.wnd:Show(false) end
		return
	end
	local nMax = unit:GetMaxResource(nIndex) or 0
	if not self.resource or self.resource.max ~= nMax then self:BuildResource(self.theme, nMax) end
	local r, nCur = self.resource, unit:GetResource(nIndex) or 0
	if r.bar then
		SetFrac(r, r.bar, nCur, nMax)
	else
		for i, pip in ipairs(r.pips) do pip:SetBGColor(i <= nCur and self.theme.accent or B.empty) end
	end
	r.wnd:Show(nMax > 0)
end

function UF:OnNextFrame()
	if self.failed or not self.frames then return end
	-- Crowd control and auras are looked up about six times a second, not every frame.
	self.nFrame = (self.nFrame or 0) + 1
	self.slowTick = self.nFrame % 10 == 0
	local ok, err = pcall(function()
		if self.slowTick then self:ScanUnits() end
		for _, f in pairs(self.frames) do self:UpdateFrame(f) end
		for _, c in pairs(self.casts) do self:UpdateCast(c) end
		if Cfg("player").enabled then self:UpdateResource() end
	end)
	if not ok then
		self.failed = true
		E:Print(string.format(L.UFError, tostring(err)))
	end
end

local function UnitOptions()
	local tags = {}
	local names = { none = L.TagNone, current = L.TagCurrent, percent = L.TagPercent, deficit = L.TagDeficit, curmax = L.TagCurMax, curpct = L.TagCurPct }
	for _, s in ipairs(T.styles) do tags[#tags + 1] = { s, names[s] } end
	local opts = {
		{ type = "header", label = L.UnitFramesGeneral },
		{ type = "toggle", label = L.ShowCastBars, path = "unitframes.castBars" },
		{ type = "toggle", label = L.ShowAuras, path = "unitframes.auras" },
	}
	for _, def in ipairs(UF.units) do
		if (def.index or 1) == 1 then
			local p = "unitframes." .. (def.cfg or def.key) .. "."
			opts[#opts + 1] = { type = "header", label = L[def.label] }
			opts[#opts + 1] = { type = "toggle", label = L.ShowFrame, path = p .. "enabled" }
			opts[#opts + 1] = { type = "range", label = L.Width, path = p .. "width", min = 60, max = 480, step = 4 }
			opts[#opts + 1] = { type = "range", label = L.UfHealthBarHeight, path = p .. "height", min = 8, max = 80, step = 2 }
			opts[#opts + 1] = { type = "select", label = L.HealthText, path = p .. "healthText", values = tags }
			if def.cast then opts[#opts + 1] = { type = "toggle", label = L.Portrait, path = p .. "portrait" } end
		end
	end
	return opts
end

function UF:OnLoad()
	E, G, T, B = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.Tags, EldanUI_Shared.Media.bars
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.byKey = {}
	local defaults = { castBars = true, auras = true }
	for _, def in ipairs(self.units) do
		self.byKey[def.key] = def
		local small = def.height < 20
		defaults[def.cfg or def.key] = { enabled = true, width = def.width, height = def.height, healthText = small and "percent" or "curpct", portrait = false }
	end
	E:RegisterDefaults("unitframes", defaults)
	E:RegisterOptions("unitframes", L.UnitFrames, 10, UnitOptions())
	self:Build()
	E:On("ProfileChanged", function() self:Build() end)
	E:On("ThemeChanged", function() self:Build() end)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^unitframes%.") then self:Build() end
	end)
	self.seen = {}
	E.slash.boss = function()
		self.test = not self.test
		for i = 1, 5 do self.bosses[i], self.enemies[i] = nil, nil end
		E:Print(self.test and L.BossTestOn or L.BossTestOff)
	end
	Apollo.RegisterEventHandler("UnitCreated", "OnUnitCreated", self)
	Apollo.RegisterEventHandler("UnitDestroyed", "OnUnitDestroyed", self)
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
end

Apollo.RegisterAddon(UF, false, "", { "EldanUI" })
