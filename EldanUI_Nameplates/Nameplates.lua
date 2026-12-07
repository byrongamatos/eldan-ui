-- Eldan UI nameplates. Each unit that the client says should have a plate (and your target) gets one over its
-- head: your own debuffs with timers, the name, health, and a cast bar with interrupt armor pips. Enemies and
-- friends have separate styles; friends show only their name by default. Threat: an enemy in combat turns the
-- warning colour when it attacks you (when you are not a tank) or someone else (when you are a tank).
-- Replaces Nameplates.

local NP = {}
EldanUI_Nameplates = NP
local E, G, L, B

local STRINGS = {
	Nameplates = "Nameplates", NameplatesEnemy = "Enemies", NameplatesFriendly = "Friends",
	NameplateWidth = "Width", NameplateHeight = "Health bar height", NameplateHealth = "Show health",
	NameplateDebuffs = "Show your debuffs", NameplateThreat = "Threat colours",
	NameplateRange = "Show plates within (metres)",
	NameplateError = "Eldan UI nameplates stopped after an error: %s",
}

local NAME_H, CAST_H, AURA, MAX_AURAS, PIPS = 14, 12, 18, 5, 5
local COLORS = { threat = "ffff8c1a", target = "ffffffff", edge = "ff000000" }
-- Units the stock nameplates also leave bare.
local SKIP = { Collectible = true, PinataLoot = true, Simple = true }

local function Cfg(key) return E.db.profile.nameplates[key] end

local function IsEnemy(unit, player)
	local d = unit:GetDispositionTo(player)
	return d == Unit.CodeEnumDisposition.Hostile or d == Unit.CodeEnumDisposition.Neutral
end

