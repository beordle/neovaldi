#!/usr/bin/env bash
# Holds what is left of the skip_drawing fork to its recorded difference from the upstream
# drawing trees until it is dissolved into them (see valdi_glass/PLAN.md, B).
#
# The glass drawing backend (--valdi_drawing_backend=glass) compiles the upstream sources.
# valdi_glass/skip_drawing/src holds only what it compiles in their place or next to them:
#   override  a file with an upstream file at the same path, which it replaces. It must differ
#             from it: an identical copy belongs to upstream alone and fails the check.
#   sibling   X_glass.cpp, compiled in place of the upstream X.cpp.
#   glass     a file with no upstream counterpart.
# Each is recorded in skip_drawing_drift.allowlist, overrides and siblings with the size of
# their difference from upstream, so that a file drifting further is seen too. The check also
# holds glass_backend.bzl, which tells the upstream BUILD files what to leave out, to the same
# set of files. A change that is meant to widen or narrow the fork updates the allowlist in the
# same commit: run with --update.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
allowlist="$root/valdi_glass/tools/skip_drawing_drift.allowlist"
bzl="valdi_glass/skip_drawing/glass_backend.bzl"
cd "$root"

# Fork directory, the upstream directory it mirrors, and the upstream package the paths in
# glass_backend.bzl are relative to.
pairs=(
  "valdi_glass/skip_drawing/src/snap_drawing snap_drawing/src/snap_drawing snap_drawing"
  "valdi_glass/skip_drawing/src/valdi/snap_drawing valdi/src/valdi/snap_drawing valdi"
)

diff_size() {
  # diff exits 1 when the files differ, which is the expected case.
  { diff "$1" "$2" || true; } | wc -l | tr -d ' '
}

current() {
  local fork upstream package file rel
  for pair in "${pairs[@]}"; do
    read -r fork upstream package <<<"$pair"
    while IFS= read -r file; do
      rel="${file#"$fork"/}"
      if [[ -f "$upstream/$rel" ]]; then
        if cmp -s "$file" "$upstream/$rel"; then
          echo "identical $file"
        else
          echo "override $file $(diff_size "$upstream/$rel" "$file")"
        fi
      elif [[ "$rel" == *_glass.cpp && -f "$upstream/${rel%_glass.cpp}.cpp" ]]; then
        echo "sibling $file $(diff_size "$upstream/${rel%_glass.cpp}.cpp" "$file")"
      else
        echo "glass $file"
      fi
    done < <(find "$fork" -type f)
  done | LC_ALL=C sort
}

# The entries of one list in glass_backend.bzl, as upstream paths.
bzl_list() {
  local name="$1" package="$2"
  awk -v name="$name" '
    $0 ~ "^" name " = \\[" { inside = 1; next }
    inside && /^\]/ { inside = 0 }
    inside && match($0, /"[^"]+"/) { print substr($0, RSTART + 1, RLENGTH - 2) }
  ' "$bzl" | sed "s#^#$package/#" | LC_ALL=C sort
}

# What the directory says those lists should be.
expected_list() {
  local kind="$1" fork="$2" upstream="$3"
  current | awk -v kind="$kind" '$1 == kind { print $2 }' | grep "^$fork/" | sed \
    -e "s#^$fork/#$upstream/#" -e 's#_glass\.cpp$#.cpp#' | LC_ALL=C sort || true
}

check_bzl() {
  local failed=0 fork upstream package
  for spec in \
    "override SNAP_DRAWING_GLASS_OVERRIDES 0" \
    "sibling SNAP_DRAWING_GLASS_SIBLINGS 0" \
    "override VALDI_SNAP_DRAWING_GLASS_OVERRIDES 1"; do
    read -r kind name index <<<"$spec"
    read -r fork upstream package <<<"${pairs[$index]}"
    if ! diff -u --label "$name in $bzl" --label "valdi_glass/skip_drawing/src" \
      <(bzl_list "$name" "$package") <(expected_list "$kind" "$fork" "$upstream"); then
      failed=1
    fi
  done
  # A file upstream needs and the glass backend leaves out must still exist upstream.
  while IFS= read -r file; do
    if [[ ! -f "$file" ]]; then
      echo "$bzl: SNAP_DRAWING_SKIA_ONLY lists $file, which does not exist."
      failed=1
    fi
  done < <(bzl_list SNAP_DRAWING_SKIA_ONLY snap_drawing)
  return $failed
}

if [[ "${1:-}" == "--update" ]]; then
  current >"$allowlist"
  echo "Wrote $(wc -l <"$allowlist") entries to ${allowlist#"$root"/}."
  exit 0
fi

status=0
if current | grep '^identical '; then
  echo
  echo "These files are identical to their upstream file. The glass backend compiles the"
  echo "upstream one: delete the copy, and its entry in $bzl."
  status=1
fi

if ! diff -u "$allowlist" <(current | grep -v '^identical ' || true); then
  echo
  echo "The skip_drawing fork no longer differs from upstream in the recorded way."
  echo "A '+' line is a new or larger difference: make the change in the upstream tree, or,"
  echo "if the fork is meant to differ there, run $0 --update and commit the result."
  echo "A '-' line is a difference that is gone: run --update to record it."
  status=1
fi

if ! check_bzl; then
  echo
  echo "$bzl does not list the files that valdi_glass/skip_drawing/src holds."
  echo "A '-' line is listed and not there; a '+' line is there and not listed."
  status=1
fi

if [[ $status -ne 0 ]]; then
  exit 1
fi
echo "skip_drawing drift: $(wc -l <"$allowlist") recorded files, none new, none identical to upstream."
