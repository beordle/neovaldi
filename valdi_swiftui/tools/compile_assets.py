#!/usr/bin/env python3
"""Turns asset catalogs into plain files that an app finds its pictures and colors in at run time.

    compile_assets.py <bundle folder> <catalog.xcassets>... [--swift <file>] [--module]

writes `<bundle folder>/Assets.catalog`: the pictures, the drawings of symbols, and `index.json`, which says what there is under which name. The folder is
the app's own, beside its program, or that of a package's resources (`<package>_<target>.bundle`). Nothing is written when an
option or a catalog is wrong.

`--swift` also writes the names as Xcode makes them for the compiler: `Color.name`, `Image(.name)`, `UIImage(resource: .name)`.
With `--module` they are those of a package, in `Bundle.module`.

What of a catalog a web page cannot show is named on the standard error and left out.
"""
import argparse
import json
import re
import shutil
import struct
import sys
import xml.etree.ElementTree as ElementTree
from pathlib import Path

import symbol_templates

VERSION = 1
FOLDER = "Assets.catalog"
# The devices that a page can be on. Pictures for others would never be shown.
IDIOMS = {"universal": None, "iphone": "phone", "ipad": "pad"}
# What a color of the system is called where it is not simply without its "Color".
SYSTEM_COLORS = {
    "systemRed", "systemOrange", "systemYellow", "systemGreen", "systemMint", "systemTeal", "systemCyan", "systemBlue", "systemIndigo", "systemPurple",
    "systemPink", "systemBrown", "systemGray", "systemGray2", "systemGray3", "systemGray4", "systemGray5", "systemGray6", "label", "secondaryLabel",
    "tertiaryLabel", "quaternaryLabel", "placeholderText", "link", "separator", "opaqueSeparator", "systemBackground", "secondarySystemBackground",
    "tertiarySystemBackground", "systemGroupedBackground", "secondarySystemGroupedBackground", "tertiarySystemGroupedBackground", "systemFill",
    "secondarySystemFill", "tertiarySystemFill", "quaternarySystemFill", "darkText", "lightText",
}
# Members that SwiftUI and UIKit have already: Xcode makes no symbol of such a name either.
TAKEN = {
    "Color": {"red", "orange", "yellow", "green", "mint", "teal", "cyan", "blue", "indigo", "purple", "pink", "brown", "white", "gray", "black", "clear", "primary",
              "secondary"},
    "UIColor": {"black", "darkGray", "lightGray", "white", "gray", "red", "green", "blue", "cyan", "yellow", "magenta", "orange", "purple", "brown", "clear", "tint"}
               | SYSTEM_COLORS,
    "UIImage": {"add", "remove", "actions", "checkmark", "strokedCheckmark"},
}
# Kinds of assets that a page has no use for: the icon of a web app is its page's.
UNSEEN = {".appiconset", ".solidimagestack", ".launchimage"}
# The other kinds that Xcode knows. Any other folder is a group, whatever dots are in its name.
UNSUPPORTED = {
    ".dataset", ".arimageset", ".arobject", ".arresourcegroup", ".brandassets", ".complicationset", ".cubetextureset", ".gcdashboardimage",
    ".gcleaderboard", ".gcleaderboardset", ".iconset", ".imagestack", ".imagestacklayer", ".mipmapset", ".solidimagestacklayer", ".spriteatlas", ".sticker",
    ".stickerpack", ".stickersequence", ".stickersiconset", ".textureset",
}
# How many pixels a browser makes of the units that a drawing may be measured in. Those of a font are of the one that it has without a style.
UNITS = {"": 1, "px": 1, "in": 96, "cm": 96 / 2.54, "mm": 96 / 25.4, "q": 96 / 101.6, "pt": 4 / 3, "pc": 16, "em": 16, "rem": 16, "ex": 8}
KEYWORDS = set("associatedtype class deinit enum extension fileprivate func import init inout internal let open operator private protocol public rethrows static struct "
               "subscript typealias var break case continue default defer do else fallthrough for guard if in repeat return switch where while as catch false is nil self "
               "super throw throws true try Type Protocol Self Any".split())


# After a point these always mean the type itself or its initializer, quoted or not: nobody could write such a symbol.
UNREACHABLE = {"self", "init", "Type", "Protocol"}


class Problems:
    def __init__(self):
        self.lines = []

    def __call__(self, what, why):
        self.lines.append(f"{what}: {why}")


