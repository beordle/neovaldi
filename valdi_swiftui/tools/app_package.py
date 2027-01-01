"""Makes a Swift package of the sources of an app: app_package.py <valdi_swiftui> <package> <folder or Module=folder>...   (see run_app.sh)"""
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

layer, package = Path(sys.argv[1]).resolve(), Path(sys.argv[2])
# The folders of each module. Those that the app brings along come first, in the order given, and know the ones before them.
modules, folders_of_app = {}, []
for given in sys.argv[3:]:
    name, equals, folder = given.partition("=")
    if equals and name.isidentifier():
        modules.setdefault(name, []).append(Path(folder).resolve())
    else:
        folders_of_app.append(Path(given).resolve())
if "App" in modules:
    sys.exit("App is the name of the app's own module")
modules["App"] = folders_of_app
# What belongs to a project and not to its app.
SKIPPED = re.compile(r"(^|/)(\.[^/]*|[^/]*Tests|Preview Content|[^/]*\.(xcodeproj|xcworkspace|playground|xctestplan|entitlements|storyboard|xib|md)|Package\.swift|Package\.resolved|Info\.plist)(/|$)")
# Swift knows no way to say what `os(iOS)` is: on a page it would be false, and the app would leave out what it does on a phone.
CONDITION = re.compile(r"^[ \t]*#(?:if|elseif)\b.*$", re.M)
IS_IOS = "APP_RUNS_AS_ON_IOS"
excluded = re.compile(os.environ["EXCLUDE"]) if os.environ.get("EXCLUDE") else None

MADE = ("GeneratedStringSymbols.swift", "GeneratedAssetSymbols.swift", "GeneratedBundle.swift")


def contents(folders):
    """What is in the folders of a module: Swift files by name, other files by their place in the bundle, catalogs of texts and of pictures."""
    sources, files, strings, assets = {}, {}, [], []
    for folder in folders:
        for at, directories, names in os.walk(folder):
            place = Path(at)
            directories[:] = sorted(name for name in directories if not SKIPPED.search(name))
            catalogs = [name for name in directories if name.endswith(".xcassets")]
            assets += [place / name for name in catalogs if not (excluded and excluded.search((place / name).as_posix()))]
            directories[:] = [name for name in directories if name not in catalogs]
            for name in sorted(names):
                path = place / name
                if SKIPPED.search(name) or (excluded and excluded.search(path.as_posix())):
                    continue
                if name.endswith(".swift"):
                    if name in sources:
                        sys.exit(f"Two files are called {name}, which a module cannot have: {sources[name]} and {path}")
                    sources[name] = path
                elif name.endswith(".xcstrings"):
                    strings.append(path)
                else:
                    # Xcode puts all files into the bundle's top folder, but for those of a language or a catalog.
                    parts = path.relative_to(folder).parts
                    kept = next((i for i, part in enumerate(parts) if part.endswith((".lproj", ".bundle"))), len(parts) - 1)
                    files["/".join(parts[kept:])] = path
    if not sources:
        sys.exit("There are no Swift files in " + ", ".join(map(str, folders)))
    return sources, files, strings, assets


def as_on_ios(text):
    """The source with the conditions of an app for iOS. Each line stays where it was."""
    return CONDITION.sub(lambda line: re.sub(r"\b(?:os|platform)\(\s*iOS\s*\)", IS_IOS, line[0]), text)


# What may hold words that mean nothing: comments and texts. And what counts here: which type the place is in, and what needs Objective-C.
WORDS = re.compile(r'''//[^\n]*|/\*.*?\*/|#*"""(?:\\.|.)*?"""\#*|"(?:\\.|[^"\\\n])*"|(?P<type>\b(?:class|struct|enum|actor|extension)\s+(?!(?:func|var|let|subscript|override|final)\b)(?P<name>[A-Z_]\w*(?:\.\w+)*))|[{}]|(?P<mark>@(?:objcMembers|objc(?:\([^)]*\))?))(?!\w)|\#selector\(''', re.S)


def without_objective_c(text):
    """The source with what it says to Objective-C said in Swift: `@objc` goes, and `#selector(tapped(_:))` becomes `Selector(Screen.tapped(_:))`, which holds the
    method itself. Each line stays where it was."""
    if "#selector(" not in text and "@objc" not in text:
        return text
    made, at, around, coming = [], 0, [], None
    for word in WORDS.finditer(text):
        found = word[0]
        if word["type"]:
            coming = word["name"]
        elif found == "{":
            around.append(coming)
            coming = None
        elif found == "}":
            if around:
                around.pop()
        elif word["mark"]:
            made += [text[at:word.start()], " " * len(found)]
            at = word.end()
        elif found == "#selector(":
            made += [text[at:word.start()], "Selector("]
            at = word.end()
            method = re.match(r"(\s*)(?:(?:self|Self)\.)?(?=\w+\s*[()])", text[at:])
            owner = next((name for name in reversed(around) if name), None)
            if method and owner:
                made.append(method[1] + owner + ".")
                at += method.end()
    return "".join(made) + text[at:]


