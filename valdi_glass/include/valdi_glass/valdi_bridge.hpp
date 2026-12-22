#pragma once

#include "valdi_glass/external_texture.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace valdi_glass {

enum class NodeKind {
    View,
    Label,
    ScrollView,
    GlassView,
    VariableBlurView,
    PolyImageView,
    JfaGlassView,
    MeshGradientView,
    ExternalTextureView,
};

struct GlassNode {
    uint64_t id = 0;
    NodeKind kind = NodeKind::View;
    Rect frame = {0, 0, 0, 0};

    // Visual attributes (matching Valdi TSX attributes + <glass-view> extensions)
    Vec4 background_color = {0, 0, 0, 0};
    Vec4 background_color_end = {0, 0, 0, 0};
    bool has_gradient = false;
    float grad_angle = 0.0f;

    float corner_radius = 0.0f;
    float squircle_n = 4.0f;
    float border_width = 0.0f;
    Vec4 border_color = {0, 0, 0, 0};

    // Dual-layer Apple soft shadow
    bool has_shadow = false;
    float shadow_blur = 20.0f;
    float shadow_offset_y = 8.0f;
    Vec4 shadow_color = {0, 0, 0, 0.25f};

    // Label attributes
    std::string text;
    TextStyle text_style;

    // Liquid Glass attributes (<glass-view>, Apple 26 Two-Layer Sandwich + Micro-Chamfer Sheet Glass)
    float bevel_width = 10.0f;           // crisp micro-chamfer width (clamped to <=22% of thickness in WGSL)
    float refract_strength = 10.0f;      // subtle edge refraction displacement
    float blur_lod = 1.5f;               // Kawase pyramid blur LOD
    Vec4 glass_tint = {1.0f, 1.0f, 1.0f, 0.12f};
    float rim_intensity = 0.80f;         // hairline 1px Fresnel specular rim intensity
    float saturation = 1.34f;            // 3x4 linear vibrancy saturation boost
    uint32_t merge_group = 0;            // >0 smoothly fuses sibling glass nodes (smin_cubic)
    float inner_bevel_width = 2.8f;      // razor-thin inner chamfer (eliminates puffy plastic bubble look!)
    float vibrancy_lift = 0.014f;        // linear luminance lift bias in 3x4 vibrancy matrix
    float edr_specular_gain = 1.35f;     // EDR headroom multiplier (>1.0 on XDR displays)
    float inner_shadow_strength = 0.06f; // ultra-subtle inner rim occlusion (no dark bottom pillow band!)
    float outer_stroke_alpha = 0.0f;     // Light-Mode subtle cool-grey hairline outer rim (e.g. 0.12)
    float vel_x = 0.0f;                  // spring velocity for liquid squish
    float vel_y = 0.0f;
    uint32_t material_flags = 0;         // bit 0: nested (auto), bits 1..2: profile (0=Liquid,1=Crystal,2=Opal,3=Acrylic), bit 3: frost_grain, bit 4: zero_disp

    // Progressive Variable Blur attributes (<variable-blur-view>)
    float var_blur_grad_x0 = 0.0f;
    float var_blur_grad_y0 = 0.0f;       // UV point of max blur (default: top edge)
    float var_blur_grad_x1 = 0.0f;
    float var_blur_grad_y1 = 1.0f;       // UV point of zero blur (default: bottom edge)
    float var_blur_max_lod = 1.85f;

    // PolySprite (color image / avatar) attributes
    float image_u0 = 0.0f, image_v0 = 0.0f, image_u1 = 1.0f, image_v1 = 1.0f;
    float image_opacity = 1.0f;

    // JFA arbitrary-shape Liquid Glass attributes (0=atlas, 1=4-point star, 2=water drop/heart)
    uint32_t jfa_shape_kind = 1;

