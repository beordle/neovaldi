#!/bin/bash
# Builds the sources of an existing SwiftUI app, as they are, for the web, and puts them with the engine's page into a directory to serve.
#
#   run_app.sh <directory> [<Module>=]<folder of sources>...      SWIFT_WASM_SDK names the SDK (`swift sdk list`)
#
# Every Swift file of the folders is one module, as a target of Xcode is; tests are left out, and so is what EXCLUDE
# matches (an extended regular expression on the path). The other files are put into the app's bundle. `#if os(iOS)` holds,
# which is all that is changed in the sources.
# A folder with a name before it is a module that the app brings along and imports, with a bundle of its own (`Bundle.module`);
# one that imports another is given after it.
#   WORK            where the package is made and built, a folder beside <directory> if not given
#   PACKAGES        Swift packages that the app needs: "<path or url>[@<version>]:<product>[,<product>]", with spaces between
set -euo pipefail
out=$(realpath -m "${1:?directory}")
shift
: "${1:?folder of sources}"
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(realpath -m "${WORK:-$out-build}")
mkdir -p "$work"
python3 "$here/tools/app_package.py" "$here" "$work" "$@"
PACKAGE_PATH=$work APP_FILES=$work/Files "$here/tools/stage_web.sh" "$out" App
