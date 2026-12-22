#include "valdi_glass/text_atlas.hpp"

#include <android/log.h>
#include <jni.h>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <string>
#include <unordered_map>

#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "ValdiGlassText", __VA_ARGS__)

namespace valdi_glass {

namespace {
JavaVM* g_jvm = nullptr;
jclass g_view_cls = nullptr;
jmethodID g_raster_mid = nullptr;
jmethodID g_measure_mid = nullptr;
std::unordered_map<std::string, float> g_measure_cache;
} // namespace

void android_text_atlas_init_jni(JNIEnv* env, jclass view_class) {
    if (!env) return;
    if (!g_jvm) env->GetJavaVM(&g_jvm);
    if (!g_view_cls && view_class) {
        g_view_cls = static_cast<jclass>(env->NewGlobalRef(view_class));
        g_raster_mid = env->GetStaticMethodID(
            g_view_cls,
            "rasterizeTextAlpha",
            "(Ljava/lang/String;FIIIII[I)[B");
        if (!g_raster_mid) {
            LOGE("Failed to find ValdiGlassSurfaceView.rasterizeTextAlpha");
            env->ExceptionClear();
        }
        g_measure_mid = env->GetStaticMethodID(
            g_view_cls,
            "measureTextWidth",
            "(Ljava/lang/String;FI)F");
        if (!g_measure_mid) {
            LOGE("Failed to find ValdiGlassSurfaceView.measureTextWidth");
            env->ExceptionClear();
        }
    }
}

float android_measure_text_pts(const std::string& text, float font_size_pts, int font_weight) {
    if (text.empty() || !g_jvm || !g_view_cls || !g_measure_mid) return -1.0f;
    std::string key = text;
    key.push_back('|');
    key += std::to_string(static_cast<int>(std::round(font_size_pts * 10.0f)));
    key.push_back('|');
    key += std::to_string(font_weight);
    auto it = g_measure_cache.find(key);
    if (it != g_measure_cache.end()) return it->second;

    JNIEnv* env = nullptr;
    bool attached = false;
    if (g_jvm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) != JNI_OK) {
        if (g_jvm->AttachCurrentThread(&env, nullptr) != JNI_OK) return -1.0f;
        attached = true;
    }
    jstring jtext = env->NewStringUTF(text.c_str());
    float w = env->CallStaticFloatMethod(g_view_cls, g_measure_mid, jtext, font_size_pts, font_weight);
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
        w = -1.0f;
    }
    env->DeleteLocalRef(jtext);
    if (attached) g_jvm->DetachCurrentThread();
    if (w >= 0.0f) {
        if (g_measure_cache.size() > 2048) g_measure_cache.clear();
        g_measure_cache[key] = w;
    }
    return w;
}

TextAtlas::TextAtlas()
    : pixels_(size_t(kAtlasSize) * kAtlasSize, 0),
      color_pixels_(size_t(kColorAtlasSize) * kColorAtlasSize * 4, 0) {}

TextAtlas::~TextAtlas() = default;

void TextAtlas::begin_frame() {
    if (cursor_y_ > kAtlasSize * 78 / 100) {
        std::fill(pixels_.begin(), pixels_.end(), 0);
        cache_.clear();
        cursor_x_ = 2;
        cursor_y_ = 2;
        row_h_ = 0;
        mark_full_reset();
    }
}

bool TextAtlas::allocate_rect(uint32_t w, uint32_t h, uint16_t& out_x, uint16_t& out_y) {
    if (w + 2 > kAtlasSize || h + 2 > kAtlasSize) return false;
    if (cursor_x_ + w + 2 > kAtlasSize) {
        cursor_x_ = 2;
        cursor_y_ += row_h_ + 2;
        row_h_ = 0;
    }
    if (cursor_y_ + h + 2 > kAtlasSize) return false;
    out_x = static_cast<uint16_t>(cursor_x_);
    out_y = static_cast<uint16_t>(cursor_y_);
    cursor_x_ += w + 2;
    row_h_ = std::max(row_h_, h);
    mark_dirty_rows(out_y, h);
    return true;
}

bool TextAtlas::allocate_color_rect(uint32_t, uint32_t, uint16_t&, uint16_t&) { return false; }

const GlyphEntry* TextAtlas::rasterize_run_os(const std::string& cache_key,
                                              const std::string& text,
                                              const TextStyle& style,
                                              float scale) {
    if (!g_jvm || !g_view_cls || !g_raster_mid || text.empty()) return nullptr;

    JNIEnv* env = nullptr;
    bool attached = false;
    if (g_jvm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) != JNI_OK) {
        if (g_jvm->AttachCurrentThread(&env, nullptr) != JNI_OK) return nullptr;
        attached = true;
    }

    jstring jtext = env->NewStringUTF(text.c_str());
    jintArray jdims = env->NewIntArray(2);
    float font_px = std::max(8.0f, style.font_size * scale);
    int max_w_px = std::max(16, static_cast<int>(std::ceil(1024.0f * scale)));
    jbyteArray jalpha = static_cast<jbyteArray>(env->CallStaticObjectMethod(
        g_view_cls, g_raster_mid, jtext, font_px, style.font_weight,
        max_w_px, style.align, style.number_of_lines, static_cast<int>(std::round(scale * 100.0f)), jdims));

    GlyphEntry entry{};
    bool ok = false;
    if (jalpha && !env->ExceptionCheck()) {
        jint dims[2] = {0, 0};
        env->GetIntArrayRegion(jdims, 0, 2, dims);
        uint32_t bw = static_cast<uint32_t>(std::max(0, dims[0]));
        uint32_t bh = static_cast<uint32_t>(std::max(0, dims[1]));
        jsize len = env->GetArrayLength(jalpha);
        if (bw > 0 && bh > 0 && static_cast<size_t>(len) >= size_t(bw) * bh) {
            uint16_t ax = 0, ay = 0;
            if (allocate_rect(bw, bh, ax, ay)) {
                jbyte* src = env->GetByteArrayElements(jalpha, nullptr);
                for (uint32_t row = 0; row < bh; ++row) {
                    std::memcpy(&pixels_[size_t(ay + row) * kAtlasSize + ax],
                                src + size_t(row) * bw, bw);
                }
                env->ReleaseByteArrayElements(jalpha, src, JNI_ABORT);
                entry.atlas_x = ax;
                entry.atlas_y = ay;
                entry.width = static_cast<uint16_t>(bw);
                entry.height = static_cast<uint16_t>(bh);
                entry.text_width_pts = static_cast<float>(bw) / scale;
                entry.text_height_pts = static_cast<float>(bh) / scale;
                dirty_ = true;
                ok = true;
            }
        }
    } else if (env->ExceptionCheck()) {
        env->ExceptionClear();
    }

    if (jalpha) env->DeleteLocalRef(jalpha);
    env->DeleteLocalRef(jdims);
    env->DeleteLocalRef(jtext);
    if (attached) g_jvm->DetachCurrentThread();

    if (!ok) return nullptr;
    auto [it, _] = cache_.emplace(cache_key, entry);
    return &it->second;
}

