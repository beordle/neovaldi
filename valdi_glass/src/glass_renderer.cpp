#include "valdi_glass/frame_plan.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass/rhi.hpp"
#include "valdi_glass/tilt.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <span>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>
#ifdef __ANDROID__
#include <android/log.h>
#endif
// VALDI_GLASS_MOBILE_PROFILE: build the two choices this file makes for Android (RGBA8 sRGB
// targets; a backdrop pyramid that is only downsampled, straight into mip views) on another
// platform, so tools/native_golden can render them on a desktop software Vulkan device. It
// changes nothing where __ANDROID__ is defined.

namespace valdi_glass {

namespace {

struct RhiFrameUniforms {
    float vp_w, vp_h;
    float inv_vp_w, inv_vp_h;
    float scale_factor;
    ColorModel color_model;
    float pointer_x, pointer_y;
};

struct RhiBlurParams {
    float texel_x, texel_y;
    float offset;
    float _pad0;
};
struct RhiGroupParams {
    float opacity;
    float blur; // In texels.
    uint32_t blend;
    ColorModel color_model;
    uint32_t recolors;
    uint32_t _pad[3];
    float recolor[5][4];
};
static_assert(sizeof(RhiGroupParams) == 112);

struct RhiGlassBatchUniforms {
    float vp_w, vp_h;
    float inv_vp_w, inv_vp_h;
    uint32_t batch_offset;
    uint32_t batch_count;
    float pointer_x, pointer_y;
    float inv_scale;
    ColorModel color_model;
};

struct RhiJfaUniforms {
    float tex_w, tex_h;
    float inv_tex_w, inv_tex_h;
    float vp_w, vp_h;
    float inv_vp_w, inv_vp_h;
    float pointer_x, pointer_y;
    float jump_step;
    uint32_t inst_index;
    float inv_scale;
    ColorModel color_model;
};

struct FrameBuffers {
    RhiBufferHandle clips{};
    RhiBufferHandle shadows{};
    RhiBufferHandle quads{};
    RhiBufferHandle sprites{};
    RhiBufferHandle polys{};
    RhiBufferHandle glasses{};
    RhiBufferHandle jfas{};
    RhiBufferHandle var_blurs{};
    RhiBufferHandle meshes{};
    RhiBufferHandle gradients{};
    RhiBufferHandle effects{};
};

struct ScopedArea {
    RhiRect px;
    Rect pt;
};

// Passes every command on to the encoder of the frame and counts what it was asked for
// (IGlassRenderer::set_measure_frame_work).
class CountingEncoder final : public IRhiCommandEncoder {
public:
    CountingEncoder(IRhiCommandEncoder& enc, FrameWork& work) : enc_(enc), work_(work) {}

    void begin_render_pass(RhiTextureHandle target, RhiLoadAction load_action, Vec4 clear_color, RhiRect render_area) override {
        ++work_.passes;
        uint64_t w = target.width, h = target.height;
        if (render_area.valid()) {
            const uint32_t x = std::min(render_area.x, target.width), y = std::min(render_area.y, target.height);
            w = std::min(render_area.width, target.width - x);
            h = std::min(render_area.height, target.height - y);
        }
        work_.pass_px += w * h;
        enc_.begin_render_pass(target, load_action, clear_color, render_area);
    }
    void set_pipeline(RhiPipelineHandle pso) override { enc_.set_pipeline(pso); }
    void set_vertex_bytes(uint32_t slot, const void* data, size_t bytes) override { enc_.set_vertex_bytes(slot, data, bytes); }
    void set_vertex_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset) override { enc_.set_vertex_buffer(slot, buf, offset); }
    void set_fragment_bytes(uint32_t slot, const void* data, size_t bytes) override { enc_.set_fragment_bytes(slot, data, bytes); }
    void set_fragment_buffer(uint32_t slot, RhiBufferHandle buf, size_t offset) override { enc_.set_fragment_buffer(slot, buf, offset); }
    void set_fragment_texture(uint32_t slot, RhiTextureHandle tex) override { enc_.set_fragment_texture(slot, tex); }
    void draw(uint32_t vertex_count, uint32_t instance_count, uint32_t first_instance) override {
        ++work_.draw_calls;
        enc_.draw(vertex_count, instance_count, first_instance);
    }
    void set_scissor(uint32_t x, uint32_t y, uint32_t width, uint32_t height) override { enc_.set_scissor(x, y, width, height); }
    void end_render_pass() override { enc_.end_render_pass(); }
    void blit_texture(RhiTextureHandle src, uint32_t src_mip, RhiTextureHandle dst, uint32_t dst_mip, uint32_t width, uint32_t height) override {
        copied(width, height);
        enc_.blit_texture(src, src_mip, dst, dst_mip, width, height);
    }
    void blit_texture_region(RhiTextureHandle src, uint32_t src_mip, RhiTextureHandle dst, uint32_t dst_mip,
                             uint32_t x, uint32_t y, uint32_t width, uint32_t height) override {
        copied(width, height);
        enc_.blit_texture_region(src, src_mip, dst, dst_mip, x, y, width, height);
    }
    void blit_texture_linear(RhiTextureHandle src, RhiTextureHandle dst) override {
        copied(dst.width, dst.height);
        enc_.blit_texture_linear(src, dst);
    }
    bool supports_inline_upload() const override { return enc_.supports_inline_upload(); }
    void upload_texture_rows(RhiTextureHandle tex, const void* all_pixels, uint32_t bytes_per_row, uint32_t y0, uint32_t row_count) override {
        enc_.upload_texture_rows(tex, all_pixels, bytes_per_row, y0, row_count);
    }

private:
    void copied(uint32_t width, uint32_t height) {
        ++work_.copies;
        work_.copy_px += static_cast<uint64_t>(width) * height;
    }

    IRhiCommandEncoder& enc_;
    FrameWork& work_;
};

// Snapshot of a single Compositor Layer's visible primitives for exact per-layer damage diffing.
struct LayerSnapshot {
    bool valid = false;
    float pointer_x = 0.0f;
    float pointer_y = 0.0f;
    std::vector<ClipRect> clips;
    std::vector<ShadowInstance> shadows;
    std::vector<QuadInstance> quads;
    std::vector<MonoSpriteInstance> sprites;
    std::vector<PolySpriteInstance> polys;
    std::vector<GlassInstance> glasses;
    std::vector<JfaGlassInstance> jfas;
    std::vector<VariableBlurInstance> var_blurs;
};

// Apple QuartzCore / CABackdropLayer 3-Layer Compositor + Layer-Scoped TBDR Damage Engine:
//   Layer 0 (Background): Wallpaper / MeshGradient / ribbons -> cached in rt_bg_mip_ (4-Mip, strictly read-only after L0!)
//   Layer 1 (Content):    Main page cards & controls -> samples rt_bg_mip_, cached in rt_content_ with per-tile TBDR damage
//   Layer 2 (Overlay):    Floating Dock, Sheet, Modals, Banners -> samples rt_overlay_mip_ (tight ROI blur of rt_content_),
//                         0.0ms skipped when Layer 1 damage doesn't touch Overlay, and 0.0ms Layer 1 redraw when Overlay moves!
class RhiGlassRenderer final : public IGlassRenderer {
public:
    explicit RhiGlassRenderer(std::unique_ptr<IRhiDevice> device)
        : dev_(std::move(device)) {
        // Read once: see IGlassRenderer::set_use_frame_plan.
        const char* env = std::getenv("VALDI_GLASS_FRAME_PLAN");
        use_plan_ = !(env != nullptr && env[0] == '0' && env[1] == '\0');
        // Read once: see IGlassRenderer::set_frame_plan_retained.
        const char* retain = std::getenv("VALDI_GLASS_FRAME_PLAN_RETAIN");
        plan_retained_ = !(retain != nullptr && retain[0] == '0' && retain[1] == '\0');
        // For measuring on a device whether a tiled GPU wants damage in whole tiles
        // (FramePlanInputs::damage_tile_px): the tile's side in pixels, 0 or unset for none.
        if (const char* tile = std::getenv("VALDI_GLASS_FRAME_PLAN_DAMAGE_TILE")) {
            const long px = std::strtol(tile, nullptr, 10);
            plan_damage_tile_px_ = px > 0 && px <= 512 ? static_cast<uint32_t>(px) : 0u;
        }
    }

    ~RhiGlassRenderer() override {
        if (!dev_) return;
        destroy_targets();
        for (RhiTextureHandle& field : jfa_fields_) {
            if (field) dev_->destroy_texture(field);
        }
        if (atlas_tex_) dev_->destroy_texture(atlas_tex_);
        if (color_atlas_tex_) dev_->destroy_texture(color_atlas_tex_);
        for (auto& kv : ext_textures_) {
            if (kv.second) dev_->destroy_texture(kv.second);
        }
        ext_textures_.clear();
        for (auto& kv : image_textures_) dev_->destroy_texture(kv.second);
    }

    bool render_to_surface(const GlassScene& scene, TextAtlas& atlas, double present_target_ts = 0.0) override {
        if (!dev_ || !dev_->is_valid()) return false;
        uint32_t px_w = 1, px_h = 1;
        frame_size(scene, px_w, px_h);
        RhiTextureHandle present_tex{};
        IRhiCommandEncoder* enc = dev_->begin_surface_frame(px_w, px_h, present_tex);
        if (!enc) return false;
        encode_frame(*enc, scene, atlas, px_w, px_h, present_tex, dev_->caps().supports_edr);
        return frame_ended(dev_->end_surface_frame(present_target_ts));
    }

    bool render_to_png(const GlassScene& scene, TextAtlas& atlas, const std::string& out_png_path) override {
        if (!dev_ || !dev_->is_valid()) return false;
        uint32_t px_w = 1, px_h = 1;
        frame_size(scene, px_w, px_h);
        RhiTextureHandle present_tex{};
        IRhiCommandEncoder* enc = dev_->begin_offscreen_frame(px_w, px_h, present_tex);
        if (!enc) return false;
        encode_frame(*enc, scene, atlas, px_w, px_h, present_tex, /*edr_passthrough=*/false);
        return frame_ended(dev_->end_offscreen_frame_to_png(out_png_path));
    }

    void set_use_frame_plan(bool on) override {
        if (on == use_plan_) return;
        use_plan_ = on;
        // Each path keeps its own account of what the shared targets hold, and the other path
        // has drawn into them since.
        forget_retained_state();
    }
    bool uses_frame_plan() const override { return use_plan_; }
    FramePlanStats last_frame_plan_stats() const override { return plan_stats_; }
    // The planner forgets what it kept when the capability changes (FramePlanInputs).
    void set_frame_plan_retained(bool on) override { plan_retained_ = on; }
    bool frame_plan_retained() const override { return plan_retained_; }
    void set_measure_frame_work(bool on) override { measure_work_ = on; }
    FrameWork last_frame_work() const override { return work_; }

    uint64_t register_external_texture(const ExternalTextureDescriptor& desc) override {
        if (!dev_ || !dev_->is_valid()) return 0;
        RhiTextureHandle h = dev_->import_external_texture(desc);
        if (!h) return 0;
        ext_textures_[h.id] = h;
        return h.id;
    }

    void unregister_external_texture(uint64_t tex_id) override {
        auto it = ext_textures_.find(tex_id);
        if (it != ext_textures_.end()) {
            if (dev_) dev_->destroy_texture(it->second);
            ext_textures_.erase(it);
        }
    }

private:
    // The size of the scene target for `scene`. The plan's rectangles are in the pixels of
    // FramePlanner::target_size, so the planned path takes its size from there; the two agree
    // for a scale factor of at least 1.
    void frame_size(const GlassScene& scene, uint32_t& px_w, uint32_t& px_h) const {
        if (use_plan_) {
            const FrameTargetSize size = FramePlanner::target_size(scene);
            px_w = size.w;
            px_h = size.h;
            return;
        }
        px_w = std::max(1u, static_cast<uint32_t>(std::round(scene.viewport_w * scene.scale_factor)));
        px_h = std::max(1u, static_cast<uint32_t>(std::round(scene.viewport_h * scene.scale_factor)));
    }

    void encode_frame(IRhiCommandEncoder& enc,
                      const GlassScene& scene,
                      TextAtlas& atlas,
                      uint32_t px_w,
                      uint32_t px_h,
                      RhiTextureHandle present_tex,
                      bool edr_passthrough) {
        work_ = {};
        if (measure_work_) {
            CountingEncoder counting(enc, work_);
            encode_frame_on_path(counting, scene, atlas, px_w, px_h, present_tex, edr_passthrough);
        } else {
            encode_frame_on_path(enc, scene, atlas, px_w, px_h, present_tex, edr_passthrough);
        }
    }

    void encode_frame_on_path(IRhiCommandEncoder& enc,
                              const GlassScene& scene,
                              TextAtlas& atlas,
                              uint32_t px_w,
                              uint32_t px_h,
                              RhiTextureHandle present_tex,
                              bool edr_passthrough) {
        if (use_plan_) {
            execute_plan(enc, scene, atlas, px_w, px_h, present_tex, edr_passthrough);
        } else {
            // This path has no target to draw a group in.
            const bool has_groups = std::any_of(scene.batches.begin(), scene.batches.end(), [](const DrawBatch& b) { return b.group != 0; });
            if (has_groups) {
                GlassScene flat = scene;
                flat.dissolve_groups(/*all=*/true);
                encode_scene(enc, flat, atlas, px_w, px_h, present_tex, edr_passthrough);
            } else {
                encode_scene(enc, scene, atlas, px_w, px_h, present_tex, edr_passthrough);
            }
        }
    }

    // A frame the device did not finish leaves the targets in an unknown state: the planner is
    // told that nothing it counted on is there.
    bool frame_ended(bool ok) {
        if (!ok) plan_lost_ = kFrameLostAll;
        return ok;
    }

    // Nothing the targets hold is to be reused by the next frame, on either path.
    void forget_retained_state() {
        jfa_cache_valid_ = false;
        bg_cache_valid_ = false;
        content_cache_valid_ = false;
        overlay_mip_valid_ = false;
        rt_scene_has_overlay_ = false;
        prev_content_snap_.valid = false;
        prev_overlay_snap_.valid = false;
        swap_initialized_.clear();
        swap_damage_.clear();
        plan_lost_ |= kFrameLostPyramids | kFrameLostLayers;
    }

    void destroy_targets() {
        auto drop = [&](RhiTextureHandle& t) {
            if (t) { dev_->destroy_texture(t); t = {}; }
        };
        for (int m = 0; m < kPyramidLevels; ++m) {
        drop(rt_bg_mip_views_[m]);
        drop(rt_overlay_mip_views_[m]);
    }
    drop(rt_scene_);
        drop(rt_content_);
        for (RhiTextureHandle& groups : rt_groups_) drop(groups);
        drop(rt_group_under_);
        drop(rt_bg_mip_);
        drop(rt_overlay_mip_);
        drop(rt_jfa_a_);
        drop(rt_jfa_b_);
        drop(rt_half_);
        drop(rt_qtr_);
        drop(rt_eighth_);
        drop(rt_sixteenth_);
        drop(rt_blur4_);
        drop(rt_blur1_);
        drop(rt_blur2_);
        forget_retained_state();
    }

