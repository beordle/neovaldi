#pragma once

#include <cstdint>
#include <string>
#include <unordered_map>
#include <vector>

namespace valdi_glass {

// Production GPUI-style Cross-Platform Font Stack:
// HarfBuzz shaping + FreeType rasterization + Dual Atlas:
//   1. Monochrome R8 Glyph Atlas (2048x2048) with 4-phase horizontal subpixel caching (0 / 0.25 / 0.50 / 0.75 px)
//   2. Color BGRA8 Emoji/Icon Atlas (1024x1024)
//   + Frame-epoch LRU eviction (zero VRAM blowup on 10,000+ CJK glyphs).

struct SubpixelGlyphKey {
    uint32_t font_id = 0;
    uint32_t glyph_id = 0;
    uint16_t px_size = 0;
    uint8_t subpixel_phase = 0; // 0, 1, 2, 3 -> 0.00, 0.25, 0.50, 0.75 px
    bool operator==(const SubpixelGlyphKey& o) const {
        return font_id == o.font_id && glyph_id == o.glyph_id &&
               px_size == o.px_size && subpixel_phase == o.subpixel_phase;
    }
};

struct SubpixelGlyphKeyHash {
    size_t operator()(const SubpixelGlyphKey& k) const noexcept {
        uint64_t h = (uint64_t(k.font_id) << 40) ^ (uint64_t(k.glyph_id) << 16) ^
                     (uint64_t(k.px_size) << 2) ^ uint64_t(k.subpixel_phase);
        h ^= h >> 33; h *= 0xff51afd7ed558ccdULL; h ^= h >> 33;
        return static_cast<size_t>(h);
    }
};

struct PackedGlyph {
    uint16_t atlas_x = 0;
    uint16_t atlas_y = 0;
    uint16_t width = 0;
    uint16_t height = 0;
    int16_t bearing_x = 0;
    int16_t bearing_y = 0;
    bool is_color = false;
    uint64_t last_used_frame = 0;
};

struct ShapedGlyphQuad {
    float x = 0.0f;
    float y = 0.0f;
    float w = 0.0f;
    float h = 0.0f;
    float u0 = 0.0f, v0 = 0.0f, u1 = 0.0f, v1 = 0.0f;
    bool is_color = false;
};

class GlyphAtlasHarfBuzz {
public:
    static constexpr uint32_t kMonoSize = 2048;
    static constexpr uint32_t kColorSize = 1024;

    GlyphAtlasHarfBuzz();
    ~GlyphAtlasHarfBuzz();

    GlyphAtlasHarfBuzz(const GlyphAtlasHarfBuzz&) = delete;
    GlyphAtlasHarfBuzz& operator=(const GlyphAtlasHarfBuzz&) = delete;

    // Load a TrueType/OpenType font file (returns font_id > 0 on success, 0 on failure).
    uint32_t load_font_file(const std::string& path);

    // Advance frame epoch and trigger watermark LRU eviction before drawing a frame.
    void begin_frame();

    // Shape a UTF-8 string with HarfBuzz and rasterize/lookup individual glyphs with 4-phase subpixel X.
    std::vector<ShapedGlyphQuad> shape_and_pack(uint32_t font_id,
                                                const std::string& utf8_text,
                                                float font_size_pts,
                                                float scale_factor,
                                                float origin_x_pts,
                                                float baseline_y_pts);

    const uint8_t* mono_r8_pixels() const { return mono_pixels_.data(); }
    const uint8_t* color_bgra_pixels() const { return color_pixels_.data(); }
    size_t cached_glyph_count() const { return cache_.size(); }
    uint64_t cache_hits() const { return cache_hits_; }
    uint64_t cache_misses() const { return cache_misses_; }
    bool is_mono_dirty() const { return mono_dirty_; }
    bool is_color_dirty() const { return color_dirty_; }
    void clear_dirty() { mono_dirty_ = false; color_dirty_ = false; }

private:
    struct Impl;
    Impl* impl_ = nullptr;

    bool alloc_shelf(bool is_color, uint32_t w, uint32_t h, uint16_t& out_x, uint16_t& out_y);
    const PackedGlyph* get_or_rasterize(uint32_t font_id, uint32_t glyph_id, uint16_t px_size, uint8_t phase);

    std::vector<uint8_t> mono_pixels_;
    std::vector<uint8_t> color_pixels_;
    std::unordered_map<SubpixelGlyphKey, PackedGlyph, SubpixelGlyphKeyHash> cache_;
    uint32_t mono_cx_ = 2, mono_cy_ = 2, mono_row_h_ = 0;
    uint32_t col_cx_ = 2, col_cy_ = 2, col_row_h_ = 0;
    uint64_t frame_epoch_ = 1;
    uint64_t cache_hits_ = 0;
    uint64_t cache_misses_ = 0;
    bool mono_dirty_ = true;
    bool color_dirty_ = true;
};

} // namespace valdi_glass
