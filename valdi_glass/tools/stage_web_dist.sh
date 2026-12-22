#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
WEB_SRC="${REPO_ROOT}/valdi_glass/web"
OUT_DIR="${1:-${REPO_ROOT}/.cloudflare/web-dist}"

rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}"

# Copy all static web assets while dereferencing relative symlinks (e.g. valdi_glass.wgsl)
cp -RL "${WEB_SRC}/." "${OUT_DIR}/"
find "${OUT_DIR}" -name '.DS_Store' -delete

# Sanity-check critical assets before deployment
for required in \
  "index.html" \
  "manifest.webmanifest" \
  "sw.js" \
  "icons/icon-192.png" \
  "icons/icon-512.png" \
  "icons/apple-touch-icon.png" \
  "rhi_webgpu.mjs" \
  "valdi_glass.wgsl" \
  "wasm/neovaldi_wasm_bin.js" \
  "wasm/neovaldi_wasm_bin.wasm" \
  "fonts/Roboto-Regular.ttf" \
  "fonts/NotoSansSC-UI.otf" \
  "fonts/NotoSymbols.ttf"; do
  if [[ ! -s "${OUT_DIR}/${required}" ]]; then
    echo "ERROR: missing or empty required web asset: ${OUT_DIR}/${required}" >&2
    exit 1
  fi
done

chmod -R u+rwX,go+rX "${OUT_DIR}"
echo "Staged NeoValdi WebGPU static site to ${OUT_DIR}"
