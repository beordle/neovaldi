#pragma once

#include "valdi_glass/external_texture.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <memory>
#include <string>

namespace valdi_glass {

// Platform-agnostic GPU renderer interface (Metal on macOS/iOS, Vulkan 1.1 on Android 10+).
class IGlassRenderer {
public:
    virtual ~IGlassRenderer() = default;

    // Render scene to an attached native surface (CAMetalLayer on macOS, ANativeWindow on Android).
    virtual bool render_to_surface(const GlassScene& scene, TextAtlas& atlas, double present_target_ts = 0.0) = 0;

    // Render scene offscreen and write sRGB PNG to out_png_path (for automated visual verification).
    virtual bool render_to_png(const GlassScene& scene, TextAtlas& atlas, const std::string& out_png_path) = 0;

    // Register / release a zero-copy ExternalTexture (Video / Camera / WebView / MapView)
    // so ExternalTextureView nodes composite inside the exact Liquid Glass Z-order!
    virtual uint64_t register_external_texture(const ExternalTextureDescriptor& desc) {
        (void)desc;
        return 0;
    }
    virtual void unregister_external_texture(uint64_t tex_id) { (void)tex_id; }
};

// Create the macOS Metal renderer (layer may be nullptr for headless offscreen rendering).
std::unique_ptr<IGlassRenderer> create_metal_renderer(void* ca_metal_layer, const std::string& shader_path);

// Create the cross-platform Vulkan 1.1 renderer (Android 10 / Linux / Windows / macOS MoltenVK).
// native_window: ANativeWindow* on Android, VkSurfaceKHR on desktop, or nullptr for headless offscreen.
std::unique_ptr<IGlassRenderer> create_vulkan_renderer(const std::string& spv_dir, void* native_window = nullptr);

} // namespace valdi_glass
