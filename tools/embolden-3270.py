#!/usr/bin/env python3
"""embolden-3270.py <folder of 3270-Regular.ttf>: writes the medium to black cuts of Terminal's face beside it, which
has none of its own. Every outline is grown a side in its own cell, so the weights line up. Needs fonttools and skia-pathops."""
import sys
import pathops
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont


def cut(folder, name, weight, grow):
    font = TTFont(f"{folder}/3270-Regular.ttf")
    glyphs, glyf = font.getGlyphSet(), font["glyf"]
    drawn = {}
    for glyph_name in font.getGlyphOrder():
        path = pathops.Path()
        glyphs[glyph_name].draw(path.getPen(glyphSet=glyphs))
        if not list(path):
            continue
        edge = pathops.Path(path)
        edge.stroke(2 * grow, pathops.LineCap.BUTT_CAP, pathops.LineJoin.MITER_JOIN, 4)
        edge.convertConicsToQuads()
        whole = pathops.op(path, edge, pathops.PathOp.UNION)
        whole.convertConicsToQuads()
        pen = TTGlyphPen(None)
        whole.draw(Cu2QuPen(pen, 1.0, reverse_direction=True))
        drawn[glyph_name] = pen.glyph()
    for glyph_name, glyph in drawn.items():
        glyf[glyph_name] = glyph
        advance, _ = font["hmtx"][glyph_name]
        glyph.recalcBounds(glyf)
        font["hmtx"][glyph_name] = (advance, glyph.xMin)
    for tag in ("cvt ", "fpgm", "prep", "gasp", "FFTM"):
        if tag in font:
            del font[tag]
    for record in font["name"].names:
        new = {2: name, 3: f"IBM 3270 {name}", 4: f"IBM 3270 {name}", 6: f"3270-{name}"}.get(record.nameID)
        if new:
            record.string = new
    font["OS/2"].usWeightClass = weight
    if weight == 700:
        font["OS/2"].fsSelection = (font["OS/2"].fsSelection & ~0x40) | 0x20
        font["head"].macStyle |= 1
    font.save(f"{folder}/3270-{name}.ttf")


for name, weight, grow in [("Medium", 500, 18), ("SemiBold", 600, 32), ("Bold", 700, 48), ("Black", 900, 64)]:
    cut(sys.argv[1], name, weight, grow)