    void ensure_targets(uint32_t w, uint32_t h) {
        if (rt_w_ == w && rt_h_ == h && rt_scene_) return;
        destroy_targets();
        rt_w_ = w;
        rt_h_ = h;
#if defined(__ANDROID__) || defined(VALDI_GLASS_MOBILE_PROFILE)
        const RhiPixelFormat scene_fmt = RhiPixelFormat::RGBA8Unorm_sRGB;
        rt_scene_       = dev_->create_texture(w, h, scene_fmt);
        rt_content_     = dev_->create_texture(w, h, scene_fmt);
        rt_jfa_a_       = dev_->create_texture(128, 128, RhiPixelFormat::RGBA32Float);
        rt_jfa_b_       = dev_->create_texture(128, 128, RhiPixelFormat::RGBA32Float);
        rt_qtr_         = dev_->create_texture(std::max(1u, w / 4), std::max(1u, h / 4), scene_fmt);
        rt_bg_mip_      = dev_->create_texture(std::max(16u, w), std::max(16u, h), scene_fmt, kPyramidLevels, true, false);
        rt_overlay_mip_ = dev_->create_texture(std::max(16u, w), std::max(16u, h), scene_fmt, kPyramidLevels, true, false);
        for (uint32_t m = 1; m < kPyramidLevels; ++m) {
            rt_bg_mip_views_[m]      = dev_->create_mip_view(rt_bg_mip_, m);
            rt_overlay_mip_views_[m] = dev_->create_mip_view(rt_overlay_mip_, m);
        }
#else
        const RhiPixelFormat scene_fmt = RhiPixelFormat::RGBA16Float;
        rt_scene_       = dev_->create_texture(w, h, scene_fmt);
        rt_content_     = dev_->create_texture(w, h, scene_fmt);
        rt_jfa_a_       = dev_->create_texture(128, 128, RhiPixelFormat::RGBA32Float);
        rt_jfa_b_       = dev_->create_texture(128, 128, RhiPixelFormat::RGBA32Float);
        rt_half_        = dev_->create_texture(std::max(1u, w / 2), std::max(1u, h / 2), scene_fmt);
        rt_qtr_         = dev_->create_texture(std::max(1u, w / 4), std::max(1u, h / 4), scene_fmt);
        rt_eighth_      = dev_->create_texture(std::max(1u, w / 8), std::max(1u, h / 8), scene_fmt);
        rt_blur1_       = dev_->create_texture(std::max(1u, w / 2), std::max(1u, h / 2), scene_fmt);
        rt_blur2_       = dev_->create_texture(std::max(1u, w / 4), std::max(1u, h / 4), scene_fmt);
        rt_bg_mip_      = dev_->create_texture(std::max(16u, w), std::max(16u, h), scene_fmt, kPyramidLevels, false, false);
        rt_overlay_mip_ = dev_->create_texture(std::max(16u, w), std::max(16u, h), scene_fmt, kPyramidLevels, false, false);
#endif
        rt_sixteenth_   = dev_->create_texture(std::max(1u, w / 16), std::max(1u, h / 16), scene_fmt);
        rt_blur4_       = dev_->create_texture(std::max(1u, w / 16), std::max(1u, h / 16), scene_fmt);
        scene_fmt_ = scene_fmt;
    }

    void ensure_atlas(IRhiCommandEncoder& enc, TextAtlas& atlas) {
        if (!atlas_tex_) {
            atlas_tex_ = dev_->create_texture(atlas.size(), atlas.size(),
                                              RhiPixelFormat::R8Unorm, 1, false, true);
        }
        upload_atlas_rows(enc, atlas_tex_, atlas.pixels(), atlas.size(), atlas.size(), atlas.dirty_rows());
        atlas.clear_dirty();
        if (atlas.has_color_glyphs()) {
            if (!color_atlas_tex_) {
                color_atlas_tex_ = dev_->create_texture(atlas.color_size(), atlas.color_size(),
                                                        RhiPixelFormat::RGBA8Unorm_sRGB, 1, false, true);
            }
            upload_atlas_rows(enc, color_atlas_tex_, atlas.color_pixels(), atlas.color_size(), atlas.color_size() * 4,
                              atlas.color_dirty_rows());
        }
        sync_image_textures(enc, atlas.image_textures());
        atlas.clear_color_dirty();
    }

    // Makes the textures of single images the ones the atlas lists: those it no longer lists are
    // destroyed, those with pixels are created and filled.
    void sync_image_textures(IRhiCommandEncoder& enc, const ImageTextures& images) {
        const auto& listed = images.all();
        for (auto it = image_textures_.begin(); it != image_textures_.end();) {
            const uint32_t id = it->first;
            if (std::any_of(listed.begin(), listed.end(), [id](const auto& t) { return t.id == id; })) {
                ++it;
                continue;
            }
            dev_->destroy_texture(it->second);
            it = image_textures_.erase(it);
        }
        for (const ImageTextures::Texture& t : listed) {
            if (t.pixels.empty() || image_textures_.contains(t.id)) continue;
            const RhiTextureHandle tex = dev_->create_texture(t.width, t.height, RhiPixelFormat::RGBA8Unorm_sRGB, 1, false, true);
            if (enc.supports_inline_upload()) {
                enc.upload_texture_rows(tex, t.pixels.data(), t.width * 4u, 0, t.height);
            } else {
                dev_->upload_texture(tex, t.pixels.data(), t.width * 4u);
            }
            image_textures_.emplace(t.id, tex);
        }
    }

    void upload_atlas_rows(IRhiCommandEncoder& enc, RhiTextureHandle tex, const uint8_t* pixels, uint32_t size,
                           uint32_t bytes_per_row, const AtlasDirtyRows& rows) {
        if (!rows.any()) return;
        if (enc.supports_inline_upload()) {
            enc.upload_texture_rows(tex, pixels, bytes_per_row, rows.y0, std::min(rows.y1, size) - rows.y0);
        } else {
            dev_->upload_texture(tex, pixels, bytes_per_row);
        }
    }

    void run_blur_pass(IRhiCommandEncoder& enc,
                       RhiShaderId shader_id,
                       RhiTextureHandle src,
                       RhiTextureHandle dst,
                       float offset,
                       RhiRect roi = {},
                       std::span<const FramePlanStep> parts = {}) {
        ++work_.blur_passes;
        enc.begin_render_pass(dst, RhiLoadAction::DontCare, {0.0f, 0.0f, 0.0f, 1.0f}, roi);
        enc.set_pipeline(dev_->get_pipeline(shader_id));
        RhiBlurParams bp{1.0f / static_cast<float>(src.width), 1.0f / static_cast<float>(src.height), offset, 0.0f};
        enc.set_fragment_bytes(0, &bp, sizeof(bp));
        enc.set_fragment_texture(0, src);
        // All of `roi`, or only these parts of it.
        if (parts.empty()) enc.draw(6);
        for (const FramePlanStep& part : parts) {
            const RhiRect rect = rect_of_step(part);
            if (!rect.valid()) continue;
            enc.set_scissor(rect.x, rect.y, rect.width, rect.height);
            enc.draw(6);
        }
        enc.end_render_pass();
    }

    static RhiRect scale_blur_roi(RhiRect full_roi, uint32_t dst_w, uint32_t dst_h, uint32_t shift, uint32_t pad) {
        if (!full_roi.valid()) return {};
        uint32_t x0 = full_roi.x >> shift;
        uint32_t y0 = full_roi.y >> shift;
        uint32_t x1 = (full_roi.x + full_roi.width + (1u << shift) - 1u) >> shift;
        uint32_t y1 = (full_roi.y + full_roi.height + (1u << shift) - 1u) >> shift;
        x0 = (x0 > pad) ? (x0 - pad) : 0u;
        y0 = (y0 > pad) ? (y0 - pad) : 0u;
        x1 = std::min(dst_w, x1 + pad);
        y1 = std::min(dst_h, y1 + pad);
        if (x1 <= x0 || y1 <= y0) return {};
        return {x0, y0, x1 - x0, y1 - y0};
    }

    void capture_and_blur_into(IRhiCommandEncoder& enc,
                               RhiTextureHandle src_tex,
                               RhiTextureHandle dst_mip,
                               uint32_t px_w,
                               uint32_t px_h,
                               RhiRect roi = {},
                               bool full_mip0 = true) {
        ++work_.captures;
        const bool use_roi = roi.valid() &&
                             (static_cast<uint64_t>(roi.width) * roi.height * 100 <
                              static_cast<uint64_t>(px_w) * px_h * 75);
        if (!full_mip0 && use_roi) {
            RhiRect r0 = scale_blur_roi(roi, px_w, px_h, 0, 16);
            if (r0.valid()) {
                enc.blit_texture_region(src_tex, 0, dst_mip, 0, r0.x, r0.y, r0.width, r0.height);
            } else {
                enc.blit_texture(src_tex, 0, dst_mip, 0, px_w, px_h);
            }
        } else {
            enc.blit_texture(src_tex, 0, dst_mip, 0, px_w, px_h);
        }

        // Always build a strictly monotonic downsample pyramid (mip 0 = sharp, mip 1 = 1/2, mip 2 = 1/4, mip 3 = 1/8)
        // on every platform so variableBlur / progressive blur sweeps blur radius continuously without
        // upsampled heavy-blur pollution in mip 1/2 (which caused sharp-over-blur ghosting on Web/macOS).
        const RhiTextureHandle* mip_views =
            (dst_mip.id == rt_bg_mip_.id) ? rt_bg_mip_views_ :
            ((dst_mip.id == rt_overlay_mip_.id) ? rt_overlay_mip_views_ : nullptr);
        if (mip_views && mip_views[1] && mip_views[2] && mip_views[3] && mip_views[4]) {
            // Zero-Copy Direct-to-Mip Kawase Downsample Pyramid: eliminates 3 vkCmdCopyImage passes & 6 barriers!
            RhiRect mr1 = use_roi ? scale_blur_roi(roi, mip_views[1].width, mip_views[1].height, 1, 16) : RhiRect{};
            RhiRect mr2 = use_roi ? scale_blur_roi(roi, mip_views[2].width, mip_views[2].height, 2, 12) : RhiRect{};
            RhiRect mr3 = use_roi ? scale_blur_roi(roi, mip_views[3].width, mip_views[3].height, 3,  8) : RhiRect{};
            run_blur_pass(enc, RhiShaderId::BlurDown, src_tex,      mip_views[1], 1.5f, mr1);
            run_blur_pass(enc, RhiShaderId::BlurDown, mip_views[1], mip_views[2], 2.2f, mr2);
            run_blur_pass(enc, RhiShaderId::BlurDown, mip_views[2], mip_views[3], 2.5f, mr3);
            RhiRect mr4 = use_roi ? scale_blur_roi(roi, rt_sixteenth_.width, rt_sixteenth_.height, 4, FramePlanner::kPadSixteenth) : RhiRect{};
            run_blur_pass(enc, RhiShaderId::BlurDown, mip_views[3], rt_sixteenth_, FramePlanner::kBlurOffsetSixteenth, mr4);
            run_blur_pass(enc, RhiShaderId::BlurUp, rt_sixteenth_, mip_views[4], FramePlanner::kBlurOffsetBlur4, mr4);
        } else {
            RhiRect r1 = use_roi ? scale_blur_roi(roi, rt_half_.width,   rt_half_.height,   1, 16) : RhiRect{};
            RhiRect r2 = use_roi ? scale_blur_roi(roi, rt_qtr_.width,    rt_qtr_.height,    2, 12) : RhiRect{};
            RhiRect r3 = use_roi ? scale_blur_roi(roi, rt_eighth_.width, rt_eighth_.height, 3,  8) : RhiRect{};
            run_blur_pass(enc, RhiShaderId::BlurDown, src_tex,  rt_half_,   1.5f, r1);
            run_blur_pass(enc, RhiShaderId::BlurDown, rt_half_, rt_qtr_,    2.2f, r2);
            run_blur_pass(enc, RhiShaderId::BlurDown, rt_qtr_,  rt_eighth_, 2.5f, r3);
            if (r1.valid()) enc.blit_texture_region(rt_half_,   0, dst_mip, 1, r1.x, r1.y, r1.width, r1.height);
            else            enc.blit_texture(rt_half_,          0, dst_mip, 1, rt_half_.width, rt_half_.height);
            if (r2.valid()) enc.blit_texture_region(rt_qtr_,    0, dst_mip, 2, r2.x, r2.y, r2.width, r2.height);
            else            enc.blit_texture(rt_qtr_,           0, dst_mip, 2, rt_qtr_.width, rt_qtr_.height);
            if (r3.valid()) enc.blit_texture_region(rt_eighth_, 0, dst_mip, 3, r3.x, r3.y, r3.width, r3.height);
            else            enc.blit_texture(rt_eighth_,        0, dst_mip, 3, rt_eighth_.width, rt_eighth_.height);
            RhiRect r4 = use_roi ? scale_blur_roi(roi, rt_sixteenth_.width, rt_sixteenth_.height, 4, FramePlanner::kPadSixteenth) : RhiRect{};
            run_blur_pass(enc, RhiShaderId::BlurDown, rt_eighth_, rt_sixteenth_, FramePlanner::kBlurOffsetSixteenth, r4);
            run_blur_pass(enc, RhiShaderId::BlurUp, rt_sixteenth_, rt_blur4_, FramePlanner::kBlurOffsetBlur4, r4);
            if (r4.valid()) enc.blit_texture_region(rt_blur4_, 0, dst_mip, 4, r4.x, r4.y, r4.width, r4.height);
            else            enc.blit_texture(rt_blur4_, 0, dst_mip, 4, rt_blur4_.width, rt_blur4_.height);
        }
    }

    static void hash_bytes(uint64_t& h, const void* ptr, size_t len) {
        const auto* p = static_cast<const uint8_t*>(ptr);
        for (size_t i = 0; i < len; ++i) {
            h ^= p[i];
            h *= 1099511628211ull;
        }
    }

    static bool rect_onscreen(float x, float y, float w, float h, float vp_w, float vp_h, float pad = 40.0f) {
        return (x + w > -pad && x < vp_w + pad && y + h > -pad && y < vp_h + pad && w > 0.01f && h > 0.01f);
    }

    static bool rect_overlaps(const Rect& a, const Rect& b) {
        return a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y;
    }

    static bool rhi_rect_overlaps(const RhiRect& a, const RhiRect& b) {
        if (!a.valid() || !b.valid()) return false;
        return a.x < b.x + b.width && a.x + a.width > b.x &&
               a.y < b.y + b.height && a.y + a.height > b.y;
    }

    static bool rhi_rect_contains(const RhiRect& outer, const RhiRect& inner) {
        if (!inner.valid()) return true;
        if (!outer.valid()) return false;
        return inner.x >= outer.x && inner.y >= outer.y &&
               inner.x + inner.width <= outer.x + outer.width &&
               inner.y + inner.height <= outer.y + outer.height;
    }

