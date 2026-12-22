// Android 10+ (API 29+) Vulkan 1.1 + QuickJS + Unified C++ RetainedScene Host Bridge.
// Matches Snapchat Valdi / Apple CoreAnimation:
//   - QuickJS runs ONLY when app state/page/viewport changes, capturing into C++ RetainedScene.
//   - All 60/120Hz touch drag, rubber-band, 0.998 fling inertia, and GPU submission run 100% in C++
//     with 0.00 ms JS during scrolling!

#include "valdi_glass/quickjs_host.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass/retained_scene.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <android/hardware_buffer.h>
#include <android/log.h>
#include <android/native_window_jni.h>
#include <jni.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <memory>
#include <string>

#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "ValdiGlass", __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "ValdiGlass", __VA_ARGS__)

namespace valdi_glass {
void android_text_atlas_init_jni(JNIEnv* env, jclass view_class);
}

using namespace valdi_glass;

namespace {

struct AndroidGlassSession {
    ANativeWindow* window = nullptr;
    std::unique_ptr<IGlassRenderer> renderer;
    std::unique_ptr<QuickJsGalleryHost> js_host;
    TextAtlas atlas;
    RetainedScene retained;
    GlassScene scene;
    float width_pts = 390.0f;
    float height_pts = 844.0f;
    float density = 3.0f;
    float pointer_x = 0.5f;
    float pointer_y = 0.35f;
    float time_sec = 0.0f;
    bool dark_mode = false;
    bool js_dirty = true;
    bool frame_dirty = true;

    // Pure C++ touch-drag scroll state (0.00 ms JS during scroll!)
    uint32_t active_scroll_id = 0;
    float down_x = 0.0f;
    float down_y = 0.0f;
    float last_y = 0.0f;
    bool is_dragging_scroll = false;
    bool js_pointer_down_sent = false;
    std::chrono::steady_clock::time_point last_touch_time = std::chrono::steady_clock::now();

    // Real Android 10 zero-copy AHardwareBuffer ExternalTexture (Video/WebView/Map surface proof!)
    AHardwareBuffer* ext_ahb = nullptr;
    uint64_t ext_tex_id = 0;

    void init_external_hardware_buffer() {
        AHardwareBuffer_Desc desc{};
        desc.width = 256;
        desc.height = 128;
        desc.layers = 1;
        desc.format = AHARDWAREBUFFER_FORMAT_R8G8B8A8_UNORM;
        desc.usage = AHARDWAREBUFFER_USAGE_GPU_SAMPLED_IMAGE | AHARDWAREBUFFER_USAGE_CPU_WRITE_OFTEN;
        if (AHardwareBuffer_allocate(&desc, &ext_ahb) != 0 || !ext_ahb) {
            LOGE("AHardwareBuffer_allocate failed");
            return;
        }
        void* ptr = nullptr;
        if (AHardwareBuffer_lock(ext_ahb, AHARDWAREBUFFER_USAGE_CPU_WRITE_OFTEN, -1, nullptr, &ptr) == 0 && ptr) {
            AHardwareBuffer_Desc actual{};
            AHardwareBuffer_describe(ext_ahb, &actual);
            uint32_t stride = actual.stride > 0 ? actual.stride : 256;
            auto* dst = static_cast<uint8_t*>(ptr);
            for (uint32_t y = 0; y < 128; ++y) {
                float fy = static_cast<float>(y) / 127.0f;
                for (uint32_t x = 0; x < 256; ++x) {
                    float fx = static_cast<float>(x) / 255.0f;
                    uint8_t* px = dst + (y * stride + x) * 4;
                    // Vibrant sunset + cyan-magenta wave (simulates live Video/WebView ExternalTexture)
                    float wave = 0.5f + 0.5f * std::sin(fx * 10.0f + fy * 4.0f);
                    px[0] = static_cast<uint8_t>(std::clamp((0.15f + 0.80f * fx) * 255.0f, 0.0f, 255.0f));
                    px[1] = static_cast<uint8_t>(std::clamp((0.25f + 0.65f * wave) * 255.0f, 0.0f, 255.0f));
                    px[2] = static_cast<uint8_t>(std::clamp((0.92f - 0.55f * fy) * 255.0f, 0.0f, 255.0f));
                    px[3] = 255;
                }
            }
            AHardwareBuffer_unlock(ext_ahb, nullptr);
        }
        ExternalTextureDescriptor etd{};
        etd.kind = ExternalTextureKind::AndroidHardwareBuffer;
        etd.native_handle = ext_ahb;
        etd.width_px = 256;
        etd.height_px = 128;
        ext_tex_id = renderer->register_external_texture(etd);
        LOGI("Zero-copy AHardwareBuffer -> Vulkan VkImage registered! ext_tex_id=%llu",
             static_cast<unsigned long long>(ext_tex_id));
    }

