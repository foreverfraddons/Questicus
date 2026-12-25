#!/usr/bin/env python3
# Run: python3 tools/draw_small.py  (needs Pillow; writes Questicus/Media/<name>_<size>.tga)
# Small pictures drawn for the size they are shown at: the client makes no smaller versions of a .tga, so a big one
# squeezed into 14 pixels breaks up. T.Pic (Theme.lua) takes the one that fits. Never edit the results by hand.
#   s_accept / s_turnin   the ! and the ? of the route, drawn new at each size
#   i_dungeon             the castle: 16 and 32 simplified, on whole pixels
#   the others            made smaller from their big picture, properly averaged
import os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(HERE, "..", "Questicus", "Media")
DEST = sys.argv[1] if len(sys.argv) > 1 else MEDIA
SHRINK = ["i_dungeon", "i_clean", "i_close", "i_questicus", "p_portal", "p_farm"]
BOLD = "/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf"
K = 32                                     # drawn this many times bigger, then averaged

def small(img, n):                         # (colour weighted by how solid it is: no dark or light seams)
    r, g, b, a = img.convert("RGBA").split()
    def f(c): return ImageChops.multiply(c, a).resize((n, n), Image.BOX if img.width % n == 0 else Image.LANCZOS)
    r, g, b = f(r), f(g), f(b)
    a2 = a.resize((n, n), Image.BOX if img.width % n == 0 else Image.LANCZOS)
    out = Image.new("RGBA", (n, n)); px = out.load(); R, G, B, A = r.load(), g.load(), b.load(), a2.load()
    for y in range(n):
        for x in range(n):
            t = A[x, y]
            px[x, y] = (min(255, R[x, y] * 255 // t), min(255, G[x, y] * 255 // t), min(255, B[x, y] * 255 // t), t) if t else (255, 255, 255, 0)
    return out
def save(img, name): img.save(os.path.join(DEST, name + ".tga"))

# ---- ! and ?: unit square, a dark edge of about one pixel at every size
def sign(kind, n):
    S = n * K
    f = ImageFont.truetype(BOLD, int(S * 1.12))
    m = Image.new("L", (S, S), 0); d = ImageDraw.Draw(m)
    ch = "!" if kind == "accept" else "?"
    bb = d.textbbox((0, 0), ch, font=f)
    k = .84 * S / (bb[3] - bb[1])          # as high as it goes with room for the edge
    f = ImageFont.truetype(BOLD, int(S * 1.12 * k)); bb = d.textbbox((0, 0), ch, font=f)
    d.text(((S - bb[2] + bb[0]) / 2 - bb[0], (S - bb[3] + bb[1]) / 2 - bb[1]), ch, font=f, fill=255)
    e = max(1.0, n * .055) * K             # the edge
    t = m.resize((S // 4, S // 4), Image.BOX).filter(ImageFilter.MaxFilter(int(e / 4) * 2 | 1))
    edge = t.resize((S, S), Image.BICUBIC)
    fill = Image.new("RGBA", (S, S))
    top, bot = (255, 226, 60), (245, 172, 0)
    fd = ImageDraw.Draw(fill)
    for y in range(S):
        t = y / S; fd.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,))
    out = Image.new("RGBA", (S, S), (24, 14, 0, 0))
    dark = Image.new("RGBA", (S, S), (24, 14, 0, 255)); out.paste(dark, (0, 0), edge); out.paste(fill, (0, 0), m)
    return small(out, n)

def castle(n):                             # on a grid of 16: nothing falls between two pixels
    u = n * 8 // 16; S = n * 8
    a = Image.new("L", (S, S), 0); d = ImageDraw.Draw(a)
    def box(x0, y0, x1, y1, v=255): d.rectangle([x0 * u, y0 * u, x1 * u - 1, y1 * u - 1], fill=v)
    for x in (1, 11): box(x, 4, x + 4, 15); box(x, 2, x + 1, 4); box(x + 3, 2, x + 4, 4); box(x + 1.5, 2, x + 2.5, 4) if n >= 32 else None
    box(5, 7, 11, 15); box(6, 6, 7, 7); box(9, 6, 10, 7)
    if n < 32: box(7, 10, 9, 15, 0)
    else:
        box(6.5, 11, 9.5, 15, 0); d.ellipse([6.5 * u, 9.5 * u, 9.5 * u - 1, 12.5 * u - 1], fill=0)
        for x in (2.5, 12.5): box(x, 6.5, x + 1, 8.5, 0)
    out = Image.new("RGBA", (S, S), (255, 255, 255, 255)); out.putalpha(a)
    return small(out, n)

if __name__ == "__main__":
    for n in (16, 32, 64):
        for k in ("accept", "turnin"): save(sign(k, n), "s_%s_%d" % (k, n))
    for n in (16, 32): save(castle(n), "i_dungeon_%d" % n)
    for name in SHRINK:
        big = Image.open(os.path.join(MEDIA, name + ".tga")).convert("RGBA")
        for n in (name == "i_dungeon" and (64,) or (32, 64)):                 # (at 16 there is nothing left of these: the client halves the 32 well enough)
            if n < big.width: save(small(big, n), "%s_%d" % (name, n))
