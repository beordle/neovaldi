#!/bin/bash
# Builds an app of this package for the web and puts it, with the engine's page, into a directory to serve.
#
#   stage_web.sh <directory> [product]     SWIFT_WASM_SDK names the SDK (`swift sdk list`)
set -euo pipefail
out=${1:?directory}
product=${2:-Demo}
here=$(cd "$(dirname "$0")/.." && pwd)
sdk=${SWIFT_WASM_SDK:-swift-6.4.1-RELEASE_wasm}
scratch=${SCRATCH_PATH:-$here/.build}

# A reactor: the page calls it for as long as it is open, main() only says what to show.
# The linker's own stack is 64 KB, which nested views outgrow. Stack first, so that one which is
# still too small traps and does not write over the heap.
# In a toolset, which is for the page alone: what is given on the command line goes to the macros too, that run here.
swift build --package-path "$here" --scratch-path "$scratch" --swift-sdk "$sdk" --toolset "$here/tools/web_toolset.json" --product "$product" -c release

mkdir -p "$out"
cp -RL "$here/../valdi_glass/web/." "$out/"
cp "$(find -L "$scratch" -path '*elease*' -name "$product.wasm" -print -quit)" "$out/app.wasm"
sed -i.orig 's|<meta name="neovaldi-app" content="" />|<meta name="neovaldi-app" content="./app.wasm" />|' "$out/index.html"
rm "$out/index.html.orig"
grep -q 'content="./app.wasm"' "$out/index.html"
