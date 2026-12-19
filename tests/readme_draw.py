"""Draws the screens tests/layout.lua dumps as clean pictures for the README.

Like tests/layout_draw.py, but for showing off rather than checking: texts in
their real colours (colour codes included) with the game's text shadow,
BoW-EPGP's own textures drawn in, a coloured stand-in with a symbol for each
game icon (the game's own icons aren't ours to copy), rounded corners and a
drop shadow, and no red "would be cut" marks.
Usage: python3 tests/readme_draw.py DUMPDIR OUTDIR [screen ...]
"""
import colorsys
import glob
import hashlib
import os
import re
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
K = 2  # pixels per UI unit
MARGIN = 28
FONT = "/usr/share/fonts/opentype/inter/Inter-Medium.otf"
FONT_BOLD = "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf"
SYMBOLS = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
_fonts = {}


def font(path, size):
    key = (path, size)
    if key not in _fonts:
        _fonts[key] = ImageFont.truetype(path, size)
    return _fonts[key]


def rgba(s, default=None):
    if not s:
        return default
    p = [float(x) for x in s.split(",")]
    return tuple(int(max(0, min(1, v)) * 255) for v in p[:4])


# the game fonts' own colours
def font_colour(obj):
    if "Highlight" in obj:
        return (255, 255, 255, 255)
    if "Disable" in obj:
        return (128, 128, 128, 255)
    if "Red" in obj:
        return (255, 32, 32, 255)
    if "Green" in obj:
        return (32, 255, 32, 255)
    return (255, 209, 0, 255)


# "|cffRRGGBBtext|r" into (colour, text) runs
def runs(raw, base):
    raw = re.sub(r"\|H.-?\|h", "", raw)
    raw = re.sub(r"\|H[^|]*\|h", "", raw)
    raw = raw.replace("|h", "")
    raw = re.sub(r"\|T[^|]*\|t", "  ", raw)
    out, stack, pos = [], [base], 0
    for m in re.finditer(r"\|c([0-9a-fA-F]{8})|\|r", raw):
        if m.start() > pos:
            out.append((stack[-1], raw[pos:m.start()]))
        if m.group(1):
            h = m.group(1)
            stack.append((int(h[2:4], 16), int(h[4:6], 16), int(h[6:8], 16), 255))
        elif len(stack) > 1:
            stack.pop()
        pos = m.end()
    if pos < len(raw):
        out.append((stack[-1], raw[pos:]))
    return out


# a stand-in for a game icon: a tile in a colour of its kind, with a symbol
ICONS = [
    ("Crown", "♛", 45), ("GuildTabard", "⚑", 215), ("BannerPVP", "⚑", 0),
    ("Wrench", "⚒", 200), ("Gear", "⚙", 200), ("Coin", "◉", 48),
    ("Book", "✐", 30), ("Note", "✐", 30), ("Letter", "✉", 30), ("Scroll", "✉", 35),
    ("Bag", "▣", 25), ("PocketWatch", "◷", 175), ("TimeStop", "◷", 175),
    ("BorrowedTime", "◷", 190), ("QuestionMark", "?", 230), ("Key", "⚷", 45),
    ("BlackSmithing", "⚒", 20), ("Holy", "✦", 50), ("Head_Dragon", "☠", 355),
    ("Sword", "⚔", 210), ("ThrowingKnife", "⚔", 210), ("BackStab", "⚔", 60),
    ("Staff", "⚚", 270), ("Ticket_Darkmoon", "★", 290), ("Shadow", "☾", 275),
    ("Nature", "❦", 110), ("Frost", "❄", 195), ("Arcane", "✧", 300),
    ("Warrior", "⚔", 25), ("Mount", "♘", 35), ("Bear", "⚉", 30), ("Pelt", "⚉", 30),
    ("Druid", "❦", 25), ("Hunter", "➶", 90),
    ("Chest", "♜", 280), ("Pants", "♜", 280), ("Ore", "◆", 25), ("Shard", "◈", 285),
    ("Potion", "⚗", 0), ("Fabric", "▦", 40), ("StoneTablet", "▬", 160),
    ("Ingot", "▬", 200), ("ArmorKit", "▣", 30), ("Essence", "✧", 290), ("Stone", "◆", 210),
    ("Food", "♨", 20), ("Drink", "⚗", 140),
]


