#!/usr/bin/env python3
"""Before and after stills side by side, one pair to a row, into one PNG.

  tools/contact-sheet.py <before dir> <after dir> <out.png> <still> [<still> ...]

Each <still> is a path relative to both dirs (e.g. kitchen/meals-dark.png).
Every still is scaled to the same width; a row is as tall as its taller one.
Needs Pillow.
"""
import sys

from PIL import Image, ImageDraw

WIDTH = 390
GAP = 16
LABEL = 28


def load(path):
    image = Image.open(path).convert('RGB')
    return image.resize((WIDTH, round(image.height * WIDTH / image.width)))


def main():
    before, after, out, *stills = sys.argv[1:]
    rows = [(s, load(f'{before}/{s}'), load(f'{after}/{s}')) for s in stills]
    height = sum(LABEL + max(b.height, a.height) + GAP for _, b, a in rows)
    sheet = Image.new('RGB', (WIDTH * 2 + GAP * 3, height + GAP), 'white')
    draw = ImageDraw.Draw(sheet)
    y = GAP
    for name, b, a in rows:
        draw.text((GAP, y + 6), f'{name}: before | after', fill='black')
        y += LABEL
        sheet.paste(b, (GAP, y))
        sheet.paste(a, (GAP * 2 + WIDTH, y))
        y += max(b.height, a.height) + GAP
    sheet.save(out)


if __name__ == '__main__':
    main()
