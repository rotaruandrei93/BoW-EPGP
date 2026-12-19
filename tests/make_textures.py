"""Builds the "You won" banner's textures (Textures/*.tga).

Run from the repository root: python3 tests/make_textures.py
Not part of the addon (tests/ is left out of release zips); the .tga files
it writes are. White shapes are tinted in the game (SetVertexColor); the
logo and the banner keep their own colours. Every size is a power of two (WoW 1.12 needs it).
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


def thumb():
    """16x32: the sliders' knob, a rounded bar (tinted in the game), with a
    dark edge."""
    w, h = 16, 32
    xs = (np.arange(w * SS) + 0.5) / SS
    ys = (np.arange(h * SS) + 0.5) / SS
    X, Y = np.meshgrid(xs, ys)
    # distance outside a rounded rectangle (radius 4)
    r = 4.0
    dx = np.maximum(np.abs(X - w / 2) - (w / 2 - r), 0)
    dy = np.maximum(np.abs(Y - h / 2) - (h / 2 - r), 0)
    d = np.sqrt(dx * dx + dy * dy) - r          # < 0 inside
    a = np.clip(-d * 1.5, 0, 1)
    edge = np.clip(1 - np.abs(d + 1.5) / 1.5, 0, 1)   # a 3 px rim inside
    shade = 1 - 0.65 * edge
    # a light line along the middle
    shade = np.where(np.abs(X - w / 2) < 1, np.minimum(1, shade + 0.0), shade * 0.92)
    rgba = np.stack([shade, shade, shade, a], axis=-1)
    save_rgba("thumb.tga", rgba)


def damask(w=256, h=128):
    """A damask pattern (alpha 0..1, w x h), baked into the banner's cloth."""
    xs = (np.arange(w * SS) + 0.5) / SS
    ys = (np.arange(h * SS) + 0.5) / SS
    X, Y = np.meshgrid(xs, ys)
    a = np.zeros_like(X)
    for cx, cy in [(32, 32), (96, 96), (160, 32), (224, 96), (-32, 96), (288, 32), (96, -32), (224, -32), (32, 160), (160, 160)]:
        dx, dy = (X - cx) / 26, (Y - cy) / 30
        r = np.sqrt(dx * dx + dy * dy)
        th = np.arctan2(dy, np.abs(dx))
        petal = 0.55 + 0.35 * np.cos(4 * th)          # a four-lobed flower
        ring = np.exp(-((r - petal) / 0.06) ** 2)
        stem = np.exp(-(dx / 0.05) ** 2) * (np.abs(dy) < 1.1) * 0.8
        dot = np.exp(-(r / 0.12) ** 2)
        a = np.maximum.reduce([a, ring, stem * (r > 0.3), dot])
    return down(np.clip(a, 0, 1))


ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "assets")
FONT_DIRS = ["/usr/share/fonts/truetype/liberation/", "/usr/share/fonts/truetype/dejavu/"]


def serif_bold(size):
    from PIL import ImageFont
    for path in (FONT_DIRS[0] + "LiberationSerif-Bold.ttf", FONT_DIRS[1] + "DejaVuSerif-Bold.ttf"):
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def bevel(alpha, radius, base, k):
    """Colour `base` lit from the top left over the soft edges of `alpha`."""
    from PIL import ImageFilter
    h = np.asarray(Image.fromarray((np.clip(alpha, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius)), float) / 255
    gy, gx = np.gradient(h)
    light = (-gx * 0.5 - gy * 0.9) * 40 * k
    return np.clip(np.asarray(base)[None, None, :] * (1 + light[..., None]), 0, 1)


def logo():
    """256x256: the guild's logo (tests/assets/bow_logo.png, cut from its
    background), centred."""
    src = Image.open(os.path.join(ASSETS, "bow_logo.png")).convert("RGBA")
    src = src.crop(src.getbbox())
    k = 252 / max(src.size)
    src = src.resize((max(1, round(src.size[0] * k)), max(1, round(src.size[1] * k))), Image.LANCZOS)
    out = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    out.alpha_composite(src, ((256 - src.size[0]) // 2, (256 - src.size[1]) // 2))
    out.save(os.path.join(OUT, "bowlogo.tga"))


def logo_fire():
    """256x256: the blue fire of the logo (its flames, the crystal under
    the letters, the letters' edge, the eyes) on its own, drawn over the
    logo additively so it can flicker."""
    from PIL import ImageFilter
    src = np.asarray(Image.open(os.path.join(OUT, "bowlogo.tga")).convert("RGBA"), float) / 255
    r, g, b, a = src[..., 0], src[..., 1], src[..., 2], src[..., 3]
    m = np.clip((b - np.maximum(r, g) * 0.9) * 3, 0, 1) * np.clip((b - 0.35) * 3, 0, 1) * a
    soft = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.2)), float) / 255
    m = np.clip(np.maximum(m, soft * 0.8), 0, 1)
    rgb = np.clip(src[..., :3] * 0.6 + np.array([0.25, 0.55, 1.0]) * 0.5, 0, 1)
    out = np.dstack([rgb, m])
    Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "bowfire.tga"))


