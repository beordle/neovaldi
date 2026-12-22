#include "valdi_glass/glyph_atlas_hb.hpp"

#include <ft2build.h>
#include FT_FREETYPE_H
#include <hb-ft.h>
#include <hb.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>

namespace valdi_glass {

struct FontSlot {
    FT_Face ft_face = nullptr;
    hb_font_t* hb_font = nullptr;
    uint16_t last_px_size = 0;
};

struct GlyphAtlasHarfBuzz::Impl {
    FT_Library ft_lib = nullptr;
    std::vector<FontSlot> fonts; // 1-indexed via font_id - 1
};

GlyphAtlasHarfBuzz::GlyphAtlasHarfBuzz()
    : impl_(new Impl()),
      mono_pixels_(size_t(kMonoSize) * kMonoSize, 0),
      color_pixels_(size_t(kColorSize) * kColorSize * 4, 0) {
    if (FT_Init_FreeType(&impl_->ft_lib) != 0) {
        std::fprintf(stderr, "[valdi_glass] FT_Init_FreeType failed\n");
        impl_->ft_lib = nullptr;
    }
}

GlyphAtlasHarfBuzz::~GlyphAtlasHarfBuzz() {
    if (impl_) {
        for (auto& f : impl_->fonts) {
            if (f.hb_font) hb_font_destroy(f.hb_font);
            if (f.ft_face) FT_Done_Face(f.ft_face);
        }
        if (impl_->ft_lib) FT_Done_FreeType(impl_->ft_lib);
        delete impl_;
        impl_ = nullptr;
    }
}

uint32_t GlyphAtlasHarfBuzz::load_font_file(const std::string& path) {
    if (!impl_ || !impl_->ft_lib) return 0;
    FT_Face face = nullptr;
    if (FT_New_Face(impl_->ft_lib, path.c_str(), 0, &face) != 0 || !face) {
        return 0;
    }
    FT_Set_Pixel_Sizes(face, 0, 32);
    hb_font_t* hb = hb_ft_font_create_referenced(face);
    if (!hb) {
        FT_Done_Face(face);
        return 0;
    }
    impl_->fonts.push_back({face, hb, 32});
    return static_cast<uint32_t>(impl_->fonts.size());
}

void GlyphAtlasHarfBuzz::begin_frame() {
    frame_epoch_++;
    // Watermark LRU eviction: if mono atlas > 82% full, reclaim cold glyphs cleanly between frames.
    if (mono_cy_ > (kMonoSize * 82) / 100) {
        std::fill(mono_pixels_.begin(), mono_pixels_.end(), 0);
        for (auto it = cache_.begin(); it != cache_.end(); ) {
            if (!it->second.is_color) it = cache_.erase(it);
            else ++it;
        }
        mono_cx_ = 2; mono_cy_ = 2; mono_row_h_ = 0;
        mono_dirty_ = true;
    }
    if (col_cy_ > (kColorSize * 82) / 100) {
        std::fill(color_pixels_.begin(), color_pixels_.end(), 0);
        for (auto it = cache_.begin(); it != cache_.end(); ) {
            if (it->second.is_color) it = cache_.erase(it);
            else ++it;
        }
        col_cx_ = 2; col_cy_ = 2; col_row_h_ = 0;
        color_dirty_ = true;
    }
}

bool GlyphAtlasHarfBuzz::alloc_shelf(bool is_color, uint32_t w, uint32_t h, uint16_t& out_x, uint16_t& out_y) {
    const uint32_t limit = is_color ? kColorSize : kMonoSize;
    uint32_t& cx = is_color ? col_cx_ : mono_cx_;
    uint32_t& cy = is_color ? col_cy_ : mono_cy_;
    uint32_t& rh = is_color ? col_row_h_ : mono_row_h_;
    if (w + 4 > limit || h + 4 > limit) return false;
    if (cx + w + 2 > limit) {
        cx = 2;
        cy += rh + 2;
        rh = 0;
    }
    if (cy + h + 2 > limit) return false;
    out_x = static_cast<uint16_t>(cx);
    out_y = static_cast<uint16_t>(cy);
    cx += w + 2;
    rh = std::max(rh, h);
    return true;
}

const PackedGlyph* GlyphAtlasHarfBuzz::get_or_rasterize(uint32_t font_id, uint32_t glyph_id, uint16_t px_size, uint8_t phase) {
    SubpixelGlyphKey key{font_id, glyph_id, px_size, phase};
    auto it = cache_.find(key);
    if (it != cache_.end()) {
        it->second.last_used_frame = frame_epoch_;
        cache_hits_++;
        return &it->second;
    }
    cache_misses_++;
    if (font_id == 0 || font_id > impl_->fonts.size()) return nullptr;
    FontSlot& slot = impl_->fonts[font_id - 1];
    if (slot.last_px_size != px_size) {
        FT_Set_Pixel_Sizes(slot.ft_face, 0, px_size);
        hb_ft_font_changed(slot.hb_font);
        slot.last_px_size = px_size;
    }

    // Apply 4-phase horizontal subpixel shift (0 / 0.25 / 0.50 / 0.75 px in 26.6 fixed-point)
    FT_Vector delta{static_cast<FT_Pos>(phase) * 16, 0};
    FT_Set_Transform(slot.ft_face, nullptr, &delta);
    FT_Int32 load_flags = FT_LOAD_RENDER | FT_LOAD_COLOR;
    if (FT_Load_Glyph(slot.ft_face, glyph_id, load_flags) != 0) {
        FT_Set_Transform(slot.ft_face, nullptr, nullptr);
        return nullptr;
    }
    FT_Set_Transform(slot.ft_face, nullptr, nullptr);

    const FT_GlyphSlot g = slot.ft_face->glyph;
    const FT_Bitmap& bm = g->bitmap;
    PackedGlyph entry{};
    entry.width = static_cast<uint16_t>(bm.width);
    entry.height = static_cast<uint16_t>(bm.rows);
    entry.bearing_x = static_cast<int16_t>(g->bitmap_left);
    entry.bearing_y = static_cast<int16_t>(g->bitmap_top);
    entry.is_color = (bm.pixel_mode == FT_PIXEL_MODE_BGRA);
    entry.last_used_frame = frame_epoch_;

    if (bm.width > 0 && bm.rows > 0) {
        if (!alloc_shelf(entry.is_color, bm.width, bm.rows, entry.atlas_x, entry.atlas_y)) {
            return nullptr;
        }
        if (entry.is_color) {
            for (uint32_t row = 0; row < bm.rows; ++row) {
                const uint8_t* src = bm.buffer + row * std::abs(bm.pitch);
                uint8_t* dst = color_pixels_.data() + ((size_t(entry.atlas_y + row) * kColorSize + entry.atlas_x) * 4);
                std::memcpy(dst, src, bm.width * 4);
            }
            color_dirty_ = true;
        } else {
            for (uint32_t row = 0; row < bm.rows; ++row) {
                const uint8_t* src = bm.buffer + row * std::abs(bm.pitch);
                uint8_t* dst = mono_pixels_.data() + (size_t(entry.atlas_y + row) * kMonoSize + entry.atlas_x);
                std::memcpy(dst, src, bm.width);
            }
            mono_dirty_ = true;
        }
    }

    auto [ins, _] = cache_.emplace(key, entry);
    return &ins->second;
}

std::vector<ShapedGlyphQuad> GlyphAtlasHarfBuzz::shape_and_pack(uint32_t font_id,
                                                                const std::string& utf8_text,
                                                                float font_size_pts,
                                                                float scale_factor,
                                                                float origin_x_pts,
                                                                float baseline_y_pts) {
    std::vector<ShapedGlyphQuad> out;
    if (!impl_ || font_id == 0 || font_id > impl_->fonts.size() || utf8_text.empty()) return out;

    FontSlot& slot = impl_->fonts[font_id - 1];
    uint16_t px_size = static_cast<uint16_t>(std::max(6.0f, std::round(font_size_pts * scale_factor)));
    if (slot.last_px_size != px_size) {
        FT_Set_Pixel_Sizes(slot.ft_face, 0, px_size);
        hb_ft_font_changed(slot.hb_font);
        slot.last_px_size = px_size;
    }

    hb_buffer_t* buf = hb_buffer_create();
    hb_buffer_add_utf8(buf, utf8_text.c_str(), static_cast<int>(utf8_text.size()), 0, -1);
    hb_buffer_guess_segment_properties(buf);
    hb_shape(slot.hb_font, buf, nullptr, 0);

    unsigned int count = 0;
    const hb_glyph_info_t* infos = hb_buffer_get_glyph_infos(buf, &count);
    const hb_glyph_position_t* pos = hb_buffer_get_glyph_positions(buf, &count);

    float pen_x_px = origin_x_pts * scale_factor;
    const float baseline_px = std::round(baseline_y_pts * scale_factor); // Physical-pixel Y snap!
    const float inv_scale = 1.0f / std::max(scale_factor, 1.0f);

    out.reserve(count);
    for (unsigned int i = 0; i < count; ++i) {
        float gx_px = pen_x_px + pos[i].x_offset / 64.0f;
        float gy_px = baseline_px - pos[i].y_offset / 64.0f;
        float frac = gx_px - std::floor(gx_px);
        uint8_t phase = static_cast<uint8_t>(std::clamp(static_cast<int>(std::floor(frac * 4.0f)), 0, 3));

        const PackedGlyph* pg = get_or_rasterize(font_id, infos[i].codepoint, px_size, phase);
        if (pg && pg->width > 0 && pg->height > 0) {
            const float inv_atlas = 1.0f / static_cast<float>(pg->is_color ? kColorSize : kMonoSize);
            ShapedGlyphQuad q{};
            q.x = (std::floor(gx_px) + pg->bearing_x) * inv_scale;
            q.y = (gy_px - pg->bearing_y) * inv_scale;
            q.w = pg->width * inv_scale;
            q.h = pg->height * inv_scale;
            q.u0 = pg->atlas_x * inv_atlas;
            q.v0 = pg->atlas_y * inv_atlas;
            q.u1 = (pg->atlas_x + pg->width) * inv_atlas;
            q.v1 = (pg->atlas_y + pg->height) * inv_atlas;
            q.is_color = pg->is_color;
            out.push_back(q);
        }
        pen_x_px += pos[i].x_advance / 64.0f;
    }

    hb_buffer_destroy(buf);
    return out;
}

} // namespace valdi_glass
