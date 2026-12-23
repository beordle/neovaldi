"""What the glass drawing backend (--valdi_drawing_backend=glass) changes in the upstream drawing targets.

//snap_drawing:snap_drawing_cc and //valdi:valdi_snap_drawing compile the upstream sources on the
Skia shim, except for the files listed here. Paths are relative to the upstream package and are
the same under valdi_glass/skip_drawing/, where the glass versions live.
tools/check_skip_drawing_drift.sh holds these lists to the contents of that directory.
"""

# Upstream files that need Skia itself (GPU and raster contexts, codecs, Lottie, SVG) and have no
# glass counterpart.
SNAP_DRAWING_SKIA_ONLY = [
    "src/snap_drawing/cpp/Drawing/GraphicsContext/ANativeWindowGraphicsContext.cpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/ANativeWindowGraphicsContext.hpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/BitmapGraphicsContext.cpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/BitmapGraphicsContext.hpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/GLGraphicsContext.cpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/GLGraphicsContext.hpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/GrGraphicsContext.cpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/GrGraphicsContext.hpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/MetalGraphicsContext.cpp",
    "src/snap_drawing/cpp/Drawing/GraphicsContext/MetalGraphicsContext.hpp",
    "src/snap_drawing/cpp/Drawing/Raster/RasterContext.cpp",
    "src/snap_drawing/cpp/Drawing/Raster/RasterContext.hpp",
    "src/snap_drawing/cpp/Utils/LottieAnimatedImage.cpp",
    "src/snap_drawing/cpp/Utils/LottieAnimatedImage.hpp",
    "src/snap_drawing/cpp/Utils/SVGAnimatedImage.cpp",
    "src/snap_drawing/cpp/Utils/SVGAnimatedImage.hpp",
    "src/snap_drawing/cpp/Utils/SkCodecAnimatedImage.cpp",
    "src/snap_drawing/cpp/Utils/SkCodecAnimatedImage.hpp",
]

# Upstream sources that use a Skia module the shim does not have. Each has a `_glass.cpp` sibling
# under valdi_glass/skip_drawing/ that is compiled in its place.
SNAP_DRAWING_GLASS_SIBLINGS = [
    "src/snap_drawing/cpp/Text/SkFontMgrSingleton.cpp",
    "src/snap_drawing/cpp/Utils/AnimatedImage.cpp",
    "src/snap_drawing/cpp/Utils/Image.cpp",
    "src/snap_drawing/cpp/Utils/SVGUtils.cpp",
]

# Upstream files the fork still replaces with its own version: glass hooks and behaviour changes
# that have not been folded back yet (PLAN.md B5, stages S1b and S3). A replaced header is left
# out of the upstream target's hdrs, so that only one copy can be included.
SNAP_DRAWING_GLASS_OVERRIDES = [
    "src/snap_drawing/cpp/Animations/SpringAnimation.cpp",
    "src/snap_drawing/cpp/Animations/SpringAnimation.hpp",
    "src/snap_drawing/cpp/Drawing/BoxShadow.hpp",
    "src/snap_drawing/cpp/Drawing/LinearGradient.hpp",
    "src/snap_drawing/cpp/Layers/ImageLayer.hpp",
    "src/snap_drawing/cpp/Layers/Layer.cpp",
    "src/snap_drawing/cpp/Layers/Layer.hpp",
    "src/snap_drawing/cpp/Layers/LayerRoot.cpp",
    "src/snap_drawing/cpp/Layers/LayerRoot.hpp",
    "src/snap_drawing/cpp/Layers/Scroll/BaseScrollLayerAnimation.cpp",
    "src/snap_drawing/cpp/Layers/Scroll/IOSScroller.cpp",
    "src/snap_drawing/cpp/Layers/Scroll/SpringFlingScrollLayerAnimation.cpp",
    "src/snap_drawing/cpp/Layers/Scroll/SpringScrollPhysics.cpp",
    "src/snap_drawing/cpp/Layers/ScrollLayer.cpp",
    "src/snap_drawing/cpp/Layers/ScrollLayer.hpp",
    "src/snap_drawing/cpp/Layers/TextLayer.hpp",
    "src/snap_drawing/cpp/Text/TextLayoutBuilder.cpp",
    "src/snap_drawing/cpp/Touches/ScrollGestureRecognizer.cpp",
    "src/snap_drawing/cpp/Touches/ScrollGestureRecognizer.hpp",
    "src/snap_drawing/cpp/Touches/TouchDispatcher.cpp",
    "src/snap_drawing/cpp/Utils/VelocityTracker.cpp",
]

# Everything //snap_drawing:snap_drawing_cc leaves out of its own globs under the glass backend.
SNAP_DRAWING_GLASS_EXCLUDES = SNAP_DRAWING_SKIA_ONLY + SNAP_DRAWING_GLASS_SIBLINGS + SNAP_DRAWING_GLASS_OVERRIDES

# Upstream tests, and the test utility, that rasterize or decode with Skia. //snap_drawing:test_glass
# runs the rest of the upstream tests against the glass backend.
SNAP_DRAWING_GLASS_TEST_UTILS_EXCLUDES = [
    "test/utils/TestBitmap.cpp",
    "test/utils/TestBitmap.hpp",
]

SNAP_DRAWING_GLASS_TEST_EXCLUDES = [
    "test/src/AnimatedImage_tests.cpp",
    "test/src/Compositor_Tests.cpp",
    "test/src/DrawLooper_Tests.cpp",
    "test/src/ImageBitmap_tests.cpp",
    "test/src/ImageDecoded_tests.cpp",
    "test/src/ImageQueue_tests.cpp",
    "test/src/LottieLayer_tests.cpp",
    "test/src/PaintMaskLayer_tests.cpp",
    "test/src/RasterContext_tests.cpp",
    "test/src/SVGImage_tests.cpp",
    "test/src/VideoLayer_tests.cpp",
]

# The native modules draw through Skia's raster and codec APIs.
VALDI_SNAP_DRAWING_SKIA_ONLY = [
    "src/valdi/snap_drawing/Modules/**",
]

VALDI_SNAP_DRAWING_GLASS_OVERRIDES = [
    "src/valdi/snap_drawing/Layers/Classes/LayerClass.cpp",
    "src/valdi/snap_drawing/Layers/Classes/LayerClass.hpp",
    "src/valdi/snap_drawing/Layers/Classes/ScrollLayerClass.cpp",
    "src/valdi/snap_drawing/SnapDrawingLayerHolder.cpp",
    "src/valdi/snap_drawing/SnapDrawingViewManager.cpp",
    "src/valdi/snap_drawing/SnapDrawingViewTransaction.cpp",
    "src/valdi/snap_drawing/Utils/AttributesBinderUtils.hpp",
]

# Everything //valdi:valdi_snap_drawing leaves out of its own globs under the glass backend.
VALDI_SNAP_DRAWING_GLASS_EXCLUDES = VALDI_SNAP_DRAWING_SKIA_ONLY + VALDI_SNAP_DRAWING_GLASS_OVERRIDES

# Warnings the glass sources need silenced on top of the upstream targets' own flags.
GLASS_BACKEND_COPTS = ["-Wno-unused-parameter"]

# Marks a target that only exists under the glass backend, so that building it in the default
# configuration is reported as incompatible instead of failing on a missing header.
GLASS_BACKEND_ONLY = select({
    "//bzl/valdi:drawing_backend_glass": [],
    "//conditions:default": ["@platforms//:incompatible"],
})
