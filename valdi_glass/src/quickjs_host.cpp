#include "valdi_glass/quickjs_host.hpp"

#include <quickjs.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>
#include <vector>

#ifdef __ANDROID__
namespace valdi_glass {
float android_measure_text_pts(const std::string& text, float font_size_pts, int font_weight);
}
#endif

namespace valdi_glass {

namespace {

double arg_f64(JSContext* ctx, int argc, JSValueConst* argv, int idx, double def = 0.0) {
    if (idx >= argc) return def;
    double v = def;
    if (JS_ToFloat64(ctx, &v, argv[idx]) < 0 || !std::isfinite(v)) return def;
    return v;
}

int32_t arg_i32(JSContext* ctx, int argc, JSValueConst* argv, int idx, int32_t def = 0) {
    if (idx >= argc) return def;
    int32_t v = def;
    if (JS_ToInt32(ctx, &v, argv[idx]) < 0) return def;
    return v;
}

std::string arg_str(JSContext* ctx, int argc, JSValueConst* argv, int idx) {
    if (idx >= argc) return {};
    const char* s = JS_ToCString(ctx, argv[idx]);
    if (!s) return {};
    std::string out(s);
    JS_FreeCString(ctx, s);
    return out;
}

std::string format_js_exception(JSContext* ctx) {
    JSValue exc = JS_GetException(ctx);
    const char* str = JS_ToCString(ctx, exc);
    std::string msg = str ? str : "unknown JS exception";
    if (str) JS_FreeCString(ctx, str);
    JSValue stack = JS_GetPropertyStr(ctx, exc, "stack");
    if (!JS_IsUndefined(stack)) {
        const char* st = JS_ToCString(ctx, stack);
        if (st) {
            msg += "\n";
            msg += st;
            JS_FreeCString(ctx, st);
        }
    }
    JS_FreeValue(ctx, stack);
    JS_FreeValue(ctx, exc);
    return msg;
}

} // namespace

struct QuickJsGalleryHost::Impl {
    JSRuntime* rt = nullptr;
    JSContext* ctx = nullptr;
    JSValue app_obj = JS_UNDEFINED;
    bool valid = false;
    std::string last_error;
    Callbacks cb;

    GlassScene* cur_scene = nullptr;
    RetainedScene* cur_retained = nullptr;
    float cap_w = 0.0f, cap_h = 0.0f, cap_scale = 2.0f;
    float cur_time_sec = 0.0f;
    Vec4 cap_clear{0.0f, 0.0f, 0.0f, 1.0f};
    GlassScene tmp_text_scene;
    TextAtlas* cur_atlas = nullptr;
    TextAtlas measure_atlas;
    float cur_scale = 2.0f;
    std::vector<uint32_t> clip_stack;
    std::vector<Rect> clip_rect_stack;
    std::chrono::steady_clock::time_point t0 = std::chrono::steady_clock::now();

    static Impl* from_ctx(JSContext* ctx) {
        return static_cast<Impl*>(JS_GetContextOpaque(ctx));
    }

    static JSValue js_perf_now(JSContext* ctx, JSValueConst, int, JSValueConst*) {
        auto* self = from_ctx(ctx);
        auto now = std::chrono::steady_clock::now();
        double ms = std::chrono::duration<double, std::milli>(now - self->t0).count();
        return JS_NewFloat64(ctx, ms);
    }

    static JSValue js_request_frame(JSContext* ctx, JSValueConst, int, JSValueConst*) {
        auto* self = from_ctx(ctx);
        if (self->cb.on_request_frame) self->cb.on_request_frame();
        return JS_UNDEFINED;
    }

    static JSValue js_focus_ime(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (self->cb.on_focus_ime) {
            self->cb.on_focus_ime(
                arg_str(ctx, argc, argv, 0),
                arg_str(ctx, argc, argv, 1),
                static_cast<float>(arg_f64(ctx, argc, argv, 2)),
                static_cast<float>(arg_f64(ctx, argc, argv, 3)),
                static_cast<float>(arg_f64(ctx, argc, argv, 4)),
                static_cast<float>(arg_f64(ctx, argc, argv, 5)));
        }
        return JS_UNDEFINED;
    }

    static JSValue js_blur_ime(JSContext* ctx, JSValueConst, int, JSValueConst*) {
        auto* self = from_ctx(ctx);
        if (self->cb.on_blur_ime) self->cb.on_blur_ime();
        return JS_UNDEFINED;
    }

