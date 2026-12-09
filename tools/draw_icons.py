# Run: python3 tools/draw_icons.py  (needs Pillow; writes Questicus/Media/qi_*.tga)
# Questicus' own Questie-style map icons: bold glyphs with a dark outline and a lit gradient.
# Drawn from scratch here (no Questie pictures used): ! ? sword sack cog magnifier coin wing dot skull.
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
import math, os
S = 256           # drawn at 256, saved at 64
OUT = 64
DEST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Questicus", "Media")
BOLD = "/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf"

def grad(mask, top, bot, hi=None):
    w, h = mask.size
    g = Image.new("RGBA", (w, h))
    px = g.load()
    bb = mask.getbbox() or (0, 0, w, h)
    y0, y1 = bb[1], max(bb[3], bb[1] + 1)
    for y in range(h):
        t = min(1, max(0, (y - y0) / (y1 - y0)))
        c = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(w): px[x, y] = c
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.paste(g, (0, 0), mask)
    return out

def outlined(layers, width=18, glow=None):
    """layers: list of (mask, top, bottom) drawn in order; dark outline round the union"""
    w = h = S
    union = Image.new("L", (w, h), 0)
    for m, *_ in layers: union = ImageChops.lighter(union, m)
    ol = union.filter(ImageFilter.MaxFilter(width | 1))
    ol = ol.filter(ImageFilter.GaussianBlur(1.5))
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    if glow:
        gl = union.filter(ImageFilter.MaxFilter(41)).filter(ImageFilter.GaussianBlur(14))
        gimg = Image.new("RGBA", (w, h), glow + (0,)); gimg.putalpha(gl.point(lambda v: int(v * 0.55)))
        img.alpha_composite(gimg)
    dark = Image.new("RGBA", (w, h), (18, 12, 6, 0)); dark.putalpha(ol)
    img.alpha_composite(dark)
    for m, top, bot in layers:
        img.alpha_composite(grad(m, top, bot))
        # a soft highlight on the upper left of each part
        hl = m.filter(ImageFilter.MinFilter(13))
        shift = Image.new("L", (w, h), 0); shift.paste(hl, (-6, -6))
        hi = ImageChops.subtract(hl, shift).filter(ImageFilter.GaussianBlur(3))
        hlim = Image.new("RGBA", (w, h), (255, 255, 230, 0)); hlim.putalpha(hi.point(lambda v: int(v * 0.45)))
        img.alpha_composite(hlim)
    return img

def mask(): return Image.new("L", (S, S), 0)

def glyph(ch, size=230):
    m = mask(); d = ImageDraw.Draw(m)
    f = ImageFont.truetype(BOLD, size)
    bb = d.textbbox((0, 0), ch, font=f)
    d.text(((S - (bb[2] - bb[0])) / 2 - bb[0], (S - (bb[3] - bb[1])) / 2 - bb[1]), ch, font=f, fill=255)
    return m

GOLD = ((255, 236, 120), (236, 150, 10))
GREY = ((225, 225, 225), (130, 130, 130))
def save(img, name):
    img.resize((OUT, OUT), Image.LANCZOS).save(os.path.join(DEST, "qi_" + name[2:] + ".tga"))

save(outlined([(glyph("!"), *GOLD)]), "q_available")
save(outlined([(glyph("!"), *GREY)]), "q_available_gray")
save(outlined([(glyph("?"), *GOLD)]), "q_complete")

# sword, diagonal: blade, guard, grip, pommel
def poly(pts):
    m = mask(); ImageDraw.Draw(m).polygon(pts, fill=255); return m
def rot(pts, ang, cx=S/2, cy=S/2):
    a = math.radians(ang); c, s = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in pts]
A = 45
blade = poly(rot([(108, 26), (128, 0), (148, 26), (148, 150), (108, 150)], A))
guard = poly(rot([(84, 150), (172, 150), (172, 166), (84, 166)], A))
grip = poly(rot([(116, 166), (140, 166), (140, 214), (116, 214)], A))
pm = mask(); ImageDraw.Draw(pm).ellipse([0, 0, 0, 0])
pc = rot([(128, 226)], A)[0]
pommel = mask(); ImageDraw.Draw(pommel).ellipse([pc[0] - 15, pc[1] - 15, pc[0] + 15, pc[1] + 15], fill=255)
save(outlined([(blade, (235, 245, 255), (120, 150, 175)), (grip, (150, 70, 40), (80, 30, 15)),
               (guard, *GOLD), (pommel, *GOLD)]), "q_slay")
# a red sword for rares
save(outlined([(blade, (255, 200, 190), (190, 40, 30)), (grip, (90, 40, 30), (40, 15, 10)),
               (guard, *GOLD), (pommel, *GOLD)]), "q_slay_red")

# sack with a red tie
sack = mask(); d = ImageDraw.Draw(sack)
d.ellipse([46, 90, 210, 238], fill=255)
d.polygon([(100, 100), (90, 50), (128, 70), (166, 50), (156, 100)], fill=255)
tie = mask(); ImageDraw.Draw(tie).rounded_rectangle([92, 88, 164, 108], 8, fill=255)
save(outlined([(sack, (205, 160, 110), (105, 70, 40)), (tie, (230, 60, 50), (140, 20, 20))]), "q_loot")

# cog with a hole
cog = mask(); d = ImageDraw.Draw(cog)
d.ellipse([48, 48, 208, 208], fill=255)
for k in range(8):
    p = rot([(112, 20), (144, 20), (148, 64), (108, 64)], k * 45)
    d.polygon(p, fill=255)
d.ellipse([104, 104, 152, 152], fill=0)
save(outlined([(cog, (255, 225, 120), (170, 110, 20))]), "q_object")

# magnifier: ring + lens + handle
ring = mask(); d = ImageDraw.Draw(ring)
d.ellipse([86, 16, 240, 170], fill=255); d.ellipse([110, 40, 216, 146], fill=0)
lens = mask(); ImageDraw.Draw(lens).ellipse([110, 40, 216, 146], fill=255)
handle = poly([(96, 150), (118, 172), (44, 246), (22, 224)])
save(outlined([(lens, (160, 200, 230), (40, 70, 100)), (ring, (210, 210, 220), (110, 110, 120)),
               (handle, (150, 80, 40), (70, 35, 15))]), "q_event")

# coin stack
coins = []
for i, y in enumerate([170, 140, 110]):
    m = mask(); ImageDraw.Draw(m).ellipse([60, y - 28, 196, y + 28], fill=255); coins.append((m, *GOLD))
face = mask(); ImageDraw.Draw(face).ellipse([60, 54, 196, 110], fill=255)
save(outlined(coins + [(face, (255, 245, 170), (230, 170, 40))]), "q_coin")

# wing (travel)
wing = mask(); d = ImageDraw.Draw(wing)
pts = [(40, 200), (60, 120), (110, 60), (200, 30), (230, 40), (180, 80), (215, 90), (165, 125), (195, 140), (140, 165), (160, 185), (90, 200)]
d.polygon(pts, fill=255)
save(outlined([(wing, (245, 250, 255), (150, 175, 200))]), "q_wing")

# objective dot (spot): plain white so it takes the step's colour
dot = mask(); ImageDraw.Draw(dot).ellipse([60, 60, 196, 196], fill=255)
save(outlined([(dot, (255, 255, 255), (200, 200, 200))], width=30), "q_node")
print("written to", DEST)