def flame():
    """32x64: a flame tongue, white (tinted blue in the game), bright at its
    root, flickering to a point."""
    w, h = 32, 64
    x, y = grid(w, h)                 # y: -1 bottom .. 1 top
    t = (y + 1) / 2                   # 0 at the root .. 1 at the tip
    width = 0.75 * np.sin(np.clip(t, 0, 1) ** 0.55 * math.pi) * (1 - 0.55 * t)
    cx = 0.12 * np.sin(t * 5.5) * t
    d = np.abs(x - cx) / np.maximum(width, 1e-3)
    a = np.clip(1 - d, 0, 1) ** 1.2 * np.clip((y + 1) * 4, 0, 1) * (t < 1)
    core = np.clip(1 - d * 1.8, 0, 1) * np.clip(1 - t * 1.4, 0, 1)
    save_alpha("flame.tga", np.clip(a * 0.85 + core * 0.4, 0, 1), w, h)


def coin():
    """64x64: a gold coin: a rim, a raised ring, a star struck in the
    middle, a shine (its own colours; it spins by narrowing in the game)."""
    w = h = 64
    x, y = grid(w, h)
    r = np.sqrt(x * x + y * y)
    disc = np.clip((0.95 - r) * 40, 0, 1)
    ang = np.arctan2(y, x)
    # a five-pointed star
    k = np.cos(5 * (ang - math.pi / 2)) * 0.5 + 0.5
    star = np.clip(((0.28 + 0.22 * k ** 3) - r) * 30, 0, 1)
    base = np.array([0.95, 0.72, 0.2])
    light = 0.75 + 0.35 * np.clip(y * 0.6 - x * 0.4, -1, 1)
    col = base[None, None, :] * light[..., None]
    rim = np.exp(-((r - 0.86) / 0.05) ** 2)
    ring = np.exp(-((r - 0.68) / 0.03) ** 2)
    col = col * (1 - 0.35 * rim[..., None]) + np.array([1, 0.92, 0.55]) * (0.45 * ring[..., None])
    col = col * (1 - 0.25 * star[..., None]) + np.array([1, 0.9, 0.5]) * 0.35 * star[..., None]
    shine = np.exp(-(((x + 0.35) / 0.25) ** 2 + ((y - 0.4) / 0.18) ** 2)) * 0.5
    col = np.clip(col + shine[..., None], 0, 1)
    save_rgba("coin.tga", np.dstack([col, disc]))


def snowflake():
    """64x64: a six-armed snowflake, white."""
    w = h = 64
    x, y = grid(w, h)
    a = np.zeros_like(x)
    def seg(x0, y0, x1, y1, th):
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((x - x0) * dx + (y - y0) * dy) / (dx * dx + dy * dy), 0, 1)
        d = np.sqrt((x - x0 - t * dx) ** 2 + (y - y0 - t * dy) ** 2)
        return np.clip((th - d) * 30, 0, 1)
    for i in range(6):
        ang = i * math.pi / 3
        c, s_ = math.cos(ang), math.sin(ang)
        a = np.maximum(a, seg(0, 0, 0.9 * c, 0.9 * s_, 0.06))
        for d, l in ((0.45, 0.28), (0.68, 0.18)):
            bx, by = d * c, d * s_
            for side in (-1, 1):
                b2 = ang + side * math.pi / 3
                a = np.maximum(a, seg(bx, by, bx + l * math.cos(b2), by + l * math.sin(b2), 0.045))
    a = np.maximum(a, np.clip((0.12 - np.sqrt(x * x + y * y)) * 30, 0, 1))
    save_alpha("snowflake.tga", a, w, h)