# MARK: Pictures

def picture_size(content):
    """Width and height of a picture as it is shown, or None for a kind of file that a page does not show."""
    if content[:8] == b"\x89PNG\r\n\x1a\n":
        return struct.unpack(">II", content[16:24]) if len(content) >= 24 else None
    if content[:6] in (b"GIF87a", b"GIF89a"):
        return struct.unpack("<HH", content[6:10]) if len(content) >= 10 else None
    if content[:4] == b"RIFF" and content[8:12] == b"WEBP":
        return webp_size(content)
    if content[:2] == b"\xff\xd8":
        return jpeg_size(content)
    return None


def webp_size(content):
    kind = content[12:16]
    if len(content) < 30:
        return None
    if kind == b"VP8X":
        return 1 + int.from_bytes(content[24:27], "little"), 1 + int.from_bytes(content[27:30], "little")
    if kind == b"VP8L":
        bits = int.from_bytes(content[21:25], "little")
        return 1 + (bits & 0x3FFF), 1 + (bits >> 14 & 0x3FFF)
    if kind == b"VP8 ":
        width, height = struct.unpack("<HH", content[26:30])
        return width & 0x3FFF, height & 0x3FFF
    return None


def jpeg_size(content):
    at, turned = 2, False
    while at + 9 <= len(content) and content[at] == 0xFF:
        kind = content[at + 1]
        if kind == 0xFF:
            at += 1
        elif kind == 0x01 or 0xD0 <= kind <= 0xD8:
            at += 2
        elif 0xC0 <= kind <= 0xCF and kind not in (0xC4, 0xC8, 0xCC):
            height, width = struct.unpack(">HH", content[at + 5:at + 9])
            return (height, width) if turned else (width, height)
        elif kind in (0xD9, 0xDA):
            return None
        else:
            length = int.from_bytes(content[at + 2:at + 4], "big")
            if kind == 0xE1:
                turned = is_turned(content[at + 4:at + 2 + length])
            at += 2 + length
    return None


def is_turned(exif):
    """Whether a camera says that its picture is lying on its side."""
    if exif[:6] != b"Exif\0\0" or len(exif) < 16:
        return False
    tiff, order = exif[6:], "little" if exif[6:8] == b"II" else "big"
    at = int.from_bytes(tiff[4:8], order)
    for index in range(int.from_bytes(tiff[at:at + 2], order)):
        entry = tiff[at + 2 + index * 12:at + 14 + index * 12]
        if int.from_bytes(entry[:2], order) == 0x0112:
            return 5 <= int.from_bytes(entry[8:10], order) <= 8
    return False


def svg_size(content):
    """In points, which are the pixels of a page, or None if the drawing does not say it."""
    # What a drawing brings in from elsewhere is no business of a size, and is a way to fill the memory.
    if b"<!ENTITY" in content:
        return None
    try:
        root = ElementTree.fromstring(content)
    except ElementTree.ParseError:
        return None

    def length(text):
        match = re.fullmatch(r"\s*\+?([0-9]+\.?[0-9]*|\.[0-9]+)(e[+-]?[0-9]{1,2})?\s*([a-z]*)\s*", text or "", re.IGNORECASE)
        unit = UNITS.get(match.group(3).lower()) if match else None
        return float(match.group(1) + (match.group(2) or "")) * unit if unit else None

    width, height = length(root.get("width")), length(root.get("height"))
    if not width or not height:
        box = re.split(r"[\s,]+", (root.get("viewBox") or "").strip())
        across, down = (length(box[2]), length(box[3])) if len(box) == 4 else (None, None)
        if not across or not down:
            return None
        # One side that is said gives the other.
        width, height = width or (height * across / down if height else across), height or (width * down / across if width else down)
    return width, height


# MARK: Colors

def component(text):
    """A part of a color as catalogs write it: 0xFF, 255 or 1.000."""
    text = str(text).strip()
    if text.lower().startswith("0x"):
        return int(text, 16) / 255
    if re.fullmatch(r"-?[0-9]+", text):
        return int(text) / 255
    return float(text)


def linear(value):
    size = abs(value)
    return (size / 12.92 if size <= 0.04045 else ((size + 0.055) / 1.055) ** 2.4) * (1 if value >= 0 else -1)


def encoded(value):
    size = abs(value)
    return (size * 12.92 if size <= 0.0031308 else 1.055 * size ** (1 / 2.4) - 0.055) * (1 if value >= 0 else -1)


