#!/usr/bin/env bash
#
# Builds the gallery's framework for iPhones, shaders included: valdi_glass/ios and everything under it.
# Needs a Mac with Xcode, node and naga (naga-cli).
set -euo pipefail
cd "$(dirname "$0")/../.."
bazel=${BAZEL:-$(command -v bazelisk || command -v bazel)}
node valdi_glass/tools/compile_shaders.mjs
cp valdi_glass/build/valdi_glass_ios.metallib valdi_glass/ios/
"$bazel" build --config=glass_ios //valdi_glass/ios/gallery:NeoValdi
