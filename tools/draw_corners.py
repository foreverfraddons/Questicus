#!/usr/bin/env python3
"""Draws Media/corners.tga (every rounded corner in its own size) and Media/box.tga (the mask of small icons).

corners.tga, 512 x 256: a column for each radius n from 1 to 24 pixels, a row for each kind (0 filled, 1..7 an arc that thick).
Every corner has a rim of one more pixel all round, a copy of its outermost ones: enlarged on a big screen, nothing from
beside it is mixed in. Theme.lua (Set:Layout) knows where they are: the same sum as left(n)."""
import os
import numpy as np
from PIL import Image

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Questicus", "Media")
MOST, ROWS, SS = 24, 8, 16


def left(n):
    return n * (n - 1) // 2 + 2 * (n - 1) + 1


def corner(n, thick):
    """the upper left corner, n x n, how much of each pixel is covered"""
    c = (np.arange(n * SS) + 0.5) / SS
    d = np.hypot(n - c[None, :], n - c[:, None])
    on = d <= n
    if thick:
        on &= d >= n - thick
    return on.reshape(n, SS, n, SS).mean(axis=(1, 3))


def save(alpha, name):
    a = np.full(alpha.shape + (4,), 255, "uint8")
    a[:, :, 3] = np.round(alpha * 255)
    # (from the bottom up, like every other picture here)
    Image.fromarray(a, "RGBA").save(os.path.join(HERE, name), orientation=-1)


atlas = np.zeros((256, 512))
for n in range(1, MOST + 1):
    for row in range(ROWS):
        p = np.pad(corner(n, row), 1, mode="edge")
        y, x = row * 32, left(n) - 1
        atlas[y:y + n + 2, x:x + n + 2] = p
save(atlas, "corners.tga")
box = np.ones((32, 32))
q = corner(5, 0)
box[:5, :5], box[:5, -5:], box[-5:, :5], box[-5:, -5:] = q, q[:, ::-1], q[::-1], q[::-1, ::-1]
save(box, "box.tga")
