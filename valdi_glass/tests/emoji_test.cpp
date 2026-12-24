#include "valdi_glass/emoji_clusters.hpp"
#include "valdi_glass/emoji_sprites.hpp"

#include <gtest/gtest.h>

#include <cmath>
#include <initializer_list>
#include <map>
#include <string>
#include <vector>

namespace valdi_glass {
namespace {

// --- Clusters ---------------------------------------------------------------------------------

const char kJoy[] = "\xF0\x9F\x98\x82";                                 // U+1F602
const char kFamily[] = "\xF0\x9F\x91\xA8\xE2\x80\x8D\xF0\x9F\x91\xA9\xE2\x80\x8D"
                       "\xF0\x9F\x91\xA7\xE2\x80\x8D\xF0\x9F\x91\xA6"; // man ZWJ woman ZWJ girl ZWJ boy
const char kFlagCN[] = "\xF0\x9F\x87\xA8\xF0\x9F\x87\xB3";              // regional indicators C N
const char kThumbMedium[] = "\xF0\x9F\x91\x8D\xF0\x9F\x8F\xBD";         // thumbs up + skin tone
const char kKeycapOne[] = "1\xEF\xB8\x8F\xE2\x83\xA3";                  // 1 VS16 keycap
const char kCopyright[] = "\xC2\xA9";                                   // U+00A9
const char kVs16[] = "\xEF\xB8\x8F";
const char kVs15[] = "\xEF\xB8\x8E";

std::string cat(std::initializer_list<std::string_view> parts) {
    std::string out;
    for (auto part : parts) out.append(part);
    return out;
}

// The clusters of a string, as the pieces of it.
std::vector<std::string> pieces(std::string_view text) {
    std::vector<std::string> out;
    for (const auto& c : segment_clusters(text)) {
        out.emplace_back(text.substr(c.utf8_begin, c.utf8_end - c.utf8_begin));
    }
    return out;
}

std::vector<bool> emojiFlags(std::string_view text) {
    std::vector<bool> out;
    for (const auto& c : segment_clusters(text)) out.push_back(c.emoji);
    return out;
}

bool isOneEmoji(std::string_view text) {
    const auto clusters = segment_clusters(text);
    return clusters.size() == 1 && clusters[0].emoji;
}

bool isOneTextCluster(std::string_view text) {
    const auto clusters = segment_clusters(text);
    return clusters.size() == 1 && !clusters[0].emoji;
}

TEST(EmojiClusters, PropertyTablesAnswerForKnownCharacters) {
    EXPECT_TRUE(is_extended_pictographic(0xA9));
    EXPECT_FALSE(has_emoji_presentation(0xA9));
    EXPECT_TRUE(is_extended_pictographic(0x1F602));
    EXPECT_TRUE(has_emoji_presentation(0x1F602));
    EXPECT_TRUE(is_extended_pictographic(0x2764));
    EXPECT_FALSE(has_emoji_presentation(0x2764));
    EXPECT_TRUE(has_emoji_presentation(0x231A)); // watch
    EXPECT_TRUE(has_emoji_presentation(0x1F1E8)); // a regional indicator
    EXPECT_FALSE(is_extended_pictographic(0x1F1E8));
    EXPECT_TRUE(has_emoji_presentation(0x1F3FD)); // a skin tone
    for (uint32_t c : {0x20u, 0x41u, 0x31u, 0x23u, 0xE9u, 0x4E2Du, 0x3042u, 0xFE0Fu, 0x200Du, 0x10FFFFu}) {
        EXPECT_FALSE(is_extended_pictographic(c)) << std::hex << c;
        EXPECT_FALSE(has_emoji_presentation(c)) << std::hex << c;
    }
}

TEST(EmojiClusters, ASingleEmojiIsOneEmojiCluster) {
    EXPECT_TRUE(isOneEmoji(kJoy));
}

TEST(EmojiClusters, AJoinedFamilyIsOneCluster) {
    EXPECT_TRUE(isOneEmoji(kFamily));
    const auto clusters = segment_clusters(kFamily);
    ASSERT_EQ(clusters.size(), 1u);
    EXPECT_EQ(clusters[0].utf8_end, sizeof(kFamily) - 1);
    // Four pictographs of two units and three joiners of one.
    EXPECT_EQ(clusters[0].utf16_end, 11);
}

TEST(EmojiClusters, AJoinerJoinsOnlyPictographs) {
    // A joiner after a letter stays with the letter; the emoji after it starts a new cluster.
    EXPECT_EQ(pieces(cat({"a\xE2\x80\x8D", kJoy})), (std::vector<std::string>{"a\xE2\x80\x8D", kJoy}));
    // A joiner at the very end stays with the emoji before it.
    EXPECT_TRUE(isOneEmoji(cat({kJoy, "\xE2\x80\x8D"})));
    // A pictograph, a joiner and a letter: the letter is its own cluster.
    EXPECT_EQ(pieces(cat({kJoy, "\xE2\x80\x8D", "a"})),
              (std::vector<std::string>{cat({kJoy, "\xE2\x80\x8D"}), "a"}));
}

TEST(EmojiClusters, FlagsArePairsOfRegionalIndicators) {
    EXPECT_TRUE(isOneEmoji(kFlagCN));
    // Two flags in a row are two clusters, not one of four indicators.
    EXPECT_EQ(pieces(cat({kFlagCN, kFlagCN})), (std::vector<std::string>{kFlagCN, kFlagCN}));
    // Three indicators: a flag, and one left over that is not an emoji by itself.
    const std::string three = cat({kFlagCN, "\xF0\x9F\x87\xA8"});
    EXPECT_EQ(pieces(three).size(), 2u);
    EXPECT_EQ(emojiFlags(three), (std::vector<bool>{true, false}));
}

TEST(EmojiClusters, ASkinToneBelongsToItsEmoji) {
    EXPECT_TRUE(isOneEmoji(kThumbMedium));
    // A text-default character becomes an emoji with a skin tone: index pointing up.
    EXPECT_TRUE(isOneEmoji("\xE2\x98\x9D\xF0\x9F\x8F\xBD"));
    // A skin tone alone is still drawn as an emoji.
    EXPECT_TRUE(isOneEmoji("\xF0\x9F\x8F\xBD"));
}

TEST(EmojiClusters, KeycapsAreOneClusterAndDigitsAloneAreText) {
    EXPECT_TRUE(isOneEmoji(kKeycapOne));
    EXPECT_TRUE(isOneEmoji("#\xE2\x83\xA3")); // without the selector
    EXPECT_TRUE(isOneTextCluster("1"));
    EXPECT_TRUE(isOneTextCluster("#"));
    EXPECT_TRUE(isOneTextCluster("*"));
    // A digit with the selector and no keycap is not an emoji.
    EXPECT_TRUE(isOneTextCluster(cat({"1", kVs16})));
    EXPECT_EQ(emojiFlags("12"), (std::vector<bool>{false, false}));
}

TEST(EmojiClusters, TextPresentationCharactersNeedTheEmojiSelector) {
    EXPECT_TRUE(isOneTextCluster(kCopyright));
    EXPECT_TRUE(isOneEmoji(cat({kCopyright, kVs16})));
    EXPECT_TRUE(isOneTextCluster("\xE2\x84\xA2"));                 // trade mark
    EXPECT_TRUE(isOneEmoji(cat({"\xE2\x84\xA2", kVs16})));
    EXPECT_TRUE(isOneTextCluster("\xE2\x9D\xA4"));                 // heavy black heart
    EXPECT_TRUE(isOneEmoji(cat({"\xE2\x9D\xA4", kVs16})));
    // Heart on fire, written without the selector: the joiner makes it an emoji.
    EXPECT_TRUE(isOneEmoji("\xE2\x9D\xA4\xE2\x80\x8D\xF0\x9F\x94\xA5"));
}

TEST(EmojiClusters, TheTextSelectorTurnsAnEmojiIntoText) {
    EXPECT_TRUE(isOneTextCluster(cat({kJoy, kVs15})));
    EXPECT_TRUE(isOneTextCluster(cat({"\xE2\x8C\x9A", kVs15}))); // watch
    EXPECT_TRUE(isOneEmoji("\xE2\x8C\x9A"));
}

TEST(EmojiClusters, TagSequencesAreOneCluster) {
    // The flag of England: black flag, tags g b e n g, cancel tag.
    const char england[] = "\xF0\x9F\x8F\xB4\xF3\xA0\x81\xA7\xF3\xA0\x81\xA2\xF3\xA0\x81\xA5"
                           "\xF3\xA0\x81\xAE\xF3\xA0\x81\xA7\xF3\xA0\x81\xBF";
    EXPECT_TRUE(isOneEmoji(england));
}

TEST(EmojiClusters, MixedTextDividesAtEveryCharacterAndEmoji) {
    const std::string text = cat({"\xE5\x93\x88\xE5\x93\x88", kJoy, kFamily, kFlagCN, "ok"});
    EXPECT_EQ(pieces(text),
              (std::vector<std::string>{"\xE5\x93\x88", "\xE5\x93\x88", kJoy, kFamily, kFlagCN, "o", "k"}));
    EXPECT_EQ(emojiFlags(text), (std::vector<bool>{false, false, true, true, true, false, false}));

    const auto clusters = segment_clusters(text);
    // Offsets run on without gaps, in bytes and in UTF-16 units.
    uint32_t bytes = 0;
    int32_t units = 0;
    for (const auto& c : clusters) {
        EXPECT_EQ(c.utf8_begin, bytes);
        EXPECT_EQ(c.utf16_begin, units);
        bytes = c.utf8_end;
        units = c.utf16_end;
    }
    EXPECT_EQ(bytes, text.size());
    EXPECT_EQ(units, 2 + 2 + 11 + 4 + 2);
}

TEST(EmojiClusters, CombiningMarksAndLineEndsStayWithTheirBase) {
    EXPECT_EQ(pieces("e\xCC\x81x"), (std::vector<std::string>{"e\xCC\x81", "x"}));
    EXPECT_EQ(pieces("a\r\nb"), (std::vector<std::string>{"a", "\r\n", "b"}));
    // Nothing attaches to a line end.
    EXPECT_EQ(pieces("\n\xCC\x81"), (std::vector<std::string>{"\n", "\xCC\x81"}));
}

TEST(EmojiClusters, CodePointApiAgreesWithTheUtf8One) {
    const uint32_t family[] = {0x1F468, 0x200D, 0x1F469, 0x200D, 0x1F467, 0x41};
    EXPECT_EQ(grapheme_cluster_length(family, 6), 5u);
    EXPECT_EQ(emoji_cluster_length(family, 6), 5u);
    const uint32_t letters[] = {0x41, 0x1F602};
    EXPECT_EQ(grapheme_cluster_length(letters, 2), 1u);
    EXPECT_EQ(emoji_cluster_length(letters, 2), 0u);
    EXPECT_EQ(emoji_cluster_length(letters + 1, 1), 1u);
    const uint32_t copyright[] = {0xA9, 0xFE0F};
    EXPECT_EQ(emoji_cluster_length(copyright, 1), 0u);
    EXPECT_EQ(emoji_cluster_length(copyright, 2), 2u);
    EXPECT_EQ(grapheme_cluster_length(nullptr, 0), 0u);
    EXPECT_EQ(emoji_cluster_length(nullptr, 0), 0u);
    EXPECT_FALSE(is_emoji_cluster(nullptr, 0));
}

TEST(EmojiClusters, InvalidUtf8IsCountedTheWayTheFieldCountsIt) {
    // What a lone surrogate is as (invalid) UTF-8, a truncated sequence, a stray continuation
    // byte, an overlong form and bytes that are never UTF-8: none joins anything, none is an
    // emoji, and the clusters still cover the string exactly.
    for (const std::string& text : {
             std::string("a\xED\xA0\xBD" "b"),
             std::string("\xED\xB8\x82"),
             std::string("a\xF0\x9F\x98"),
             std::string("\xF0"),
             std::string("\x80"),
             std::string("a\x80"),
             std::string("\xC0\xAF"),
             std::string("\xFF\xFE"),
             cat({"\xED\xA0\xBD", kJoy}),
         }) {
        const auto clusters = segment_clusters(text);
        ASSERT_FALSE(clusters.empty());
        uint32_t bytes = 0;
        int32_t units = 0;
        for (const auto& c : clusters) {
            EXPECT_EQ(c.utf8_begin, bytes);
            EXPECT_GT(c.utf8_end, c.utf8_begin);
            EXPECT_EQ(c.utf16_begin, units);
            EXPECT_GT(c.utf16_end, c.utf16_begin);
            bytes = c.utf8_end;
            units = c.utf16_end;
        }
        EXPECT_EQ(bytes, text.size());
    }
    EXPECT_EQ(emojiFlags("\xED\xA0\xBD"), (std::vector<bool>{false}));
    // A lone surrogate before a real emoji leaves the emoji whole.
    EXPECT_EQ(emojiFlags(cat({"\xED\xA0\xBD", kJoy})), (std::vector<bool>{false, true}));
    EXPECT_TRUE(segment_clusters("").empty());
}

// --- Carets ------------------------------------------------------------------------------------

TEST(EmojiCarets, ACaretStepsOverAWholeCluster) {
    // "a", family (11 units), "b": boundaries at 0, 1, 12, 13.
    const std::string text = cat({"a", kFamily, "b"});
    EXPECT_EQ(next_cluster_boundary(text, 0), 1);
    EXPECT_EQ(next_cluster_boundary(text, 1), 12);
    EXPECT_EQ(next_cluster_boundary(text, 12), 13);
    EXPECT_EQ(next_cluster_boundary(text, 13), 13);
    EXPECT_EQ(previous_cluster_boundary(text, 13), 12);
    EXPECT_EQ(previous_cluster_boundary(text, 12), 1);
    EXPECT_EQ(previous_cluster_boundary(text, 1), 0);
    EXPECT_EQ(previous_cluster_boundary(text, 0), 0);
}

TEST(EmojiCarets, ACaretInsideAClusterStandsAtItsStart) {
    const std::string text = cat({"a", kFamily, "b"});
    for (int32_t offset = 1; offset < 12; ++offset) {
        EXPECT_EQ(cluster_boundary_at_or_before(text, offset), 1) << offset;
        EXPECT_EQ(next_cluster_boundary(text, offset), 12) << offset;
    }
    for (int32_t offset = 2; offset <= 12; ++offset) {
        EXPECT_EQ(previous_cluster_boundary(text, offset), 1) << offset;
    }
    EXPECT_EQ(cluster_boundary_at_or_before(text, 0), 0);
    EXPECT_EQ(cluster_boundary_at_or_before(text, 12), 12);
    EXPECT_EQ(cluster_boundary_at_or_before(text, 13), 13);
    // Past either end.
    EXPECT_EQ(cluster_boundary_at_or_before(text, 99), 13);
    EXPECT_EQ(cluster_boundary_at_or_before(text, -5), 0);
    EXPECT_EQ(next_cluster_boundary(text, 99), 13);
    EXPECT_EQ(previous_cluster_boundary(text, -5), 0);
    EXPECT_EQ(next_cluster_boundary("", 0), 0);
}

TEST(EmojiCarets, BackspaceTakesAWholeCluster) {
    const std::string text = cat({"\xE5\x93\x88", kJoy, kFamily, kFlagCN, "ok"});
    int32_t caret = -1;
    // From the end: k, o, the flag, the family, the face, the ideograph.
    std::string rest = erase_cluster_before(text, 20, &caret);
    EXPECT_EQ(rest, cat({"\xE5\x93\x88", kJoy, kFamily, kFlagCN, "o"}));
    EXPECT_EQ(caret, 19);
    rest = erase_cluster_before(rest, caret, &caret);
    EXPECT_EQ(caret, 18);
    rest = erase_cluster_before(rest, caret, &caret);
    EXPECT_EQ(rest, cat({"\xE5\x93\x88", kJoy, kFamily}));
    EXPECT_EQ(caret, 14);
    rest = erase_cluster_before(rest, caret, &caret);
    EXPECT_EQ(rest, cat({"\xE5\x93\x88", kJoy}));
    EXPECT_EQ(caret, 3);
    rest = erase_cluster_before(rest, caret, &caret);
    EXPECT_EQ(rest, "\xE5\x93\x88");
    EXPECT_EQ(caret, 1);
    rest = erase_cluster_before(rest, caret, &caret);
    EXPECT_EQ(rest, "");
    EXPECT_EQ(caret, 0);
    rest = erase_cluster_before(rest, caret, &caret);
    EXPECT_EQ(rest, "");
    EXPECT_EQ(caret, 0);
}

TEST(EmojiCarets, BackspaceInTheMiddleOfTheTextAndOfACluster) {
    const std::string text = cat({"a", kThumbMedium, "b"});
    int32_t caret = -1;
    // The caret after the emoji.
    EXPECT_EQ(erase_cluster_before(text, 5, &caret), "ab");
    EXPECT_EQ(caret, 1);
    // A caret an input method left inside the emoji takes all of it too.
    EXPECT_EQ(erase_cluster_before(text, 3, &caret), "ab");
    EXPECT_EQ(caret, 1);
    // At the start nothing goes.
    EXPECT_EQ(erase_cluster_before(text, 0, &caret), text);
    EXPECT_EQ(caret, 0);
    // Past the end is the end.
    EXPECT_EQ(erase_cluster_before(text, 99, &caret), cat({"a", kThumbMedium}));
    EXPECT_EQ(caret, 5);
    // The offset is optional.
    EXPECT_EQ(erase_cluster_before("ab", 2), "a");
}

// --- Sprites -----------------------------------------------------------------------------------

// Draws every cluster but "no" as a square of its pixel size in one colour, the way a platform
// would report it: straight alpha, the box one eighth of the size below the baseline.
class FakeRasterizer final : public EmojiRasterizer {
public:
    bool rasterize_emoji(std::string_view cluster, float pixel_size, EmojiBitmap& out) override {
        ++calls;
        sizes.push_back(pixel_size);
        if (cluster == "no" || (fail_size != 0.0f && pixel_size == fail_size)) {
            return false;
        }
        const int side = static_cast<int>(pixel_size);
        out.width = side;
        out.height = side;
        out.rgba.assign(static_cast<size_t>(side) * static_cast<size_t>(side) * 4u, 0);
        for (size_t i = 0; i < out.rgba.size(); i += 4) {
            out.rgba[i] = 250;
            out.rgba[i + 1] = 200;
            out.rgba[i + 2] = 30;
            out.rgba[i + 3] = 255;
        }
        out.advance = pixel_size * 1.25f;
        out.left = pixel_size * 0.125f;
        out.top = pixel_size * 0.875f;
        return true;
    }

