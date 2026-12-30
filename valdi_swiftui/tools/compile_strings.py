#!/usr/bin/env python3
"""Turns string catalogs into the `.strings` and `.stringsdict` files that an app looks its texts up in at run time.

    compile_strings.py <bundle folder> <catalog.xcstrings>... [--swift <file>] [--module]

writes `<language>.lproj/<table>.strings` and `.stringsdict`, as Xcode does. What a language lacks is there in the source language,
and `Base.lproj` has that one for readers whose language the app does not have.

`--swift` also writes names for the keys that were added by hand, as Xcode makes them: `Text(.myKey)`, and `Text(.Table.myKey)` for
other tables than Localizable. With `--module` they are those of a package, in `Bundle.module`.

What cannot be said by those files is named on the standard error and left out.
"""
import argparse
import json
import plistlib
import re
import sys
from pathlib import Path

PLACE = re.compile(r"%(?:%|(?:(\d+)\$)?(?:#@(\w+)@|([-+ #0-9.']*(?:hh|h|ll|l|q|L|z|j|t)?[@dDiuUxXoOfFeEgGcCsSaA])))")
WHOLE = "dDiuUxXoO"
KEYWORDS = set("associatedtype class deinit enum extension fileprivate func import init inout internal let open operator private protocol public rethrows static struct "
               "subscript typealias var break case continue default defer do else fallthrough for guard if in repeat return switch where while as catch false is nil self "
               "super throw throws true try Type Protocol".split())


def numbered(text):
    """The text with the number of its argument at each place, for one that is a form of a word: its own number would come first there."""
    count = 0

    def place(match):
        nonlocal count
        if match[0] == "%%" or match[1]:
            return match[0]
        count += 1
        return f"%{count}${match[0][1:]}"
    return PLACE.sub(place, text)


def places(text):
    """The kind of each argument that a text takes, by its number."""
    kinds, count = {}, 0
    for match in PLACE.finditer(text):
        if match[0] == "%%":
            continue
        if not match[1]:
            count += 1
        kinds.setdefault(int(match[1] or count), match[3] or "@")
    return kinds


def for_device(entry):
    """What a phone shows, of a text that differs between devices."""
    while "device" in entry.get("variations", {}):
        kinds = entry["variations"]["device"]
        entry = kinds.get("iphone") or kinds.get("ipad") or kinds.get("other") or {}
    return entry


def compiled(key, entry, problems):
    """The text for a key, or its entry for a `.stringsdict`; None where there is none."""
    entry = for_device(entry)
    unit, forms, substitutions = entry.get("stringUnit"), entry.get("variations", {}).get("plural"), entry.get("substitutions")
    if forms:
        forms = {kind: for_device(form).get("stringUnit", {}).get("value") for kind, form in forms.items()}
        forms = {kind: numbered(form) for kind, form in forms.items() if form is not None}
        number = next((number for number, kind in sorted(places(key).items()) if kind[-1] in WHOLE), None) \
            or next((number for form in forms.values() for number, kind in sorted(places(form).items()) if kind[-1] in WHOLE), 1)
        return {"NSStringLocalizedFormatKey": f"%{number}$#@value@", "value": {"NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": "lld", **forms}}
    if not unit or "value" not in unit:
        if entry:
            problems.append(f"{key!r}: varies by something else than numbers and devices ({', '.join(entry.get('variations', entry))})")
        return None
    if not substitutions:
        return unit["value"]
    result, text = {}, unit["value"]
    for number, (name, one) in enumerate(substitutions.items(), 1):
        number, kind = one.get("argNum", number), one.get("formatSpecifier", "lld")
        forms = {of: for_device(form).get("stringUnit", {}).get("value", "").replace("%arg", f"%{number}${kind}") for of, form in one.get("variations", {}).get("plural", {}).items()}
        result[name] = {"NSStringFormatSpecTypeKey": "NSStringPluralRuleType", "NSStringFormatValueTypeKey": kind, **forms}
        text = re.sub(rf"%(?:\d+\$)?#@{re.escape(name)}@", f"%{number}$#@{name}@", text)
    return {"NSStringLocalizedFormatKey": text, **result}


def tables(catalog, problems):
    """The texts of each language, by their keys."""
    source = catalog.get("sourceLanguage", "en")
    languages = {source} | {language for entry in catalog["strings"].values() for language in entry.get("localizations", {})}
    made = {language: {} for language in languages}
    for key, entry in catalog["strings"].items():
        said = entry.get("localizations", {})
        original = compiled(key, said.get(source, {}), problems)
        for language in languages:
            text = compiled(key, said[language], problems) if language in said and language != source and entry.get("shouldTranslate", True) else None
            if (text := original if text is None else text) is not None:
                made[language][key] = text
    return source, made


