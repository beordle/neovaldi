#pragma once

#include "valdi_glass/external_texture.hpp"
#include "valdi_glass/scene.hpp"

#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>

namespace valdi_glass {

// Ultra-thin cross-platform Rendering Hardware Interface (RHI) for Valdi-Glass.
// Abstracts Metal (macOS/iOS), Vulkan 1.1 (Android 10/Linux/Windows), and WebGPU (Web)
// behind ~12 core primitives so GlassRenderer contains 100% of the Apple 26 optical logic once.

enum class RhiPixelFormat : uint32_t {
    R8Unorm = 0,
    RGBA8Unorm_sRGB = 1,
    BGRA8Unorm = 2,
    RGBA16Float = 3,
    RGBA32Float = 4,
};

enum class RhiLoadAction : uint32_t {
    DontCare = 0,
    Clear = 1,
    Load = 2,
};

enum class RhiShaderId : uint32_t {
    Quad = 0,
    Shadow = 1,
    MonoSprite = 2,
    PolySprite = 3,
    MeshGradient = 4,
    BlurDown = 5,
    BlurUp = 6,
    VarBlur = 7,
    GlassBg = 8,
    GlassFg = 9,
    JfaInit = 10,
    JfaJump = 11,
    JfaComp = 12,
    PresentSdr = 13,
    PresentEdr = 14,
    GlassInterior = 15,
    QuadSimple = 16,
    GlassBgSingle = 17,
    GlassBgRim = 18,
    GlassFgSingle = 19,
    Gradient = 20,
    Group = 21,
    // Scenes of ColorModel::Display.
    PresentDisplaySrgb = 22,
    PresentDisplayEdr = 23,
    // A group with a blend mode, in place of what it is put on.
    GroupBlend = 24,
    Count, // How many there are; not a shader.
};

struct RhiBufferHandle {
    uint32_t id = 0;
    explicit operator bool() const { return id != 0; }
};

struct RhiTextureHandle {
    uint32_t id = 0;
    uint32_t width = 0;
    uint32_t height = 0;
    explicit operator bool() const { return id != 0; }
};

struct RhiPipelineHandle {
    uint32_t id = 0;
    explicit operator bool() const { return id != 0; }
};

struct RhiRect {
    uint32_t x = 0;
    uint32_t y = 0;
    uint32_t width = 0;
    uint32_t height = 0;
    bool valid() const { return width > 0 && height > 0; }
};

struct RhiCaps {
    const char* backend_name = "unknown";
    bool supports_edr = false;           // True XDR RGBA16F linear surface output (>1.0 nits)
    bool direct_srgb_present = false;    // Swapchain matches scene_fmt (R8G8B8A8_SRGB) -> zero PresentSdr pass!
};

// Per-frame GPU command recorder (maps 1:1 to MTLCommandBuffer / VkCommandBuffer / WGPUCommandEncoder).
class IRhiCommandEncoder {
public:
    virtual ~IRhiCommandEncoder() = default;

    virtual void begin_render_pass(RhiTextureHandle target,
                                   RhiLoadAction load_action,
                                   Vec4 clear_color = {0.0f, 0.0f, 0.0f, 1.0f},
                                   RhiRect render_area = {}) = 0;
    virtual void set_pipeline(RhiPipelineHandle pso) = 0;
    virtual void set_vertex_bytes(uint32_t slot, const void* data, size_t bytes) = 0;
    virtual void set_vertex_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset = 0) = 0;
    virtual void set_fragment_bytes(uint32_t slot, const void* data, size_t bytes) = 0;
    virtual void set_fragment_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset = 0) = 0;
    virtual void set_fragment_texture(uint32_t slot, RhiTextureHandle tex) = 0;
    virtual void draw(uint32_t vertex_count, uint32_t instance_count = 1, uint32_t first_instance = 0) = 0;
    virtual void set_scissor(uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
        (void)x; (void)y; (void)width; (void)height;
    }
    virtual void end_render_pass() = 0;

    virtual void blit_texture(RhiTextureHandle src, uint32_t src_mip,
                              RhiTextureHandle dst, uint32_t dst_mip,
                              uint32_t width, uint32_t height) = 0;

    // Sub-rectangle ROI copy (e.g. Liquid Lens crisp Mip 0 copy: ~35x less DRAM bandwidth than full-screen!)
    virtual void blit_texture_region(RhiTextureHandle src, uint32_t src_mip,
                                     RhiTextureHandle dst, uint32_t dst_mip,
                                     uint32_t x, uint32_t y, uint32_t width, uint32_t height) {
        (void)x; (void)y;
        blit_texture(src, src_mip, dst, dst_mip, width, height);
    }

    // Hardware linear-filtered scaled blit (e.g. 1/4-res MeshGradient -> full-res rt_scene_).
    virtual void blit_texture_linear(RhiTextureHandle src, RhiTextureHandle dst) {
        blit_texture(src, 0, dst, 0, dst.width, dst.height);
    }

    // Zero-stall inline row-strip texture upload recorded directly on the active frame command buffer
    // (eliminates 4MB full-atlas copy & eliminates synchronous vkQueueWaitIdle pipeline flush!).
    virtual bool supports_inline_upload() const { return false; }
    virtual void upload_texture_rows(RhiTextureHandle tex,
                                     const void* all_pixels,
                                     uint32_t bytes_per_row,
                                     uint32_t y0,
                                     uint32_t row_count) {
        (void)tex; (void)all_pixels; (void)bytes_per_row; (void)y0; (void)row_count;
    }
};

