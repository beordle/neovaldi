#!/usr/bin/env python3
"""Which of SwiftUI's declarations this module has, by the index of Apple's documentation.

    python3 valdi_swiftui/tools/api_coverage.py [--missing] [--index <file>]

Only what an iPhone app may use counts. What belongs to other systems, to other frameworks or to widgets is
named in `api_scope.json`, by patterns, each group with its reason. A name counts as had when the sources
declare it: that it also does what Apple says is for the tests.
"""
import argparse, json, pathlib, re, sys, urllib.request

HERE = pathlib.Path(__file__).resolve().parent
INDEX = "https://developer.apple.com/tutorials/data/index/swiftui"


def declared(sources):
    text = "\n".join(path.read_text() for path in sorted(sources.rglob("*.swift")))
    return set(re.findall(r"\b(?:struct|protocol|enum|class|typealias|macro|func|var|let|case|associatedtype) `?(\w+)", text))


def symbols(nodes):
    for node in nodes:
        yield node
        yield from symbols(node.get("children", []))


def wanted(index):
    found = {"types": set(), "modifiers": set(), "environment": set()}
    for node in symbols(index["interfaceLanguages"]["swift"]):
        kind, title, path = node.get("type"), node.get("title", ""), node.get("path", "").replace("/documentation/swiftui/", "")
        if node.get("deprecated"):
            continue
        if kind in ("struct", "protocol", "enum", "class", "typealias") and "/" not in path:
            found["types"].add(title.split(".")[-1])
        elif kind == "method" and path.startswith("view/") and (match := re.search(r"func (\w+)", title)):
            found["modifiers"].add(match.group(1))
        elif kind == "property" and path.startswith("environmentvalues/") and (match := re.search(r"var (\w+)", title)):
            found["environment"].add(match.group(1))
    return found


def main():
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("--missing", action="store_true", help="name what is missing")
    options.add_argument("--index", help="a saved copy of the index")
    options = options.parse_args()
    if options.index:
        index = json.loads(pathlib.Path(options.index).read_text())
    else:
        index = json.load(urllib.request.urlopen(INDEX, timeout=60))
    scope = json.loads((HERE / "api_scope.json").read_text())
    outside = re.compile("|".join(f"(?:{pattern})" for group in scope["outside"] for pattern in group["names"]))
    have = declared(HERE.parent / "Sources")
    for kind, names in wanted(index).items():
        inside = {name for name in names if not outside.fullmatch(name)}
        missing = sorted(inside - have)
        print(f"{kind}: {len(inside) - len(missing)} of {len(inside)} ({len(names) - len(inside)} outside the scope)")
        if options.missing and missing:
            print("  " + " ".join(missing))


if __name__ == "__main__":
    sys.exit(main())
