# Media provenance

All files here are original to Eldan UI (MIT). None comes from WildStar or from another addon.

| Files | Made by | How |
|---|---|---|
| `icons/*.png` (all but `notready.png`) | Codex image generation (OpenAI image model), 2026-12-06 | One prompt per icon: "a game UI icon drawn as one solid pure white flat silhouette ... on a solid pure black background", naming the object. Then ImageMagick: grey, levels, trim, fit to 56 px, centre on 64 px, grey value to alpha, fill white. White icons are tinted in the client with BGColor. |
| `icons/notready.png` | ImageMagick | Two crossed bars, drawn directly (the image service declined this one), then the same steps as the other icons. |
| `newitem.png` | ImageMagick | A white rounded frame with a soft inner glow, for new items in the bags (tinted gold in `Sprites.xml`). |
| `border2.png` | ImageMagick | A 16 px square with a 2 px white edge and a clear middle; nine-sliced in `Sprites.xml`. |
| `holo/grid-*.png`, `holo/scanlines.png`, `holo/sheen.png`, `holo/bracket-*.png` | Codex, 2026-12-07, drawn as procedural geometry (no image model) | Sources in `tools/textures/src/`; `tools/textures/make.py` turns the grids into white lines on clear and mirrors each bracket into a four-corner atlas. |
| every other `holo/*.png` | `tools/textures/make.py` | Drawn in code: borders, title strips, buttons, bar textures, the empty bar, the lit edge, edge ticks. |
| `crystal/*`, `neon/*`, `obsidian/*` | Codex's image model, 2026-12-07, cut and finished in code | Three original paintings (crystal, neon, gilded obsidian), cut into frames, panels, title strips, buttons and bars; the animation sheets (flow, spark, shimmer, pulse, breath) drawn in code from them. Made for Eldan UI outside the repo, imported with `tools/textures/looks.py`. No game art, nothing from other addons. |
| `holo/arrow.png`, `holo/ring.png`, `crystal/arrow.png`, `crystal/ring.png`, `neon/arrow.png`, `neon/ring.png`, `obsidian/arrow.png`, `obsidian/ring.png` | Codex's image model, 2026-12-07, cut and finished in code | The levelling guide's pointer arrow and arrived ring: one prompt per look (a flat, mirror-symmetric arrow pointing up, and a radially symmetric ring; holo in greyscale on black, the painted looks in colour on a transparent background). Then ImageMagick: crop to the shape, fit to 96 px (arrows) or 104 px (rings), centre on 128 px, brightness to alpha for holo, and an even dark rim under the shape. Made for Eldan UI outside the repo. No game art, nothing from other addons. |

Sprite names: `EldanIcon_<file name>`, `EldanBorder2` and the levelling arrow's `EldanArrow_<set>` and `EldanRing_<set>`, loaded by the core addon from `EldanUI/Sprites.xml`; the
holo skin's `EldanHolo_*`, from `EldanUI/Holo.xml` (made by `tools/textures/make.py`); the painted looks'
`EldanLook_<look>_<part>`, from `EldanUI/Looks.xml` (made by `tools/textures/looks.py`). How the client draws them: `README.md`.
