#!/usr/bin/env bash
# Runs the specs of glass_kit and valdi_tsx_app in node. Needs `npm ci` in valdi_glass/.
set -euo pipefail
exec node "$(dirname "${BASH_SOURCE[0]}")/kit_specs/run_specs.cjs" "$@"
