#include "valdi_glass/text_atlas.hpp"

#include <algorithm>
#include <cmath>

namespace valdi_glass {

// Clean-room non-Apple fallback TextAtlas (Android 10 / Linux bring-up):
// Replaceable 1:1 with Android StaticLayout JNI or FreeType without touching GlassRenderer.
TextAtlas::TextAtlas()
    : pixels_(size_t(kAtlasSize) * kAtlasSize, 0),
      color_pixels_(size_t(kColorAtlasSize) * kColorAtlasSize * 4, 0) {}
TextAtlas::~TextAtlas() = default;
void TextAtlas::begin_frame() {}
bool TextAtlas::allocate_rect(uint32_t, uint32_t, uint16_t&, uint16_t&) { return false; }
bool TextAtlas::allocate_color_rect(uint32_t, uint32_t, uint16_t&, uint16_t&) { return false; }
const GlyphEntry* TextAtlas::rasterize_run_os(const std::string&, const std::string&, const TextStyle&, float) { return nullptr; }

void TextAtlas::draw_svg_icon(GlassScene&, const std::string&, Rect, Vec4, float, uint32_t) {}

void TextAtlas::draw_text(GlassScene& scene,
                          const std::string& text,
                          Rect bounds,
                          const TextStyle& style,
                          float scale,
                          uint32_t clip_id) {
    if (text.empty()) return;
    // Emit clean placeholder advance metrics so non-Apple headless layouts verify geometry cleanly.
    float gw = style.font_size * 0.56f;
    float gh = style.font_size;
    float total_w = gw * static_cast<float>(text.size());
    float x0 = bounds.x;
    if (style.align == 1) x0 = bounds.x + (bounds.w - total_w) * 0.5f;
    else if (style.align == 2) x0 = bounds.x + bounds.w - total_w;
    float y0 = bounds.y + (bounds.h - gh) * 0.5f;

    // Pack a single 8x8 solid white tile at (0,0) once for fallback glyph quads.
    if (cursor_x_ == 0 && cursor_y_ == 0) {
        for (uint32_t y = 0; y < 8; ++y) {
            for (uint32_t x = 0; x < 8; ++x) {
                pixels_[y * size_ + x] = 220;
            }
        }
        cursor_x_ = 10;
        dirty_ = true;
    }
    float inv = 1.0f / static_cast<float>(size_);
    for (size_t i = 0; i < text.size(); ++i) {
        if (text[i] == ' ') continue;
        MonoSpriteInstance sp{};
        sp.x = x0 + static_cast<float>(i) * gw;
        sp.y = y0;
        sp.w = gw * 0.78f;
        sp.h = gh * 0.78f;
        sp.u0 = 1.0f * inv;
        sp.v0 = 1.0f * inv;
        sp.u1 = 7.0f * inv;
        sp.v1 = 7.0f * inv;
        sp.color_r = style.color.r;
        sp.color_g = style.color.g;
        sp.color_b = style.color.b;
        sp.color_a = style.color.a;
        sp.clip_id = clip_id;
        scene.push_mono_sprite(sp);
    }
    (void)scale;
}

} // namespace valdi_glass
