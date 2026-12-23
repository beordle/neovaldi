#pragma once

#include "valdi_glass/scene.hpp"

#include <cstring>
#include <cstdint>
#include <string>
#include <unordered_map>
#include <vector>

namespace valdi_glass {

struct TextStyle {
    std::string font_family = ".AppleSystemUIFont";
    float font_size = 16.0f;
    int font_weight = 400; // 400 regular, 500 medium, 600 semibold, 700 bold
    Vec4 color = {1.0f, 1.0f, 1.0f, 1.0f}; // linear RGBA
    int align = 0; // 0 = left, 1 = center, 2 = right
    int number_of_lines = 1; // 1 = single line + ellipsis, 0 = unlimited multiline wrap
};

struct GlyphEntry {
    uint16_t atlas_x = 0;
    uint16_t atlas_y = 0;
    uint16_t width = 0;
    uint16_t height = 0;
    float bearing_x = 0.0f;
    float bearing_y = 0.0f;
    float advance = 0.0f;
    float text_width_pts = 0.0f;
    float text_height_pts = 0.0f;
    bool is_color = false;
};

// Host OS text rasterizer + Dual Glyph Atlas:
//   1. Monochrome R8 Atlas (2048x2048) with 4-phase horizontal subpixel caching
//   2. Color RGBA8_sRGB Atlas (1024x1024) for Apple Color Emoji / color glyphs!
class TextAtlas {
public:
    static constexpr uint32_t kAtlasSize = 2048;
    static constexpr uint32_t kColorAtlasSize = 1024;

    TextAtlas();
    ~TextAtlas();

    // Evict stale entries at frame boundary if atlas > 78% full (never mid-frame!).
    void begin_frame();

    // Rasterize a UTF-8 text run (cached per-glyph) and emit MonoSprite / PolySprite (Color Emoji) into scene.
    void draw_text(GlassScene& scene,
                   const std::string& text,
                   Rect box,
                   const TextStyle& style,
                   float scale_factor,
                   uint32_t clip_id = 0);

    // Rasterize an SVG Data URI (data:image/svg+xml,...) into the R8 atlas and emit a tinted MonoSprite.
    void draw_svg_icon(GlassScene& scene,
                       const std::string& svg_data_uri,
                       Rect box,
                       Vec4 tint,
                       float scale_factor,
                       uint32_t clip_id = 0);

    // Raw R8 mono atlas & RGBA8_sRGB color emoji atlas buffers and dirty flags.
    const uint8_t* pixels() const { return pixels_.data(); }
    uint32_t size() const { return kAtlasSize; }
    bool is_dirty() const { return dirty_; }
    uint32_t dirty_y0() const { return dirty_y0_; }
    uint32_t dirty_y1() const { return dirty_y1_; }
    uint64_t reset_epoch() const { return reset_epoch_; }
    void clear_dirty() {
        dirty_ = false;
        dirty_y0_ = kAtlasSize;
        dirty_y1_ = 0;
    }
    void mark_dirty_rows(uint32_t y0, uint32_t h) {
        dirty_y0_ = (y0 < dirty_y0_) ? y0 : dirty_y0_;
        uint32_t y1 = y0 + h + 1u;
        if (y1 > kAtlasSize) y1 = kAtlasSize;
        dirty_y1_ = (y1 > dirty_y1_) ? y1 : dirty_y1_;
        dirty_ = true;
    }
    // Both atlases are to be uploaded whole again, as they are: for a renderer that lost its
    // textures. Nothing in the atlas moves, so cached glyph entries stay valid.
    void mark_all_dirty() {
        dirty_y0_ = 0;
        dirty_y1_ = kAtlasSize;
        dirty_ = true;
        color_dirty_ = true;
    }
    void mark_full_reset() {
        dirty_y0_ = 0;
        dirty_y1_ = kAtlasSize;
        dirty_ = true;
        fast_glyph_cache_.clear();
        ++reset_epoch_;
    }

    // Zero-JNI / Zero-Skia O(1) integer-keyed FreeType R8 glyph cache:
    const GlyphEntry* find_r8_glyph(uint64_t glyph_key) const {
        auto it = fast_glyph_cache_.find(glyph_key);
        return (it != fast_glyph_cache_.end()) ? &it->second : nullptr;
    }

