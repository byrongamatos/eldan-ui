"""Eldan UI's holo skin sprites: writes EldanUI/media/holo/*.png and EldanUI/Holo.xml.

Run from the repo root: python3 -I tools/textures/make.py  (needs ImageMagick's `magick` to read src/*.png).

Everything is drawn white or grey so the client tints it (BGColor on a window, BarColor on a bar): border lines and
brackets with the accent colour, fills with the theme's background, bars with the bar colour. Every glow and shadow
is baked in: sprites can't blur at runtime. src/ holds the Codex outputs (tools/textures/README.md); the rest is
drawn here. Sprite frame rules: EldanUI/media/README.md.
"""
import math
import os
import struct
import subprocess
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'tools', 'textures', 'src')
OUT = os.path.join(ROOT, 'EldanUI', 'media', 'holo')
XML = os.path.join(ROOT, 'EldanUI', 'Holo.xml')
WHITE = (255, 255, 255)


class Img:
    def __init__(self, w, h, c=(0, 0, 0, 0)):
        self.w, self.h = w, h
        self.p = [list(c) for _ in range(w * h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[y * self.w + x] = list(c)

    def over(self, x, y, c):
        if not (0 <= x < self.w and 0 <= y < self.h):
            return
        d = self.p[y * self.w + x]
        a, da = c[3] / 255, d[3] / 255
        oa = a + da * (1 - a)
        if oa:
            self.p[y * self.w + x] = [round((c[i] * a + d[i] * da * (1 - a)) / oa) for i in range(3)] + [round(oa * 255)]

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0)) or 1
        for i in range(n + 1):
            self.over(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)

    def save(self, name):
        raw = b''.join(b'\0' + bytes(v for px in self.p[y * self.w:(y + 1) * self.w] for v in px) for y in range(self.h))

        def chunk(t, d):
            return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
        with open(os.path.join(OUT, name + '.png'), 'wb') as f:
            f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', self.w, self.h, 8, 6, 0, 0, 0))
                    + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))


def load(name):
    """A source PNG as an Img (via ImageMagick, so any PNG flavour reads)."""
    path = os.path.join(SRC, name + '.png')
    w, h = map(int, subprocess.check_output(['magick', 'identify', '-format', '%w %h', path]).split())
    raw = subprocess.check_output(['magick', path, '-depth', '8', 'rgba:-'])
    img = Img(w, h)
    img.p = [list(raw[i:i + 4]) for i in range(0, len(raw), 4)]
    return img


def blur(mask, w, h, r):
    k = [math.exp(-(i * i) / (2 * r * r)) for i in range(-int(3 * r), int(3 * r) + 1)]
    s = sum(k)
    k = [v / s for v in k]
    o = len(k) // 2
    tmp = [sum(k[j] * mask[y * w + min(w - 1, max(0, x + j - o))] for j in range(len(k))) for y in range(h) for x in range(w)]
    return [sum(k[j] * tmp[min(h - 1, max(0, y + j - o)) * w + x] for j in range(len(k))) for y in range(h) for x in range(w)]


def glow(lines, r, strength):
    g = blur([px[3] / 255 for px in lines.p], lines.w, lines.h, r)
    img = Img(lines.w, lines.h)
    for i, v in enumerate(g):
        img.p[i] = list(WHITE) + [round(255 * min(1, strength * v))]
    return img


def octagon(a, b, cut):
    return [(a + cut, a), (b - cut, a), (b, a + cut), (b, b - cut), (b - cut, b), (a + cut, b), (a, b - cut), (a, a + cut)]


def inside(x, y, a, b, cut):
    return a <= x <= b and a <= y <= b and min(x - a, b - x) + min(y - a, b - y) >= cut


def poly(img, pts, c):
    for i in range(len(pts)):
        (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % len(pts)]
        img.line(x0, y0, x1, y1, c)


# Sprite definitions for Holo.xml: (name, file, w, h, frame kind, extra). Kinds: "nine" (fixed corners of `extra`
# px, stretched middle), "three" (fixed left `extra[0]` and right `extra[1]` px), "stretch", "tile", "region"
# (`extra` = x, y, w, h of one part of an atlas).
SPRITES = []


def sprite(name, file, w, h, kind='stretch', extra=None):
    SPRITES.append((name, file, w, h, kind, extra))


# Border styles: the window size sprite (48 px, slice 16: 8 px of glow outside the frame, 8 inside) and a small one
# for unit frames and cast bars (24 px, slice 8). (cut, glow radius, glow strength, line alpha, inner line).
STYLES = {'clean': (4, 1.6, 0.9, 190, 0), 'full': (6, 2.6, 2.0, 235, 4), 'tactical': (9, 1.8, 1.2, 220, 3)}


