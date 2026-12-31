#!/bin/bash
# Makes the language packs that go beside an app's module, out of the SDK that the app was built with.
#
#   sdk_language_packs.sh <sdk> <module.wasm> <directory>     <sdk> is a name of `swift sdk list`
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
sdk=${1:?sdk} module=${2:?module} directory=${3:?directory}
resources=$(swift sdk configure --show-configuration "$sdk" wasm32-unknown-wasip1 | sed -n 's/^swiftStaticResourcesPath: //p')
python3 "$here/language_packs.py" --check "$module"
python3 "$here/language_packs.py" "$resources/wasi/lib_FoundationICU.a" "$directory"