    // 1-second perf telemetry
    double perf_js_ms = 0.0;
    double perf_cpp_ms = 0.0;
    double perf_gpu_ms = 0.0;
    int perf_frames = 0;
    double perf_window_sec = 0.0;

    void render_frame(float dt) {
        if (!renderer || !window || !js_host || !js_host->is_valid()) return;
        time_sec += dt;
        perf_window_sec += dt;

        double js_ms = 0.0;
        if (js_dirty || !retained.has_retained()) {
            auto tj0 = std::chrono::steady_clock::now();
            atlas.begin_frame();
            Vec4 clear = dark_mode ? Vec4{0.0f, 0.0f, 0.0f, 1.0f}
                                   : srgb_to_linear(0.95f, 0.95f, 0.97f, 1.0f);
            int status = js_host->step_and_capture(
                retained, atlas, width_pts, height_pts, density, time_sec, dt, clear, !retained.has_retained());
            auto tj1 = std::chrono::steady_clock::now();
            js_ms = std::chrono::duration<double, std::milli>(tj1 - tj0).count();
            if (status > 0) {
                frame_dirty = true;
            }
            // status == 2 means JS still has active springs; 0 or 1 means JS is now 100% idle (0.00 ms!)
            js_dirty = (status == 2);
        }

        // Step 60/120Hz C++ RetainedScene scroll & fling physics (0.00 ms JS!)
        auto tc0 = std::chrono::steady_clock::now();
        bool scroll_animating = retained.step_physics(dt);
        if (scroll_animating || frame_dirty) {
            retained.build_frame_scene(scene, pointer_x, pointer_y);
            // Composite live zero-copy AHardwareBuffer ExternalTexture PiP + Liquid Glass overlay
            // right in the top-right corner to verify real Video/WebView sandwiching on Android 10!
            if (ext_tex_id != 0 && width_pts > 280.0f) {
                float pw = 116.0f, ph = 54.0f;
                float px = width_pts - pw - 16.0f;
                float py = height_pts - ph - 104.0f;
                PolySpriteInstance ps{};
                ps.x = px; ps.y = py; ps.w = pw; ps.h = ph;
                ps.u0 = 0.0f; ps.v0 = 0.0f; ps.u1 = 1.0f; ps.v1 = 1.0f;
                ps.opacity = 1.0f; ps.radius = 18.0f; ps.squircle_n = 4.0f; ps.clip_id = 0;
                scene.push_poly_sprite(ps, ext_tex_id);

                // Floating Apple 26 Liquid Glass badge refracting the live AHardwareBuffer underneath!
                GlassInstance g{};
                g.x = px + 8.0f; g.y = py + 12.0f; g.w = pw - 16.0f; g.h = 30.0f;
                g.radius = 15.0f; g.bevel_width = 11.0f; g.refract_strength = 15.0f;
                g.blur_lod = 0.35f; // Uses crisp Mip0-only fast path (0 extra blur passes, still refracts AHB!)
                g.tint_r = 0.96f; g.tint_g = 0.98f; g.tint_b = 1.0f; g.tint_a = 0.28f;
                g.rim_intensity = 1.05f; g.saturation = 1.50f; g.squircle_n = 4.0f;
                g.inner_bevel_width = 4.0f; g.vibrancy_lift = 0.03f; g.edr_specular_gain = 1.35f;
                g.inner_shadow_strength = 0.10f; g.outer_stroke_alpha = 0.16f; g.is_nested = 0;
                uint32_t gidx = scene.push_glass_bg(g);
                TextStyle ts{};
                ts.font_size = 11.0f; ts.font_weight = 600; ts.align = 1;
                ts.color = {1.0f, 1.0f, 1.0f, 0.96f};
                atlas.draw_text(scene, "AHB Glass", {g.x, g.y, g.w, g.h}, ts, density, 0);
                scene.push_glass_fg(gidx, 1);
            }
            auto tc1 = std::chrono::steady_clock::now();
            frame_dirty = false;
            renderer->render_to_surface(scene, atlas);
            auto tg1 = std::chrono::steady_clock::now();

            perf_js_ms += js_ms;
            perf_cpp_ms += std::chrono::duration<double, std::milli>(tc1 - tc0).count();
            perf_gpu_ms += std::chrono::duration<double, std::milli>(tg1 - tc1).count();
            perf_frames++;
        }

        if (perf_window_sec >= 1.0 && perf_frames > 0) {
            LOGI("PERF: %d fps | js=%.2fms | cpp=%.2fms | gpu=%.2fms | quads=%zu sprites=%zu",
                 perf_frames, perf_js_ms / perf_frames, perf_cpp_ms / perf_frames,
                 perf_gpu_ms / perf_frames, scene.quads.size(), scene.mono_sprites.size());
            perf_js_ms = perf_cpp_ms = perf_gpu_ms = 0.0;
            perf_frames = 0;
            perf_window_sec = 0.0;
        }
    }
};

std::string jstring_to_utf8(JNIEnv* env, jstring js) {
    if (!js) return {};
    const char* c = env->GetStringUTFChars(js, nullptr);
    std::string out = c ? c : "";
    if (c) env->ReleaseStringUTFChars(js, c);
    return out;
}

} // namespace

