# Eldan UI

![Eldan UI in the Full holo look, in game](site/img/hero.webp)

Eldan UI is a complete interface for WildStar, in the spirit of ElvUI: frames you can move, resize and
theme, in a glowing holo look or one of three animated skins. It replaces the stock unit frames, action
bars, chat, minimap, group and raid frames, nameplates, bags, vendor, character sheet, quest tracker and
loot windows, and adds boss alerts and encounter packs, an adventure guide and a damage meter. Everything
else in the game keeps working as before.

**Website:** [byrongamatos.github.io/eldan-ui](https://byrongamatos.github.io/eldan-ui) ·
**Download:** [latest release](https://github.com/byrongamatos/eldan-ui/releases/latest) ·
**Try the looks:** [look switcher](https://byrongamatos.github.io/eldan-ui/looks/)

| Full holo | Astral Crystal | Neon Circuit | Gilded Obsidian |
|---|---|---|---|
| ![Full holo](site/img/look-full.webp) | ![Astral Crystal](site/img/look-crystal.webp) | ![Neon Circuit](site/img/look-neon.webp) | ![Gilded Obsidian](site/img/look-obsidian.webp) |

The looks above are mock-ups drawn from the textures the addon ships; the screenshot at the top is from
the game.

It is made for the [Bezgelor](https://github.com/jrimmer/bezgelor) server, and tested on it with the
1.7.8 client. Everything is written from scratch and is free to use under the MIT license (see
`LICENSE`).

## Install it

These steps are for Windows. On Linux, Steam Deck or macOS the folder is the same, inside your Wine
prefix.

1. **Download** `EldanUI-<version>.zip`.
2. **Find your add-ons folder.** Press the Windows key and R together, type
   `%APPDATA%\NCSOFT\WildStar` and press Enter. If there is no folder called `Addons` in it, make one.
3. **Unzip** the download into that `Addons` folder. You should end up with folders such as
   `Addons\EldanUI` and `Addons\EldanUI_UnitFrames`, each with a `toc.xml` inside.
4. **Start the game and log in.** The setup wizard opens the first time. It walks you through the
   UI scale, the theme and layout, the window style, chat, action bars and a few game settings. Every step can be
   skipped.

If the game says the add-ons are out of date, press **Esc**, pick **Addons**, tick **Allow all
out-of-date Addons to load**, and type `/reloadui`.

**Remove it** by deleting the `EldanUI` folders from `Addons`. The stock interface comes back
on the next login.

**Turn off one part** by unticking its folder on the Addons page (for example `EldanUI_Bags`).
The stock window it replaced comes back.

## Use it

| Type | What it does |
|---|---|
| `/eui` | Open the settings |
| `/eui move` | Move mode: drag any frame, then click Lock |
| `/eui kb` | Keybind mode: hover a button and press a key |
| `/eui install` | Run the setup wizard again |
| `/eui reset` | Reset this profile to the defaults |
| `/eui group 5` | Show test group frames (`/eui group 25` for a raid; again to hide) |
| `/eui boss` | Show test boss and enemy frames |
| `/eui auras` | Show test auras |
| `/eui alerts` | Open your custom alerts |

## What's in it

| Folder | What it does | Replaces |
|---|---|---|
| `EldanUI` | Settings, profiles, themes, UI scale, move mode, the setup wizard | |
| `EldanUI_UnitFrames` | Player, target, focus, pets, boss and enemy frames with cast bars and interrupt armor | TargetFrame, CastBar, ClassResources |
| `EldanUI_ActionBars` | Action bars, the utility bar, vehicle and pet bars, sprint and dash, cooldown text | ActionBarFrame, ActionBarShortcut, SprintMeter, RecallFrame, PathFrame |
| `EldanUI_Panels` | Data panels, data texts, the XP bar and the menu | InterfaceMenuList, XPBar |
| `EldanUI_Chat` | One chat window with tabs, links, timestamps and class colours | ChatLog |
| `EldanUI_Minimap` | A square minimap | MiniMap |
| `EldanUI_Group` | Group and raid frames, ready check and group dialogs, the group interrupt tracker | GroupDisplay, RaidFrameBase, RaidFrameReady |
| `EldanUI_Nameplates` | Nameplates with cast bars and interrupt armor | Nameplates |
| `EldanUI_Auras` | Your buffs and debuffs, and big icons for the procs you choose | |
| `EldanUI_Bags` | One bag window with sort, search, quality borders and item level; the bank; salvage and item preview | Inventory, BankViewer |
| `EldanUI_Tooltips` | Unit tooltips with class colour, guild, level, item level and target | the stock unit tooltip |
| `EldanUI_Windows` | Vendor with auto-repair and auto-sell junk, character sheet, quest log and tracker, loot rolls and toasts, the communicator (call bar and talking-head window), the level-up window (new abilities, points, stat gains, unlocks; pages through every level) | Vendor, Character, QuestTracker, QuestLog, NeedVsGreed, LootNotificationWindow, Datachron, CommDisplay, LevelUpUnlocks |
| `EldanUI_Alerts` | Your own alerts: icons, bars, texts, textures and 3D models that show for buffs, cooldowns, casts, health, combat events or your own Lua code; shared as text strings | |
| `EldanUI_Guide` | Adventure guide (in progress): for each zone, dungeon and raid what it holds and what Bezgelor has built of it. `/eui guide` or the Menu opens it on your zone: its map with pins, a toggle per category, the list; entries with model, abilities, rewards and status; instances with bosses in order; search; a "?" button on the target frame | |
| `EldanUI_Meter` | Damage meter (first version): damage, healing, interrupts and deaths for your group, per fight (a boss from an encounter pack gets its own fight) and over the last 20 fights. Bars in class colours with totals and per second; click a bar for its abilities, a death for the hits before it. Docked above the right panel; `/eui move` floats it. Post sends the top five to group chat. `/eui meter` shows or hides it | |
| `EldanUI_Pack_StormtalonsLair` | Encounter pack: timers and warnings for the three bosses of Stormtalon's Lair, added to your alerts once you say yes (Eldan UI asks at login; `/eui packs` asks again). A new version replaces only the alerts you have not changed. Delete the folder if you do not want it | |

The group interrupt tracker shows exact cooldowns for group members who also run Eldan UI. For
everyone else it estimates them from each spell's base cooldown.

The damage meter works the same way: group members who run Eldan UI send their own totals, which replace what
your combat log saw of them (a log misses what happens out of range).

## For developers

- Tests that need no client: `lua5.1 tests/run.lua`.
- Build the zip: `./package.sh` (writes `dist/EldanUI-<version>.zip`).
- Link the folders into a local test client: `./install-linux.sh`.
- All user-facing text is in each module's `STRINGS` table, ready for translations.
- `EldanUI/media/PROVENANCE.md` says how every image was made.
- The website is plain HTML in `site/`; `.github/workflows/pages.yml` publishes it to GitHub Pages, and
  `.github/workflows/release.yml` builds the zip and attaches it to the release when a `v*` tag is pushed.

Eldan UI is a fan-made addon. It is not affiliated with or endorsed by NCSOFT or Carbine Studios.
