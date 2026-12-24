#include "valdi_glass/valdi_bridge.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <utility>

namespace valdi_glass {

uint64_t ValdiGlassTree::create_node(NodeKind kind) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    uint64_t id = next_id_++;
    GlassNode node;
    node.id = id;
    node.kind = kind;
    nodes_[id] = std::move(node);
    if (kind == NodeKind::ScrollView) {
        scroll_node_ids_.push_back(id);
    }
    return id;
}

void ValdiGlassTree::destroy_node(uint64_t id) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    cancel_node_animations(id);
    if (captured_touch_id_ == id) captured_touch_id_ = 0;
    auto it = nodes_.find(id);
    if (it == nodes_.end()) return;
    if (it->second.kind == NodeKind::ScrollView) {
        scroll_node_ids_.erase(std::remove(scroll_node_ids_.begin(), scroll_node_ids_.end(), id), scroll_node_ids_.end());
    }
    if (it->second.parent_id != 0) {
        remove_child(it->second.parent_id, id);
    }
    while (!it->second.children.empty()) {
        remove_child(id, it->second.children.back());
    }
    nodes_.erase(it);
}

void ValdiGlassTree::reset_node_for_pool(uint64_t id) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    cancel_node_animations(id);
    if (captured_touch_id_ == id) captured_touch_id_ = 0;
    auto it = nodes_.find(id);
    if (it == nodes_.end()) return;
    NodeKind saved_kind = it->second.kind;
    if (it->second.parent_id != 0) {
        remove_child(it->second.parent_id, id);
    }
    while (!it->second.children.empty()) {
        remove_child(id, it->second.children.back());
    }
    GlassNode fresh;
    fresh.id = id;
    fresh.kind = saved_kind;
    it->second = std::move(fresh);
}

void ValdiGlassTree::insert_child(uint64_t parent_id, uint64_t child_id) {
    insert_child_at(parent_id, child_id, -1);
}

void ValdiGlassTree::insert_child_at(uint64_t parent_id, uint64_t child_id, int index) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    auto pit = nodes_.find(parent_id);
    auto cit = nodes_.find(child_id);
    if (pit == nodes_.end() || cit == nodes_.end()) return;
    if (cit->second.parent_id != 0) {
        remove_child(cit->second.parent_id, child_id);
    }
    cit->second.parent_id = parent_id;
    auto& kids = pit->second.children;
    if (index < 0 || static_cast<size_t>(index) >= kids.size()) {
        kids.push_back(child_id);
    } else {
        kids.insert(kids.begin() + index, child_id);
    }
}

void ValdiGlassTree::remove_child(uint64_t parent_id, uint64_t child_id) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    auto pit = nodes_.find(parent_id);
    if (pit != nodes_.end()) {
        auto& kids = pit->second.children;
        kids.erase(std::remove(kids.begin(), kids.end(), child_id), kids.end());
    }
    auto cit = nodes_.find(child_id);
    if (cit != nodes_.end() && cit->second.parent_id == parent_id) {
        cit->second.parent_id = 0;
    }
}

GlassNode* ValdiGlassTree::get_node(uint64_t id) {
    auto it = nodes_.find(id);
    return (it != nodes_.end()) ? &it->second : nullptr;
}

const GlassNode* ValdiGlassTree::get_node(uint64_t id) const {
    auto it = nodes_.find(id);
    return (it != nodes_.end()) ? &it->second : nullptr;
}

void ValdiGlassTree::build_scene(GlassScene& out_scene,
                                 TextAtlas& atlas,
                                 float viewport_w,
                                 float viewport_h,
                                 float scale) const {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    out_scene.reset(viewport_w, viewport_h, scale, {0.0f, 0.0f, 0.0f, 1.0f});
    if (root_id_ != 0) {
        emit_node(root_id_, 0.0f, 0.0f, 0, 0, out_scene, atlas);
    }
}

bool ValdiGlassTree::dispatch_tap(float x, float y) const {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    if (root_id_ == 0) return false;
    return hit_test_tap(root_id_, 0.0f, 0.0f, x, y);
}

static double now_sec() {
    using namespace std::chrono;
    return duration<double>(steady_clock::now().time_since_epoch()).count();
}

static float apple_rubber_band(float over, float dim) {
    float d = std::max(dim, 1.0f);
    return (1.0f - (1.0f / ((over * 0.55f / d) + 1.0f))) * d;
}

// Exact inverse of SnapDrawing ScrollLayer::computeRubberBand (kRubberBandCoefficient = 0.55):
// Ensures touching down while already overscrolled has 0.000pt discontinuity!
static float apple_inverse_rubber_band(float compressed_over, float dim) {
    float d = std::max(dim, 1.0f);
    float r = std::clamp(compressed_over, 0.0f, d * 0.985f);
    return (r * d) / (0.55f * std::max(d - r, 1.0f));
}

static float apple_rubber_band_jacobian(float raw_over, float dim) {
    float d = std::max(dim, 1.0f);
    float denom = (std::max(0.0f, raw_over) * 0.55f / d) + 1.0f;
    return 0.55f / (denom * denom);
}

static void push_scroll_sample(GlassNode& n, double ts, float y) {
    n.scroll_samples[n.scroll_sample_head] = {ts, y};
    n.scroll_sample_head = static_cast<uint8_t>((n.scroll_sample_head + 1u) & 7u);
    if (n.scroll_sample_count < 8u) ++n.scroll_sample_count;
}

