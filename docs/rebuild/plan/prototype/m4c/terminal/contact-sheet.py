"""Lays Terminal's renders in this folder out as one contact sheet: phone screens, then the Watch and the widgets.

    python3 docs/rebuild/plan/prototype/m4c/terminal/contact-sheet.py
"""
import pathlib
from PIL import Image, ImageDraw, ImageFont

here = pathlib.Path(__file__).parent
shots = sorted(p for p in here.glob("terminal-*-dark.png"))
phone = [p for p in shots if "-watch-" not in p.name and "-widget-" not in p.name]
small = [p for p in shots if p not in phone]

pad, label, cols, width = 24, 28, 6, 402
font = ImageFont.load_default(size=18)


def tile(p, w):
    im = Image.open(p).convert("RGB")
    return im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)


phones = [tile(p, width) for p in phone]
smalls = [tile(p, Image.open(p).width // 2) for p in small]
rows = [phones[i : i + cols] for i in range(0, len(phones), cols)]
row_h = [max(t.height for t in r) + label + pad for r in rows]
small_h = max((t.height for t in smalls), default=0) + label + pad
sheet_w = pad + cols * (width + pad)
small_w = pad + sum(t.width + pad for t in smalls)
sheet = Image.new("RGB", (max(sheet_w, small_w), pad + sum(row_h) + small_h), (16, 16, 16))
draw = ImageDraw.Draw(sheet)

y = pad
names = iter(phone)
for r, h in zip(rows, row_h):
    x = pad
    for t in r:
        sheet.paste(t, (x, y))
        draw.text((x, y + t.height + 4), next(names).stem.removeprefix("terminal-").removesuffix("-dark"), fill=(200, 200, 200), font=font)
        x += width + pad
    y += h
x = pad
for p, t in zip(small, smalls):
    sheet.paste(t, (x, y))
    draw.text((x, y + t.height + 4), p.stem.removeprefix("terminal-").removesuffix("-dark"), fill=(200, 200, 200), font=font)
    x += t.width + pad
sheet.save(here / "contact-sheet.png", optimize=True)
print(here / "contact-sheet.png", sheet.size)