def border(S, O, cut, r, strength, line_a, inner):
    a, b = O, S - 1 - O
    lines = Img(S, S)
    poly(lines, octagon(a, b, cut), WHITE + (255,))
    line = glow(lines, r, strength)
    poly(line, octagon(a, b, cut), WHITE + (line_a,))
    line.line(a + cut, a, b - cut, a, WHITE + (255,))  # the top edge lit
    line.line(a + cut, a + 1, b - cut, a + 1, WHITE + (110,))
    if inner:
        poly(line, octagon(a + inner, b - inner, max(1, cut - inner // 2)), WHITE + (80,))
    fill = Img(S, S)
    for y in range(S):
        for x in range(S):
            if inside(x, y, a, b, cut):
                fill.set(x, y, WHITE + (255,))
    return line, fill


def borders():
    for style, (cut, r, s, la, inner) in STYLES.items():
        for size, S, O, c, rr, ii in (('', 48, 8, cut, r, inner), ('Small', 24, 4, max(2, cut // 2), r * 0.6, 0)):
            line, fill = border(S, O, c, rr, s, la, ii)
            for part, img in (('line', line), ('fill', fill)):
                f = '%s%s-%s' % (style, size.lower() and '-small', part)
                img.save(f)
                sprite('EldanHolo_%s%s%s' % (style.title(), size, part.title()), f, S, S, 'nine', S // 3)


def headers():
    """Title strips, 256 x 26: a grey body (tinted with the theme's bgLight) and a white line layer (the accent)."""
    W, H = 256, 26
    for style in STYLES:
        body = Img(W, H)
        for y in range(H):
            v = round(230 - 80 * y / (H - 1) + (14 if style != 'clean' and y % 3 == 0 and y < H - 3 else 0))
            for x in range(W):
                body.set(x, y, (v, v, v, 255))
        under = Img(W, H)
        under.line(0, H - 2, W - 1, H - 2, WHITE + (255,))
        if style != 'clean':
            under.line(0, H - 3, W - 1, H - 3, WHITE + (255,))
        line = glow(under, 1.8 if style == 'clean' else 2.6, 0.9 if style == 'clean' else 1.6)
        line.line(0, H - 2, W - 1, H - 2, WHITE + (230,))
        left = 8
        if style == 'full':  # a lit block at the left
            for y in range(3, H - 5):
                for x in range(4):
                    line.over(x, y, WHITE + (230,))
        if style == 'tactical':  # the notched tab, 160 px wide with its slant
            left = 168
            for y in range(H - 3):
                for x in range(0, 140 + (H - 3 - y)):
                    if x > 3 or y < H - 9:
                        line.over(x, y, WHITE + (34,))
            line.line(0, 0, 139 + H - 3, 0, WHITE + (170,))
            line.line(139 + H - 3, 0, 139, H - 3, WHITE + (200,))
        body.save('%s-header-body' % style)
        line.save('%s-header-line' % style)
        sprite('EldanHolo_%sHeaderBody' % style.title(), '%s-header-body' % style, W, H, 'stretch')
        sprite('EldanHolo_%sHeaderLine' % style.title(), '%s-header-line' % style, W, H, 'three', (left, 8))


def buttons():
    """24 x 24 buttons: a fill (tinted bgLight, or bg when pressed) and a line, plain or with the hover glow."""
    B = 24
    for style, cut in (('clean', 2), ('tactical', 4)):
        a, b = 0, B - 1
        fill = Img(B, B)
        for y in range(B):
            for x in range(B):
                if inside(x, y, a, b, cut):
                    fill.set(x, y, WHITE + (255,))
        fill.line(a + cut, a + 1, b - cut, a + 1, (255, 255, 255, 255))
        for y in range(2, B):  # a little darker toward the bottom
            for x in range(B):
                if fill.p[y * B + x][3]:
                    v = round(255 - 70 * y / B)
                    fill.p[y * B + x] = [v, v, v, 255]
        line = Img(B, B)
        poly(line, octagon(a, b, cut), WHITE + (255,))
        edge = Img(B, B)
        poly(edge, octagon(a, b, cut), WHITE + (255,))
        hover = glow(edge, 2.2, 1.4)
        for i in range(B * B):
            if not inside(i % B, i // B, a, b, cut):
                hover.p[i][3] = 0
        poly(hover, octagon(a, b, cut), WHITE + (255,))
        for part, img in (('fill', fill), ('line', line), ('hover', hover)):
            img.save('%s-button-%s' % (style, part))
            sprite('EldanHolo_%sButton%s' % (style.title(), part.title()), '%s-button-%s' % (style, part), B, B, 'nine', 8)


def bars():
    """Greyscale 256 x 32 bar textures (the bar colour tints them), the empty part, and the lit leading edge."""
    W, H = 256, 32

    def column(name, fn):
        img = Img(W, H)
        for y in range(H):
            for x in range(W):
                v = max(0, min(255, round(255 * fn(x, y, y / (H - 1)))))
                img.set(x, y, (v, v, v, 255))
        img.save('bar-' + name)
        sprite('EldanHolo_Bar' + name.title(), 'bar-' + name, W, H)

    column('gloss', lambda x, y, t: 1.0 if y == 1 else (0.98 - 0.36 * t if t < 0.5 else 0.70 - 0.2 * (t - 0.5)))
    column('segmented', lambda x, y, t: 0.22 if x % 12 >= 10 else 1.0 - 0.3 * t)
    column('scanline', lambda x, y, t: (1.0 - 0.28 * t) * (0.74 if (y // 2) % 2 else 1.0))
    column('chevron', lambda x, y, t: (1.0 - 0.25 * t) * (0.72 if (x + abs(y - H / 2)) % 12 < 4 else 1.0))
    column('glow', lambda x, y, t: 0.5 + 0.5 * max(0, 1 - abs(t - 0.45) * 2.4) ** 1.4)
    empty = Img(W, H, (20, 24, 26, 255))
    for y in range(H):
        for x in range(W):
            if x % 8 == 0 or y % 8 == 0:
                empty.over(x, y, WHITE + (22,))
    empty.line(0, 0, W - 1, 0, (0, 0, 0, 255))
    empty.save('bar-empty')
    sprite('EldanHolo_BarEmpty', 'bar-empty', W, H)
    edge = Img(6, H)
    for y in range(H):
        for x in range(6):
            edge.set(x, y, WHITE + (round([40, 110, 255, 255, 110, 40][x] * (1 - abs(y / (H - 1) - 0.5) * 0.6)),))
    edge.save('bar-edge')
    sprite('EldanHolo_BarEdge', 'bar-edge', 6, H)


def panels():
    """Codex's grids, turned into white lines on clear (the accent tints them over the theme's bg), and overlays."""
    for name in ('grid-fine', 'grid-hex', 'grid-tactical'):
        src = load(name)
        base = min(px[1] for px in src.p)
        img = Img(src.w, src.h)
        img.p = [list(WHITE) + [round(255 * max(0, px[1] - base) / (252 - base))] for px in src.p]
        img.save(name)
        sprite('EldanHolo_' + name.title().replace('-', ''), name, src.w, src.h, 'tile')
    for name, kind in (('scanlines', 'tile'), ('sheen', 'stretch')):
        src = load(name)
        img = Img(src.w, src.h)
        img.p = [list(WHITE) + [px[3]] for px in src.p]
        img.save(name)
        sprite('EldanHolo_' + name.title(), name, src.w, src.h, kind)


def brackets():
    """Corner brackets: Codex's top-left bracket mirrored into a 128 x 128 atlas, one sprite per corner; alpha raised
    by half (they read faint in the client)."""
    for style in STYLES:
        src = load('bracket-' + style)
        n = src.w
        img = Img(2 * n, 2 * n)
        for y in range(n):
            for x in range(n):
                a = min(255, round(src.p[y * n + x][3] * 1.5))
                for X, Y in ((x, y), (2 * n - 1 - x, y), (x, 2 * n - 1 - y), (2 * n - 1 - x, 2 * n - 1 - y)):
                    img.set(X, Y, WHITE + (a,))
        img.save('bracket-' + style)
        for i, corner in enumerate(('TL', 'TR', 'BL', 'BR')):
            sprite('EldanHolo_%sBracket%s' % (style.title(), corner), 'bracket-' + style, 2 * n, 2 * n, 'region',
                   ((i % 2) * n, (i // 2) * n, n, n))


def ticks():
    img = Img(96, 6)
    for i, x in enumerate(range(0, 96, 6)):
        img.line(x, 0, x, (5 if i % 4 == 0 else 3) - 1, WHITE + (200 if i % 4 == 0 else 130,))
    img.save('ticks')
    sprite('EldanHolo_Ticks', 'ticks', 96, 6)


def frame(name, file, w, h, kind, extra):
    if kind == 'nine':
        xs, ys = (0, 0, 0, extra, w - extra, w), (0, 0, 0, extra, h - extra, h)
    elif kind == 'three':
        xs, ys = (0, 0, 0, extra[0], w - extra[1], w), (0, 0, 0, 0, h, h)
    elif kind == 'region':
        x, y, rw, rh = extra
        xs, ys = (x, x, x, x, x + rw, x + rw), (y, y, y, y, y + rh, y + rh)
    else:  # stretch / tile: the whole image is the middle
        xs, ys = (0, 0, 0, 0, w, w), (0, 0, 0, 0, h, h)
    co = ' '.join('x%d="%d"' % (i, v) for i, v in enumerate(xs)) + ' ' + ' '.join('y%d="%d"' % (i, v) for i, v in enumerate(ys))
    return ('    <Sprite Name="%s" Cycle="1"><Frame Texture="EldanUI\\media\\holo\\%s.png" %s Stretchy="%d" HotspotX="0" '
            'HotspotY="0" Duration="1.000" StartColor="ffffffff" EndColor="ffffffff"/></Sprite>') % (
        name, file, co, 0 if kind == 'tile' else 1)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        os.remove(os.path.join(OUT, f))
    borders(); headers(); buttons(); bars(); panels(); brackets(); ticks()
    with open(XML, 'w') as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?>\n<!-- Made by tools/textures/make.py: edit that, not this. -->\n'
                '<Sprites>\n' + '\n'.join(frame(*s) for s in SPRITES) + '\n</Sprites>\n')
    print(len(SPRITES), 'sprites,', len(os.listdir(OUT)), 'files in', OUT)