// Cross-platform GPU device backend (Metal / Vulkan 1.1 / WebGPU).
class IRhiDevice {
public:
    virtual ~IRhiDevice() = default;

    virtual const RhiCaps& caps() const = 0;
    virtual bool is_valid() const = 0;

    virtual RhiBufferHandle create_buffer(const void* data, size_t bytes) = 0;
    virtual void destroy_buffer(RhiBufferHandle buf) = 0;

    virtual RhiTextureHandle create_texture(uint32_t width,
                                            uint32_t height,
                                            RhiPixelFormat fmt,
                                            uint32_t mip_levels = 1,
                                            bool render_target = true,
                                            bool cpu_writable = false) = 0;
    // Zero-copy single-mip view alias into an existing mipmapped texture (eliminates transit textures & vkCmdCopyImage!).
    virtual RhiTextureHandle create_mip_view(RhiTextureHandle base_tex, uint32_t mip_level) {
        (void)base_tex;
        (void)mip_level;
        return {};
    }
    virtual void upload_texture(RhiTextureHandle tex, const void* pixels, uint32_t bytes_per_row) = 0;
    virtual void destroy_texture(RhiTextureHandle tex) = 0;

    // Zero-copy External Texture import (Apple IOSurfaceRef -> MTLTexture, Android AHardwareBuffer* -> VkImage).
    virtual RhiTextureHandle import_external_texture(const ExternalTextureDescriptor& desc) {
        (void)desc;
        return {};
    }

    virtual RhiPipelineHandle get_pipeline(RhiShaderId shader_id) = 0;
    // The pipeline of the effect package with that id (EffectInstance::effect), made the first time it is asked
    // for. It is found among the compiled shaders by its id (tools/compile_shaders.mjs), so a package needs no
    // code here. Null when this build has no such package.
    virtual RhiPipelineHandle get_effect_pipeline(uint32_t effect) = 0;

    // Frame lifecycle: live swapchain surface (EDR when supported) OR headless SDR PNG export.
    virtual IRhiCommandEncoder* begin_surface_frame(uint32_t px_w, uint32_t px_h, RhiTextureHandle& out_present_tex) = 0;
    virtual void set_present_damage(const RhiRect* rects, uint32_t count) {
        (void)rects; (void)count;
    }
    virtual bool end_surface_frame(double present_target_ts = 0.0) = 0;

    virtual IRhiCommandEncoder* begin_offscreen_frame(uint32_t px_w, uint32_t px_h, RhiTextureHandle& out_present_tex) = 0;
    virtual bool end_offscreen_frame_to_png(const std::string& out_png_path) = 0;
};

// Backend factories (each lives in its own thin rhi_<backend>.* translation unit).
std::unique_ptr<IRhiDevice> create_metal_rhi_device(void* ca_metal_layer, const std::string& shader_path);
// native_surface_handle: optional VkSurfaceKHR (cast to void*) for live swapchain presentation,
// or nullptr for headless offscreen rendering.
std::unique_ptr<IRhiDevice> create_vulkan_rhi_device(const std::string& spv_dir, void* vk_surface_handle = nullptr);

// Shared PNG export helper (BGRA8 pixels -> sRGB PNG file).
bool write_bgra_png(const std::string& out_png_path, uint32_t w, uint32_t h, const uint8_t* bgra);

} // namespace valdi_glass
