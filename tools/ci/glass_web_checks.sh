#!/usr/bin/env bash
#
# Checks the page of valdi_glass/web in Chromium: it runs, installs and starts
# offline; it does not draw at rest nor work more than its budget in a scroll; the composer moves smoothly.
# None of this measures time, so the machine's speed does not matter.
#
# Needs `npm ci` in valdi_glass/, and Playwright's Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
port=${PORT:-8792}
site=$(mktemp -d)
servers=()
trap 'kill "${servers[@]}"; rm -rf "$site"' EXIT
serve() {
  python3 valdi_glass/tools/serve_webgpu.py "$1" "$2" >/dev/null 2>&1 &
  servers+=("$!")
  curl --silent --fail --retry 20 --retry-connrefused --retry-delay 1 --output /dev/null "http://localhost:$2/"
}
failed=()
check() {
  echo "== $1"
  node "valdi_glass/tools/$1.mjs" "$2" || failed+=("$1")
}

# As it is deployed.
valdi_glass/tools/stage_web_dist.sh "$site"
serve "$site" "$port"
check pwa_offline_check "http://localhost:$port"

# As it is in the repository, where the checks find the page's modules beside it.
serve valdi_glass/web "$((port + 1))"
check visual/work_smoke "http://localhost:$((port + 1))"
check visual/passage_smoke "http://localhost:$((port + 1))"

if [ ${#failed[@]} -gt 0 ]; then
  echo "failed: ${failed[*]}" >&2
  exit 1
fi
