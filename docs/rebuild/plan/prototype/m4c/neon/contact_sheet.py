#!/usr/bin/env python3
"""Lays Neon's renders out on one sheet: python3 contact_sheet.py <renders dir> <out.png>."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

SCREENS = ["neon-today", "neon-today-logged", "neon-coach", "neon-coach-thread", "neon-needs", "neon-log",
           "neon-log-habit", "neon-flow-page", "neon-habit", "neon-settings", "neon-appearance", "neon-sign-in",
           "neon-moment-saved-a", "neon-moment-saved-b", "neon-push", "neon-place-switch", "neon-ground-b",
           "neon-ground-star"]
MOTION = ["neon-press-flicker", "neon-press-flash", "neon-press-release", "neon-press-dim", "neon-press-reduce-motion",
          "neon-chart"]
SMALL = ["neon-watch-habits", "neon-watch-check-in", "neon-widget-log-small", "neon-widget-next-small",
         "neon-widget-log-medium", "neon-widget-next-medium"]

src, out = Path(sys.argv[1]), Path(sys.argv[2])
def load(name):
    p = src / f"{name}-dark.png"
    return Image.open(p).convert("RGB") if p.exists() else None

screens = [(n, im) for n in SCREENS if (im := load(n))]
small = [(n, im) for n in SMALL if (im := load(n))]
motion = [(n, im) for n in MOTION if (im := load(n))]
cols, cell_w = 6, 402
scale = cell_w / screens[0][1].width
cell_h = int(screens[0][1].height * scale)
pad, label = 24, 28
rows = -(-len(screens) // cols)
small_scale = 1.4 * scale * 2
small_h = max(int(im.height * small_scale / 2) for _, im in small) if small else 0
W = pad + cols * (cell_w + pad)
motion_h = max(int(im.height * cell_w / im.width) for _, im in motion) if motion else 0
H = pad + rows * (cell_h + label + pad) + small_h + label + 2 * pad + (motion_h + label + pad if motion else 0)
sheet = Image.new("RGB", (W, H), (11, 6, 20))
d = ImageDraw.Draw(sheet)
for i, (n, im) in enumerate(screens):
    x = pad + (i % cols) * (cell_w + pad)
    y = pad + (i // cols) * (cell_h + label + pad)
    sheet.paste(im.resize((cell_w, cell_h), Image.LANCZOS), (x, y + label))
    d.text((x, y + 6), n.removeprefix("neon-"), fill=(247, 238, 255))
x, y = pad, pad + rows * (cell_h + label + pad)
for n, im in small:
    w, h = int(im.width * small_scale / 2), int(im.height * small_scale / 2)
    sheet.paste(im.resize((w, h), Image.LANCZOS), (x, y + label))
    d.text((x, y + 6), n.removeprefix("neon-"), fill=(247, 238, 255))
    x += w + pad
x, y = pad, y + small_h + label + 2 * pad
for n, im in motion:
    h = int(im.height * cell_w / im.width)
    sheet.paste(im.resize((cell_w, h), Image.LANCZOS), (x, y + label))
    d.text((x, y + 6), n.removeprefix("neon-"), fill=(247, 238, 255))
    x += cell_w + pad
sheet.save(out)
print(out, sheet.size)