// Windowed velocity estimator (20ms..100ms horizon, matching SnapDrawing ScrollGestureRecognizer):
// Immune to single-frame 1ms Android MotionEvent bursts or emulator mouse quantization noise.
static float estimate_scroll_finger_vel(const GlassNode& n, double now_ts) {
    if (n.scroll_sample_count < 2u) return 0.0f;
    uint8_t newest_idx = static_cast<uint8_t>((n.scroll_sample_head + 7u) & 7u);
    const auto& newest = n.scroll_samples[newest_idx];
    if (now_ts - newest.ts > 0.075) return 0.0f;

    uint8_t anchor_idx = newest_idx;
    for (uint8_t k = 1u; k < n.scroll_sample_count; ++k) {
        uint8_t idx = static_cast<uint8_t>((newest_idx + 8u - k) & 7u);
        double age = newest.ts - n.scroll_samples[idx].ts;
        if (age > 0.110) break;
        anchor_idx = idx;
        if (age >= 0.035) break;
    }
    if (anchor_idx == newest_idx) return 0.0f;
    const auto& oldest = n.scroll_samples[anchor_idx];
    double dt = newest.ts - oldest.ts;
    if (dt < 0.004) return 0.0f;
    float vel = -(newest.y - oldest.y) / static_cast<float>(dt);
    return (std::fabs(vel) < 50.0f) ? 0.0f : std::clamp(vel, -5500.0f, 5500.0f);
}

void ValdiGlassTree::trigger_scroll_impulse(GlassNode& n, float velocity_y) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    n.kind = NodeKind::ScrollView;
    if (std::find(scroll_node_ids_.begin(), scroll_node_ids_.end(), n.id) == scroll_node_ids_.end()) {
        scroll_node_ids_.push_back(n.id);
    }
    if (std::fabs(velocity_y) < 0.5f) {
        n.scroll_offset_y = 0.0f;
        n.scroll_raw_y = 0.0f;
        n.scroll_vel_y = 0.0f;
        n.scroll_coasting = false;
        n.scroll_bouncing = false;
        return;
    }
    const float max_s = compute_max_scroll_y(n);
    if (n.scroll_offset_y < 0.0f || n.scroll_offset_y > max_s) {
        n.scroll_bouncing = true;
        n.scroll_bounce_target = (n.scroll_offset_y < 0.0f) ? 0.0f : max_s;
        n.scroll_bounce_x0 = n.scroll_offset_y - n.scroll_bounce_target;
        n.scroll_bounce_v0 = std::clamp(velocity_y * 0.45f, -3500.0f, 3500.0f);
        n.scroll_bounce_elapsed = 0.0;
    } else {
        n.scroll_bouncing = false;
        n.scroll_fling_start_y = n.scroll_offset_y;
        n.scroll_fling_init_vel = std::clamp(velocity_y, -6000.0f, 6000.0f);
        n.scroll_fling_elapsed = 0.0;
    }
    n.scroll_vel_y = velocity_y;
    n.scroll_coasting = true;
}

float ValdiGlassTree::compute_max_scroll_y(const GlassNode& n) const {
    float max_bottom = n.content_height;
    for (uint64_t cid : n.children) {
        auto cit = nodes_.find(cid);
        if (cit == nodes_.end()) continue;
        const GlassNode& c = cit->second;
        max_bottom = std::max(max_bottom, c.frame.y + c.frame.h);
        if (n.children.size() == 1) {
            for (uint64_t gcid : c.children) {
                auto git = nodes_.find(gcid);
                if (git != nodes_.end()) {
                    max_bottom = std::max(max_bottom, c.frame.y + git->second.frame.y + git->second.frame.h);
                }
            }
        }
    }
    return std::max(0.0f, max_bottom - n.frame.h);
}

bool ValdiGlassTree::dispatch_touch(int phase, float x, float y) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    if (root_id_ == 0) return false;
    if (phase == 0) {
        captured_touch_id_ = 0;
        return hit_test_touch_start(root_id_, 0.0f, 0.0f, x, y);
    }
    if (captured_touch_id_ == 0) return false;
    auto it = nodes_.find(captured_touch_id_);
    if (it == nodes_.end()) {
        captured_touch_id_ = 0;
        return false;
    }
    GlassNode& n = it->second;
    float lx = x - captured_origin_x_;
    float ly = y - captured_origin_y_;

    if (n.kind == NodeKind::ScrollView) {
        const double ts = now_sec();
        const float max_s = compute_max_scroll_y(n);
        if (phase == 1) {
            push_scroll_sample(n, ts, y);
            n.scroll_drag_last_y = y;
            n.scroll_drag_last_ts = ts;
            // Absolute displacement from drag anchor (SnapDrawing ScrollLayer::onScrollDrag: zero incremental float drift!)
            n.scroll_raw_y = n.scroll_drag_start_raw_y - (y - n.scroll_drag_start_y);
            if (n.scroll_raw_y < 0.0f) {
                n.scroll_offset_y = -apple_rubber_band(-n.scroll_raw_y, n.frame.h);
            } else if (n.scroll_raw_y > max_s) {
                n.scroll_offset_y = max_s + apple_rubber_band(n.scroll_raw_y - max_s, n.frame.h);
            } else {
                n.scroll_offset_y = n.scroll_raw_y;
            }
            return true;
        }
        float raw_vel = estimate_scroll_finger_vel(n, ts);
        n.scroll_dragging = false;
        captured_touch_id_ = 0;

        if (n.scroll_offset_y < -0.2f || n.scroll_offset_y > max_s + 0.2f) {
            // Released in overscroll -> LOCK directly into analytical bounce spring back to boundary!
            const float target = (n.scroll_offset_y < 0.0f) ? 0.0f : max_s;
            const float raw_over = (n.scroll_raw_y < 0.0f) ? -n.scroll_raw_y : (n.scroll_raw_y - max_s);
            const float visual_vel = raw_vel * apple_rubber_band_jacobian(raw_over, n.frame.h);
            n.scroll_bouncing = true;
            n.scroll_bounce_target = target;
            n.scroll_bounce_x0 = n.scroll_offset_y - target;
            n.scroll_bounce_v0 = std::clamp(visual_vel, -2400.0f, 2400.0f);
            n.scroll_bounce_elapsed = 0.0;
            n.scroll_vel_y = n.scroll_bounce_v0;
            n.scroll_coasting = true;
        } else if (std::fabs(raw_vel) >= 50.0f) {
            // Released in-bounds with fling velocity -> exact closed-form IOSScroller deceleration!
            n.scroll_bouncing = false;
            n.scroll_fling_start_y = std::clamp(n.scroll_offset_y, 0.0f, max_s);
            n.scroll_offset_y = n.scroll_fling_start_y;
            n.scroll_fling_init_vel = raw_vel;
            n.scroll_fling_elapsed = 0.0;
            n.scroll_vel_y = raw_vel;
            n.scroll_coasting = true;
        } else {
            n.scroll_offset_y = std::clamp(n.scroll_offset_y, 0.0f, max_s);
            n.scroll_vel_y = 0.0f;
            n.scroll_bouncing = false;
            n.scroll_coasting = false;
        }
        return true;
    }

    if (phase == 1) {
        if (n.on_touch_move) {
            n.on_touch_move(lx, ly);
            return true;
        }
        return false;
    }
    auto fn = n.on_touch_end;
    captured_touch_id_ = 0;
    if (fn) {
        fn(lx, ly);
        return true;
    }
    return false;
}