def icon_tile(path, w, h):
    name = path.split("\\")[-1]
    glyph, hue = "✦", int(hashlib.md5(name.encode()).hexdigest()[:4], 16) % 360
    for key, g, hu in ICONS:
        if key.lower() in name.lower():
            glyph, hue = g, hu
            break
    for col, hu in (("Green", 120), ("Black", 260), ("Bronze", 35), ("Blue", 215), ("Red", 0)):
        if name.endswith(col):
            hue = hu
    tile = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    top = colorsys.hsv_to_rgb(hue / 360, 0.55, 0.62)
    bot = colorsys.hsv_to_rgb(hue / 360, 0.75, 0.22)
    grad = Image.new("RGBA", (1, h))
    for y in range(h):
        f = y / max(1, h - 1)
        grad.putpixel((0, y), tuple(int((top[i] * (1 - f) + bot[i] * f) * 255) for i in range(3)) + (255,))
    grad = grad.resize((w, h))
    mask = Image.new("L", (w, h), 0)
    r = max(2, min(w, h) // 7)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), r, fill=255)
    tile.paste(grad, (0, 0), mask)
    d = ImageDraw.Draw(tile)
    d.rounded_rectangle((0, 0, w - 1, h - 1), r, outline=(0, 0, 0, 200), width=max(1, w // 24))
    d.line((r, 1, w - r, 1), fill=(255, 255, 255, 70), width=1)
    if min(w, h) >= 14:
        f = font(SYMBOLS, max(8, int(min(w, h) * 0.6)))
        bb = d.textbbox((0, 0), glyph, font=f)
        x, y = (w - (bb[2] - bb[0])) / 2 - bb[0], (h - (bb[3] - bb[1])) / 2 - bb[1]
        d.text((x + 1, y + 1), glyph, font=f, fill=(0, 0, 0, 150))
        d.text((x, y), glyph, font=f, fill=(255, 250, 235, 235))
    return tile


_tex = {}
# a hook drawing stand-ins for the game's own textures (None: they're left out)
STANDIN = None


def own_texture(path, w, h, tint):
    name = path.split("\\")[-1]
    f = os.path.join(ROOT, "Textures", name + ".tga")
    if not os.path.exists(f):
        return None
    if name not in _tex:
        _tex[name] = Image.open(f).convert("RGBA")
    im = _tex[name].resize((max(1, w), max(1, h)), Image.LANCZOS)
    if tint:
        r, g, b, a = im.split()
        r = r.point(lambda v: v * tint[0] // 255)
        g = g.point(lambda v: v * tint[1] // 255)
        b = b.point(lambda v: v * tint[2] // 255)
        a = a.point(lambda v: v * tint[3] // 255)
        im = Image.merge("RGBA", (r, g, b, a))
    return im


def draw(path, out):
    rows = [l.rstrip("\n").split("\t") for l in open(path, encoding="utf-8")]
    rl, rb, rr, rt = (float(v) for v in rows[0][1:5])
    w, h = int((rr - rl) * K), int((rt - rb) * K)
    # opaque, so see-through fills blend over what is under them
    img = Image.new("RGB", (w, h), (8, 8, 10))
    d = ImageDraw.Draw(img, "RGBA")

    def box(l, b, r, t):
        return ((l - rl) * K, (rt - t) * K, (r - rl) * K, (rt - b) * K)

    for row in rows[1:]:
        kind = row[0]
        l, b, r, t = (float(v) for v in row[2:6])
        x0, y0, x1, y1 = box(l, b, r, t)
        if x1 <= x0 or y1 <= y0:
            continue
        if kind == "FRAME":
            bg, border = rgba(row[7]), rgba(row[8])
            rounded = len(row) > 10 and row[10] == "1"
            if rounded:
                # (its outline: textures, drawn after it)
                if bg:
                    d.rounded_rectangle((x0, y0, x1 - 1, y1 - 1), min(6 * K, (y1 - y0) / 2), fill=bg)
                continue
            if bg:
                d.rectangle((x0, y0, x1, y1), fill=bg)
            if border:
                d.rectangle((x0, y0, x1, y1), outline=border[:3] + (255,))
            # (a check button draws its own tick box: its textures follow)
        elif kind == "TEX":
            c = rgba(row[6])
            tex = row[7] if len(row) > 7 else ""
            iw, ih = int(round(x1 - x0)), int(round(y1 - y0))
            if tex.endswith("roundfill"):
                continue  # (a rounded frame's corners: drawn with the frame)
            if tex.startswith("Interface\\AddOns\\BoW-EPGP\\Textures"):
                im = own_texture(tex, iw, ih, c)
                tc = row[8] if len(row) > 8 else ""
                if im and tc:
                    # the coordinates the addon uses to turn or flip its arrow
                    tcs = [round(float(v), 2) for v in tc.split(",")]
                    if tcs == [0, 1, 1, 1, 0, 0, 1, 0]:
                        im = im.rotate(-90)
                    elif tcs == [1, 0, 0, 0, 1, 1, 0, 1]:
                        im = im.rotate(90)
                    elif tcs == [0, 1, 1, 0]:
                        im = im.transpose(Image.FLIP_TOP_BOTTOM)
                    elif tcs == [1, 0, 0, 1]:
                        im = im.transpose(Image.FLIP_LEFT_RIGHT)
                    elif tcs == [1, 0, 1, 0]:
                        im = im.transpose(Image.ROTATE_180)
                if im:
                    img.paste(im, (int(x0), int(y0)), im)
            elif tex.startswith("Interface\\Icons"):
                if iw > 3 and ih > 3:
                    tile = icon_tile(tex, iw, ih)
                    img.paste(tile, (int(x0), int(y0)), tile)
            elif STANDIN and tex and STANDIN(d, img, tex, c, (x0, y0, x1, y1), row):
                pass  # (a stand-in for a game texture: tests/readme_blizz.py)
            elif c and (not tex or "WHITE8X8" in tex):
                d.rectangle((x0, y0, x1, y1), fill=c)
        elif kind == "TEXT":
            just, size = row[6], float(row[7])
            obj = row[11] if len(row) > 11 else ""
            raw = row[12] if len(row) > 12 else row[10]
            base = rgba(row[8]) or font_colour(obj)
            base = base[:3] + (255,)
            px = max(7, int(round(size * K * 0.84)))
            big = "Large" in obj or "Huge" in obj or size >= 14
            f = font(FONT_BOLD if big else FONT, px)
            bw = x1 - x0
            line_h = size * 1.2 * K
            room = max(1, int((y1 - y0 + 2) // line_h))
            paras = [runs(p, base) for p in raw.split("\\n")]
            # wrap by words where the game would
            lines = []
            for para in paras:
                plain = "".join(t for _, t in para)
                if room > 1 and bw > 0 and d.textlength(plain, font=f) > bw:
                    cur, curw = [], 0
                    for col, text in para:
                        for word in re.split(r"(\s+)", text):
                            if not word:
                                continue
                            ww = d.textlength(word, font=f)
                            if cur and curw + ww > bw and not word.isspace():
                                lines.append(cur)
                                cur, curw = [], 0
                            if word.isspace() and not cur:
                                continue
                            cur.append((col, word))
                            curw += ww
                    lines.append(cur)
                else:
                    lines.append(para)
            lines = lines[:room] if room > 1 else lines[:1]
            ty = (y0 + y1) / 2 - px * 1.15 * len(lines) / 2
            for ln in lines:
                lw = sum(d.textlength(t, font=f) for _, t in ln)
                # too long for its box: smaller, as the addon does
                ff = f
                if bw > 0 and lw > bw + 1 and len(lines) == 1:
                    ff = font(FONT_BOLD if big else FONT, max(7, int(px * max(0.75, bw / lw))))
                    lw = sum(d.textlength(t, font=ff) for _, t in ln)
                if just == "LEFT":
                    tx = x0
                elif just == "RIGHT":
                    tx = x1 - lw
                else:
                    tx = (x0 + x1) / 2 - lw / 2
                for col, text in ln:
                    d.text((tx + 1, ty + 1), text, font=ff, fill=(0, 0, 0, 200))
                    d.text((tx, ty), text, font=ff, fill=col)
                    tx += d.textlength(text, font=ff)
                ty += px * 1.15
    # rounded corners, a drop shadow, on a dark backdrop
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), 10, fill=255)
    img = img.convert("RGBA")
    img.putalpha(mask)
    W, H = w + 2 * MARGIN, h + 2 * MARGIN
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((MARGIN, MARGIN + 6, MARGIN + w, MARGIN + h + 6), 12, fill=(0, 0, 0, 190))
    shadow = shadow.filter(ImageFilter.GaussianBlur(12))
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(img, (MARGIN, MARGIN))
    canvas.save(out, optimize=True)
    return out


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    os.makedirs(dst, exist_ok=True)
    want = set(sys.argv[3:])
    for p in sorted(glob.glob(os.path.join(src, "*.txt"))):
        name = os.path.splitext(os.path.basename(p))[0]
        if want and name not in want:
            continue
        print(draw(p, os.path.join(dst, name + ".png")))