def in_srgb(color):
    """Red, green, blue and opacity in sRGB, below 0 or above 1 for what is outside of it."""
    parts, space = color["components"], color.get("color-space", "srgb")
    alpha = float(parts.get("alpha", 1))
    if "white" in parts:
        white = component(parts["white"])
        if space == "gray-gamma-22":
            white = encoded(max(white, 0) ** 2.2)
        return [white, white, white, alpha]
    red, green, blue = (component(parts[name]) for name in ("red", "green", "blue"))
    if space == "display-p3":
        r, g, b = linear(red), linear(green), linear(blue)
        red = encoded(1.2249401763 * r - 0.2249401763 * g)
        green = encoded(-0.0420569547 * r + 1.0420569547 * g)
        blue = encoded(-0.0196375546 * r - 0.0786360456 * g + 1.0982736001 * b)
    elif space in ("extended-linear-srgb", "linear-srgb"):
        red, green, blue = encoded(red), encoded(green), encoded(blue)
    elif space not in ("srgb", "extended-srgb"):
        raise ValueError(f"the color space {space} is not known")
    return [red, green, blue, alpha]


def system_color(name):
    return next((known for known in (name, re.sub("Color$", "", name)) if known in SYSTEM_COLORS), None)


# MARK: Catalogs

def conditions(entry):
    """What an entry of a set is for: (idiom, dark, contrast), or None if it never applies on a page."""
    if entry.get("idiom", "universal") not in IDIOMS or entry.get("platform", "ios") != "ios":
        return None
    made = {}
    idiom = IDIOMS[entry.get("idiom", "universal")]
    if idiom:
        made["idiom"] = idiom
    for appearance in entry.get("appearances", []):
        kind, value = appearance.get("appearance"), appearance.get("value")
        if kind == "luminosity" and value in ("dark", "light"):
            made["dark"] = value == "dark"
        elif kind == "contrast" and value == "high":
            made["contrast"] = True
        else:
            return None
    return made