bool ValdiGlassTree::try_dispatch_native_scroll_touch(int phase, float x, float y) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    if (root_id_ == 0) return false;
    if (phase == 0) {
        captured_touch_id_ = 0;
        if (!hit_test_touch_start(root_id_, 0.0f, 0.0f, x, y, /*only_native_scroll=*/true)) {
            return false;
        }
        auto it = nodes_.find(captured_touch_id_);
        if (it != nodes_.end() && it->second.kind == NodeKind::ScrollView) {
            return true;
        }
        captured_touch_id_ = 0;
        return false;
    }
    if (captured_touch_id_ == 0) return false;
    auto it = nodes_.find(captured_touch_id_);
    if (it == nodes_.end() || it->second.kind != NodeKind::ScrollView) {
        return false;
    }
    return dispatch_touch(phase, x, y);
}

bool ValdiGlassTree::hit_test_touch_start(uint64_t id, float origin_x, float origin_y, float x, float y, bool only_native_scroll) {
    auto it = nodes_.find(id);
    if (it == nodes_.end()) return false;
    GlassNode& n = it->second;

    float abs_x = origin_x + n.frame.x;
    float abs_y = origin_y + n.frame.y;
    bool inside = (x >= abs_x && x <= abs_x + n.frame.w && y >= abs_y && y <= abs_y + n.frame.h);

    if ((n.clip_to_bounds || n.kind == NodeKind::ScrollView) && !inside) {
        return false;
    }

    float child_origin_x = abs_x - (n.kind == NodeKind::ScrollView ? n.scroll_offset_x : 0.0f);
    float child_origin_y = abs_y - (n.kind == NodeKind::ScrollView ? n.scroll_offset_y : 0.0f);

    for (auto rit = n.children.rbegin(); rit != n.children.rend(); ++rit) {
        if (hit_test_touch_start(*rit, child_origin_x, child_origin_y, x, y, only_native_scroll)) {
            return true;
        }
    }

    if (inside && n.kind == NodeKind::ScrollView) {
        captured_touch_id_ = id;
        captured_origin_x_ = abs_x;
        captured_origin_y_ = abs_y;
        const float max_s = compute_max_scroll_y(n);
        float init_raw = n.scroll_offset_y;
        if (n.scroll_offset_y < 0.0f) {
            init_raw = -apple_inverse_rubber_band(-n.scroll_offset_y, n.frame.h);
        } else if (n.scroll_offset_y > max_s) {
            init_raw = max_s + apple_inverse_rubber_band(n.scroll_offset_y - max_s, n.frame.h);
        }
        const double ts = now_sec();
        n.scroll_dragging = true;
        n.scroll_coasting = false;
        n.scroll_bouncing = false;
        n.scroll_vel_y = 0.0f;
        n.scroll_raw_y = init_raw;
        n.scroll_drag_start_y = y;
        n.scroll_drag_start_raw_y = init_raw;
        n.scroll_drag_last_y = y;
        n.scroll_drag_last_ts = ts;
        n.scroll_sample_count = 0;
        n.scroll_sample_head = 0;
        push_scroll_sample(n, ts, y);
        return true;
    }

    if (inside && (n.on_touch_start || n.on_touch_move || n.on_touch_end)) {
        captured_touch_id_ = id;
        captured_origin_x_ = abs_x;
        captured_origin_y_ = abs_y;
        if (!only_native_scroll && n.on_touch_start) {
            n.on_touch_start(x - abs_x, y - abs_y);
        }
        return true;
    }
    return false;
}

// --- Apple QuartzCore / SwiftUICore Exact Closed-Form Analytical Spring Solver ---
AppleSpringAnim AppleSpringAnim::from_duration_bounce(uint64_t nid, AnimProp p,
                                                      double from, double to, double init_vel,
                                                      double duration, double bounce) {
    double dur = std::max(0.05, duration);
    double w0 = (2.0 * 3.14159265358979323846) / dur;
    double z = 1.0;
    if (bounce > 0.0) {
        z = std::max(0.05, 1.0 - std::min(bounce, 0.95));
    } else if (bounce < 0.0) {
        z = (bounce <= -0.95) ? 20.0 : (1.0 / (bounce + 1.0));
    }
    AppleSpringAnim a{};
    a.node_id = nid;
    a.prop = p;
    a.target = to;
    a.x0 = from - to;
    a.v0 = init_vel;
    a.omega0 = w0;
    a.zeta = z;
    a.elapsed = 0.0;
    a.cur_val = from;
    a.cur_vel = init_vel;
    return a;
}

AppleSpringAnim AppleSpringAnim::from_stiffness_damping(uint64_t nid, AnimProp p,
                                                        double from, double to, double init_vel,
                                                        double stiffness, double damping) {
    double k = std::max(1.0, stiffness);
    double w0 = std::sqrt(k);
    double z = std::max(0.05, damping / (2.0 * w0));
    AppleSpringAnim a{};
    a.node_id = nid;
    a.prop = p;
    a.target = to;
    a.x0 = from - to;
    a.v0 = init_vel;
    a.omega0 = w0;
    a.zeta = z;
    a.elapsed = 0.0;
    a.cur_val = from;
    a.cur_vel = init_vel;
    return a;
}

