#!/bin/bash
# Builds the check of the web's system modules and runs it in Node. Needs Swift's Wasm SDK (`swift sdk list`).
set -euo pipefail
cd "$(dirname "$0")/../web_system"
scratch=${SCRATCH:-.build}
sdk=${SWIFT_WASM_SDK:-$(swift sdk list | grep -m1 -E '_wasm$')}
swift build --swift-sdk "$sdk" --scratch-path "$scratch" --product WebSystemCheck -Xswiftc -Xclang-linker -Xswiftc -mexec-model=reactor -Xlinker --export=__main_argc_argv
module="$(swift build --swift-sdk "$sdk" --scratch-path "$scratch" --show-bin-path)/WebSystemCheck.wasm"
../tools/sdk_language_packs.sh "$sdk" "$module" "$scratch/languages"
node --no-warnings ../tools/web_system_host.mjs "$module" "$scratch/languages" | tee "$scratch/check.log"
grep -q "all passed" "$scratch/check.log" # A task that nobody resumes ends without a word.
