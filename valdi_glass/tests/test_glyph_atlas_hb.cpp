#include "valdi_glass/glyph_atlas_hb.hpp"

#include <cassert>
#include <cstdio>
#include <string>
#include <vector>

using namespace valdi_glass;

int main() {
    GlyphAtlasHarfBuzz atlas;
    // Try common macOS / Linux system fonts
    const std::vector<std::string> candidates = {
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/System/Library/Fonts/SFNS.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    };
    uint32_t font_id = 0;
    std::string loaded_path;
    for (const auto& p : candidates) {
        font_id = atlas.load_font_file(p);
        if (font_id > 0) {
            loaded_path = p;
            break;
        }
    }
    assert(font_id > 0 && "Failed to load any system font for HarfBuzz+FreeType test");

    // Pass 1: Shape + rasterize with 4-phase subpixel X
    auto quads1 = atlas.shape_and_pack(font_id, "Valdi-Glass 120Hz Liquid", 16.0f, 2.0f, 10.12f, 32.0f);
    assert(quads1.size() >= 18);
    assert(atlas.is_mono_dirty());
    atlas.clear_dirty();

    // Pass 2: Re-shape identical text -> should hit 4-phase subpixel glyph cache!
    uint64_t misses_before = atlas.cache_misses();
    atlas.begin_frame();
    auto quads2 = atlas.shape_and_pack(font_id, "Valdi-Glass 120Hz Liquid", 16.0f, 2.0f, 10.12f, 32.0f);
    assert(quads2.size() == quads1.size());
    assert(atlas.cache_misses() == misses_before);
    assert(atlas.cache_hits() >= quads2.size());

    // Verify non-zero R8 rasterized coverage in the monochrome atlas
    uint64_t nonzero_px = 0;
    const uint8_t* mono = atlas.mono_r8_pixels();
    for (size_t i = 0; i < size_t(GlyphAtlasHarfBuzz::kMonoSize) * GlyphAtlasHarfBuzz::kMonoSize; ++i) {
        if (mono[i] > 0) nonzero_px++;
    }
    assert(nonzero_px > 500);

    std::printf("[PASS] HarfBuzz+FreeType Dual Atlas: font=%s, shaped_quads=%zu, cached_glyphs=%zu, hits=%llu, nonzero_r8_px=%llu\n",
                loaded_path.c_str(), quads1.size(), atlas.cached_glyph_count(),
                static_cast<unsigned long long>(atlas.cache_hits()),
                static_cast<unsigned long long>(nonzero_px));
    return 0;
}
