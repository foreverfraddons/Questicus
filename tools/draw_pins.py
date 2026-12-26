# the farming map's numbered pins, white to be tinted: pin (a disc with a soft shadow, a little lighter above), pin_ring (its rim)
import os, cairocffi as c, struct
OUT = os.path.join(os.path.dirname(__file__), '..', 'Questicus', 'Media')
def tga(name, s, n):
    b = bytes(s.get_data()); st = s.get_stride(); px = bytearray()
    for y in range(n):
        for x in range(n):
            B, G, R, A = b[y*st+x*4:y*st+x*4+4]
            if A: B, G, R = (min(255, v * 255 // A) for v in (B, G, R))
            px += bytes((B, G, R, A))
    open(os.path.join(OUT, name + '.tga'), 'wb').write(struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, n, n, 32, 0x28) + bytes(px))
def disc(n):
    s = c.ImageSurface(c.FORMAT_ARGB32, n, n); k = c.Context(s); k.scale(n / 64, n / 64)
    g = c.RadialGradient(32, 33.5, 24, 32, 33.5, 31.5); g.add_color_stop_rgba(0, 0, 0, 0, 0.6); g.add_color_stop_rgba(1, 0, 0, 0, 0)
    k.set_source(g); k.paint()
    g = c.LinearGradient(0, 5, 0, 59); g.add_color_stop_rgb(0, 1, 1, 1); g.add_color_stop_rgb(1, 0.8, 0.8, 0.8)
    k.arc(32, 32, 26, 0, 6.2832); k.set_source(g); k.fill()
    return s
def ring(n):
    s = c.ImageSurface(c.FORMAT_ARGB32, n, n); k = c.Context(s); k.scale(n / 64, n / 64)
    k.set_source_rgb(1, 1, 1); k.set_line_width(4); k.arc(32, 32, 24.6, 0, 6.2832); k.stroke()
    return s
for n in (32, 64):
    tga('pin_%d' % n, disc(n), n); tga('pin_ring_%d' % n, ring(n), n)
tga('pin', disc(64), 64); tga('pin_ring', ring(64), 64)
