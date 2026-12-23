#pragma once

#include "valdi_glass/external_texture.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <memory>
#include <string>

namespace valdi_glass {

// What the frame plan a renderer executed for its last frame held
// (IGlassRenderer::last_frame_plan_stats).
struct FramePlanStats {
    uint32_t steps = 0;
    uint32_t draws = 0;        // DrawBatch and DrawJfaGlass steps
    uint32_t captures = 0;     // backdrop captures (CopyToPyramid steps of level 0)
    uint32_t blur_passes = 0;  // BlurDown and BlurUp steps
    uint32_t jfa_fields = 0;   // BuildJfaField steps
    uint32_t scene_passes = 0; // render passes the executor opened on the scene target
    bool background_kept = false; // the frame started from the background of an earlier one
    // A plan for retained layers (FramePlanInputs::retained_layers):
    uint32_t target_copies = 0;   // CopyTarget steps, and RestoreBackground steps of a part
    uint32_t damage_rects = 0;    // Damage steps
    uint64_t damage_px = 0;       // the pixels they cover
    uint32_t presented = 0;       // the FrameTarget the plan presented
};

// What a frame asked of the GPU, counted at the command encoder, the same way on either path
// (IGlassRenderer::set_measure_frame_work).
struct FrameWork {
    uint32_t passes = 0;      // render passes
    uint64_t pass_px = 0;     // the pixels of their render areas
    uint32_t draw_calls = 0;
    uint32_t copies = 0;      // texture copies
    uint64_t copy_px = 0;     // the pixels copied
    uint32_t batch_draws = 0; // batches and JFA glasses drawn
    uint32_t captures = 0;    // backdrop captures
    uint32_t blur_passes = 0;
};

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

    // Which of the renderer's two ways of turning a scene into a frame is used. On (the
    // default): the steps of the FramePlanner (frame_plan.hpp), the planner the Web compositor
    // executes the plans of; what is kept between frames and what is redrawn is the planner's
    // decision too. Off: the renderer's own compositor, with its own retained layers, damage
    // areas and incremental present, kept until the plan has been run on a device (PLAN.md A4,
    // stage 5).
    // A host calls this once, after creating the renderer and before the first frame; calling
    // it later is allowed and makes the next frame start from nothing. Setting the environment
    // variable VALDI_GLASS_FRAME_PLAN=0 before the renderer is created turns it off as well.
    virtual void set_use_frame_plan(bool on) { (void)on; }
    virtual bool uses_frame_plan() const { return false; }
    // The plan of the last frame rendered with the frame plan on; all zero before one.
    virtual FramePlanStats last_frame_plan_stats() const { return {}; }
    // Whether the renderer tells the planner that it keeps the Content and Composite targets
    // between frames (FramePlanInputs::retained_layers). On by default. Off, every planned
    // frame is drawn in full, as stages 1-3 did; the environment variable
    // VALDI_GLASS_FRAME_PLAN_RETAIN=0, set before the renderer is created, turns it off as
    // well. It changes nothing while the frame plan is not used.
    virtual void set_frame_plan_retained(bool on) { (void)on; }
    virtual bool frame_plan_retained() const { return false; }
    // Counts what each frame asks of the GPU, on either path, for last_frame_work(). Off by
    // default: it puts a counting layer between the renderer and the command encoder.
    virtual void set_measure_frame_work(bool on) { (void)on; }
    virtual FrameWork last_frame_work() const { return {}; }
};

// Create the macOS Metal renderer (layer may be nullptr for headless offscreen rendering).
std::unique_ptr<IGlassRenderer> create_metal_renderer(void* ca_metal_layer, const std::string& shader_path);

// Create the cross-platform Vulkan 1.1 renderer (Android 10 / Linux / Windows / macOS MoltenVK).
// native_window: ANativeWindow* on Android, VkSurfaceKHR on desktop, or nullptr for headless offscreen.
std::unique_ptr<IGlassRenderer> create_vulkan_renderer(const std::string& spv_dir, void* native_window = nullptr);

} // namespace valdi_glass