def _seg(x, y, x0, y0, x1, y1):
    """Distance from each point to the segment (x0, y0)-(x1, y1)."""
    dx, dy = x1 - x0, y1 - y0
    t = np.clip(((x - x0) * dx + (y - y0) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.sqrt((x - x0 - t * dx) ** 2 + (y - y0 - t * dy) ** 2)




def sword():
    """128x128: a sword pointing up, in the middle (so it can turn in the
    game without its ends cut off): a steel blade, a gold guard and pommel,
    a leather grip. Its own colours."""
    w = h = 128
    x, y = grid(w, h)
    col = np.zeros(x.shape + (3,))
    alpha = np.zeros_like(x)
    def put(mask, c):
        nonlocal col, alpha
        m = mask[..., None]
        col = col * (1 - m) + c * m
        alpha = np.maximum(alpha, mask)
    # blade: from the guard to a point
    t = np.clip((y + 0.36) / (0.9 + 0.36), 0, 1)
    half = 0.085 * np.where(t < 0.82, 1 - 0.25 * t, (1 - t) / 0.18 * 0.8)
    blade = np.clip((half - np.abs(x)) * 120, 0, 1) * (y > -0.37) * (y < 0.9)
    side = np.where(x < 0, 1.0, 0.72)
    ridge = np.exp(-(x / 0.012) ** 2) * 0.35
    steel = np.array([0.78, 0.82, 0.88])[None, None, :] * (side + 0.12 * t)[..., None] + ridge[..., None]
    put(blade, np.clip(steel, 0, 1))
    # the edges catch the light
    edge = np.exp(-((np.abs(x) - half + 0.008) / 0.008) ** 2) * blade * 0.5
    col = np.clip(col + edge[..., None], 0, 1)
    gold = lambda k: np.clip(np.array([0.95, 0.75, 0.25])[None, None, :] * k[..., None], 0, 1)
    # guard: a bar with rounded ends, curving up a little
    gy = -0.4 + 0.08 * (x / 0.34) ** 2
    guard = np.clip((0.045 - np.sqrt(np.maximum(np.abs(x) - 0.30, 0) ** 2 + (y - gy) ** 2)) * 120, 0, 1) * (np.abs(x) < 0.36)
    put(guard, gold(0.8 + 0.4 * np.clip((y - gy) / 0.045, -1, 1)))
    # grip: leather, wrapped
    grip = np.clip((0.04 - np.abs(x)) * 120, 0, 1) * (y < -0.43) * (y > -0.76)
    wrap = 0.75 + 0.25 * np.sin((y + x * 0.8) * 70)
    put(grip, np.clip(np.array([0.42, 0.25, 0.13])[None, None, :] * wrap[..., None] * (1.1 - 2 * x)[..., None], 0, 1))
    # pommel
    r = np.sqrt(x ** 2 + (y + 0.82) ** 2)
    pom = np.clip((0.075 - r) * 120, 0, 1)
    put(pom, gold(0.75 + 0.5 * np.clip((y + 0.82 - x) / 0.1, -1, 1)))
    save_rgba("sword.tga", np.dstack([col, alpha]))


def gem():
    """64x64: a cut gem, grey (tinted in the game by the item's colour):
    a flat top, facets of different brightness, a point below."""
    w = h = 64
    x, y = grid(w, h)
    pts = [(-0.85, 0.3), (0, -0.9), (0.85, 0.3), (0.5, 0.65), (-0.5, 0.65)]
    # inside: on the inner side of every edge
    inside = np.ones_like(x)
    n = len(pts)
    for i in range(n):
        (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % n]
        ex, ey = x1 - x0, y1 - y0
        ln = math.hypot(ex, ey)
        d = -((x - x0) * ey - (y - y0) * ex) / ln  # >0 inside
        inside = np.minimum(inside, np.clip(d * 60, 0, 1))
    # facets: the table, the crown (above the girdle), the pavilion (below)
    ang = np.arctan2(y - 0.3, x)
    crown = (y > 0.3)
    table = crown & (y > 0.48) & (np.abs(x) < 0.36)
    k = np.floor((ang + math.pi) / (math.pi / 5))
    shade = np.where(table, 1.0, np.where(crown, 0.7 + 0.25 * np.mod(k, 2), 0.45 + 0.4 * np.mod(k + (x > 0), 3) / 2))
    lines = np.exp(-(((y - 0.3) / 0.012) ** 2)) * 0.3
    shade = np.clip(shade + lines, 0, 1)
    sparkle = np.exp(-(((x + 0.25) / 0.08) ** 2 + ((y - 0.55) / 0.08) ** 2))
    col = np.clip(np.dstack([shade] * 3) + sparkle[..., None], 0, 1)
    save_rgba("gem.tga", np.dstack([col, inside]))


def sack():
    """64x64: a loot sack tied with a gold cord. Its own colours."""
    w = h = 64
    x, y = grid(w, h)
    body = np.clip((1 - np.sqrt((x / 0.72) ** 2 + ((y + 0.28) / 0.6) ** 2)) * 18, 0, 1)
    neckw = 0.14 + 0.5 * np.clip((y - 0.36) / 0.3, 0, 1) ** 1.3
    neck = np.clip((neckw - np.abs(x)) * 60, 0, 1) * (y > 0.1) * (y < 0.72)
    ruffle = 0.72 + 0.05 * np.sin(x * 30)
    neck = neck * (y < ruffle)
    a = np.maximum(body, neck)
    light = 0.75 + 0.35 * np.clip(-x * 0.7 + y * 0.5, -1, 1)
    folds = 0.92 + 0.08 * np.sin(x * 12 + y * 3)
    col = np.array([0.62, 0.42, 0.22])[None, None, :] * (light * folds)[..., None]
    cord = np.exp(-((y - 0.33 - 0.03 * np.sin(x * 10)) / 0.035) ** 2) * (np.abs(x) < 0.22)
    col = col * (1 - cord[..., None]) + np.array([1, 0.8, 0.3]) * cord[..., None]
    a = np.maximum(a, cord)
    stitch = (np.exp(-((np.sqrt((x / 0.6) ** 2 + ((y + 0.28) / 0.5) ** 2) - 1) / 0.025) ** 2)
              * (np.sin(np.arctan2(y + 0.28, x) * 24) > 0.3) * 0.35)
    col = np.clip(col * (1 - stitch[..., None]), 0, 1)
    save_rgba("sack.tga", np.dstack([col, a]))


def petal():
    """32x32: a rose petal, light grey (tinted red in the game): a rounded
    end, narrowing to its base, darker towards the base."""
    w = h = 32
    x, y = grid(w, h)
    t = np.clip((y + 0.9) / 1.8, 0, 1)            # 0 at the base .. 1 at the end
    widen = 0.35 + 0.65 * np.sin(t * math.pi * 0.62)
    r = np.sqrt((x / (0.62 * widen + 1e-3)) ** 2 + (y / 0.9) ** 2)
    notch = np.exp(-(x / 0.1) ** 2) * 0.1
    a = np.clip((1 - r) * 12, 0, 1) * (y < 0.9 - notch)
    shade = 0.6 + 0.4 * np.clip(t, 0, 1) + 0.1 * (x < 0)
    vein = np.exp(-(x / 0.03) ** 2) * 0.15
    col = np.clip(np.dstack([shade - vein] * 3), 0, 1)
    save_rgba("petal.tga", np.dstack([col, a]))


def balloon():
    """64x64: a balloon on a string, light grey (tinted in the game), with a
    shine."""
    w = h = 64
    x, y = grid(w, h)
    ry = np.where(y > 0.22, 0.62, 0.68)
    r = np.sqrt((x / 0.5) ** 2 + ((y - 0.22) / ry) ** 2)
    body = np.clip((1 - r) * 20, 0, 1)
    knot = np.clip((0.07 - np.abs(x) - (y + 0.44) * 0.5) * 60, 0, 1) * (y > -0.56) * (y < -0.4)
    sx = 0.06 * np.sin(y * 9)
    string = np.clip((0.022 - np.abs(x - sx)) * 60, 0, 1) * (y < -0.5) * (y > -0.98)
    shade = 0.62 + 0.38 * np.clip(1 - r, 0, 1) ** 0.5
    shine = np.exp(-(((x + 0.2) / 0.1) ** 2 + ((y - 0.5) / 0.15) ** 2)) * 0.7
    col = np.dstack([np.clip(shade + shine, 0, 1)] * 3)
    col = np.where(string[..., None] > body[..., None], 0.85, col)
    a = np.maximum(np.maximum(body, knot), string * 0.8)
    save_rgba("balloon.tga", np.dstack([col, a]))


def comet():
    """128x128: a shooting star heading right: a bright head with a tail
    thinning out behind it, white. Inside the middle circle, so it turns."""
    w = h = 128
    x, y = grid(w, h)
    hx = 0.6
    head = np.exp(-(((x - hx) ** 2 + y ** 2) / 0.004))
    glow = np.exp(-(((x - hx) ** 2 + y ** 2) / 0.03)) * 0.5
    t = np.clip((hx - x) / 1.45, 0, 1)                  # 0 at the head, 1 at the end
    width = 0.05 * (1 - t) + 0.004
    tail = np.exp(-(y / width) ** 2) * (1 - t) ** 1.6 * (x < hx) * (x > hx - 1.45)
    spikes = (np.exp(-((y / 0.012) ** 2 + ((x - hx) / 0.14) ** 2)) + np.exp(-((((x - hx) / 0.012) ** 2 + (y / 0.14) ** 2)))) * 0.6
    save_alpha("comet.tga", np.clip(head + glow + tail + spikes, 0, 1), w, h)


def bolt():
    """128x128: four lightning bolts side by side (32 px each), from the top
    to the bottom, each with a branch: a white core in a soft glow."""
    rng = np.random.default_rng(7)
    w = h = 128
    x, y = grid(w, h)
    a = np.zeros_like(x)
    for c in range(4):
        cx0 = -0.75 + c * 0.5
        lx = (x - cx0) * 4                              # the cell's own -1..1
        pts = [(0.0, 1.0)]
        for k in range(1, 9):
            pts.append((float(np.clip(pts[-1][0] + rng.uniform(-0.45, 0.45), -0.55, 0.55)), 1 - k * 0.25))
        d = np.full_like(x, 9.0)
        for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
            d = np.minimum(d, _seg(lx, y, x0, y0, x1, y1) / 4)
        bk = 3 + c % 3
        bx, by = pts[bk]
        ex = float(np.clip(bx + rng.choice([-1, 1]) * 0.5, -0.8, 0.8))
        db = np.minimum(_seg(lx, y, bx, by, ex, by - 0.35), _seg(lx, y, ex, by - 0.35, ex * 0.9, by - 0.6)) / 4
        cell = (np.abs(x - cx0) < 0.25)
        core = np.clip((0.012 - d) * 400, 0, 1) + np.clip((0.007 - db) * 400, 0, 1) * 0.8
        halo = np.exp(-(d / 0.04) ** 2) * 0.45 + np.exp(-(db / 0.03) ** 2) * 0.25
        a = np.maximum(a, np.clip(core + halo, 0, 1) * cell)
    save_alpha("bolt.tga", a, w, h)


def lantern():
    """64x64: a glowing paper lantern (drawn with ADD in the game): a warm
    body with ribs, dark caps, a halo."""
    w = h = 64
    x, y = grid(w, h)
    r = np.sqrt((x / 0.42) ** 2 + (y / 0.5) ** 2)
    body = np.clip((1 - r) * 15, 0, 1)
    ribs = 0.8 + 0.2 * np.cos(y * 22)
    core = np.clip(1 - r, 0, 1) ** 0.4
    col = np.array([1, 0.55, 0.15])[None, None, :] * (ribs * (0.45 + 0.75 * core))[..., None]
    col = col + np.array([1, 0.85, 0.5])[None, None, :] * (np.exp(-(x ** 2 + y ** 2) / 0.04) * 0.6)[..., None]
    halo = np.exp(-(x ** 2 + y ** 2) / 0.35) * 0.35
    col = col * body[..., None] + np.array([1, 0.5, 0.15])[None, None, :] * (halo * (1 - body))[..., None]
    caps = ((np.abs(y) > 0.45) & (np.abs(y) < 0.55) & (np.abs(x) < 0.18))
    col = np.where(caps[..., None], 0, col)
    save_rgba("lantern.tga", np.dstack([np.clip(col, 0, 1), np.ones_like(x)]))


# The war banner: 1024x256, drawn for 640x160 px in the game. The cloth is
# BANNER_W x BANNER_H at (20, 6), its edges waving; fringe below it.
BANNER_W, BANNER_H = 600, 130


def banner():
    from PIL import ImageDraw, ImageFilter
    K = 3.2                                    # drawn at twice 1024 / 640
    CW, CH = 640, 160
    l0, t0, W, H = 20, 6, BANNER_W, BANNER_H
    cx = l0 + W / 2
    def P(v): return int(round(v * K))
    def wave(x):
        return 3.5 * math.sin((x - l0) / W * math.pi * 3 + 0.4)
    def shape(i=0):
        n = 30
        l, r = l0 + i * 1.6, l0 + W - i * 1.6
        pts = [(x, t0 + i + wave(x)) for x in np.linspace(l, r, 41)]
        pts.append((r - n + i * 0.4, t0 + H / 2 + wave(r)))
        pts += [(x, t0 + H - i + wave(x)) for x in np.linspace(r, l, 41)]
        pts.append((l + n - i * 0.4, t0 + H / 2 + wave(l)))
        return [(P(x), P(y)) for x, y in pts]
    size = (P(CW), P(CH))
    outer = Image.new("L", size, 0); ImageDraw.Draw(outer).polygon(shape(), fill=255)
    inner = Image.new("L", size, 0); ImageDraw.Draw(inner).polygon(shape(10), fill=255)
    A = np.asarray(outer, float) / 255
    I = np.asarray(inner, float) / 255
    hgt, wid = A.shape
    yy, xx = np.mgrid[0:hgt, 0:wid]
    X = (xx / K - l0) / W
    Y = (yy / K - t0) / H
    rng = np.random.default_rng(4)
    fine = np.asarray(Image.fromarray((rng.random((hgt, wid)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), float) / 255
    weave = 0.5 + 0.5 * np.sin(xx * 0.95) * np.sin(yy * 0.95)
    folds = 0.8 + 0.2 * np.cos(X * math.pi * 6 + 0.4 + math.pi / 2) * (0.7 + 0.3 * np.sin(X * 3.1))
    light = 0.75 + 0.35 * np.exp(-((X - 0.5) / 0.35) ** 2) * (1 - 0.4 * Y)
    cloth = np.array([0.1, 0.24, 0.5])[None, None, :] * (folds * light * (0.88 + 0.12 * weave) * (0.9 + 0.2 * fine))[..., None]
    # damask at both ends, faint gold
    dm = damask(200, 100)
    dmi = Image.fromarray((dm * 255).astype(np.uint8)).resize((P(200), P(100)), Image.LANCZOS)
    pat = Image.new("L", size, 0)
    for ex in (l0 + 30, l0 + W - 230):
        pat.paste(dmi, (P(ex), P(t0 + 12)))
    pat = np.asarray(pat, float)[..., None] / 255 * I[..., None]
    cloth = cloth * (1 - 0.16 * pat) + np.array([0.78, 0.62, 0.3]) * 0.16 * pat
    gold = bevel(A, 6, [0.85, 0.64, 0.25], 1.6) * bevel(I, 5, [1, 1, 1], -1.0) * (0.85 + 0.25 * fine[..., None])
    img = np.zeros((hgt, wid, 4))
    img[..., :3] = cloth * I[..., None] + gold * (1 - I[..., None])
    img[..., 3] = A
    out = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGBA")
    # a stitched gold line inside the trim
    st = ImageDraw.Draw(out)
    pts = shape(14) + [shape(14)[0]]
    for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / P(6)))
        for k in range(0, n, 2):
            a0, a1 = k / n, (k + 1) / n
            st.line([(x0 + (x1 - x0) * a0, y0 + (y1 - y0) * a0), (x0 + (x1 - x0) * a1, y0 + (y1 - y0) * a1)], fill=(215, 170, 80, 205), width=P(1))
    # tassels along the bottom
    fr = Image.new("RGBA", size, (0, 0, 0, 0)); fd = ImageDraw.Draw(fr)
    for x in np.arange(l0 + 12, l0 + W - 10, 9):
        y0 = t0 + H - 4 + wave(x)
        ln = 15 + rng.uniform(-1.5, 1.5)
        for k in range(5):
            dx = (k - 2) * 0.9
            c = (int(195 + rng.uniform(-25, 25)), int(160 + rng.uniform(-20, 20)), int(75 + rng.uniform(-15, 15)), 255)
            fd.line([P(x + dx * 0.4), P(y0 + 4), P(x + dx + rng.uniform(-0.5, 0.5)), P(y0 + ln)], fill=c, width=P(1.2))
        fd.ellipse([P(x - 3), P(y0), P(x + 3), P(y0 + 6)], fill=(225, 185, 90, 255), outline=(90, 60, 15, 255))
    # soft shadows under the fringe and the cloth
    sh = Image.new("RGBA", size, (0, 0, 0, 0))
    m = Image.fromarray(np.maximum(np.asarray(outer), np.asarray(fr.split()[3])))
    sm = Image.new("L", size, 0); sm.paste(m, (P(1), P(3)))
    sh.putalpha(sm.filter(ImageFilter.GaussianBlur(P(2.5))).point(lambda v: int(v * 0.7)))
    final = Image.new("RGBA", size, (0, 0, 0, 0))
    final.alpha_composite(sh); final.alpha_composite(fr); final.alpha_composite(out)
    final.resize((1024, 256), Image.LANCZOS).save(os.path.join(OUT, "banner.tga"))


def refresh():
    """The Rankings page's Refresh arrow: a ring open at the top right, an arrowhead at its end."""
    x, y = grid(32, 32)
    r = np.hypot(x, y)
    ang = np.degrees(np.arctan2(y, x)) % 360          # 0 = right, counter-clockwise
    R, w = 0.6, 0.2
    ring_ = (np.abs(r - R) < w / 2) & ~((ang > 20) & (ang < 80))
    # arrowhead at 80 degrees, pointing clockwise (towards the gap)
    a = math.radians(80)
    cx, cy = R * math.cos(a), R * math.sin(a)
    tx, ty = math.sin(a), -math.cos(a)                 # clockwise tangent
    nx, ny = math.cos(a), math.sin(a)
    u = (x - cx) * tx + (y - cy) * ty                  # along the tangent
    v = (x - cx) * nx + (y - cy) * ny                  # across it
    head = (u >= -0.02) & (u <= 0.36) & (np.abs(v) <= 0.34 * (1 - u / 0.36))
    save_alpha("refresh.tga", (ring_ | head).astype(float), 32, 32)


def stone():
    """The Blizzard look's window background: dark, cloudy stone with faint
    veins, 512 square (drawn 256 wide: twice as sharp) and seamless (the
    game tiles it). Noise made in the frequency domain repeats at the edges
    by itself."""
    rng = np.random.default_rng(1993)
    N = 512
    fy = np.fft.fftfreq(N)[:, None]
    fx = np.fft.fftfreq(N)[None, :]
    f = np.hypot(fx, fy)
    f[0, 0] = 1

    def noise(power, lo=0.0):
        spec = (rng.normal(size=(N, N)) + 1j * rng.normal(size=(N, N))) / f ** power
        spec[f < lo] = 0
        spec[0, 0] = 0
        n = np.real(np.fft.ifft2(spec))
        return (n - n.mean()) / n.std()

    cloud = noise(1.15)                      # broad light and dark patches
    grain = noise(0.35)                      # fine speckle
    warp = noise(1.4)
    veins = np.abs(np.sin(noise(1.25) * 2.2 + warp * 1.6))
    veins = np.clip(1 - veins / 0.22, 0, 1) ** 2   # thin bright cracks
    pits = np.clip(-noise(0.9) - 1.9, 0, 1)        # a few dark pits
    # lit from the top left: the stone's bumps (the slope of a height map)
    h = noise(1.6)
    shade = (np.roll(h, 1, axis=0) - np.roll(h, -1, axis=0)) + (np.roll(h, 1, axis=1) - np.roll(h, -1, axis=1))
    shade = shade / shade.std()
    v = 0.12 + 0.04 * cloud + 0.014 * grain + 0.045 * veins - 0.05 * pits + 0.022 * shade
    v = np.clip(v, 0.02, 0.4)
    rgb = np.stack([v * 1.06, v * 1.0, v * 0.9], axis=-1)
    img = np.zeros((N, N, 4), dtype=np.uint8)
    img[..., :3] = (np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)
    img[..., 3] = 255
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, "stone.tga"))


