-- Eldan UI windows: our own versions of the stock vendor, character, quest, loot, communicator, level-up and social windows. Each
-- lives in its own file and adds itself to W.parts: { key, defaults, OnLoad(E), Options() }. Their settings share
-- one "windows" section and one settings page.

local W = { parts = {} }
EldanUI_Windows = W

function W:OnLoad()
	local E = EldanUI_Shared
	rawset(E.L, "Windows", "Windows")
	local defaults, options = {}, {}
	-- The defaults first: a part reads its settings in OnLoad, and a profile saved before that part existed has none.
	for _, part in ipairs(self.parts) do defaults[part.key] = part.defaults end
	E:RegisterDefaults("windows", defaults)
	for _, part in ipairs(self.parts) do part:OnLoad(E) end
	for _, part in ipairs(self.parts) do
		for _, o in ipairs(part:Options()) do options[#options + 1] = o end
	end
	E:RegisterOptions("windows", E.L.Windows, 75, options)
end

Apollo.RegisterAddon(W, false, "", { "EldanUI" })