    // 3x3 Bicubic MeshGradient attributes (<mesh-gradient-view>)
    Vec4 mesh_colors[9] = {};
    Vec2 mesh_points[9] = {
        {0.0f, 0.0f}, {0.5f, 0.0f}, {1.0f, 0.0f},
        {0.0f, 0.5f}, {0.5f, 0.5f}, {1.0f, 0.5f},
        {0.0f, 1.0f}, {0.5f, 1.0f}, {1.0f, 1.0f},
    };
    float mesh_time = 0.0f;

    // ScrollView attributes (modeled 1:1 on Official SnapDrawing ScrollLayer + IOSScroller + SpringScrollPhysics!)
    float scroll_offset_x = 0.0f;
    float scroll_offset_y = 0.0f;
    float content_width = 0.0f;
    float content_height = 0.0f;
    float scroll_vel_y = 0.0f;
    float scroll_raw_y = 0.0f;
    float scroll_drag_start_y = 0.0f;
    float scroll_drag_start_raw_y = 0.0f;
    float scroll_drag_last_y = 0.0f;
    double scroll_drag_last_ts = 0.0;
    struct TouchVelSample {
        double ts = 0.0;
        float y = 0.0f;
    };
    TouchVelSample scroll_samples[8]{};
    uint8_t scroll_sample_count = 0;
    uint8_t scroll_sample_head = 0;
    bool scroll_dragging = false;
    bool scroll_coasting = false;
    bool scroll_bouncing = false;
    float scroll_fling_start_y = 0.0f;
    float scroll_fling_init_vel = 0.0f;
    double scroll_fling_elapsed = 0.0;
    float scroll_bounce_target = 0.0f;
    float scroll_bounce_x0 = 0.0f;
    float scroll_bounce_v0 = 0.0f;
    double scroll_bounce_elapsed = 0.0;
    int32_t scroll_impulse_token = 0;

    // ExternalTextureView attributes (Video / Camera / WebView / MapView zero-copy GPU texture)
    ExternalTextureDescriptor external_texture{};

    // Declarative Apple Spring config (SwiftUI .animation(.snappy/.bouncy) equivalent on C++ VSync thread!)
    // When spring_duration > 0, frame & optical property changes automatically animate via Apple's exact
    // closed-form analytical spring solver with interruptible velocity retargeting & automatic Liquid Squish!
    float spring_duration = 0.0f;
    float spring_bounce = 0.15f;
    bool has_layout_frame = false;
    CompositorLayer compositor_layer = CompositorLayer::Auto;

    // Interactive event callbacks bound from Official Valdi TSX (onTap + full touch drag lifecycle)
    std::function<void(float, float)> on_tap;
    std::function<void(float, float)> on_touch_start;
    std::function<void(float, float)> on_touch_move;
    std::function<void(float, float)> on_touch_end;

    bool clip_to_bounds = false;
    uint64_t parent_id = 0;
    std::vector<uint64_t> children;
};

enum class AnimProp : uint8_t {
    FrameX = 0,
    FrameY,
    FrameW,
    FrameH,
    CornerRadius,
    BlurLod,
    RefractStrength,
    BevelWidth,
    RimIntensity,
    EdrSpecularGain,
    BgColorR,
    BgColorG,
    BgColorB,
    BgColorA,
    GlassTintA,
};

// Exact Apple QuartzCore / SwiftUICore Closed-Form Analytical Spring Solver:
// Supports all 3 regimes (underdamped, critically damped, overdamped) with exact velocity retargeting.
struct AppleSpringAnim {
    uint64_t node_id = 0;
    AnimProp prop = AnimProp::FrameX;
    double target = 0.0;
    double x0 = 0.0;       // initial displacement (from - target)
    double v0 = 0.0;       // initial velocity (preserved on retarget!)
    double omega0 = 12.5663706; // 2*pi / duration
    double zeta = 0.85;    // dampingRatio
    double elapsed = 0.0;
    double cur_val = 0.0;
    double cur_vel = 0.0;

