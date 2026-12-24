"""Builds solid_test.ttf: every glyph a full-em block, Latin and Arabic.

The contrast sweep (app/test/a11y/contrast_sweep_test.dart) draws text in it so
`textContrastGuideline` reads the ink itself rather than anti-aliased glyph
edges, on macOS and Linux alike. Flutter's own test font has no Arabic, so
Arabic text fell back to whatever the machine had (nothing on CI).

Run with fontTools 4.x:  python make_solid_font.py  (writes next to this file)
"""
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

UPM = 1000
ASCENT, DESCENT = 800, -200

ranges = [
    (0x21, 0x7E),      # ASCII printable (space handled apart)
    (0xA0, 0x24F),     # Latin-1 supplement, Latin extended A/B
    (0x2010, 0x2027),  # dashes, quotes, bullets, ellipsis
    (0x2030, 0x205E),  # per mille, primes, guillemets…
    (0x20A0, 0x20C0),  # currency
    (0x2190, 0x21FF),  # arrows
    (0x0600, 0x06FF),  # Arabic
    (0x0750, 0x077F),  # Arabic supplement
    (0x08A0, 0x08FF),  # Arabic extended-A
    (0xFB50, 0xFDFF),  # Arabic presentation forms-A
    (0xFE70, 0xFEFF),  # Arabic presentation forms-B
]
# Joiners and marks that take no space of their own.
zero_width = {0x200B, 0x200C, 0x200D, 0x200E, 0x200F, 0x061C, 0xFEFF}

codes = sorted({c for a, b in ranges for c in range(a, b + 1)} - zero_width)

fb = FontBuilder(UPM, isTTF=True)
glyph_order = [".notdef", "space", "zero", "block"]
fb.setupGlyphOrder(glyph_order)
cmap = {0x20: "space", 0x3000: "space"}
cmap.update({c: "zero" for c in zero_width})
cmap.update({c: "block" for c in codes})
fb.setupCharacterMap(cmap)


def box(x0, y0, x1, y1):
    pen = TTGlyphPen(None)
    pen.moveTo((x0, y0)); pen.lineTo((x0, y1)); pen.lineTo((x1, y1)); pen.lineTo((x1, y0)); pen.closePath()
    return pen.glyph()


empty = TTGlyphPen(None).glyph()
fb.setupGlyf({".notdef": box(0, DESCENT, UPM, ASCENT), "space": empty, "zero": empty,
              "block": box(0, DESCENT, UPM, ASCENT)})
fb.setupHorizontalMetrics({".notdef": (UPM, 0), "space": (UPM, 0), "zero": (0, 0), "block": (UPM, 0)})
fb.setupHorizontalHeader(ascent=ASCENT, descent=DESCENT)
fb.setupNameTable({"familyName": "SolidTest", "styleName": "Regular"})
fb.setupOS2(sTypoAscender=ASCENT, sTypoDescender=DESCENT, usWinAscent=ASCENT, usWinDescent=-DESCENT)
fb.setupPost()
fb.save(str(Path(__file__).with_name("solid_test.ttf")))
