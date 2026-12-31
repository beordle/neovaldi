"""The native library an Android app of NeoValdi ships: the host and the app's own Valdi modules in one binary."""

load("@rules_cc//cc:defs.bzl", "cc_binary")

# The one ValdiGlassSurfaceView loads. A target of this rule is named after it.
NEOVALDI_ANDROID_LIBRARY = "libvaldi_glass_android.so"

def neovaldi_android_library(modules, visibility = None):
    """Links Valdi modules with the Android host into :libvaldi_glass_android.so.

    The app then mounts its root component by path, with ValdiGlassSurfaceView.

    Args:
        modules: The app's Valdi modules as native code: the `<module>_native_desktop` target of
            each, which brings the modules it depends on.
        visibility: The target's visibility.
    """
    cc_binary(
        name = NEOVALDI_ANDROID_LIBRARY,
        additional_linker_inputs = ["@androidndk//:system_libs"],
        linkopts = [
            # The oldest system the host runs on (minSdkVersion). The toolchain links for an older
            # one, which has no Vulkan.
            "--target=aarch64-linux-android29",
            "-Wl,--no-undefined",
            "-Wl,--allow-multiple-definition",
        ],
        linkshared = True,
        tags = ["manual"],
        target_compatible_with = ["@platforms//os:android"],
        visibility = visibility,
        deps = [Label("//valdi_glass/valdi_backend:android_host")] + modules,
    )
