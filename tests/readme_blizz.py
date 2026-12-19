"""Draws the Blizzard look's screens for the README, as tests/readme_draw.py
does for the Modern look.

The game's own textures (its buttons, tabs, slots, bars) aren't ours to copy,
so each is drawn as a plain stand-in of the same size and colour: a red
button, a grey tab, a dark slot. The sample's names are swapped for made-up
ones. Dump the screens with LAYOUT_THEME=blizzard (no LAYOUT_GAMEART: the
addon's own drawing of the frame and stone).
Usage: python3 tests/readme_blizz.py DUMPDIR OUTDIR screen [screen ...]
"""
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import readme_draw as R  # noqa: E402

# the sample guild's names (tests/layout.lua) -> made-up ones
NAMES = {
    "Ironshield": "Stoneward", "Alice": "Elowen", "Arameoss": "Brightmane", "Benji": "Corvin",
    "Azoran": "Thornel", "Lagodass": "Mirabel", "Toomato": "Quillon", "Flashheal": "Dawnsong",
    "Holeecow": "Hollowmere", "Zeno": "Varek", "Berenar": "Ashlyn", "Guenhyvvar": "Wildbrook",
    "Seltis": "Kestrin", "Lirownz": "Mossfang", "Bazouka": "Embergale", "Alphaq": "Oakhart",
}


def piece(row):
    # which part of a texture cut in three: left, middle, right or whole
    tc = row[8] if len(row) > 8 else ""
    if not tc:
        return "whole"
    v = [float(x) for x in tc.split(",")]
    if len(v) < 4:
        return "whole"
    if v[0] <= 0.01 and v[1] < 0.5:
        return "left"
    if v[1] >= 0.99 and v[0] > 0.5:
        return "right"
    if v[0] <= 0.01 and v[1] >= 0.99:
        return "whole"
    return "mid"


def vgrad(img, box, top, bot):
    x0, y0, x1, y1 = (int(round(v)) for v in box)
    h = max(1, y1 - y0)
    d = R.ImageDraw.Draw(img, "RGBA")
    for i in range(h):
        f = i / max(1, h - 1)
        d.line((x0, y0 + i, x1 - 1, y0 + i), fill=tuple(int(top[k] * (1 - f) + bot[k] * f) for k in range(4)))


def edges(d, box, part, col, top=True, bottom=True):
    x0, y0, x1, y1 = box
    if top:
        d.line((x0, y0, x1, y0), fill=col)
    if bottom:
        d.line((x0, y1 - 1, x1, y1 - 1), fill=col)
    if part in ("left", "whole"):
        d.line((x0, y0, x0, y1 - 1), fill=col)
    if part in ("right", "whole"):
        d.line((x1 - 1, y0, x1 - 1, y1 - 1), fill=col)


