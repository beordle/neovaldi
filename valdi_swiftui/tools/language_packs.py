#!/usr/bin/env python3
"""Makes the packs of what Foundation knows of languages, out of the ICU data in Swift's Wasm SDK.

    language_packs.py <archive> <directory>       <archive> is the SDK's lib_FoundationICU.a
    language_packs.py --check <module.wasm>       fails when an app was linked with the whole data after all

An app is linked without the data (web_system/Sources/LanguageData), and the page brings the packs that the reader needs
(valdi_glass/web/page_languages.mjs). Each is ICU's own form of a data file, compressed with gzip:

    base          what every language goes by, and English
    <language>    names, formats and orders of one language
    encodings     texts in other encodings than Unicode's
    transforms    from one script to another, and the names of characters

The dictionaries that tell the words of Chinese, Japanese, Thai and such apart are left out: nothing in Swift's Foundation
for the web asks for them, `enumerateSubstrings(options: .byWords)` does not compile.

index.json has the packs of each language: {"de": ["de"], "nb": ["no"], ...}.
"""
import gzip
import json
import pathlib
import re
import struct
import sys

# Languages that ICU's data has under several names, or in terms of each other: one pack for all of them.
TOGETHER = {'nb': 'no', 'nn': 'no', 'iw': 'he', 'in': 'id', 'sh': 'sr', 'mo': 'ro', 'tl': 'fil'}
NEEDS = {'yue': ['zh']}
LANGUAGE = re.compile(r'([a-z]{2,3})(_[A-Z0-9].*)?')


def archive_member(archive: bytes, name: str) -> bytes:
    at, long_names = 8, b''
    while at < len(archive):
        header = archive[at:at + 60]
        size, content = int(header[48:58]), at + 60
        member = header[:16].decode().rstrip()
        if member == '//':
            long_names = archive[content:content + size]
        elif member[1:].isdigit():
            member = long_names[int(member[1:]):].split(b'\n', 1)[0].decode()
        if member.rstrip('/').startswith(name):
            return archive[content:content + size]
        at = content + size + size % 2
    sys.exit(f'No {name} in the archive: this SDK keeps ICU\'s data elsewhere')


def number(data: bytes, at: int) -> tuple[int, int]:
    value = shift = 0
    while True:
        byte = data[at]
        at += 1
        value |= (byte & 127) << shift
        shift += 7
        if byte < 128:
            return value, at


def common_data(module: bytes) -> bytes:
    """The one segment of the object's data section that is an ICU data file."""
    at = 8
    while at < len(module):
        kind = module[at]
        size, at = number(module, at + 1)
        if kind == 11:
            count, segment = number(module, at)
            for _ in range(count):
                assert module[segment] == 0 and module[segment + 1] == 0x41  # At a constant address of memory 0.
                _, segment = number(module, segment + 2)
                length, segment = number(module, segment + 1)
                if module[segment + 12:segment + 16] == b'CmnD':
                    return module[segment:segment + length]
                segment += length
        at += size
    sys.exit('No ICU data in the object')


def entries(data: bytes) -> tuple[bytes, list[tuple[str, bytes]]]:
    """The file's header, and what is in it by name."""
    start = struct.unpack_from('<H', data)[0]
    count = struct.unpack_from('<I', data, start)[0]
    places = [struct.unpack_from('<II', data, start + 4 + 8 * i) for i in range(count)]
    ends = [at for _, at in places[1:]] + [len(data) - start]
    names = [data[start + at:data.index(b'\0', start + at)].decode() for at, _ in places]
    return data[:start], [(name, data[start + at:start + end]) for name, (_, at), end in zip(names, places, ends)]


def common_file(header: bytes, items: list[tuple[str, bytes]]) -> bytes:
    """The entries as a file of their own. ICU looks for a name by halves, so they stay in their order."""
    def padded(content: bytes) -> bytes:
        return content + b'\xaa' * (-len(content) % 16)
    names_at = 4 + 8 * len(items)
    names = b''.join(name.encode() + b'\0' for name, _ in items)
    names += b'\xaa' * (-(names_at + len(names)) % 16)
    name_at, content_at, table = names_at, names_at + len(names), b''
    for name, content in items:
        table += struct.pack('<II', name_at, content_at)
        name_at += len(name) + 1
        content_at += len(padded(content))
    return header + struct.pack('<I', len(items)) + table + names + b''.join(padded(content) for _, content in items)


def pack_of(name: str) -> str | None:
    """`name` is as in icudt76l/curr/de_CH.res."""
    folder, _, file = name.partition('/')[2].rpartition('/')
    stem, _, kind = file.rpartition('.')
    if kind == 'cnv':
        return 'encodings'
    if kind == 'dict':
        return None
    if folder == 'translit' or file == 'unames.icu':
        return 'transforms'
    language = LANGUAGE.fullmatch(stem) if kind == 'res' else None
    if not language or language[1] == 'en':
        return 'base'
    return TOGETHER.get(language[1], language[1])


def make(archive: str, directory: str) -> None:
    header, items = entries(common_data(archive_member(pathlib.Path(archive).read_bytes(), 'icu_packaged_data')))
    packs: dict[str, list[tuple[str, bytes]]] = {}
    for name, content in items:
        if pack := pack_of(name):
            packs.setdefault(pack, []).append((name, content))
    out = pathlib.Path(directory)
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob('*.pack'):
        old.unlink()
    for name, content in packs.items():
        # Without the time, so that the same SDK gives the same files.
        (out / f'{name}.pack').write_bytes(gzip.compress(common_file(header, content), 9, mtime=0))
    languages = {name: [name] for name in packs if LANGUAGE.fullmatch(name)}
    languages |= {name: [pack] for name, pack in TOGETHER.items() if pack in packs}
    languages |= {name: [name, *others] for name, others in NEEDS.items() if name in packs}
    (out / 'index.json').write_text(json.dumps(dict(sorted(languages.items()))) + '\n')
    size = (out / 'base.pack').stat().st_size
    print(f'{len(packs)} packs in {out}, {size / 1e6:.1f} MB of it for every language')


def check(module: str) -> None:
    # The path of an entry that no app has when the data is left out.
    if re.search(rb'icudt\d+l/zu\.res\0', pathlib.Path(module).read_bytes()):
        sys.exit(f'{module} has all of ICU\'s data in it: ICU_VERSION in LanguageData.c is not that of this SDK')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    check(sys.argv[2]) if sys.argv[1] == '--check' else make(sys.argv[1], sys.argv[2])
