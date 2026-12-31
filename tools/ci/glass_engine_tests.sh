#!/usr/bin/env bash
#
# The tests of valdi_glass, in the configuration it ships in (`build:glass` in .bazelrc): the scene and
# its planner, the host core, the component library in the real runtime, and the layer tree, upstream's
# tests of it included, on the glass drawing backend.
set -euo pipefail
cd "$(dirname "$0")/../.."
bazel=${BAZEL:-$(command -v bazelisk || command -v bazel)}

# //valdi_glass/... is every test there is, a new one too. The two after it are `manual`, because they
# need the glass backend, which a plain `bazel test //...` does not have.
"$bazel" test --config=glass --build_tests_only --keep_going --test_output=errors \
  //valdi_glass/... \
  //valdi_glass/skip_drawing:scene_builder_test \
  //snap_drawing:test_glass