def standin(d, img, tex, c, box, row):
    name = tex.split("\\")[-1]
    x0, y0, x1, y1 = box
    part = piece(row)
    low = name.lower()
    if "highlight" in low or "hilight" in low or "spark" in low or "dragon" in low:
        # (hover glows; the dragon is the game's art)
        if name == "UI-QuestLogTitleHighlight":
            vgrad(img, box, (255, 209, 0, 150), (150, 110, 0, 90))
        return True
    if name.startswith("UI-Panel-Button"):
        # the red button: the top 69% of the art, cut in three
        h = (y1 - y0) * 0.69
        b = (x0, y0, x1, y0 + h)
        vgrad(img, b, (170, 20, 10, 255), (90, 6, 4, 255))
        edges(d, b, part, (205, 160, 60, 255))
        return True
    if name == "UI-StatusBar":
        col = c or (255, 209, 0, 255)
        vgrad(img, box, tuple(min(255, int(v * 1.15)) for v in col[:3]) + (255,), tuple(int(v * 0.6) for v in col[:3]) + (255,))
        return True
    if "Tab" in name and "Column" not in name:
        # the game's tabs: grey stone, the picked one lighter and open at the bottom
        active = "-Active" in name or "ActiveTab" in name and "InActive" not in name
        top = 0.25 if "Character" in name else 0.45
        b = (x0, y0 + (y1 - y0) * top, x1, y1 - (y1 - y0) * (0.25 if "Character" in name else 0.0))
        vgrad(img, b, (78, 72, 64, 255) if active else (44, 40, 36, 255), (40, 36, 32, 255) if active else (24, 22, 20, 255))
        edges(d, b, part, (150, 150, 150, 255) if active else (95, 95, 95, 255), bottom=not active)
        return True
    if name == "WhoFrame-ColumnTabs":
        vgrad(img, box, (52, 48, 44, 255), (18, 17, 16, 255))
        edges(d, box, part, (110, 110, 110, 255))
        return True
    if name == "UI-Quickslot2":
        # an action slot (64 for a 36 icon): the dark square round the icon
        w = x1 - x0
        i = w * 0.2
        d.rectangle((x0 + i - 2, y0 + i - 2, x1 - i + 1, y1 - i + 1), fill=(10, 10, 10, 255), outline=(110, 110, 110, 255))
        return True
    if name == "UI-AuctionFrame-FilterBg":
        vgrad(img, box, (60, 56, 50, 235), (30, 28, 25, 235))
        edges(d, box, "whole", (100, 96, 90, 255))
        return True
    if name.startswith("UI-CheckBox"):
        w = x1 - x0
        i = w * 0.2
        d.rectangle((x0 + i, y0 + i, x1 - i, y1 - i), fill=(12, 12, 12, 255), outline=(150, 150, 150, 255))
        return True
    if name in ("CharacterCreate-LabelFrame", "UI-QuestItemNameFrame"):
        h = y1 - y0
        k = 0.3 if name == "CharacterCreate-LabelFrame" else 0.18
        b = (x0, y0 + h * k, x1, y1 - h * k)
        vgrad(img, b, (34, 32, 30, 255), (14, 13, 12, 255))
        edges(d, b, part, (120, 120, 120, 255))
        return True
    if name == "UI-Character-Skills-BarBorder":
        d.rounded_rectangle((x0, y0 + 2, x1 - 1, y1 - 3), 4, outline=(170, 170, 170, 255), width=2)
        return True
    if name.startswith("UI-ChatIcon-Scroll") or name.startswith("UI-ScrollBar"):
        d.ellipse((x0 + 2, y0 + 2, x1 - 3, y1 - 3), fill=(150, 15, 10, 255), outline=(205, 160, 60, 255))
        return True
    if name == "TargetDead":
        f = R.font(R.SYMBOLS, int((y1 - y0) * 0.75))
        d.text(((x0 + x1) / 2, (y0 + y1) / 2), "☠", font=f, fill=(225, 225, 225, 255), anchor="mm")
        return True
    return False


def renamed(path):
    s = open(path, encoding="utf-8").read()
    for a, b in NAMES.items():
        s = s.replace(a, b)
    # the stand-ins first, then the icons, then the texts on top (the game
    # draws a frame's texts over its art; the dump is in frame order)
    lines = s.split("\n")
    head, rest = lines[:1], [l for l in lines[1:] if l]
    icons = [l for l in rest if l.startswith("TEX") and "Interface\\Icons" in l]
    texts = [l for l in rest if l.startswith("TEXT")]
    other = [l for l in rest if l not in icons and not l.startswith("TEXT")]
    s = "\n".join(head + other + icons + texts) + "\n"
    fd, tmp = tempfile.mkstemp(suffix=".txt")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(s)
    return tmp


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    os.makedirs(dst, exist_ok=True)
    R.STANDIN = standin
    for name in sys.argv[3:]:
        tmp = renamed(os.path.join(src, name + ".txt"))
        try:
            print(R.draw(tmp, os.path.join(dst, name + ".png")))
        finally:
            os.remove(tmp)