bool AppleSpringAnim::evaluate(double t) {
    elapsed = t;
    double val = target;
    double vel = 0.0;
    if (zeta < 0.9999) {
        double wd = omega0 * std::sqrt(1.0 - zeta * zeta);
        double A = x0;
        double B = (v0 + zeta * omega0 * x0) / wd;
        double e = std::exp(-zeta * omega0 * t);
        double c = std::cos(wd * t);
        double s = std::sin(wd * t);
        val = target + e * (A * c + B * s);
        vel = e * ((B * wd - zeta * omega0 * A) * c - (A * wd + zeta * omega0 * B) * s);
    } else if (zeta <= 1.0001) {
        double A = x0;
        double B = v0 + omega0 * x0;
        double e = std::exp(-omega0 * t);
        val = target + e * (A + B * t);
        vel = e * (B - omega0 * (A + B * t));
    } else {
        double beta = omega0 * std::sqrt(zeta * zeta - 1.0);
        double r1 = -zeta * omega0 + beta;
        double r2 = -zeta * omega0 - beta;
        double c1 = (v0 - r2 * x0) / (r1 - r2);
        double c2 = x0 - c1;
        double e1 = std::exp(r1 * t);
        double e2 = std::exp(r2 * t);
        val = target + c1 * e1 + c2 * e2;
        vel = c1 * r1 * e1 + c2 * r2 * e2;
    }
    cur_val = val;
    cur_vel = vel;

    double eps = (prop == AnimProp::FrameX || prop == AnimProp::FrameY ||
                  prop == AnimProp::FrameW || prop == AnimProp::FrameH ||
                  prop == AnimProp::CornerRadius || prop == AnimProp::BevelWidth ||
                  prop == AnimProp::RefractStrength) ? 0.05 : 0.002;
    bool settled = (t >= 3.0) || (t >= 0.02 && std::abs(val - target) < eps && std::abs(vel) < eps * 6.0);
    if (settled) {
        cur_val = target;
        cur_vel = 0.0;
    }
    return !settled;
}

static float get_node_prop(const GlassNode& n, AnimProp p) {
    switch (p) {
        case AnimProp::FrameX:          return n.frame.x;
        case AnimProp::FrameY:          return n.frame.y;
        case AnimProp::FrameW:          return n.frame.w;
        case AnimProp::FrameH:          return n.frame.h;
        case AnimProp::CornerRadius:    return n.corner_radius;
        case AnimProp::BlurLod:         return n.blur_lod;
        case AnimProp::RefractStrength: return n.refract_strength;
        case AnimProp::BevelWidth:      return n.bevel_width;
        case AnimProp::RimIntensity:    return n.rim_intensity;
        case AnimProp::EdrSpecularGain: return n.edr_specular_gain;
        case AnimProp::BgColorR:        return n.background_color.r;
        case AnimProp::BgColorG:        return n.background_color.g;
        case AnimProp::BgColorB:        return n.background_color.b;
        case AnimProp::BgColorA:        return n.background_color.a;
        case AnimProp::GlassTintA:      return n.glass_tint.a;
    }
    return 0.0f;
}

static void set_node_prop(GlassNode& n, AnimProp p, float v) {
    switch (p) {
        case AnimProp::FrameX:          n.frame.x = v; break;
        case AnimProp::FrameY:          n.frame.y = v; break;
        case AnimProp::FrameW:          n.frame.w = std::max(0.0f, v); break;
        case AnimProp::FrameH:          n.frame.h = std::max(0.0f, v); break;
        case AnimProp::CornerRadius:    n.corner_radius = std::max(0.0f, v); break;
        case AnimProp::BlurLod:         n.blur_lod = std::clamp(v, 0.0f, 3.0f); break;
        case AnimProp::RefractStrength: n.refract_strength = std::max(0.0f, v); break;
        case AnimProp::BevelWidth:      n.bevel_width = std::max(1.0f, v); break;
        case AnimProp::RimIntensity:    n.rim_intensity = std::max(0.0f, v); break;
        case AnimProp::EdrSpecularGain: n.edr_specular_gain = std::max(1.0f, v); break;
        case AnimProp::BgColorR:        n.background_color.r = std::clamp(v, 0.0f, 1.0f); break;
        case AnimProp::BgColorG:        n.background_color.g = std::clamp(v, 0.0f, 1.0f); break;
        case AnimProp::BgColorB:        n.background_color.b = std::clamp(v, 0.0f, 1.0f); break;
        case AnimProp::BgColorA:        n.background_color.a = std::clamp(v, 0.0f, 1.0f); break;
        case AnimProp::GlassTintA:      n.glass_tint.a = std::clamp(v, 0.0f, 1.0f); break;
    }
}

void ValdiGlassTree::animate_prop_spring(uint64_t node_id, AnimProp prop, float target,
                                         double stiffness, double damping) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    GlassNode* n = get_node(node_id);
    if (!n) return;
    double from = static_cast<double>(get_node_prop(*n, prop));
    double init_vel = 0.0;
    for (auto it = active_anims_.begin(); it != active_anims_.end(); ++it) {
        if (it->node_id == node_id && it->prop == prop) {
            from = it->cur_val;
            init_vel = it->cur_vel;
            active_anims_.erase(it);
            break;
        }
    }
    if (std::abs(from - target) < 1e-4 && std::abs(init_vel) < 1e-3) {
        set_node_prop(*n, prop, target);
        return;
    }
    active_anims_.push_back(AppleSpringAnim::from_stiffness_damping(
        node_id, prop, from, static_cast<double>(target), init_vel, stiffness, damping));
}

void ValdiGlassTree::animate_prop_duration_bounce(uint64_t node_id, AnimProp prop, float target,
                                                  double duration, double bounce) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    GlassNode* n = get_node(node_id);
    if (!n) return;
    double from = static_cast<double>(get_node_prop(*n, prop));
    double init_vel = 0.0;
    for (auto it = active_anims_.begin(); it != active_anims_.end(); ++it) {
        if (it->node_id == node_id && it->prop == prop) {
            from = it->cur_val;
            init_vel = it->cur_vel;
            active_anims_.erase(it);
            break;
        }
    }
    if (std::abs(from - target) < 1e-4 && std::abs(init_vel) < 1e-3) {
        set_node_prop(*n, prop, target);
        return;
    }
    active_anims_.push_back(AppleSpringAnim::from_duration_bounce(
        node_id, prop, from, static_cast<double>(target), init_vel, duration, bounce));
}

