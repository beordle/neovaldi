#!/bin/bash
# Builds the check of the web's system modules and runs it in Node. Needs Swift's Wasm SDK (`swift sdk list`).
set -euo pipefail
cd "$(dirname "$0")/../web_system"
scratch=${SCRATCH:-.build}
sdk=${SWIFT_WASM_SDK:-$(swift sdk list | grep -m1 -E '_wasm$')}
swift build --swift-sdk "$sdk" --scratch-path "$scratch" --product WebSystemCheck -Xswiftc -Xclang-linker -Xswiftc -mexec-model=reactor -Xlinker --export=__main_argc_argv
node --no-warnings --input-type=module -e '
import { WASI } from "node:wasi";
import { readFile } from "node:fs/promises";
const wasi = new WASI({ version: "preview1", args: ["WebSystemCheck"], returnOnExit: false });
let timer;
const wake = (milliseconds) => { clearTimeout(timer); timer = setTimeout(() => instance.exports.web_tasks_run(), milliseconds); };
const { instance } = await WebAssembly.instantiate(await readFile(process.argv[1]), { ...wasi.getImportObject(), web_system: { wake } });
wasi.initialize({ exports: { memory: instance.exports.memory } });
instance.exports._initialize();
instance.exports.web_tasks_install();
instance.exports.__main_argc_argv(0, 0);
' "$(swift build --swift-sdk "$sdk" --scratch-path "$scratch" --show-bin-path)/WebSystemCheck.wasm" | tee "$scratch/check.log"
grep -q "all passed" "$scratch/check.log" # A task that nobody resumes ends without a word.
