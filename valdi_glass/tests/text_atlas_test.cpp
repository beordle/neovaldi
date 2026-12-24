#include "valdi_glass/text_atlas.hpp"

#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <map>
#include <vector>

namespace valdi_glass {
namespace {

const uint8_t* maskPixel(const TextAtlas& atlas, uint32_t x, uint32_t y) {
    return atlas.pixels() + size_t(y) * TextAtlas::kAtlasSize + x;
}

const uint8_t* colorPixel(const TextAtlas& atlas, uint32_t x, uint32_t y) {
    return atlas.color_pixels() + (size_t(y) * TextAtlas::kColorAtlasSize + x) * 4u;
}

const GlyphEntry* putMask(TextAtlas& atlas, uint64_t key, int w, int h, uint8_t value = 200) {
    const std::vector<uint8_t> px(size_t(w) * h, value);
    return atlas.insert_r8_glyph(key, w, h, 0, 0, 0, px.data());
}

const GlyphEntry* putImage(TextAtlas& atlas, uint32_t image, int w, int h, uint8_t value = 200) {
    const std::vector<uint8_t> px(size_t(w) * h * 4u, value);
    return atlas.insert_rgba_sprite(TextAtlas::image_key(image), w, h, px.data(), size_t(w) * 4u);
}

// ---------------------------------------------------------------------------------------------
// Entries
// ---------------------------------------------------------------------------------------------

TEST(TextAtlas, AnEntryStaysWhereItIsAndIsNotUploadedAgain) {
    TextAtlas atlas;
    const GlyphEntry first = *putMask(atlas, 1, 20, 30);
    EXPECT_EQ(first.width, 20);
    EXPECT_EQ(first.height, 30);
    EXPECT_NE(first.serial, 0u);
    EXPECT_EQ(*maskPixel(atlas, first.atlas_x, first.atlas_y), 200);
    EXPECT_EQ(*maskPixel(atlas, first.atlas_x + 19u, first.atlas_y + 29u), 200);
    EXPECT_EQ(*maskPixel(atlas, first.atlas_x + 20u, first.atlas_y), 0);
    atlas.clear_dirty();

    for (int frame = 0; frame < 10; ++frame) {
        atlas.begin_frame();
        const GlyphEntry* again = atlas.use(1);
        ASSERT_NE(again, nullptr);
        EXPECT_EQ(again->serial, first.serial);
        EXPECT_EQ(again->atlas_x, first.atlas_x);
        // Put in under a key that is there already, it is the one that is there.
        EXPECT_EQ(putMask(atlas, 1, 20, 30), again);
    }
    EXPECT_FALSE(atlas.is_dirty());
    EXPECT_EQ(atlas.use(2), nullptr);
}

TEST(TextAtlas, OnlyTheRowsWrittenAreUploaded) {
    TextAtlas atlas;
    EXPECT_EQ(atlas.dirty_rows().y1, TextAtlas::kAtlasSize); // The whole of it the first time.
    EXPECT_FALSE(atlas.is_color_dirty());
    atlas.clear_dirty();
    const GlyphEntry* glyph = putMask(atlas, 1, 20, 30);
    EXPECT_LE(atlas.dirty_rows().y0, glyph->atlas_y);
    EXPECT_GE(atlas.dirty_rows().y1, glyph->atlas_y + 30u);
    EXPECT_LT(atlas.dirty_rows().y1 - atlas.dirty_rows().y0, 48u);
    putImage(atlas, 1, 40, 50);
    EXPECT_EQ(atlas.color_dirty_rows().y0, 0u); // And the colour texture with its first picture.
    EXPECT_EQ(atlas.color_dirty_rows().y1, TextAtlas::kColorAtlasSize);
    atlas.clear_color_dirty();
    const GlyphEntry* image = putImage(atlas, 2, 40, 90);
    EXPECT_LE(atlas.color_dirty_rows().y0, image->atlas_y);
    EXPECT_GE(atlas.color_dirty_rows().y1, image->atlas_y + 90u);
    EXPECT_LT(atlas.color_dirty_rows().y1 - atlas.color_dirty_rows().y0, 120u);
}

TEST(TextAtlas, ALostTextureIsUploadedWholeAndNothingMoves) {
    TextAtlas atlas;
    const GlyphEntry before = *putMask(atlas, 1, 20, 30);
    const uint64_t epoch = atlas.eviction_epoch();
    atlas.clear_dirty();
    atlas.mark_all_dirty();
    EXPECT_EQ(atlas.dirty_rows().y0, 0u);
    EXPECT_EQ(atlas.dirty_rows().y1, TextAtlas::kAtlasSize);
    EXPECT_EQ(atlas.eviction_epoch(), epoch);
    EXPECT_EQ(atlas.use(1)->serial, before.serial);
}

TEST(TextAtlas, TheGlyphAtAPlaceIsFoundThereAndNowhereElse) {
    TextAtlas atlas;
    const GlyphEntry* a = putMask(atlas, 1, 20, 30);
    const GlyphEntry* b = putMask(atlas, 2, 20, 30);
    const auto at = [&](const GlyphEntry& e, float x, float y) {
        return atlas.use_glyph_at((e.atlas_x + x) / TextAtlas::kAtlasSize, (e.atlas_y + y) / TextAtlas::kAtlasSize);
    };
    EXPECT_EQ(at(*a, 10.0f, 15.0f), a);
    EXPECT_EQ(at(*b, 10.0f, 15.0f), b);
    EXPECT_EQ(at(*a, 20.5f, 15.0f), nullptr);
    EXPECT_EQ(atlas.use_glyph_at(0.9f, 0.9f), nullptr);
    EXPECT_EQ(atlas.use_glyph_at(-1.0f, std::nanf("")), nullptr);
}

TEST(TextAtlas, AnInstanceStatesThePlaceAndWhoIsThere) {
    TextAtlas atlas;
    const GlyphEntry* image = putImage(atlas, 1, 64, 32);
    PolySpriteInstance ps{};
    set_atlas_place(ps, *image);
    EXPECT_FLOAT_EQ(ps.u0 * TextAtlas::kColorAtlasSize, image->atlas_x);
    EXPECT_FLOAT_EQ((ps.u1 - ps.u0) * TextAtlas::kColorAtlasSize, 64.0f);
    EXPECT_FLOAT_EQ((ps.v1 - ps.v0) * TextAtlas::kColorAtlasSize, 32.0f);
    EXPECT_EQ(ps.atlas_serial, image->serial);

    // Another picture in the place: the scene is another scene.
    GlassScene scene;
    scene.push_poly_sprite(ps);
    const uint64_t before = scene.content_hash();
    scene.poly_sprites[0].atlas_serial += 1;
    EXPECT_NE(scene.content_hash(), before);
}

// ---------------------------------------------------------------------------------------------
// What gives way
// ---------------------------------------------------------------------------------------------

TEST(TextAtlasEviction, WhatWasUnusedForLongestGoes) {
    TextAtlas atlas;
    // Four images fill the colour atlas.
    for (uint32_t image = 1; image <= 4; ++image) ASSERT_NE(putImage(atlas, image, 500, 500), nullptr);
    // Used after that in the order 2, 4, 1, 3.
    for (uint32_t image : {2u, 4u, 1u, 3u}) {
        atlas.begin_frame();
        ASSERT_NE(atlas.use(TextAtlas::image_key(image)), nullptr);
    }
    const uint64_t epoch = atlas.eviction_epoch();
    atlas.begin_frame();
    ASSERT_NE(putImage(atlas, 5, 500, 500), nullptr);
    EXPECT_NE(atlas.eviction_epoch(), epoch);
    EXPECT_EQ(atlas.use(TextAtlas::image_key(2)), nullptr);
    for (uint32_t image : {1u, 3u, 4u}) EXPECT_NE(atlas.use(TextAtlas::image_key(image)), nullptr) << image;
    EXPECT_EQ(atlas.shortfall().count, 0u);
}

TEST(TextAtlasEviction, WhatThisFrameUsesStaysWhateverItCosts) {
    TextAtlas atlas;
    for (uint32_t image = 1; image <= 4; ++image) ASSERT_NE(putImage(atlas, image, 500, 500, uint8_t(image)), nullptr);
    atlas.begin_frame();
    std::vector<GlyphEntry> used;
    for (uint32_t image = 1; image <= 4; ++image) used.push_back(*atlas.use(TextAtlas::image_key(image)));
    atlas.clear_color_dirty();
    EXPECT_EQ(putImage(atlas, 5, 500, 500), nullptr);
    EXPECT_EQ(putImage(atlas, 6, 100, 100), nullptr);
    EXPECT_FALSE(atlas.is_color_dirty());
    for (uint32_t image = 1; image <= 4; ++image) {
        const GlyphEntry* e = atlas.use(TextAtlas::image_key(image));
        ASSERT_NE(e, nullptr);
        EXPECT_EQ(e->serial, used[image - 1].serial);
        EXPECT_EQ(colorPixel(atlas, e->atlas_x + 250u, e->atlas_y + 250u)[0], image);
    }
}

TEST(TextAtlasEviction, APlaceThatChangesHandsHasANewSerialAndNothingOfTheOldPixels) {
    TextAtlas atlas;
    std::map<uint32_t, uint32_t> serials;
    for (uint32_t image = 1; image <= 4; ++image) serials[image] = putImage(atlas, image, 500, 500, 255)->serial;
    atlas.begin_frame();
    for (uint32_t image = 2; image <= 4; ++image) atlas.use(TextAtlas::image_key(image));
    // Smaller than what it takes the place of, by a little: the same shelf.
    const GlyphEntry* e = putImage(atlas, 5, 450, 460, 7);
    ASSERT_NE(e, nullptr);
    for (const auto& [image, serial] : serials) EXPECT_NE(e->serial, serial) << image;
    // Linear filtering reads a texel past the picture's edges: all of it is blank.
    for (uint32_t i = 0; i < 450; ++i) ASSERT_EQ(colorPixel(atlas, e->atlas_x + i, e->atlas_y + 460u)[3], 0) << i;
    for (uint32_t i = 0; i < 460; ++i) ASSERT_EQ(colorPixel(atlas, e->atlas_x + 450u, e->atlas_y + i)[3], 0) << i;
}

// Pages of text and pictures come and go for a long time. Every entry in use in a frame keeps its
// place and its pixels, no two overlap, nothing is ever dropped wholesale, and the memory is what
// it was.
TEST(TextAtlasEviction, NothingIsClearedWholesaleHoweverLongItRuns) {
    TextAtlas atlas;
    // 'Chrome' that every frame draws: it must never move.
    std::vector<GlyphEntry> chrome;
    for (uint64_t key = 1; key <= 60; ++key) chrome.push_back(*putMask(atlas, key, 14 + int(key % 9), 20 + int(key % 5), 90));

    uint32_t state = 12345;
    const auto random = [&state](uint32_t below) {
        state = state * 1664525u + 1013904223u;
        return (state >> 16) % below;
    };
    std::map<uint64_t, uint32_t> last; // key -> serial, of the frame before
    for (uint32_t frame = 0; frame < 1500; ++frame) {
        atlas.begin_frame();
        for (uint64_t key = 1; key <= 60; ++key) {
            const GlyphEntry* e = atlas.use(key);
            ASSERT_NE(e, nullptr);
            ASSERT_EQ(e->serial, chrome[key - 1].serial);
        }
        // A window of 200 glyphs moving over 20,000, three times what the texture holds.
        std::map<uint64_t, uint32_t> now;
        std::vector<GlyphEntry> entries;
        for (uint32_t i = 0; i < 200; ++i) {
            const uint64_t glyph = 1000 + (frame * 13 + i) % 20000;
            const int w = 12 + int(glyph * 7 % 40), h = 16 + int(glyph / 50 % 7) * 8;
            const GlyphEntry* e = putMask(atlas, glyph, w, h, uint8_t(1 + glyph % 250));
            ASSERT_NE(e, nullptr) << "frame " << frame;
            now[glyph] = e->serial;
            entries.push_back(*e);
            if (last.count(glyph)) {
                ASSERT_EQ(last[glyph], e->serial) << "a glyph of the frame before was evicted";
            }
        }
        if (random(10) == 0) {
            ASSERT_NE(putMask(atlas, 100000 + frame, 40 + int(random(80)), 40 + int(random(80))), nullptr);
        }
        for (size_t i = 0; i < entries.size(); i += 17) {
            const GlyphEntry& e = entries[i];
            const uint8_t value = uint8_t(1 + (1000 + (frame * 13 + i) % 20000) % 250);
            ASSERT_EQ(*maskPixel(atlas, e.atlas_x, e.atlas_y), value);
            ASSERT_EQ(*maskPixel(atlas, e.atlas_x + e.width - 1u, e.atlas_y + e.height - 1u), value);
            ASSERT_EQ(*maskPixel(atlas, e.atlas_x + e.width, e.atlas_y), 0);
            ASSERT_EQ(*maskPixel(atlas, e.atlas_x, e.atlas_y + e.height), 0);
        }
        if (frame % 100 == 0) {
            for (size_t a = 0; a < entries.size(); ++a) {
                for (size_t b = a + 1; b < entries.size(); ++b) {
                    const GlyphEntry &p = entries[a], &q = entries[b];
                    ASSERT_TRUE(p.atlas_x + p.width <= q.atlas_x || q.atlas_x + q.width <= p.atlas_x ||
                                p.atlas_y + p.height <= q.atlas_y || q.atlas_y + q.height <= p.atlas_y);
                }
            }
        }
        ASSERT_EQ(atlas.shortfall().count, 0u);
        ASSERT_FALSE(atlas.wants_frame());
        last = std::move(now);
    }
}

TEST(TextAtlasEviction, EntriesWithoutPixelsAreBoundedToo) {
    TextAtlas atlas;
    const uint32_t first = atlas.insert_r8_glyph(1, 0, 0, 0, 0, 5.0f, nullptr)->serial;
    for (uint64_t key = 2; key <= TextAtlas::kMaxBlankEntries + 10; ++key) {
        ASSERT_NE(atlas.insert_r8_glyph(key, 0, 0, 0, 0, 5.0f, nullptr), nullptr);
    }
    atlas.begin_frame(); // All of them were used in the frame before.
    ASSERT_NE(atlas.use(1), nullptr);
    const uint64_t epoch = atlas.eviction_epoch();
    atlas.begin_frame();
    EXPECT_NE(atlas.eviction_epoch(), epoch);
    ASSERT_NE(atlas.use(1), nullptr);
    EXPECT_EQ(atlas.use(1)->serial, first);
    EXPECT_EQ(atlas.use(2), nullptr);
}

// ---------------------------------------------------------------------------------------------
// What does not fit
// ---------------------------------------------------------------------------------------------

TEST(TextAtlasShortfall, WhatCouldNotBeDrawnIsCountedUntilTheNextFrame) {
    TextAtlas atlas;
    for (uint32_t image = 1; image <= 4; ++image) ASSERT_NE(putImage(atlas, image, 500, 500), nullptr);
    EXPECT_EQ(atlas.shortfall().count, 0u);
    EXPECT_EQ(putImage(atlas, 5, 300, 200), nullptr);
    EXPECT_EQ(putImage(atlas, 6, 60, 50), nullptr);
    EXPECT_EQ(atlas.shortfall().count, 2u);
    EXPECT_EQ(atlas.shortfall().width, 300u);
    EXPECT_EQ(atlas.shortfall().height, 200u);
    // The four fill the texture: packing them again would not help.
    EXPECT_FALSE(atlas.wants_frame());
    atlas.begin_frame();
    EXPECT_EQ(atlas.shortfall().count, 0u);
    EXPECT_NE(atlas.use(TextAtlas::image_key(1)), nullptr);

    // A mask larger than the texture never fits, and asks for no frame either.
    EXPECT_EQ(putMask(atlas, 7, 3000, 10), nullptr);
    EXPECT_EQ(atlas.shortfall().count, 1u);
    EXPECT_FALSE(atlas.wants_frame());
}

// What does not fit by how it lies, and not even when packed again: said so, and left at that.
TEST(TextAtlasShortfall, PackingAgainIsNotTriedOverAndOver) {
    TextAtlas atlas;
    size_t asked = 0;
    uint32_t shelf = 0;
    for (int frame = 0; frame < 20; ++frame) {
        atlas.begin_frame();
        // No two of them fit beside or under each other, though by area all three do.
        for (uint64_t key = 1; key <= 3; ++key) putMask(atlas, key, 1100, 1100);
        EXPECT_EQ(atlas.shortfall().count, 2u);
        if (atlas.wants_frame()) ++asked;
        const uint32_t serial = atlas.use(1)->serial;
        if (frame > 1) {
            EXPECT_EQ(serial, shelf);
        }
        shelf = serial;
    }
    EXPECT_EQ(asked, 1u);
}

TEST(TextAtlasShortfall, AFragmentedTextureIsPackedAgainOnce) {
    TextAtlas atlas;
    // Sixteen images of 250 fill the colour atlas; a frame that uses one of each quarter leaves
    // no room for one of 500, though three quarters are unused.
    std::map<uint32_t, GlyphEntry> at;
    for (uint32_t image = 1; image <= 16; ++image) at[image] = *putImage(atlas, image, 250, 250);
    const auto frame = [&](int side) {
        atlas.begin_frame();
        for (const auto& [image, e] : at) {
            // One on every shelf, away from its ends.
            if (e.atlas_x > 200 && e.atlas_x < 300) {
                if (!atlas.use(TextAtlas::image_key(image))) putImage(atlas, image, 250, 250);
            }
        }
        return putImage(atlas, 100, side, side);
    };
    EXPECT_EQ(frame(500), nullptr);
    EXPECT_EQ(atlas.shortfall().count, 1u);
    EXPECT_TRUE(atlas.wants_frame());
    const uint64_t epoch = atlas.eviction_epoch();
    EXPECT_NE(frame(500), nullptr);
    EXPECT_NE(atlas.eviction_epoch(), epoch);
    EXPECT_EQ(atlas.shortfall().count, 0u);
    EXPECT_FALSE(atlas.wants_frame());
}

// ---------------------------------------------------------------------------------------------
// Images larger than the atlas takes
// ---------------------------------------------------------------------------------------------

TEST(TextAtlasImages, UpToTheLimitAnImageGoesInAsItIs) {
    TextAtlas atlas;
    const GlyphEntry* e = putImage(atlas, 1, 512, 300, 77);
    ASSERT_NE(e, nullptr);
    EXPECT_EQ(e->width, 512);
    EXPECT_EQ(e->height, 300);
    EXPECT_FLOAT_EQ(e->reduction, 1.0f);
}

TEST(TextAtlasImages, ALargerOneIsReducedAndKeepsItsShape) {
    TextAtlas atlas;
    // 2032 x 1016 is four times 508 x 254: left half red, right half blue.
    const int w = 2032, h = 1016;
    std::vector<uint8_t> px(size_t(w) * h * 4u);
    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            uint8_t* p = &px[(size_t(y) * w + x) * 4u];
            p[0] = x < w / 2 ? 220 : 10;
            p[2] = x < w / 2 ? 10 : 220;
            p[3] = 255;
        }
    }
    const GlyphEntry* e = atlas.insert_rgba_sprite(TextAtlas::image_key(1), w, h, px.data(), size_t(w) * 4u);
    ASSERT_NE(e, nullptr);
    EXPECT_EQ(e->width, 508);
    EXPECT_EQ(e->height, 254);
    EXPECT_FLOAT_EQ(e->reduction, 4.0f);
    EXPECT_EQ(colorPixel(atlas, e->atlas_x + 253u, e->atlas_y + 100u)[0], 220);
    EXPECT_EQ(colorPixel(atlas, e->atlas_x + 254u, e->atlas_y + 100u)[0], 10);
    EXPECT_EQ(colorPixel(atlas, e->atlas_x + 507u, e->atlas_y + 253u)[2], 220);
    EXPECT_EQ(colorPixel(atlas, e->atlas_x + 507u, e->atlas_y + 253u)[3], 255);
    EXPECT_EQ(atlas.shortfall().count, 0u);
}

