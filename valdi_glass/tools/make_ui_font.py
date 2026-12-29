#!/usr/bin/env python3
"""Makes tools/materials/NotoSansSC-UI.otf hold every character the app and the kit are written with.

The tools draw with it. The page has no Chinese font of its own: the browser draws those characters.

    python3 tools/make_ui_font.py --check            says which characters it does not have
    python3 tools/make_ui_font.py <NotoSansCJKsc-VF.otf>
                                                     makes the font again: what it holds and those

Needs fontTools. The source is Sans/Variable/OTF/NotoSansCJKsc-VF.otf of notofonts/noto-cjk, tag
Sans2.004 (SIL Open Font License 1.1).
"""
import re
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parent.parent
UI_FONT = ROOT / "tools/materials/NotoSansSC-UI.otf"
SOURCES = [ROOT / "valdi_tsx_app/src", ROOT / "glass_kit/src"]
# The app draws from regular to black.
WEIGHTS = (400, 400, 900)
FEATURES = ["ccmp", "liga", "locl", "kern"]


def written() -> set[int]:
    """Every character from the CJK blocks in the sources, outside comments."""
    found: set[int] = set()
    for file in (f for folder in SOURCES for f in folder.rglob("*.ts*")):
        text = re.sub(r"/\*.*?\*/|(?<!:)//[^\n]*", "", file.read_text(encoding="utf8"), flags=re.S)
        found.update(ord(c) for c in text if 0x2E80 <= ord(c) <= 0xFFEF and not 0xD800 <= ord(c) <= 0xF8FF)
    return found


def held(font: Path) -> set[int]:
    return set(TTFont(font).getBestCmap())


def make(source: Path) -> None:
    options = subset.Options(layout_features=FEATURES, name_IDs=[1, 2, 3, 4, 5, 6], notdef_outline=True)
    font = subset.load_font(str(source), options)
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=held(UI_FONT) | written())
    subsetter.subset(font)
    font = instancer.instantiateVariableFont(font, {"wght": WEIGHTS})
    names = font["name"]
    for name_id, text in {1: "Noto Sans CJK SC", 2: "Regular", 4: "Noto Sans CJK SC Regular", 6: "NotoSansCJKSC-Regular"}.items():
        names.setName(text, name_id, 3, 1, 0x409)
    font.save(UI_FONT)
    print(f"{UI_FONT.relative_to(ROOT)}: {len(held(UI_FONT))} characters, {UI_FONT.stat().st_size // 1024} KiB")


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    if sys.argv[1] != "--check":
        make(Path(sys.argv[1]))
    missing = written() - held(UI_FONT)
    print("missing: " + "".join(map(chr, sorted(missing))) if missing else "every character has a glyph")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
