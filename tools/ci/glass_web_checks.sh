#!/usr/bin/env bash
#
# Stages valdi_glass/web as it is deployed and checks it in Chromium: it runs, installs and starts
# offline; it does not draw at rest nor work more than its budget in a scroll; the composer moves smoothly.
# None of this measures time, so the machine's speed does not matter.
#
# Needs `npm ci` in valdi_glass/, and Playwright's Chromium.
set -euo pipefail
cd "$(dirname "$0")/../.."
port=${PORT:-8792}
site=$(mktemp -d)
valdi_glass/tools/stage_web_dist.sh "$site"
python3 valdi_glass/tools/serve_webgpu.py "$site" "$port" >/dev/null 2>&1 &
server=$!
trap 'kill "$server"; rm -rf "$site"' EXIT
curl --silent --fail --retry 20 --retry-connrefused --retry-delay 1 --output /dev/null "http://localhost:$port/"

failed=()
for check in pwa_offline_check visual/work_smoke visual/passage_smoke; do
  echo "== $check"
  node "valdi_glass/tools/$check.mjs" "http://localhost:$port" || failed+=("$check")
done
if [ ${#failed[@]} -gt 0 ]; then
  echo "failed: ${failed[*]}" >&2
  exit 1
fi