extern "C" JNIEXPORT jlong JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeCreate(
    JNIEnv* env, jobject thiz, jobject surface, jstring j_spv_dir, jstring j_js_bundle,
    jint px_w, jint px_h, jfloat density) {
    jclass cls = env->GetObjectClass(thiz);
    android_text_atlas_init_jni(env, cls);
    env->DeleteLocalRef(cls);

    ANativeWindow* win = ANativeWindow_fromSurface(env, surface);
    if (!win) {
        LOGE("ANativeWindow_fromSurface returned null");
        return 0;
    }
    std::string spv_dir = jstring_to_utf8(env, j_spv_dir);
    std::string js_src  = jstring_to_utf8(env, j_js_bundle);

    auto* sess = new AndroidGlassSession();
    sess->window = win;
    sess->density = std::max(1.0f, density);
    sess->width_pts = static_cast<float>(px_w) / sess->density;
    sess->height_pts = static_cast<float>(px_h) / sess->density;

    sess->renderer = create_vulkan_renderer(spv_dir, win);
    if (!sess->renderer) {
        LOGE("create_vulkan_renderer failed for spv_dir=%s", spv_dir.c_str());
        ANativeWindow_release(win);
        delete sess;
        return 0;
    }

    QuickJsGalleryHost::Callbacks cb;
    cb.on_request_frame = [sess]() { sess->js_dirty = true; sess->frame_dirty = true; };
    sess->js_host = std::make_unique<QuickJsGalleryHost>(js_src, std::move(cb));
    if (!sess->js_host->is_valid()) {
        LOGE("QuickJsGalleryHost init failed: %s", sess->js_host->last_error().c_str());
        ANativeWindow_release(win);
        delete sess;
        return 0;
    }

    sess->init_external_hardware_buffer();

    LOGI("Valdi-Glass Android 10+ Vulkan 1.1 + RetainedScene + QuickJS started (%dx%d @ %.2fx)",
         px_w, px_h, density);
    return reinterpret_cast<jlong>(sess);
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeResize(
    JNIEnv*, jobject, jlong handle, jint px_w, jint px_h, jfloat density) {
    auto* sess = reinterpret_cast<AndroidGlassSession*>(handle);
    if (!sess) return;
    sess->density = std::max(1.0f, density);
    sess->width_pts = static_cast<float>(px_w) / sess->density;
    sess->height_pts = static_cast<float>(px_h) / sess->density;
    sess->retained.invalidate();
    sess->js_dirty = true;
    sess->frame_dirty = true;
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeTouch(
    JNIEnv*, jobject, jlong handle, jint action, jfloat px_x, jfloat px_y) {
    auto* sess = reinterpret_cast<AndroidGlassSession*>(handle);
    if (!sess || !sess->js_host) return;
    float pt_x = px_x / sess->density;
    float pt_y = px_y / sess->density;
    sess->pointer_x = std::clamp(pt_x / std::max(sess->width_pts, 1.0f), 0.0f, 1.0f);
    sess->pointer_y = std::clamp(pt_y / std::max(sess->height_pts, 1.0f), 0.0f, 1.0f);
    if (action == 99) return; // Gyroscope / gravity normalized global specular light update (0ms JS!)

    auto now = std::chrono::steady_clock::now();
    if (action == 0) { // ACTION_DOWN
        sess->down_x = pt_x;
        sess->down_y = pt_y;
        sess->last_y = pt_y;
        sess->last_touch_time = now;
        sess->is_dragging_scroll = false;
        sess->js_pointer_down_sent = false;
        // Exact hit-test against floating glass overlays (TabBar / floating back pill)
        // so subpages without a TabBar still scroll cleanly from the bottom edge!
        bool in_floating_bar = sess->retained.hit_floating_glass(pt_x, pt_y);
        sess->active_scroll_id = in_floating_bar ? 0 : sess->retained.hit_scroll_container(pt_x, pt_y);
        if (sess->active_scroll_id > 0) {
            sess->retained.scroll_drag_begin(sess->active_scroll_id);
        } else {
            sess->js_host->sync_scroll_y(sess->retained.primary_scroll_y());
            sess->js_host->pointer_down(pt_x, pt_y);
            sess->js_pointer_down_sent = true;
            sess->js_dirty = true;
        }
        sess->frame_dirty = true;
    } else if (action == 2) { // ACTION_MOVE
        float dy = sess->last_y - pt_y;
        float dt_touch = std::max(0.004f, std::chrono::duration<float>(now - sess->last_touch_time).count());
        sess->last_y = pt_y;
        sess->last_touch_time = now;
        float abs_dx = std::fabs(pt_x - sess->down_x);
        float abs_dy = std::fabs(pt_y - sess->down_y);
        if (!sess->js_pointer_down_sent && sess->active_scroll_id > 0) {
            if (abs_dx > 8.0f && abs_dx > abs_dy * 1.25f) {
                // Horizontal drag inside scroll (e.g. Slider / Segmented Control): hand to JS!
                sess->retained.scroll_drag_end(sess->active_scroll_id);
                sess->active_scroll_id = 0;
                sess->js_host->sync_scroll_y(sess->retained.primary_scroll_y());
                sess->js_host->pointer_down(sess->down_x, sess->down_y);
                sess->js_pointer_down_sent = true;
            } else if (abs_dy > 8.0f) {
                sess->is_dragging_scroll = true;
            }
        }
        if (sess->is_dragging_scroll) {
            // 100% pure C++ RetainedScene scroll — ZERO QuickJS calls!
            sess->retained.scroll_drag_delta(sess->active_scroll_id, dy, dt_touch);
            sess->frame_dirty = true;
        } else if (sess->js_pointer_down_sent) {
            sess->js_host->pointer_move(pt_x, pt_y);
            sess->js_dirty = true;
            sess->frame_dirty = true;
        }
    } else { // ACTION_UP / ACTION_CANCEL
        if (sess->is_dragging_scroll && sess->active_scroll_id > 0) {
            sess->retained.scroll_drag_end(sess->active_scroll_id);
            sess->frame_dirty = true;
        } else if (sess->js_pointer_down_sent) {
            sess->js_host->pointer_up(pt_x, pt_y);
            sess->js_dirty = true;
            sess->frame_dirty = true;
        } else {
            // Tap! Sync C++ scroll offset to JS and dispatch pointerDown + pointerUp once!
            sess->js_host->sync_scroll_y(sess->retained.primary_scroll_y());
            sess->js_host->pointer_down(sess->down_x, sess->down_y);
            sess->js_host->pointer_up(pt_x, pt_y);
            sess->js_dirty = true;
            sess->frame_dirty = true;
        }
        sess->is_dragging_scroll = false;
        sess->js_pointer_down_sent = false;
        sess->active_scroll_id = 0;
    }
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeImeCommit(
    JNIEnv* env, jobject, jlong handle, jstring j_text) {
    auto* sess = reinterpret_cast<AndroidGlassSession*>(handle);
    if (!sess || !sess->js_host) return;
    sess->js_host->on_commit_text(jstring_to_utf8(env, j_text));
    sess->js_dirty = true;
    sess->frame_dirty = true;
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeImeMarked(
    JNIEnv* env, jobject, jlong handle, jstring j_text) {
    auto* sess = reinterpret_cast<AndroidGlassSession*>(handle);
    if (!sess || !sess->js_host) return;
    sess->js_host->on_marked_text(jstring_to_utf8(env, j_text));
    sess->js_dirty = true;
    sess->frame_dirty = true;
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeEditCommand(
    JNIEnv* env, jobject, jlong handle, jstring j_cmd, jstring j_payload) {
    auto* sess = reinterpret_cast<AndroidGlassSession*>(handle);
    if (!sess || !sess->js_host) return;
    sess->js_host->on_edit_command(jstring_to_utf8(env, j_cmd), jstring_to_utf8(env, j_payload));
    sess->js_dirty = true;
    sess->frame_dirty = true;
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeRenderFrame(
    JNIEnv*, jobject, jlong handle, jfloat dt_sec) {
    auto* sess = reinterpret_cast<AndroidGlassSession*>(handle);
    if (!sess) return;
    sess->render_frame(std::clamp(dt_sec, 0.001f, 0.05f));
}

extern "C" JNIEXPORT void JNICALL
Java_com_valdiglass_ValdiGlassSurfaceView_nativeDestroy(
    JNIEnv*, jobject, jlong handle) {
    auto* sess = reinterpret_cast<AndroidGlassSession*>(handle);
    if (!sess) return;
    sess->js_host.reset();
    if (sess->ext_tex_id && sess->renderer) sess->renderer->unregister_external_texture(sess->ext_tex_id);
    if (sess->ext_ahb) AHardwareBuffer_release(sess->ext_ahb);
    sess->renderer.reset();
    if (sess->window) ANativeWindow_release(sess->window);
    delete sess;
}
