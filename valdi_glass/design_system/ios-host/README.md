# StyleLabHost (iOS Standalone Host)

Standalone SwiftUI + Objective-C iOS host for previewing `OpenCraft Style Lab` (`design/valdi/src/Gallery.tsx`) on iOS Simulator and physical iPhone/iPad devices.

## Features
- Native iOS Liquid Glass (`<glass>`) support with Dark Mode `.preferredColorScheme` sync (`onThemeChange`)
- Safe Area passthrough (`safeAreaTop` / `safeAreaBottom`) with `.ignoresSafeArea()`
- Keyboard avoidance (`UIKeyboardWillChangeFrameNotification` -> `keyboardHeight`)
- System Haptics bridge (`UIImpactFeedbackGenerator` / `UISelectionFeedbackGenerator` -> `onHaptic`)

## Build & Run
1. Build `StyleLabValdi_ios.xcframework` into `Vendor/`:
   ```bash
   cp ../../BUILD.bazel "$VALDI_WORKSPACE/apps/opencraft_design_gallery/BUILD.bazel"
   cp -R ../../src/* "$VALDI_WORKSPACE/apps/opencraft_design_gallery/src/"
   cd "$VALDI_WORKSPACE"
   "$VALDI_BAZEL" build //apps/opencraft_design_gallery:StyleLabValdi_ios --snap_flavor=platform_development --valdi_js_engine=jscore
   mkdir -p Vendor
   ditto -x -k "$VALDI_WORKSPACE/bazel-bin/apps/opencraft_design_gallery/StyleLabValdi_ios.xcframework.zip" Vendor
   ```
2. Open `StyleLabHost.xcodeproj` in Xcode or build via `xcodebuild`:
   ```bash
   xcodebuild -project StyleLabHost.xcodeproj -scheme StyleLabHost -configuration Debug -destination 'generic/platform=iOS' -allowProvisioningUpdates build
   ```