TEST(TextAtlasImages, FourLargeOnesFitAtOnce) {
    TextAtlas atlas;
    for (uint32_t image = 1; image <= 4; ++image) EXPECT_NE(putImage(atlas, image, 1500, 1499), nullptr) << image;
    EXPECT_EQ(atlas.shortfall().count, 0u);
}

TEST(TextAtlasImages, ReducingAveragesLightAndLeavesOutWhatIsTransparent) {
    TextAtlas atlas;
    // Columns alternate, two by two pixels to one: opaque white with opaque black above, opaque
    // green with clear red below.
    const int side = 1016;
    std::vector<uint8_t> px(size_t(side) * side * 4u);
    for (int y = 0; y < side; ++y) {
        for (int x = 0; x < side; ++x) {
            uint8_t* p = &px[(size_t(y) * side + x) * 4u];
            const bool odd = x % 2 != 0;
            if (y < side / 2) {
                p[0] = p[1] = p[2] = odd ? 0 : 255;
                p[3] = 255;
            } else {
                p[0] = odd ? 255 : 0;
                p[1] = odd ? 0 : 180;
                p[3] = odd ? 0 : 255;
            }
        }
    }
    const GlyphEntry* e = atlas.insert_rgba_sprite(TextAtlas::image_key(1), side, side, px.data(), size_t(side) * 4u);
    ASSERT_NE(e, nullptr);
    ASSERT_EQ(e->width, 508);
    const uint8_t* grey = colorPixel(atlas, e->atlas_x + 100u, e->atlas_y + 50u);
    EXPECT_EQ(grey[0], 188); // Half the light, not half the number.
    EXPECT_EQ(grey[3], 255);
    const uint8_t* green = colorPixel(atlas, e->atlas_x + 100u, e->atlas_y + 400u);
    EXPECT_EQ(green[0], 0); // The clear red does not bleed in.
    EXPECT_EQ(green[1], 180);
    EXPECT_EQ(green[3], 128);
}

TEST(TextAtlasImages, AVeryLongOneKeepsAtLeastOnePixel) {
    TextAtlas atlas;
    const GlyphEntry* e = putImage(atlas, 1, 20000, 3, 99);
    ASSERT_NE(e, nullptr);
    EXPECT_EQ(e->width, 508);
    EXPECT_EQ(e->height, 1);
    EXPECT_EQ(putImage(atlas, 2, 0, 10), nullptr);
}

} // namespace
} // namespace valdi_glass