class Catalog:
    def __init__(self, problems):
        self.problems, self.images, self.symbols, self.colors, self.files, self.accent = problems, {}, {}, {}, {}, None

    def read(self, folder, namespace=""):
        for place in sorted(folder.iterdir()):
            if not place.is_dir():
                continue
            name = namespace + place.stem
            if place.suffix == ".imageset":
                self.image(place, name)
            elif place.suffix == ".symbolset":
                self.symbol(place, name)
            elif place.suffix == ".colorset":
                self.color(place, name)
            elif place.suffix in UNSEEN:
                continue
            elif place.suffix in UNSUPPORTED:
                self.problems(place, "this kind of asset is not supported")
            else:
                properties = self.contents(place).get("properties", {})
                self.read(place, f"{namespace}{place.name}/" if properties.get("provides-namespace") else namespace)

    def contents(self, place):
        file = place / "Contents.json"
        if not file.exists():
            return {}
        try:
            return json.loads(file.read_text(encoding="utf-8-sig"))
        except json.JSONDecodeError as error:
            self.problems(file, str(error))
            return {}

    def is_new(self, among, place, name):
        if name in among:
            self.problems(place, f"there is one called {name} already, which is used")
        return name not in among

    def image(self, place, name):
        if not self.is_new(self.images, place, name) or not self.is_new(self.symbols, place, name):
            return
        contents = self.contents(place)
        made = {"files": []}
        rendering = contents.get("properties", {}).get("template-rendering-intent")
        if rendering in ("template", "original"):
            made["rendering"] = rendering
        for entry in contents.get("images", []):
            if not entry.get("filename"):
                continue
            file, only = place / entry["filename"], conditions(entry)
            if only is None:
                continue
            if any(entry.get(key) for key in ("width-class", "height-class", "language-direction", "memory", "graphics-feature-set", "subtype", "display-gamut", "locale")):
                if not entry.get("display-gamut") == "sRGB":
                    self.problems(file, "is for special circumstances and left out")
                    continue
            if file.parent != place or not file.is_file():
                self.problems(file, "is not there")
                continue
            content = file.read_bytes()
            kind, is_vector = file.suffix.lower(), False
            size = picture_size(content)
            if size is None and kind == ".svg":
                size, is_vector = svg_size(content), True
                if size is None:
                    self.problems(file, "does not say how large it is, or cannot be read")
                    continue
            if size is None:
                self.problems(file, f"a page does not show a picture of this kind ({kind.lstrip('.') or 'no extension'})")
                continue
            scale = 1 if is_vector else int((entry.get("scale") or "1x").rstrip("x") or 1)
            described = {"file": self.keep(name, only, scale, kind, content), "width": size[0], "height": size[1], "scale": scale, **only}
            if is_vector:
                described["vector"] = True
            made["files"].append(described)
        if made["files"]:
            self.images[name] = made

    def keep(self, name, only, scale, kind, content):
        """Finds the picture a place in one folder, with a name that needs no escapes in an address."""
        base = re.sub(r"[^A-Za-z0-9_-]+", "_", name) + "".join(f"-{mark}" for mark in ([only["idiom"]] if "idiom" in only else []) + ["dark"] * only.get("dark", False) + ["contrast"] * only.get("contrast", False))
        file, count = f"{base}@{scale}x{kind}", 1
        while file.lower() in (other.lower() for other in self.files):
            count += 1
            file = f"{base}-{count}@{scale}x{kind}"
        self.files[file] = content
        return file

    def symbol(self, place, name):
        if not self.is_new(self.images, place, name) or not self.is_new(self.symbols, place, name):
            return
        for entry in self.contents(place).get("symbols", []):
            if not entry.get("filename") or conditions(entry) is None:
                continue
            file = place / entry["filename"]
            if file.parent != place or not file.is_file():
                self.problems(file, "is not there")
                continue
            try:
                drawings = symbol_templates.symbol(file.read_bytes(), system_color)
            except ValueError as error:
                self.problems(file, str(error))
                continue
            self.symbols[name] = self.keep(name, {}, 1, ".symbol.json", json.dumps(drawings, separators=(",", ":")).encode())
            return

    def color(self, place, name):
        if not self.is_new(self.colors, place, name):
            return
        made = []
        for entry in self.contents(place).get("colors", []):
            only, color = conditions(entry), entry.get("color")
            if only is None or not color:
                continue
            if color.get("platform", "ios") not in ("ios", "universal"):
                continue
            if "reference" in color:
                system = system_color(color["reference"])
                if system:
                    made.append({"system": system, **only})
                else:
                    self.problems(place, f"there is no color {color['reference']} on iOS")
                continue
            try:
                made.append({"color": [round(part, 5) for part in in_srgb(color)], **only})
            except (KeyError, ValueError) as error:
                self.problems(place, f"a color cannot be read ({error})")
        if made:
            self.colors[name] = made
            if name == "AccentColor":
                self.accent = name

    def write(self, bundle):
        folder = bundle / FOLDER
        if folder.exists():
            shutil.rmtree(folder)
        folder.mkdir(parents=True)
        for file, content in self.files.items():
            (folder / file).write_bytes(content)
        index = {"version": VERSION, "images": self.images, "symbols": self.symbols, "colors": self.colors}
        if self.accent:
            index["accent"] = self.accent
        (folder / "index.json").write_text(json.dumps(index, ensure_ascii=False, sort_keys=True, separators=(",", ":")), encoding="utf-8")
        return folder


# MARK: Symbols for the compiler

def words(name):
    return [word for word in re.split(r"[^\w]+|_", name) if word]


def symbol(name, ending):
    """The name that Xcode gives an asset: `sky blue` is `skyBlue`, `AccentColor` is `accent`."""
    parts = words(name)
    joined = "".join([parts[0]] + [part[0].upper() + part[1:] for part in parts[1:]]) if parts else "_"
    if joined.endswith(ending) and len(joined) > len(ending):
        joined = joined[:-len(ending)]
    # Capitals at the start go down together, but for the one that begins the next word: `URLIcon` is `urlIcon`.
    capitals = re.match(r"[A-Z]*", joined).group()
    down = len(capitals) - (len(capitals) > 1 and joined[len(capitals):len(capitals) + 1].islower())
    joined = joined[:down].lower() + joined[down:]
    return "_" + joined if joined[:1].isdigit() else joined


def type_name(name):
    joined = "".join(part[0].upper() + part[1:] for part in words(name)) or "_"
    return "_" + joined if joined[0].isdigit() else joined


def quoted(name):
    return f"`{name}`" if name in KEYWORDS else name


