#include "valdi_glass/text_atlas.hpp"

#include <android/log.h>
#include <jni.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <functional>
#include <string>
#include <unordered_map>
#include <vector>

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

static jstring utf8_to_jstring(JNIEnv* env, const std::string& utf8) {
    // Android ART NewStringUTF requires Modified UTF-8 and aborts on 4-byte UTF-8
    // characters (e.g. emoji or supplementary CJK). Convert to UTF-16 for NewString.
    std::vector<jchar> u16;
    u16.reserve(utf8.size());
    const auto* bytes = reinterpret_cast<const uint8_t*>(utf8.data());
    const size_t n = utf8.size();
    size_t i = 0;
    while (i < n) {
        uint32_t cp = 0xFFFDu;
        uint8_t b0 = bytes[i];
        if (b0 < 0x80u) {
            cp = b0;
            i += 1;
        } else if ((b0 & 0xE0u) == 0xC0u && i + 1 < n && (bytes[i + 1] & 0xC0u) == 0x80u) {
            cp = ((b0 & 0x1Fu) << 6) | (bytes[i + 1] & 0x3Fu);
            if (cp < 0x80u) cp = 0xFFFDu;
            i += 2;
        } else if ((b0 & 0xF0u) == 0xE0u && i + 2 < n &&
                   (bytes[i + 1] & 0xC0u) == 0x80u && (bytes[i + 2] & 0xC0u) == 0x80u) {
            cp = ((b0 & 0x0Fu) << 12) | ((bytes[i + 1] & 0x3Fu) << 6) | (bytes[i + 2] & 0x3Fu);
            if (cp < 0x800u || (cp >= 0xD800u && cp <= 0xDFFFu)) cp = 0xFFFDu;
            i += 3;
        } else if ((b0 & 0xF8u) == 0xF0u && i + 3 < n &&
                   (bytes[i + 1] & 0xC0u) == 0x80u && (bytes[i + 2] & 0xC0u) == 0x80u &&
                   (bytes[i + 3] & 0xC0u) == 0x80u) {
            cp = ((b0 & 0x07u) << 18) | ((bytes[i + 1] & 0x3Fu) << 12) |
                 ((bytes[i + 2] & 0x3Fu) << 6) | (bytes[i + 3] & 0x3Fu);
            if (cp < 0x10000u || cp > 0x10FFFFu) cp = 0xFFFDu;
            i += 4;
        } else {
            i += 1;
        }
        if (cp <= 0xFFFFu) {
            u16.push_back(static_cast<jchar>(cp));
        } else {
            cp -= 0x10000u;
            u16.push_back(static_cast<jchar>(0xD800u + (cp >> 10)));
            u16.push_back(static_cast<jchar>(0xDC00u + (cp & 0x3FFu)));
        }
    }
    return env->NewString(u16.data(), static_cast<jsize>(u16.size()));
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
    jstring jtext = utf8_to_jstring(env, text);
    if (!jtext) {
        if (env->ExceptionCheck()) env->ExceptionClear();
        if (attached) g_jvm->DetachCurrentThread();
        return -1.0f;
    }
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

namespace {

// Has ValdiGlassSurfaceView draw a whole run and puts it into the atlas as one entry. Null when
// there is no view to ask, it draws nothing, or the atlas has no room.
const GlyphEntry* rasterize_run(TextAtlas& atlas, uint64_t key, const std::string& text, const TextStyle& style, float scale) {
    if (!g_jvm || !g_view_cls || !g_raster_mid || text.empty()) return nullptr;

    JNIEnv* env = nullptr;
    bool attached = false;
    if (g_jvm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) != JNI_OK) {
        if (g_jvm->AttachCurrentThread(&env, nullptr) != JNI_OK) return nullptr;
        attached = true;
    }

    jstring jtext = utf8_to_jstring(env, text);
    if (!jtext) {
        if (env->ExceptionCheck()) env->ExceptionClear();
        if (attached) g_jvm->DetachCurrentThread();
        return nullptr;
    }
    jintArray jdims = env->NewIntArray(2);
    float font_px = std::max(8.0f, style.font_size * scale);
    int max_w_px = std::max(16, static_cast<int>(std::ceil(1024.0f * scale)));
    jbyteArray jalpha = static_cast<jbyteArray>(env->CallStaticObjectMethod(
        g_view_cls, g_raster_mid, jtext, font_px, style.font_weight,
        max_w_px, style.align, style.number_of_lines, static_cast<int>(std::round(scale * 100.0f)), jdims));

    const GlyphEntry* entry = nullptr;
    if (jalpha && !env->ExceptionCheck()) {
        jint dims[2] = {0, 0};
        env->GetIntArrayRegion(jdims, 0, 2, dims);
        uint32_t bw = static_cast<uint32_t>(std::max(0, dims[0]));
        uint32_t bh = static_cast<uint32_t>(std::max(0, dims[1]));
        jsize len = env->GetArrayLength(jalpha);
        if (bw > 0 && bh > 0 && static_cast<size_t>(len) >= size_t(bw) * bh) {
            jbyte* src = env->GetByteArrayElements(jalpha, nullptr);
            entry = atlas.insert_r8_glyph(key, static_cast<int>(bw), static_cast<int>(bh), 0.0f, 0.0f, 0.0f,
                                          reinterpret_cast<const uint8_t*>(src));
            env->ReleaseByteArrayElements(jalpha, src, JNI_ABORT);
        }
    } else if (env->ExceptionCheck()) {
        env->ExceptionClear();
    }

    if (jalpha) env->DeleteLocalRef(jalpha);
    env->DeleteLocalRef(jdims);
    env->DeleteLocalRef(jtext);
    if (attached) g_jvm->DetachCurrentThread();

    return entry;
}

} // namespace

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

    const uint64_t atlas_key = hashed_key(std::hash<std::string>{}(key));
    const GlyphEntry* e = use(atlas_key);
    if (!e) e = rasterize_run(*this, atlas_key, text, style, scale);
    if (!e || e->width == 0 || e->height == 0) return;

    const float text_w = static_cast<float>(e->width) / scale;
    float draw_w = std::min(text_w, box.w > 1.0f ? box.w : text_w);
    float draw_h = static_cast<float>(e->height) / scale;
    float x = box.x;
    if (style.align == 1) x = box.x + (box.w - draw_w) * 0.5f;
    else if (style.align == 2) x = box.x + box.w - draw_w;
    float y = box.y + (box.h - draw_h) * 0.5f;

    MonoSpriteInstance sp{};
    sp.x = std::round(x * scale) / scale;
    // Keep vertical text coordinate sub-pixel continuous inside clipped ScrollViews so slow rubber-band
    // glides never step 1px out-of-phase against their parent glass cards!
    sp.y = (clip_id != 0u) ? y : (std::round(y * scale) / scale);
    sp.w = draw_w;
    sp.h = draw_h;
    set_atlas_place(sp, *e);
    // The box may be narrower than the run: what is past it is cut off, not squeezed in.
    sp.u1 = (static_cast<float>(e->atlas_x) + std::min(static_cast<float>(e->width), draw_w * scale)) / static_cast<float>(kAtlasSize);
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