    static JSValue js_measure_text(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        std::string text = arg_str(ctx, argc, argv, 0);
        float size = static_cast<float>(arg_f64(ctx, argc, argv, 1, 15.0));
        int weight = arg_i32(ctx, argc, argv, 2, 400);
#ifdef __ANDROID__
        float exact_w = android_measure_text_pts(text, size, weight);
        if (exact_w >= 0.0f) {
            return JS_NewFloat64(ctx, std::ceil(exact_w) + 2.0f);
        }
#endif
        // Accurate cross-platform UTF-8 advance estimator (Roboto/SF/Noto CJK).
        float w = 0.0f;
        float w_scale = (weight >= 600) ? 1.05f : 1.0f;
        for (size_t i = 0; i < text.size();) {
            unsigned char c = static_cast<unsigned char>(text[i]);
            if (c < 0x80) {
                if (c == ' ' || c == 'i' || c == 'l' || c == 'I' || c == '.' || c == ',' || c == ':') {
                    w += size * 0.34f;
                } else if (c == 'm' || c == 'w' || c == 'M' || c == 'W') {
                    w += size * 0.84f;
                } else if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '#') {
                    w += size * 0.65f;
                } else {
                    w += size * 0.56f;
                }
                i += 1;
            } else if ((c & 0xE0) == 0xC0) {
                w += size * 0.64f;
                i += 2;
            } else if ((c & 0xF0) == 0xE0) {
                w += size * 1.02f; // CJK ideograph
                i += 3;
            } else {
                w += size * 1.18f; // Emoji (4-byte UTF-8)
                i += 4;
            }
        }
        return JS_NewFloat64(ctx, std::ceil(w * w_scale) + 2.0f);
    }

    static JSValue js_push_clip(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (!self->cur_scene && !self->cur_retained) return JS_UNDEFINED;
        Rect r{
            static_cast<float>(arg_f64(ctx, argc, argv, 0)),
            static_cast<float>(arg_f64(ctx, argc, argv, 1)),
            static_cast<float>(arg_f64(ctx, argc, argv, 2)),
            static_cast<float>(arg_f64(ctx, argc, argv, 3)),
        };
        float radius = static_cast<float>(arg_f64(ctx, argc, argv, 4, 0.0));
        float squircle_n = static_cast<float>(arg_f64(ctx, argc, argv, 5, 4.0));
        // When capturing into RetainedScene inside a scroll layer, do NOT pre-clamp child clips
        // against the outer viewport at scrollY=0! RetainedScene::build_frame_scene intersects
        // them dynamically against the scroll viewport AFTER translating by -scroll_y.
        bool inside_retained_scroll = (self->cur_retained && self->cur_retained->in_scroll_layer());
        if (!inside_retained_scroll && !self->clip_rect_stack.empty()) {
            const Rect& p = self->clip_rect_stack.back();
            float x0 = std::max(p.x, r.x);
            float y0 = std::max(p.y, r.y);
            float x1 = std::min(p.x + p.w, r.x + r.w);
            float y1 = std::min(p.y + p.h, r.y + r.h);
            r = {x0, y0, std::max(0.0f, x1 - x0), std::max(0.0f, y1 - y0)};
        }
        uint32_t cid = self->cur_retained
            ? self->cur_retained->push_clip(r, radius, squircle_n)
            : self->cur_scene->push_clip(r, radius, squircle_n);
        self->clip_stack.push_back(cid);
        self->clip_rect_stack.push_back(r);
        return JS_UNDEFINED;
    }

    static JSValue js_pop_clip(JSContext* ctx, JSValueConst, int, JSValueConst*) {
        auto* self = from_ctx(ctx);
        if (self->clip_stack.size() > 1) self->clip_stack.pop_back();
        if (self->clip_rect_stack.size() > 1) self->clip_rect_stack.pop_back();
        return JS_UNDEFINED;
    }

    static JSValue js_begin_capture(JSContext* ctx, JSValueConst, int, JSValueConst*) {
        auto* self = from_ctx(ctx);
        if (self->cur_retained) {
            self->cur_retained->begin_capture(self->cap_w, self->cap_h, self->cap_scale, self->cap_clear);
            self->clip_stack.clear();
            self->clip_stack.push_back(0);
            self->clip_rect_stack.clear();
            self->clip_rect_stack.push_back({0.0f, 0.0f, self->cap_w, self->cap_h});
        }
        return JS_UNDEFINED;
    }

    static JSValue js_begin_scroll_layer(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (!self->cur_retained) return JS_UNDEFINED;
        std::string key = arg_str(ctx, argc, argv, 0);
        Rect vp{
            static_cast<float>(arg_f64(ctx, argc, argv, 1)),
            static_cast<float>(arg_f64(ctx, argc, argv, 2)),
            static_cast<float>(arg_f64(ctx, argc, argv, 3)),
            static_cast<float>(arg_f64(ctx, argc, argv, 4)),
        };
        float max_y = static_cast<float>(arg_f64(ctx, argc, argv, 5, 0.0));
        self->cur_retained->begin_scroll_layer(key, vp, max_y);
        return JS_UNDEFINED;
    }

    static JSValue js_end_scroll_layer(JSContext* ctx, JSValueConst, int, JSValueConst*) {
        auto* self = from_ctx(ctx);
        if (self->cur_retained) self->cur_retained->end_scroll_layer();
        return JS_UNDEFINED;
    }

