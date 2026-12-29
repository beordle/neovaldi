#!/usr/bin/env python3
"""Tells web/fonts/Inter.ttf how far apart its letters are to be set at each size.

Text is easier to read with more room between the letters the smaller it is, and looks even with
less of it the larger it is. The systems' own fonts carry such a table (`trak`), which the shaper
applies by the size in points; Inter has none.

    python3 tools/set_tracking.py            writes the table into the font
    python3 tools/set_tracking.py --check    says whether the font has it

Needs fontTools.
"""
import sys
from pathlib import Path

from fontTools.ttLib import TTFont, newTable
from fontTools.ttLib.tables._t_r_a_k import TrackData, TrackTableEntry

FONT = Path(__file__).resolve().parent.parent / "web/fonts/Inter.ttf"
# Points added after each letter, by the size in points: what Apple publishes for its system font
# in the Human Interface Guidelines, Typography.
TRACKING = {
    6: 0.24, 7: 0.23, 8: 0.21, 9: 0.17, 10: 0.12, 11: 0.06, 12: 0.0, 13: -0.08, 14: -0.15, 15: -0.23,
    16: -0.31, 17: -0.43, 18: -0.44, 19: -0.45, 20: -0.45, 21: -0.36, 22: -0.26, 23: -0.10, 24: 0.07,
    25: 0.15, 26: 0.22, 27: 0.29, 28: 0.38, 30: 0.40, 34: 0.40, 36: 0.37, 40: 0.37, 44: 0.37, 48: 0.35,
    52: 0.33, 56: 0.30, 60: 0.26, 64: 0.22, 68: 0.17, 72: 0.14, 76: 0.07, 80: 0.0,
}


def values(font: TTFont) -> dict[float, int]:
    """In the font's units, by the size in points."""
    return {float(size): round(points / size * font["head"].unitsPerEm) for size, points in TRACKING.items()}


def held(font: TTFont) -> dict[float, int] | None:
    return dict(font["trak"].horizData[0.0]) if "trak" in font else None


def tracking(font: TTFont):
    name = font["name"].addMultilingualName({"en": "Normal"}, ttFont=font, mac=False, minNameID=256)
    table = newTable("trak")
    table.version, table.format = 1.0, 0
    table.horizData = TrackData({0.0: TrackTableEntry(values(font), nameIndex=name)})
    table.vertData = TrackData()
    return table


def main() -> int:
    font = TTFont(FONT)
    if sys.argv[1:] == ["--check"]:
        has = held(font) == values(font)
        print("the font has the table" if has else "the font lacks the table: run tools/set_tracking.py")
        return 0 if has else 1
    font["trak"] = tracking(font)
    font.save(FONT)
    print(f"{FONT.name}: tracking for {len(TRACKING)} sizes, {FONT.stat().st_size // 1024} KiB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
