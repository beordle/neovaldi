#!/usr/bin/env python3
"""Writes down what the shaper that the engine writes with, and a reader of font files, say of the page's fonts: Tests/CoreTextTests/reference.json,
which the module CoreText is held against. Run it after a change to the fonts.

    pip install uharfbuzz fonttools
    python3 valdi_swiftui/tools/font_reference.py [--more <file>]     with --more, many random texts as well, for a change to the module

A line is [font, weight, size, text, glyphs, clusters, advances, x, y]; an outline is [font, weight, size, glyph, points], with four numbers a curve and
two a line, in the font's units.
"""
import json
import random
import sys
from pathlib import Path

import uharfbuzz as hb
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont

HERE = Path(__file__).resolve().parent.parent
FONTS = HERE.parent / "valdi_glass/web/fonts"
TEXTS = ["GLASS", "AVATAR To. Ty, WAVE", "office affine flow", "a -> b <- c => d != e", "12:30 3x4 (A) @B", "1/2 1\u20442 13\u204472", "Café déjà Ångström", "e\u0301\u0323 x\u0302 q\u0308\u0301",
         "Ελληνικά", "Привет, мир", "\u201cQuote\u201d \u2014 done\u2026", "f(x)=y*2+3", "LLLTTTVVV", "WiFi 6E", "[a] {b} <c>", "Ti\u0302 r.", "0123456789 +- 50%", "-->", "I\u0307 i\u0307 \u0131"]
PLACES = [("Inter", 400, 17), ("Inter", 600, 92), ("Inter", 100, 12), ("Inter", 900, 24.5), ("RobotoMono", 400, 14), ("RobotoMono", 700, 30)]


class Font:
    def __init__(self, name):
        path = FONTS / f"{name}.ttf"
        self.face = hb.Face(hb.Blob.from_file_path(str(path)))
        self.file = TTFont(path)
        self.axes = {axis.axisTag: (axis.minValue, axis.maxValue) for axis in self.file["fvar"].axes}

    def place(self, weight, size):
        wanted = {"wght": weight, "opsz": round(size * 2) / 2}
        return {tag: min(max(wanted[tag], low), high) for tag, (low, high) in self.axes.items()}

    def shape(self, weight, size, text, features=None):
        font = hb.Font(self.face)
        font.set_variations(self.place(weight, size))
        font.ptem = size
        buffer = hb.Buffer()
        buffer.add_str(text)
        buffer.guess_segment_properties()
        hb.shape(font, buffer, features or {})
        # The buffer counts characters, and an app counts in UTF-16.
        starts, at = [], 0
        for letter in text:
            starts.append(at)
            at += len(letter.encode("utf-16-le")) // 2
        infos, places = buffer.glyph_infos, buffer.glyph_positions
        return [[i.codepoint for i in infos], [starts[i.cluster] for i in infos], [p.x_advance for p in places], [p.x_offset for p in places], [p.y_offset for p in places]]

    def outline(self, weight, size, glyph):
        glyphs = self.file.getGlyphSet(location=self.place(weight, size))
        pen = DecomposingRecordingPen(glyphs)
        glyphs[self.file.getGlyphName(glyph)].draw(pen)
        points = []
        for name, args in pen.value:
            if name == "qCurveTo" and args[-1] is None:
                raise SystemExit("a contour without a point on it")
            controls = [args[0]] if name in ("moveTo", "lineTo") else []
            if name == "qCurveTo":
                for index, control in enumerate(args[:-1]):
                    end = args[-1] if index == len(args) - 2 else ((control[0] + args[index + 1][0]) / 2, (control[1] + args[index + 1][1]) / 2)
                    controls += [control, end]
            points.append([round(number, 2) for point in controls for number in point])
        return points


def main():
    fonts = {name: Font(name) for name in ("Inter", "RobotoMono")}
    texts, places, count = TEXTS, PLACES, 8
    if "--more" in sys.argv:
        random.seed(1)
        letters = [chr(c) for c in fonts["Inter"].file.getBestCmap() if c > 0x20]
        usual = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 .,:;-+*/()<>=!?@#&'\"[]{}"
        texts = [text for text in TEXTS] + ["".join(random.choice(usual) for _ in range(20)) for _ in range(400)] + ["".join(random.choice(letters) for _ in range(8)) for _ in range(400)]
        places, count = PLACES[:4], 400
    lines = []
    for name, weight, size in places:
        known = fonts[name].file.getBestCmap()
        lines += [[name, weight, size, text, *fonts[name].shape(weight, size, text)] for text in texts if all(ord(letter) in known for letter in text)]
    outlines = []
    for name, weight, size in places:
        glyphs = sorted({glyph for line in lines if line[0] == name for glyph in line[4]})
        step = max(1, len(glyphs) // count)
        outlines += [[name, weight, size, glyph, fonts[name].outline(weight, size, glyph)] for glyph in glyphs[::step]]
    target = Path(sys.argv[sys.argv.index("--more") + 1]) if "--more" in sys.argv else HERE / "Tests/CoreTextTests/reference.json"
    target.write_text("{\"lines\": [\n" + ",\n".join(json.dumps(line, ensure_ascii=False) for line in lines) + "\n], \"outlines\": [\n" + ",\n".join(json.dumps(one) for one in outlines) + "\n]}\n", encoding="utf-8")
    print(f"{target}: {len(lines)} lines, {len(outlines)} outlines")


if __name__ == "__main__":
    main()