    static JSValue js_push_rect(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (!self->cur_scene && !self->cur_retained) return JS_UNDEFINED;
        QuadInstance q{};
        q.x = static_cast<float>(arg_f64(ctx, argc, argv, 0));
        q.y = static_cast<float>(arg_f64(ctx, argc, argv, 1));
        q.w = static_cast<float>(arg_f64(ctx, argc, argv, 2));
        q.h = static_cast<float>(arg_f64(ctx, argc, argv, 3));
        float cr = std::min(static_cast<float>(arg_f64(ctx, argc, argv, 4)), std::min(q.w, q.h) * 0.5f);
        float rot = argc > 20 ? static_cast<float>(arg_f64(ctx, argc, argv, 20, 0.0)) : 0.0f;
        if (std::fabs(rot) > 1e-4f) {
            q.r0 = cr; q.r1 = rot; q.r2 = 0.0f; q.r3 = 0.0f;
        } else {
            q.r0 = q.r1 = q.r2 = q.r3 = cr;
        }
        q.fill_r = static_cast<float>(arg_f64(ctx, argc, argv, 5));
        q.fill_g = static_cast<float>(arg_f64(ctx, argc, argv, 6));
        q.fill_b = static_cast<float>(arg_f64(ctx, argc, argv, 7));
        q.fill_a = static_cast<float>(arg_f64(ctx, argc, argv, 8));
        q.fill2_r = argc > 15 ? static_cast<float>(arg_f64(ctx, argc, argv, 15, q.fill_r)) : q.fill_r;
        q.fill2_g = argc > 16 ? static_cast<float>(arg_f64(ctx, argc, argv, 16, q.fill_g)) : q.fill_g;
        q.fill2_b = argc > 17 ? static_cast<float>(arg_f64(ctx, argc, argv, 17, q.fill_b)) : q.fill_b;
        q.fill2_a = argc > 18 ? static_cast<float>(arg_f64(ctx, argc, argv, 18, q.fill_a)) : q.fill_a;
        q.grad_angle = argc > 19 ? static_cast<float>(arg_f64(ctx, argc, argv, 19, 0.0)) : 0.0f;
        q.border_r = static_cast<float>(arg_f64(ctx, argc, argv, 9));
        q.border_g = static_cast<float>(arg_f64(ctx, argc, argv, 10));
        q.border_b = static_cast<float>(arg_f64(ctx, argc, argv, 11));
        q.border_a = static_cast<float>(arg_f64(ctx, argc, argv, 12));
        q.border_width = static_cast<float>(arg_f64(ctx, argc, argv, 13));
        q.squircle_n = static_cast<float>(arg_f64(ctx, argc, argv, 14, 4.0));
        q.clip_id = self->clip_stack.empty() ? 0 : self->clip_stack.back();
        if (self->cur_retained) self->cur_retained->push_quad(q);
        else self->cur_scene->push_quad(q);
        return JS_UNDEFINED;
    }

    static JSValue js_push_shadow(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (!self->cur_scene && !self->cur_retained) return JS_UNDEFINED;
        ShadowInstance s{};
        s.x = static_cast<float>(arg_f64(ctx, argc, argv, 0));
        s.y = static_cast<float>(arg_f64(ctx, argc, argv, 1));
        s.w = static_cast<float>(arg_f64(ctx, argc, argv, 2));
        s.h = static_cast<float>(arg_f64(ctx, argc, argv, 3));
        s.radius = static_cast<float>(arg_f64(ctx, argc, argv, 4));
        s.blur = static_cast<float>(arg_f64(ctx, argc, argv, 5));
        s.offset_y = static_cast<float>(arg_f64(ctx, argc, argv, 6));
        s.color_r = static_cast<float>(arg_f64(ctx, argc, argv, 7));
        s.color_g = static_cast<float>(arg_f64(ctx, argc, argv, 8));
        s.color_b = static_cast<float>(arg_f64(ctx, argc, argv, 9));
        s.color_a = static_cast<float>(arg_f64(ctx, argc, argv, 10));
        s.squircle_n = static_cast<float>(arg_f64(ctx, argc, argv, 11, 4.0));
        s.clip_id = self->clip_stack.empty() ? 0 : self->clip_stack.back();
        if (self->cur_retained) self->cur_retained->push_shadow(s);
        else self->cur_scene->push_shadow(s);
        return JS_UNDEFINED;
    }

    static JSValue js_push_text(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if ((!self->cur_scene && !self->cur_retained) || !self->cur_atlas) return JS_UNDEFINED;
        float x = static_cast<float>(arg_f64(ctx, argc, argv, 0));
        float y = static_cast<float>(arg_f64(ctx, argc, argv, 1));
        float w = static_cast<float>(arg_f64(ctx, argc, argv, 2));
        float h = static_cast<float>(arg_f64(ctx, argc, argv, 3));
        std::string text = arg_str(ctx, argc, argv, 4);
        if (text.empty()) return JS_UNDEFINED;
        TextStyle st;
        st.font_size = static_cast<float>(arg_f64(ctx, argc, argv, 5, 15.0));
        st.font_weight = arg_i32(ctx, argc, argv, 6, 400);
        st.number_of_lines = arg_i32(ctx, argc, argv, 7, 1);
        st.align = arg_i32(ctx, argc, argv, 8, 0);
        st.color = {
            static_cast<float>(arg_f64(ctx, argc, argv, 9)),
            static_cast<float>(arg_f64(ctx, argc, argv, 10)),
            static_cast<float>(arg_f64(ctx, argc, argv, 11)),
            static_cast<float>(arg_f64(ctx, argc, argv, 12)),
        };
        uint32_t cid = self->clip_stack.empty() ? 0 : self->clip_stack.back();
        uint32_t vib = arg_i32(ctx, argc, argv, 13, 0) != 0 ? 1u : 0u;
        if (self->cur_retained) {
            self->tmp_text_scene.mono_sprites.clear();
            self->tmp_text_scene.poly_sprites.clear();
            self->tmp_text_scene.batches.clear();
            self->cur_atlas->draw_text(self->tmp_text_scene, text, {x, y, w, h}, st, self->cur_scale, cid);
            for (auto& sp : self->tmp_text_scene.mono_sprites) {
                sp.vibrancy = vib;
                self->cur_retained->push_mono_sprite(sp);
            }
            for (const auto& pp : self->tmp_text_scene.poly_sprites) self->cur_retained->push_poly_sprite(pp);
        } else {
            size_t before = self->cur_scene->mono_sprites.size();
            self->cur_atlas->draw_text(*self->cur_scene, text, {x, y, w, h}, st, self->cur_scale, cid);
            for (size_t i = before; i < self->cur_scene->mono_sprites.size(); ++i) {
                self->cur_scene->mono_sprites[i].vibrancy = vib;
            }
        }
        return JS_UNDEFINED;
    }