def fill(folder, contents):
    """Links the contents into a folder and takes out what is no longer there; what stays keeps its time, so it is not built again."""
    for old in [path for path in folder.rglob("*") if path.is_symlink()] if folder.exists() else []:
        if contents.get(old.relative_to(folder).as_posix()) != Path(os.readlink(old)):
            old.unlink()
    for name, path in contents.items():
        link = folder / name
        link.parent.mkdir(parents=True, exist_ok=True)
        if not link.is_symlink():
            link.symlink_to(path)


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists() or path.read_text() != text:
        path.write_text(text)


def make(module, folders):
    """The sources of one module, and its bundle: the app's own is the folder beside the program, that of another module a folder in it."""
    sources, files, strings, assets = contents(folders)
    place, is_app = package / "Sources" / module, module == "App"
    bundle = package / "Files" if is_app else package / "Files" / f"App_{module}.bundle"
    changed = {}
    for name, path in sources.items():
        text = path.read_text(encoding="utf-8")
        said = without_objective_c(as_on_ios(text))
        if said != text:
            changed[name] = said
    for old in place.glob("*.swift"):
        if old.is_symlink() == (old.name in changed) or old.name not in sources and old.name not in MADE:
            old.unlink()
    fill(place, {name: path for name, path in sources.items() if name not in changed})
    for name, text in changed.items():
        write(place / name, text)
    bundle.mkdir(parents=True, exist_ok=True)
    fill(bundle, files)
    # What Xcode makes of catalogs, and the name by which a module finds its own files.
    for made, tool, catalogs in ((MADE[0], "compile_strings.py", strings), (MADE[1], "compile_assets.py", assets)):
        if catalogs:
            subprocess.run([sys.executable, layer / "tools" / tool, bundle, *catalogs, "--swift", place / made, *([] if is_app else ["--module"])], check=True)
        else:
            (place / made).unlink(missing_ok=True)
    if not is_app:
        write(place / MADE[2], f"""import Foundation

extension Foundation.Bundle {{
    static let module = Bundle(url: Bundle.main.bundleURL.appendingPathComponent("{bundle.name}"))!
}}
""")


shutil.rmtree(package / "Files", ignore_errors=True)
for old in (package / "Sources").iterdir() if (package / "Sources").exists() else []:
    if old.name not in modules:
        shutil.rmtree(old)
for module in modules:
    make(module, modules[module])

dependencies, products = [f".package(path: {json.dumps(str(layer))})"], []
provided = ["SwiftUI", "NeoValdiHost", "Combine", "UIKit", "CoreText", "CoreImage", "UniformTypeIdentifiers", "CoreTransferable", "CoreGraphics", "SceneKit", "Spatial", "Charts", "Accessibility", "Symbols", "Photos", "PhotosUI", "CoreMedia", "CoreAudioTypes", "AVFAudio", "AVFoundation", "AVKit", "QuickLook", "CoreLocation", "MapKit", "CoreMotion", "Network", "UserNotifications", "StoreKit", "SafariServices", "SwiftData", "LocalAuthentication"]
for wanted in os.environ.get("PACKAGES", "").split():
    place, _, names = wanted.rpartition(":")
    place, _, version = place.partition("@") if "://" in place else (str(Path(place).resolve()), "", "")
    name = Path(place).name.removesuffix(".git")
    dependencies.append(f'.package(url: "{place}", from: "{version}")' if version else f".package(path: {json.dumps(place)})")
    products += [(product, name) for product in names.split(",")]
# Apple's Foundation brings the first three along, and only the last lets the page call the app.
implied = ["FoundationAdditions", "Observation", "FoundationNetworking", "NeoValdiHost"]
needed = ", ".join(f'.product(name: "{product}", package: "{name}")' for product, name in [(module, layer.name) for module in provided] + products)
settings = f'[.swiftLanguageMode(.v5), .define("{IS_IOS}"), .unsafeFlags([{", ".join(f'"-Xfrontend", "-import-module", "-Xfrontend", "{module}"' for module in implied)}])]'
names = list(modules)
targets = [f"""        .{"executableTarget" if name == "App" else "target"}(name: "{name}", dependencies: [
            {"".join(f'"{other}", ' for other in names[:i])}{needed},
        ], swiftSettings: {settings}),""" for i, name in enumerate(names)]
write(package / "Package.swift", f"""// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "App",
    dependencies: [{", ".join(dependencies)}],
    targets: [
{chr(10).join(targets)}
    ]
)
""")
