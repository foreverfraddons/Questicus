# Draws Questicus/Media/tiles.tga: the signs on the page "Your guide" (Questicus/HubMode.lua), white on nothing, 8 in a row, 64 pixels each.
# Our own art. Run: python3 tools/draw_tiles.py  (needs Pillow and rsvg-convert)
import io, os, subprocess
from PIL import Image
S = [
    ("long", "M50 8a42 42 0 1 0 .1 0zM50 18a32 32 0 1 1-.1 0zM45 26h9v22l16 10-5 8-20-12z"),
    ("snail", "M58 22a26 26 0 0 0-26 26c0 6 2 11 5 15H26l-8-22h-8l6 34c1 4 4 7 8 7h62c4 0 6-4 3-7l-9-8a26 26 0 0 0-22-45zM58 34a14 14 0 1 1-.1 0z"),
    ("gray", "M50 12a38 38 0 1 0 .1 0zM50 22a28 28 0 1 1-.1 0zM30 46h40v8H30z"),
    ("two", "M32 16a13 13 0 1 0 .1 0zM68 16a13 13 0 1 0 .1 0zM10 84c0-22 8-34 22-34 8 0 14 4 18 10 4-6 10-10 18-10 14 0 22 12 22 34z"),
    ("group", "M50 10a12 12 0 1 0 .1 0zM22 26a10 10 0 1 0 .1 0zM78 26a10 10 0 1 0 .1 0zM4 78c0-18 6-28 18-28 4 0 8 2 11 5-4 6-6 14-6 23zM30 90c0-32 6-50 20-50s20 18 20 50zM96 78c0-18-6-28-18-28-4 0-8 2-11 5 4 6 6 14 6 23z"),
    ("gate", "M16 90V44a34 34 0 0 1 68 0v46H68V46a18 18 0 0 0-36 0v44zM44 90V52h12v38z"),
    ("star", "M50 8l12 28 30 3-23 20 7 30-26-16-26 16 7-30L8 39l30-3z"),
    ("hammer", "M20 14h46l14 14v12H60v-6h-6l4 56H42l4-56H20z"),
    ("pot", "M14 40h72v8h-6c0 24-8 38-30 38S20 72 20 48h-6zM34 32c-6-8 6-10 0-20h8c6 10-6 12 0 20zM56 32c-6-8 6-10 0-20h8c6 10-6 12 0 20z"),
    ("walk", "M56 8a9 9 0 1 0 .1 0zM42 34l16-4 8 14 14 6-3 8-18-7-3-5-4 14 12 12 4 20h-10l-4-16-14-14-8 18-16 12-6-8 14-10 12-34-8 4-4 12-8-2 4-16z"),
    ("loop", "M50 14a36 36 0 0 1 32 20l8-6v26H64l9-9a24 24 0 0 0-46-1L15 40a36 36 0 0 1 35-26zM50 86a36 36 0 0 1-32-20l-8 6V46h26l-9 9a24 24 0 0 0 46 1l12 4a36 36 0 0 1-35 26z"),
    ("flag", "M22 8h8v84h-8zM34 12h48L68 30l14 18H34z"),
    ("snow", "M46 8h8v18l10-8 5 6-15 12v10l9-5 3-19 8 1-2 13 15-9 4 7-15 9 12 5-3 7-18-7-9 5 9 5 18-7 3 7-12 5 15 9-4 7-15-9 2 13-8 1-3-19-9-5v10l15 12-5 6-10-8v18h-8V74l-10 8-5-6 15-12V54l-9 5-3 19-8-1 2-13-15 9-4-7 15-9-12-5 3-7 18 7 9-5-9-5-18 7-3-7 12-5-15-9 4-7 15 9-2-13 8-1 3 19 9 5V36L31 24l5-6 10 8z"),
    ("swords", "M12 10l34 32-8 8L10 22zM88 10L38 60l10 10 42-48zM26 54l20 20-6 6-7-7-13 15-8-8 15-13-7-7zM60 62l8-8 22 24 0 10H80z"),
    ("sign", "M46 6h8v10h28l12 12-12 12H54v8H18L6 36l12-12h28zM46 54h8v38h-8z"),
    ("isle", "M6 74c14-8 26-8 44-8s30 0 44 8v10H6zM46 64c2-14 2-24-2-32-10-2-18 2-24 10 0-12 6-20 18-22-6-6-12-6-18-4 8-8 20-8 28 2 8-10 20-10 28-2-6-2-12-2-18 4 12 2 18 10 18 22-6-8-14-12-22-10 4 10 4 20 2 32z"),
    ("map", "M8 20l26-10 32 10 26-10v70L66 90 34 80 8 90zM36 18v54l28 9V27z"),
    ("shield", "M50 8l36 12c0 34-10 58-36 72C24 78 14 54 14 20zM50 28L32 48h11v22h14V48h11z"),
    ("bend", "M20 92V52c0-10 6-16 16-16h24V18l28 25-28 25V50H38c-3 0-4 2-4 5v37z"),
    ("book", "M10 20c14-6 28-4 38 4v60c-10-8-24-10-38-4zM90 20c-14-6-28-4-38 4v60c10-8 24-10 38-4z"),
    ("key", "M32 14a22 22 0 1 0 8 42l8 8h9v9h9v9h16V68L52 40a22 22 0 0 0-20-26zM28 28a8 8 0 1 1-.1 0z"),
    ("paw", "M50 48c14 0 26 16 26 28s-14 12-26 8c-12 4-26 4-26-8s12-28 26-28zM20 34a9 12 0 1 0 .1 0zM40 14a9 13 0 1 0 .1 0zM61 14a9 13 0 1 0 .1 0zM81 34a9 12 0 1 0 .1 0z"),
    ("compass", "M50 8a42 42 0 1 0 .1 0zM50 18a32 32 0 1 1-.1 0zM68 32L56 56 32 68l12-24z"),
    ("leaf", "M50 94V56C26 58 14 42 12 14c26 0 38 12 40 28 6-14 18-22 36-22 0 26-12 38-32 38v36z"),
    ("skull", "M50 8C26 8 12 24 12 44c0 14 7 23 16 28v18h12V80h6v10h8V80h6v10h12V72c9-5 16-14 16-28C88 24 74 8 50 8zM34 56a10 10 0 1 1 .1-20 10 10 0 0 1 0 20zM66 56a10 10 0 1 1 .1-20 10 10 0 0 1 0 20z"),
    ("wing", "M8 26c30-10 60-6 84 6-10 4-16 4-22 4 6 4 10 8 12 14-10-2-16-2-22 0 4 4 6 8 6 14-26 0-50-10-58-38z"),
    ("stone", "M22 30l18-18h22l18 20 4 34-22 24H34L16 68zM50 34a16 16 0 1 0 .1 0z"),
    ("take", "M22 8h40l18 18v66H22zM32 40h36v7H32zM32 54h36v7H32zM32 68h22v7H32z"),
    ("give", "M14 48l12-12 18 18 32-34 12 12-44 46z"),
    ("chest", "M10 44c0-16 8-26 20-26h40c12 0 20 10 20 26zM10 50h30v10h20V50h30v36H10zM45 48h10v14H45z"),
    ("lead", "M18 8h10v84H18zM32 14h50L70 32l12 18H32z"),
    ("quest", "M42 12h16l-4 46h-8zM50 68a9 9 0 1 0 .1 0z"),
]
C, N, PAD = 64, 8, 5
H = 256
assert len(S) <= N * H // C
sheet = Image.new("RGBA", (N * C, H), (255, 255, 255, 0))
for i, (name, d) in enumerate(S):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{(C-2*PAD)*4}" height="{(C-2*PAD)*4}" viewBox="0 0 100 100"><path d="{d}" fill="#fff" fill-rule="evenodd"/></svg>'
    png = subprocess.run(["rsvg-convert", "-f", "png"], input=svg.encode(), capture_output=True, check=True).stdout
    a = Image.open(io.BytesIO(png)).convert("RGBA").split()[3].resize((C - 2 * PAD, C - 2 * PAD), Image.LANCZOS)
    im = Image.new("RGBA", a.size, (255, 255, 255, 0)); im.putalpha(a)
    sheet.paste(im, ((i % N) * C + PAD, (i // N) * C + PAD))
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Questicus", "Media", "tiles.tga")
sheet.save(out)
print(len(S), "signs:", " ".join(n for n, _ in S))