    static bool batch_is_visible(const DrawBatch& b, const GlassScene& scene) {
        const float vw = scene.viewport_w, vh = scene.viewport_h;
        const auto on_screen = [&scene](const auto& i, float w, float h, float margin = 40.0f) {
            const Rect box = on_surface(scene.clips, i.clip_id, {i.x, i.y, i.w, i.h});
            return rect_onscreen(box.x, box.y, box.w, box.h, w, h, margin);
        };
        switch (b.kind) {
            case BatchKind::MeshGradient:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.mesh_grads.size(); ++k) {
                    const auto& m = scene.mesh_grads[b.offset + k];
                    if (on_screen(m, vw, vh)) return true;
                }
                return false;
            case BatchKind::Shadow:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.shadows.size(); ++k) {
                    const auto& s = scene.shadows[b.offset + k];
                    if (on_screen(s, vw, vh, 64.0f)) return true;
                }
                return false;
            case BatchKind::Quad:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.quads.size(); ++k) {
                    const auto& q = scene.quads[b.offset + k];
                    if (on_screen(q, vw, vh)) return true;
                }
                return false;
            case BatchKind::Effect:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.effects.size(); ++k) {
                    if (on_screen(scene.effects[b.offset + k], vw, vh)) return true;
                }
                return false;
            case BatchKind::Gradient:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.gradients.size(); ++k) {
                    const auto& g = scene.gradients[b.offset + k];
                    if (on_screen(g, vw, vh)) return true;
                }
                return false;
            case BatchKind::MonoSprite:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.mono_sprites.size(); ++k) {
                    const auto& sp = scene.mono_sprites[b.offset + k];
                    if (on_screen(sp, vw, vh)) return true;
                }
                return false;
            case BatchKind::PolySprite:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.poly_sprites.size(); ++k) {
                    const auto& ps = scene.poly_sprites[b.offset + k];
                    if (on_screen(ps, vw, vh)) return true;
                }
                return false;
            case BatchKind::GlassBg:
            case BatchKind::GlassFg:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                    const auto& g = scene.glasses[b.offset + k];
                    if (on_screen(g, vw, vh)) return true;
                }
                return false;
            case BatchKind::JfaGlass:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.jfa_glasses.size(); ++k) {
                    const auto& jg = scene.jfa_glasses[b.offset + k];
                    if (rect_onscreen(jg.x, jg.y, jg.w, jg.h, vw, vh)) return true;
                }
                return false;
            case BatchKind::VariableBlur:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.var_blurs.size(); ++k) {
                    const auto& vb = scene.var_blurs[b.offset + k];
                    if (rect_onscreen(vb.x, vb.y, vb.w, vb.h, vw, vh)) return true;
                }
                return false;
        }
        return true;
    }

    // The upright box of one clip.
    static Rect clip_box(const ClipRect& c) { return turned_bounds({c.x, c.y, c.w, c.h}, c.rotation); }

    static Rect clamp_rect_to_clip(Rect r, uint32_t clip_id, const std::vector<ClipRect>& clips) {
        if (clip_id == 0u || clip_id >= clips.size()) return r;
        if (is_plane(clips, clip_id)) return on_surface(clips, clip_id, r);
        const Rect cr = clip_box(clips[clip_id]);
        float x0 = std::max(r.x, cr.x - 1.0f);
        float y0 = std::max(r.y, cr.y - 1.0f);
        float x1 = std::min(r.x + r.w, cr.x + cr.w + 1.0f);
        float y1 = std::min(r.y + r.h, cr.y + cr.h + 1.0f);
        if (x1 <= x0 || y1 <= y0) return {0.0f, 0.0f, 0.0f, 0.0f};
        return on_surface(clips, clip_id, {x0, y0, x1 - x0, y1 - y0});
    }

    static bool batch_overlaps_pt(const DrawBatch& b, const GlassScene& scene, const Rect& target) {
        switch (b.kind) {
            case BatchKind::MeshGradient: return true;
            case BatchKind::Shadow:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.shadows.size(); ++k) {
                    const auto& s = scene.shadows[b.offset + k];
                    Rect r = clamp_rect_to_clip({s.x - 40.0f, s.y - 40.0f, s.w + 80.0f, s.h + 80.0f}, s.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
            case BatchKind::Quad:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.quads.size(); ++k) {
                    const auto& q = scene.quads[b.offset + k];
                    Rect r = clamp_rect_to_clip({q.x - 6.0f, q.y - 6.0f, q.w + 12.0f, q.h + 12.0f}, q.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
            case BatchKind::Effect:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.effects.size(); ++k) {
                    const auto& e = scene.effects[b.offset + k];
                    Rect r = clamp_rect_to_clip(turned_bounds({e.x, e.y, e.w, e.h}, e.rotation), e.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
            case BatchKind::Gradient:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.gradients.size(); ++k) {
                    const auto& g = scene.gradients[b.offset + k];
                    Rect r = clamp_rect_to_clip({g.x - 4.0f, g.y - 4.0f, g.w + 8.0f, g.h + 8.0f}, g.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
            case BatchKind::MonoSprite:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.mono_sprites.size(); ++k) {
                    const auto& sp = scene.mono_sprites[b.offset + k];
                    Rect r = clamp_rect_to_clip({sp.x - 4.0f, sp.y - 4.0f, sp.w + 8.0f, sp.h + 8.0f}, sp.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
            case BatchKind::PolySprite:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.poly_sprites.size(); ++k) {
                    const auto& ps = scene.poly_sprites[b.offset + k];
                    Rect r = clamp_rect_to_clip({ps.x - 4.0f, ps.y - 4.0f, ps.w + 8.0f, ps.h + 8.0f}, ps.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
            case BatchKind::GlassBg:
            case BatchKind::GlassFg:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                    const auto& g = scene.glasses[b.offset + k];
                    Rect r = clamp_rect_to_clip({g.x - 28.0f, g.y - 28.0f, g.w + 56.0f, g.h + 56.0f}, g.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
            case BatchKind::JfaGlass:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.jfa_glasses.size(); ++k) {
                    const auto& jg = scene.jfa_glasses[b.offset + k];
                    Rect r = clamp_rect_to_clip({jg.x - 28.0f, jg.y - 28.0f, jg.w + 56.0f, jg.h + 56.0f}, jg.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
            case BatchKind::VariableBlur:
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.var_blurs.size(); ++k) {
                    const auto& vb = scene.var_blurs[b.offset + k];
                    Rect r = clamp_rect_to_clip({vb.x - 16.0f, vb.y - 16.0f, vb.w + 32.0f, vb.h + 32.0f}, vb.clip_id, scene.clips);
                    if (r.w > 0.0f && rect_overlaps(r, target)) return true;
                }
                return false;
        }
        return true;
    }

    // Returns true iff a layer has NO VariableBlur and NO non-nested glass-on-glass overlap within itself
    // (meaning every pixel in the layer can be safely updated via disjoint ScopedArea render passes!).
    static bool layer_supports_scoped_damage(const std::vector<DrawBatch>& batches, const GlassScene& scene) {
        std::vector<Rect> seen;
        for (const auto& b : batches) {
            if (b.kind == BatchKind::VariableBlur || b.kind == BatchKind::MeshGradient) return false;
            if (b.kind == BatchKind::JfaGlass) {
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.jfa_glasses.size(); ++k) {
                    const auto& jg = scene.jfa_glasses[b.offset + k];
                    Rect r{jg.x, jg.y, jg.w, jg.h};
                    for (const auto& p : seen) if (rect_overlaps(r, p)) return false;
                    seen.push_back(r);
                }
            } else if (b.kind == BatchKind::GlassBg && b.offset < scene.glasses.size()) {
                if ((scene.glasses[b.offset].flags & kGlassNestedBit) != 0u) continue;
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                    const auto& gi = scene.glasses[b.offset + k];
                    const Rect r = on_surface(scene.clips, gi);
                    for (const auto& p : seen) if (rect_overlaps(r, p)) return false;
                }
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                    const auto& gi = scene.glasses[b.offset + k];
                    seen.push_back(on_surface(scene.clips, gi));
                }
            }
        }
        return true;
    }

    static void fill_layer_snapshot(LayerSnapshot& snap,
                                    const std::vector<DrawBatch>& batches,
                                    const GlassScene& scene) {
        snap.valid = true;
        snap.pointer_x = scene.pointer_x;
        snap.pointer_y = scene.pointer_y;
        snap.clips = scene.clips;
        snap.shadows.clear();
        snap.quads.clear();
        snap.sprites.clear();
        snap.polys.clear();
        snap.glasses.clear();
        snap.jfas.clear();
        snap.var_blurs.clear();
        for (const auto& b : batches) {
            switch (b.kind) {
                case BatchKind::Shadow:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.shadows.size(); ++k)
                        snap.shadows.push_back(scene.shadows[b.offset + k]);
                    break;
                case BatchKind::Quad:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.quads.size(); ++k)
                        snap.quads.push_back(scene.quads[b.offset + k]);
                    break;
                case BatchKind::MonoSprite:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.mono_sprites.size(); ++k)
                        snap.sprites.push_back(scene.mono_sprites[b.offset + k]);
                    break;
                case BatchKind::PolySprite:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.poly_sprites.size(); ++k)
                        snap.polys.push_back(scene.poly_sprites[b.offset + k]);
                    break;
                case BatchKind::GlassBg:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k)
                        snap.glasses.push_back(scene.glasses[b.offset + k]);
                    break;
                case BatchKind::JfaGlass:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.jfa_glasses.size(); ++k)
                        snap.jfas.push_back(scene.jfa_glasses[b.offset + k]);
                    break;
                case BatchKind::VariableBlur:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.var_blurs.size(); ++k)
                        snap.var_blurs.push_back(scene.var_blurs[b.offset + k]);
                    break;
                default:
                    break;
            }
        }
    }

    struct RawBox { float x0, y0, x1, y1; };

    // Computes exact point-space damage boxes between `prev` and `cur` for a single layer.
    // Compares ClipRect values per-primitive so scrolling rows entering/leaving ClipRect table NEVER invalidates static chrome!
    static bool diff_layer_boxes(const LayerSnapshot& prev,
                                 const LayerSnapshot& cur,
                                 float vp_w,
                                 float vp_h,
                                 std::vector<RawBox>& out_boxes) {
        if (!prev.valid) return false;
        if ((!cur.glasses.empty() || !cur.jfas.empty()) &&
            (prev.pointer_x != cur.pointer_x || prev.pointer_y != cur.pointer_y)) {
            return false;
        }
        if (prev.var_blurs.size() != cur.var_blurs.size()) return false;

        auto same_clip = [&](uint32_t ca, uint32_t cb) -> bool {
            const bool va = (ca > 0u && ca < prev.clips.size());
            const bool vb = (cb > 0u && cb < cur.clips.size());
            if (!va && !vb) return true;
            if (va != vb) return false;
            if (std::memcmp(&prev.clips[ca], &cur.clips[cb], sizeof(ClipRect)) != 0) return false;
            const uint32_t plane = cur.clips[cb].plane;
            return plane == 0 || std::memcmp(&prev.clips[plane], &cur.clips[plane], sizeof(ClipRect)) == 0;
        };

        auto add_box = [&](float x, float y, float w, float h, float pad, uint32_t clip_id, const std::vector<ClipRect>& clips) {
            if (clip_id < clips.size() && clips[clip_id].plane != 0) {
                const Rect box = clamp_rect_to_clip({x - pad, y - pad, w + pad * 2.0f, h + pad * 2.0f}, clip_id, clips);
                x = box.x; y = box.y; w = box.w; h = box.h;
                pad = 0.0f;
                clip_id = 0;
            }
            float x0 = std::clamp(x - pad, 0.0f, vp_w);
            float y0 = std::clamp(y - pad, 0.0f, vp_h);
            float x1 = std::clamp(x + w + pad, 0.0f, vp_w);
            float y1 = std::clamp(y + h + pad, 0.0f, vp_h);
            if (clip_id > 0u && clip_id < clips.size()) {
                const Rect cr = clip_box(clips[clip_id]);
                x0 = std::max(x0, cr.x - 1.0f);
                y0 = std::max(y0, cr.y - 1.0f);
                x1 = std::min(x1, cr.x + cr.w + 1.0f);
                y1 = std::min(y1, cr.y + cr.h + 1.0f);
            }
            if (x1 > x0 && y1 > y0) out_boxes.push_back({x0, y0, x1, y1});
        };
        auto diff_vec = [&](const auto& a, const auto& b, float pad, auto get_clip, auto strip_clip) {
            size_t n = std::max(a.size(), b.size());
            for (size_t i = 0; i < n; ++i) {
                if (i >= a.size()) {
                    add_box(b[i].x, b[i].y, b[i].w, b[i].h, pad, get_clip(b[i]), cur.clips);
                } else if (i >= b.size()) {
                    add_box(a[i].x, a[i].y, a[i].w, a[i].h, pad, get_clip(a[i]), prev.clips);
                } else {
                    const uint32_t ca = get_clip(a[i]);
                    const uint32_t cb = get_clip(b[i]);
                    auto na = strip_clip(a[i]);
                    auto nb = strip_clip(b[i]);
                    if (!same_clip(ca, cb) || std::memcmp(&na, &nb, sizeof(na)) != 0) {
                        add_box(a[i].x, a[i].y, a[i].w, a[i].h, pad, ca, prev.clips);
                        add_box(b[i].x, b[i].y, b[i].w, b[i].h, pad, cb, cur.clips);
                    }
                }
            }
        };
        diff_vec(prev.quads,   cur.quads,   8.0f,  [](const QuadInstance& q)       { return q.clip_id; },
                 [](QuadInstance q)       { q.clip_id = 0; return q; });
        diff_vec(prev.sprites, cur.sprites, 6.0f,  [](const MonoSpriteInstance& s) { return s.clip_id; },
                 [](MonoSpriteInstance s) { s.clip_id = 0; return s; });
        diff_vec(prev.polys,   cur.polys,   6.0f,  [](const PolySpriteInstance& p) { return p.clip_id; },
                 [](PolySpriteInstance p) { p.clip_id = 0; return p; });
        diff_vec(prev.shadows, cur.shadows, 36.0f, [](const ShadowInstance& s)     { return s.clip_id; },
                 [](ShadowInstance s)     { s.clip_id = 0; return s; });
        diff_vec(prev.glasses, cur.glasses, 32.0f, [](const GlassInstance& g)      { return g.clip_id; },
                 [](GlassInstance g)      { g.clip_id = 0; return g; });
        diff_vec(prev.jfas,    cur.jfas,    32.0f, [](const JfaGlassInstance& j)   { return j.clip_id; },
                 [](JfaGlassInstance j)   { j.clip_id = 0; return j; });
        return true;
    }

    // Clusters raw damage boxes into at most 4 disjoint TBDR ScopedAreas; returns false if area >= 60% of screen.
    static bool cluster_boxes_to_areas(std::vector<RawBox> boxes,
                                       float scale_factor,
                                       uint32_t px_w,
                                       uint32_t px_h,
                                       std::vector<ScopedArea>& out_areas) {
        out_areas.clear();
        if (boxes.empty()) return true;

        bool merged = true;
        while (merged) {
            merged = false;
            for (size_t i = 0; i < boxes.size() && !merged; ++i) {
                for (size_t j = i + 1; j < boxes.size(); ++j) {
                    const auto& a = boxes[i];
                    const auto& b = boxes[j];
                    if (a.x0 <= b.x1 + 24.0f && a.x1 + 24.0f >= b.x0 &&
                        a.y0 <= b.y1 + 24.0f && a.y1 + 24.0f >= b.y0) {
                        boxes[i] = {std::min(a.x0, b.x0), std::min(a.y0, b.y0), std::max(a.x1, b.x1), std::max(a.y1, b.y1)};
                        boxes.erase(boxes.begin() + static_cast<ptrdiff_t>(j));
                        merged = true;
                        break;
                    }
                }
            }
        }
        while (boxes.size() > 4) {
            size_t bi1 = 0, bi2 = 1;
            float best_cost = 1e30f;
            for (size_t i = 0; i < boxes.size(); ++i) {
                float ai = (boxes[i].x1 - boxes[i].x0) * (boxes[i].y1 - boxes[i].y0);
                for (size_t j = i + 1; j < boxes.size(); ++j) {
                    float aj = (boxes[j].x1 - boxes[j].x0) * (boxes[j].y1 - boxes[j].y0);
                    float ux0 = std::min(boxes[i].x0, boxes[j].x0), uy0 = std::min(boxes[i].y0, boxes[j].y0);
                    float ux1 = std::max(boxes[i].x1, boxes[j].x1), uy1 = std::max(boxes[i].y1, boxes[j].y1);
                    float cost = (ux1 - ux0) * (uy1 - uy0) - (ai + aj);
                    if (cost < best_cost) { best_cost = cost; bi1 = i; bi2 = j; }
                }
            }
            boxes[bi1] = {
                std::min(boxes[bi1].x0, boxes[bi2].x0), std::min(boxes[bi1].y0, boxes[bi2].y0),
                std::max(boxes[bi1].x1, boxes[bi2].x1), std::max(boxes[bi1].y1, boxes[bi2].y1)
            };
            boxes.erase(boxes.begin() + static_cast<ptrdiff_t>(bi2));
        }

        const float sf = std::max(scale_factor, 1.0f);
        const uint64_t total_area = static_cast<uint64_t>(px_w) * static_cast<uint64_t>(px_h);
        uint64_t dirty_area = 0;
        for (const auto& b : boxes) {
            // Align to 16px tile boundaries so Adreno/Mali GMEM tiles never straddle unaligned edges!
            uint32_t x0 = static_cast<uint32_t>(std::clamp(std::floor(b.x0 * sf), 0.0f, static_cast<float>(px_w))) & ~15u;
            uint32_t y0 = static_cast<uint32_t>(std::clamp(std::floor(b.y0 * sf), 0.0f, static_cast<float>(px_h))) & ~15u;
            uint32_t x1 = std::min(px_w, (static_cast<uint32_t>(std::clamp(std::ceil(b.x1 * sf), 0.0f, static_cast<float>(px_w))) + 15u) & ~15u);
            uint32_t y1 = std::min(px_h, (static_cast<uint32_t>(std::clamp(std::ceil(b.y1 * sf), 0.0f, static_cast<float>(px_h))) + 15u) & ~15u);
            if (x1 > x0 && y1 > y0) {
                uint32_t rw = x1 - x0, rh = y1 - y0;
                dirty_area += static_cast<uint64_t>(rw) * static_cast<uint64_t>(rh);
                out_areas.push_back({
                    {x0, y0, rw, rh},
                    {static_cast<float>(x0) / sf, static_cast<float>(y0) / sf, static_cast<float>(rw) / sf, static_cast<float>(rh) / sf}
                });
            }
        }
        if (dirty_area * 100 >= total_area * 86) {
            out_areas.clear();
            return false;
        }
        return true;
    }

    static uint64_t hash_layer_batches(uint64_t seed,
                                       const std::vector<DrawBatch>& batches,
                                       const GlassScene& scene,
                                       bool include_pointer_and_clips,
                                       bool include_pointer = true) {
        uint64_t h = seed;
        uint32_t cnt = static_cast<uint32_t>(batches.size());
        hash_bytes(h, &cnt, sizeof(cnt));
        if (include_pointer_and_clips) {
            hash_bytes(h, &scene.scale_factor, sizeof(scene.scale_factor));
            if (!scene.clips.empty()) {
                hash_bytes(h, scene.clips.data(), scene.clips.size() * sizeof(ClipRect));
            }
        }
        bool has_reactive_glass = false;
        for (const auto& b : batches) {
            hash_bytes(h, &b.kind, sizeof(b.kind));
            hash_bytes(h, &b.count, sizeof(b.count));
            hash_bytes(h, &b.texture_id, sizeof(b.texture_id));
            switch (b.kind) {
                case BatchKind::MeshGradient:
                    if (b.offset + b.count <= scene.mesh_grads.size())
                        hash_bytes(h, &scene.mesh_grads[b.offset], b.count * sizeof(MeshGradientInstance));
                    break;
                case BatchKind::Shadow:
                    if (b.offset + b.count <= scene.shadows.size())
                        hash_bytes(h, &scene.shadows[b.offset], b.count * sizeof(ShadowInstance));
                    break;
                case BatchKind::Quad:
                    if (b.offset + b.count <= scene.quads.size())
                        hash_bytes(h, &scene.quads[b.offset], b.count * sizeof(QuadInstance));
                    break;
                case BatchKind::Effect:
                    if (b.offset + b.count <= scene.effects.size())
                        hash_bytes(h, &scene.effects[b.offset], b.count * sizeof(EffectInstance));
                    break;
                case BatchKind::Gradient:
                    if (b.offset + b.count <= scene.gradients.size())
                        hash_bytes(h, &scene.gradients[b.offset], b.count * sizeof(GradientInstance));
                    break;
                case BatchKind::MonoSprite:
                    if (b.offset + b.count <= scene.mono_sprites.size())
                        hash_bytes(h, &scene.mono_sprites[b.offset], b.count * sizeof(MonoSpriteInstance));
                    break;
                case BatchKind::PolySprite:
                    if (b.offset + b.count <= scene.poly_sprites.size())
                        hash_bytes(h, &scene.poly_sprites[b.offset], b.count * sizeof(PolySpriteInstance));
                    break;
                case BatchKind::GlassBg:
                case BatchKind::GlassFg:
                    has_reactive_glass = true;
                    if (b.offset + b.count <= scene.glasses.size())
                        hash_bytes(h, &scene.glasses[b.offset], b.count * sizeof(GlassInstance));
                    break;
                case BatchKind::JfaGlass:
                    has_reactive_glass = true;
                    if (b.offset + b.count <= scene.jfa_glasses.size())
                        hash_bytes(h, &scene.jfa_glasses[b.offset], b.count * sizeof(JfaGlassInstance));
                    break;
                case BatchKind::VariableBlur:
                    if (b.offset + b.count <= scene.var_blurs.size())
                        hash_bytes(h, &scene.var_blurs[b.offset], b.count * sizeof(VariableBlurInstance));
                    break;
            }
        }
        if (include_pointer_and_clips && include_pointer && has_reactive_glass) {
            hash_bytes(h, &scene.pointer_x, sizeof(scene.pointer_x));
            hash_bytes(h, &scene.pointer_y, sizeof(scene.pointer_y));
        }
        return h;
    }

    static RhiRect compute_glass_roi_px(const std::vector<DrawBatch>& batches,
                                        size_t start_idx,
                                        size_t end_idx,
                                        const GlassScene& scene,
                                        uint32_t px_w,
                                        uint32_t px_h) {
        float x0 = scene.viewport_w, y0 = scene.viewport_h, x1 = 0.0f, y1 = 0.0f;
        auto acc = [&](float x, float y, float w, float h) {
            x0 = std::min(x0, x - 36.0f);
            y0 = std::min(y0, y - 36.0f);
            x1 = std::max(x1, x + w + 36.0f);
            y1 = std::max(y1, y + h + 36.0f);
        };
        for (size_t i = start_idx; i < end_idx && i < batches.size(); ++i) {
            const auto& b = batches[i];
            if (b.kind == BatchKind::GlassBg) {
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                    const Rect g = on_surface(scene.clips, scene.glasses[b.offset + k]);
                    acc(g.x, g.y, g.w, g.h);
                }
            } else if (b.kind == BatchKind::JfaGlass) {
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.jfa_glasses.size(); ++k) {
                    const auto& jg = scene.jfa_glasses[b.offset + k];
                    acc(jg.x, jg.y, jg.w, jg.h);
                }
            } else if (b.kind == BatchKind::VariableBlur) {
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.var_blurs.size(); ++k) {
                    const auto& vb = scene.var_blurs[b.offset + k];
                    const Rect seen = on_surface(scene.clips, vb.clip_id, {vb.x, vb.y, vb.w, vb.h});
                    acc(seen.x, seen.y, seen.w, seen.h);
                }
            }
        }
        if (x1 <= x0 || y1 <= y0) return {};
        float sf = std::max(scene.scale_factor, 1.0f);
        uint32_t gx0 = static_cast<uint32_t>(std::clamp(std::floor(x0 * sf), 0.0f, static_cast<float>(px_w))) & ~15u;
        uint32_t gy0 = static_cast<uint32_t>(std::clamp(std::floor(y0 * sf), 0.0f, static_cast<float>(px_h))) & ~15u;
        uint32_t gx1 = std::min(px_w, (static_cast<uint32_t>(std::clamp(std::ceil(x1 * sf), 0.0f, static_cast<float>(px_w))) + 15u) & ~15u);
        uint32_t gy1 = std::min(px_h, (static_cast<uint32_t>(std::clamp(std::ceil(y1 * sf), 0.0f, static_cast<float>(px_h))) + 15u) & ~15u);
        if (gx1 <= gx0 || gy1 <= gy0) return {};
        return {gx0, gy0, gx1 - gx0, gy1 - gy0};
    }

    // Computes tight union bounding box of ALL visible primitives in `batches` (so Layer 2 never opens a full-screen RenderPass for a 48pt Dock!).
    static ScopedArea compute_layer_draw_bounds(const std::vector<DrawBatch>& batches,
                                                const GlassScene& scene,
                                                uint32_t px_w,
                                                uint32_t px_h) {
        float x0 = scene.viewport_w, y0 = scene.viewport_h, x1 = 0.0f, y1 = 0.0f;
        auto acc = [&](float x, float y, float w, float h, float pad) {
            x0 = std::min(x0, x - pad);
            y0 = std::min(y0, y - pad);
            x1 = std::max(x1, x + w + pad);
            y1 = std::max(y1, y + h + pad);
        };
        for (const auto& b : batches) {
            switch (b.kind) {
                case BatchKind::MeshGradient:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.mesh_grads.size(); ++k) {
                        const auto& m = scene.mesh_grads[b.offset + k]; acc(m.x, m.y, m.w, m.h, 4.0f);
                    }
                    break;
                case BatchKind::Shadow:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.shadows.size(); ++k) {
                        const auto& s = scene.shadows[b.offset + k]; acc(s.x, s.y, s.w, s.h, 42.0f);
                    }
                    break;
                case BatchKind::Quad:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.quads.size(); ++k) {
                        const auto& q = scene.quads[b.offset + k]; acc(q.x, q.y, q.w, q.h, 6.0f);
                    }
                    break;
                case BatchKind::Effect:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.effects.size(); ++k) {
                        const auto& e = scene.effects[b.offset + k];
                        const Rect r = turned_bounds({e.x, e.y, e.w, e.h}, e.rotation);
                        acc(r.x, r.y, r.w, r.h, 4.0f);
                    }
                    break;
                case BatchKind::Gradient:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.gradients.size(); ++k) {
                        const auto& g = scene.gradients[b.offset + k]; acc(g.x, g.y, g.w, g.h, 4.0f);
                    }
                    break;
                case BatchKind::MonoSprite:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.mono_sprites.size(); ++k) {
                        const auto& sp = scene.mono_sprites[b.offset + k]; acc(sp.x, sp.y, sp.w, sp.h, 4.0f);
                    }
                    break;
                case BatchKind::PolySprite:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.poly_sprites.size(); ++k) {
                        const auto& ps = scene.poly_sprites[b.offset + k]; acc(ps.x, ps.y, ps.w, ps.h, 4.0f);
                    }
                    break;
                case BatchKind::GlassBg:
                case BatchKind::GlassFg:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                        const auto& g = scene.glasses[b.offset + k]; acc(g.x, g.y, g.w, g.h, 28.0f);
                    }
                    break;
                case BatchKind::JfaGlass:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.jfa_glasses.size(); ++k) {
                        const auto& jg = scene.jfa_glasses[b.offset + k]; acc(jg.x, jg.y, jg.w, jg.h, 28.0f);
                    }
                    break;
                case BatchKind::VariableBlur:
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.var_blurs.size(); ++k) {
                        const auto& vb = scene.var_blurs[b.offset + k]; acc(vb.x, vb.y, vb.w, vb.h, 16.0f);
                    }
                    break;
            }
        }
        if (x1 <= x0 || y1 <= y0) return {{0, 0, px_w, px_h}, {0, 0, scene.viewport_w, scene.viewport_h}};
        float sf = std::max(scene.scale_factor, 1.0f);
        uint32_t gx0 = static_cast<uint32_t>(std::clamp(std::floor(x0 * sf), 0.0f, static_cast<float>(px_w))) & ~15u;
        uint32_t gy0 = static_cast<uint32_t>(std::clamp(std::floor(y0 * sf), 0.0f, static_cast<float>(px_h))) & ~15u;
        uint32_t gx1 = std::min(px_w, (static_cast<uint32_t>(std::clamp(std::ceil(x1 * sf), 0.0f, static_cast<float>(px_w))) + 15u) & ~15u);
        uint32_t gy1 = std::min(px_h, (static_cast<uint32_t>(std::clamp(std::ceil(y1 * sf), 0.0f, static_cast<float>(px_h))) + 15u) & ~15u);
        if (gx1 <= gx0 || gy1 <= gy0) return {{0, 0, px_w, px_h}, {0, 0, scene.viewport_w, scene.viewport_h}};
        return {
            {gx0, gy0, gx1 - gx0, gy1 - gy0},
            {static_cast<float>(gx0) / sf, static_cast<float>(gy0) / sf, static_cast<float>(gx1 - gx0) / sf, static_cast<float>(gy1 - gy0) / sf}
        };
    }

    // ---------------------------------------------------------------------------------------
    // Drawing shared by the two ways a scene becomes a frame: encode_scene (this renderer's own
    // decisions) and execute_plan (the FramePlanner's). What is drawn with which pipeline and
    // bindings is here, once; when, into what and reading what is the caller's.
    // ---------------------------------------------------------------------------------------

    // What every draw into a scene-sized target starts from. Glass and JFA draws replace the
    // uniforms of slot 0 and put this back when they are done.
    static void bind_frame_state(IRhiCommandEncoder& enc, const RhiFrameUniforms& fu, const FrameBuffers& bufs) {
        enc.set_vertex_bytes(0, &fu, sizeof(fu));
        enc.set_vertex_buffer(2, bufs.clips, 0);
        enc.set_fragment_buffer(2, bufs.clips, 0);
    }

    // How a glass batch is drawn: its pipeline, whether its glasses are one merged shape, and
    // whether their interiors get a draw of their own.
    struct GlassBatchDraw {
        RhiShaderId pso = RhiShaderId::GlassBg;
        bool merged = false;
        bool interior = false;
    };

    // encode_scene's own choice for a glass batch. The plan makes the same one
    // (FramePlanner::draw_glass); execute_plan takes it from the step.
    static GlassBatchDraw choose_glass_draw(const DrawBatch& b, const GlassScene& scene) {
        GlassBatchDraw d;
        d.merged = (b.count > 1 && b.offset < scene.glasses.size() && scene.glasses[b.offset].merge_group != 0u);
        if (b.kind == BatchKind::GlassBg) {
            d.pso = RhiShaderId::GlassBg;
            if (!d.merged && b.offset < scene.glasses.size()) {
                bool all_std_large_rim = true;
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                    const auto& gi = scene.glasses[b.offset + k];
                    uint32_t prof = (gi.flags >> kGlassProfileShift) & kGlassProfileMask;
                    uint32_t grain = (gi.flags >> kGlassFrostGrainShift) & kGlassFrostGrainMask;
                    constexpr uint32_t kExtBgFlags =
                        kGlassPressBloomBit | kGlassCompactBit | kGlassNoBleedBit | kGlassConicSpecularBit |
                        kGlassMotionBlurBit | (kGlassRippleMask << kGlassRippleShift) |
                        (kGlassBloomGloomMask << kGlassBloomGloomShift) |
                        (kGlassDistortMask << kGlassDistortShift) |
                        (kGlassMosaicMask << kGlassMosaicShift) | kGlassZoomBlurBit | kGlassChromaticRimBit |
                        kGlassFlutedBit | kGlassThermalBit;
                    const bool ext_interior = prof == static_cast<uint32_t>(GlassProfile::Raindrop) ||
                                              prof == static_cast<uint32_t>(GlassProfile::Frost) ||
                                              (gi.flags & (kExtBgFlags & ~(kGlassPressBloomBit | kGlassCompactBit | kGlassConicSpecularBit | kGlassChromaticRimBit))) != 0u;
                    const bool has_body = glass_surface_mode(gi) != GlassSurfaceMode::Lens && !ext_interior;
                    if (!(prof == static_cast<uint32_t>(GlassProfile::Liquid) && grain == 0u && gi.roughness <= 0.0f && gi.body_inset <= 0.0f && has_body &&
                          (gi.flags & kExtBgFlags) == 0u)) {
                        all_std_large_rim = false;
                    }
                    if (has_body && std::min(gi.w, gi.h) > 16.0f) {
                        d.interior = true;
                    }
                }
                d.pso = all_std_large_rim ? RhiShaderId::GlassBgRim : RhiShaderId::GlassBgSingle;
            }
        } else {
            d.pso = RhiShaderId::GlassFg;
            if (!d.merged && b.offset < scene.glasses.size()) {
                bool all_std_fg = true;
                for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                    const auto& gi = scene.glasses[b.offset + k];
                    uint32_t prof = (gi.flags >> kGlassProfileShift) & kGlassProfileMask;
                    if (!(prof == static_cast<uint32_t>(GlassProfile::Liquid) &&
                          (gi.flags & (kGlassPressBloomBit | kGlassConicSpecularBit)) == 0u)) {
                        all_std_fg = false;
                        break;
                    }
                }
                if (all_std_fg) {
                    d.pso = RhiShaderId::GlassFgSingle;
                }
            }
        }
        return d;
    }

    // JFA glass `inst_index`, shaped by the distance field in `field`, into the open pass.
    void draw_jfa_glass(IRhiCommandEncoder& enc,
                        const GlassScene& scene,
                        const FrameBuffers& bufs,
                        uint32_t inst_index,
                        RhiTextureHandle field,
                        RhiTextureHandle backdrop) {
        ++work_.batch_draws;
        float jw = static_cast<float>(rt_jfa_a_.width);
        float jh = static_cast<float>(rt_jfa_a_.height);
        RhiJfaUniforms ju{
            jw, jh, 1.0f / std::max(jw, 1.0f), 1.0f / std::max(jh, 1.0f),
            scene.viewport_w, scene.viewport_h,
            1.0f / std::max(scene.viewport_w, 1.0f), 1.0f / std::max(scene.viewport_h, 1.0f),
            scene.pointer_x, scene.pointer_y, 0.0f, inst_index,
            1.0f / std::max(scene.scale_factor, 1.0f), scene.color_model
        };
        enc.set_pipeline(dev_->get_pipeline(RhiShaderId::JfaComp));
        enc.set_vertex_bytes(0, &ju, sizeof(ju));
        enc.set_vertex_buffer(1, bufs.jfas, 0);
        enc.set_fragment_bytes(0, &ju, sizeof(ju));
        enc.set_fragment_buffer(1, bufs.jfas, 0);
        enc.set_fragment_buffer(2, bufs.clips, 0);
        enc.set_fragment_texture(0, field);
        enc.set_fragment_texture(1, backdrop);
        enc.draw(6);
    }

    // One batch into the open pass, reading `backdrop` where its kind reads one. A glass batch
    // is drawn as `glass` says, or by choose_glass_draw when it is null; a quad batch by the
    // pipeline `quad_simple` says, or by the planner's rule when it is null. A JFA batch is
    // drawn as its first glass, with `jfa_field`.
    void draw_batch(IRhiCommandEncoder& enc,
                    const DrawBatch& b,
                    const GlassScene& scene,
                    const TextAtlas& atlas,
                    const RhiFrameUniforms& fu,
                    const FrameBuffers& bufs,
                    float inv_scale,
                    RhiTextureHandle backdrop,
                    RhiTextureHandle jfa_field,
                    const GlassBatchDraw* glass = nullptr,
                    const bool* quad_simple = nullptr) {
        if (b.kind != BatchKind::JfaGlass) ++work_.batch_draws; // draw_jfa_glass counts its own.
        if (b.kind == BatchKind::GlassBg || b.kind == BatchKind::GlassFg) {
            const GlassBatchDraw gd = glass ? *glass : choose_glass_draw(b, scene);
            RhiGlassBatchUniforms gbu{
                scene.viewport_w, scene.viewport_h,
                1.0f / std::max(scene.viewport_w, 1.0f), 1.0f / std::max(scene.viewport_h, 1.0f),
                b.offset, gd.merged ? b.count : 1u,
                scene.pointer_x, scene.pointer_y, inv_scale, scene.color_model
            };
            enc.set_vertex_bytes(0, &gbu, sizeof(gbu));
            enc.set_vertex_buffer(1, bufs.glasses, 0);
            enc.set_fragment_bytes(0, &gbu, sizeof(gbu));
            enc.set_fragment_buffer(1, bufs.glasses, 0);
            enc.set_fragment_texture(0, backdrop);
            enc.set_pipeline(dev_->get_pipeline(gd.pso));
            enc.draw(24, gd.merged ? 1u : b.count, 0);
            if (b.kind == BatchKind::GlassBg && !gd.merged && gd.interior) {
                enc.set_pipeline(dev_->get_pipeline(RhiShaderId::GlassInterior));
                enc.draw(6, b.count, 0);
            }
            bind_frame_state(enc, fu, bufs);
        } else if (b.kind == BatchKind::JfaGlass) {
            draw_jfa_glass(enc, scene, bufs, b.offset, jfa_field, backdrop);
            bind_frame_state(enc, fu, bufs);
        } else if (b.kind == BatchKind::VariableBlur) {
            enc.set_pipeline(dev_->get_pipeline(RhiShaderId::VarBlur));
            enc.set_vertex_bytes(0, &fu, sizeof(fu));
            enc.set_vertex_buffer(1, bufs.var_blurs, 0);
            enc.set_fragment_buffer(2, bufs.clips, 0);
            enc.set_fragment_texture(0, backdrop);
            enc.draw(6, b.count, b.offset);
        } else if (b.kind == BatchKind::Shadow) {
            enc.set_pipeline(dev_->get_pipeline(RhiShaderId::Shadow));
            enc.set_vertex_buffer(1, bufs.shadows, 0);
            enc.draw(6, b.count, b.offset);
        } else if (b.kind == BatchKind::Quad) {
            const bool simple = quad_simple ? *quad_simple : FramePlanner::quad_batch_is_simple(scene, b);
            enc.set_pipeline(dev_->get_pipeline(simple ? RhiShaderId::QuadSimple : RhiShaderId::Quad));
            enc.set_vertex_buffer(1, bufs.quads, 0);
            enc.draw(6, b.count, b.offset);
        } else if (b.kind == BatchKind::MonoSprite) {
            enc.set_pipeline(dev_->get_pipeline(RhiShaderId::MonoSprite));
            enc.set_vertex_buffer(1, bufs.sprites, 0);
            enc.set_fragment_texture(0, atlas_tex_);
            enc.set_fragment_texture(1, backdrop ? backdrop : atlas_tex_);
            enc.draw(6, b.count, b.offset);
        } else if (b.kind == BatchKind::PolySprite) {
            // The colour atlas, unless the batch names a texture. A picture that is not there is not drawn.
            RhiTextureHandle tex = color_atlas_tex_;
            if (b.texture_id != 0) {
                auto eit = ext_textures_.find(b.texture_id);
                if (eit == ext_textures_.end()) return;
                tex = eit->second;
            } else if (b.image_texture != 0) {
                // A scene is drawn with the atlas it was built with, which lists every texture the
                // scene names.
                auto iit = image_textures_.find(b.image_texture);
                if (iit == image_textures_.end()) return;
                tex = iit->second;
            }
            if (!tex) return;
            enc.set_pipeline(dev_->get_pipeline(RhiShaderId::PolySprite));
            enc.set_vertex_buffer(1, bufs.polys, 0);
            enc.set_fragment_texture(0, tex);
            enc.draw(6, b.count, b.offset);
        } else if (b.kind == BatchKind::MeshGradient) {
            enc.set_pipeline(dev_->get_pipeline(RhiShaderId::MeshGradient));
            enc.set_vertex_buffer(1, bufs.meshes, 0);
            enc.set_fragment_buffer(1, bufs.meshes, 0);
            enc.draw(6, b.count, b.offset);
        } else if (b.kind == BatchKind::Gradient) {
            enc.set_pipeline(dev_->get_pipeline(RhiShaderId::Gradient));
            enc.set_vertex_buffer(1, bufs.gradients, 0);
            enc.set_fragment_buffer(1, bufs.gradients, 0);
            enc.set_fragment_texture(0, atlas_tex_);
            enc.draw(6, b.count, b.offset);
        } else if (b.kind == BatchKind::Effect) {
            if (b.offset >= scene.effects.size()) return;
            const uint32_t effect = scene.effects[b.offset].effect;
            const RhiPipelineHandle pipeline = dev_->get_effect_pipeline(effect);
            if (!pipeline) {
                if (unknown_effects_.insert(effect).second) {
                    std::fprintf(stderr, "[valdi_glass] the scene has effect %08x, which is not in this build\n", effect);
                }
                return;
            }
            enc.set_pipeline(pipeline);
            enc.set_vertex_buffer(1, bufs.effects, 0);
            enc.set_fragment_buffer(1, bufs.effects, 0);
            // An image that has no texture has a place of no size, which the shader reads as clear.
            enc.set_fragment_texture(0, effect_image(b.image_texture));
            enc.set_fragment_texture(1, effect_image(b.image2_texture));
            enc.draw(6, b.count, b.offset);
        }
    }

    // What an image of an effect is drawn from: its own texture, or the colour atlas.
    RhiTextureHandle effect_image(uint32_t image_texture) const {
        const auto found = image_textures_.find(image_texture);
        return found == image_textures_.end() ? color_atlas_tex_ : found->second;
    }

    // The scene's instance arrays as GPU buffers for one frame. `owned` receives the handles to
    // destroy once the frame is recorded.
    FrameBuffers upload_frame_buffers(const GlassScene& scene, std::vector<RhiBufferHandle>& owned) {
        owned.reserve(11);
        auto make_buf = [&](const void* data, size_t bytes) -> RhiBufferHandle {
            RhiBufferHandle h = dev_->create_buffer(data, bytes);
            owned.push_back(h);
            return h;
        };
        return FrameBuffers{
            make_buf(scene.clips.data(),        scene.clips.size() * sizeof(ClipRect)),
            make_buf(scene.shadows.data(),      scene.shadows.size() * sizeof(ShadowInstance)),
            make_buf(scene.quads.data(),        scene.quads.size() * sizeof(QuadInstance)),
            make_buf(scene.mono_sprites.data(), scene.mono_sprites.size() * sizeof(MonoSpriteInstance)),
            make_buf(scene.poly_sprites.data(), scene.poly_sprites.size() * sizeof(PolySpriteInstance)),
            make_buf(scene.glasses.data(),      scene.glasses.size() * sizeof(GlassInstance)),
            make_buf(scene.jfa_glasses.data(),  scene.jfa_glasses.size() * sizeof(JfaGlassInstance)),
            make_buf(scene.var_blurs.data(),    scene.var_blurs.size() * sizeof(VariableBlurInstance)),
            make_buf(scene.mesh_grads.data(),   scene.mesh_grads.size() * sizeof(MeshGradientInstance)),
            make_buf(scene.gradients.data(),    scene.gradients.size() * sizeof(GradientInstance)),
            make_buf(scene.effects.data(),      scene.effects.size() * sizeof(EffectInstance)),
        };
    }

    // The wallpaper fast path: a single mesh gradient over the whole screen is low-frequency,
    // so it is drawn at a quarter of the resolution and scaled up into `target`, which must
    // hold nothing yet (16 times fewer fragments). Returns false, having drawn nothing, when
    // `b` is not such a batch. This is encode_scene's own decision, for the first batch of a
    // frame whose background is drawn; the plan makes the same one
    // (FrameStepKind::DrawBatchQuarterRes) and execute_plan calls draw_quarter_res.
    bool draw_quarter_res_wallpaper(IRhiCommandEncoder& enc,
                                    RhiTextureHandle target,
                                    const DrawBatch& b,
                                    const GlassScene& scene,
                                    const RhiFrameUniforms& fu,
                                    const FrameBuffers& bufs) {
        if (b.kind != BatchKind::MeshGradient || b.count != 1 || b.offset >= scene.mesh_grads.size() || !rt_qtr_) return false;
        const auto& mg = scene.mesh_grads[b.offset];
        if (!(mg.x <= 0.5f && mg.y <= 0.5f &&
              mg.w >= scene.viewport_w - 0.5f && mg.h >= scene.viewport_h - 0.5f &&
              mg.radius <= 0.5f)) {
            return false;
        }
        draw_quarter_res(enc, rt_qtr_, target, b, scene, fu, bufs);
        return true;
    }

    // Mesh gradient batch `b` drawn into `small`, cleared first, as into the whole viewport,
    // and `small` scaled up over the whole of `target`.
    void draw_quarter_res(IRhiCommandEncoder& enc,
                          RhiTextureHandle small,
                          RhiTextureHandle target,
                          const DrawBatch& b,
                          const GlassScene& scene,
                          const RhiFrameUniforms& fu,
                          const FrameBuffers& bufs) {
        enc.begin_render_pass(small, RhiLoadAction::Clear, scene.clear_layer_color());
        enc.set_vertex_bytes(0, &fu, sizeof(fu));
        enc.set_fragment_buffer(2, bufs.clips, 0);
        enc.set_pipeline(dev_->get_pipeline(RhiShaderId::MeshGradient));
        enc.set_vertex_buffer(1, bufs.meshes, 0);
        enc.set_fragment_buffer(1, bufs.meshes, 0);
        enc.draw(6, 1, b.offset);
        enc.end_render_pass();
        enc.blit_texture_linear(small, target);
        ++work_.batch_draws;
    }

    // Builds the distance field of JFA glass `jidx`: the seed pass and seven jump passes
    // between the two scratch targets. The last pass lands in `last_dst` when that is given.
    // Returns the texture that holds the field. Must be called outside a render pass.
    RhiTextureHandle build_jfa_field(IRhiCommandEncoder& enc,
                                     uint32_t jidx,
                                     const GlassScene& scene,
                                     RhiBufferHandle buf_jfas,
                                     RhiTextureHandle last_dst) {
        float jw = static_cast<float>(rt_jfa_a_.width);
        float jh = static_cast<float>(rt_jfa_a_.height);
        RhiJfaUniforms ju{
            jw, jh, 1.0f / std::max(jw, 1.0f), 1.0f / std::max(jh, 1.0f),
            scene.viewport_w, scene.viewport_h,
            1.0f / std::max(scene.viewport_w, 1.0f), 1.0f / std::max(scene.viewport_h, 1.0f),
            scene.pointer_x, scene.pointer_y, 0.0f, jidx,
            1.0f / std::max(scene.scale_factor, 1.0f), scene.color_model
        };
        enc.begin_render_pass(rt_jfa_a_, RhiLoadAction::DontCare);
        enc.set_pipeline(dev_->get_pipeline(RhiShaderId::JfaInit));
        enc.set_fragment_bytes(0, &ju, sizeof(ju));
        enc.set_fragment_buffer(1, buf_jfas, 0);
        enc.set_fragment_texture(0, atlas_tex_);
        enc.draw(6);
        enc.end_render_pass();

        RhiTextureHandle src_t = rt_jfa_a_;
        RhiTextureHandle dst_t = rt_jfa_b_;
        const float steps[7] = {64.0f, 32.0f, 16.0f, 8.0f, 4.0f, 2.0f, 1.0f};
        for (size_t i = 0; i < 7; ++i) {
            ju.jump_step = steps[i];
            const RhiTextureHandle pass_dst = (i == 6 && last_dst) ? last_dst : dst_t;
            enc.begin_render_pass(pass_dst, RhiLoadAction::DontCare);
            enc.set_pipeline(dev_->get_pipeline(RhiShaderId::JfaJump));
            enc.set_fragment_bytes(0, &ju, sizeof(ju));
            enc.set_fragment_texture(0, src_t);
            enc.draw(6);
            enc.end_render_pass();
            dst_t = src_t;
            src_t = pass_dst;
        }
        return src_t;
    }

    void ensure_jfa_sdf(IRhiCommandEncoder& enc,
                        const JfaGlassInstance& jg,
                        uint32_t jidx,
                        const GlassScene& scene,
                        RhiBufferHandle buf_jfas) {
        if (jfa_cache_valid_ && jfa_cached_w_ == jg.w && jfa_cached_h_ == jg.h && jfa_cached_kind_ == jg.shape_kind) {
            return;
        }
        const RhiTextureHandle field = build_jfa_field(enc, jidx, scene, buf_jfas, {});
        jfa_cache_valid_ = true;
        jfa_cached_w_ = jg.w;
        jfa_cached_h_ = jg.h;
        jfa_cached_kind_ = jg.shape_kind;
        jfa_cached_tex_ = field;
    }

    // Executes a single Compositor Layer's batch list into `target_rt` using optional TBDR `scoped_areas`.
    // When `scoped_areas` is non-empty, only tiles inside those 16px-aligned areas are loaded & stored in GMEM!
    void execute_layer_batches(IRhiCommandEncoder& enc,
                               RhiTextureHandle target_rt,
                               bool target_already_initialized,
                               RhiTextureHandle base_backdrop_mip,
                               const std::vector<DrawBatch>& batches,
                               const GlassScene& scene,
                               const TextAtlas& atlas,
                               const RhiFrameUniforms& fu,
                               const FrameBuffers& bufs,
                               uint32_t px_w,
                               uint32_t px_h,
                               float inv_scale,
                               const std::vector<ScopedArea>* scoped_areas = nullptr) {
        bool cleared = target_already_initialized;
        std::vector<Footprint> all_drawn_glass_in_layer;
        size_t bi = 0;
        const bool use_scoped = (scoped_areas != nullptr && !scoped_areas->empty());

        // Layer 0 Fast-Path: 1/4-Resolution Low-Frequency MeshGradient + Hardware Linear Upscale (16x fewer pixels!)
        if (!use_scoped && !cleared && bi < batches.size() &&
            draw_quarter_res_wallpaper(enc, target_rt, batches[0], scene, fu, bufs)) {
            cleared = true;
            bi = 1;
        }

        if (bi >= batches.size()) {
            if (!cleared && !use_scoped) {
                enc.begin_render_pass(target_rt, RhiLoadAction::Clear, scene.clear_layer_color());
                enc.end_render_pass();
            }
            return;
        }

        while (bi < batches.size()) {
            if (batches[bi].kind == BatchKind::JfaGlass) {
                const auto& jb = batches[bi];
                if (jb.count == 1 && jb.offset < scene.jfa_glasses.size()) {
                    ensure_jfa_sdf(enc, scene.jfa_glasses[jb.offset], jb.offset, scene, bufs.jfas);
                } else {
                    for (uint32_t ji = 0; ji < jb.count && (jb.offset + ji) < scene.jfa_glasses.size(); ++ji) {
                        jfa_cache_valid_ = false;
                        ensure_jfa_sdf(enc, scene.jfa_glasses[jb.offset + ji], jb.offset + ji, scene, bufs.jfas);
                        enc.begin_render_pass(target_rt, cleared ? RhiLoadAction::Load : RhiLoadAction::Clear, scene.clear_layer_color());
                        cleared = true;
                        draw_jfa_glass(enc, scene, bufs, jb.offset + ji, jfa_cached_tex_, base_backdrop_mip);
                        enc.end_render_pass();
                        const auto& jg = scene.jfa_glasses[jb.offset + ji];
                        all_drawn_glass_in_layer.push_back(Footprint::upright({jg.x, jg.y, jg.w, jg.h}));
                    }
                    bi++;
                    continue;
                }
            }

            // Per-pass backdrop selection: defaults to `base_backdrop_mip` (`rt_bg_mip_` for Layer 1).
            // ONLY switches to `rt_overlay_mip_` for the exact overlapping GlassBg..GlassFg span,
            // then automatically resets to `base_backdrop_mip` for all non-overlapping sibling cards below!
            RhiTextureHandle pass_backdrop = base_backdrop_mip;
            bool isolated_overlap_span = false;
            uint32_t isolated_fg_end_offset = 0;

            if (!use_scoped && batches[bi].kind == BatchKind::GlassBg && batches[bi].offset < scene.glasses.size()) {
                const auto& gb = batches[bi];
                if ((scene.glasses[gb.offset].flags & kGlassNestedBit) == 0u) {
                    bool overlaps_earlier = false;
                    for (uint32_t k = 0; k < gb.count && (gb.offset + k) < scene.glasses.size(); ++k) {
                        const auto& gi = scene.glasses[gb.offset + k];
                        const Footprint r = Footprint::of(scene.clips, gi);
                        for (const auto& prev : all_drawn_glass_in_layer) {
                            if (meet(r, prev)) { overlaps_earlier = true; break; }
                        }
                        if (overlaps_earlier) break;
                    }
                    // So must a glass of the background itself, which has no captured background to read yet.
                    if ((overlaps_earlier || gb.layer == CompositorLayer::Background) && cleared) {
                        RhiRect local_roi = compute_glass_roi_px(batches, bi, bi + 1, scene, px_w, px_h);
                        capture_and_blur_into(enc, target_rt, rt_overlay_mip_, px_w, px_h, local_roi, /*full_mip0=*/false);
                        overlay_mip_valid_ = false;
                        pass_backdrop = rt_overlay_mip_;
                        isolated_overlap_span = true;
                        isolated_fg_end_offset = gb.offset + gb.count;
                    }
                }
            }

            size_t run_start = bi;
            size_t run_end = bi;
            std::vector<Footprint> lookahead_bounds = all_drawn_glass_in_layer;
            while (run_end < batches.size()) {
                const DrawBatch& b = batches[run_end];
                if (b.kind == BatchKind::GlassBg && b.offset < scene.glasses.size()) {
                    if ((scene.glasses[b.offset].flags & kGlassNestedBit) == 0u) {
                        if (isolated_overlap_span && run_end > run_start) {
                            // End isolated overlap run before any subsequent sibling GlassBg so siblings use `base_backdrop_mip`!
                            break;
                        }
                        bool ov = false;
                        for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                            const auto& gi = scene.glasses[b.offset + k];
                            const Footprint r = Footprint::of(scene.clips, gi);
                            for (const auto& prev : lookahead_bounds) {
                                if (meet(r, prev)) { ov = true; break; }
                            }
                            if (ov) break;
                        }
                        if (!use_scoped && ov && run_end > run_start) break;
                        for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                            const auto& gi = scene.glasses[b.offset + k];
                            lookahead_bounds.push_back(Footprint::of(scene.clips, gi));
                        }
                    }
                } else if (b.kind == BatchKind::JfaGlass) {
                    if (isolated_overlap_span && run_end > run_start) break;
                    if (b.count != 1 || b.offset >= scene.jfa_glasses.size()) {
                        if (run_end > run_start) break;
                    }
                    const auto& jg = scene.jfa_glasses[b.offset];
                    bool sdf_ready = (jfa_cache_valid_ && jfa_cached_w_ == jg.w &&
                                      jfa_cached_h_ == jg.h && jfa_cached_kind_ == jg.shape_kind);
                    if (!sdf_ready && run_end > run_start) break;
                    lookahead_bounds.push_back(Footprint::upright({jg.x, jg.y, jg.w, jg.h}));
                }
                run_end++;
                if (isolated_overlap_span && b.kind == BatchKind::GlassFg &&
                    (b.offset + b.count) == isolated_fg_end_offset) {
                    // Finished drawing the overlapping GlassBg..GlassFg sandwich -> return to `base_backdrop_mip` next!
                    break;
                }
            }

            for (size_t kbi = run_start; kbi < run_end; ++kbi) {
                const DrawBatch& b = batches[kbi];
                if (b.kind == BatchKind::GlassBg) {
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.glasses.size(); ++k) {
                        const auto& gi = scene.glasses[b.offset + k];
                        if ((gi.flags & kGlassNestedBit) == 0u) all_drawn_glass_in_layer.push_back(Footprint::of(scene.clips, gi));
                    }
                } else if (b.kind == BatchKind::JfaGlass) {
                    for (uint32_t k = 0; k < b.count && (b.offset + k) < scene.jfa_glasses.size(); ++k) {
                        const auto& jg = scene.jfa_glasses[b.offset + k];
                        all_drawn_glass_in_layer.push_back(Footprint::upright({jg.x, jg.y, jg.w, jg.h}));
                    }
                }
            }

            const size_t area_count = use_scoped ? scoped_areas->size() : 1;
            for (size_t ai = 0; ai < area_count; ++ai) {
                const RhiRect rp_px = use_scoped ? (*scoped_areas)[ai].px : RhiRect{};
                const Rect rp_pt    = use_scoped ? (*scoped_areas)[ai].pt : Rect{0.0f, 0.0f, scene.viewport_w, scene.viewport_h};

                bool any_in_area = !use_scoped;
                if (use_scoped) {
                    for (size_t kbi = run_start; kbi < run_end; ++kbi) {
                        if (batch_overlaps_pt(batches[kbi], scene, rp_pt)) { any_in_area = true; break; }
                    }
                }
                if (!any_in_area) continue;

                enc.begin_render_pass(target_rt, cleared ? RhiLoadAction::Load : RhiLoadAction::Clear, scene.clear_layer_color(), rp_px);
                cleared = true;
                bind_frame_state(enc, fu, bufs);

                for (size_t kbi = run_start; kbi < run_end; ++kbi) {
                    const DrawBatch& b = batches[kbi];
                    if (use_scoped && !batch_overlaps_pt(b, scene, rp_pt)) continue;
                    draw_batch(enc, b, scene, atlas, fu, bufs, inv_scale, pass_backdrop, jfa_cached_tex_);
                }
                enc.end_render_pass();
            }
            bi = run_end;
        }
    }

    // Incremental Swapchain Present: eliminates 8.8MB full-screen present blit & SurfaceFlinger stall on TBDR GPUs!
    void present_final_texture(IRhiCommandEncoder& enc,
                               RhiTextureHandle final_rt,
                               RhiTextureHandle present_tex,
                               uint32_t px_w,
                               uint32_t px_h,
                               bool edr_passthrough,
                               ColorModel color_model,
                               bool use_incremental,
                               const std::vector<RhiRect>& frame_damage_px) {
        if (dev_->caps().direct_srgb_present && !edr_passthrough && color_model == ColorModel::Light &&
            present_tex.width == px_w && present_tex.height == px_h) {
            if (!use_incremental || final_rt.id != last_presented_rt_id_) {
                last_presented_rt_id_ = final_rt.id;
                swap_initialized_.clear();
                swap_damage_.clear();
                enc.blit_texture(final_rt, 0, present_tex, 0, px_w, px_h);
                swap_initialized_.insert(present_tex.id);
                dev_->set_present_damage(nullptr, 0);
            } else {
                for (uint32_t sid : swap_initialized_) {
                    auto& dmg = swap_damage_[sid];
                    dmg.insert(dmg.end(), frame_damage_px.begin(), frame_damage_px.end());
                }
                if (swap_initialized_.find(present_tex.id) == swap_initialized_.end()) {
                    enc.blit_texture(final_rt, 0, present_tex, 0, px_w, px_h);
                    swap_initialized_.insert(present_tex.id);
                    swap_damage_.erase(present_tex.id);
                    dev_->set_present_damage(nullptr, 0);
                } else {
                    auto& dmg = swap_damage_[present_tex.id];
                    bool merged_dmg = true;
                    while (merged_dmg) {
                        merged_dmg = false;
                        for (size_t i = 0; i < dmg.size() && !merged_dmg; ++i) {
                            uint32_t ax0 = dmg[i].x, ay0 = dmg[i].y;
                            uint32_t ax1 = ax0 + dmg[i].width, ay1 = ay0 + dmg[i].height;
                            for (size_t j = i + 1; j < dmg.size(); ++j) {
                                uint32_t bx0 = dmg[j].x, by0 = dmg[j].y;
                                uint32_t bx1 = bx0 + dmg[j].width, by1 = by0 + dmg[j].height;
                                if (ax0 <= bx1 + 16u && ax1 + 16u >= bx0 &&
                                    ay0 <= by1 + 16u && ay1 + 16u >= by0) {
                                    uint32_t ux0 = std::min(ax0, bx0), uy0 = std::min(ay0, by0);
                                    uint32_t ux1 = std::max(ax1, bx1), uy1 = std::max(ay1, by1);
                                    dmg[i] = {ux0, uy0, ux1 - ux0, uy1 - uy0};
                                    dmg.erase(dmg.begin() + static_cast<ptrdiff_t>(j));
                                    merged_dmg = true;
                                    break;
                                }
                            }
                        }
                    }
                    for (const auto& dr : dmg) {
                        if (dr.valid()) {
                            enc.blit_texture_region(final_rt, 0, present_tex, 0, dr.x, dr.y, dr.width, dr.height);
                        }
                    }
                    dmg.clear();
                    if (!frame_damage_px.empty()) {
                        dev_->set_present_damage(frame_damage_px.data(), static_cast<uint32_t>(frame_damage_px.size()));
                    } else {
                        dev_->set_present_damage(nullptr, 0);
                    }
                }
            }
        } else {
            dev_->set_present_damage(nullptr, 0);
            enc.begin_render_pass(present_tex, RhiLoadAction::DontCare);
            const bool display = color_model == ColorModel::Display;
            enc.set_pipeline(dev_->get_pipeline(edr_passthrough ? (display ? RhiShaderId::PresentDisplayEdr : RhiShaderId::PresentEdr)
                                                                : (display ? RhiShaderId::PresentDisplaySrgb : RhiShaderId::PresentSdr)));
            enc.set_fragment_texture(0, final_rt);
            enc.draw(6);
            enc.end_render_pass();
        }
    }

    // THE DEFAULT PATH, NOT ON THE FRAME PLAN. How a scene becomes a frame is decided once, in
    // FramePlanner (frame_plan.hpp); the Web compositor executes its steps, and so does
    // execute_plan below when a host turns it on. This function and execute_layer_batches
    // still make the same decisions by their own rules, which differ from the planner's in
    // places (the planner's are the ones that ship on the Web):
    //   - order: batches are split by layer and drawn layer by layer; the plan keeps scene order;
    //   - the region a capture covers (compute_glass_roi_px: 36 pt, glass bodies and blurs only,
    //     16 px grid; the plan: 40 pt, also glass foregrounds and vibrant text, no grid);
    //   - how far each blur pass reaches beyond it (scale_blur_roi callers: 16/16/12/8 texels;
    //     the plan: 16/50/23/9/6/2);
    //   - the capture for a glass over an earlier one (here in every layer, over that glass
    //     alone, and JFA glasses count as earlier ones; the plan: Content layer only, over every
    //     backdrop reader up to the glass's foreground);
    //   - the glass variant of a batch (same rules, compared in float here, in double there);
    //   - whether the background is drawn again (hash_layer_batches here, GlassScene::background_hash there);
    //   - which JFA fields are kept (one, keyed by size and kind; the plan: kJfaFieldSlots, keyed
    //     by glyph and atlas packing).
    // What this path adds on top by its own rules: its own off-screen culling (batch_is_visible;
    // the plan culls by what each vertex stage draws), and its own retained content and overlay
    // targets, layer hashes, damage areas and incremental present. The
    // plan has the last four as the planner's decisions (FramePlanInputs::retained_layers);
    // the ones below are what stage 5 of PLAN.md A4 deletes.
    void encode_scene(IRhiCommandEncoder& enc,
                      const GlassScene& scene,
                      TextAtlas& atlas,
                      uint32_t px_w,
                      uint32_t px_h,
                      RhiTextureHandle present_tex,
                      bool edr_passthrough) {
        ensure_targets(px_w, px_h);
        ensure_atlas(enc, atlas);

        // Stage 1: Off-screen culling & explicit 3-layer partitioning.
        std::vector<DrawBatch> bg_batches;
        std::vector<DrawBatch> content_batches;
        std::vector<DrawBatch> overlay_batches;
        bg_batches.reserve(4);
        content_batches.reserve(scene.batches.size());
        overlay_batches.reserve(16);

        for (const auto& b : scene.batches) {
            if (!batch_is_visible(b, scene)) continue;
            if (b.layer == CompositorLayer::Background) {
                bg_batches.push_back(b);
            } else if (b.layer == CompositorLayer::Overlay) {
                overlay_batches.push_back(b);
            } else {
                content_batches.push_back(b);
            }
        }

        // Stage 2: Exact per-layer cache hashes & per-layer TBDR damage boxes.
        uint64_t seed = 14695981039346656037ull;
        hash_bytes(seed, &scene.clear_color, sizeof(scene.clear_color));
        hash_bytes(seed, &scene.color_model, sizeof(scene.color_model));
        hash_bytes(seed, &px_w, sizeof(px_w));
        hash_bytes(seed, &px_h, sizeof(px_h));

        const uint64_t bg_hash        = hash_layer_batches(seed, bg_batches, scene, false, true);
        const uint64_t content_geom_h = hash_layer_batches(bg_hash, content_batches, scene, true, false);
        const uint64_t content_hash   = hash_layer_batches(bg_hash, content_batches, scene, true, true);
        const uint64_t overlay_only_hash = hash_layer_batches(seed, overlay_batches, scene, true, true);

        const bool bg_hit            = bg_cache_valid_ && (bg_hash == cached_bg_hash_);
        const bool content_geom_same = bg_hit && content_cache_valid_ && (content_geom_h == cached_content_geom_hash_);
        const bool content_hit       = bg_hit && content_cache_valid_ && (content_hash == cached_content_hash_);
        const bool overlay_same      = (overlay_only_hash == cached_overlay_only_hash_);

        fill_layer_snapshot(cur_content_snap_, content_batches, scene);
        fill_layer_snapshot(cur_overlay_snap_, overlay_batches, scene);

        if (content_hit && overlay_same && (!overlay_batches.empty() == rt_scene_has_overlay_)) {
            // Zero-change frame across all 3 layers: 0 draw calls, 0 blits to cached swapchain images!
            RhiTextureHandle final_rt = overlay_batches.empty() ? rt_content_ : rt_scene_;
            std::vector<RhiRect> empty_dmg;
            present_final_texture(enc, final_rt, present_tex, px_w, px_h, edr_passthrough, scene.color_model, /*use_incremental=*/true, empty_dmg);
            return;
        }

        // Compute per-layer point-space damage boxes before recording any GPU commands!
        std::vector<RawBox> content_boxes;
        bool can_scope_content = bg_hit && content_cache_valid_ &&
                                 layer_supports_scoped_damage(content_batches, scene) &&
                                 diff_layer_boxes(prev_content_snap_, cur_content_snap_, scene.viewport_w, scene.viewport_h, content_boxes);
        std::vector<ScopedArea> content_areas;
        if (can_scope_content && !content_hit) {
            can_scope_content = cluster_boxes_to_areas(content_boxes, scene.scale_factor, px_w, px_h, content_areas);
        }

        std::vector<RawBox> overlay_boxes;
        bool can_diff_overlay = rt_scene_has_overlay_ && !overlay_batches.empty() &&
                                diff_layer_boxes(prev_overlay_snap_, cur_overlay_snap_, scene.viewport_w, scene.viewport_h, overlay_boxes);

        // Upload frame GPU buffers.
        RhiFrameUniforms fu{
            scene.viewport_w, scene.viewport_h,
            1.0f / std::max(scene.viewport_w, 1.0f), 1.0f / std::max(scene.viewport_h, 1.0f),
            scene.scale_factor, scene.color_model, scene.pointer_x, scene.pointer_y
        };
        std::vector<RhiBufferHandle> frame_bufs;
        FrameBuffers bufs = upload_frame_buffers(scene, frame_bufs);

        const float inv_scale = 1.0f / std::max(scene.scale_factor, 1.0f);

        // Stage 3: Layer 0 (Background) -> builds immutable 4-Mip `rt_bg_mip_` ONLY on theme change!
        if (!bg_hit) {
            execute_layer_batches(enc, rt_scene_, false, rt_bg_mip_,
                                  bg_batches, scene, atlas, fu, bufs, px_w, px_h, inv_scale);
            capture_and_blur_into(enc, rt_scene_, rt_bg_mip_, px_w, px_h, RhiRect{}, /*full_mip0=*/true);
            cached_bg_hash_ = bg_hash;
            bg_cache_valid_ = true;
            content_cache_valid_ = false;
            overlay_mip_valid_ = false;
            rt_scene_has_overlay_ = false;
            can_scope_content = false;
            can_diff_overlay = false;
        }

        // Stage 4: Layer 1 (Content) -> updates `rt_content_` either inside tight `content_areas` or full-layer.
        if (!content_hit) {
            if (can_scope_content && !content_areas.empty()) {
                for (const auto& ca : content_areas) {
                    enc.blit_texture_region(rt_bg_mip_, 0, rt_content_, 0, ca.px.x, ca.px.y, ca.px.width, ca.px.height);
                }
                execute_layer_batches(enc, rt_content_, true, rt_bg_mip_,
                                      content_batches, scene, atlas, fu, bufs, px_w, px_h, inv_scale, &content_areas);
            } else {
                can_scope_content = false;
                enc.blit_texture(rt_bg_mip_, 0, rt_content_, 0, px_w, px_h);
                execute_layer_batches(enc, rt_content_, true, rt_bg_mip_,
                                      content_batches, scene, atlas, fu, bufs, px_w, px_h, inv_scale);
            }
            cached_content_hash_ = content_hash;
            cached_content_geom_hash_ = content_geom_h;
            content_cache_valid_ = true;
        }

        // Stage 5: Layer 2 (Overlay) -> Zero-Work skip when Layer 1 damage doesn't touch Overlay,
        // and tight TBDR `renderArea` (never full-screen!) when Overlay itself draws!
        RhiTextureHandle final_rt = rt_content_;
        bool use_incremental_present = false;
        std::vector<RhiRect> frame_damage_px;

        if (overlay_batches.empty()) {
            rt_scene_has_overlay_ = false;
            overlay_mip_valid_ = false;
            if ((content_hit || can_scope_content)) {
                use_incremental_present = true;
                for (const auto& ca : content_areas) frame_damage_px.push_back(ca.px);
            }
        } else {
            const RhiRect overlay_glass_roi = compute_glass_roi_px(overlay_batches, 0, overlay_batches.size(), scene, px_w, px_h);
            const ScopedArea overlay_draw_area = compute_layer_draw_bounds(overlay_batches, scene, px_w, px_h);

            // Check whether `rt_content_` GEOMETRY changed underneath `overlay_glass_roi` or `overlay_draw_area`!
            // Pure pointer specular sweep (`content_geom_same == true`) never needs to re-blur `rt_overlay_mip_`!
            bool content_touched_overlay_blur = !content_geom_same;
            bool content_touched_overlay_draw = !content_hit;
            if (!content_hit && can_scope_content) {
                content_touched_overlay_blur = false;
                content_touched_overlay_draw = false;
                for (const auto& ca : content_areas) {
                    if (!content_geom_same && rhi_rect_overlaps(ca.px, overlay_glass_roi)) content_touched_overlay_blur = true;
                    if (rhi_rect_overlaps(ca.px, overlay_draw_area.px)) content_touched_overlay_draw = true;
                }
            }

            // Refresh `rt_overlay_mip_` ONLY if content behind Overlay changed OR Overlay expanded outside cached blur ROI!
            bool need_overlay_blur = overlay_glass_roi.valid() &&
                                     (!overlay_mip_valid_ || content_touched_overlay_blur ||
                                      !rhi_rect_contains(cached_overlay_blur_roi_, overlay_glass_roi));
            if (need_overlay_blur) {
                capture_and_blur_into(enc, rt_content_, rt_overlay_mip_, px_w, px_h, overlay_glass_roi, /*full_mip0=*/false);
                overlay_mip_valid_ = true;
                cached_overlay_blur_roi_ = overlay_glass_roi;
            }
            RhiTextureHandle overlay_backdrop = overlay_glass_roi.valid() ? rt_overlay_mip_ : rt_bg_mip_;

            // Fast Path A: Incremental update onto existing `rt_scene_`!
            std::vector<RawBox> combined_boxes;
            if (rt_scene_has_overlay_ && (content_hit || can_scope_content) && (overlay_same || can_diff_overlay)) {
                if (!content_hit) combined_boxes.insert(combined_boxes.end(), content_boxes.begin(), content_boxes.end());
                if (!overlay_same) combined_boxes.insert(combined_boxes.end(), overlay_boxes.begin(), overlay_boxes.end());

                std::vector<ScopedArea> scene_areas;
                const bool layer2_can_scope = layer_supports_scoped_damage(overlay_batches, scene);
                if (cluster_boxes_to_areas(combined_boxes, scene.scale_factor, px_w, px_h, scene_areas)) {
                    if (overlay_same && !content_touched_overlay_draw) {
                        // SUPER FAST PATH (95% of UI interactions!):
                        // Layer 1 widget changed far from Floating Dock -> just copy changed Layer 1 tile(s) into `rt_scene_`,
                        // 0.0 ms Overlay blur + 0.0 ms Overlay draw!
                        for (const auto& sa : scene_areas) {
                            enc.blit_texture_region(rt_content_, 0, rt_scene_, 0, sa.px.x, sa.px.y, sa.px.width, sa.px.height);
                            frame_damage_px.push_back(sa.px);
                        }
                        use_incremental_present = true;
                    } else if (layer2_can_scope) {
                        for (const auto& sa : scene_areas) {
                            enc.blit_texture_region(rt_content_, 0, rt_scene_, 0, sa.px.x, sa.px.y, sa.px.width, sa.px.height);
                            frame_damage_px.push_back(sa.px);
                        }
                        execute_layer_batches(enc, rt_scene_, true, overlay_backdrop,
                                              overlay_batches, scene, atlas, fu, bufs, px_w, px_h, inv_scale, &scene_areas);
                        use_incremental_present = true;
                    }
                }
            }

            // Fallback Path B: Full `rt_content_ -> rt_scene_` copy, but STILL restrict Layer 2 RenderPass
            // to `overlay_draw_area` when Layer 2 doesn't overlap within itself (eliminating 90% GMEM tiles!).
            if (!use_incremental_present) {
                enc.blit_texture(rt_content_, 0, rt_scene_, 0, px_w, px_h);
                if (layer_supports_scoped_damage(overlay_batches, scene)) {
                    std::vector<ScopedArea> tight_overlay = {overlay_draw_area};
                    execute_layer_batches(enc, rt_scene_, true, overlay_backdrop,
                                          overlay_batches, scene, atlas, fu, bufs, px_w, px_h, inv_scale, &tight_overlay);
                } else {
                    execute_layer_batches(enc, rt_scene_, true, overlay_backdrop,
                                          overlay_batches, scene, atlas, fu, bufs, px_w, px_h, inv_scale);
                }
            }
            rt_scene_has_overlay_ = true;
            final_rt = rt_scene_;
        }

        cached_overlay_only_hash_ = overlay_only_hash;
        std::swap(prev_content_snap_, cur_content_snap_);
        std::swap(prev_overlay_snap_, cur_overlay_snap_);

        present_final_texture(enc, final_rt, present_tex, px_w, px_h, edr_passthrough, scene.color_model, use_incremental_present, frame_damage_px);

#ifdef __ANDROID__
        {
            static int s_dbg = 0;
            if (++s_dbg <= 12 || (s_dbg % 20 == 0)) {
                __android_log_print(ANDROID_LOG_INFO, "ValdiGlassOfficial",
                                    "Compositor3L: hits(bg=%d content=%d ov_same=%d) inc=%d dmg=%zu",
                                    bg_hit ? 1 : 0, content_hit ? 1 : 0, overlay_same ? 1 : 0,
                                    use_incremental_present ? 1 : 0, frame_damage_px.size());
            }
        }
#endif

        for (RhiBufferHandle bh : frame_bufs) {
            dev_->destroy_buffer(bh);
        }
    }

    // ---------------------------------------------------------------------------------------
    // The frame plan path (PLAN.md A4 stages 1-4). The FramePlanner decides the frame; this
    // executes its steps in order and decides only what a GPU resource is. It is off unless
    // IGlassRenderer::set_use_frame_plan turns it on.
    //
    // What is kept from frame to frame, what is redrawn and what part of the presented picture
    // changed are the plan's too (FramePlanInputs::retained_layers): this renderer says that it
    // has the Content and Composite targets, and does what the steps say with them. Nothing
    // here hashes or compares a scene.
    //
    // Three things are still this renderer's own and not the plan's, each a draw the plan
    // names done more cheaply with the same result (PLAN.md A3): the quarter-resolution
    // wallpaper, the QuadSimple pipeline (by the planner's rule, FramePlanner::
    // quad_batch_is_simple), and on the down-only profile rendering the blur passes straight
    // into the pyramid's levels instead of copying them there. And one that is a matter of
    // resources, not of the frame: which swapchain image is how many frames behind
    // (present_final_texture), given the plan's Damage steps.
    // ---------------------------------------------------------------------------------------

    // Monotonic downsample-only pyramid on all platforms so variableBlur / progressive blur
    // sweeps smoothly from mip 0 (sharp) -> mip 1 (1/2) -> mip 2 (1/4) -> mip 3 (1/8)
    // without upsampled heavy blur polluting mip 1/2.
    static constexpr bool kDownOnlyPyramid = true;
    static constexpr uint32_t kFrameLostAll = kFrameLostPyramids | kFrameLostJfaFields | kFrameLostLayers;

    static RhiRect rect_of_step(const FramePlanStep& st) {
        return {st.x0, st.y0, st.x1 > st.x0 ? st.x1 - st.x0 : 0u, st.y1 > st.y0 ? st.y1 - st.y0 : 0u};
    }

    RhiTextureHandle plan_pyramid(uint32_t pyramid) const {
        return static_cast<FramePyramid>(pyramid) == FramePyramid::Background ? rt_bg_mip_ : rt_overlay_mip_;
    }

    // Whether the blurred levels of the pyramids are render targets: the profile renders into
    // them directly and the backend can alias a level.
    bool pyramid_levels_are_targets() const {
        if (!kDownOnlyPyramid) return false;
        for (int m = 1; m < kPyramidLevels; ++m) {
            if (!rt_bg_mip_views_[m] || !rt_overlay_mip_views_[m]) return false;
        }
        return true;
    }

    // The texture a plan target is. The scene target of a plan without retained layers and the
    // Composite target of one with them are the same texture: the planner keeps nothing across
    // a change from one kind of plan to the other. A pyramid level as a target is a level of
    // `pyramid`, the pyramid the step names; the plan names one only when this renderer said
    // it has them (FramePlanInputs::pyramid_levels_are_targets).
    RhiTextureHandle plan_target(uint32_t target, uint32_t pyramid = 0) const {
        const RhiTextureHandle* levels =
            static_cast<FramePyramid>(pyramid) == FramePyramid::Background ? rt_bg_mip_views_ : rt_overlay_mip_views_;
        switch (static_cast<FrameTarget>(target)) {
            case FrameTarget::Scene: return rt_scene_;
            case FrameTarget::Half: return rt_half_;
            case FrameTarget::Quarter: return rt_qtr_;
            case FrameTarget::Eighth: return rt_eighth_;
            case FrameTarget::Sixteenth: return rt_sixteenth_;
            case FrameTarget::Blur4: return rt_blur4_;
            case FrameTarget::Blur2: return rt_blur2_;
            case FrameTarget::Blur1: return rt_blur1_;
            case FrameTarget::Content: return rt_content_;
            case FrameTarget::Composite: return rt_scene_;
            case FrameTarget::Groups: return rt_groups_[0];
            case FrameTarget::Groups2:
            case FrameTarget::Groups3:
            case FrameTarget::Groups4:
            case FrameTarget::Groups5:
            case FrameTarget::Groups6:
            case FrameTarget::Groups7:
            case FrameTarget::Groups8: return rt_groups_[groups_level(target)];
            case FrameTarget::GroupUnder: return rt_group_under_;
            case FrameTarget::PyramidLevel1: return levels[1];
            case FrameTarget::PyramidLevel2: return levels[2];
            case FrameTarget::PyramidLevel3: return levels[3];
            case FrameTarget::PyramidLevel4: return levels[4];
        }
        return {};
    }

    static uint32_t groups_level(uint32_t target) {
        return static_cast<FrameTarget>(target) == FrameTarget::Groups ? 0u : target - static_cast<uint32_t>(FrameTarget::Groups2) + 1u;
    }

    static RhiShaderId glass_variant_pipeline(uint32_t variant) {
        switch (static_cast<GlassVariant>(variant)) {
            case GlassVariant::Bg: return RhiShaderId::GlassBg;
            case GlassVariant::BgSingle: return RhiShaderId::GlassBgSingle;
            case GlassVariant::BgRim: return RhiShaderId::GlassBgRim;
            case GlassVariant::Fg: return RhiShaderId::GlassFg;
            case GlassVariant::FgSingle: return RhiShaderId::GlassFgSingle;
        }
        return RhiShaderId::GlassBg;
    }

    // The targets that a blur is made in, where captures of the backdrop are made without them.
    void ensure_smaller_target(FrameTarget target, uint32_t w, uint32_t h) {
        const auto ensure = [&](RhiTextureHandle& texture, uint32_t shift) {
            if (!texture) texture = dev_->create_texture(std::max(1u, w >> shift), std::max(1u, h >> shift), scene_fmt_);
        };
        switch (target) {
            case FrameTarget::Half: ensure(rt_half_, 1); break;
            case FrameTarget::Quarter: ensure(rt_qtr_, 2); break;
            case FrameTarget::Eighth: ensure(rt_eighth_, 3); break;
            case FrameTarget::Sixteenth: ensure(rt_sixteenth_, 4); break;
            default: break;
        }
    }

    void execute_plan(IRhiCommandEncoder& enc,
                      const GlassScene& scene,
                      TextAtlas& atlas,
                      uint32_t px_w,
                      uint32_t px_h,
                      RhiTextureHandle present_tex,
                      bool edr_passthrough) {
        ensure_targets(px_w, px_h); // Reports new targets in plan_lost_.
        ensure_atlas(enc, atlas);
        if (kDownOnlyPyramid && !pyramid_levels_are_targets()) {
            // A backend that cannot alias a pyramid level: the plan's targets, and its copies.
            if (!rt_half_) rt_half_ = dev_->create_texture(std::max(1u, px_w / 2), std::max(1u, px_h / 2), scene_fmt_);
            if (!rt_eighth_) rt_eighth_ = dev_->create_texture(std::max(1u, px_w / 8), std::max(1u, px_h / 8), scene_fmt_);
        }

        FramePlanInputs inputs;
        inputs.lost = plan_lost_;
        inputs.down_only_pyramid = kDownOnlyPyramid;
        inputs.retained_layers = plan_retained_;
        // What this renderer can do; whether a frame does it is the plan's decision.
        inputs.simple_quad_pipeline = true;
        inputs.quarter_res_wallpaper = static_cast<bool>(rt_qtr_);
        inputs.pyramid_levels_are_targets = pyramid_levels_are_targets();
        inputs.damage_tile_px = plan_damage_tile_px_;
        const std::vector<FramePlanStep>& steps = planner_.plan(scene, inputs);
        // Until the whole plan has been executed, nothing it promises to leave behind is there.
        plan_lost_ = kFrameLostAll;

        RhiFrameUniforms fu{
            scene.viewport_w, scene.viewport_h,
            1.0f / std::max(scene.viewport_w, 1.0f), 1.0f / std::max(scene.viewport_h, 1.0f),
            scene.scale_factor, scene.color_model, scene.pointer_x, scene.pointer_y
        };
        std::vector<RhiBufferHandle> frame_bufs;
        const FrameBuffers bufs = upload_frame_buffers(scene, frame_bufs);
        const float inv_scale = 1.0f / std::max(scene.scale_factor, 1.0f);

        FramePlanStats stats;
        stats.steps = static_cast<uint32_t>(steps.size());

        // The pass that draws into a target stays open across consecutive draws into the same
        // part of it, and is closed by the steps that read a target or render elsewhere.
        bool pass_open = false;
        uint32_t pass_target = 0;
        RhiRect pass_rect{};
        const auto end_pass = [&]() {
            if (pass_open) {
                enc.end_render_pass();
                pass_open = false;
            }
        };
        const auto begin_pass = [&](RhiTextureHandle target, RhiRect rect, RhiLoadAction load, Vec4 clear) {
            end_pass();
            enc.begin_render_pass(target, load, clear, rect);
            bind_frame_state(enc, fu, bufs);
            pass_open = true;
            pass_target = target.id;
            pass_rect = rect;
            ++stats.scene_passes;
        };
        // The pass a draw step draws in: into its target, inside its rectangle when it has one.
        const auto ensure_pass = [&](const FramePlanStep& st) {
            const RhiTextureHandle target = plan_target(st.dst);
            const RhiRect rect = rect_of_step(st);
            if (pass_open && pass_target == target.id && pass_rect.x == rect.x && pass_rect.y == rect.y &&
                pass_rect.width == rect.width && pass_rect.height == rect.height) {
                return;
            }
            begin_pass(target, rect, RhiLoadAction::Load, scene.clear_layer_color());
        };
        // `rect` of level `src_level` of `src` to the same place in level `dst_level` of `dst`.
        const auto copy_rect = [&](RhiTextureHandle src, uint32_t src_level, RhiTextureHandle dst, uint32_t dst_level, RhiRect rect) {
            if (!rect.valid()) return;
            enc.blit_texture_region(src, src_level, dst, dst_level, rect.x, rect.y, rect.width, rect.height);
        };
        const auto is_whole = [&](RhiRect rect) { return rect.x == 0 && rect.y == 0 && rect.width >= px_w && rect.height >= px_h; };
        // The Damage steps of the plan.
        std::vector<RhiRect> damage;

        for (size_t si = 0; si < steps.size(); ++si) {
            const FramePlanStep& st = steps[si];
            switch (static_cast<FrameStepKind>(st.kind)) {
                case FrameStepKind::ClearScene:
                    begin_pass(plan_target(st.dst), {}, RhiLoadAction::Clear, scene.clear_layer_color());
                    break;
                case FrameStepKind::ClearGroups:
                    end_pass();
                    if (RhiTextureHandle& groups = rt_groups_[groups_level(st.dst)]; !groups) {
                        groups = dev_->create_texture(px_w, px_h, scene_fmt_);
                    }
                    begin_pass(plan_target(st.dst), rect_of_step(st), RhiLoadAction::Clear, {0.0f, 0.0f, 0.0f, 0.0f});
                    break;
                case FrameStepKind::DrawGroup: {
                    ensure_pass(st);
                    const GroupLook look = scene.group_look(st.slot + 1);
                    RhiGroupParams params{look.opacity, st.blur_offset, look.blend, scene.color_model, look.recolors, {}, {}};
                    std::memcpy(params.recolor, look.recolor, sizeof(params.recolor));
                    const bool blends = look.blend != static_cast<uint32_t>(BlendMode::Normal);
                    enc.set_pipeline(dev_->get_pipeline(blends ? RhiShaderId::GroupBlend : RhiShaderId::Group));
                    if (blends) enc.set_fragment_texture(1, rt_group_under_);
                    enc.set_fragment_bytes(0, &params, sizeof(params));
                    enc.set_fragment_texture(0, plan_target(st.src));
                    enc.draw(6);
                    bind_frame_state(enc, fu, bufs);
                    ++stats.draws;
                    break;
                }
                case FrameStepKind::DrawBatchQuarterRes:
                    if (st.batch >= scene.batches.size()) break;
                    end_pass();
                    draw_quarter_res(enc, plan_target(st.src), plan_target(st.dst), scene.batches[st.batch], scene, fu, bufs);
                    ++stats.draws;
                    break;
                case FrameStepKind::RestoreBackground:
                    end_pass();
                    copy_rect(plan_pyramid(st.pyramid), 0, plan_target(st.dst), 0, rect_of_step(st));
                    if (is_whole(rect_of_step(st))) {
                        stats.background_kept = true;
                    } else {
                        ++stats.target_copies;
                    }
                    break;
                case FrameStepKind::DrawBatch: {
                    if (st.batch >= scene.batches.size()) break;
                    const DrawBatch& b = scene.batches[st.batch];
                    GlassBatchDraw glass;
                    glass.pso = glass_variant_pipeline(st.variant);
                    glass.merged = st.merged != 0u;
                    glass.interior = st.interior != 0u;
                    const bool quad_simple = static_cast<QuadVariant>(st.variant) == QuadVariant::Simple;
                    ensure_pass(st);
                    draw_batch(enc, b, scene, atlas, fu, bufs, inv_scale, plan_pyramid(st.pyramid), {}, &glass, &quad_simple);
                    ++stats.draws;
                    break;
                }
                case FrameStepKind::BuildJfaField: {
                    if (st.slot >= kJfaFieldSlots || st.batch >= scene.jfa_glasses.size()) break;
                    end_pass();
                    RhiTextureHandle& field = jfa_fields_[st.slot];
                    if (!field) field = dev_->create_texture(rt_jfa_a_.width, rt_jfa_a_.height, RhiPixelFormat::RGBA32Float);
                    build_jfa_field(enc, st.batch, scene, bufs.jfas, field);
                    ++stats.jfa_fields;
                    break;
                }
                case FrameStepKind::DrawJfaGlass:
                    if (st.slot >= kJfaFieldSlots || st.batch >= scene.jfa_glasses.size()) break;
                    ensure_pass(st);
                    draw_jfa_glass(enc, scene, bufs, st.batch, jfa_fields_[st.slot], plan_pyramid(st.pyramid));
                    bind_frame_state(enc, fu, bufs);
                    ++stats.draws;
                    break;
                case FrameStepKind::CopyToPyramid: {
                    end_pass();
                    if (st.level == 0 && !(si > 0 && goes_on_with_capture(steps[si - 1], st))) {
                        ++stats.captures;
                        ++work_.captures;
                    }
                    copy_rect(plan_target(st.src), 0, plan_pyramid(st.pyramid), st.level, rect_of_step(st));
                    break;
                }
                case FrameStepKind::BlurDown:
                case FrameStepKind::BlurUp: {
                    end_pass();
                    const RhiTextureHandle src = plan_target(st.src, st.pyramid);
                    ensure_smaller_target(static_cast<FrameTarget>(st.dst), px_w, px_h);
                    const RhiTextureHandle dst = plan_target(st.dst, st.pyramid);
                    const size_t first = si;
                    FramePlanStep all = st;
                    while (si + 1 < steps.size() && goes_on_with_pass(st, steps[si + 1])) {
                        const FramePlanStep& part = steps[++si];
                        all.x0 = std::min(all.x0, part.x0);
                        all.y0 = std::min(all.y0, part.y0);
                        all.x1 = std::max(all.x1, part.x1);
                        all.y1 = std::max(all.y1, part.y1);
                    }
                    RhiRect rect = rect_of_step(all);
                    if (!rect.valid()) break;
                    // The whole target is the pass's default area.
                    if (rect.x == 0 && rect.y == 0 && rect.width >= dst.width && rect.height >= dst.height) rect = {};
                    run_blur_pass(enc,
                                  static_cast<FrameStepKind>(st.kind) == FrameStepKind::BlurDown ? RhiShaderId::BlurDown : RhiShaderId::BlurUp,
                                  src, dst, st.blur_offset, rect,
                                  si == first ? std::span<const FramePlanStep>{} : std::span<const FramePlanStep>(&st, si - first + 1));
                    ++stats.blur_passes;
                    break;
                }
                case FrameStepKind::CopyTarget:
                    end_pass();
                    if (static_cast<FrameTarget>(st.dst) == FrameTarget::GroupUnder && !rt_group_under_) {
                        rt_group_under_ = dev_->create_texture(px_w, px_h, scene_fmt_);
                    }
                    copy_rect(plan_target(st.src), 0, plan_target(st.dst), 0, rect_of_step(st));
                    ++stats.target_copies;
                    break;
                case FrameStepKind::Damage: {
                    const RhiRect rect = rect_of_step(st);
                    if (!rect.valid()) break;
                    damage.push_back(rect);
                    ++stats.damage_rects;
                    stats.damage_px += static_cast<uint64_t>(rect.width) * rect.height;
                    break;
                }
                case FrameStepKind::Present: {
                    end_pass();
                    stats.presented = st.src;
                    // The scene target may differ anywhere from what was shown; a kept target
                    // differs inside the plan's Damage steps.
                    bool in_part = static_cast<FrameTarget>(st.src) != FrameTarget::Scene;
                    for (const RhiRect& rect : damage) {
                        if (is_whole(rect)) in_part = false;
                    }
                    if (!in_part) damage.clear();
                    present_final_texture(enc, plan_target(st.src), present_tex, px_w, px_h, edr_passthrough, scene.color_model, in_part, damage);
                    break;
                }
            }
        }
        end_pass();
        plan_stats_ = stats;
        plan_lost_ = 0;

#ifdef __ANDROID__
        {
            static int s_dbg = 0;
            if (++s_dbg <= 12 || (s_dbg % 20 == 0)) {
                __android_log_print(ANDROID_LOG_INFO, "ValdiGlassOfficial",
                                    "FramePlan: steps=%u draws=%u captures=%u blurs=%u jfa_fields=%u passes=%u bg_kept=%d "
                                    "copies=%u damage=%u/%llupx shown=%u",
                                    stats.steps, stats.draws, stats.captures, stats.blur_passes, stats.jfa_fields,
                                    stats.scene_passes, stats.background_kept ? 1 : 0, stats.target_copies, stats.damage_rects,
                                    static_cast<unsigned long long>(stats.damage_px), stats.presented);
            }
        }
#endif

        for (RhiBufferHandle bh : frame_bufs) {
            dev_->destroy_buffer(bh);
        }
    }

    std::unique_ptr<IRhiDevice> dev_;
    uint32_t rt_w_ = 0, rt_h_ = 0;
    RhiTextureHandle rt_scene_{};
    RhiTextureHandle rt_content_{};
    // Made when a plan first names them.
    std::array<RhiTextureHandle, kMaxGroupLevels> rt_groups_{};
    RhiTextureHandle rt_group_under_{};
    RhiTextureHandle rt_bg_mip_{};
    RhiTextureHandle rt_overlay_mip_{};
    // The scene itself and four blurred levels of it, each half as large as the one before.
    static constexpr int kPyramidLevels = 5;
    RhiTextureHandle rt_bg_mip_views_[kPyramidLevels]{};
    RhiTextureHandle rt_overlay_mip_views_[kPyramidLevels]{};
    RhiTextureHandle rt_jfa_a_{};
    RhiTextureHandle rt_jfa_b_{};
    RhiTextureHandle rt_half_{};
    RhiTextureHandle rt_qtr_{};
    RhiTextureHandle rt_eighth_{};
    RhiTextureHandle rt_sixteenth_{};
    RhiTextureHandle rt_blur4_{};
    RhiTextureHandle rt_blur1_{};
    RhiTextureHandle rt_blur2_{};
    RhiTextureHandle atlas_tex_{};
    RhiTextureHandle color_atlas_tex_{};

    bool bg_cache_valid_ = false;
    bool content_cache_valid_ = false;
    bool overlay_mip_valid_ = false;
    bool rt_scene_has_overlay_ = false;
    uint32_t last_presented_rt_id_ = 0;
    RhiRect cached_overlay_blur_roi_{};
    uint64_t cached_bg_hash_ = 0;
    uint64_t cached_content_hash_ = 0;
    uint64_t cached_content_geom_hash_ = 0;
    uint64_t cached_overlay_only_hash_ = 0;

    LayerSnapshot prev_content_snap_;
    LayerSnapshot prev_overlay_snap_;
    LayerSnapshot cur_content_snap_;
    LayerSnapshot cur_overlay_snap_;
    std::unordered_set<uint32_t> swap_initialized_;
    std::unordered_map<uint32_t, std::vector<RhiRect>> swap_damage_;

    bool jfa_cache_valid_ = false;
    float jfa_cached_w_ = 0, jfa_cached_h_ = 0;
    uint32_t jfa_cached_kind_ = 0;
    RhiTextureHandle jfa_cached_tex_{};

    // The frame plan path.
    bool use_plan_ = true;
    uint32_t plan_damage_tile_px_ = 0;
    bool plan_retained_ = true;
    bool measure_work_ = false;
    FrameWork work_{};
    FramePlanner planner_;
    // kFrameLost* bits to report with the next plan: all of it before the first planned frame.
    uint32_t plan_lost_ = kFrameLostPyramids | kFrameLostJfaFields | kFrameLostLayers;
    RhiTextureHandle jfa_fields_[kJfaFieldSlots]{};
    RhiPixelFormat scene_fmt_ = RhiPixelFormat::RGBA16Float;
    FramePlanStats plan_stats_{};
    std::unordered_map<uint64_t, RhiTextureHandle> ext_textures_;
    std::unordered_set<uint32_t> unknown_effects_; // those a scene had that are not in this build, reported once
    std::unordered_map<uint32_t, RhiTextureHandle> image_textures_; // By ImageTextures::Texture::id.
};

} // namespace

#ifdef __APPLE__
std::unique_ptr<IGlassRenderer> create_metal_renderer(void* ca_metal_layer, const std::string& shader_path) {
    auto rhi = create_metal_rhi_device(ca_metal_layer, shader_path);
    if (!rhi || !rhi->is_valid()) return nullptr;
    return std::make_unique<RhiGlassRenderer>(std::move(rhi));
}
#endif

std::unique_ptr<IGlassRenderer> create_vulkan_renderer(const std::string& spv_dir, void* native_window) {
#ifdef VALDI_GLASS_NO_VULKAN
    (void)spv_dir;
    (void)native_window;
    return nullptr;
#else
    auto rhi = create_vulkan_rhi_device(spv_dir, native_window);
    if (!rhi || !rhi->is_valid()) return nullptr;
    return std::make_unique<RhiGlassRenderer>(std::move(rhi));
#endif
}

} // namespace valdi_glass
