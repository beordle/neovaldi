#!/usr/bin/env bash
set -euo pipefail

# Build, package, sign, and deploy the OFFICIAL Snapchat Valdi + Real TSX + C++ Yoga + Vulkan 1.1 Android APK!
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ROOT_DIR="$REPO_ROOT/valdi_glass"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
NDK="${ANDROID_NDK_HOME:-$SDK/ndk/27.1.12297006}"
BUILD_TOOLS="${ANDROID_BUILD_TOOLS:-$SDK/build-tools/36.0.0}"
PLATFORM="${ANDROID_PLATFORM:-$SDK/platforms/android-36}"
ADB="$SDK/platform-tools/adb"
if [ -z "${BAZEL:-}" ]; then
    if [ -x "/opt/homebrew/Cellar/bazel/8.3.0/libexec/bin/bazel-real" ]; then
        BAZEL="/opt/homebrew/Cellar/bazel/8.3.0/libexec/bin/bazel-real"
    else
        BAZEL="$(command -v bazel)"
    fi
fi

OUT_DIR="$ROOT_DIR/build/android_official"
APK_STAGE="$OUT_DIR/apk_stage"
mkdir -p "$OUT_DIR" "$APK_STAGE"

echo "[1/5] Bazel cross-compiling Official Snapchat Valdi + QuickJS + Yoga + TahoeGlassApp.tsx + Vulkan 1.1 (arm64-v8a)..."
(cd "$REPO_ROOT" && ANDROID_HOME="$SDK" ANDROID_NDK_HOME="$NDK" \
    "$BAZEL" build --config=android --platforms=@snap_platforms//os:android_arm64 \
    --compilation_mode=opt \
    --valdi_js_engine=quickjs \
    --valdi_drawing_backend=glass \
    --linkopt="-L$NDK/toolchains/llvm/prebuilt/darwin-x86_64/sysroot/usr/lib/aarch64-linux-android/29" \
    //valdi_glass/valdi_backend:libvaldi_glass_android.so)

SO_PATH="$REPO_ROOT/bazel-bin/valdi_glass/valdi_backend/libvaldi_glass_android.so"
echo "    Built: $SO_PATH ($(du -h "$SO_PATH" | awk '{print $1}'))"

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

echo "[3/5] Compiling SSOT WGSL shaders (naga -> 23 SPIR-V) & staging native libs..."
node "$ROOT_DIR/tools/compile_shaders.mjs"
cp "$SO_PATH" "$APK_STAGE/lib/arm64-v8a/libvaldi_glass_android.so"
cp "$NDK/toolchains/llvm/prebuilt/darwin-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" \
    "$APK_STAGE/lib/arm64-v8a/" 2>/dev/null || true
cp "$ROOT_DIR/build/spv/"*.spv "$APK_STAGE/assets/spv/"
echo "// Embedded inside libvaldi_glass_android.so via Valdi StaticResourceRegistry" > "$APK_STAGE/assets/valdi_gallery_jscore.js"

echo "[4/5] Packaging & signing valdi-glass-official-android.apk..."
"$BUILD_TOOLS/aapt2" link \
    -o "$OUT_DIR/unaligned.apk" \
    -I "$PLATFORM/android.jar" \
    --manifest "$ROOT_DIR/android/app/AndroidManifest.xml" \
    -A "$APK_STAGE/assets" \
    --min-sdk-version 29 \
    --target-sdk-version 34

(cd "$APK_STAGE/dex" && zip -q "$OUT_DIR/unaligned.apk" classes.dex)
(cd "$APK_STAGE" && zip -q -0 -r "$OUT_DIR/unaligned.apk" lib)

"$BUILD_TOOLS/zipalign" -f -p 4 "$OUT_DIR/unaligned.apk" "$OUT_DIR/valdi-glass-official-android.apk"

KEYSTORE="$OUT_DIR/debug.keystore"
if [ ! -f "$KEYSTORE" ]; then
    keytool -genkeypair -v -keystore "$KEYSTORE" -storepass android -keypass android \
        -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
        -dname "CN=ValdiGlass,O=ValdiGlass,C=US" >/dev/null 2>&1
fi
"$BUILD_TOOLS/apksigner" sign --ks "$KEYSTORE" --ks-pass pass:android \
    --key-pass pass:android "$OUT_DIR/valdi-glass-official-android.apk"

echo "[5/5] Installing & launching on target Android Emulator / device..."
TARGET_SERIAL="${ANDROID_SERIAL:-}"
if [ -z "$TARGET_SERIAL" ] && "$ADB" -s emulator-5554 get-state >/dev/null 2>&1; then
    TARGET_SERIAL="emulator-5554"
fi
if [ -n "$TARGET_SERIAL" ] && "$ADB" -s "$TARGET_SERIAL" get-state >/dev/null 2>&1; then
    "$ADB" -s "$TARGET_SERIAL" install --no-incremental -r "$OUT_DIR/valdi-glass-official-android.apk"
    "$ADB" -s "$TARGET_SERIAL" shell am force-stop com.valdiglass.gallery
    "$ADB" -s "$TARGET_SERIAL" shell am start -n com.valdiglass.gallery/com.valdiglass.MainActivity
    echo "[DONE] Official Snapchat Valdi + TSX + Vulkan 1.1 APK launched on $TARGET_SERIAL!"
elif [ -z "$TARGET_SERIAL" ] && [ "$("$ADB" devices | awk 'NR>1 && $2=="device"{c++} END{print c+0}')" -eq 1 ]; then
    "$ADB" install --no-incremental -r "$OUT_DIR/valdi-glass-official-android.apk"
    "$ADB" shell am force-stop com.valdiglass.gallery
    "$ADB" shell am start -n com.valdiglass.gallery/com.valdiglass.MainActivity
    echo "[DONE] Official Snapchat Valdi + TSX + Vulkan 1.1 APK launched on Android!"
else
    echo "[DONE] Signed APK ready at: $OUT_DIR/valdi-glass-official-android.apk (skipping auto-install; set ANDROID_SERIAL to target a specific device)"
fi
