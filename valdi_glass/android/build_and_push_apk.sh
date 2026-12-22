#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
NDK="$SDK/ndk/27.1.12297006"
BUILD_TOOLS="$SDK/build-tools/36.0.0"
PLATFORM="$SDK/platforms/android-36"
ADB="$SDK/platform-tools/adb"

OUT_DIR="$ROOT_DIR/build/android_arm64"
APK_STAGE="$OUT_DIR/apk_stage"
mkdir -p "$OUT_DIR" "$APK_STAGE"

echo "[1/5] Cross-compiling libvaldi_glass_android.so (arm64-v8a, API 29, Vulkan 1.1 + QuickJS-NG)..."
cmake -S "$ROOT_DIR/android" -B "$OUT_DIR/native" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI=arm64-v8a \
    -DANDROID_PLATFORM=android-29 \
    -DCMAKE_BUILD_TYPE=Release
ninja -C "$OUT_DIR/native" valdi_glass_android

echo "[2/5] Compiling Java sources -> classes.dex (javac + d8)..."
rm -rf "$APK_STAGE/classes" "$APK_STAGE/dex" "$APK_STAGE/assets" "$APK_STAGE/lib"
mkdir -p "$APK_STAGE/classes" "$APK_STAGE/dex" "$APK_STAGE/assets/spv" "$APK_STAGE/lib/arm64-v8a"

javac --release 11 -classpath "$PLATFORM/android.jar" \
    -d "$APK_STAGE/classes" \
    "$ROOT_DIR/android/app/java/com/valdiglass/MainActivity.java" \
    "$ROOT_DIR/android/app/java/com/valdiglass/ValdiGlassSurfaceView.java"

"$BUILD_TOOLS/d8" --min-api 29 --lib "$PLATFORM/android.jar" \
    --output "$APK_STAGE/dex" \
    "$APK_STAGE/classes/com/valdiglass/"*.class

echo "[3/5] Compiling SSOT WGSL shaders (naga -> 23 SPIR-V) + bundling 21-Control Valdi TSX..."
node "$ROOT_DIR/tools/compile_shaders.mjs"
node "$ROOT_DIR/tools/bundle_jscore.mjs"
cp "$OUT_DIR/native/libvaldi_glass_android.so" "$APK_STAGE/lib/arm64-v8a/"
cp "$NDK/toolchains/llvm/prebuilt/darwin-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$APK_STAGE/lib/arm64-v8a/" 2>/dev/null || true
cp "$ROOT_DIR/build/spv/"*.spv "$APK_STAGE/assets/spv/"
cp "$ROOT_DIR/build/valdi_gallery_jscore.js" "$APK_STAGE/assets/valdi_gallery_jscore.js"

echo "[4/5] Packaging & signing valdi-glass-android.apk (aapt2 + zipalign + apksigner)..."
"$BUILD_TOOLS/aapt2" link \
    -o "$OUT_DIR/unaligned.apk" \
    -I "$PLATFORM/android.jar" \
    --manifest "$ROOT_DIR/android/app/AndroidManifest.xml" \
    -A "$APK_STAGE/assets" \
    --min-sdk-version 29 \
    --target-sdk-version 34

(cd "$APK_STAGE/dex" && zip -q "$OUT_DIR/unaligned.apk" classes.dex)
(cd "$APK_STAGE" && zip -q -0 -r "$OUT_DIR/unaligned.apk" lib)

"$BUILD_TOOLS/zipalign" -f -p 4 "$OUT_DIR/unaligned.apk" "$OUT_DIR/valdi-glass-android.apk"

KEYSTORE="$OUT_DIR/debug.keystore"
if [ ! -f "$KEYSTORE" ]; then
    keytool -genkeypair -v -keystore "$KEYSTORE" -storepass android -keypass android \
        -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
        -dname "CN=ValdiGlass,O=ValdiGlass,C=US" >/dev/null 2>&1
fi
"$BUILD_TOOLS/apksigner" sign --ks "$KEYSTORE" --ks-pass pass:android \
    --key-pass pass:android "$OUT_DIR/valdi-glass-android.apk"

echo "[5/5] Installing & launching on connected Android device..."
"$ADB" install -r "$OUT_DIR/valdi-glass-android.apk"
"$ADB" shell am force-stop com.valdiglass.gallery
"$ADB" shell am start -n com.valdiglass.gallery/com.valdiglass.MainActivity
echo "[DONE] Valdi-Glass APK installed and launched on Android!"
