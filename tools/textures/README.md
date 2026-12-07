# The holo skin's textures

`python3 -I tools/textures/make.py` (from the repo root; needs ImageMagick's `magick`) rebuilds
`EldanUI/media/holo/` and `EldanUI/Holo.xml`. Edit the script, not its output.

`src/` holds the images Codex made for the mock-ups on 2026-12-07, kept as source so
a rebuild needs no Codex. Codex drew them as procedural geometry, not with an image model: the three panel grids
(fine square, hex, circuit-hex; 256 px tiles, near-black with cyan lines), scanlines (a line about every 3 px),
a soft diagonal sheen (512 x 256), and three top-left corner brackets (64 px, white on clear). Original art, MIT,
no game art and nothing from other addons.

`looks/` holds the manifests of the painted looks (Astral Crystal, Neon Circuit, Gilded Obsidian: round 4); their
PNG sheets live in `EldanUI/media/<look>/` as made (nothing to redraw). `looks.py` writes `EldanUI/Looks.xml` and
`EldanUI/Looks.lua` from them; `looks.py --import DIR` copies a new set in first.
