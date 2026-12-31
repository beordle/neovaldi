"""The framework an iOS app of NeoValdi ships: the host and the app's own Valdi modules in one binary."""

load("@build_bazel_rules_apple//apple:apple.bzl", "apple_xcframework")

def neovaldi_xcframework(name, modules, bundle_id, visibility = None):
    """Links Valdi modules with the iOS host into NeoValdi.xcframework.

    They have to be one binary: the framework exports NeoValdiMetalView alone, so that its engine
    cannot collide with another in the same app, and a module registers itself with the engine it
    is linked with. The app then mounts its root component by path, with NeoValdiMetalView.

    Args:
        name: The target's name.
        modules: The app's Valdi modules as native code: the `<module>_native_desktop` target of
            each, which brings the modules it depends on.
        bundle_id: The framework's bundle identifier.
        visibility: The target's visibility.
    """
    apple_xcframework(
        name = name,
        bundle_id = bundle_id,
        bundle_name = "NeoValdi",
        data = [Label("//valdi_glass/ios:valdi_glass_ios.metallib")],
        exported_symbols_lists = [Label("//valdi_glass/ios:NeoValdi.exp")],
        families_required = {
            "ios": [
                "iphone",
                "ipad",
            ],
        },
        infoplists = [Label("//bzl/valdi:Info.plist")],
        ios = {
            "device": ["arm64"],
        },
        minimum_os_versions = {
            "ios": "16.0",
        },
        public_hdrs = [Label("//valdi_glass/ios:NeoValdiMetalView.h")],
        visibility = visibility,
        deps = [Label("//valdi_glass/ios:neovaldi_ios_host")] + modules,
    )