void ValdiGlassTree::cancel_node_animations(uint64_t node_id) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    active_anims_.erase(
        std::remove_if(active_anims_.begin(), active_anims_.end(),
                       [node_id](const AppleSpringAnim& a) { return a.node_id == node_id; }),
        active_anims_.end());
}

bool ValdiGlassTree::step_animations(float dt_sec) {
    std::lock_guard<std::recursive_mutex> lk(mutex_);
    double dt = std::clamp(static_cast<double>(dt_sec), 0.001, 0.05);
    bool any_active = false;

    // Official SnapDrawing IOSScroller + SpringFlingScrollLayerAnimation Closed-Form Analytical Solver:
    //   1) Deceleration: x(t) = x0 + v0 * (exp(kDecelCoef * t) - 1) / kDecelCoef  (rate = 0.998/ms)
    //   2) Boundary Hit: exact sub-frame crossing time t_hit = ln(((bound - x0)/v0)*kDecelCoef + 1) / kDecelCoef
    //   3) Locked Bounce: critically-damped closed-form spring (omega = sqrt(95/0.5) = 13.784, zeta = 1.0)
    //      NEVER switches back into free coasting -> 0.000pt overshoot & zero boundary oscillation!
    static constexpr double kDecelCoef = -2.00200267067; // 1000 * ln(0.998)
    static constexpr double kBounceOmega = 13.784048752; // sqrt(kSpringStiffness=95 / kSpringMass=0.5)

    for (uint64_t sid : scroll_node_ids_) {
        auto sit = nodes_.find(sid);
        if (sit == nodes_.end()) continue;
        GlassNode& n = sit->second;
        if (!n.scroll_coasting || n.scroll_dragging) continue;
        any_active = true;
        const float max_s = compute_max_scroll_y(n);

        if (!n.scroll_bouncing) {
            n.scroll_fling_elapsed += dt;
            double e = std::exp(kDecelCoef * n.scroll_fling_elapsed);
            double cur_y = static_cast<double>(n.scroll_fling_start_y) +
                           static_cast<double>(n.scroll_fling_init_vel) * ((e - 1.0) / kDecelCoef);
            double cur_v = static_cast<double>(n.scroll_fling_init_vel) * e;

            if (cur_y < 0.0 || cur_y > static_cast<double>(max_s)) {
                double clamped = (cur_y < 0.0) ? 0.0 : static_cast<double>(max_s);
                double rem_t = 0.0;
                double v_hit = cur_v;
                if (std::abs(n.scroll_fling_init_vel) > 1e-3) {
                    double base = ((clamped - n.scroll_fling_start_y) / n.scroll_fling_init_vel) * kDecelCoef + 1.0;
                    if (base > 1e-6) {
                        double t_hit = std::log(base) / kDecelCoef;
                        rem_t = std::clamp(n.scroll_fling_elapsed - t_hit, 0.0, dt);
                        v_hit = static_cast<double>(n.scroll_fling_init_vel) * std::exp(kDecelCoef * t_hit);
                    }
                }
                n.scroll_bouncing = true;
                n.scroll_bounce_target = static_cast<float>(clamped);
                n.scroll_bounce_x0 = 0.0f;
                n.scroll_bounce_v0 = static_cast<float>(std::clamp(v_hit * 0.50, -3200.0, 3200.0));
                n.scroll_bounce_elapsed = rem_t - dt; // advanced by +dt immediately below
            } else if (std::abs(cur_v) < 12.0) {
                n.scroll_offset_y = static_cast<float>(cur_y);
                n.scroll_vel_y = 0.0f;
                n.scroll_coasting = false;
            } else {
                n.scroll_offset_y = static_cast<float>(cur_y);
                n.scroll_vel_y = static_cast<float>(cur_v);
            }
        }

        if (n.scroll_bouncing) {
            n.scroll_bounce_elapsed = std::max(0.0, n.scroll_bounce_elapsed + dt);
            double t = n.scroll_bounce_elapsed;
            double A = static_cast<double>(n.scroll_bounce_x0);
            double B = static_cast<double>(n.scroll_bounce_v0) + kBounceOmega * A;
            double e = std::exp(-kBounceOmega * t);
            double disp = (A + B * t) * e;
            double vel  = (B - kBounceOmega * (A + B * t)) * e;
            if (t >= 0.02 && std::abs(disp) < 0.20 && std::abs(vel) < 8.0) {
                n.scroll_offset_y = n.scroll_bounce_target;
                n.scroll_vel_y = 0.0f;
                n.scroll_bouncing = false;
                n.scroll_coasting = false;
            } else {
                n.scroll_offset_y = n.scroll_bounce_target + static_cast<float>(disp);
                n.scroll_vel_y = static_cast<float>(vel);
            }
        }
    }

    if (active_anims_.empty()) return any_active;
    any_active = true;
    for (auto it = active_anims_.begin(); it != active_anims_.end();) {
        bool active = it->evaluate(it->elapsed + dt);
        if (GlassNode* n = get_node(it->node_id)) {
            set_node_prop(*n, it->prop, static_cast<float>(it->cur_val));
            if (n->kind == NodeKind::GlassView) {
                if (it->prop == AnimProp::FrameX) {
                    n->vel_x = active ? std::clamp(static_cast<float>(it->cur_vel), -450.0f, 450.0f) : 0.0f;
                } else if (it->prop == AnimProp::FrameY) {
                    n->vel_y = active ? std::clamp(static_cast<float>(it->cur_vel), -450.0f, 450.0f) : 0.0f;
                }
            }
        } else {
            active = false;
        }
        if (!active) {
            it = active_anims_.erase(it);
        } else {
            ++it;
        }
    }
    return true;
}

