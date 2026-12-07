"""Eldan UI's painted looks (Astral Crystal, Neon Circuit, Gilded Obsidian).

Each look is a folder of PNG sheets in EldanUI/media/<look>/ and its manifest in tools/textures/looks/<look>.json
(sprite sizes, frames, 9-slice margins, outsets). This writes EldanUI/Looks.xml (the sprites) and EldanUI/Looks.lua
(what Skin.lua needs to place them). The art is our own, made for Eldan UI (paintings made with Codex's image
model, cut into sprites outside the repo); `--import DIR` copies a new set in from DIR/<look>/ (as RGBA PNGs).

Run from the repo root: python3 -I tools/textures/looks.py [--import DIR]

Rects use the convention checked in the client (EldanUI/media/README.md): x0 x1 x2 at the frame's left edge, x3 after
the fixed left margin, x4 before the fixed right one, x5 at its right edge; the manifests' own rects use another
convention and are not read. Every animated sprite also gets a one-frame twin, <name>_still, for the Animations
setting.
"""
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MANIFESTS = os.path.join(ROOT, 'tools', 'textures', 'looks')
LOOKS = ('crystal', 'neon', 'obsidian')
# White titles on the bright Crystal and Neon strips read poorly over their light stripes (worst case, the 95th
# percentile of the text band: 1.2:1 and 2.6:1). The import darkens a band behind the title by this much (0..1); it
# leaves the strip's rims alone and gives 8.2:1 and 6.2:1.
TITLE_BAND = {'crystal': 0.7, 'neon': 0.4}


def title_band(path, strength):
    fx = 'u*(1-%s*exp(-pow((j/h-0.53)/0.4,8)))' % strength
    subprocess.run(['magick', path, '-channel', 'RGB', '-fx', fx, '+channel', 'PNG32:' + path], check=True)


def argb(hex_rgb):
    return 'ff' + hex_rgb.lstrip('#').lower()


def rect(x, y, w, h, m):
    xs = (x, x, x, x + m['left'], x + w - m['right'], x + w)
    ys = (y, y, y, y + m['top'], y + h - m['bottom'], y + h)
    return ' '.join('x%d="%d"' % i for i in enumerate(xs)) + ' ' + ' '.join('y%d="%d"' % i for i in enumerate(ys))


def sprite(name, look, s, frames, tile):
    fw, fh = s['frame']
    per_row = s['sheet'][0] // fw
    out = []
    for i in range(frames):
        x, y = (i % per_row) * fw, (i // per_row) * fh
        out.append('<Frame Texture="EldanUI\\media\\%s\\%s" %s Stretchy="%d" HotspotX="0" HotspotY="0" Duration="%.3f" '
                   'StartColor="ffffffff" EndColor="ffffffff"/>' % (look, s['file'], rect(x, y, fw, fh, s['margins']),
                                                                    0 if tile else 1, s['duration'] or 1.0))
    return '    <Sprite Name="%s" Cycle="1">%s</Sprite>' % (name, ''.join(out))


def build():
    xml, lua = [], []
    for look in LOOKS:
        m = json.load(open(os.path.join(MANIFESTS, look + '.json')))
        parts = {}
        for s in m['sprites']:
            part = s['name'].split('_', 1)[1]
            name = 'EldanLook_%s_%s' % (look, part)
            tile = part == 'panel'
            xml.append(sprite(name, look, s, s['frames'], tile))
            if s['frames'] > 1:
                xml.append(sprite(name + '_still', look, s, 1, tile))
            parts[part] = s
        frames = []
        for size in ('frame', 'frame_sm', 'frame_xs'):
            f = parts[size]
            frames.append('%s = { ox = %d, oy = %d, min = %d, rail = %d, left = %d, right = %d }' % (
                size, f['outset']['x'], f['outset']['y'], f['min_content_height'], f['rail']['outer_y'],
                f['margins']['left'], f['margins']['right']))
        orn = parts.get('centre_top')
        lua.append('\t%s = { name = "%s", accent = "%s", title = "%s", ornament = %s,\n\t\t%s },' % (
            look, m['name'], argb(m['accent']), argb(m['title_color']),
            '{ w = %d, h = %d }' % tuple(orn['frame']) if orn else 'false', ',\n\t\t'.join(frames)))
    with open(os.path.join(ROOT, 'EldanUI', 'Looks.xml'), 'w') as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?>\n<!-- Made by tools/textures/looks.py: edit that, not this. -->\n'
                '<Sprites>\n' + '\n'.join(xml) + '\n</Sprites>\n')
    with open(os.path.join(ROOT, 'EldanUI', 'Looks.lua'), 'w') as f:
        f.write('-- Made by tools/textures/looks.py from tools/textures/looks/*.json: edit those, not this.\n'
                '-- Per look: its accent and title colours, the centre ornament (or false), and per frame size its outset\n'
                '-- past the window (ox, oy), the smallest content height it fits (min), the top rail\'s distance from the\n'
                '-- outer edge, and the fixed left and right margins. Sprites: EldanUI/Looks.xml.\n'
                'EldanUI_Shared = EldanUI_Shared or {}\nEldanUI_Shared.SkinLooks = {\n' + '\n'.join(lua) + '\n}\n')
    print(len(xml), 'sprites for', ', '.join(LOOKS))


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == '--import':
        os.makedirs(MANIFESTS, exist_ok=True)
        for look in LOOKS:
            src, dst = os.path.join(os.path.expanduser(sys.argv[2]), look), os.path.join(ROOT, 'EldanUI', 'media', look)
            shutil.rmtree(dst, ignore_errors=True)
            os.makedirs(dst)
            for name in os.listdir(src):
                if name.endswith('.png'):
                    # RGBA: the client reads a grey PNG's grey as red (seen: the bars came out red).
                    subprocess.run(['magick', os.path.join(src, name), 'PNG32:' + os.path.join(dst, name)], check=True)
                    if name in ('header.png', 'header-sm.png') and look in TITLE_BAND:
                        title_band(os.path.join(dst, name), TITLE_BAND[look])
            shutil.copy(os.path.join(src, 'manifest.json'), os.path.join(MANIFESTS, look + '.json'))
    build()
