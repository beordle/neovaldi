#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
WEB_SRC="${REPO_ROOT}/valdi_glass/web"
OUT_DIR="${1:-${REPO_ROOT}/.cloudflare/web-dist}"

# The page reads the scene out of Wasm memory by the layout in abi/scene_abi.json. Nothing is
# staged while the compositor, the shader or the engine sources disagree with it.
node "${SCRIPT_DIR}/gen_scene_abi.mjs" --check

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
  "main.mjs" \
  "page_viewport.mjs" \
  "page_engine.mjs" \
  "page_input.mjs" \
  "page_text_input.mjs" \
  "page_keyboard.mjs" \
  "page_accessibility.mjs" \
  "page_appearance.mjs" \
  "page_debug.mjs" \
  "page_frame_loop.mjs" \
  "page_service_worker.mjs" \
  "rhi_webgpu.mjs" \
  "emoji_raster.mjs" \
  "scene_abi.mjs" \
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

# Stamp the service worker with this build: an id hashed from every staged file, and the list of
# the files it serves. The worker fetches the list into one cache named after the id, so a deploy is
# installed and served as a whole (see web/sw.js).
if command -v sha256sum >/dev/null 2>&1; then
  sha256() { sha256sum "$@"; }
else
  sha256() { shasum -a 256 "$@"; }
fi
SHELL_FILES="$(cd "${OUT_DIR}" && find . -type f ! -name 'sw.js' | sed 's|^\./||' | LC_ALL=C sort)"
if printf '%s' "${SHELL_FILES}" | grep -q "[^A-Za-z0-9._/-]"; then
  echo "ERROR: a staged file name has characters the service worker file list cannot carry" >&2
  exit 1
fi
# The worker's own source (sw.js as copied, before it is stamped) is part of the id: a change to
# the worker alone is then a new build with its own cache, never a second worker writing to a
# cache the first one is serving.
BUILD_ID="$(cd "${OUT_DIR}" && printf '%s\n' "${SHELL_FILES}" sw.js | while IFS= read -r f; do sha256 "${f}"; done | sha256 | cut -c1-16)"
SHELL_LIST="$(printf '%s\n' "${SHELL_FILES}" | sed 's|.*|"&"|' | paste -sd, -)"
awk -v id="${BUILD_ID}" -v list="${SHELL_LIST}" '
  /^const BUILD_ID = / { print "const BUILD_ID = \047" id "\047;"; ids++; next }
  /^const SHELL = /    { print "const SHELL = [" list "];"; lists++; next }
  { print }
  END { exit !(ids == 1 && lists == 1) }
' "${WEB_SRC}/sw.js" > "${OUT_DIR}/sw.js" || {
  echo "ERROR: web/sw.js no longer has the BUILD_ID and SHELL lines this script stamps" >&2
  exit 1
}

chmod -R u+rwX,go+rX "${OUT_DIR}"
echo "Staged NeoValdi WebGPU static site to ${OUT_DIR} (build ${BUILD_ID})"
