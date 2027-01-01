#!/usr/bin/env bash
# Stages web/ as the static site to deploy.
#
#   stage_web_dist.sh [outDir] [webSrcDir]
#
#   outDir     where the site goes (default .cloudflare/web-dist); replaced if it exists
#   webSrcDir  the page's sources (default valdi_glass/web); another copy of them is for checks
#              that need two different builds (tools/release_switch_check.mjs)
#
# What it writes:
#
#   b/<BUILD_ID>/...       the whole build: every file of web/ but sw.js, with index.html naming
#                          the build. BUILD_ID is a hash of the files, so a path under b/ never
#                          names two different contents, and may be cached for good.
#   index.html             the same bytes as b/<BUILD_ID>/index.html: the one file that says
#   manifest.webmanifest   which build is live, and what a browser or a home screen asks for by
#   icons/                 a fixed name. Copies of the build's own.
#   sw.js                  the service worker, stamped with the build's id and file lists
#   _headers               how long each of these may be cached, for a host that reads the file
#
# A page loads index.html and from it only files under b/<BUILD_ID>/, each asked for relative to
# the one that needs it, so everything a page runs is one build's, whatever a cache or a release
# in progress does. A release replaces b/<old>/ with b/<new>/: a page that was still loading the
# old build finds its files gone and reloads into the new one (see web/index.html).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
OUT_DIR="${1:-${REPO_ROOT}/.cloudflare/web-dist}"
WEB_SRC="${2:-${REPO_ROOT}/valdi_glass/web}"

# The files a browser asks for by a fixed name, at the top of the site.
ENTRY_FILES=(
  "index.html"
  "manifest.webmanifest"
  "icons/icon.svg"
  "icons/icon-192.png"
  "icons/icon-512.png"
  "icons/apple-touch-icon.png"
)

# The page reads the scene out of Wasm memory by the layout in abi/scene_abi.json. Nothing is
# staged while the compositor, the shader or the engine sources disagree with it.
node "${SCRIPT_DIR}/gen_scene_abi.mjs" --check
# Nor while what is generated from the effect packages is not of the packages as they are.
node "${SCRIPT_DIR}/gen_effects.mjs" --check
# Nor while the WebGL shaders are not those of the shader source.
node "${SCRIPT_DIR}/gen_webgl_shaders.mjs" --check

rm -rf "${OUT_DIR}"
mkdir -p "${OUT_DIR}"
# Absolute from here on: later steps run from inside the staged tree.
OUT_DIR="$(cd "${OUT_DIR}" && pwd)"
STAGING="${OUT_DIR}/b/staging"
mkdir -p "${STAGING}"

# Copy all static web assets while dereferencing relative symlinks (e.g. valdi_glass.wgsl)
cp -RL "${WEB_SRC}/." "${STAGING}/"
find "${STAGING}" -name '.DS_Store' -delete
mv "${STAGING}/sw.js" "${OUT_DIR}/sw.source.js"

# Sanity-check critical assets before deployment
for required in \
  "${ENTRY_FILES[@]}" \
  "main.mjs" \
  "page_viewport.mjs" \
  "page_engine.mjs" \
  "page_input.mjs" \
  "page_tilt.mjs" \
  "page_text_input.mjs" \
  "page_keyboard.mjs" \
  "page_network.mjs" \
  "page_accessibility.mjs" \
  "page_appearance.mjs" \
  "page_debug.mjs" \
  "page_frame_loop.mjs" \
  "page_service_worker.mjs" \
  "scene_compositor.mjs" \
  "shader_stages.mjs" \
  "rhi_webgpu.mjs" \
  "rhi_webgl2.mjs" \
  "shaders_webgl2.mjs" \
  "effects.generated.mjs" \
  "emoji_raster.mjs" \
  "system_font_raster.mjs" \
  "scene_abi.mjs" \
  "valdi_glass.wgsl" \
  "wasm/neovaldi_wasm_bin.js" \
  "wasm/neovaldi_wasm_bin.wasm" \
  "fonts/Inter.ttf" \
  "fonts/RobotoMono.ttf" \
  "fonts/NotoSymbols.ttf"; do
  if [[ ! -s "${STAGING}/${required}" ]]; then
    echo "ERROR: missing or empty required web asset: ${WEB_SRC}/${required}" >&2
    exit 1
  fi
