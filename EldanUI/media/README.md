# How the client draws our sprites

What Eldan UI relies on, from the client's Lua API (api.json in Bezgelor's docs) and from how released addons
define their sprites (studied only; nothing copied). Checked in the client on 2026-12-07.

- **Loading.** `Apollo.LoadSprites(file)` reads a sprite file from the addon's folder (ours: `Sprites.xml`,
  `Holo.xml`, loaded in `Core.lua`). Each `<Sprite Name>` holds a `<Frame>` whose `Texture` is a path from the
  AddOns folder (`EldanUI\media\holo\x.png`). Our sprites are used by bare name (`EldanHolo_FullLine`). The toc
  doesn't list textures.
- **Formats.** 32-bit TGA (most addons, often RLE) and PNG both load; Eldan UI's icons have been PNG since
  Phase 1, so the skin is PNG too. Alpha is honoured.
- **Slices.** A frame gives six x and six y coordinates, `x0..x5` and `y0..y5`, cutting the texture into five
  spans per axis. Spans 1, 3 and 5 (`x0-x1`, `x2-x3`, `x4-x5`) keep their size; spans 2 and 4 (`x1-x2`, `x3-x4`)
  stretch. A nine-slice with fixed corners of `k` px on an `S` px texture is `0 0 0 k S-k S`; a whole image that
  stretches is `0 0 0 0 S S`; a part of an atlas is the same with the part's own bounds.
- **Tiling.** `Stretchy="1"` stretches the middle; `Stretchy="0"` is used by addons for patterns that must repeat
  (checkerboards), so it tiles. Seen in the client: the hex grid repeats across the settings window.
- **Tint.** A window draws its `Sprite` multiplied by `BGColor` ("aarrggbb"), changed at run time with
  `SetSprite` and `SetBGColor`. That is why our sprites are white or grey: one texture serves every accent.
- **Bars.** A `ProgressBar` draws `ProgressFull` for the filled part and `ProgressEmpty` *over the whole bar, on
  top of the fill* (seen in the client: an opaque empty sprite hid the fill), the full one multiplied by `BarColor` (`SetFullSprite`, `SetEmptySprite`, `SetBarColor` at run time). With `EdgeGlow` on, the
  client draws `ProgressEdgeGlow` at the end of the fill and moves it with the value: our lit leading edge needs
  no code. So G.Bar leaves `ProgressEmpty` empty and draws the track as the bar window's own `Sprite`, which sits
  under the fill. A painted bar's flow is a child of the bar (children draw over the fill) that
  G.SetProgress sizes to the value, inside a full-size holder so the moving window doesn't cover the bar's texts.
- **Outside the edge.** A child is clipped to its parent unless the child itself has `NoClip` (seen in the client:
  a painted frame with `NoClip` only on its window was cut at the window's edge; set on the frame, it reached out).
  G.Window sets it on the glow, the brackets and the painted frame, and on the window too.
- **Draw order.** Siblings did not stack in the order made: a plain-colour child made first drew over a tiled panel
  made after it, and that panel hid the title strip made after it. A window's own sprite is drawn under all its
  children, so a painted look's panel (or the background colour) is the window's own sprite. A window's children
  also drew over a shallower window: the holo grid (a level down, in its holder) hid a title strip that was the
  holder's sibling, and a strip nested deeper than the content hid the window's title. So the holo title strip is a
  level down too, in a holder made after the grid's and before the content.
- **Grey PNGs.** The client reads a greyscale PNG's grey as red (the painted bars came out red); every texture is
  saved as RGBA. Textures load once per client start: `/reloadui` keeps the old ones.