    int calls = 0;
    float fail_size = 0.0f;
    std::vector<float> sizes;
};

struct SpriteFixture {
    FakeRasterizer rasterizer;
    EmojiSprites sprites;
    TextAtlas atlas;
    SpriteFixture() { sprites.set_rasterizer(&rasterizer); }
};

const uint8_t* atlasPixel(const TextAtlas& atlas, uint32_t x, uint32_t y) {
    return atlas.color_pixels() + (static_cast<size_t>(y) * TextAtlas::kColorAtlasSize + x) * 4u;
}

TEST(EmojiSprites, WithoutARasterizerNothingIsMeasuredOrDrawn) {
    EmojiSprites sprites;
    TextAtlas atlas;
    EXPECT_FALSE(sprites.measure(kJoy, 32.0f).has_value());
    EXPECT_FALSE(sprites.sprite(kJoy, 32.0f, atlas).has_value());
    EXPECT_FALSE(atlas.is_color_dirty());
    EXPECT_EQ(sprites.cluster_count(), 0u);
}

TEST(EmojiSprites, MetricsAndPictureComeFromTheSameDrawing) {
    SpriteFixture f;
    const auto metrics = f.sprites.measure(kJoy, 32.0f);
    ASSERT_TRUE(metrics.has_value());
    EXPECT_FLOAT_EQ(metrics->advance, 40.0f);
    EXPECT_FLOAT_EQ(metrics->left, 4.0f);
    EXPECT_FLOAT_EQ(metrics->top, 28.0f);
    EXPECT_FLOAT_EQ(metrics->width, 32.0f);
    EXPECT_FLOAT_EQ(metrics->height, 32.0f);
    EXPECT_EQ(f.rasterizer.calls, 1);

    // Drawing it afterwards asks the platform for nothing more.
    const auto sprite = f.sprites.sprite(kJoy, 32.0f, f.atlas);
    ASSERT_TRUE(sprite.has_value());
    EXPECT_EQ(f.rasterizer.calls, 1);
    EXPECT_EQ(sprite->entry.width, 32);
    EXPECT_EQ(sprite->entry.height, 32);
    EXPECT_FLOAT_EQ(sprite->metrics.advance, 40.0f);
    EXPECT_TRUE(f.atlas.is_color_dirty());
    EXPECT_FALSE(f.sprites.wants_frame());

    // The picture is in the colour atlas as it was drawn: straight alpha, untouched colour.
    const uint8_t* px = atlasPixel(f.atlas, sprite->entry.atlas_x + 5u, sprite->entry.atlas_y + 7u);
    EXPECT_EQ(px[0], 250);
    EXPECT_EQ(px[1], 200);
    EXPECT_EQ(px[2], 30);
    EXPECT_EQ(px[3], 255);
}

TEST(EmojiSprites, ASecondBuildHitsTheCacheAndTheAtlas) {
    SpriteFixture f;
    const auto first = f.sprites.sprite(kFamily, 40.0f, f.atlas);
    ASSERT_TRUE(first.has_value());
    f.atlas.clear_color_dirty();

    for (int frame = 0; frame < 5; ++frame) {
        f.sprites.begin_frame();
        f.atlas.begin_frame();
        const auto again = f.sprites.sprite(kFamily, 40.0f, f.atlas);
        ASSERT_TRUE(again.has_value());
        EXPECT_EQ(again->entry.atlas_x, first->entry.atlas_x);
        EXPECT_EQ(again->entry.atlas_y, first->entry.atlas_y);
    }
    EXPECT_EQ(f.rasterizer.calls, 1);
    EXPECT_FALSE(f.atlas.is_color_dirty()); // nothing was put in again
    EXPECT_EQ(f.sprites.rasterize_count(), 1u);
}

TEST(EmojiSprites, EachClusterHasItsOwnPlace) {
    SpriteFixture f;
    const auto a = f.sprites.sprite(kJoy, 32.0f, f.atlas);
    const auto b = f.sprites.sprite(kFlagCN, 32.0f, f.atlas);
    ASSERT_TRUE(a.has_value());
    ASSERT_TRUE(b.has_value());
    EXPECT_TRUE(a->entry.atlas_x != b->entry.atlas_x || a->entry.atlas_y != b->entry.atlas_y);
    EXPECT_EQ(f.rasterizer.calls, 2);
    EXPECT_EQ(f.sprites.cluster_count(), 2u);
}

TEST(EmojiSprites, ANewSizeIsDrawnAgainByThePlatform) {
    SpriteFixture f;
    ASSERT_TRUE(f.sprites.sprite(kJoy, 32.0f, f.atlas).has_value());
    const auto larger = f.sprites.sprite(kJoy, 48.0f, f.atlas);
    ASSERT_TRUE(larger.has_value());
    EXPECT_EQ(f.rasterizer.calls, 2);
    EXPECT_EQ(larger->entry.width, 48);
    EXPECT_FLOAT_EQ(larger->metrics.advance, 60.0f);
    EXPECT_FALSE(f.sprites.wants_frame());
    // Both sizes stay, so going back costs nothing.
    ASSERT_TRUE(f.sprites.sprite(kJoy, 32.0f, f.atlas).has_value());
    EXPECT_EQ(f.rasterizer.calls, 2);
    // A size is a whole pixel: 32.3 is the 32 picture, as wide as 32.3 asks for.
    const auto between = f.sprites.sprite(kJoy, 32.3f, f.atlas);
    ASSERT_TRUE(between.has_value());
    EXPECT_EQ(f.rasterizer.calls, 2);
    EXPECT_EQ(between->entry.width, 32);
    EXPECT_NEAR(between->metrics.advance, 32.3f * 1.25f, 1e-3f);
}

TEST(EmojiSprites, ASizeThatKeepsChangingUsesTheNearestPictureUntilItSettles) {
    SpriteFixture f;
    ASSERT_TRUE(f.sprites.sprite(kJoy, 20.0f, f.atlas).has_value());
    // An animation: a new size every frame for 40 frames.
    float size = 20.0f;
    for (int frame = 0; frame < 40; ++frame) {
        f.sprites.begin_frame();
        size += 1.0f;
        const auto sprite = f.sprites.sprite(kJoy, size, f.atlas);
        ASSERT_TRUE(sprite.has_value());
        // Whatever picture it is, it is drawn at the size asked for.
        EXPECT_NEAR(sprite->metrics.advance, size * 1.25f, 1e-3f);
        EXPECT_NEAR(sprite->metrics.width, size, 1e-3f);
    }
    // Far fewer drawings than sizes: at most kSizeBurst for every kSizeBurstFrames frames.
    EXPECT_LE(f.rasterizer.calls, 1 + 2 * 4);
    EXPECT_GE(f.rasterizer.calls, 3);

    // The animation has stopped at a size without a picture: frames are asked for until the
    // platform has drawn it, and then no more.
    int frames = 0;
    bool exact = false;
    while (!exact && frames < 40) {
        f.sprites.begin_frame();
        const auto sprite = f.sprites.sprite(kJoy, 60.5f, f.atlas);
        ASSERT_TRUE(sprite.has_value());
        exact = sprite->entry.width == 61 || sprite->entry.width == 60;
        EXPECT_EQ(f.sprites.wants_frame(), !exact);
        ++frames;
    }
    EXPECT_TRUE(exact);
    EXPECT_LE(frames, static_cast<int>(EmojiSprites::kSizeBurstFrames) + 2);
    const int calls = f.rasterizer.calls;
    f.sprites.begin_frame();
    ASSERT_TRUE(f.sprites.sprite(kJoy, 60.5f, f.atlas).has_value());
    EXPECT_FALSE(f.sprites.wants_frame());
    EXPECT_EQ(f.rasterizer.calls, calls);
}

TEST(EmojiSprites, WhatThePlatformCannotDrawIsAskedForOnce) {
    SpriteFixture f;
    EXPECT_FALSE(f.sprites.measure("no", 32.0f).has_value());
    EXPECT_FALSE(f.sprites.measure("no", 32.0f).has_value());
    EXPECT_FALSE(f.sprites.measure("no", 48.0f).has_value());
    EXPECT_FALSE(f.sprites.sprite("no", 32.0f, f.atlas).has_value());
    EXPECT_EQ(f.rasterizer.calls, 1);
    EXPECT_FALSE(f.sprites.wants_frame());
    EXPECT_FALSE(f.atlas.is_color_dirty());
}

TEST(EmojiSprites, ASizeThatFailsIsNotAskedForAgainAndAsksForNoFrames) {
    SpriteFixture f;
    ASSERT_TRUE(f.sprites.sprite(kJoy, 32.0f, f.atlas).has_value());
    f.rasterizer.fail_size = 48.0f;
    for (int frame = 0; frame < 30; ++frame) {
        f.sprites.begin_frame();
        const auto sprite = f.sprites.sprite(kJoy, 48.0f, f.atlas);
        ASSERT_TRUE(sprite.has_value());
        EXPECT_EQ(sprite->entry.width, 32); // the picture there is, scaled
        EXPECT_FLOAT_EQ(sprite->metrics.width, 48.0f);
        EXPECT_FALSE(f.sprites.wants_frame());
    }
    EXPECT_EQ(f.rasterizer.calls, 2);
}

TEST(EmojiSprites, UnusablePicturesAreRefused) {
    class Bad final : public EmojiRasterizer {
    public:
        int kind = 0;
        bool rasterize_emoji(std::string_view, float, EmojiBitmap& out) override {
            out.width = kind == 0 ? 0 : (kind == 1 ? kMaxEmojiBitmapSide + 1 : 8);
            out.height = 8;
            out.rgba.assign(kind == 2 ? 7u : static_cast<size_t>(out.width) * 8u * 4u, 255);
            out.advance = kind == 3 ? 0.0f : 10.0f;
            return true;
        }
    } bad;
    TextAtlas atlas;
    for (int kind = 0; kind < 4; ++kind) {
        EmojiSprites sprites;
        sprites.set_rasterizer(&bad);
        bad.kind = kind;
        EXPECT_FALSE(sprites.sprite(kJoy, 32.0f, atlas).has_value()) << kind;
    }
    EXPECT_FALSE(atlas.is_color_dirty());
}

TEST(EmojiSprites, APictureTheAtlasLetGoOfIsPutBack) {
    SpriteFixture f;
    const auto before = f.sprites.sprite(kJoy, 32.0f, f.atlas);
    ASSERT_TRUE(before.has_value());

    // Images that need the whole colour atlas, in frames that do not draw the emoji. The emoji's
    // shelf lies across the room for the last two at first, and the next frame packs again.
    std::vector<uint8_t> filler(500u * 500u * 4u, 9);
    for (const uint32_t missing : {2u, 0u}) {
        f.sprites.begin_frame();
        f.atlas.begin_frame();
        for (uint32_t image = 1; image <= 4; ++image) {
            f.atlas.insert_rgba_sprite(TextAtlas::image_key(image), 500, 500, filler.data(), 500u * 4u);
        }
        EXPECT_EQ(f.atlas.shortfall().count, missing);
        EXPECT_EQ(f.atlas.wants_frame(), missing != 0);
    }
    f.sprites.begin_frame();
    f.atlas.begin_frame();
    f.atlas.clear_color_dirty();

    const auto after = f.sprites.sprite(kJoy, 32.0f, f.atlas);
    ASSERT_TRUE(after.has_value());
    EXPECT_NE(after->entry.serial, before->entry.serial);
    // Put back from the kept picture: the platform is not asked again, the atlas is uploaded.
    EXPECT_EQ(f.rasterizer.calls, 1);
    EXPECT_TRUE(f.atlas.is_color_dirty());
    const uint8_t* px = atlasPixel(f.atlas, after->entry.atlas_x + 5u, after->entry.atlas_y + 5u);
    EXPECT_EQ(px[0], 250);
    EXPECT_EQ(px[3], 255);
    // And only once.
    f.atlas.clear_color_dirty();
    ASSERT_TRUE(f.sprites.sprite(kJoy, 32.0f, f.atlas).has_value());
    EXPECT_FALSE(f.atlas.is_color_dirty());
}

TEST(EmojiSprites, AnAtlasThisFrameUsesAllOfDrawsNoEmojiAndSaysSo) {
    SpriteFixture f;
    std::vector<uint8_t> filler(500u * 500u * 4u, 9);
    for (uint32_t image = 1; image <= 4; ++image) {
        ASSERT_NE(f.atlas.insert_rgba_sprite(TextAtlas::image_key(image), 500, 500, filler.data(), 500u * 4u), nullptr);
    }
    EXPECT_FALSE(f.sprites.sprite(kJoy, 200.0f, f.atlas).has_value());
    EXPECT_FALSE(f.sprites.wants_frame());
    EXPECT_EQ(f.atlas.shortfall().count, 1u);
    // The picture is kept all the same: when an image is no longer drawn it goes in without
    // another drawing.
    f.sprites.begin_frame();
    f.atlas.begin_frame();
    EXPECT_TRUE(f.sprites.sprite(kJoy, 200.0f, f.atlas).has_value());
    EXPECT_EQ(f.rasterizer.calls, 1);
    EXPECT_EQ(f.atlas.shortfall().count, 0u);
}

TEST(EmojiSprites, TheCacheIsBounded) {
    SpriteFixture f;
    // More clusters than the cache holds, a few each frame.
    const size_t total = EmojiSprites::kMaxClusters + 200;
    for (size_t i = 0; i < total; ++i) {
        if (i % 8 == 0) f.sprites.begin_frame();
        ASSERT_TRUE(f.sprites.measure("e" + std::to_string(i), 16.0f).has_value());
    }
    EXPECT_LE(f.sprites.cluster_count(), EmojiSprites::kMaxClusters);
    EXPECT_EQ(f.sprites.bitmap_bytes(), f.sprites.cluster_count() * 16u * 16u * 4u);

    // And more bytes than it holds: 256-pixel pictures are 262144 bytes each.
    SpriteFixture big;
    for (size_t i = 0; i < 80; ++i) {
        big.sprites.begin_frame();
        ASSERT_TRUE(big.sprites.measure("b" + std::to_string(i), 256.0f).has_value());
    }
    EXPECT_LE(big.sprites.bitmap_bytes(), EmojiSprites::kMaxBitmapBytes);
    EXPECT_LT(big.sprites.cluster_count(), 80u);

    // Sizes of one cluster too.
    SpriteFixture sizes;
    for (uint32_t i = 0; i < 20; ++i) {
        for (uint64_t frame = 0; frame <= EmojiSprites::kSizeBurstFrames; ++frame) sizes.sprites.begin_frame();
        ASSERT_TRUE(sizes.sprites.measure(kJoy, 10.0f + static_cast<float>(i)).has_value());
    }
    EXPECT_EQ(sizes.rasterizer.calls, 20);
    EXPECT_LE(sizes.sprites.bitmap_bytes(), EmojiSprites::kMaxSizesPerCluster * 29u * 29u * 4u);
}

TEST(EmojiSprites, SizesOutOfRangeUseTheNearestSizeScaled) {
    SpriteFixture f;
    const auto huge = f.sprites.sprite(kJoy, 400.0f, f.atlas);
    ASSERT_TRUE(huge.has_value());
    EXPECT_EQ(huge->entry.width, 256);
    EXPECT_FLOAT_EQ(huge->metrics.width, 400.0f);
    EXPECT_FALSE(f.sprites.wants_frame());
    EXPECT_FALSE(f.sprites.measure(kJoy, 0.0f).has_value());
    EXPECT_FALSE(f.sprites.measure(kJoy, -3.0f).has_value());
    EXPECT_FALSE(f.sprites.measure("", 16.0f).has_value());
}

TEST(EmojiSprites, EdgeBleedGivesTransparentNeighboursColourAndKeepsAlpha) {
    EmojiBitmap bitmap;
    bitmap.width = 3;
    bitmap.height = 1;
    bitmap.rgba = {0, 0, 0, 0, 200, 100, 50, 255, 0, 0, 0, 0};
    bleed_emoji_edges(bitmap);
    EXPECT_EQ(bitmap.rgba, (std::vector<uint8_t>{200, 100, 50, 0, 200, 100, 50, 255, 200, 100, 50, 0}));
    // A size that does not match its pixels is left alone.
    EmojiBitmap wrong;
    wrong.width = 4;
    wrong.height = 4;
    wrong.rgba = {1, 2, 3};
    bleed_emoji_edges(wrong);
    EXPECT_EQ(wrong.rgba.size(), 3u);
}

// --- In a scene --------------------------------------------------------------------------------

TEST(EmojiScene, OneSpritePerClusterOnTheBaseline) {
    SpriteFixture f;
    GlassScene scene;
    scene.reset(400.0f, 800.0f, 2.0f);
    const uint32_t clip = scene.push_clip({0.0f, 0.0f, 300.0f, 100.0f}, 8.0f);

    // Three clusters of a line at 16 points and two pixels per point: 32 pixels per em, the
    // baseline 60 pixels down, each pen position one advance after the last.
    float pen = 20.0f;
    for (const char* cluster : {kJoy, kFamily, kFlagCN}) {
        const auto sprite = f.sprites.sprite(cluster, 32.0f, f.atlas);
        ASSERT_TRUE(sprite.has_value());
        push_emoji_sprite(scene, *sprite, LayerSpace{}, pen, 60.0f, 2.0f, 0.5f, clip, true);
        pen += sprite->metrics.advance;
    }

    ASSERT_EQ(scene.poly_sprites.size(), 3u);
    EXPECT_TRUE(scene.mono_sprites.empty());
    for (size_t i = 0; i < 3; ++i) {
        const auto& sp = scene.poly_sprites[i];
        // Pen + left bearing, baseline - top, in points.
        EXPECT_FLOAT_EQ(sp.x, (20.0f + 40.0f * static_cast<float>(i) + 4.0f) / 2.0f);
        EXPECT_FLOAT_EQ(sp.y, (60.0f - 28.0f) / 2.0f);
        EXPECT_FLOAT_EQ(sp.w, 16.0f);
        EXPECT_FLOAT_EQ(sp.h, 16.0f);
        // The text's opacity and clip; a sprite has no colour to tint it with.
        EXPECT_FLOAT_EQ(sp.opacity, 0.5f);
        EXPECT_EQ(sp.clip_id, clip);
        EXPECT_FLOAT_EQ(sp.radius, 0.0f);
        EXPECT_FLOAT_EQ(sp.rotation, 0.0f);
        // The whole picture and nothing around it.
        EXPECT_FLOAT_EQ((sp.u1 - sp.u0) * static_cast<float>(TextAtlas::kColorAtlasSize), 32.0f);
        EXPECT_FLOAT_EQ((sp.v1 - sp.v0) * static_cast<float>(TextAtlas::kColorAtlasSize), 32.0f);
    }
    // Three different pictures.
    EXPECT_NE(scene.poly_sprites[0].u0, scene.poly_sprites[1].u0);
    EXPECT_NE(scene.poly_sprites[1].u0, scene.poly_sprites[2].u0);
    // One batch of the colour atlas, not an external texture.
    ASSERT_FALSE(scene.batches.empty());
    EXPECT_EQ(scene.batches.back().kind, BatchKind::PolySprite);
    EXPECT_EQ(scene.batches.back().count, 3u);
    EXPECT_EQ(scene.batches.back().texture_id, 0u);
}

TEST(EmojiScene, TheSceneHashFollowsThePictureAndItsPlaceInTheAtlas) {
    SpriteFixture f;
    const auto build = [&f](const char* cluster, float opacity) {
        GlassScene scene;
        scene.reset(400.0f, 800.0f, 2.0f);
        const auto sprite = f.sprites.sprite(cluster, 32.0f, f.atlas);
        EXPECT_TRUE(sprite.has_value());
        if (sprite) push_emoji_sprite(scene, *sprite, LayerSpace{}, 20.0f, 60.0f, 2.0f, opacity, 0, true);
        return scene.content_hash();
    };
    const uint64_t joy = build(kJoy, 1.0f);
    EXPECT_EQ(build(kJoy, 1.0f), joy);       // the same frame again
    EXPECT_NE(build(kFlagCN, 1.0f), joy);    // another picture at the same place on screen
    EXPECT_NE(build(kJoy, 0.5f), joy);       // the same picture fading
}

TEST(EmojiScene, SnappingAndScaling) {
    SpriteFixture f;
    GlassScene scene;
    scene.reset(400.0f, 800.0f, 3.0f);
    const auto sprite = f.sprites.sprite(kJoy, 24.0f, f.atlas);
    ASSERT_TRUE(sprite.has_value());
    // On whole pixels when asked to.
    push_emoji_sprite(scene, *sprite, LayerSpace{}, 10.4f, 50.6f, 3.0f, 1.0f, 0, true);
    // And where it is, under a scroll.
    push_emoji_sprite(scene, *sprite, LayerSpace{}, 10.4f, 50.6f, 3.0f, 1.0f, 0, false);
    // Nothing for a sprite that cannot be seen.
    push_emoji_sprite(scene, *sprite, LayerSpace{}, 10.4f, 50.6f, 3.0f, 0.0f, 0, true);
    ASSERT_EQ(scene.poly_sprites.size(), 2u);
    EXPECT_FLOAT_EQ(scene.poly_sprites[0].x, std::round(10.4f + 3.0f) / 3.0f);
    EXPECT_FLOAT_EQ(scene.poly_sprites[0].y, std::round(50.6f - 21.0f) / 3.0f);
    EXPECT_FLOAT_EQ(scene.poly_sprites[1].x, (10.4f + 3.0f) / 3.0f);
    EXPECT_FLOAT_EQ(scene.poly_sprites[1].y, (50.6f - 21.0f) / 3.0f);
    EXPECT_FLOAT_EQ(scene.poly_sprites[0].w, 8.0f);
}

// Under a transform the picture is laid out where it was and then scaled and turned with the text.
TEST(EmojiScene, ATransformCarriesThePictureWithTheText) {
    SpriteFixture f;
    GlassScene scene;
    scene.reset(400.0f, 800.0f, 2.0f);
    const auto sprite = f.sprites.sprite(kJoy, 32.0f, f.atlas);
    ASSERT_TRUE(sprite.has_value());
    push_emoji_sprite(scene, *sprite, LayerSpace{}, 20.0f, 60.0f, 2.0f, 1.0f, 0, true);
    const Rect frame{0.0f, 0.0f, 100.0f, 40.0f};
    push_emoji_sprite(scene, *sprite, LayerSpace{}.child(frame, {0, 0}, {2.0f, 2.0f}, 0.0f), 20.0f, 60.0f, 2.0f, 1.0f, 0, true);
    push_emoji_sprite(scene, *sprite, LayerSpace{}.child(frame, {0, 0}, {-1.0f, 1.0f}, 0.0f), 20.0f, 60.0f, 2.0f, 1.0f, 0, true);

    ASSERT_EQ(scene.poly_sprites.size(), 3u);
    const auto& plain = scene.poly_sprites[0];
    const auto& large = scene.poly_sprites[1];
    const auto& mirrored = scene.poly_sprites[2];
    EXPECT_FLOAT_EQ(large.w, plain.w * 2.0f);
    EXPECT_FLOAT_EQ(large.x, 50.0f + (plain.x - 50.0f) * 2.0f);
    EXPECT_FLOAT_EQ(large.y, 20.0f + (plain.y - 20.0f) * 2.0f);
    EXPECT_EQ(large.u0, plain.u0);
    EXPECT_FLOAT_EQ(mirrored.x, 100.0f - plain.x - plain.w);
    EXPECT_EQ(mirrored.u0, plain.u1);
    EXPECT_EQ(mirrored.v0, plain.v0);
}

} // namespace
} // namespace valdi_glass
