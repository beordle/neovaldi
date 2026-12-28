#!/usr/bin/env python3
"""Writes the engine's icon outlines (valdi_glass/glass_kit) as Swift. `--check` fails when the file is out of date."""
import pathlib
import re
import sys

package = pathlib.Path(__file__).resolve().parent.parent
source = package.parent / 'valdi_glass/glass_kit/src/GlassIconOutlines.ts'
target = package / 'Sources/SwiftUI/Generated/IconOutlines.swift'

table = source.read_text().split('ICON_OUTLINES = {', 1)[1].split('\n};', 1)[0]
outlines = re.findall(r"^  (\w+): '([^']+)',$", table, re.M)
if len(outlines) != len([line for line in table.splitlines() if line.strip()]):
    sys.exit(f'{source}: a line is not `name: \'outline\',`')
text = '// Made by tools/generate_icon_outlines.py from valdi_glass/glass_kit/src/GlassIconOutlines.ts.\n\nlet iconOutlines: [String: String] = [\n'
text += ''.join(f'    "{name}": "{outline}",\n' for name, outline in outlines) + ']\n'
if '--check' in sys.argv:
    sys.exit(0 if target.exists() and target.read_text() == text else f'{target} is out of date: run {pathlib.Path(__file__).name}')
target.parent.mkdir(exist_ok=True)
target.write_text(text)