def portring():
    """The Blizzard look's loot window portrait: a round metal rim (bright
    on its top left, dark on its bottom right), clear inside and out."""
    x, y = grid(128, 128)
    r = np.hypot(x, y)
    outer, inner = 0.97, 0.80
    band = np.clip((outer - r) * 60, 0, 1) * np.clip((r - inner) * 60, 0, 1)
    # light from the top left across the rim; a dark line at each edge
    light = (-x + y) / np.maximum(r, 1e-6) * 0.5 + 0.5
    mid = (outer + inner) / 2
    curve = 1 - np.abs(r - mid) / ((outer - inner) / 2)
    v = 0.28 + 0.42 * light * np.clip(curve, 0, 1) + 0.12 * np.clip(curve, 0, 1)
    edge = np.clip(1 - np.minimum(np.abs(r - outer), np.abs(r - inner)) / 0.02, 0, 1)
    v = v * (1 - 0.7 * edge)
    rgba = np.stack([v * 1.0, v * 0.97, v * 0.9, band], axis=-1)
    save_rgba("portring.tga", rgba)


def inset():
    """The Blizzard look's sunken panels (lists, cards): a darker, finer
    stone than the window's, 256 square (drawn 128 wide: twice as sharp)
    and seamless."""
    rng = np.random.default_rng(2024)
    N = 256
    fy = np.fft.fftfreq(N)[:, None]
    fx = np.fft.fftfreq(N)[None, :]
    f = np.hypot(fx, fy)
    f[0, 0] = 1

    def noise(power):
        spec = (rng.normal(size=(N, N)) + 1j * rng.normal(size=(N, N))) / f ** power
        spec[0, 0] = 0
        n = np.real(np.fft.ifft2(spec))
        return (n - n.mean()) / n.std()

    v = 0.055 + 0.018 * noise(1.2) + 0.012 * noise(0.4)
    v = np.clip(v, 0.01, 0.2)
    rgb = np.stack([v * 1.0, v * 0.98, v * 0.95], axis=-1)
    img = np.zeros((N, N, 4), dtype=np.uint8)
    img[..., :3] = (np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)
    img[..., 3] = 255
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, "inset.tga"))


