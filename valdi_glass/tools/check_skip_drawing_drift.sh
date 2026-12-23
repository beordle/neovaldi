#!/usr/bin/env bash
# Holds the skip_drawing fork to its recorded difference from the upstream
# drawing trees until it is collapsed back into them (see valdi_glass/PLAN.md, B).
#
# Compares the two mirrored directory pairs and fails when the set of files
# that differ, or exist on one side only, or the size of a difference,
# is not what skip_drawing_drift.allowlist records. A change that is meant to widen or narrow the
# fork updates the allowlist in the same commit: run with --update.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
allowlist="$root/valdi_glass/tools/skip_drawing_drift.allowlist"
cd "$root"

current() {
  local fork upstream
  for pair in \
    "valdi_glass/skip_drawing/src/snap_drawing snap_drawing/src/snap_drawing" \
    "valdi_glass/skip_drawing/src/valdi/snap_drawing valdi/src/valdi/snap_drawing"; do
    read -r fork upstream <<<"$pair"
    # diff exits 1 when the trees differ, which is the expected case.
    { diff -rq "$fork" "$upstream" || true; } | sed -E \
      -e "s#^Files ([^ ]+) and ([^ ]+) differ\$#differs \1 \2#" \
      -e "s#^Only in ($fork[^:]*): (.*)\$#fork-only \1/\2#" \
      -e "s#^Only in ($upstream[^:]*): (.*)\$#upstream-only \1/\2#"
  done | while read -r kind first second; do
    if [[ "$kind" == differs ]]; then
      # The size of the difference, so that a file drifting further is seen too.
      echo "differs $first $({ diff "$first" "$second" || true; } | wc -l | tr -d ' ')"
    else
      echo "$kind $first"
    fi
  done | LC_ALL=C sort
}

if [[ "${1:-}" == "--update" ]]; then
  current >"$allowlist"
  echo "Wrote $(wc -l <"$allowlist") entries to ${allowlist#"$root"/}."
  exit 0
fi

if ! diff -u "$allowlist" <(current); then
  echo
  echo "The skip_drawing fork no longer differs from upstream in the recorded way."
  echo "A '+' line is a new difference: make the same change in both trees, or,"
  echo "if the fork is meant to differ there, run $0 --update and commit the result."
  echo "A '-' line is a difference that is gone: run --update to record it."
  exit 1
fi
echo "skip_drawing drift: $(wc -l <"$allowlist") recorded differences, none new."
