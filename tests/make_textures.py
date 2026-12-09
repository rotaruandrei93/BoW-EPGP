"""Builds the "You won" banner's textures (Textures/*.tga).

Run from the repository root: python3 tests/make_textures.py
Not part of the addon (tests/ is left out of release zips); the .tga files
it writes are. White shapes are tinted in the game (SetVertexColor); the
crest keeps its own colours. Every size is a power of two (WoW 1.12 needs it).
"""
import math
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Textures")
SS = 4  # supersampling, for smooth edges


def grid(w, h):
    """Pixel centres in -1..1 (y up), supersampled."""
    xs = (np.arange(w * SS) + 0.5) / (w * SS) * 2 - 1
    ys = 1 - (np.arange(h * SS) + 0.5) / (h * SS) * 2
    return np.meshgrid(xs, ys)


def down(a):
    """Average the supersampled array back to pixels."""
    h, w = a.shape[0] // SS, a.shape[1] // SS
    return a.reshape(h, SS, w, SS, *a.shape[2:]).mean(axis=(1, 3))


def save_alpha(name, alpha, w, h, rgb=(1, 1, 1)):
    a = np.clip(down(alpha), 0, 1)
    img = np.zeros((h, w, 4), dtype=np.uint8)
    for i in range(3):
        img[..., i] = int(rgb[i] * 255)
    img[..., 3] = (a * 255 + 0.5).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, name))


def save_rgba(name, rgba):
    a = np.clip(down(rgba), 0, 1)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name))


def glow():
    x, y = grid(64, 64)
    r = np.sqrt(x * x + y * y)
    a = np.clip(1 - r, 0, 1) ** 2.2
    save_alpha("glow.tga", a, 64, 64)


def star():
    x, y = grid(64, 64)
    r = np.sqrt(x * x + y * y)
    core = np.clip(1 - r / 0.35, 0, 1) ** 2
    def streak(u, v, length, thick):
        return np.exp(-(v / thick) ** 2) * np.clip(1 - np.abs(u) / length, 0, 1) ** 1.5
    long_ = np.maximum(streak(x, y, 1.0, 0.06), streak(y, x, 1.0, 0.06))
    d1, d2 = (x + y) / math.sqrt(2), (x - y) / math.sqrt(2)
    short = 0.55 * np.maximum(streak(d1, d2, 0.55, 0.05), streak(d2, d1, 0.55, 0.05))
    a = np.clip(np.maximum.reduce([core, long_, short]), 0, 1)
    save_alpha("star.tga", a, 64, 64)


def rays():
    x, y = grid(256, 256)
    r = np.sqrt(x * x + y * y)
    th = np.arctan2(y, x)
    n = 14
    beam = (0.5 + 0.5 * np.cos(n * th)) ** 3
    thin = 0.45 * (0.5 + 0.5 * np.cos(n * th + math.pi)) ** 8
    fall = np.clip(1 - r, 0, 1) ** 1.6
    inner = np.clip(r / 0.12, 0, 1)
    a = (beam + thin) * fall * inner
    save_alpha("rays.tga", a / a.max(), 256, 256)


def ring():
    x, y = grid(128, 128)
    r = np.sqrt(x * x + y * y)
    a = np.exp(-((r - 0.82) / 0.07) ** 2) + 0.35 * np.exp(-((r - 0.82) / 0.2) ** 2)
    save_alpha("ring.tga", np.clip(a, 0, 1), 128, 128)


def shine():
    # a soft slanted band of light, swept across a banner
    x, y = grid(64, 64)
    u = x - 0.35 * y
    a = np.exp(-(u / 0.28) ** 2) * (1 - 0.3 * np.abs(y))
    save_alpha("shine.tga", a, 64, 64)


