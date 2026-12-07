-- Eldan UI: the core's own settings groups: General, Profiles and Modules.

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local L = E.L

-- Every Eldan UI module addon, in plan order. A module shows as on when its addon is loaded.
E.moduleList = {
	{ "EldanUI_UnitFrames", L.ModUnitFrames }, { "EldanUI_ActionBars", L.ModActionBars },
	{ "EldanUI_Panels", L.ModPanels }, { "EldanUI_Chat", L.ModChat }, { "EldanUI_Minimap", L.ModMinimap },
	{ "EldanUI_Group", L.ModGroup }, { "EldanUI_Nameplates", L.ModNameplates }, { "EldanUI_Auras", L.ModAuras },
	{ "EldanUI_Bags", L.ModBags }, { "EldanUI_Tooltips", L.ModTooltips }, { "EldanUI_Windows", L.ModWindows },
	{ "EldanUI_Alerts", L.ModAlerts }, { "EldanUI_Meter", L.ModMeter },
}

function E:ModuleLoaded(strAddon)
	return Apollo.GetAddon(strAddon) ~= nil
end

E.themeValues = { { "dark", L.ThemeDark }, { "classcolor", L.ThemeClass }, { "holo", L.ThemeHolo }, { "light", L.ThemeLight } }
E.roleValues = { { "dps", L.RoleDps }, { "tank", L.RoleTank }, { "healer", L.RoleHealer } }
E.skinValues = {
	border = { { "full", L.SkinFull }, { "clean", L.SkinClean }, { "tactical", L.SkinTactical }, { "crystal", L.SkinCrystal },
		{ "neon", L.SkinNeon }, { "obsidian", L.SkinObsidian }, { "flat", L.SkinFlat } },
	bar = { { "look", L.BarLook }, { "gloss", L.BarGloss }, { "segmented", L.BarSegmented }, { "scanline", L.BarScanline }, { "chevron", L.BarChevron },
		{ "glow", L.BarGlow }, { "flat", L.BarFlat } },
	panel = { { "look", L.PanelLook }, { "hex", L.PanelHex }, { "fine", L.PanelFine }, { "tactical", L.PanelTactical }, { "plain", L.PanelPlain } },
	accent = { { "cyan", L.AccentCyan }, { "class", L.AccentClass } },
}
local function SkinOption(key, label)
	return { type = "select", label = label, path = "general.skin." .. key, values = E.skinValues[key], rebuild = true,
		onChange = function() E:Fire("ThemeChanged") end }
end

E:RegisterOptions("general", L.General, 1, {
	{ type = "header", label = L.Look },
	{ type = "select", label = L.Theme, path = "general.theme", values = E.themeValues, rebuild = true,
		onChange = function() E:Fire("ThemeChanged") end },
	{ type = "select", label = L.Role, path = "general.role", values = E.roleValues,
		onChange = function() E:Fire("RoleChanged") end },
	SkinOption("border", L.SkinBorder), SkinOption("bar", L.SkinBar), SkinOption("panel", L.SkinPanel),
	SkinOption("accent", L.SkinAccent),
	{ type = "toggle", label = L.SkinAnim, path = "general.skin.anim", rebuild = true, onChange = function() E:Fire("ThemeChanged") end },
	{ type = "header", label = L.Scale },
	{ type = "toggle", label = L.AutoScale, path = "general.autoScale", rebuild = true, onChange = function() E:ApplyScale() end },
	{ type = "text", name = "AutoScaleValue", label = "", hidden = function() return not E.db.profile.general.autoScale end },
	{ type = "range", label = L.UIScale, path = "general.uiScale", min = 0.5, max = 2, step = 0.05,
		format = function(n) return string.format("%.2f", n) end,
		hidden = function() return E.db.profile.general.autoScale end, onChange = function() E:ApplyScale() end },
	{ type = "header", label = L.Tools },
	{ type = "execute", label = L.OpenMoveMode, func = function() E:ToggleConfig() E:ToggleMoveMode(true) end },
	{ type = "execute", label = L.RunWizard, func = function() E:ToggleConfig() E:ShowWizard(1) end },
})

local function ProfileValues()
	local list = {}
	for _, name in ipairs(E:ProfileNames()) do list[#list + 1] = { name, name } end
	return list
end

E:RegisterOptions("profiles", L.Profiles, 2, {
	{ type = "header", label = L.Profiles },
	{ type = "select", label = L.CurrentProfile, values = ProfileValues,
		get = function() return E:CurrentProfile() end, set = function(v) E:SetProfile(v) end },
	{ type = "toggle", label = L.ThisCharacterOnly,
		get = function() return E:CurrentProfile() ~= E.SharedProfile end,
		set = function(b) E:UseSharedProfile(not b) end, rebuild = true },
	{ type = "input", label = L.NewProfileName, get = function() return "" end,
		onReturn = function(text)
			if text ~= "" then E:CopyProfile(text) end
		end },
	{ type = "execute", label = L.ResetProfile, func = function() E:ResetProfile() end },
	{ type = "execute", label = L.DeleteProfile, func = function()
		if not E:DeleteProfile(E:CurrentProfile()) then E:Print(L.CannotDeleteShared) end
	end },
	{ type = "header", label = L.ShareLayout },
	{ type = "text", label = L.ExportHelp, height = 40 },
	{ type = "input", name = "ExportBox", label = "", height = 80, multiLine = true, get = function() return E:ExportProfile() end },
	{ type = "copy", label = L.CopyToClipboard, get = function() return E:ExportProfile() end },
	{ type = "text", label = L.ImportHelp, height = 40 },
	{ type = "input", name = "ImportBox", label = "", height = 80, multiLine = true, get = function() return "" end },
	{ type = "execute", label = L.PasteAndImport, func = function()
		local edit = E.Gui.Find(E.Gui.Find(E.wndConfig, "ImportBox"), "Edit")
		if not edit then return end
		if edit:GetText() == "" then edit:PasteTextFromClipboard() end
		local ok, err = E:ImportProfile(edit:GetText(), L.ImportedProfile)
		E:Print(ok and string.format(L.Imported, L.ImportedProfile) or string.format(L.ImportFailed, tostring(err)))
	end },
})

local moduleOptions = { { type = "header", label = L.Modules }, { type = "text", label = L.ModulesHelp, height = 46 } }
for _, m in ipairs(E.moduleList) do
	moduleOptions[#moduleOptions + 1] = { type = "text", label = "", module = m }
end
E:RegisterOptions("modules", L.Modules, 3, moduleOptions)

-- Module status lines are worked out when the window opens.
E:On("ConfigOpening", function()
	for _, opt in ipairs(E.optionGroups.modules.options) do
		if opt.module then
			local strAddon, strName = opt.module[1], opt.module[2]
			opt.label = strName .. ":  " .. (E:ModuleLoaded(strAddon) and L.ModuleOn or L.ModuleOff)
		end
	end
	for _, opt in ipairs(E.optionGroups.general.options) do
		if opt.name == "AutoScaleValue" then opt.label = string.format(L.AutoScaleValue, E:AutoScale()) end
	end
end)
