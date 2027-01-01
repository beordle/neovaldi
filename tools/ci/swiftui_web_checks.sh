#!/usr/bin/env bash
#
# Builds valdi_swiftui for the web and uses it there: the system modules that Swift lacks on the web, in
# Node; then the demo on the engine's page, in Chromium, as a person would, and its colors.
#
#   swiftui_web_checks.sh [screenshots]
#
# Needs Swift with its Wasm SDK, `npm ci` in valdi_glass/, and Playwright's Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
shots=${1:-$(mktemp -d)}
port=${PORT:-8793}
mkdir -p "$shots"
valdi_swiftui/tools/check_web_system.sh

site=$(mktemp -d)
valdi_swiftui/tools/stage_web.sh "$site"
python3 valdi_glass/tools/serve_webgpu.py "$site" "$port" --isolated >/dev/null 2>&1 &
server=$!
trap 'kill "$server"; rm -rf "$site"' EXIT
curl --silent --fail --retry 20 --retry-connrefused --retry-delay 1 --output /dev/null "http://localhost:$port/"

failed=()
for check in demo_journey compositing looks; do
  echo "== $check"
  node "valdi_swiftui/tools/$check.mjs" "http://localhost:$port" --out "$shots" || failed+=("$check")
done
# What the system's modules, maps, files and charts in space do, and what is spoken: each opens its page of the demo.
for check in assisted places system media device map files space; do
  echo "== $check"
  node "valdi_swiftui/tools/${check}_check.mjs" "http://localhost:$port" "$shots" || failed+=("$check")
done
if [ ${#failed[@]} -gt 0 ]; then
  echo "failed: ${failed[*]}" >&2
  exit 1
fi
