#include "valdi_glass/text_atlas.hpp"

#include <algorithm>
#include <cstring>

namespace valdi_glass {

TextAtlas::TextAtlas()
    : pixels_(size_t(kAtlasSize) * kAtlasSize, 0),
      color_pixels_(size_t(kColorAtlasSize) * kColorAtlasSize * 4, 0) {}

TextAtlas::~TextAtlas() = default;

void TextAtlas::begin_frame() {
    // Glyphs and colour sprites share one entry cache, so the two atlases are reset together:
    // resetting one alone would leave entries pointing into space the other has reused.
    if (cursor_y_ > kAtlasSize * 78 / 100 || color_cy_ > kColorAtlasSize * 78 / 100) {
        std::fill(pixels_.begin(), pixels_.end(), 0);
        std::fill(color_pixels_.begin(), color_pixels_.end(), 0);
        cache_.clear();
        cursor_x_ = 2;
        cursor_y_ = 2;
        row_h_ = 0;
        color_cx_ = 2;
        color_cy_ = 2;
        color_row_h_ = 0;
        color_dirty_ = true;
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

bool TextAtlas::allocate_color_rect(uint32_t w, uint32_t h, uint16_t& out_x, uint16_t& out_y) {
    if (w + 2 > kColorAtlasSize || h + 2 > kColorAtlasSize) return false;
    if (color_cx_ + w + 2 > kColorAtlasSize) {
        color_cx_ = 2;
        color_cy_ += color_row_h_ + 2;
        color_row_h_ = 0;
    }
    if (color_cy_ + h + 2 > kColorAtlasSize) return false;
    out_x = static_cast<uint16_t>(color_cx_);
    out_y = static_cast<uint16_t>(color_cy_);
    color_cx_ += w + 2;
    color_row_h_ = std::max(color_row_h_, h);
    return true;
}

const GlyphEntry* TextAtlas::rasterize_run_os(const std::string&, const std::string&, const TextStyle&, float) {
    return nullptr;
}

void TextAtlas::draw_text(GlassScene&, const std::string&, Rect, const TextStyle&, float, uint32_t) {}
void TextAtlas::draw_svg_icon(GlassScene&, const std::string&, Rect, Vec4, float, uint32_t) {}

} // namespace valdi_glass
