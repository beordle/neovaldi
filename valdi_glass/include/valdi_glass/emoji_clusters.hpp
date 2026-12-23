#pragma once

#include <cstddef>
#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

// Where text divides into the units a reader takes for one character, as far as emoji need it,
// and which of those units are colour emoji.
//
// This is the part of UAX #29 (extended grapheme clusters) that emoji sequences rest on, with
// the properties of Unicode 17.0: CR LF, regional-indicator pairs (flags), a pictograph joined
// to the next by ZERO WIDTH JOINER (families, professions), and what attaches to the character
// before it: variation selectors, emoji modifiers (skin tones), the enclosing keycap, tag
// characters (subdivision flags) and the combining-mark blocks. Not covered: Hangul syllables,
// Indic conjuncts, prepended and spacing marks, and combining marks outside those blocks. Text
// that needs them still divides at code points there, as it did before.
namespace valdi_glass {

// Extended_Pictographic=Yes.
bool is_extended_pictographic(uint32_t code_point);
// Emoji_Presentation=Yes: shown as a colour emoji without a variation selector.
bool has_emoji_presentation(uint32_t code_point);

// How many code points the cluster at the start of `code_points` takes. At least 1 when
// `count` is not 0.
size_t grapheme_cluster_length(const uint32_t* code_points, size_t count);

// Whether a cluster is one a platform shows as a colour emoji. A character that defaults to
// text presentation (©, ™, ☺, a digit) is one only with VARIATION SELECTOR-16, a skin tone, a
// keycap or a joiner after it; a character that defaults to emoji presentation is not one with
// VARIATION SELECTOR-15 after it.
bool is_emoji_cluster(const uint32_t* code_points, size_t length);

// The length of the cluster at the start of `code_points` when it is a colour emoji, else 0.
size_t emoji_cluster_length(const uint32_t* code_points, size_t count);

// One cluster of a UTF-8 string, in bytes and in UTF-16 code units, which is how text fields
// count offsets.
struct TextCluster {
    uint32_t utf8_begin = 0;
    uint32_t utf8_end = 0;
    int32_t utf16_begin = 0;
    int32_t utf16_end = 0;
    bool emoji = false;
};

// The clusters of `utf8`, in order and without gaps. Bytes that are not UTF-8 are taken as
// U+FFFD and never joined to anything; a sequence's length is read off its first byte, the way
// snap_drawing's EditableTextLayer counts offsets, so that both agree on every string.
std::vector<TextCluster> segment_clusters(std::string_view utf8);

// The cluster boundary at or before UTF-16 offset `offset`: where a caret asked to stand inside
// a cluster stands instead.
int32_t cluster_boundary_at_or_before(std::string_view utf8, int32_t offset);
// Where a caret at `offset` goes with one step right, and with one step left.
int32_t next_cluster_boundary(std::string_view utf8, int32_t offset);
int32_t previous_cluster_boundary(std::string_view utf8, int32_t offset);
// What a backspace with the caret at `offset` leaves: the text without the cluster that ends at
// or spans the caret. `out_offset` is where the caret then stands.
std::string erase_cluster_before(std::string_view utf8, int32_t offset, int32_t* out_offset = nullptr);

} // namespace valdi_glass