bool ValdiGlassTree::hit_test_tap(uint64_t id, float origin_x, float origin_y, float x, float y) const {
    auto it = nodes_.find(id);
    if (it == nodes_.end()) return false;
    const GlassNode& n = it->second;

    float abs_x = origin_x + n.frame.x;
    float abs_y = origin_y + n.frame.y;
    bool inside = (x >= abs_x && x <= abs_x + n.frame.w && y >= abs_y && y <= abs_y + n.frame.h);

    if ((n.clip_to_bounds || n.kind == NodeKind::ScrollView) && !inside) {
        return false;
    }

    float child_origin_x = abs_x - (n.kind == NodeKind::ScrollView ? n.scroll_offset_x : 0.0f);
    float child_origin_y = abs_y - (n.kind == NodeKind::ScrollView ? n.scroll_offset_y : 0.0f);

    // Reverse painter's order (frontmost child first).
    for (auto rit = n.children.rbegin(); rit != n.children.rend(); ++rit) {
        if (hit_test_tap(*rit, child_origin_x, child_origin_y, x, y)) {
            return true;
        }
    }

    if (inside && n.on_tap) {
        n.on_tap(x - abs_x, y - abs_y);
        return true;
    }
    return false;
}

static GlassInstance make_glass_instance(const GlassNode& n, float abs_x, float abs_y, bool is_nested, uint32_t clip_id) {
    GlassInstance g{};
    g.x = abs_x;
    g.y = abs_y;
    g.w = n.frame.w;
    g.h = n.frame.h;
    g.radius = n.corner_radius;
    g.bevel_width = n.bevel_width;
    g.refract_strength = n.refract_strength;
    g.blur_lod = n.blur_lod;
    g.tint_r = n.glass_tint.r;
    g.tint_g = n.glass_tint.g;
    g.tint_b = n.glass_tint.b;
    g.tint_a = n.glass_tint.a;
    g.rim_intensity = n.rim_intensity;
    g.saturation = n.saturation;
    g.squircle_n = n.squircle_n;
    g.merge_group = n.merge_group;
    g.inner_bevel_width = n.inner_bevel_width;
    g.vibrancy_lift = n.vibrancy_lift;
    g.edr_specular_gain = n.edr_specular_gain;
    g.inner_shadow_strength = n.inner_shadow_strength;
    g.outer_stroke_alpha = n.outer_stroke_alpha;
    g.vel_x = n.vel_x;
    g.vel_y = n.vel_y;
    // This tree has no glassMode: every glass takes the legacy default, by its blur.
    set_glass_flags(g, n.material_flags, place_glass_surface(legacy_glass_is_lens(n.blur_lod), is_nested), is_nested);
    g.clip_id = clip_id;
    return g;
}