def confetti():
    """64x16: four 16x16 cells: a strip, a disc, a curl, a small star."""
    w, h = 64, 16
    xs = (np.arange(w * SS) + 0.5) / SS
    ys = (np.arange(h * SS) + 0.5) / SS
    X, Y = np.meshgrid(xs, ys)
    a = np.zeros_like(X)
    shade = np.ones_like(X)
    # cell 0: a paper strip, shaded across (it catches the light)
    cx, cy = X - 8, Y - 8
    inside = (np.abs(cx) <= 3.2) & (np.abs(cy) <= 6.8)
    edge = np.clip(np.minimum(3.2 - np.abs(cx), 6.8 - np.abs(cy)) * 2, 0, 1)
    m = X < 16
    a = np.where(m & inside, edge, a)
    shade = np.where(m, 0.75 + 0.25 * np.cos(cx / 3.2 * 1.4), shade)
    # cell 1: a disc with a light spot
    cx, cy = X - 24, Y - 8
    r = np.sqrt(cx * cx + cy * cy)
    m = (X >= 16) & (X < 32)
    a = np.where(m, np.clip((5.2 - r) * 1.5, 0, 1), a)
    shade = np.where(m, 0.8 + 0.2 * np.clip(1 - np.sqrt((cx + 1.5) ** 2 + (cy + 1.5) ** 2) / 4, 0, 1), shade)
    # cell 2: a curled ribbon (a thick wave)
    cx, cy = X - 40, Y - 8
    wave = 3.0 * np.sin(cy / 6.5 * math.pi * 1.5)
    d = np.abs(cx - wave)
    m = (X >= 32) & (X < 48)
    a = np.where(m & (np.abs(cy) <= 7), np.clip((1.9 - d) * 1.5, 0, 1), a)
    shade = np.where(m, 0.7 + 0.3 * np.cos(cy / 6.5 * math.pi * 1.5), shade)
    # cell 3: a five-pointed star
    cx, cy = X - 56, -(Y - 8)
    th = np.arctan2(cy, cx) - math.pi / 2
    r = np.sqrt(cx * cx + cy * cy)
    k = (th % (2 * math.pi / 5)) - math.pi / 5
    # star outline: radius from 6.4 at the points to 2.6 between them
    frac = np.abs(k) / (math.pi / 5)
    rr = 6.4 * (1 - frac) + 2.6 * frac
    m = X >= 48
    a = np.where(m, np.clip((rr - r) * 1.5, 0, 1), a)
    rgba = np.stack([shade, shade, shade, a], axis=-1)
    save_rgba("confetti.tga", rgba)


def crest():
    """Blades of Wrynn: a blue shield, a gold rim, two crossed blades."""
    n = 128
    x, y = grid(n, n)
    # a heater shield: flat top, round sides into a point at the bottom
    def shield(s):
        top = y <= 0.78 * s
        side = np.abs(x) <= 0.7 * s
        upper = top & side & (y >= -0.05 * s)
        # lower part: a curve from the sides to the point at y = -0.9
        t = np.clip((-0.05 * s - y) / (0.85 * s), 0, 1)
        half = 0.7 * s * np.sqrt(np.clip(1 - t ** 1.6, 0, 1))
        lower = (y < -0.05 * s) & (y >= -0.9 * s) & (np.abs(x) <= half)
        return upper | lower
    outer = shield(1.0)
    inner = shield(0.86)
    rgba = np.zeros(x.shape + (4,))
    gold = np.array([1.0, 0.80, 0.22])
    gold_dark = np.array([0.62, 0.45, 0.08])
    blue_top = np.array([0.16, 0.34, 0.78])
    blue_bot = np.array([0.04, 0.10, 0.32])
    # rim: gold, lighter at the top
    k = ((y + 1) / 2)[..., None]
    rim = gold_dark + (gold - gold_dark) * k
    rgba[..., :3] = np.where(outer[..., None], rim, 0)
    rgba[..., 3] = outer
    field = blue_bot + (blue_top - blue_bot) * k
    rgba[..., :3] = np.where(inner[..., None], field, rgba[..., :3])

    # two crossed blades (and their hilts), inside the field
    def blade(angle):
        c, s = math.cos(angle), math.sin(angle)
        u = x * c + y * s      # along the blade
        v = -x * s + y * c     # across
        w = 0.07 * np.clip((0.62 - u) / 0.25, 0, 1)  # narrows to the tip
        w = np.where(u < 0.37, 0.07, w)
        steel = (u > -0.42) & (u < 0.62) & (np.abs(v) < w)
        ridge = steel & (np.abs(v) < 0.018)
        guard = (np.abs(u + 0.45) < 0.035) & (np.abs(v) < 0.2)
        grip = (u < -0.45) & (u > -0.66) & (np.abs(v) < 0.035)
        pommel = ((u + 0.7) ** 2 + v ** 2) < 0.055 ** 2
        return steel, ridge, guard | grip | pommel
    for ang in (math.radians(55), math.radians(125)):
        steel, ridge, hilt = blade(ang)
        steel_col = np.array([0.86, 0.88, 0.92]) * (0.85 + 0.15 * k)
        rgba[..., :3] = np.where((steel & inner)[..., None], steel_col, rgba[..., :3])
        rgba[..., :3] = np.where((ridge & inner)[..., None], np.array([1.0, 1.0, 1.0]), rgba[..., :3])
        rgba[..., :3] = np.where((hilt & inner)[..., None], gold, rgba[..., :3])
    # a small crown above the blades
    crown_base = (np.abs(x) < 0.26) & (y > 0.38) & (y < 0.48)
    spikes = np.zeros_like(crown_base)
    for cx in (-0.2, 0.0, 0.2):
        spikes |= (y >= 0.48) & (y < 0.62) & (np.abs(x - cx) < 0.06 * (1 - (y - 0.48) / 0.16))
    crown = (crown_base | spikes) & inner
    rgba[..., :3] = np.where(crown[..., None], gold, rgba[..., :3])
    save_rgba("crest.tga", rgba)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    glow(); star(); rays(); ring(); shine(); confetti(); crest()
    print("written to", OUT)
