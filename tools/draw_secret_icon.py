#!/usr/bin/env python3
"""Questicus/Media/i_secret.tga: the secrets button's "shh" glyph (a head with a finger to its lips), white with
alpha, tinted in game. Drawn at 512 px and scaled to 64 so it still reads at the 16 px it's shown at."""
import os
import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Questicus", "Media", "i_secret.tga")
S = 512
img = Image.new("L", (S, S), 0)
d = ImageDraw.Draw(img)
d.ellipse((30, 70, 330, 370), fill=255)                                     # head, facing right
d.polygon([(80, 300), (270, 300), (310, 380), (260, 440), (130, 450), (80, 410)], fill=255)
d.ellipse((250, 320, 330, 400), fill=255)                                   # chin / lips
d.ellipse((222, 160, 272, 210), fill=0)                                     # eye
d.line((230, 352, 330, 338), fill=0, width=22)                              # mouth
d.rounded_rectangle((300, 180, 400, 470), radius=50, fill=0)                # gap round the finger
d.rounded_rectangle((292, 360, 490, 500), radius=64, fill=0)                # gap round the fist
d.rounded_rectangle((324, 196, 376, 450), radius=26, fill=255)              # finger
d.rounded_rectangle((316, 380, 470, 490), radius=50, fill=255)              # fist
img = img.resize((64, 64), Image.LANCZOS)
rgba = Image.merge("RGBA", (Image.new("L", (64, 64), 255),) * 3 + (img,))
arr = np.array(rgba)[::-1, :, [2, 1, 0, 3]]                                  # TGA: bottom-left, BGRA
with open(OUT, "wb") as f:
    f.write(bytes([0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 64, 0, 64, 0, 32, 8]) + arr.tobytes())
print("wrote", OUT)