void TextAtlas::draw_text(GlassScene& scene,
                          const std::string& text,
                          Rect box,
                          const TextStyle& style,
                          float scale,
                          uint32_t clip_id) {
    if (text.empty()) return;
    scale = std::max(1.0f, scale);
    // Single-line labels rasterize identically regardless of box.w (clipped cleanly at draw time),
    // avoiding duplicate atlas entries & avoiding 7x temporary std::to_string heap allocations per label!
    const int w_bucket = (style.number_of_lines == 1) ? 0 : static_cast<int>(std::round(box.w));
    char suffix[80];
    int s_len = std::snprintf(suffix, sizeof(suffix), "|%d|%d|%d|%d|%d|%d",
                              static_cast<int>(std::round(style.font_size * 10.0f)),
                              style.font_weight,
                              style.number_of_lines,
                              style.align,
                              w_bucket,
                              static_cast<int>(std::round(scale * 100.0f)));
    std::string key;
    key.reserve(text.size() + static_cast<size_t>(std::max(0, s_len)));
    key.append(text);
    if (s_len > 0) key.append(suffix, static_cast<size_t>(s_len));

    const GlyphEntry* e = nullptr;
    auto it = cache_.find(key);
    if (it != cache_.end()) {
        e = &it->second;
    } else {
        // Pass exact box width through JNI by encoding into style temporarily if multiline
        e = rasterize_run_os(key, text, style, scale);
    }
    if (!e || e->width == 0 || e->height == 0) return;

    float draw_w = std::min(e->text_width_pts, box.w > 1.0f ? box.w : e->text_width_pts);
    float draw_h = e->text_height_pts;
    float x = box.x;
    if (style.align == 1) x = box.x + (box.w - draw_w) * 0.5f;
    else if (style.align == 2) x = box.x + box.w - draw_w;
    float y = box.y + (box.h - draw_h) * 0.5f;

    float inv = 1.0f / static_cast<float>(kAtlasSize);
    float u1 = (e->atlas_x + std::min(static_cast<float>(e->width), draw_w * scale)) * inv;

    MonoSpriteInstance sp{};
    sp.x = std::round(x * scale) / scale;
    // Keep vertical text coordinate sub-pixel continuous inside clipped ScrollViews so slow rubber-band
    // glides never step 1px out-of-phase against their parent glass cards!
    sp.y = (clip_id != 0u) ? y : (std::round(y * scale) / scale);
    sp.w = draw_w;
    sp.h = draw_h;
    sp.u0 = e->atlas_x * inv;
    sp.v0 = e->atlas_y * inv;
    sp.u1 = u1;
    sp.v1 = (e->atlas_y + e->height) * inv;
    sp.color_r = style.color.r;
    sp.color_g = style.color.g;
    sp.color_b = style.color.b;
    sp.color_a = style.color.a;
    sp.clip_id = clip_id;
    scene.push_mono_sprite(sp);
}

void TextAtlas::draw_svg_icon(GlassScene& scene,
                              const std::string& svg_data_uri,
                              Rect box,
                              Vec4 tint,
                              float scale,
                              uint32_t clip_id) {
    // Clean geometric glyph fallback for SF-style SVG icons on Android without external SVG parser
    (void)svg_data_uri;
    TextStyle st;
    st.font_size = std::max(10.0f, std::min(box.w, box.h) * 0.78f);
    st.font_weight = 600;
    st.color = tint;
    st.align = 1;
    std::string sym = "•";
    if (svg_data_uri.find("M12 2L14") != std::string::npos || svg_data_uri.find("spark") != std::string::npos) sym = "✦";
    else if (svg_data_uri.find("M12 5v14") != std::string::npos) sym = "+";
    else if (svg_data_uri.find("M3 10.5") != std::string::npos || svg_data_uri.find("home") != std::string::npos) sym = "⌂";
    else if (svg_data_uri.find("M4 6h16") != std::string::npos) sym = "≡";
    else if (svg_data_uri.find("M2 6") != std::string::npos || svg_data_uri.find("mail") != std::string::npos) sym = "✉";
    else if (svg_data_uri.find("circle") != std::string::npos) sym = "◎";
    draw_text(scene, sym, box, st, scale, clip_id);
}

} // namespace valdi_glass
