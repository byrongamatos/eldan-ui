-- Eldan UI: the setup wizard. It runs at a character's first login with Eldan UI and with /eui install.
-- Modules add steps with E:RegisterWizardStep{ id, order, title, build = function(theme) return specs end }.
-- build returns the specs for the step's content area (520 x 230); changes apply live, as they are made.

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local G = E.Gui
local L = E.L

E.wizardSteps = {}

function E:RegisterWizardStep(step)
	table.insert(self.wizardSteps, step)
	table.sort(self.wizardSteps, function(a, b) return a.order < b.order end)
end

function E:HideWizard()
	if self.wndWizard then
		self.wndWizard:Destroy()
		self.wndWizard = nil
	end
end

function E:ShowWizard(nStep)
	self:HideWizard()
	nStep = math.max(1, math.min(nStep or 1, #self.wizardSteps))
	self.wizardStep = nStep
	local theme = self:Theme()
	local step = self.wizardSteps[nStep]
	local nLast = #self.wizardSteps
	local footer = {
		G.Text("Counter", { 0, 1, 0, 1, 12, -36, 200, -8 }, string.format(L.StepOf, nStep, nLast), { color = theme.textDim }),
	}
	if nStep > 1 then
		footer[#footer + 1] = G.Button("Back", { 1, 1, 1, 1, -330, -36, -230, -10 }, L.Back, theme, function() self:ShowWizard(nStep - 1) end)
	end
	if nStep < nLast then
		footer[#footer + 1] = G.Button("Skip", { 1, 1, 1, 1, -220, -36, -120, -10 }, L.SkipSetup, theme, function() self:FinishWizard(false) end)
		footer[#footer + 1] = G.Button("Next", { 1, 1, 1, 1, -110, -36, -10, -10 }, L.Next, theme, function() self:ShowWizard(nStep + 1) end)
	else
		footer[#footer + 1] = G.Button("Finish", { 1, 1, 1, 1, -150, -36, -10, -10 }, L.FinishReload, theme, function() self:FinishWizard(true) end)
	end
	local children = {
		G.Text("Title", { 0, 0, 1, 0, 16, 10, -16, 36 }, L.SetupTitle, { font = E.Media.fontHeader, color = theme.title }),
		G.Text("StepTitle", { 0, 0, 1, 0, 16, 40, -16, 62 }, step.title, { font = E.Media.fontBold, color = theme.text }),
		G.Flat("Rule", { 0, 0, 1, 0, 16, 66, -16, 67 }, theme.edge),
		{ name = "Content", anchor = { 0, 0, 1, 1, 16, 76, -16, -46 }, attrs = { IgnoreMouse = true }, children = step.build(theme) },
	}
	for _, f in ipairs(footer) do children[#children + 1] = f end
	self.wndWizard = G.Create(G.Window("EldanUIWizard", { 0.5, 0.5, 0.5, 0.5, -280, -175, 280, 175 }, theme, children, { Moveable = true }), nil)
end

-- bApply: the wizard was completed (reload, then open move mode); otherwise it was skipped.
function E:FinishWizard(bApply)
	self.db.char.installed = true
	self:HideWizard()
	if bApply then
		self.db.char.moveAfterReload = true
		RequestReloadUI()
	else
		self:Print(L.WizardSkipped)
	end
end

-- A row of choice buttons; the chosen one is outlined in the accent colour.
local function Choices(name, y, theme, values, current, onPick)
	local specs = {}
	local w = math.floor((520 - 8 * (#values - 1)) / #values)
	for i, v in ipairs(values) do
		local selected = v[1] == current
		specs[#specs + 1] = G.Button(name .. v[1], { 0, 0, 0, 0, (i - 1) * (w + 8), y, (i - 1) * (w + 8) + w, y + 30 }, v[2],
			{ edge = selected and theme.accent or theme.edge, bg = selected and theme.bgLight or theme.bg, text = theme.text, accent = theme.accent },
			function() onPick(v[1]) end)
	end
	return specs
end

local function Paragraph(name, y, h, text, theme)
	return G.Text(name, { 0, 0, 1, 0, 0, y, 0, y + h }, text, { color = theme.textDim, wrap = true })
end

E:RegisterWizardStep({ id = "welcome", order = 10, title = L.StepWelcome, build = function(theme)
	local specs = { Paragraph("Intro", 0, 60, L.WelcomeText, theme) }
	local y = 66
	for i, m in ipairs(E.moduleList) do
		local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
		local on = E:ModuleLoaded(m[1])
		specs[#specs + 1] = G.Text("Mod" .. i, { 0, 0, 0, 0, col * 260, y + row * 22, col * 260 + 250, y + row * 22 + 20 },
			(on and "+ " or "- ") .. m[2], { color = on and theme.accent or theme.textDim })
	end
	return specs
end })

E:RegisterWizardStep({ id = "scale", order = 20, title = L.StepScale, build = function(theme)
	local g = E.db.profile.general
	local specs = { Paragraph("Intro", 0, 50, string.format(L.ScaleText, E:AutoScale()), theme) }
	specs[#specs + 1] = G.Toggle("Auto", { 0, 0, 1, 0, 0, 60, 0, 86 }, L.AutoScale, theme, g.autoScale, function(b)
		g.autoScale = b
		E:ApplyScale()
		E:ShowWizard(E.wizardStep)
	end)
	if not g.autoScale then
		specs[#specs + 1] = G.Stepper("Manual", { 0, 0, 1, 0, 0, 96, 0, 122 }, L.UIScale, theme, g.uiScale, 0.5, 2, 0.05,
			function(n) return string.format("%.2f", n) end, function(n)
				g.uiScale = n
				E:ApplyScale()
			end)
	end
	return specs
end })

E:RegisterWizardStep({ id = "look", order = 30, title = L.StepLook, build = function(theme)
	local g = E.db.profile.general
	local specs = { Paragraph("ThemeText", 0, 20, L.ThemeText, theme) }
	for _, s in ipairs(Choices("Theme", 24, theme, E.themeValues, g.theme, function(v)
		g.theme = v
		E:Fire("ThemeChanged")
		E:ShowWizard(E.wizardStep)
	end)) do specs[#specs + 1] = s end
	specs[#specs + 1] = Paragraph("RoleText", 76, 40, L.RoleText, theme)
	for _, s in ipairs(Choices("Role", 120, theme, E.roleValues, g.role, function(v)
		g.role = v
		E:Fire("RoleChanged")
		E:ShowWizard(E.wizardStep)
	end)) do specs[#specs + 1] = s end
	return specs
end })

-- The window styles as tiles: each a small window in that style (E:Theme with the style picked instead of the
-- saved one) with a bar in it; the picked one has an accent line under it. 4 x 2 tiles, spaced for the painted frames
-- that reach past their windows.
E:RegisterWizardStep({ id = "style", order = 35, title = L.StepStyle, build = function(theme)
	local skin = E.db.profile.general.skin
	local specs = { Paragraph("Intro", 0, 40, L.StyleText, theme) }
	local W, H, GX, GY = 110, 56, 26, 30
	for i, v in ipairs(E.skinValues.border) do
		local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
		local x, y = col * (W + GX), 52 + row * (H + GY)
		local t = E:Theme(setmetatable({ border = v[1] }, { __index = skin }))
		local bar = G.Track("Sample", { 0, 1, 1, 1, 8, -18, -8, -8 }, t.health == "class" and t.accent or t.health, t)
		bar.children[1].anchor = { 0, 0, 0.65, 1, 0, 0, 0, 0 }
		local tile = G.Window("Style" .. v[1], G.Box(x, y, W, H), t, {
			G.Text("Name", { 0, 0, 1, 0, 4, 4, -4, 22 }, v[2], { center = true, color = t.title }),
			bar,
		}, nil, { small = true })
		tile.attrs.IgnoreMouse = false
		tile.on = { MouseButtonUp = function(wnd, wndControl, eButton)
			if wnd ~= wndControl or eButton ~= GameLib.CodeEnumInputMouse.Left then return end
			skin.border = v[1]
			E:Fire("ThemeChanged")
			E:ShowWizard(E.wizardStep)
		end }
		specs[#specs + 1] = tile
		if v[1] == skin.border then specs[#specs + 1] = G.Flat("Picked", G.Box(x + 20, y + H + 12, W - 40, 2), theme.accent) end
	end
	return specs
end })

-- Recommended console variables: listed with their current value, changed only on Apply.
local CVARS = {
	{ "ui.occludeNameplatePositions", true, "CvarOcclude" },
	{ "spell.visualSuppression", 1, "CvarSuppress" },
	{ "chat.saveLog", true, "CvarSaveLog" },
}
local function CvarText(v)
	if type(v) == "boolean" then return v and L.CvarOn or L.CvarOff end
	return tostring(v)
end

E:RegisterWizardStep({ id = "game", order = 60, title = L.StepGame, build = function(theme)
	local specs = { Paragraph("Intro", 0, 40, L.GameText, theme) }
	local picked = {}
	for i, c in ipairs(CVARS) do
		local cur = Apollo.GetConsoleVariable(c[1])
		local y = 44 + (i - 1) * 30
		if cur == c[2] then
			specs[#specs + 1] = G.Text("Cvar" .. i, { 0, 0, 1, 0, 0, y, 0, y + 26 },
				L[c[3]] .. ": " .. string.format(L.CvarAlready, CvarText(cur)), { color = theme.textDim })
		else
			picked[i] = true
			specs[#specs + 1] = G.Toggle("Cvar" .. i, { 0, 0, 1, 0, 0, y, 0, y + 26 },
				L[c[3]] .. ": " .. string.format(L.CvarNow, CvarText(cur), CvarText(c[2])), theme, true, function(b) picked[i] = b end)
		end
	end
	specs[#specs + 1] = G.Button("Apply", { 1, 1, 1, 1, -100, -30, 0, 0 }, L.ApplySettings, theme, function()
		local n = 0
		for i, c in ipairs(CVARS) do
			if picked[i] then
				local old = Apollo.GetConsoleVariable(c[1])
				Apollo.SetConsoleVariable(c[1], c[2])
				E:Print(string.format(L.CvarChanged, L[c[3]], CvarText(old), CvarText(c[2])))
				n = n + 1
			end
		end
		if n == 0 then E:Print(L.CvarNone) end
		E:ShowWizard(E.wizardStep)
	end)
	return specs
end })

E:RegisterWizardStep({ id = "profile", order = 70, title = L.StepProfile, build = function(theme)
	local bShared = E:CurrentProfile() == E.SharedProfile
	local specs = { Paragraph("Intro", 0, 40, L.ProfileText, theme) }
	for _, s in ipairs(Choices("Mode", 44, theme, { { "shared", L.ShareAll }, { "char", L.ThisCharacterOnly } }, bShared and "shared" or "char", function(v)
		E:UseSharedProfile(v == "shared")
		E:ShowWizard(E.wizardStep)
	end)) do specs[#specs + 1] = s end
	specs[#specs + 1] = Paragraph("ImportText", 92, 20, L.ImportHelp, theme)
	specs[#specs + 1] = G.Input("ImportBox", { 0, 0, 1, 0, 0, 116, -110, 176 }, theme, "", { multiLine = true })
	specs[#specs + 1] = G.Button("Import", { 1, 0, 1, 0, -100, 116, 0, 146 }, L.PasteAndImport, theme, function(wnd)
		local edit = G.Find(G.Find(wnd:GetParent(), "ImportBox"), "Edit")
		if edit:GetText() == "" then edit:PasteTextFromClipboard() end
		local ok, err = E:ImportProfile(edit:GetText(), L.ImportedProfile)
		E:Print(ok and string.format(L.Imported, L.ImportedProfile) or string.format(L.ImportFailed, tostring(err)))
		if ok then E:ShowWizard(E.wizardStep) end
	end)
	return specs
end })

E:RegisterWizardStep({ id = "done", order = 100, title = L.StepDone, build = function(theme)
	return { Paragraph("Text", 0, 120, L.DoneText, theme) }
end })

E:On("ProfileChanged", function()
	if E.wndWizard then E:ShowWizard(E.wizardStep) end
end)
