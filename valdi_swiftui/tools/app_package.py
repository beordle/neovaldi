"""Makes a Swift package of the sources of an app: app_package.py <valdi_swiftui> <package> <folder>...   (see run_app.sh)"""
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

layer, package, folders = Path(sys.argv[1]).resolve(), Path(sys.argv[2]), [Path(folder).resolve() for folder in sys.argv[3:]]
# What belongs to a project and not to its app.
SKIPPED = re.compile(r"(^|/)(\.[^/]*|[^/]*Tests|Preview Content|[^/]*\.(xcodeproj|xcworkspace|playground|xctestplan|entitlements|storyboard|xib|md)|Package\.swift|Package\.resolved|Info\.plist)(/|$)")
# Swift knows no way to say what `os(iOS)` is: on a page it would be false, and the app would leave out what it does on a phone.
CONDITION = re.compile(r"^[ \t]*#(?:if|elseif)\b.*$", re.M)
IS_IOS = "APP_RUNS_AS_ON_IOS"
excluded = re.compile(os.environ["EXCLUDE"]) if os.environ.get("EXCLUDE") else None

MADE = ("GeneratedStringSymbols.swift", "GeneratedAssetSymbols.swift")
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


def as_on_ios(text):
    """The source with the conditions of an app for iOS. Each line stays where it was."""
    return CONDITION.sub(lambda line: re.sub(r"\b(?:os|platform)\(\s*iOS\s*\)", IS_IOS, line[0]), text)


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


app = package / "Sources" / "App"
changed = {}
for name, path in sources.items():
    text = path.read_text(encoding="utf-8")
    if as_on_ios(text) != text:
        changed[name] = as_on_ios(text)
for old in app.glob("*.swift"):
    if old.is_symlink() == (old.name in changed) or old.name not in sources and old.name not in MADE:
        old.unlink()
fill(app, {name: path for name, path in sources.items() if name not in changed})
for name, text in changed.items():
    write(app / name, text)

shutil.rmtree(package / "Files", ignore_errors=True)
(package / "Files").mkdir(parents=True)
fill(package / "Files", files)
# What Xcode makes of catalogs.
for made, tool, catalogs in ((MADE[0], "compile_strings.py", strings), (MADE[1], "compile_assets.py", assets)):
    if catalogs:
        subprocess.run([sys.executable, layer / "tools" / tool, package / "Files", *catalogs, "--swift", app / made], check=True)
    else:
        (app / made).unlink(missing_ok=True)

dependencies, products = [f".package(path: {json.dumps(str(layer))})"], []
modules = ["SwiftUI", "NeoValdiHost", "Combine", "UIKit", "UniformTypeIdentifiers", "CoreTransferable", "CoreGraphics", "SceneKit", "Charts"]
for wanted in os.environ.get("PACKAGES", "").split():
    place, _, names = wanted.rpartition(":")
    place, _, version = place.partition("@") if "://" in place else (str(Path(place).resolve()), "", "")
    name = Path(place).name.removesuffix(".git")
    dependencies.append(f'.package(url: "{place}", from: "{version}")' if version else f".package(path: {json.dumps(place)})")
    products += [(product, name) for product in names.split(",")]
# Apple's Foundation brings the first three along, and only the last lets the page call the app.
implied = ["FoundationAdditions", "Observation", "FoundationNetworking", "NeoValdiHost"]
write(package / "Package.swift", f"""// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "App",
    dependencies: [{", ".join(dependencies)}],
    targets: [
        .executableTarget(name: "App", dependencies: [
            {", ".join(f'.product(name: "{product}", package: "{name}")' for product, name in [(module, layer.name) for module in modules] + products)},
        ], swiftSettings: [.swiftLanguageMode(.v5), .define("{IS_IOS}"), .unsafeFlags([{", ".join(f'"-Xfrontend", "-import-module", "-Xfrontend", "{module}"' for module in implied)}])]),
    ]
)
""")
