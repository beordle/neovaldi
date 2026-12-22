#pragma once

#include "valdi_glass/scene.hpp"

#include <cstdint>
#include <string>
#include <unordered_map>
#include <vector>

namespace valdi_glass {

// Cross-platform C++20 Retained Layer & 60/120Hz Physics Scroll Engine
// (shared identically by macOS Metal, iOS Metal, Android 10+ Vulkan, Linux, Windows).
//
// Matches Snapchat Valdi / Apple CoreAnimation:
//   - JS (QuickJS / JSCore) runs ONLY when app state/props/viewport change, emitting
//     a retained GlassScene snapshot tagged with scroll_id per primitive.
//   - All 60/120Hz scrolling, rubber-banding (c=0.55), Apple 0.998/ms exponential fling
//     inertia, critical bounce-back, and viewport culling run 100% in C++ (0.00 ms JS!).
struct RetainedScrollContainer {
    uint32_t id = 0;
    std::string key;
    Rect viewport{};
    float max_y = 0.0f;
    float y = 0.0f;
    float target_y = 0.0f;
    float vel_y = 0.0f;
    bool dragging = false;
    bool wheel_active = false;
    float wheel_idle_sec = 0.0f;
};

class RetainedScene {
public:
    // Begin recording a new retained snapshot from JS (called ONLY when JS tree changes!).
    void begin_capture(float viewport_w, float viewport_h, float scale, Vec4 clear_color);

    // Push/pop active scroll container during JS emission (scroll_id == 0 means fixed HUD/TabBar).
    uint32_t begin_scroll_layer(const std::string& key, Rect viewport, float max_y);
    void end_scroll_layer();
    bool in_scroll_layer() const { return !scroll_stack_.empty() && scroll_stack_.back() != 0; }

    // Primitive capture (records into retained_ + tags current scroll_id_).
    uint32_t push_clip(Rect r, float radius = 0.0f, float squircle_n = 4.0f);
    void push_shadow(const ShadowInstance& s);
    void push_quad(const QuadInstance& q);
    void push_mono_sprite(const MonoSpriteInstance& sp);
    void push_poly_sprite(const PolySpriteInstance& sp);
    uint32_t push_glass_bg(const GlassInstance& g);
    void push_glass_fg(uint32_t glass_offset, uint32_t glass_count = 1);
    void push_mesh_gradient(const MeshGradientInstance& mg) { base_.push_mesh_gradient(mg); }
    void push_variable_blur(const VariableBlurInstance& vb) { base_.push_variable_blur(vb); }
    void push_jfa_glass(const JfaGlassInstance& jg) { base_.push_jfa_glass(jg); }

    void end_capture();
    bool has_retained() const { return has_retained_; }
    void invalidate() { has_retained_ = false; }

    // Direct C++ 60/120Hz touch / wheel input (0.00 ms JS!).
    // Returns scroll_id > 0 if (x, y) is inside a scroll container, else 0.
    uint32_t hit_scroll_container(float x_pts, float y_pts) const;
    // Returns true if (x, y) hits a fixed/floating Glass overlay (e.g. TabBar / Back pill) outside scroll layers.
    bool hit_floating_glass(float x_pts, float y_pts) const;
    void scroll_drag_begin(uint32_t scroll_id);
    void scroll_drag_delta(uint32_t scroll_id, float dy_pts, float dt_sec);
    void scroll_drag_end(uint32_t scroll_id);
    void scroll_wheel_delta(uint32_t scroll_id, float dy_pts);

    // Query current scroll offset for a point (used to map tap coordinates into JS content space).
    float scroll_offset_at(float x_pts, float y_pts) const;
    float primary_scroll_y() const;

    // Step Apple 0.998/ms fling + c=0.55 rubber-band + bounce physics in C++.
    // Returns true if any scroll container is still animating.
    bool step_physics(float dt_sec);

    // Build the frame's final GlassScene by translating retained scroll primitives in <0.05ms C++.
    void build_frame_scene(GlassScene& out, float pointer_x, float pointer_y) const;

private:
    bool has_retained_ = false;
    GlassScene base_;
    std::vector<uint32_t> shadow_scroll_;
    std::vector<uint32_t> quad_scroll_;
    std::vector<uint32_t> mono_scroll_;
    std::vector<uint32_t> poly_scroll_;
    std::vector<uint32_t> glass_scroll_;
    std::vector<uint32_t> clip_scroll_;

    std::vector<uint32_t> scroll_stack_;
    std::vector<RetainedScrollContainer> scrolls_;
    // Persist scroll offsets across JS re-renders keyed by scrollKey!
    std::unordered_map<std::string, float> saved_y_;
    std::unordered_map<std::string, float> saved_vel_;
};

} // namespace valdi_glass
