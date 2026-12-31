#!/usr/bin/env bash
#
# The tests of valdi_glass, in two parts that build the runtime differently:
#
#   glass_engine_tests.sh engine   the scene and its planner, the host core and the layer tree, upstream's tests of it
#                                  included, on the glass drawing backend (`build:glass` in .bazelrc)
#   glass_engine_tests.sh kit      the specs of the component library and the gallery in the real runtime. That is the
#                                  standalone one, which draws with Skia. The engine is the Web's: Hermes, the default,
#                                  does not change the case of strings with other than ASCII letters on Linux.
set -euo pipefail
cd "$(dirname "$0")/../.."
bazel=${BAZEL:-$(command -v bazelisk || command -v bazel)}

case "${1:-}" in
  engine)
    # Every test there is but the kit's, a new one too. The two named are `manual`: they need the glass backend, which
    # a plain `bazel test //...` does not have.
    "$bazel" test --config=glass --build_tests_only --keep_going --test_output=errors -- \
      //valdi_glass/... -//valdi_glass/glass_kit/... -//valdi_glass/valdi_tsx_app/... \
      //valdi_glass/skip_drawing:scene_builder_test \
      //snap_drawing:test_glass
    ;;
  kit)
    "$bazel" test --valdi_js_engine=quickjs --keep_going --test_output=errors \
      //valdi_glass/glass_kit:test //valdi_glass/valdi_tsx_app:test
    ;;
  *)
    echo "usage: $0 engine|kit" >&2
    exit 2
    ;;
esac
