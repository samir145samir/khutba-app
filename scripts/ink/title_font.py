"""Makes App/Resources/Ink/InkTitle.ttf from InstrumentSans.ttf.

Titles of the design stand closer (1.06 of their size) than the font's own line
height (1.22), and SwiftUI cannot set lines closer than the font asks for. So the
titles have their own copy with lower lines. The letters are unchanged. The font's
licence (OFL 1.1, no reserved name) allows it.

    python3 scripts/ink/title_font.py     (needs fonttools)
"""
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

here = Path(__file__).resolve().parents[2] / "App/Resources/Ink"
font = instancer.instantiateVariableFont(TTFont(here / "InstrumentSans.ttf"), {"wdth": None})
up, down = 820, 240
font["hhea"].ascent, font["hhea"].descent, font["hhea"].lineGap = up, -down, 0
os2 = font["OS/2"]
os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = up, -down, 0
os2.usWinAscent, os2.usWinDescent = 970, 250
names = {1: "Ink Title", 3: "InkTitle-Regular", 4: "Ink Title", 6: "InkTitle-Regular", 16: "Ink Title", 25: "InkTitle"}
for record in list(font["name"].names):
    if record.nameID in names:
        font["name"].setName(names[record.nameID], record.nameID, record.platformID, record.platEncID, record.langID)
font.save(here / "InkTitle.ttf")
print("InkTitle.ttf", (here / "InkTitle.ttf").stat().st_size)
