-- Eldan UI: themes, fonts and textures. Colours are "aarrggbb" hex strings, as the client takes them.

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared

E.Media = {
	-- The client's plain white sprite, tinted by BGColor: the base of every flat surface.
	flat = "BasicSprites:WhiteFill",
	font = "CRB_Pixel",
	fontBold = "CRB_Pixel_O",
	fontHeader = "CRB_HeaderSmall",
}

-- bg: backdrops, border: 1-pixel edges, accent: highlights and selected items,
-- text / textDim: text, health: the default health bar colour; healthSkin: the same on a skinned bar, lighter so it
-- stands off the dark empty track (2.7:1, against 1.1:1 for health; white names on it stay above 6:1).
E.Themes = {
	dark = {
		bg = "e6101010", bgLight = "ff1c1c1c", border = "ff000000", edge = "ff3a3a3a",
		accent = "ff3fa9f5", text = "ffffffff", textDim = "ff9a9a9a", health = "ff2b2b2b", healthSkin = "ff7d7d7d",
	},
	classcolor = {
		bg = "e6101010", bgLight = "ff1c1c1c", border = "ff000000", edge = "ff3a3a3a",
		accent = "ffd0a040", text = "ffffffff", textDim = "ff9a9a9a", health = "class",
	},
	holo = {
		bg = "e6061218", bgLight = "ff0b1f29", border = "ff000000", edge = "ff1f6f8b",
		accent = "ff31fcf6", text = "ffd9f7ff", textDim = "ff6fa5b5", health = "ff103a48", healthSkin = "ff2a8aa8",
	},
	light = {
		bg = "80000000", bgLight = "a0101010", border = "c0000000", edge = "60ffffff",
		accent = "ffffffff", text = "ffffffff", textDim = "ffc0c0c0", health = "a0202020",
	},
}
-- Bar colours shared by every theme.
E.Media.bars = {
	shield = "ff3fc8f5", absorb = "ffe8c84d", focus = "ff4d7ff2", cast = "ffd0a040", castLocked = "ff8a8a8a",
	armor = "ffffffff", hostile = "ffcc3a3a", neutral = "fff2d24a", friendly = "ff4ac24a", dead = "ff555555",
	empty = "40000000",
}
E.ThemeOrder = { "dark", "classcolor", "holo", "light" }

-- Class colours by GameLib.CodeEnumClass name; E:ClassColor(id) maps the client's ids at runtime.
E.ClassColorsByName = {
	Warrior = "ffcc3a3a", Engineer = "fff2a133", Esper = "ff4dbfe8",
	Medic = "ff9dd94a", Stalker = "ffa45ee5", Spellslinger = "fff2d24a",
}

function E:ClassColor(classId)
	if not self.classColorById then
		self.classColorById = {}
		for name, color in pairs(E.ClassColorsByName) do
			local id = GameLib.CodeEnumClass[name]
			if id then self.classColorById[id] = color end
		end
	end
	return self.classColorById[classId] or "ffffffff"
end

-- Item quality colours by Item.CodeEnumItemQuality name; Average gets none (plain text, no border).
E.QualityColorsByName = {
	Inferior = "ff7d7d7d", Good = "ff4ac24a", Excellent = "ff3f8ff5", Superb = "ffa35cf0",
	Legendary = "fff09a2c", Artifact = "fff2d24a",
}

function E:QualityColor(eQuality)
	if not self.qualityColorById then
		self.qualityColorById = {}
		for name, id in pairs(Item.CodeEnumItemQuality or {}) do self.qualityColorById[id] = E.QualityColorsByName[name] end
	end
	return self.qualityColorById[eQuality or -1]
end

-- The active theme's colours (falls back to dark).
function E:Theme()
	local name = self.db and self.db.profile.general.theme or "dark"
	return E.Themes[name] or E.Themes.dark
end