-- A bar with a 1-pixel black edge: Bar's right anchor point is moved to show the value. Only the skin's bar texture:
-- there are many plates, so no glow, frame or animation.
local function Bar(name, top, h, color, children)
	local inner = { G.Flat("Bar", { 0, 0, 0, 1, 1, 1, 0, -1 }, color, nil, { Sprite = E:Skin().bar }) }
	for _, c in ipairs(children or {}) do inner[#inner + 1] = c end
	return G.Flat(name, { 0, 0, 1, 0, 0, top, 0, top + h }, COLORS.edge, {
		G.Flat("Track", G.Fill(1), B.empty), unpack(inner),
	})
end

function NP:Create(unit, bEnemy)
	local s = Cfg(bEnemy and "enemy" or "friendly")
	local w, h = s.width, s.showHealth and s.height or 0
	local yName = AURA + 2
	local yHealth = yName + NAME_H
	local yCast = yHealth + h + 2
	local total = yCast + CAST_H
	local auras = {}
	for i = 1, MAX_AURAS do
		auras[i] = G.Flat("Aura" .. i, { 0, 0, 0, 1, (i - 1) * (AURA + 2), 0, (i - 1) * (AURA + 2) + AURA, 0 }, COLORS.edge, {
			{ name = "Icon", anchor = G.Fill(1), attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" } },
			G.Text("Time", G.Fill(0), "", { center = true, font = E.Media.fontBold }),
		})
	end
	local pips = {}
	for i = 1, PIPS do
		pips[i] = G.Flat("Pip" .. i, { 0, 0, 0, 0, 2 + (i - 1) * 7, -4, 7 + (i - 1) * 7, 0 }, B.armor, nil, { NoClip = true })
	end
	local cast = Bar("Cast", yCast, CAST_H, B.cast, { G.Text("Spell", G.Fill(0), "", { center = true }), unpack(pips) })
	cast.attrs.NoClip = true
	local spec = {
		class = "WorldFixedWindow", name = "EldanPlate",
		-- Like the stock form: SELF anchors put the plate's box around the unit's overhead point.
		anchor = { 0, 0.5, 0, 0.5, -w / 2, -total, w / 2, 0 },
		attrs = { LAnchorPoint = "SELF", RAnchorPoint = "SELF", IgnoreMouse = true, NoClip = true, Visible = false },
		children = {
			{ name = "Auras", anchor = { 0, 0, 1, 0, 0, 0, 0, AURA }, attrs = { IgnoreMouse = true }, children = auras },
			G.Text("Name", { 0, 0, 1, 0, -40, yName, 40, yHealth }, "", { center = true, font = E.Media.fontBold }),
			Bar("Health", yHealth, h, B.hostile),
			cast,
		},
	}
	local wnd = G.Create(spec, "InWorldHudStratum")
	wnd:SetUnit(unit, 1)
	local p = { unit = unit, wnd = wnd, enemy = bEnemy, fracs = {}, auras = {}, pips = {} }
	p.name = G.Find(wnd, "Name")
	p.health = G.Find(wnd, "Health")
	p.healthBar = p.health:FindChild("Bar")
	p.health:Show(h > 0)
	p.cast = G.Find(wnd, "Cast")
	p.castBar = p.cast:FindChild("Bar")
	p.spell = G.Find(p.cast, "Spell")
	p.cast:Show(false)
	for i = 1, MAX_AURAS do
		local a = G.Find(wnd, "Aura" .. i)
		p.auras[i] = { wnd = a, icon = a:FindChild("Icon"), time = a:FindChild("Time") }
		a:Show(false)
	end
	for i = 1, PIPS do p.pips[i] = G.Find(p.cast, "Pip" .. i) end
	return p
end

local function SetFrac(p, wndBar, cur, max)
	local frac = (max and max > 0) and math.max(0, math.min(1, (cur or 0) / max)) or 0
	if p.fracs[wndBar] ~= frac then
		p.fracs[wndBar] = frac
		wndBar:SetAnchorPoints(0, 0, frac, 1)
	end
end

local function AuraTime(n)
	if not n or n <= 0 then return "" end
	if n >= 60 then return math.floor(n / 60 + 0.5) .. "m" end
	return tostring(math.ceil(n))
end

function NP:Color(p, player)
	local unit = p.unit
	if unit:IsDead() then return B.dead end
	if not p.enemy then
		return unit:GetType() == "Player" and E:ClassColor(unit:GetClassId()) or B.friendly
	end
	if Cfg("threat") and unit:IsInCombat() then
		local t = unit:GetTarget()
		local bOnMe = t ~= nil and t:GetId() == player:GetId()
		local bTank = E.db.profile.general.role == "tank"
		if t and bOnMe ~= bTank then return COLORS.threat end
	end
	return unit:GetDispositionTo(player) == Unit.CodeEnumDisposition.Hostile and B.hostile or B.neutral
end

function NP:UpdateAuras(p, player)
	local list = Cfg("debuffs") and (p.unit:GetBuffs() or {}).arHarmful or {}
	local n, idMe = 0, player:GetId()
	for _, b in ipairs(list) do
		if n == MAX_AURAS then break end
		if b.unitCaster and b.unitCaster:GetId() == idMe then
			n = n + 1
			local a = p.auras[n]
			a.icon:SetSprite(b.splEffect:GetIcon())
			a.time:SetText(AuraTime(b.fTimeRemaining))
			a.wnd:Show(true)
		end
	end
	for i = n + 1, MAX_AURAS do p.auras[i].wnd:Show(false) end
end

function NP:UpdateCast(p)
	local unit = p.unit
	if not (unit:ShouldShowCastBar() and unit:IsCasting()) then
		if p.casting then p.casting = false p.cast:Show(false) end
		return
	end
	local nArmor = unit:GetInterruptArmorValue() or 0
	SetFrac(p, p.castBar, unit:GetCastElapsed() or 0, unit:GetCastDuration() or 0)
	p.castBar:SetBGColor(nArmor ~= 0 and B.castLocked or B.cast)
	p.spell:SetText(unit:GetCastName() or "")
	for i = 1, PIPS do p.pips[i]:Show(nArmor > 0 and i <= nArmor) end
	if not p.casting then p.casting = true p.cast:Show(true) end
end

function NP:UpdatePlate(p, player, idTarget, vMe, bSlow)
	local unit, wnd = p.unit, p.wnd
	local bTarget = unit:GetId() == idTarget
	local bShow = bTarget or (unit:ShouldShowNamePlate() and not wnd:IsOccluded())
	if bShow and not bTarget then
		local v = unit:GetPosition()
		local r = Cfg("range")
		bShow = v ~= nil and (v.x - vMe.x) ^ 2 + (v.y - vMe.y) ^ 2 + (v.z - vMe.z) ^ 2 <= r * r
	end
	bShow = bShow and wnd:IsOnScreen()
	if p.shown ~= bShow then p.shown = bShow wnd:Show(bShow, true) end
	if not bShow then return end
	SetFrac(p, p.healthBar, unit:GetHealth() or 0, unit:GetMaxHealth() or 0)
	self:UpdateCast(p)
	if bSlow or p.target ~= bTarget then
		p.target = bTarget
		local color = self:Color(p, player)
		p.healthBar:SetBGColor(color)
		p.health:SetBGColor(bTarget and COLORS.target or COLORS.edge)
		p.name:SetText(unit:GetName() or "")
		-- With no health bar the name carries the colour.
		p.name:SetTextColor(p.health:IsShown() and "ffffffff" or color)
		self:UpdateAuras(p, player)
	end
end

function NP:Add(unit)
	if not unit or not unit:IsValid() or unit:IsThePlayer() or SKIP[unit:GetType()] then return end
	local player = GameLib.GetPlayerUnit()
	if not player then return end
	local id = unit:GetId()
	self:Remove(id)
	self.plates[id] = self:Create(unit, IsEnemy(unit, player))
end

function NP:Remove(id)
	local p = self.plates[id]
	if p then
		if p.wnd:IsValid() then p.wnd:Destroy() end
		self.plates[id] = nil
	end
end

function NP:OnUnitCreated(unit)
	if not unit then return end
	self.units[unit:GetId()] = unit
	self:Add(unit)
end

function NP:OnUnitDestroyed(unit)
	if not unit then return end
	local id = unit:GetId()
	self.units[id] = nil
	self:Remove(id)
end

function NP:Rebuild()
	for id in pairs(self.plates) do self:Remove(id) end
	for _, unit in pairs(self.units) do self:Add(unit) end
end

function NP:Update(bSlow)
	local player = GameLib.GetPlayerUnit()
	if not player then return end
	local vMe = player:GetPosition()
	if not vMe then return end
	local target = GameLib.GetTargetUnit()
	local idTarget = target and target:GetId()
	for id, p in pairs(self.plates) do
		if not p.unit:IsValid() then
			self:Remove(id)
		else
			-- A duel or PvP flag can turn a friend into an enemy: rebuild that plate in the other style.
			if bSlow and IsEnemy(p.unit, player) ~= p.enemy then
				self:Add(p.unit)
				p = self.plates[id]
			end
			self:UpdatePlate(p, player, idTarget, vMe, bSlow)
		end
	end
end

function NP:OnNextFrame()
	if self.failed then return end
	self.nFrame = (self.nFrame or 0) + 1
	if self.nFrame % 2 ~= 0 then return end
	local ok, err = pcall(self.Update, self, self.nFrame % 12 == 0)
	if not ok then
		self.failed = true
		E:Print(string.format(L.NameplateError, tostring(err)))
	end
end

local function Options()
	return {
		{ type = "header", label = L.Nameplates },
		{ type = "range", label = L.NameplateRange, path = "nameplates.range", min = 20, max = 100, step = 5 },
		{ type = "toggle", label = L.NameplateDebuffs, path = "nameplates.debuffs" },
		{ type = "toggle", label = L.NameplateThreat, path = "nameplates.threat" },
		{ type = "header", label = L.NameplatesEnemy },
		{ type = "range", label = L.NameplateWidth, path = "nameplates.enemy.width", min = 60, max = 240, step = 4 },
		{ type = "range", label = L.NameplateHeight, path = "nameplates.enemy.height", min = 4, max = 24, step = 1 },
		{ type = "header", label = L.NameplatesFriendly },
		{ type = "toggle", label = L.NameplateHealth, path = "nameplates.friendly.showHealth" },
		{ type = "range", label = L.NameplateWidth, path = "nameplates.friendly.width", min = 60, max = 240, step = 4 },
		{ type = "range", label = L.NameplateHeight, path = "nameplates.friendly.height", min = 2, max = 24, step = 1 },
	}
end

function NP:OnLoad()
	E, G, B = EldanUI_Shared, EldanUI_Shared.Gui, EldanUI_Shared.Media.bars
	L = E.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self.plates, self.units = {}, {}
	E:RegisterDefaults("nameplates", {
		range = 50, debuffs = true, threat = true,
		enemy = { width = 130, height = 10, showHealth = true },
		friendly = { width = 100, height = 4, showHealth = false },
	})
	E:RegisterOptions("nameplates", L.Nameplates, 50, Options())
	E:On("ProfileChanged", function() self:Rebuild() end)
	E:On("OptionChanged", function(strPath)
		if type(strPath) == "string" and strPath:find("^nameplates%.") then self:Rebuild() end
	end)
	Apollo.RegisterEventHandler("UnitCreated", "OnUnitCreated", self)
	Apollo.RegisterEventHandler("UnitDestroyed", "OnUnitDestroyed", self)
	Apollo.RegisterEventHandler("NextFrame", "OnNextFrame", self)
end

Apollo.RegisterAddon(NP, false, "", { "EldanUI" })
