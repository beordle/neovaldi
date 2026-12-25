#!/bin/bash
# Builds the native golden-image tool and the SPIR-V it needs, without Bazel.
#   tools/native_golden/build.sh [build-dir]        (default: build/native_golden)
# Needs: a C++20 compiler, node, naga (naga-cli) on PATH, the Vulkan headers, libvulkan.so.1.
# Set VULKAN_INCLUDE to the directory that holds vulkan/vulkan.h when it is not in /usr/include;
# see README.md for where to get one.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="${1:-$root/build/native_golden}"
cxx="${CXX:-clang++}"
mkdir -p "$out"

inc=()
if [ -n "${VULKAN_INCLUDE:-}" ]; then
  [ -f "$VULKAN_INCLUDE/vulkan/vulkan.h" ] || { echo "VULKAN_INCLUDE has no vulkan/vulkan.h: $VULKAN_INCLUDE" >&2; exit 1; }
  inc=(-isystem "$VULKAN_INCLUDE")
elif [ ! -f /usr/include/vulkan/vulkan.h ]; then
  echo "No Vulkan headers: set VULKAN_INCLUDE (see tools/native_golden/README.md)." >&2; exit 1
fi

# The loader has no libvulkan.so development link on a machine without libvulkan-dev.
vk_lib="-lvulkan"
if ! echo 'int main(){}' | "$cxx" -x c++ - -lvulkan -o "$out/.probe" 2>/dev/null; then vk_lib="-l:libvulkan.so.1"; fi
rm -f "$out/.probe"

# VALDI_GLASS_MOBILE_PROFILE=1 builds the renderer with the choices it makes on Android (RGBA8
# sRGB targets, a pyramid that is only downsampled into mip views) instead of the desktop ones.
defs=(-DVALDI_GLASS_HAS_VULKAN=1)
[ "${VALDI_GLASS_MOBILE_PROFILE:-0}" = 1 ] && defs+=(-DVALDI_GLASS_MOBILE_PROFILE=1)

"$cxx" -std=c++20 -O2 -Wall -Wextra -Wno-unused-parameter -Wno-missing-field-initializers \
  "${defs[@]}" -I"$root/include" "${inc[@]}" \
  "$here/native_golden.cpp" \
  "$root/src/glass_renderer.cpp" "$root/src/rhi_vulkan.cpp" "$root/src/scene.cpp" "$root/src/aurora.cpp" "$root/src/light_transport.cpp" "$root/src/frame_plan.cpp" \
  "$root/src/image_textures.cpp" "$root/src/text_atlas.cpp" "$root/src/text_atlas_wasm.cpp" \
  $vk_lib -o "$out/native_golden"

# WGSL -> SPIR-V (build/spv), the same step the Android package runs.
(cd "$root" && node tools/compile_shaders.mjs >/dev/null)
echo "built $out/native_golden; shaders in $root/build/spv"