    static JSValue js_push_svg_icon(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if ((!self->cur_scene && !self->cur_retained) || !self->cur_atlas) return JS_UNDEFINED;
        float x = static_cast<float>(arg_f64(ctx, argc, argv, 0));
        float y = static_cast<float>(arg_f64(ctx, argc, argv, 1));
        float w = static_cast<float>(arg_f64(ctx, argc, argv, 2));
        float h = static_cast<float>(arg_f64(ctx, argc, argv, 3));
        std::string src = arg_str(ctx, argc, argv, 4);
        Vec4 col{
            static_cast<float>(arg_f64(ctx, argc, argv, 5)),
            static_cast<float>(arg_f64(ctx, argc, argv, 6)),
            static_cast<float>(arg_f64(ctx, argc, argv, 7)),
            static_cast<float>(arg_f64(ctx, argc, argv, 8)),
        };
        uint32_t cid = self->clip_stack.empty() ? 0 : self->clip_stack.back();
        uint32_t vib = arg_i32(ctx, argc, argv, 9, 0) != 0 ? 1u : 0u;
        if (self->cur_retained) {
            self->tmp_text_scene.mono_sprites.clear();
            self->tmp_text_scene.poly_sprites.clear();
            self->tmp_text_scene.batches.clear();
            self->cur_atlas->draw_svg_icon(self->tmp_text_scene, src, {x, y, w, h}, col, self->cur_scale, cid);
            for (auto& sp : self->tmp_text_scene.mono_sprites) {
                sp.vibrancy = vib;
                self->cur_retained->push_mono_sprite(sp);
            }
            for (const auto& pp : self->tmp_text_scene.poly_sprites) self->cur_retained->push_poly_sprite(pp);
        } else {
            size_t before = self->cur_scene->mono_sprites.size();
            self->cur_atlas->draw_svg_icon(*self->cur_scene, src, {x, y, w, h}, col, self->cur_scale, cid);
            for (size_t i = before; i < self->cur_scene->mono_sprites.size(); ++i) {
                self->cur_scene->mono_sprites[i].vibrancy = vib;
            }
        }
        return JS_UNDEFINED;
    }

    static JSValue js_push_glass_bg(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (!self->cur_scene && !self->cur_retained) return JS_NewInt32(ctx, -1);
        GlassInstance g{};
        g.x = static_cast<float>(arg_f64(ctx, argc, argv, 0));
        g.y = static_cast<float>(arg_f64(ctx, argc, argv, 1));
        g.w = static_cast<float>(arg_f64(ctx, argc, argv, 2));
        g.h = static_cast<float>(arg_f64(ctx, argc, argv, 3));
        g.radius = static_cast<float>(arg_f64(ctx, argc, argv, 4));
        g.bevel_width = static_cast<float>(arg_f64(ctx, argc, argv, 5, 18.0));
        g.refract_strength = static_cast<float>(arg_f64(ctx, argc, argv, 6, 20.0));
        g.blur_lod = static_cast<float>(arg_f64(ctx, argc, argv, 7, 1.35));
        g.tint_r = static_cast<float>(arg_f64(ctx, argc, argv, 8));
        g.tint_g = static_cast<float>(arg_f64(ctx, argc, argv, 9));
        g.tint_b = static_cast<float>(arg_f64(ctx, argc, argv, 10));
        g.tint_a = static_cast<float>(arg_f64(ctx, argc, argv, 11));
        g.rim_intensity = static_cast<float>(arg_f64(ctx, argc, argv, 12, 1.0));
        g.saturation = static_cast<float>(arg_f64(ctx, argc, argv, 13, 1.45));
        g.vibrancy_lift = static_cast<float>(arg_f64(ctx, argc, argv, 14, 0.02));
        g.edr_specular_gain = static_cast<float>(arg_f64(ctx, argc, argv, 15, 1.45));
        g.inner_bevel_width = static_cast<float>(arg_f64(ctx, argc, argv, 16, 5.0));
        g.inner_shadow_strength = static_cast<float>(arg_f64(ctx, argc, argv, 17, 0.16));
        g.outer_stroke_alpha = static_cast<float>(arg_f64(ctx, argc, argv, 18, 0.14));
        g.is_nested = static_cast<uint32_t>(arg_i32(ctx, argc, argv, 19, 0));
        g.vel_x = static_cast<float>(arg_f64(ctx, argc, argv, 20, 0.0));
        g.vel_y = static_cast<float>(arg_f64(ctx, argc, argv, 21, 0.0));
        g.squircle_n = static_cast<float>(arg_f64(ctx, argc, argv, 22, 4.0));
        g.merge_group = static_cast<uint32_t>(std::max(0, arg_i32(ctx, argc, argv, 23, 0)));
        uint32_t idx = self->cur_retained
            ? self->cur_retained->push_glass_bg(g)
            : self->cur_scene->push_glass_bg(g);
        return JS_NewInt32(ctx, static_cast<int32_t>(idx));
    }