    static AppleSpringAnim from_duration_bounce(uint64_t nid, AnimProp p,
                                                double from, double to, double init_vel,
                                                double duration, double bounce);
    static AppleSpringAnim from_stiffness_damping(uint64_t nid, AnimProp p,
                                                  double from, double to, double init_vel,
                                                  double stiffness, double damping);
    // Evaluates exact analytical position & velocity at t; returns true if still active.
    bool evaluate(double t);
};

// Official Valdi ViewTree / ViewTransaction bridge:
// Receives Valdi ViewNodeTree mutations (createNode, insertChildAt, removeChild, setFrame,
// setViewScrollSpecs, setAttribute) and emits a flat, Z-ordered GlassScene ready for 120fps GPU submission.
class ValdiGlassTree {
public:
    uint64_t create_node(NodeKind kind);
    void destroy_node(uint64_t id);
    void reset_node_for_pool(uint64_t id);
    void insert_child(uint64_t parent_id, uint64_t child_id);
    void insert_child_at(uint64_t parent_id, uint64_t child_id, int index);
    void remove_child(uint64_t parent_id, uint64_t child_id);
    void set_root(uint64_t root_id) { root_id_ = root_id; }
    uint64_t root_id() const { return root_id_; }
    GlassNode* get_node(uint64_t id);
    const GlassNode* get_node(uint64_t id) const;

    // Flatten the Valdi Element Tree into a GPUI-style GlassScene.
    void build_scene(GlassScene& out_scene, TextAtlas& atlas, float viewport_w, float viewport_h, float scale) const;

    // Front-to-back hit-test & dispatch to the topmost node with an on_tap handler.
    bool dispatch_tap(float x, float y) const;
    // Full touch lifecycle with pointer capture: phase 0=down, 1=move, 2=up/cancel.
    bool dispatch_touch(int phase, float x, float y);
    // Strict-order zero-queue C++ fast-path for ScrollView across ALL phases (0=down, 1=move, 2=up):
    // Eliminates UI-thread vs main_queue reordering jitter while leaving JS touch callbacks on main_queue!
    bool try_dispatch_native_scroll_touch(int phase, float x, float y);
    bool try_dispatch_native_scroll_move(float x, float y) { return try_dispatch_native_scroll_touch(1, x, y); }
    void trigger_scroll_impulse(GlassNode& n, float velocity_y);

    // C++ VSync-locked Apple Analytical Spring engine (zero JS setTimeout / zero per-frame Yoga!)
    void animate_prop_spring(uint64_t node_id, AnimProp prop, float target,
                             double stiffness, double damping);
    void animate_prop_duration_bounce(uint64_t node_id, AnimProp prop, float target,
                                      double duration, double bounce);
    void cancel_node_animations(uint64_t node_id);
    // Advance all active C++ spring animations by VSync dt_sec; returns true if any animation is active.
    bool step_animations(float dt_sec);

private:
    bool hit_test_tap(uint64_t id, float origin_x, float origin_y, float x, float y) const;
    bool hit_test_touch_start(uint64_t id, float origin_x, float origin_y, float x, float y, bool only_native_scroll = false);
    float compute_max_scroll_y(const GlassNode& n) const;
    void emit_node(uint64_t id,
                   float origin_x,
                   float origin_y,
                   uint32_t clip_id,
                   uint32_t glass_depth,
                   GlassScene& out_scene,
                   TextAtlas& atlas) const;

    uint64_t next_id_ = 1;
    uint64_t root_id_ = 0;
    uint64_t captured_touch_id_ = 0;
    float captured_origin_x_ = 0.0f;
    float captured_origin_y_ = 0.0f;
    std::unordered_map<uint64_t, GlassNode> nodes_;
    std::vector<uint64_t> scroll_node_ids_;
    std::vector<AppleSpringAnim> active_anims_;
    mutable std::recursive_mutex mutex_;
};

} // namespace valdi_glass
