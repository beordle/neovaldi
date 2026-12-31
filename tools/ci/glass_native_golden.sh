#!/usr/bin/env bash
#
# Draws fixed scenes with the native renderer (src/glass_renderer.cpp, src/rhi_vulkan.cpp) on a software
# Vulkan and compares them with the records in valdi_glass/tools/native_golden, for the desktop's and
# Android's profile of it, in the mode the renderer runs in by default: planned, with kept layers.
#
# Needs naga (naga-cli), the Vulkan headers and loader, `npm ci` in valdi_glass/ and Playwright's
# Chromium, whose SwiftShader is the device. The records are of that one: valdi_glass/package.json
# pins it, and another version may round differently.
set -euo pipefail
cd "$(dirname "$0")/../../valdi_glass"
out=${1:-build/native_golden_out}
chromium=$(node -p 'require("playwright").chromium.executablePath()')
export VK_ICD_FILENAMES=${VK_ICD_FILENAMES:-$(dirname "$chromium")/vk_swiftshader_icd.json}

tools/native_golden/build.sh build/native_golden
VALDI_GLASS_MOBILE_PROFILE=1 tools/native_golden/build.sh build/native_golden_mobile

running=()
for profile in desktop mobile; do
  built=build/native_golden
  [ "$profile" = mobile ] && built=build/native_golden_mobile
  mkdir -p "$out/$profile"
  "$built/native_golden" --spv build/spv --out "$out/$profile" --retained \
    --check "tools/native_golden/golden_${profile}_retained.txt" > "$out/$profile.log" 2>&1 &
  running+=("$profile:$!")
done
status=0
for run in "${running[@]}"; do
  if wait "${run#*:}"; then echo "${run%:*}: same as recorded"; else
    status=1
    echo "${run%:*}: differs" >&2
    tail -n 60 "$out/${run%:*}.log" >&2
  fi
done
exit "$status"
