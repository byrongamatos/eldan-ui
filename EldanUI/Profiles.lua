-- Eldan UI: profiles. All profiles live at the Account save level, so every character can use any of them;
-- each character stores the name of the one it uses. "Default" is the shared, account-wide profile.

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared
local U = E.Util

E.SharedProfile = "Default"

function E:ProfileNames()
	local names = {}
	for name in pairs(self.db.global.profiles) do names[#names + 1] = name end
	table.sort(names)
	return names
end

function E:CurrentProfile()
	return self.db.char.profile
end

-- Switch this character to profile `name`, creating it from defaults if it doesn't exist.
function E:SetProfile(name)
	self.tSavedChar.profile = name
	self:InitDB()
	self:Fire("ProfileChanged")
end

-- A new profile `name` as a copy of `fromName` (or of the current one), then switch to it.
function E:CopyProfile(name, fromName)
	local from = self.db.global.profiles[fromName or self:CurrentProfile()]
	self.db.global.profiles[name] = U.Copy(from or {})
	self:SetProfile(name)
end

function E:DeleteProfile(name)
	if name == E.SharedProfile then return false end
	self.db.global.profiles[name] = nil
	if self:CurrentProfile() == name then self:SetProfile(E.SharedProfile) end
	return true
end

function E:ResetProfile()
	self.db.global.profiles[self:CurrentProfile()] = {}
	self:InitDB()
	self:Fire("ProfileChanged")
end

-- The character's own profile is named after the character; "shared" uses Default.
function E:CharacterProfileName()
	local unit = GameLib.GetPlayerUnit()
	return unit and unit:GetName() or "Character"
end

function E:UseSharedProfile(bShared)
	if bShared then
		self:SetProfile(E.SharedProfile)
	elseif self:CurrentProfile() ~= self:CharacterProfileName() then
		self:CopyProfile(self:CharacterProfileName())
	end
end

function E:ExportProfile()
	return U.Export(self.db.profile)
end

-- Import a profile string as profile `name` and switch to it. Returns true, or nil and a reason.
function E:ImportProfile(str, name)
	local t, err = U.Import(str)
	if not t then return nil, err end
	self.db.global.profiles[name] = t
	self:SetProfile(name)
	return true
end
