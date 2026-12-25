#!/usr/bin/env python3
"""Draws the pictures of the profession wheel (ProfWheel.lua): line_band / line_thin (lines with soft sides: the length runs across the
picture, the thickness up and down) and knob / knob_s (round dots). Plain lines have stair-stepped edges in the game."""
import os
import numpy as np
from PIL import Image

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Questicus", "Media")


def save(alpha, name):
    a = np.full(alpha.shape + (4,), 255, "uint8")
    a[:, :, 3] = np.round(np.clip(alpha, 0, 1) * 255)
    Image.fromarray(a, "RGBA").save(os.path.join(HERE, name), orientation=-1)


def across(n, band, ramp):
    """how much of each row a band in the middle covers: `band` of the height is full, its sides fade over `ramp` (parts of the height)"""
    y = np.abs((np.arange(n) + 0.5) / n - 0.5)
    return np.clip((band / 2 + ramp / 2 - y) / ramp, 0, 1)


def disc(n, r, ramp):
    c = np.arange(n) + 0.5 - n / 2
    return np.clip((r + ramp / 2 - np.hypot(c[None, :], c[:, None])) / ramp, 0, 1)


# (drawn 1.4 times as thick as the line: 10 of 14 are the line itself)
save(np.repeat(across(32, 1 / 1.4, 1.3 / 14)[:, None], 8, axis=1), "line_band.tga")
# (twice as thick: half of it)
save(np.repeat(across(16, 0.5, 0.42)[:, None], 8, axis=1), "line_thin.tga")
save(disc(32, 14, 2.6), "knob.tga")
save(disc(16, 6.6, 1.9), "knob_s.tga")