    static JSValue js_push_glass_fg(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (!self->cur_scene && !self->cur_retained) return JS_UNDEFINED;
        int32_t idx = arg_i32(ctx, argc, argv, 0, -1);
        int32_t count = arg_i32(ctx, argc, argv, 1, 1);
        if (idx >= 0) {
            if (self->cur_retained) {
                self->cur_retained->push_glass_fg(static_cast<uint32_t>(idx),
                                                  static_cast<uint32_t>(std::max(1, count)));
            } else {
                self->cur_scene->push_glass_fg(static_cast<uint32_t>(idx),
                                               static_cast<uint32_t>(std::max(1, count)));
            }
        }
        return JS_UNDEFINED;
    }

    static JSValue js_set_mesh_gradient(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if ((!self->cur_scene && !self->cur_retained) || argc < 2) return JS_UNDEFINED;
        MeshGradientInstance mg{};
        mg.x = 0.0f;
        mg.y = 0.0f;
        mg.w = self->cur_retained ? self->cap_w : self->cur_scene->viewport_w;
        mg.h = self->cur_retained ? self->cap_h : self->cur_scene->viewport_h;
        mg.radius = 0.0f;
        mg.squircle_n = 4.0f;
        mg.time_sec = self->cur_time_sec;
        mg.clip_id = 0;
        auto srgb_to_lin = [](float c) -> float {
            return c <= 0.04045f ? c / 12.92f : std::pow((c + 0.055f) / 1.055f, 2.4f);
        };
        for (int i = 0; i < 9; ++i) {
            JSValue hv = JS_GetPropertyUint32(ctx, argv[0], static_cast<uint32_t>(i));
            uint32_t hex = 0;
            JS_ToUint32(ctx, &hex, hv);
            JS_FreeValue(ctx, hv);
            mg.colors[i][0] = srgb_to_lin(static_cast<float>((hex >> 16) & 255u) / 255.0f);
            mg.colors[i][1] = srgb_to_lin(static_cast<float>((hex >> 8) & 255u) / 255.0f);
            mg.colors[i][2] = srgb_to_lin(static_cast<float>(hex & 255u) / 255.0f);
            mg.colors[i][3] = 1.0f;

            JSValue pv = JS_GetPropertyUint32(ctx, argv[1], static_cast<uint32_t>(i));
            JSValue px = JS_GetPropertyUint32(ctx, pv, 0);
            JSValue py = JS_GetPropertyUint32(ctx, pv, 1);
            double fx = 0.5, fy = 0.5;
            JS_ToFloat64(ctx, &fx, px);
            JS_ToFloat64(ctx, &fy, py);
            JS_FreeValue(ctx, px);
            JS_FreeValue(ctx, py);
            JS_FreeValue(ctx, pv);
            mg.points[i][0] = static_cast<float>(fx);
            mg.points[i][1] = static_cast<float>(fy);
        }
        if (self->cur_retained) self->cur_retained->push_mesh_gradient(mg);
        else self->cur_scene->push_mesh_gradient(mg);
        return JS_UNDEFINED;
    }

    static JSValue js_push_var_blur(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (!self->cur_scene && !self->cur_retained) return JS_UNDEFINED;
        VariableBlurInstance vb{};
        vb.x = static_cast<float>(arg_f64(ctx, argc, argv, 0));
        vb.y = static_cast<float>(arg_f64(ctx, argc, argv, 1));
        vb.w = static_cast<float>(arg_f64(ctx, argc, argv, 2));
        vb.h = static_cast<float>(arg_f64(ctx, argc, argv, 3));
        vb.max_blur_lod = static_cast<float>(arg_f64(ctx, argc, argv, 4, 2.0));
        vb.tint_r = static_cast<float>(arg_f64(ctx, argc, argv, 5, 0.0));
        vb.tint_g = static_cast<float>(arg_f64(ctx, argc, argv, 6, 0.0));
        vb.tint_b = static_cast<float>(arg_f64(ctx, argc, argv, 7, 0.0));
        vb.tint_a = static_cast<float>(arg_f64(ctx, argc, argv, 8, 0.0));
        vb.grad_x0 = static_cast<float>(arg_f64(ctx, argc, argv, 9, 0.0));
        vb.grad_y0 = static_cast<float>(arg_f64(ctx, argc, argv, 10, 0.0));
        vb.grad_x1 = static_cast<float>(arg_f64(ctx, argc, argv, 11, 0.0));
        vb.grad_y1 = static_cast<float>(arg_f64(ctx, argc, argv, 12, 1.0));
        vb.radius = static_cast<float>(arg_f64(ctx, argc, argv, 13, 0.0));
        vb.squircle_n = 4.0f;
        vb.clip_id = self->clip_stack.empty() ? 0 : self->clip_stack.back();
        if (self->cur_retained) self->cur_retained->push_variable_blur(vb);
        else self->cur_scene->push_variable_blur(vb);
        return JS_UNDEFINED;
    }