void ValdiGlassTree::emit_node(uint64_t id,
                               float origin_x,
                               float origin_y,
                               uint32_t clip_id,
                               uint32_t glass_depth,
                               GlassScene& out_scene,
                               TextAtlas& atlas) const {
    auto it = nodes_.find(id);
    if (it == nodes_.end()) return;
    const GlassNode& n = it->second;

    const CompositorLayer saved_scene_layer = out_scene.active_layer;
    if (n.compositor_layer != CompositorLayer::Auto) {
        out_scene.active_layer = n.compositor_layer;
    }
    struct LayerRestoreGuard {
        GlassScene& sc;
        CompositorLayer prev;
        ~LayerRestoreGuard() { sc.active_layer = prev; }
    } layer_guard{out_scene, saved_scene_layer};

    float abs_x = origin_x + n.frame.x;
    float abs_y = origin_y + n.frame.y;

    // 0. Subtree Frustum Culling against active ScrollView / clipToBounds ClipRect!
    // Never cull a transparent unclipped layout wrapper View whose children may overflow its Yoga box.
    const bool can_cull_subtree = n.children.empty() || n.clip_to_bounds ||
                                  n.kind != NodeKind::View ||
                                  n.background_color.a > 0.001f || n.border_width > 0.001f;
    if (can_cull_subtree && clip_id > 0 && clip_id < out_scene.clips.size() &&
        n.frame.w > 0.01f && n.frame.h > 0.01f) {
        const ClipRect& cr = out_scene.clips[clip_id];
        if (abs_x + n.frame.w < cr.x - 40.0f || abs_x > cr.x + cr.w + 40.0f ||
            abs_y + n.frame.h < cr.y - 40.0f || abs_y > cr.y + cr.h + 40.0f) {
            return;
        }
    }

    // 1. Optional Apple dual-layer soft shadow (ambient + key).
    if (n.has_shadow && n.shadow_color.a > 0.001f) {
        ShadowInstance key_s{};
        key_s.x = abs_x;
        key_s.y = abs_y;
        key_s.w = n.frame.w;
        key_s.h = n.frame.h;
        key_s.radius = n.corner_radius;
        key_s.blur = n.shadow_blur;
        key_s.offset_x = 0.0f;
        key_s.offset_y = n.shadow_offset_y;
        key_s.color_r = n.shadow_color.r;
        key_s.color_g = n.shadow_color.g;
        key_s.color_b = n.shadow_color.b;
        key_s.color_a = n.shadow_color.a;
        key_s.squircle_n = n.squircle_n;
        key_s.clip_id = clip_id;
        out_scene.push_shadow(key_s);

        // Subtle close ambient occlusion shadow right beneath the element.
        ShadowInstance amb_s = key_s;
        amb_s.blur = n.shadow_blur * 0.28f;
        amb_s.offset_y = n.shadow_offset_y * 0.25f;
        amb_s.color_a = n.shadow_color.a * 0.45f;
        out_scene.push_shadow(amb_s);
    }

    // 2. Primary surface primitive (under children).
    bool is_glass = (n.kind == NodeKind::GlassView);
    bool is_blur_parent = (is_glass || n.kind == NodeKind::VariableBlurView);
    uint32_t next_glass_depth = glass_depth + (is_blur_parent ? 1u : 0u);
    uint32_t glass_idx = 0;
    if (is_glass) {
        glass_idx = out_scene.push_glass_bg(make_glass_instance(n, abs_x, abs_y, glass_depth > 0, clip_id));
    } else if (n.kind == NodeKind::JfaGlassView) {
        JfaGlassInstance jg{};
        jg.x = abs_x;
        jg.y = abs_y;
        jg.w = n.frame.w;
        jg.h = n.frame.h;
        jg.u0 = n.image_u0;
        jg.v0 = n.image_v0;
        jg.u1 = n.image_u1;
        jg.v1 = n.image_v1;
        if (n.jfa_shape_kind == kJfaShapeGlyphMask) {
            // The attributes name a place in the atlas, not a picture: what is there now is what is meant.
            const GlyphEntry* mask = atlas.use_glyph_at((jg.u0 + jg.u1) * 0.5f, (jg.v0 + jg.v1) * 0.5f);
            jg.atlas_serial = mask != nullptr ? mask->serial : 0u;
        }
        jg.bevel_width = n.bevel_width;
        jg.refract_strength = n.refract_strength;
        jg.blur_lod = n.blur_lod;
        jg.rim_intensity = n.rim_intensity;
        jg.tint_r = n.glass_tint.r;
        jg.tint_g = n.glass_tint.g;
        jg.tint_b = n.glass_tint.b;
        jg.tint_a = n.glass_tint.a;
        jg.saturation = n.saturation;
        jg.edr_specular_gain = n.edr_specular_gain;
        jg.vibrancy_lift = n.vibrancy_lift;
        jg.shape_kind = n.jfa_shape_kind;
        jg.clip_id = clip_id;
        out_scene.push_jfa_glass(jg);
    } else if (n.kind == NodeKind::PolyImageView) {
        PolySpriteInstance ps{};
        ps.x = abs_x;
        ps.y = abs_y;
        ps.w = n.frame.w;
        ps.h = n.frame.h;
        ps.u0 = n.image_u0;
        ps.v0 = n.image_v0;
        ps.u1 = n.image_u1;
        ps.v1 = n.image_v1;
        ps.opacity = n.image_opacity;
        ps.radius = n.corner_radius;
        ps.squircle_n = n.squircle_n;
        ps.clip_id = clip_id;
        out_scene.push_poly_sprite(ps, n.external_texture.texture_id);
    } else if (n.kind == NodeKind::MeshGradientView) {
        MeshGradientInstance mg{};
        mg.x = abs_x;
        mg.y = abs_y;
        mg.w = n.frame.w;
        mg.h = n.frame.h;
        for (int i = 0; i < 9; ++i) {
            mg.colors[i][0] = n.mesh_colors[i].r;
            mg.colors[i][1] = n.mesh_colors[i].g;
            mg.colors[i][2] = n.mesh_colors[i].b;
            mg.colors[i][3] = n.mesh_colors[i].a;
            mg.points[i][0] = n.mesh_points[i].x;
            mg.points[i][1] = n.mesh_points[i].y;
        }
        mg.radius = n.corner_radius;
        mg.squircle_n = n.squircle_n;
        mg.time_sec = n.mesh_time;
        mg.clip_id = clip_id;
        out_scene.push_mesh_gradient(mg);
    } else if (n.kind == NodeKind::ExternalTextureView) {
        // Zero-copy External Texture (Video / Camera / WebView / MapView) in exact Z-order!
        // Any Liquid Glass node drawn AFTER this node automatically blurs & refracts this texture!
        PolySpriteInstance ps{};
        ps.x = abs_x;
        ps.y = abs_y;
        ps.w = n.frame.w;
        ps.h = n.frame.h;
        ps.u0 = n.external_texture.u0;
        ps.v0 = n.external_texture.flipped_y ? n.external_texture.v1 : n.external_texture.v0;
        ps.u1 = n.external_texture.u1;
        ps.v1 = n.external_texture.flipped_y ? n.external_texture.v0 : n.external_texture.v1;
        ps.opacity = n.external_texture.opacity;
        ps.radius = n.corner_radius;
        ps.squircle_n = n.squircle_n;
        ps.clip_id = clip_id;
        out_scene.push_poly_sprite(ps, n.external_texture.texture_id);
    } else if (n.kind == NodeKind::VariableBlurView) {
        VariableBlurInstance vb{};
        vb.x = abs_x;
        vb.y = abs_y;
        vb.w = n.frame.w;
        vb.h = n.frame.h;
        vb.grad_x0 = n.var_blur_grad_x0;
        vb.grad_y0 = n.var_blur_grad_y0;
        vb.grad_x1 = n.var_blur_grad_x1;
        vb.grad_y1 = n.var_blur_grad_y1;
        vb.tint_r = n.glass_tint.r;
        vb.tint_g = n.glass_tint.g;
        vb.tint_b = n.glass_tint.b;
        vb.tint_a = n.glass_tint.a;
        vb.max_blur_lod = n.var_blur_max_lod;
        vb.radius = n.corner_radius;
        vb.squircle_n = n.squircle_n;
        vb.clip_id = clip_id;
        out_scene.push_variable_blur(vb);
    } else if (n.background_color.a > 0.001f || n.border_width > 0.001f) {
        QuadInstance q{};
        q.x = abs_x;
        q.y = abs_y;
        q.w = n.frame.w;
        q.h = n.frame.h;
        q.radius = n.corner_radius;
        q.edge_r = n.border_color.r;
        q.edge_g = n.border_color.g;
        q.edge_b = n.border_color.b;
        q.edge_a = n.border_color.a;
        q.squircle_n = n.squircle_n;
        q.clip_id = clip_id;
        // This bridge's attributes say what a rectangle is in their values, and this is the one
        // place that reads them so: a negative `borderWidth` with a visible `borderColor` is a
        // glow that wide; with a `gradAngle` below -0.5 as well, an aura of the power that angle
        // lies past -1 by, whose ring comes from the red, green and blue of `backgroundColor`
        // (radius, centre u, centre v). A `gradAngle` above 0.5 is the diagonal gradient, and a
        // `squircleN` of 4.5 the keycap. The scene is told the result, not the encoding.
        const bool glows = n.border_width < -0.01f && n.border_color.a > 0.001f;
        if (glows) {
            q.edge_width = -n.border_width;
            if (n.grad_angle < -0.5f) {
                set_quad_mode(q, QuadMode::Aura);
                q.aura_power = std::clamp(-n.grad_angle - 1.0f, 0.0f, 1.0f);
                q.aura_burst_radius = n.background_color.r;
                q.aura_burst_u = n.background_color.g;
                q.aura_burst_v = n.background_color.b;
            } else {
                set_quad_mode(q, QuadMode::Glow);
            }
        } else {
            q.fill_r = n.background_color.r;
            q.fill_g = n.background_color.g;
            q.fill_b = n.background_color.b;
            q.fill_a = n.background_color.a;
            const Vec4 c2 = n.has_gradient ? n.background_color_end : n.background_color;
            q.fill2_r = c2.r;
            q.fill2_g = c2.g;
            q.fill2_b = c2.b;
            q.fill2_a = c2.a;
            q.edge_width = std::max(n.border_width, 0.0f);
            if (n.grad_angle > 0.5f) q.flags |= kQuadDiagonalGradientBit;
            if (std::fabs(n.squircle_n - 4.5f) < 0.05f) q.flags |= kQuadKeycapBit;
        }
        out_scene.push_quad(q);
    }

    // 3. Label text via CoreText / OS Glyph Atlas.
    if (n.kind == NodeKind::Label && !n.text.empty()) {
        atlas.draw_text(out_scene, n.text, {abs_x, abs_y, n.frame.w, n.frame.h},
                        n.text_style, out_scene.scale_factor, clip_id);
    }

    // 4. Recurse children in painter's order (co-grouping contiguous fused GlassView siblings).
    uint32_t child_clip = clip_id;
    if (n.clip_to_bounds || n.kind == NodeKind::ScrollView) {
        child_clip = out_scene.push_clip({abs_x, abs_y, n.frame.w, n.frame.h}, n.corner_radius, n.squircle_n);
    }
    float child_origin_x = abs_x - (n.kind == NodeKind::ScrollView ? n.scroll_offset_x : 0.0f);
    float child_origin_y = abs_y - (n.kind == NodeKind::ScrollView ? n.scroll_offset_y : 0.0f);
    if (n.kind == NodeKind::ScrollView && std::fabs(n.scroll_offset_y) > std::fabs(out_scene.blur_scroll_y)) {
        out_scene.blur_scroll_y = n.scroll_offset_y;
    }

    size_t ci = 0;
    while (ci < n.children.size()) {
        auto cit = nodes_.find(n.children[ci]);
        if (cit != nodes_.end() && cit->second.kind == NodeKind::GlassView && cit->second.merge_group > 0) {
            uint32_t mg = cit->second.merge_group;
            CompositorLayer mg_layer = cit->second.compositor_layer;
            size_t group_start = ci;
            while (ci < n.children.size()) {
                auto nit = nodes_.find(n.children[ci]);
                if (nit == nodes_.end() || nit->second.kind != NodeKind::GlassView ||
                    nit->second.merge_group != mg || nit->second.compositor_layer != mg_layer) {
                    break;
                }
                ci++;
            }
            const CompositorLayer saved_mg_layer = out_scene.active_layer;
            if (mg_layer != CompositorLayer::Auto) out_scene.active_layer = mg_layer;
            uint32_t first_gidx = 0;
            uint32_t gcount = static_cast<uint32_t>(ci - group_start);
            for (size_t k = group_start; k < ci; ++k) {
                const GlassNode& gn = nodes_.at(n.children[k]);
                uint32_t idx = out_scene.push_glass_bg(
                    make_glass_instance(gn, child_origin_x + gn.frame.x, child_origin_y + gn.frame.y, next_glass_depth > 0, child_clip));
                if (k == group_start) first_gidx = idx;
            }
            for (size_t k = group_start; k < ci; ++k) {
                const GlassNode& gn = nodes_.at(n.children[k]);
                float gx = child_origin_x + gn.frame.x;
                float gy = child_origin_y + gn.frame.y;
                uint32_t gclip = gn.clip_to_bounds ? out_scene.push_clip({gx, gy, gn.frame.w, gn.frame.h}) : child_clip;
                for (uint64_t gcid : gn.children) {
                    emit_node(gcid, gx, gy, gclip, next_glass_depth + 1u, out_scene, atlas);
                }
            }
            out_scene.push_glass_fg(first_gidx, gcount);
            out_scene.active_layer = saved_mg_layer;
        } else {
            emit_node(n.children[ci], child_origin_x, child_origin_y, child_clip, next_glass_depth, out_scene, atlas);
            ci++;
        }
    }

    // 5. Apple 26 Two-Layer Sandwich: emit GlassFg OVER this GlassView's interior content!
    if (is_glass) {
        out_scene.push_glass_fg(glass_idx, 1);
    }

    // 6. Native macOS NSScroller / iOS UIScrollView Pill Scrollbar Indicator with rubber-band compression!
    if (n.kind == NodeKind::ScrollView && n.frame.h > 24.0f) {
        const float max_s = compute_max_scroll_y(n);
        if (max_s > 4.0f) {
            const float track_h = n.frame.h - 12.0f;
            const float vis_ratio = std::clamp(n.frame.h / (n.frame.h + max_s), 0.05f, 0.90f);
            float thumb_h = std::max(24.0f, track_h * vis_ratio);
            const float over = std::max(0.0f, std::max(-n.scroll_offset_y, n.scroll_offset_y - max_s));
            thumb_h = std::max(12.0f, thumb_h - over * 0.35f);
            const float norm = std::clamp(n.scroll_offset_y / max_s, 0.0f, 1.0f);
            const float thumb_y = abs_y + 6.0f + norm * std::max(0.0f, track_h - thumb_h);
            const float alpha = (n.scroll_dragging || n.scroll_coasting) ? 0.62f : 0.28f;

            QuadInstance sb{};
            sb.x = abs_x + n.frame.w - 6.5f;
            sb.y = thumb_y;
            sb.w = 4.0f;
            sb.h = thumb_h;
            sb.radius = 2.0f;
            sb.fill_r = sb.fill2_r = 1.0f;
            sb.fill_g = sb.fill2_g = 1.0f;
            sb.fill_b = sb.fill2_b = 1.0f;
            sb.fill_a = sb.fill2_a = alpha;
            sb.squircle_n = 2.0f;
            sb.clip_id = child_clip;
            out_scene.push_quad(sb);
        }
    }
}

} // namespace valdi_glass