def metal_profile(d):
    """Brightness across the iron frame's band, d pixels in from its outer
    edge (0..8): a dark outline, a bright bevel, the dark iron, a light
    inner bevel, a shadow inside."""
    v = np.full(d.shape, 0.0)
    v = np.where(d < 1, 0.05, v)
    v = np.where((d >= 1) & (d < 2), 0.72, v)
    v = np.where((d >= 2) & (d < 3), 0.47, v)
    mid = (d >= 3) & (d < 6)
    v = np.where(mid, 0.36 - (d - 3) * 0.04, v)
    v = np.where((d >= 6) & (d < 7), 0.56, v)
    v = np.where((d >= 7) & (d < 8), 0.05, v)
    return v


def metalframe():
    """The Blizzard look's window frame (our own art): an iron band 8 pixels
    wide with a cut corner, drawn as the frame's top-left 16x16 piece at 4
    texels a pixel. The other corners are it mirrored; the edges are its
    straight part (its right quarter, its bottom quarter) stretched."""
    N, K, C = 64, 4.0, 5.0
    s = (np.arange(N * SS) + 0.5) / SS / K          # pixels, 0..16
    x, y = np.meshgrid(s, s)
    d = np.minimum(np.minimum(x, y), (x + y - C) / math.sqrt(2))
    a = ((d >= 0) & (d < 8)).astype(float)
    v = metal_profile(d)
    # the cut corner's bevel a little lighter, as metal catching the light
    diag = (x + y - C) / math.sqrt(2) < np.minimum(x, y)
    v = np.where(diag & (d >= 1) & (d < 3), v + 0.06, v)
    rgba = np.stack([v * 1.0, v * 0.98, v * 0.94, a], axis=-1)
    save_rgba("metalframe.tga", rgba)


def metalknot():
    """Where a bar meets the frame: a small diamond rivet, lit from the
    top left, a dark dot in its middle."""
    x, y = grid(32, 32)
    r = np.abs(x) + np.abs(y)
    a = np.clip((0.86 - r) * 30, 0, 1)
    edge = np.clip(1 - np.abs(r - 0.8) / 0.08, 0, 1)
    light = np.clip(0.5 + (-x + y) * 0.6, 0, 1)
    v = 0.3 + 0.45 * light
    v = v * (1 - 0.8 * edge)
    dot = np.hypot(x, y) < 0.2
    v = np.where(dot, 0.9, v)
    rgba = np.stack([v, v * 0.98, v * 0.94, a], axis=-1)
    save_rgba("metalknot.tga", rgba)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    glow(); star(); rays(); ring(); shine(); confetti(); thumb(); logo(); logo_fire(); flame(); coin(); snowflake(); banner()
    sword(); gem(); sack(); petal(); balloon(); comet(); bolt(); lantern(); refresh(); stone(); portring(); inset(); metalframe(); metalknot()
    print("written to", OUT)