    static JSValue js_push_jfa_glass(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (!self->cur_scene && !self->cur_retained) return JS_UNDEFINED;
        JfaGlassInstance jg{};
        jg.x = static_cast<float>(arg_f64(ctx, argc, argv, 0));
        jg.y = static_cast<float>(arg_f64(ctx, argc, argv, 1));
        jg.w = static_cast<float>(arg_f64(ctx, argc, argv, 2));
        jg.h = static_cast<float>(arg_f64(ctx, argc, argv, 3));
        jg.bevel_width = static_cast<float>(arg_f64(ctx, argc, argv, 4, 18.0));
        jg.refract_strength = static_cast<float>(arg_f64(ctx, argc, argv, 5, 26.0));
        jg.blur_lod = static_cast<float>(arg_f64(ctx, argc, argv, 6, 0.55));
        jg.rim_intensity = static_cast<float>(arg_f64(ctx, argc, argv, 7, 1.25));
        jg.tint_r = static_cast<float>(arg_f64(ctx, argc, argv, 8, 0.95));
        jg.tint_g = static_cast<float>(arg_f64(ctx, argc, argv, 9, 0.98));
        jg.tint_b = static_cast<float>(arg_f64(ctx, argc, argv, 10, 1.0));
        jg.tint_a = static_cast<float>(arg_f64(ctx, argc, argv, 11, 0.14));
        jg.saturation = static_cast<float>(arg_f64(ctx, argc, argv, 12, 1.62));
        jg.edr_specular_gain = static_cast<float>(arg_f64(ctx, argc, argv, 13, 1.75));
        jg.vibrancy_lift = static_cast<float>(arg_f64(ctx, argc, argv, 14, 0.03));
        jg.shape_kind = 1u;
        if (self->cur_retained) self->cur_retained->push_jfa_glass(jg);
        else self->cur_scene->push_jfa_glass(jg);
        return JS_UNDEFINED;
    }

    static JSValue js_set_scroll_offset(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv) {
        auto* self = from_ctx(ctx);
        if (self->cur_scene) {
            self->cur_scene->blur_scroll_y = static_cast<float>(arg_f64(ctx, argc, argv, 0, 0.0));
        }
        return JS_UNDEFINED;
    }

    void call_method(const char* name, int argc, JSValue* argv) {
        if (!valid || JS_IsUndefined(app_obj)) return;
        JSValue fn = JS_GetPropertyStr(ctx, app_obj, name);
        if (JS_IsFunction(ctx, fn)) {
            JSValue r = JS_Call(ctx, fn, app_obj, argc, argv);
            if (JS_IsException(r)) {
                last_error = format_js_exception(ctx);
            }
            JS_FreeValue(ctx, r);
        }
        JS_FreeValue(ctx, fn);
    }
};

