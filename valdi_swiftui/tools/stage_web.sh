#!/bin/bash
# Builds an app for the web and puts it, with the engine's page, into a directory to serve.
#
#   stage_web.sh <directory> [product]     SWIFT_WASM_SDK names the SDK (`swift sdk list`)
#
#   PACKAGE_PATH    the package that has the product, this one if not given
#   APP_FILES       a folder with what the app finds in its bundle
#   APP_ID          what the files that the app keeps are found by, such as its bundle identifier; if not given, the page's folder
#   MAP_SOURCE      where the app's maps come from, as the page's `neovaldi-map` has it; OpenFreeMap if not given
#   APP_LANGUAGES   languages that the app writes in whoever reads it, and other packs, as the page's `neovaldi-app-languages` has it
#   WASM_OPT        Binaryen's wasm-opt, that of the path if not given. With it the module comes out about a quarter smaller
set -euo pipefail
out=${1:?directory}
product=${2:-Demo}
here=$(cd "$(dirname "$0")/.." && pwd)
sdk=${SWIFT_WASM_SDK:-swift-6.4.1-RELEASE_wasm}
package=${PACKAGE_PATH:-$here}
scratch=${SCRATCH_PATH:-$package/.build}

# A reactor: the page calls it for as long as it is open, main() only says what to show.
# The linker's own stack is 64 KB, which nested views outgrow. Stack first, so that one which is
# still too small traps and does not write over the heap.
# In a toolset, which is for the page alone: what is given on the command line goes to the macros too, that run here.
swift build --package-path "$package" --scratch-path "$scratch" --swift-sdk "$sdk" --toolset "$here/tools/web_toolset.json" --product "$product" -c release

mkdir -p "$out"
cp -RL "$here/../valdi_glass/web/." "$out/"
mkdir -p "$out/licenses"
cp -RL "$here/licenses/." "$out/licenses/"
built=$(find -L "$scratch" -path '*elease*' -name "$product.wasm" -print -quit)
if optimizer=$(command -v "${WASM_OPT:-wasm-opt}"); then
    # What Swift's Wasm SDK compiles for, and nothing that a browser of today might lack.
    "$optimizer" -O1 -s 2 --enable-bulk-memory --enable-bulk-memory-opt --enable-sign-ext --enable-mutable-globals \
        --enable-nontrapping-float-to-int --enable-reference-types --enable-multivalue --enable-simd "$built" -o "$out/app.wasm"
else
    echo "No wasm-opt here (Binaryen): the module stays about a quarter larger than it could be" >&2
    cp "$built" "$out/app.wasm"
fi
# What Foundation knows of languages, which the page brings to the module (valdi_glass/web/page_languages.mjs).
"$here/tools/sdk_language_packs.sh" "$sdk" "$out/app.wasm" "$out/languages"
fill() { # <name of the meta element> <content>
    sed -i.orig "s|<meta name=\"$1\" content=\"\" />|<meta name=\"$1\" content=\"${2//&/\\&}\" />|" "$out/index.html"
    rm "$out/index.html.orig"
    grep -qF "content=\"$2\"" "$out/index.html"
}
fill neovaldi-app ./app.wasm
[ -z "${APP_ID:-}" ] || fill neovaldi-app-id "$APP_ID"
[ -z "${APP_LANGUAGES:-}" ] || fill neovaldi-app-languages "$APP_LANGUAGES"
if [ -n "${MAP_SOURCE:-}" ]; then fill neovaldi-map "$MAP_SOURCE"; fi
# The renderer of maps, for an app that has some: it says how their buildings are to look.
if grep -aq 'hasHighBuildings' "$built"; then cat "$out/maplibre/LICENSE.txt" "$out/maplibre/THIRD_PARTY.txt" > "$out/licenses/MapLibre.txt"; else rm -rf "${out:?}/maplibre"; fi
# The words of a language, for one that checks how they are spelled.
if grep -aq 'words.read' "$built"; then cp "$out/words/LICENSE.txt" "$out/licenses/Words.txt"; else rm -rf "${out:?}/words"; fi
rm -rf "${out:?}/app-files"
if [ -n "${APP_FILES:-}" ]; then
    cp -RL "$APP_FILES" "$out/app-files"
    (cd "$out/app-files" && python3 -c 'import json, os; print(json.dumps(sorted(os.path.relpath(os.path.join(at, file), ".") for at, _, files in os.walk(".") for file in files)))') > "$out/app-files.json"
    mv "$out/app-files.json" "$out/app-files/files.json"
    fill neovaldi-app-files ./app-files/files.json
fi
