#!/usr/bin/env bash
# Type-checks glass_kit and valdi_tsx_app (sources and specs). Needs `npm ci` in valdi_glass/.
set -euo pipefail
exec node "$(dirname "${BASH_SOURCE[0]}")/kit_specs/check_types.cjs" "$@"
