-- Made by tools/textures/looks.py from tools/textures/looks/*.json: edit those, not this.
-- Per look: its accent and title colours, the centre ornament (or false), and per frame size its outset
-- past the window (ox, oy), the smallest content height it fits (min), the top rail's distance from the
-- outer edge, and the fixed left and right margins. Sprites: EldanUI/Looks.xml.
EldanUI_Shared = EldanUI_Shared or {}
EldanUI_Shared.SkinLooks = {
	crystal = { name = "Astral Crystal", accent = "ffb044ff", title = "ffffffff", ornament = { w = 32, h = 21 },
		frame = { ox = 19, oy = 22, min = 62, rail = 12, left = 48, right = 48 },
		frame_sm = { ox = 8, oy = 10, min = 26, rail = 5, left = 21, right = 21 },
		frame_xs = { ox = 4, oy = 5, min = 14, rail = 3, left = 11, right = 11 } },
	neon = { name = "Neon Circuit", accent = "ffff19d3", title = "ffffffff", ornament = false,
		frame = { ox = 15, oy = 22, min = 24, rail = 8, left = 35, right = 35 },
		frame_sm = { ox = 9, oy = 13, min = 16, rail = 5, left = 21, right = 21 },
		frame_xs = { ox = 7, oy = 10, min = 12, rail = 4, left = 16, right = 16 } },
	obsidian = { name = "Gilded Obsidian", accent = "fff5b34a", title = "fff5b34a", ornament = { w = 38, h = 19 },
		frame = { ox = 14, oy = 21, min = 74, rail = 14, left = 54, right = 54 },
		frame_sm = { ox = 5, oy = 8, min = 28, rail = 5, left = 20, right = 20 },
		frame_xs = { ox = 3, oy = 4, min = 16, rail = 3, left = 11, right = 11 } },
}
