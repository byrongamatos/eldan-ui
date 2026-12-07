-- Eldan UI core: the addon object, saved settings and profiles, /eui, and the package modules load.
--
-- Settings: the Account save level holds every profile; the Character level holds which profile this
-- character uses and whether it has run the setup wizard. E.db.profile is the active profile, with
-- E.defaults filled in; modules add their defaults with E:RegisterDefaults(section, table).

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local U = E.Util

E.version = "0.1.0"
E.defaults = {
	general = { theme = "dark", role = "dps", autoScale = true, uiScale = 1.0, skin = E.SkinDefaults },
	movers = {},
}

local Addon = {}
E.addon = Addon
-- Module subcommands: E.slash.name = function(strRest) handles /eui name ...
E.slash = {}

function E:Print(strMessage)
	ChatSystemLib.PostOnChannel(ChatSystemLib.ChatChannel_System, strMessage, E.L.AddonName)
end

function E:RegisterDefaults(strSection, tDefaults)
	E.defaults[strSection] = tDefaults
	if E.db then U.MergeDefaults(E.db.profile, { [strSection] = tDefaults }) end
end

-- Build E.db from what OnRestore gave us (it may come before or after OnLoad).
function E:InitDB()
	local tAccount = self.tSavedAccount or {}
	local tChar = self.tSavedChar or {}
	tAccount.profiles = tAccount.profiles or {}
	tChar.profile = tChar.profile or "Default"
	tAccount.profiles[tChar.profile] = U.MergeDefaults(tAccount.profiles[tChar.profile] or {}, E.defaults)
	self.db = { global = tAccount, char = tChar, profile = tAccount.profiles[tChar.profile] }
	self.tSavedAccount, self.tSavedChar = tAccount, tChar
end

function Addon:OnLoad()
	-- Our icons and borders (media/PROVENANCE.md) and the skin's holo and painted looks (Skin.lua), before any module builds a window.
	Apollo.LoadSprites("Sprites.xml")
	Apollo.LoadSprites("Holo.xml")
	Apollo.LoadSprites("Looks.xml")
	E:InitDB()
	Apollo.RegisterSlashCommand("eui", "OnSlashCommand", self)
	-- Saved data may arrive after OnLoad: wait a moment before acting on it.
	self.timerStart = ApolloTimer.Create(2.0, false, "OnStartTimer", self)
	E:Print(string.format(E.L.Loaded, E.version))
end

function Addon:OnStartTimer()
	E:InitCooldowns()
	E:ApplyScale()
	E:ApplyAllMovers()
	if not E.db.char.installed then
		E:ShowWizard(1)
	elseif E.db.char.moveAfterReload then
		E.db.char.moveAfterReload = nil
		E:ToggleMoveMode(true)
	end
end

function Addon:OnSave(eLevel)
	if eLevel == GameLib.CodeEnumAddonSaveLevel.Account then return E.tSavedAccount end
	if eLevel == GameLib.CodeEnumAddonSaveLevel.Character then return E.tSavedChar end
end

function Addon:OnRestore(eLevel, tData)
	if type(tData) ~= "table" then return end
	if eLevel == GameLib.CodeEnumAddonSaveLevel.Account then E.tSavedAccount = tData end
	if eLevel == GameLib.CodeEnumAddonSaveLevel.Character then E.tSavedChar = tData end
	if E.db then
		E:InitDB()
		E:Fire("ProfileChanged")
	end
end

function Addon:OnSlashCommand(_, strArgs)
	local strCmd = ((strArgs or ""):match("^%s*(%S*)") or ""):lower()
	if strCmd == "" or strCmd == "config" then
		E:ToggleConfig()
	elseif strCmd == "move" then
		E:ToggleMoveMode()
	elseif strCmd == "install" then
		E:ShowWizard(1)
	elseif strCmd == "reset" then
		E:ResetProfile()
		E:Print(E.L.ProfileReset)
	elseif strCmd == "kb" then
		if E.callbacks.KeybindMode then E:Fire("KeybindMode") else E:Print(E.L.KbLater) end
	elseif E.slash[strCmd] then
		E.slash[strCmd]((strArgs or ""):match("^%s*%S*%s*(.-)%s*$"))
	else
		E:Print(string.format(E.L.UnknownCommand, strCmd))
	end
end

Apollo.RegisterAddon(Addon, false, "", {})
Apollo.RegisterPackage(E, "EldanUI", 1, {})
