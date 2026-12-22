#!/usr/bin/env bash
set -euo pipefail

# Build NeoValdi 1:1 Isomorphic Wasm + WebGPU Bundle:
#   Official Valdi C++ Runtime + QuickJS + C++ Yoga + Zero-Skia skip_drawing
#   + FreeType 2 + HarfBuzz 12.2 + TahoeGlassApp.tsx -> valdi_glass/web/wasm/
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WEB_WASM_DIR="$REPO_ROOT/valdi_glass/web/wasm"

if [ -z "${BAZEL:-}" ]; then
    if [ -x "/opt/homebrew/Cellar/bazel/8.3.0/libexec/bin/bazel-real" ]; then
        BAZEL="/opt/homebrew/Cellar/bazel/8.3.0/libexec/bin/bazel-real"
    else
        BAZEL="$(command -v bazel)"
    fi
fi

echo "[1/2] Compiling NeoValdi Wasm (Valdi + QuickJS + C++ Yoga + skip_drawing + TahoeGlassApp.tsx)..."
(cd "$REPO_ROOT" && "$BAZEL" build \
    --valdi_js_engine=quickjs \
    --copt=-Wno-array-bounds \
    --copt=-Wno-deprecated-pragma \
    --copt=-Wno-ignored-attributes \
    --per_file_copt='.*Future_c\.cpp$@-fexceptions' \
    --per_file_copt='.*Logger\.cpp$@-fexceptions' \
    //valdi_glass/valdi_backend:neovaldi_wasm)

echo "[2/2] Staging neovaldi_wasm_bin.{js,wasm} -> valdi_glass/web/wasm/..."
mkdir -p "$WEB_WASM_DIR"
BIN_DIR="$REPO_ROOT/bazel-bin/valdi_glass/valdi_backend"
cp -f "$BIN_DIR/neovaldi_wasm_bin.js" "$WEB_WASM_DIR/neovaldi_wasm_bin.js"
cp -f "$BIN_DIR/neovaldi_wasm_bin.wasm" "$WEB_WASM_DIR/neovaldi_wasm_bin.wasm"
ls -lh "$WEB_WASM_DIR/neovaldi_wasm_bin.js" "$WEB_WASM_DIR/neovaldi_wasm_bin.wasm"
echo "[DONE] Open http://127.0.0.1:8765/neovaldi.html in any WebGPU browser!"