    const GlyphEntry* insert_r8_glyph(uint64_t glyph_key,
                                      int w,
                                      int h,
                                      float bearing_x,
                                      float bearing_y,
                                      float advance,
                                      const uint8_t* r8_pixels) {
        GlyphEntry ge{};
        ge.bearing_x = bearing_x;
        ge.bearing_y = bearing_y;
        ge.advance = advance;
        ge.is_color = false;
        if (w > 0 && h > 0 && r8_pixels != nullptr) {
            uint16_t ax = 0, ay = 0;
            if (!allocate_rect(static_cast<uint32_t>(w), static_cast<uint32_t>(h), ax, ay)) {
                return nullptr;
            }
            ge.atlas_x = ax;
            ge.atlas_y = ay;
            ge.width = static_cast<uint16_t>(w);
            ge.height = static_cast<uint16_t>(h);
            for (int r = 0; r < h; ++r) {
                uint8_t* dst = pixels_.data() + static_cast<size_t>(ay + r) * kAtlasSize + ax;
                const uint8_t* src = r8_pixels + static_cast<size_t>(r * w);
                for (int c = 0; c < w; ++c) dst[c] = src[c];
            }
        }
        auto [it, _] = fast_glyph_cache_.emplace(glyph_key, ge);
        return &it->second;
    }

    const GlyphEntry* insert_rgba_sprite(uint64_t sprite_key,
                                         int w,
                                         int h,
                                         const uint8_t* rgba_pixels,
                                         size_t src_row_bytes) {
        if (w <= 0 || h <= 0 || rgba_pixels == nullptr) return nullptr;
        uint16_t ax = 0, ay = 0;
        if (!allocate_color_rect(static_cast<uint32_t>(w), static_cast<uint32_t>(h), ax, ay)) {
            return nullptr;
        }
        for (int r = 0; r < h; ++r) {
            uint8_t* dst = color_pixels_.data() + (static_cast<size_t>(ay + r) * kColorAtlasSize + ax) * 4u;
            const uint8_t* src = rgba_pixels + static_cast<size_t>(r) * src_row_bytes;
            std::memcpy(dst, src, static_cast<size_t>(w) * 4u);
        }
        color_dirty_ = true;
        has_color_glyphs_ = true;
        GlyphEntry ge{};
        ge.atlas_x = ax;
        ge.atlas_y = ay;
        ge.width = static_cast<uint16_t>(w);
        ge.height = static_cast<uint16_t>(h);
        ge.is_color = true;
        auto [it, _] = fast_glyph_cache_.emplace(sprite_key, ge);
        return &it->second;
    }

    const uint8_t* color_pixels() const { return color_pixels_.data(); }
    uint32_t color_size() const { return kColorAtlasSize; }
    bool is_color_dirty() const { return color_dirty_; }
    void clear_color_dirty() { color_dirty_ = false; }
    bool has_color_glyphs() const { return has_color_glyphs_; }

private:
    bool allocate_rect(uint32_t w, uint32_t h, uint16_t& out_x, uint16_t& out_y);
    bool allocate_color_rect(uint32_t w, uint32_t h, uint16_t& out_x, uint16_t& out_y);
    const GlyphEntry* rasterize_run_os(const std::string& key,
                                       const std::string& text,
                                       const TextStyle& style,
                                       float scale_factor);

    std::vector<uint8_t> pixels_;
    std::vector<uint8_t> color_pixels_;
    std::unordered_map<std::string, GlyphEntry> cache_;
    std::unordered_map<uint64_t, GlyphEntry> fast_glyph_cache_;
    uint32_t cursor_x_ = 2;
    uint32_t cursor_y_ = 2;
    uint32_t row_h_ = 0;
    uint32_t color_cx_ = 2;
    uint32_t color_cy_ = 2;
    uint32_t color_row_h_ = 0;
    bool dirty_ = true;
    uint32_t dirty_y0_ = 0;
    uint32_t dirty_y1_ = kAtlasSize;
    uint64_t reset_epoch_ = 1;
    bool color_dirty_ = false;
    bool has_color_glyphs_ = false;
};

} // namespace valdi_glass