done

if command -v sha256sum >/dev/null 2>&1; then
  sha256() { sha256sum "$@"; }
else
  sha256() { shasum -a 256 "$@"; }
fi
SHELL_FILES="$(cd "${STAGING}" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)"
if printf '%s' "${SHELL_FILES}" | grep -q "[^A-Za-z0-9._/-]"; then
  echo "ERROR: a staged file name has characters the service worker file list cannot carry" >&2
  exit 1
fi
# The id is a hash of every file as it is in web/, before any is stamped. The worker's own source
# is part of it: a change to the worker alone is then a new build with its own directory and
# cache, never a second worker writing to a cache the first one is serving.
BUILD_ID="$( { cd "${STAGING}" && printf '%s\n' "${SHELL_FILES}" | while IFS= read -r f; do sha256 "${f}"; done; sha256 < "${OUT_DIR}/sw.source.js"; } | sha256 | cut -c1-16)"
BUILD_DIR="${OUT_DIR}/b/${BUILD_ID}"
mv "${STAGING}" "${BUILD_DIR}"

# The document names its build; that is all that ties it to b/<BUILD_ID>/ (see web/index.html).
awk -v id="${BUILD_ID}" '
  /<meta name="neovaldi-build" content="dev" \/>/ { sub(/content="dev"/, "content=\"" id "\""); stamped++ }
  { print }
  END { exit !(stamped == 1) }
' "${WEB_SRC}/index.html" > "${BUILD_DIR}/index.html" || {
  echo "ERROR: web/index.html no longer has the neovaldi-build line this script stamps" >&2
  exit 1
}

for entry in "${ENTRY_FILES[@]}"; do
  mkdir -p "$(dirname "${OUT_DIR}/${entry}")"
  cp "${BUILD_DIR}/${entry}" "${OUT_DIR}/${entry}"
done

# Stamp the service worker with this build: its id, the files of its directory, and the ones of
# them served at the top of the site. The worker fetches the directory into one cache named
# after the id, so a deploy is installed and served as a whole (see web/sw.js).
json_list() { sed 's|.*|"&"|' | paste -sd, -; }
# The renderer of maps and the lists of words are only fetched by an app that needs them.
SHELL_LIST="$(printf '%s\n' "${SHELL_FILES}" | grep -v -e '^maplibre/' -e '^words/' | json_list)"
ENTRY_LIST="$(printf '%s\n' "${ENTRY_FILES[@]}" | json_list)"
awk -v id="${BUILD_ID}" -v list="${SHELL_LIST}" -v entry="${ENTRY_LIST}" '
  /^const BUILD_ID = / { print "const BUILD_ID = \047" id "\047;"; ids++; next }
  /^const SHELL = /    { print "const SHELL = [" list "];"; lists++; next }
  /^const ENTRY = /    { print "const ENTRY = [" entry "];"; entries++; next }
  { print }
  END { exit !(ids == 1 && lists == 1 && entries == 1) }
' "${OUT_DIR}/sw.source.js" > "${OUT_DIR}/sw.js" || {
  echo "ERROR: web/sw.js no longer has the BUILD_ID, SHELL and ENTRY lines this script stamps" >&2
  exit 1
}
rm "${OUT_DIR}/sw.source.js"

# Cache lifetimes, in the _headers format Cloudflare reads from a directory of static assets (the
# file itself is not served). A build's directory never changes, so it is kept for a year without
# asking; everything else is asked about every time, or a browser would go on naming a build that
# is no longer there.
cat > "${OUT_DIR}/_headers" <<'HEADERS'
/b/*
  Cache-Control: public, max-age=31536000, immutable

/
  Cache-Control: no-cache

/index.html
  Cache-Control: no-cache

/sw.js
  Cache-Control: no-cache

/manifest.webmanifest
  Cache-Control: no-cache

/icons/*
  Cache-Control: no-cache
HEADERS

chmod -R u+rwX,go+rX "${OUT_DIR}"
echo "Staged NeoValdi WebGPU static site to ${OUT_DIR} (build ${BUILD_ID})"