def tree(names, ending, problems):
    """The symbols of the assets: a name for each, and a tree for each namespace. What would be called as something before it gets none."""
    root = {}
    for name in sorted(names):
        *spaces, last = name.split("/")
        place = root
        for space in spaces:
            if type_name(space) in UNREACHABLE:
                problems(name, f"Swift has another meaning for .{type_name(space)}, its folder, and so it gets no symbol")
                break
            inner = place.setdefault(type_name(space), {})
            if isinstance(inner, str):
                problems(name, f"its folder has the same symbol as {inner}, .{type_name(space)}, and so it gets none")
                break
            place = inner
        else:
            made = symbol(last, ending)
            if made in UNREACHABLE:
                problems(name, f"Swift has another meaning for .{made}, and so it gets no symbol")
            elif made == "_":
                problems(name, "has nothing in its name that a symbol can be made of, and gets none")
            elif made in place:
                other = place[made] if isinstance(place[made], str) else "a folder"
                problems(name, f"has the same symbol as {other}, .{made}, and gets none")
            else:
                place[made] = name
    return root


def swift(catalog, is_module, problems):
    lines = ["// Written by compile_assets.py from the app's asset catalogs. Do not edit.", "import SwiftUI", "import UIKit", "",
             f"private let resourceBundle = Bundle.{'module' if is_module else 'main'}", ""]

    def put(entries, member, taken=frozenset(), path="", indent="    ", nests=True):
        made = []
        for name, value in entries.items():
            if isinstance(value, dict):
                inside = put(value, member, path=f"{path}.{quoted(name)}", indent=indent + "    ") if nests else []
                if inside:
                    made += [f"{indent}enum {quoted(name)} {{", *inside, f"{indent}}}"]
            elif name not in taken:
                made.append(indent + member(quoted(name), f"{path}.{quoted(name)}", json.dumps(value, ensure_ascii=False)))
        return made

    def extension(head, body):
        if body:
            lines.extend([f"extension {head} {{", *body, "}", ""])

    colors, images = tree(catalog.colors, "Color", problems), tree({**catalog.images, **catalog.symbols}, "Image", problems)
    extension("ColorResource", put(colors, lambda name, path, asset: f"static let {name} = ColorResource(name: {asset}, bundle: resourceBundle)"))
    extension("ImageResource", put(images, lambda name, path, asset: f"static let {name} = ImageResource(name: {asset}, bundle: resourceBundle)"))
    extension("SwiftUI.Color", put(colors, lambda name, path, asset: f"static var {name}: SwiftUI.Color {{ SwiftUI.Color(ColorResource{path}) }}", TAKEN["Color"]))
    extension("SwiftUI.ShapeStyle where Self == SwiftUI.Color",
              put(colors, lambda name, path, asset: f"static var {name}: SwiftUI.Color {{ SwiftUI.Color(ColorResource{path}) }}", TAKEN["Color"], nests=False))
    extension("UIKit.UIColor", put(colors, lambda name, path, asset: f"static var {name}: UIKit.UIColor {{ UIKit.UIColor(resource: ColorResource{path}) }}", TAKEN["UIColor"]))
    extension("UIKit.UIImage", put(images, lambda name, path, asset: f"static var {name}: UIKit.UIImage {{ UIKit.UIImage(resource: ImageResource{path}) }}", TAKEN["UIImage"]))
    return "\n".join(lines)


def main():
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("bundle", type=Path, help="the folder that the app finds its files in")
    options.add_argument("catalogs", type=Path, nargs="+", metavar="catalog.xcassets")
    options.add_argument("--swift", type=Path, metavar="file", help="where to write the symbols")
    options.add_argument("--module", action="store_true", help="the symbols are of a package's Bundle.module")
    given = options.parse_args()
    for catalog in given.catalogs:
        if not catalog.is_dir():
            options.error(f"{catalog} is no catalog")
    problems = Problems()
    made = Catalog(problems)
    for catalog in given.catalogs:
        made.read(catalog)
    text = swift(made, given.module, problems) if given.swift else None
    folder = made.write(given.bundle)
    if given.swift:
        # A file that is as it was does not have the app compiled again.
        if not given.swift.exists() or given.swift.read_text(encoding="utf-8") != text:
            given.swift.parent.mkdir(parents=True, exist_ok=True)
            given.swift.write_text(text, encoding="utf-8")
    for line in problems.lines:
        print(f"warning: {line}", file=sys.stderr)
    print(f"{folder}: {len(made.images)} images in {len(made.files) - len(made.symbols)} files, {len(made.symbols)} symbols, {len(made.colors)} colors")


if __name__ == "__main__":
    main()