def symbol(name, capital=False):
    """A name as Xcode makes it of a key: `MY_KEY.title` is `myKeyTitle`."""
    words = [word for part in re.split(r"[^\w]|_", name) for word in re.findall(r"[^\W\d_a-z]+(?![^\W\d_A-Z])|[^\W\d_]?[a-z]+[^\W\d_A-Z]*|\d+|[^\W\d_]+", part)]
    if not words:
        return None
    text = "".join(word.lower() if word.isupper() and len(word) > 1 and not (i or capital) else word[0].upper() + (word[1:].lower() if word.isupper() else word[1:]) for i, word in enumerate(words))
    if not capital:
        text = words[0].lower() + text[len(words[0]):] if words[0].isupper() else text[0].lower() + text[1:]
    if text[0].isdigit():
        text = "_" + text
    return f"`{text}`" if text in KEYWORDS else text


def literal(text):
    return json.dumps(text, ensure_ascii=False).replace("\\/", "/").replace("\\b", "\\u{8}").replace("\\f", "\\u{c}")


def members(table, catalog, is_module, problems):
    source, names, lines = catalog.get("sourceLanguage", "en"), {}, []
    for key, entry in sorted(catalog["strings"].items()):
        if entry.get("extractionState") != "manual":
            continue
        name = symbol(key)
        if name is None or name in names:
            problems.append(f"{key!r}: no name of its own" + (f", {name} is {names[name]!r}" if name else ""))
            continue
        names[name] = key
        text = compiled(key, entry.get("localizations", {}).get(source, {}), []) or key
        kinds = places(key)
        for form in [text] if isinstance(text, str) else [text["NSStringLocalizedFormatKey"], *(form for one in text.values() if isinstance(one, dict) for form in one.values())]:
            for number, kind in places(form).items():
                kinds[number] = kind if kinds.get(number, "@") == "@" else kinds[number]
        types = {number: "String" if kind[-1] in "@sS" else "Int" if kind[-1] in WHOLE else "Double" for number, kind in kinds.items()}
        count = max(kinds, default=0)
        arguments = [f"arg{number}" for number in range(1, count + 1)]
        # Its arguments stand in their order. Where the text has them in another, its translations say it.
        value, at, next_place = "", 0, 1
        for match in PLACE.finditer(text if isinstance(text, str) else ""):
            if match[1] or match[2]:
                value = None
                break
            value += literal(text[at:match.start()])[1:-1] + ("%" if match[0] == "%%" else f"\\(arg{next_place})")
            next_place += match[0] != "%%"
            at = match.end()
        value = "".join(f"\\({one})" for one in arguments) if value is None or not isinstance(text, str) else value + literal(text[at:])[1:-1]
        made = f'LocalizedStringResource({literal(key)}, defaultValue: "{value}", table: {literal(table)}{", bundle: .atURL(Bundle.module.bundleURL)" if is_module else ""})'
        parameters = ", ".join(f"_ {one}: {types.get(number, 'String')}" for number, one in enumerate(arguments, 1))
        lines.append(f"static func {name}({parameters}) -> LocalizedStringResource {{ {made} }}" if count else f"static var {name}: LocalizedStringResource {{ {made} }}")
    return lines


def main():
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("bundle", type=Path)
    options.add_argument("catalogs", type=Path, nargs="+", metavar="catalog.xcstrings")
    options.add_argument("--swift", type=Path, metavar="file", help="where to write the symbols")
    options.add_argument("--module", action="store_true", help="for the resources of a package")
    given = options.parse_args()
    problems, symbols = [], ["// Made by compile_strings.py: names for the keys of string catalogs.", "import Foundation", "", "extension LocalizedStringResource {"]
    for path in given.catalogs:
        catalog, table = json.loads(path.read_text(encoding="utf-8")), path.stem
        source, languages = tables(catalog, problems)
        for language, texts in {**languages, "Base": languages[source]}.items():
            folder = given.bundle / f"{language}.lproj"
            folder.mkdir(parents=True, exist_ok=True)
            for kind, content in (("strings", {key: text for key, text in texts.items() if isinstance(text, str)}), ("stringsdict", {key: text for key, text in texts.items() if isinstance(text, dict)})):
                if content or kind == "strings":
                    (folder / f"{table}.{kind}").write_bytes(plistlib.dumps(content))
        lines = members(table, catalog, given.module, problems)
        if lines and table == "Localizable":
            symbols += [f"    {line}" for line in lines]
        elif lines:
            symbols += [f"    enum {symbol(table, True)} {{", *(f"        {line}" for line in lines), "    }"]
    if given.swift:
        text = "\n".join([*symbols, "}", ""])
        if not given.swift.exists() or given.swift.read_text(encoding="utf-8") != text:
            given.swift.parent.mkdir(parents=True, exist_ok=True)
            given.swift.write_text(text, encoding="utf-8")
    for problem in problems:
        print("compile_strings.py:", problem, file=sys.stderr)


if __name__ == "__main__":
    main()
