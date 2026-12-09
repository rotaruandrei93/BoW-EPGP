"""Draws the dumps tests/layout.lua writes: one PNG per screen.

Frames are drawn with their backdrop colours, textures as their colour (or a
faint outline when they are an image), texts where the game would put them.
Text that would not fit its box is underlined in red: the game would cut it
off with "...". Usage: python3 tests/layout_draw.py DUMPDIR
"""
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

K = 2  # pixels per UI unit
PAD = 10
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
fonts = {}


def font(size):
    size = max(6, int(round(size * K * 0.86)))
    if size not in fonts:
        fonts[size] = ImageFont.truetype(FONT, size)
    return fonts[size]


def color(s, default=None):
    if not s:
        return default
    p = [float(x) for x in s.split(",")]
    return tuple(int(max(0, min(1, v)) * 255) for v in p[:3]) + (int(max(0, min(1, p[3])) * 255),)


def draw(path):
    rows = [l.rstrip("\n").split("\t") for l in open(path, encoding="utf-8")]
    root = rows[0]
    rl, rb, rr, rt = (float(v) for v in root[1:5])
    w, h = int((rr - rl) * K) + 2 * PAD, int((rt - rb) * K) + 2 * PAD
    img = Image.new("RGB", (w, h), (40, 40, 40))
    d = ImageDraw.Draw(img, "RGBA")

    def box(l, b, r, t):
        return ((l - rl) * K + PAD, (rt - t) * K + PAD, (r - rl) * K + PAD, (rt - b) * K + PAD)

    cut = []
    for row in rows[1:]:
        kind = row[0]
        l, b, r, t = (float(v) for v in row[2:6])
        x0, y0, x1, y1 = box(l, b, r, t)
        if x1 < x0 or y1 < y0:
            continue
        if kind == "FRAME":
            bg, border = color(row[7]), color(row[8])
            if bg:
                d.rectangle((x0, y0, x1, y1), fill=bg)
            if border:
                d.rectangle((x0, y0, x1, y1), outline=border[:3] + (255,))
        elif kind == "TEX":
            c = color(row[6])
            tex = row[7] if len(row) > 7 else ""
            if c and (not tex or "WHITE8X8" in tex):
                d.rectangle((x0, y0, x1, y1), fill=c)
            elif tex:
                d.rectangle((x0, y0, x1, y1), outline=(110, 110, 140, 120))
        elif kind == "TEXT":
            just, size, c, tw, txt = row[6], float(row[7]), color(row[8], (255, 210, 0, 255)), float(row[9]), row[10]
            f = font(size)
            bw = x1 - x0
            line_h = size * 1.2 * K
            room = max(1, int((y1 - y0 + 2) // line_h))
            # the game wraps a text that has room for more lines than one
            lines = []
            for para in txt.split("\\n"):
                if room > 1 and bw > 0 and d.textlength(para, font=f) > bw:
                    cur = ""
                    for word in para.split(" "):
                        trial = (cur + " " + word).strip()
                        if cur and d.textlength(trial, font=f) > bw:
                            lines.append(cur)
                            cur = word
                        else:
                            cur = trial
                    lines.append(cur)
                else:
                    lines.append(para)
            ty = (y0 + y1) / 2 - f.size * len(lines) / 2
            for line in lines:
                lw = d.textlength(line, font=f)
                # as wide as the game would make it (the estimate the layout used)
                f2 = f
                if just == "LEFT":
                    tx = x0
                elif just == "RIGHT":
                    tx = x1 - lw
                else:
                    tx = (x0 + x1) / 2 - lw / 2
                d.text((tx, ty), line, font=f2, fill=c[:3] + (255,))
                ty += f.size
            need = 0
            for para in txt.split("\\n"):
                need += max(1, -(-int(len(para) * size * 0.52 * K) // max(1, int(bw))))
            if bw > 0 and ((room == 1 and tw * K > bw + 2 * K) or (room > 1 and need > room)):
                d.line((x0, y1, x1, y1), fill=(255, 40, 40, 255), width=2)
                cut.append(txt)
    out = os.path.splitext(path)[0] + ".png"
    img.save(out)
    return out, cut


if __name__ == "__main__":
    for p in sorted(glob.glob(os.path.join(sys.argv[1], "*.txt"))):
        out, cut = draw(p)
        print(os.path.basename(out), "cut:", len(cut), "|", " / ".join(cut[:6]))
