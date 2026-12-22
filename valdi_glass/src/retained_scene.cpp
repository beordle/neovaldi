#include "valdi_glass/retained_scene.hpp"

#include <algorithm>
#include <cmath>

namespace valdi_glass {

void RetainedScene::begin_capture(float viewport_w, float viewport_h, float scale, Vec4 clear_color) {
    // Save current scroll positions/velocities so JS re-renders never jump scroll position!
    for (const auto& sc : scrolls_) {
        saved_y_[sc.key] = sc.y;
        saved_vel_[sc.key] = sc.vel_y;
    }
    base_.reset(viewport_w, viewport_h, scale, clear_color);
    shadow_scroll_.clear();
    quad_scroll_.clear();
    mono_scroll_.clear();
    poly_scroll_.clear();
    glass_scroll_.clear();
    clip_scroll_.clear();
    clip_scroll_.push_back(0); // clip 0 = full viewport (fixed)
    scroll_stack_.clear();
    scroll_stack_.push_back(0);
    scrolls_.clear();
}

uint32_t RetainedScene::begin_scroll_layer(const std::string& key, Rect viewport, float max_y) {
    uint32_t id = static_cast<uint32_t>(scrolls_.size()) + 1;
    RetainedScrollContainer sc{};
    sc.id = id;
    sc.key = key;
    sc.viewport = viewport;
    sc.max_y = std::max(0.0f, max_y);
    auto it_y = saved_y_.find(key);
    if (it_y != saved_y_.end()) {
        sc.y = std::clamp(it_y->second, 0.0f, sc.max_y);
        sc.target_y = sc.y;
    }
    auto it_v = saved_vel_.find(key);
    if (it_v != saved_vel_.end()) {
        sc.vel_y = it_v->second;
    }
    scrolls_.push_back(std::move(sc));
    scroll_stack_.push_back(id);
    return id;
}

void RetainedScene::end_scroll_layer() {
    if (scroll_stack_.size() > 1) scroll_stack_.pop_back();
}

uint32_t RetainedScene::push_clip(Rect r, float radius, float squircle_n) {
    uint32_t cid = base_.push_clip(r, radius, squircle_n);
    // Clip of the scroll container itself is fixed; clips nested inside scroll children scroll with it.
    clip_scroll_.push_back(scroll_stack_.empty() ? 0 : scroll_stack_.back());
    return cid;
}

void RetainedScene::push_shadow(const ShadowInstance& s) {
    base_.push_shadow(s);
    shadow_scroll_.push_back(scroll_stack_.empty() ? 0 : scroll_stack_.back());
}

void RetainedScene::push_quad(const QuadInstance& q) {
    base_.push_quad(q);
    quad_scroll_.push_back(scroll_stack_.empty() ? 0 : scroll_stack_.back());
}

void RetainedScene::push_mono_sprite(const MonoSpriteInstance& sp) {
    base_.push_mono_sprite(sp);
    mono_scroll_.push_back(scroll_stack_.empty() ? 0 : scroll_stack_.back());
}

void RetainedScene::push_poly_sprite(const PolySpriteInstance& sp) {
    base_.push_poly_sprite(sp);
    poly_scroll_.push_back(scroll_stack_.empty() ? 0 : scroll_stack_.back());
}

uint32_t RetainedScene::push_glass_bg(const GlassInstance& g) {
    uint32_t idx = base_.push_glass_bg(g);
    glass_scroll_.push_back(scroll_stack_.empty() ? 0 : scroll_stack_.back());
    return idx;
}

void RetainedScene::push_glass_fg(uint32_t glass_offset, uint32_t glass_count) {
    base_.push_glass_fg(glass_offset, glass_count);
}

void RetainedScene::end_capture() {
    has_retained_ = true;
}

uint32_t RetainedScene::hit_scroll_container(float x_pts, float y_pts) const {
    for (int i = static_cast<int>(scrolls_.size()) - 1; i >= 0; --i) {
        const auto& sc = scrolls_[i];
        if (x_pts >= sc.viewport.x && x_pts <= sc.viewport.x + sc.viewport.w &&
            y_pts >= sc.viewport.y && y_pts <= sc.viewport.y + sc.viewport.h) {
            return sc.id;
        }
    }
    return 0;
}

bool RetainedScene::hit_floating_glass(float x_pts, float y_pts) const {
    for (size_t i = 0; i < base_.glasses.size(); ++i) {
        if (i < glass_scroll_.size() && glass_scroll_[i] != 0) continue; // inside scroll, not floating
        const auto& g = base_.glasses[i];
        if (x_pts >= g.x - 6.0f && x_pts <= g.x + g.w + 6.0f &&
            y_pts >= g.y - 6.0f && y_pts <= g.y + g.h + 6.0f) {
            return true;
        }
    }
    return false;
}

void RetainedScene::scroll_drag_begin(uint32_t scroll_id) {
    if (scroll_id == 0 || scroll_id > scrolls_.size()) return;
    auto& sc = scrolls_[scroll_id - 1];
    sc.dragging = true;
    sc.wheel_active = false;
    sc.vel_y = 0.0f;
}

void RetainedScene::scroll_drag_delta(uint32_t scroll_id, float dy_pts, float dt_sec) {
    if (scroll_id == 0 || scroll_id > scrolls_.size()) return;
    auto& sc = scrolls_[scroll_id - 1];
    float d = dy_pts;
    // Apple c=0.55 rubber-banding when pulling past top or bottom edge
    if ((sc.y < 0.0f && d < 0.0f) || (sc.y > sc.max_y && d > 0.0f)) {
        float over = (sc.y < 0.0f) ? -sc.y : (sc.y - sc.max_y);
        float L = std::max(120.0f, sc.viewport.h);
        d *= 1.0f / (1.0f + (over * 0.55f) / (L * 0.25f));
    }
    sc.y = std::clamp(sc.y + d, -140.0f, sc.max_y + 140.0f);
    sc.target_y = sc.y;
    float inst_v = d / std::max(0.004f, dt_sec);
    sc.vel_y = sc.vel_y * 0.50f + std::clamp(inst_v, -3600.0f, 3600.0f) * 0.50f;
    saved_y_[sc.key] = sc.y;
}

void RetainedScene::scroll_drag_end(uint32_t scroll_id) {
    if (scroll_id == 0 || scroll_id > scrolls_.size()) return;
    auto& sc = scrolls_[scroll_id - 1];
    sc.dragging = false;
    if (std::fabs(sc.vel_y) < 30.0f) sc.vel_y = 0.0f;
}

void RetainedScene::scroll_wheel_delta(uint32_t scroll_id, float dy_pts) {
    if (scroll_id == 0 || scroll_id > scrolls_.size()) return;
    auto& sc = scrolls_[scroll_id - 1];
    float d = dy_pts;
    if ((sc.target_y < 0.0f && d < 0.0f) || (sc.target_y > sc.max_y && d > 0.0f)) {
        float over = (sc.target_y < 0.0f) ? -sc.target_y : (sc.target_y - sc.max_y);
        float L = std::max(120.0f, sc.viewport.h);
        d *= 1.0f / (1.0f + (over * 0.55f) / (L * 0.25f));
    }
    sc.target_y = std::clamp(sc.target_y + d, -140.0f, sc.max_y + 140.0f);
    sc.wheel_active = true;
    sc.wheel_idle_sec = 0.0f;
    sc.vel_y = 0.0f;
}

float RetainedScene::scroll_offset_at(float x_pts, float y_pts) const {
    uint32_t id = hit_scroll_container(x_pts, y_pts);
    if (id == 0 || id > scrolls_.size()) return 0.0f;
    return scrolls_[id - 1].y;
}

float RetainedScene::primary_scroll_y() const {
    float best = 0.0f;
    for (const auto& sc : scrolls_) {
        if (std::fabs(sc.y) > std::fabs(best)) best = sc.y;
    }
    return best;
}

bool RetainedScene::step_physics(float dt_sec) {
    float dt = std::clamp(dt_sec, 0.001f, 0.05f);
    bool animating = false;
    const float chase_alpha = 1.0f - std::exp(-dt / 0.016f);

    for (auto& sc : scrolls_) {
        if (sc.dragging) {
            animating = true;
            continue;
        }
        if (sc.wheel_active) {
            sc.wheel_idle_sec += dt;
            if (sc.wheel_idle_sec > 0.09f) {
                if (sc.target_y < 0.0f) {
                    sc.target_y += (0.0f - sc.target_y) * std::min(1.0f, dt * 14.0f);
                    if (std::fabs(sc.target_y) < 0.15f) sc.target_y = 0.0f;
                    else animating = true;
                } else if (sc.target_y > sc.max_y) {
                    sc.target_y += (sc.max_y - sc.target_y) * std::min(1.0f, dt * 14.0f);
                    if (std::fabs(sc.target_y - sc.max_y) < 0.15f) sc.target_y = sc.max_y;
                    else animating = true;
                }
            }
            float diff = sc.target_y - sc.y;
            if (std::fabs(diff) > 0.08f) {
                sc.y += diff * chase_alpha;
                animating = true;
            } else {
                sc.y = sc.target_y;
                if (sc.wheel_idle_sec > 0.12f && sc.y >= 0.0f && sc.y <= sc.max_y) {
                    sc.wheel_active = false;
                }
            }
        } else {
            // Touch fling: Apple 0.998/ms exponential deceleration + rubber-band spring bounce
            if (std::fabs(sc.vel_y) > 8.0f) {
                float decay = std::pow(0.998f, dt * 1000.0f);
                sc.y += sc.vel_y * dt;
                sc.vel_y *= decay;
                if (sc.y < 0.0f || sc.y > sc.max_y) {
                    sc.vel_y *= std::pow(0.985f, dt * 1000.0f); // rapid damping past edge
                }
                animating = true;
            } else {
                sc.vel_y = 0.0f;
            }

            if (sc.y < 0.0f) {
                sc.y += (0.0f - sc.y) * std::min(1.0f, dt * 14.0f);
                if (std::fabs(sc.y) < 0.15f) { sc.y = 0.0f; sc.vel_y = 0.0f; }
                else animating = true;
            } else if (sc.y > sc.max_y) {
                sc.y += (sc.max_y - sc.y) * std::min(1.0f, dt * 14.0f);
                if (std::fabs(sc.y - sc.max_y) < 0.15f) { sc.y = sc.max_y; sc.vel_y = 0.0f; }
                else animating = true;
            }
            sc.target_y = sc.y;
        }
        saved_y_[sc.key] = sc.y;
        saved_vel_[sc.key] = sc.vel_y;
    }
    return animating;
}

void RetainedScene::build_frame_scene(GlassScene& out, float pointer_x, float pointer_y) const {
    out = base_;
    out.pointer_x = pointer_x;
    out.pointer_y = pointer_y;
    out.blur_scroll_y = primary_scroll_y();

    auto offset_for = [&](uint32_t sid) -> float {
        return (sid > 0 && sid <= scrolls_.size()) ? scrolls_[sid - 1].y : 0.0f;
    };

    for (size_t i = 0; i < out.clips.size() && i < clip_scroll_.size(); ++i) {
        uint32_t sid = clip_scroll_[i];
        if (sid > 0 && sid <= scrolls_.size()) {
            const auto& sc = scrolls_[sid - 1];
            out.clips[i].y -= sc.y;
            // Intersect dynamically with the scroll container's viewport AFTER scroll translation!
            float x0 = std::max(out.clips[i].x, sc.viewport.x);
            float y0 = std::max(out.clips[i].y, sc.viewport.y);
            float x1 = std::min(out.clips[i].x + out.clips[i].w, sc.viewport.x + sc.viewport.w);
            float y1 = std::min(out.clips[i].y + out.clips[i].h, sc.viewport.y + sc.viewport.h);
            out.clips[i].x = x0;
            out.clips[i].y = y0;
            out.clips[i].w = std::max(0.0f, x1 - x0);
            out.clips[i].h = std::max(0.0f, y1 - y0);
        }
    }
    for (size_t i = 0; i < out.shadows.size() && i < shadow_scroll_.size(); ++i) {
        float sy = offset_for(shadow_scroll_[i]);
        if (sy != 0.0f) out.shadows[i].y -= sy;
    }
    for (size_t i = 0; i < out.quads.size() && i < quad_scroll_.size(); ++i) {
        float sy = offset_for(quad_scroll_[i]);
        if (sy != 0.0f) out.quads[i].y -= sy;
    }
    for (size_t i = 0; i < out.mono_sprites.size() && i < mono_scroll_.size(); ++i) {
        float sy = offset_for(mono_scroll_[i]);
        if (sy != 0.0f) out.mono_sprites[i].y -= sy;
    }
    for (size_t i = 0; i < out.poly_sprites.size() && i < poly_scroll_.size(); ++i) {
        float sy = offset_for(poly_scroll_[i]);
        if (sy != 0.0f) out.poly_sprites[i].y -= sy;
    }
    for (size_t i = 0; i < out.glasses.size() && i < glass_scroll_.size(); ++i) {
        float sy = offset_for(glass_scroll_[i]);
        if (sy != 0.0f) out.glasses[i].y -= sy;
    }
}

} // namespace valdi_glass
