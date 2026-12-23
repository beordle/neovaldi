#include "valdi_glass/emoji_clusters.hpp"

#include <algorithm>

namespace valdi_glass {

namespace {

// Extended_Pictographic of Unicode 17.0 (emoji-data.txt), as inclusive ranges in order. The
// third field says whether the range also has Emoji_Presentation. Outside this table only the
// regional indicators and the emoji modifiers have Emoji_Presentation; both are handled by
// name below.
struct PictographRange {
    uint32_t first;
    uint32_t last;
    uint32_t emoji_presentation;
};

constexpr PictographRange kPictographs[] = {
    {0xA9, 0xA9, 0}, {0xAE, 0xAE, 0}, {0x203C, 0x203C, 0}, {0x2049, 0x2049, 0},
    {0x2122, 0x2122, 0}, {0x2139, 0x2139, 0}, {0x2194, 0x2199, 0}, {0x21A9, 0x21AA, 0},
    {0x231A, 0x231B, 1}, {0x2328, 0x2328, 0}, {0x23CF, 0x23CF, 0}, {0x23E9, 0x23EC, 1},
    {0x23ED, 0x23EF, 0}, {0x23F0, 0x23F0, 1}, {0x23F1, 0x23F2, 0}, {0x23F3, 0x23F3, 1},
    {0x23F8, 0x23FA, 0}, {0x24C2, 0x24C2, 0}, {0x25AA, 0x25AB, 0}, {0x25B6, 0x25B6, 0},
    {0x25C0, 0x25C0, 0}, {0x25FB, 0x25FC, 0}, {0x25FD, 0x25FE, 1}, {0x2600, 0x2604, 0},
    {0x260E, 0x260E, 0}, {0x2611, 0x2611, 0}, {0x2614, 0x2615, 1}, {0x2618, 0x2618, 0},
    {0x261D, 0x261D, 0}, {0x2620, 0x2620, 0}, {0x2622, 0x2623, 0}, {0x2626, 0x2626, 0},
    {0x262A, 0x262A, 0}, {0x262E, 0x262F, 0}, {0x2638, 0x263A, 0}, {0x2640, 0x2640, 0},
    {0x2642, 0x2642, 0}, {0x2648, 0x2653, 1}, {0x265F, 0x2660, 0}, {0x2663, 0x2663, 0},
    {0x2665, 0x2666, 0}, {0x2668, 0x2668, 0}, {0x267B, 0x267B, 0}, {0x267E, 0x267E, 0},
    {0x267F, 0x267F, 1}, {0x2692, 0x2692, 0}, {0x2693, 0x2693, 1}, {0x2694, 0x2697, 0},
    {0x2699, 0x2699, 0}, {0x269B, 0x269C, 0}, {0x26A0, 0x26A0, 0}, {0x26A1, 0x26A1, 1},
    {0x26A7, 0x26A7, 0}, {0x26AA, 0x26AB, 1}, {0x26B0, 0x26B1, 0}, {0x26BD, 0x26BE, 1},
    {0x26C4, 0x26C5, 1}, {0x26C8, 0x26C8, 0}, {0x26CE, 0x26CE, 1}, {0x26CF, 0x26CF, 0},
    {0x26D1, 0x26D1, 0}, {0x26D3, 0x26D3, 0}, {0x26D4, 0x26D4, 1}, {0x26E9, 0x26E9, 0},
    {0x26EA, 0x26EA, 1}, {0x26F0, 0x26F1, 0}, {0x26F2, 0x26F3, 1}, {0x26F4, 0x26F4, 0},
    {0x26F5, 0x26F5, 1}, {0x26F7, 0x26F9, 0}, {0x26FA, 0x26FA, 1}, {0x26FD, 0x26FD, 1},
    {0x2702, 0x2702, 0}, {0x2705, 0x2705, 1}, {0x2708, 0x2709, 0}, {0x270A, 0x270B, 1},
    {0x270C, 0x270D, 0}, {0x270F, 0x270F, 0}, {0x2712, 0x2712, 0}, {0x2714, 0x2714, 0},
    {0x2716, 0x2716, 0}, {0x271D, 0x271D, 0}, {0x2721, 0x2721, 0}, {0x2728, 0x2728, 1},
    {0x2733, 0x2734, 0}, {0x2744, 0x2744, 0}, {0x2747, 0x2747, 0}, {0x274C, 0x274C, 1},
    {0x274E, 0x274E, 1}, {0x2753, 0x2755, 1}, {0x2757, 0x2757, 1}, {0x2763, 0x2764, 0},
    {0x2795, 0x2797, 1}, {0x27A1, 0x27A1, 0}, {0x27B0, 0x27B0, 1}, {0x27BF, 0x27BF, 1},
    {0x2934, 0x2935, 0}, {0x2B05, 0x2B07, 0}, {0x2B1B, 0x2B1C, 1}, {0x2B50, 0x2B50, 1},
    {0x2B55, 0x2B55, 1}, {0x3030, 0x3030, 0}, {0x303D, 0x303D, 0}, {0x3297, 0x3297, 0},
    {0x3299, 0x3299, 0}, {0x1F004, 0x1F004, 1}, {0x1F02C, 0x1F02F, 0}, {0x1F094, 0x1F09F, 0},
    {0x1F0AF, 0x1F0B0, 0}, {0x1F0C0, 0x1F0C0, 0}, {0x1F0CF, 0x1F0CF, 1}, {0x1F0D0, 0x1F0D0, 0},
    {0x1F0F6, 0x1F0FF, 0}, {0x1F170, 0x1F171, 0}, {0x1F17E, 0x1F17F, 0}, {0x1F18E, 0x1F18E, 1},
    {0x1F191, 0x1F19A, 1}, {0x1F1AE, 0x1F1E5, 0}, {0x1F201, 0x1F201, 1}, {0x1F202, 0x1F20F, 0},
    {0x1F21A, 0x1F21A, 1}, {0x1F22F, 0x1F22F, 1}, {0x1F232, 0x1F236, 1}, {0x1F237, 0x1F237, 0},
    {0x1F238, 0x1F23A, 1}, {0x1F23C, 0x1F23F, 0}, {0x1F249, 0x1F24F, 0}, {0x1F250, 0x1F251, 1},
    {0x1F252, 0x1F25F, 0}, {0x1F266, 0x1F2FF, 0}, {0x1F300, 0x1F320, 1}, {0x1F321, 0x1F321, 0},
    {0x1F324, 0x1F32C, 0}, {0x1F32D, 0x1F335, 1}, {0x1F336, 0x1F336, 0}, {0x1F337, 0x1F37C, 1},
    {0x1F37D, 0x1F37D, 0}, {0x1F37E, 0x1F393, 1}, {0x1F396, 0x1F397, 0}, {0x1F399, 0x1F39B, 0},
    {0x1F39E, 0x1F39F, 0}, {0x1F3A0, 0x1F3CA, 1}, {0x1F3CB, 0x1F3CE, 0}, {0x1F3CF, 0x1F3D3, 1},
    {0x1F3D4, 0x1F3DF, 0}, {0x1F3E0, 0x1F3F0, 1}, {0x1F3F3, 0x1F3F3, 0}, {0x1F3F4, 0x1F3F4, 1},
    {0x1F3F5, 0x1F3F5, 0}, {0x1F3F7, 0x1F3F7, 0}, {0x1F3F8, 0x1F3FA, 1}, {0x1F400, 0x1F43E, 1},
    {0x1F43F, 0x1F43F, 0}, {0x1F440, 0x1F440, 1}, {0x1F441, 0x1F441, 0}, {0x1F442, 0x1F4FC, 1},
    {0x1F4FD, 0x1F4FD, 0}, {0x1F4FF, 0x1F53D, 1}, {0x1F549, 0x1F54A, 0}, {0x1F54B, 0x1F54E, 1},
    {0x1F550, 0x1F567, 1}, {0x1F56F, 0x1F570, 0}, {0x1F573, 0x1F579, 0}, {0x1F57A, 0x1F57A, 1},
    {0x1F587, 0x1F587, 0}, {0x1F58A, 0x1F58D, 0}, {0x1F590, 0x1F590, 0}, {0x1F595, 0x1F596, 1},
    {0x1F5A4, 0x1F5A4, 1}, {0x1F5A5, 0x1F5A5, 0}, {0x1F5A8, 0x1F5A8, 0}, {0x1F5B1, 0x1F5B2, 0},
    {0x1F5BC, 0x1F5BC, 0}, {0x1F5C2, 0x1F5C4, 0}, {0x1F5D1, 0x1F5D3, 0}, {0x1F5DC, 0x1F5DE, 0},
    {0x1F5E1, 0x1F5E1, 0}, {0x1F5E3, 0x1F5E3, 0}, {0x1F5E8, 0x1F5E8, 0}, {0x1F5EF, 0x1F5EF, 0},
    {0x1F5F3, 0x1F5F3, 0}, {0x1F5FA, 0x1F5FA, 0}, {0x1F5FB, 0x1F64F, 1}, {0x1F680, 0x1F6C5, 1},
    {0x1F6CB, 0x1F6CB, 0}, {0x1F6CC, 0x1F6CC, 1}, {0x1F6CD, 0x1F6CF, 0}, {0x1F6D0, 0x1F6D2, 1},
    {0x1F6D5, 0x1F6D8, 1}, {0x1F6D9, 0x1F6DB, 0}, {0x1F6DC, 0x1F6DF, 1}, {0x1F6E0, 0x1F6E5, 0},
    {0x1F6E9, 0x1F6E9, 0}, {0x1F6EB, 0x1F6EC, 1}, {0x1F6ED, 0x1F6F0, 0}, {0x1F6F3, 0x1F6F3, 0},
    {0x1F6F4, 0x1F6FC, 1}, {0x1F6FD, 0x1F6FF, 0}, {0x1F7DA, 0x1F7DF, 0}, {0x1F7E0, 0x1F7EB, 1},
    {0x1F7EC, 0x1F7EF, 0}, {0x1F7F0, 0x1F7F0, 1}, {0x1F7F1, 0x1F7FF, 0}, {0x1F80C, 0x1F80F, 0},
    {0x1F848, 0x1F84F, 0}, {0x1F85A, 0x1F85F, 0}, {0x1F888, 0x1F88F, 0}, {0x1F8AE, 0x1F8AF, 0},
    {0x1F8BC, 0x1F8BF, 0}, {0x1F8C2, 0x1F8CF, 0}, {0x1F8D9, 0x1F8FF, 0}, {0x1F90C, 0x1F93A, 1},
    {0x1F93C, 0x1F945, 1}, {0x1F947, 0x1F9FF, 1}, {0x1FA58, 0x1FA5F, 0}, {0x1FA6E, 0x1FA6F, 0},
    {0x1FA70, 0x1FA7C, 1}, {0x1FA7D, 0x1FA7F, 0}, {0x1FA80, 0x1FA8A, 1}, {0x1FA8B, 0x1FA8D, 0},
    {0x1FA8E, 0x1FAC6, 1}, {0x1FAC7, 0x1FAC7, 0}, {0x1FAC8, 0x1FAC8, 1}, {0x1FAC9, 0x1FACC, 0},
    {0x1FACD, 0x1FADC, 1}, {0x1FADD, 0x1FADE, 0}, {0x1FADF, 0x1FAEA, 1}, {0x1FAEB, 0x1FAEE, 0},
    {0x1FAEF, 0x1FAF8, 1}, {0x1FAF9, 0x1FAFF, 0}, {0x1FC00, 0x1FFFD, 0},
};

constexpr uint32_t kFirstPictograph = 0xA9;
constexpr uint32_t kLastBmpPictograph = 0x3299;
constexpr uint32_t kFirstAstralPictograph = 0x1F000;
constexpr uint32_t kLastPictograph = 0x1FFFD;

constexpr uint32_t kZeroWidthJoiner = 0x200D;
constexpr uint32_t kTextSelector = 0xFE0E;
constexpr uint32_t kEmojiSelector = 0xFE0F;
constexpr uint32_t kEnclosingKeycap = 0x20E3;
constexpr uint32_t kReplacement = 0xFFFD;

const PictographRange* find_pictograph(uint32_t c) {
    // Most text is rejected here: ASCII and Latin-1 below the first entry, and everything from
    // the CJK ideographs up to the emoji planes.
    if (c < kFirstPictograph || c > kLastPictograph || (c > kLastBmpPictograph && c < kFirstAstralPictograph)) {
        return nullptr;
    }
    const auto* end = std::end(kPictographs);
    const auto* it = std::lower_bound(
        std::begin(kPictographs), end, c, [](const PictographRange& range, uint32_t value) { return range.last < value; });
    return it != end && it->first <= c ? it : nullptr;
}

constexpr bool is_regional_indicator(uint32_t c) {
    return c >= 0x1F1E6 && c <= 0x1F1FF;
}

constexpr bool is_emoji_modifier(uint32_t c) {
    return c >= 0x1F3FB && c <= 0x1F3FF;
}

constexpr bool is_keycap_base(uint32_t c) {
    return (c >= '0' && c <= '9') || c == '#' || c == '*';
}

constexpr bool is_control(uint32_t c) {
    return c < 0x20 || (c >= 0x7F && c <= 0x9F) || c == 0x2028 || c == 0x2029;
}

// What joins the character before it, ZERO WIDTH JOINER aside (UAX #29 Extend): the subset
// listed in the header.
constexpr bool is_extend(uint32_t c) {
    return (c >= 0x0300 && c <= 0x036F) ||   // combining diacritical marks
           (c >= 0x1AB0 && c <= 0x1AFF) ||   // extended
           (c >= 0x1DC0 && c <= 0x1DFF) ||   // supplement
           (c >= 0x20D0 && c <= 0x20FF) ||   // for symbols, with the enclosing keycap
           (c >= 0xFE20 && c <= 0xFE2F) ||   // half marks
           c == 0x200C ||                    // zero width non-joiner
           (c >= 0xFE00 && c <= 0xFE0F) ||   // variation selectors
           (c >= 0xE0100 && c <= 0xE01EF) || // variation selectors supplement
           (c >= 0xE0020 && c <= 0xE007F) || // tags
           is_emoji_modifier(c);
}

// How many bytes the UTF-8 sequence with this first byte takes, and how many UTF-16 code units
// its code point: the same reading as EditableTextLayer's.
constexpr size_t utf8_sequence_length(unsigned char lead) {
    return lead < 0x80 ? 1 : (lead >= 0xF0 ? 4 : (lead >= 0xE0 ? 3 : 2));
}

constexpr int32_t utf16_units(unsigned char lead) {
    return lead >= 0xF0 ? 2 : 1;
}

struct DecodedCodePoint {
    uint32_t value;
    uint32_t utf8_begin;
    uint32_t utf8_end;
    int32_t utf16_begin;
};

std::vector<DecodedCodePoint> decode(std::string_view utf8) {
    std::vector<DecodedCodePoint> out;
    out.reserve(utf8.size());
    int32_t units = 0;
    for (size_t i = 0; i < utf8.size();) {
        const auto lead = static_cast<unsigned char>(utf8[i]);
        const size_t wanted = utf8_sequence_length(lead);
        const size_t length = std::min(wanted, utf8.size() - i);
        uint32_t value = kReplacement;
        const bool lead_is_valid = lead < 0x80 || (lead >= 0xC2 && lead <= 0xF4);
        if (lead_is_valid && length == wanted) {
            value = wanted == 1 ? lead : (lead & (0xFFu >> (wanted + 1)));
            for (size_t k = 1; k < wanted; ++k) {
                const auto next = static_cast<unsigned char>(utf8[i + k]);
                if ((next & 0xC0) != 0x80) {
                    value = kReplacement;
                    break;
                }
                value = (value << 6) | (next & 0x3Fu);
            }
            // Overlong forms, surrogates and what lies past the last code point are not text.
            constexpr uint32_t kSmallest[] = {0, 0, 0x80, 0x800, 0x10000};
            if (value < kSmallest[wanted] || value > 0x10FFFF || (value >= 0xD800 && value <= 0xDFFF)) {
                value = kReplacement;
            }
        }
        out.push_back({value, static_cast<uint32_t>(i), static_cast<uint32_t>(i + length), units});
        units += utf16_units(lead);
        i += length;
    }
    return out;
}

} // namespace

bool is_extended_pictographic(uint32_t code_point) {
    return find_pictograph(code_point) != nullptr;
}

bool has_emoji_presentation(uint32_t code_point) {
    if (is_regional_indicator(code_point) || is_emoji_modifier(code_point)) {
        return true;
    }
    const auto* range = find_pictograph(code_point);
    return range != nullptr && range->emoji_presentation != 0;
}

size_t grapheme_cluster_length(const uint32_t* code_points, size_t count) {
    if (count == 0) {
        return 0;
    }
    const uint32_t first = code_points[0];
    if (first == 0x0D && count > 1 && code_points[1] == 0x0A) {
        return 2;
    }
    if (is_control(first)) {
        return 1;
    }
    size_t length = 1;
    if (is_regional_indicator(first) && count > 1 && is_regional_indicator(code_points[1])) {
        length = 2;
    }
    // A joiner joins the next pictograph only right after a pictograph and what extends it
    // (GB11): Pictograph, then PictographJoiner, then the next pictograph.
    enum class Join { None, Pictograph, PictographJoiner };
    Join join = length == 1 && is_extended_pictographic(first) ? Join::Pictograph : Join::None;
    while (length < count) {
        const uint32_t c = code_points[length];
        if (c == kZeroWidthJoiner) {
            join = join == Join::Pictograph ? Join::PictographJoiner : Join::None;
        } else if (is_extend(c)) {
            join = join == Join::Pictograph ? Join::Pictograph : Join::None;
        } else if (join == Join::PictographJoiner && is_extended_pictographic(c)) {
            join = Join::Pictograph;
        } else {
            break;
        }
        ++length;
    }
    return length;
}

bool is_emoji_cluster(const uint32_t* code_points, size_t length) {
    if (length == 0) {
        return false;
    }
    const uint32_t first = code_points[0];
    if (is_regional_indicator(first)) {
        // A flag is a pair; one indicator alone is a letter in a box, which fonts draw.
        return length >= 2 && is_regional_indicator(code_points[1]);
    }
    if (is_keycap_base(first)) {
        return std::find(code_points + 1, code_points + length, kEnclosingKeycap) != code_points + length;
    }
    if (is_emoji_modifier(first)) {
        return true;
    }
    const auto* range = find_pictograph(first);
    if (range == nullptr) {
        return false;
    }
    if (length > 1 && code_points[1] == kTextSelector) {
        return false;
    }
    if (range->emoji_presentation != 0) {
        return true;
    }
    for (size_t i = 1; i < length; ++i) {
        const uint32_t c = code_points[i];
        if (c == kEmojiSelector || c == kZeroWidthJoiner || is_emoji_modifier(c)) {
            return true;
        }
    }
    return false;
}

size_t emoji_cluster_length(const uint32_t* code_points, size_t count) {
    if (count == 0) {
        return 0;
    }
    // Only these start an emoji, so everything else is turned away before its cluster is read.
    const uint32_t first = code_points[0];
    if (!is_keycap_base(first) && find_pictograph(first) == nullptr && !is_regional_indicator(first) &&
        !is_emoji_modifier(first)) {
        return 0;
    }
    const size_t length = grapheme_cluster_length(code_points, count);
    return is_emoji_cluster(code_points, length) ? length : 0;
}

std::vector<TextCluster> segment_clusters(std::string_view utf8) {
    const auto decoded = decode(utf8);
    std::vector<uint32_t> values(decoded.size());
    for (size_t i = 0; i < decoded.size(); ++i) {
        values[i] = decoded[i].value;
    }
    std::vector<TextCluster> clusters;
    clusters.reserve(decoded.size());
    int32_t total_units = 0;
    if (!decoded.empty()) {
        const auto& last = decoded.back();
        total_units = last.utf16_begin + utf16_units(static_cast<unsigned char>(utf8[last.utf8_begin]));
    }
    for (size_t i = 0; i < decoded.size();) {
        const size_t length = grapheme_cluster_length(values.data() + i, values.size() - i);
        const size_t next = i + length;
        TextCluster cluster;
        cluster.utf8_begin = decoded[i].utf8_begin;
        cluster.utf8_end = decoded[next - 1].utf8_end;
        cluster.utf16_begin = decoded[i].utf16_begin;
        cluster.utf16_end = next < decoded.size() ? decoded[next].utf16_begin : total_units;
        cluster.emoji = is_emoji_cluster(values.data() + i, length);
        clusters.push_back(cluster);
        i = next;
    }
    return clusters;
}

int32_t cluster_boundary_at_or_before(std::string_view utf8, int32_t offset) {
    int32_t boundary = 0;
    for (const auto& cluster : segment_clusters(utf8)) {
        if (cluster.utf16_end > offset) {
            break;
        }
        boundary = cluster.utf16_end;
    }
    return boundary;
}

int32_t next_cluster_boundary(std::string_view utf8, int32_t offset) {
    int32_t end = 0;
    for (const auto& cluster : segment_clusters(utf8)) {
        end = cluster.utf16_end;
        if (end > offset) {
            break;
        }
    }
    return end;
}

int32_t previous_cluster_boundary(std::string_view utf8, int32_t offset) {
    int32_t boundary = 0;
    for (const auto& cluster : segment_clusters(utf8)) {
        if (cluster.utf16_end >= offset) {
            break;
        }
        boundary = cluster.utf16_end;
    }
    return boundary;
}

std::string erase_cluster_before(std::string_view utf8, int32_t offset, int32_t* out_offset) {
    std::string out(utf8);
    const auto clusters = segment_clusters(utf8);
    if (!clusters.empty()) {
        offset = std::min(offset, clusters.back().utf16_end);
    }
    int32_t caret = 0;
    for (const auto& cluster : clusters) {
        if (cluster.utf16_begin >= offset) {
            break;
        }
        caret = cluster.utf16_begin;
        if (cluster.utf16_end >= offset) {
            out.erase(cluster.utf8_begin, cluster.utf8_end - cluster.utf8_begin);
            if (out_offset != nullptr) {
                *out_offset = caret;
            }
            return out;
        }
        caret = cluster.utf16_end;
    }
    // Nothing before the caret: at the start of the text, or of an empty one.
    if (out_offset != nullptr) {
        *out_offset = caret;
    }
    return out;
}

} // namespace valdi_glass