QuickJsGalleryHost::QuickJsGalleryHost(const std::string& js_bundle_source, Callbacks cb)
    : impl_(std::make_unique<Impl>()) {
    impl_->cb = std::move(cb);
    impl_->rt = JS_NewRuntime();
    if (!impl_->rt) {
        impl_->last_error = "JS_NewRuntime failed";
        return;
    }
    JS_SetMemoryLimit(impl_->rt, 128 * 1024 * 1024);
    JS_SetMaxStackSize(impl_->rt, 2 * 1024 * 1024);

    impl_->ctx = JS_NewContext(impl_->rt);
    if (!impl_->ctx) {
        impl_->last_error = "JS_NewContext failed";
        return;
    }
    JS_SetContextOpaque(impl_->ctx, impl_.get());

    JSValue global = JS_GetGlobalObject(impl_->ctx);

    // performance.now()
    JSValue perf = JS_NewObject(impl_->ctx);
    JS_SetPropertyStr(impl_->ctx, perf, "now",
                      JS_NewCFunction(impl_->ctx, Impl::js_perf_now, "now", 0));
    JS_SetPropertyStr(impl_->ctx, global, "performance", perf);

    // Contract A (IPlatformHost) & Contract B (ISceneSink) bindings
    auto reg = [&](const char* name, JSCFunction* fn, int argc) {
        JS_SetPropertyStr(impl_->ctx, global, name,
                          JS_NewCFunction(impl_->ctx, fn, name, argc));
    };
    reg("__vg_requestFrame",    Impl::js_request_frame,    0);
    reg("__vg_focusIme",        Impl::js_focus_ime,        6);
    reg("__vg_blurIme",         Impl::js_blur_ime,         0);
    reg("__vg_measureText",     Impl::js_measure_text,     5);
    reg("__vg_pushClip",        Impl::js_push_clip,        6);
    reg("__vg_popClip",         Impl::js_pop_clip,         0);
    reg("__vg_pushRect",        Impl::js_push_rect,        21);
    reg("__vg_pushShadow",      Impl::js_push_shadow,      12);
    reg("__vg_pushText",        Impl::js_push_text,        14);
    reg("__vg_pushSvgIcon",     Impl::js_push_svg_icon,    10);
    reg("__vg_pushGlassBg",      Impl::js_push_glass_bg,     24);
    reg("__vg_pushGlassFg",      Impl::js_push_glass_fg,     2);
    reg("__vg_pushVarBlur",      Impl::js_push_var_blur,     14);
    reg("__vg_pushJfaGlass",     Impl::js_push_jfa_glass,    15);
    reg("__vg_setMeshGradient",  Impl::js_set_mesh_gradient, 2);
    reg("__vg_setScrollOffset",  Impl::js_set_scroll_offset, 1);
    reg("__vg_beginCapture",     Impl::js_begin_capture,     0);
    reg("__vg_beginScrollLayer", Impl::js_begin_scroll_layer, 6);
    reg("__vg_endScrollLayer",   Impl::js_end_scroll_layer,  0);

    // Evaluate the unmodified Valdi TSX bundle
    JSValue eval_res = JS_Eval(impl_->ctx,
                               js_bundle_source.c_str(),
                               js_bundle_source.size(),
                               "valdi_gallery_jscore.js",
                               JS_EVAL_TYPE_GLOBAL);
    if (JS_IsException(eval_res)) {
        impl_->last_error = format_js_exception(impl_->ctx);
        JS_FreeValue(impl_->ctx, eval_res);
        JS_FreeValue(impl_->ctx, global);
        return;
    }
    JS_FreeValue(impl_->ctx, eval_res);

    impl_->app_obj = JS_GetPropertyStr(impl_->ctx, global, "__valdiGlassApp");
    JS_FreeValue(impl_->ctx, global);

    if (JS_IsObject(impl_->app_obj)) {
        impl_->valid = true;
    } else {
        impl_->last_error = "globalThis.__valdiGlassApp not found after evaluating bundle";
    }
}

QuickJsGalleryHost::~QuickJsGalleryHost() {
    if (impl_) {
        if (impl_->ctx) {
            JS_FreeValue(impl_->ctx, impl_->app_obj);
            JS_FreeContext(impl_->ctx);
        }
        if (impl_->rt) {
            JS_FreeRuntime(impl_->rt);
        }
    }
}

bool QuickJsGalleryHost::is_valid() const { return impl_ && impl_->valid; }
const std::string& QuickJsGalleryHost::last_error() const { return impl_->last_error; }

void QuickJsGalleryHost::set_page(const std::string& page, bool dark) {
    if (!is_valid()) return;
    JSValue args[2] = {
        JS_NewStringLen(impl_->ctx, page.c_str(), page.size()),
        JS_NewBool(impl_->ctx, dark ? 1 : 0),
    };
    impl_->call_method("setPage", 2, args);
    JS_FreeValue(impl_->ctx, args[0]);
    JS_FreeValue(impl_->ctx, args[1]);
}

bool QuickJsGalleryHost::step_and_emit(GlassScene& scene,
                                       TextAtlas& atlas,
                                       float width_pts,
                                       float height_pts,
                                       float scale,
                                       float time_sec,
                                       float dt_sec,
                                       bool force_emit) {
    if (!is_valid()) return false;
    impl_->cur_scene = &scene;
    impl_->cur_retained = nullptr;
    impl_->cur_atlas = &atlas;
    impl_->cur_scale = std::max(1.0f, scale);
    impl_->cur_time_sec = time_sec;
    impl_->clip_stack.clear();
    impl_->clip_stack.push_back(0);
    impl_->clip_rect_stack.clear();
    impl_->clip_rect_stack.push_back({0.0f, 0.0f, width_pts, height_pts});

    JSValue fn = JS_GetPropertyStr(impl_->ctx, impl_->app_obj, "stepAndEmit");
    JSValue args[6] = {
        JS_NewFloat64(impl_->ctx, width_pts),
        JS_NewFloat64(impl_->ctx, height_pts),
        JS_NewFloat64(impl_->ctx, scale),
        JS_NewFloat64(impl_->ctx, time_sec),
        JS_NewFloat64(impl_->ctx, dt_sec),
        JS_NewBool(impl_->ctx, force_emit ? 1 : 0),
    };
    JSValue res = JS_Call(impl_->ctx, fn, impl_->app_obj, 6, args);
    int32_t emitted = 0;
    if (JS_IsException(res)) {
        impl_->last_error = format_js_exception(impl_->ctx);
    } else {
        JS_ToInt32(impl_->ctx, &emitted, res);
    }
    for (int i = 0; i < 6; ++i) JS_FreeValue(impl_->ctx, args[i]);
    JS_FreeValue(impl_->ctx, res);
    JS_FreeValue(impl_->ctx, fn);

    impl_->cur_scene = nullptr;
    impl_->cur_retained = nullptr;
    impl_->cur_atlas = nullptr;
    return emitted != 0;
}

int QuickJsGalleryHost::step_and_capture(RetainedScene& retained,
                                         TextAtlas& atlas,
                                         float width_pts,
                                         float height_pts,
                                         float scale,
                                         float time_sec,
                                         float dt_sec,
                                         Vec4 clear_color,
                                         bool force_emit) {
    if (!is_valid()) return 0;
    // NOTE: Do NOT call retained.begin_capture() here! It is called inside __vg_beginCapture
    // ONLY when JS actually emits, so a 0-return NEVER wipes the existing RetainedScene!
    impl_->cur_scene = nullptr;
    impl_->cur_retained = &retained;
    impl_->cap_w = width_pts;
    impl_->cap_h = height_pts;
    impl_->cap_scale = std::max(1.0f, scale);
    impl_->cap_clear = clear_color;
    impl_->cur_atlas = &atlas;
    impl_->cur_scale = std::max(1.0f, scale);
    impl_->cur_time_sec = time_sec;

    JSValue fn = JS_GetPropertyStr(impl_->ctx, impl_->app_obj, "stepAndEmit");
    JSValue args[6] = {
        JS_NewFloat64(impl_->ctx, width_pts),
        JS_NewFloat64(impl_->ctx, height_pts),
        JS_NewFloat64(impl_->ctx, scale),
        JS_NewFloat64(impl_->ctx, time_sec),
        JS_NewFloat64(impl_->ctx, dt_sec),
        JS_NewBool(impl_->ctx, force_emit ? 1 : 0),
    };
    JSValue res = JS_Call(impl_->ctx, fn, impl_->app_obj, 6, args);
    int32_t status = 0;
    if (JS_IsException(res)) {
        impl_->last_error = format_js_exception(impl_->ctx);
    } else {
        JS_ToInt32(impl_->ctx, &status, res);
    }
    for (int i = 0; i < 6; ++i) JS_FreeValue(impl_->ctx, args[i]);
    JS_FreeValue(impl_->ctx, res);
    JS_FreeValue(impl_->ctx, fn);

    impl_->cur_retained = nullptr;
    impl_->cur_atlas = nullptr;
    if (status > 0) {
        retained.end_capture();
    }
    return static_cast<int>(status);
}

void QuickJsGalleryHost::sync_scroll_y(float scroll_y) {
    if (!is_valid()) return;
    JSValue a = JS_NewFloat64(impl_->ctx, scroll_y);
    impl_->call_method("syncScrollY", 1, &a);
    JS_FreeValue(impl_->ctx, a);
}

void QuickJsGalleryHost::pointer_down(float x, float y) {
    if (!is_valid()) return;
    JSValue args[2] = { JS_NewFloat64(impl_->ctx, x), JS_NewFloat64(impl_->ctx, y) };
    impl_->call_method("pointerDown", 2, args);
    JS_FreeValue(impl_->ctx, args[0]); JS_FreeValue(impl_->ctx, args[1]);
}

void QuickJsGalleryHost::pointer_move(float x, float y) {
    if (!is_valid()) return;
    JSValue args[2] = { JS_NewFloat64(impl_->ctx, x), JS_NewFloat64(impl_->ctx, y) };
    impl_->call_method("pointerMove", 2, args);
    JS_FreeValue(impl_->ctx, args[0]); JS_FreeValue(impl_->ctx, args[1]);
}

void QuickJsGalleryHost::pointer_up(float x, float y) {
    if (!is_valid()) return;
    JSValue args[2] = { JS_NewFloat64(impl_->ctx, x), JS_NewFloat64(impl_->ctx, y) };
    impl_->call_method("pointerUp", 2, args);
    JS_FreeValue(impl_->ctx, args[0]); JS_FreeValue(impl_->ctx, args[1]);
}

void QuickJsGalleryHost::wheel(float x, float y, float dy) {
    if (!is_valid()) return;
    JSValue args[3] = {
        JS_NewFloat64(impl_->ctx, x),
        JS_NewFloat64(impl_->ctx, y),
        JS_NewFloat64(impl_->ctx, dy),
    };
    impl_->call_method("wheel", 3, args);
    for (int i = 0; i < 3; ++i) JS_FreeValue(impl_->ctx, args[i]);
}

void QuickJsGalleryHost::on_marked_text(const std::string& text) {
    if (!is_valid()) return;
    JSValue a = JS_NewStringLen(impl_->ctx, text.c_str(), text.size());
    impl_->call_method("onMarkedText", 1, &a);
    JS_FreeValue(impl_->ctx, a);
}

void QuickJsGalleryHost::on_commit_text(const std::string& text) {
    if (!is_valid()) return;
    JSValue a = JS_NewStringLen(impl_->ctx, text.c_str(), text.size());
    impl_->call_method("onCommitText", 1, &a);
    JS_FreeValue(impl_->ctx, a);
}

void QuickJsGalleryHost::on_edit_command(const std::string& cmd, const std::string& payload) {
    if (!is_valid()) return;
    JSValue args[2] = {
        JS_NewStringLen(impl_->ctx, cmd.c_str(), cmd.size()),
        JS_NewStringLen(impl_->ctx, payload.c_str(), payload.size()),
    };
    impl_->call_method("onEditCommand", 2, args);
    JS_FreeValue(impl_->ctx, args[0]); JS_FreeValue(impl_->ctx, args[1]);
}

} // namespace valdi_glass
