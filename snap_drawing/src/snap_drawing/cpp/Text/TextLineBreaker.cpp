//
//  TextLineBreaker.cpp
//  snap_drawing
//

#include "snap_drawing/cpp/Text/TextLineBreaker.hpp"
#include "snap_drawing/cpp/Text/Unicode.hpp"

namespace snap::drawing {

namespace {

// Characters of scripts that are written without spaces, which a line may break
// between.
bool isIdeographic(Character c) {
    return (c >= 0x2E80 && c <= 0x9FFF) || // CJK radicals, punctuation, kana,
                                           // bopomofo, ideographs
           (c >= 0xA960 && c <= 0xA97F) || // Hangul Jamo Extended-A
           (c >= 0xAC00 && c <= 0xD7FF) || // Hangul syllables
           (c >= 0xF900 && c <= 0xFAFF) || // CJK compatibility ideographs
           (c >= 0xFE30 && c <= 0xFE4F) || // CJK compatibility forms
           (c >= 0xFF00 && c <= 0xFFEF) || // Fullwidth and halfwidth forms
           (c >= 0x20000 && c <= 0x3FFFF); // CJK ideograph extensions
}

// Punctuation that closes what is before it, and small kana: neither starts a
// line.
bool cannotStartLine(Character c) {
    switch (c) {
        case '!':
        case ')':
        case ',':
        case '.':
        case ':':
        case ';':
        case '?':
        case ']':
        case '}':
        case '%':
        case 0x2019: // RIGHT SINGLE QUOTATION MARK
        case 0x201D: // RIGHT DOUBLE QUOTATION MARK
        case 0x2026: // HORIZONTAL ELLIPSIS
        case 0x3001: // IDEOGRAPHIC COMMA
        case 0x3002: // IDEOGRAPHIC FULL STOP
        case 0x3005: // IDEOGRAPHIC ITERATION MARK
        case 0x3009:
        case 0x300B:
        case 0x300D:
        case 0x300F:
        case 0x3011:
        case 0x3015:
        case 0x3017:
        case 0x3041: // small hiragana
        case 0x3043:
        case 0x3045:
        case 0x3047:
        case 0x3049:
        case 0x3063:
        case 0x3083:
        case 0x3085:
        case 0x3087:
        case 0x30A1: // small katakana
        case 0x30A3:
        case 0x30A5:
        case 0x30A7:
        case 0x30A9:
        case 0x30C3:
        case 0x30E3:
        case 0x30E5:
        case 0x30E7:
        case 0x30FB: // KATAKANA MIDDLE DOT
        case 0x30FC: // PROLONGED SOUND MARK
        case 0xFF01:
        case 0xFF05:
        case 0xFF09:
        case 0xFF0C:
        case 0xFF0E:
        case 0xFF1A:
        case 0xFF1B:
        case 0xFF1F:
        case 0xFF3D:
        case 0xFF5D:
            return true;
        default:
            return false;
    }
}

// Punctuation that opens what is after it, which doesn't end a line.
bool cannotEndLine(Character c) {
    switch (c) {
        case '(':
        case '[':
        case '{':
        case 0x2018: // LEFT SINGLE QUOTATION MARK
        case 0x201C: // LEFT DOUBLE QUOTATION MARK
        case 0x3008:
        case 0x300A:
        case 0x300C:
        case 0x300E:
        case 0x3010:
        case 0x3014:
        case 0x3016:
        case 0xFF08:
        case 0xFF3B:
        case 0xFF5B:
            return true;
        default:
            return false;
    }
}

bool canBreakBetween(Character before, Character after) {
    return (isIdeographic(before) || isIdeographic(after)) && !cannotEndLine(before) && !cannotStartLine(after);
}

} // namespace

bool canBreakLineBetween(Character before, Character after) {
    return Unicode::isBreakingWhitespace(before) || Unicode::isBreakingWhitespace(after) || Unicode::isNewline(after) ||
           canBreakBetween(before, after);
}

LineBreakResult breakLine(const ShapedGlyph* begin,
                          const ShapedGlyph* end,
                          LineBreakStrategy strategy,
                          Scalar containerWidth,
                          Scalar accumulatedWidth) {
    const auto* it = begin;
    // The last iterator that we can safely break on
    const auto* lastSafeBreakIt = it;
    // The last glyph of its own a word longer than the line may be cut before
    const auto* lastCharacterBreakIt = it;
    // The same, where the letters on both sides were set for each other, as those of a kerned pair are
    const auto* lastGlyphBreakIt = it;
    const auto lineWasEmpty = accumulatedWidth == 0;
    auto prevWasWhitespace = false;

    while (it < end) {
        if (Unicode::isNewline(it->character())) {
            return LineBreakResult(it, it + 1, true, true);
        }

        accumulatedWidth += it->advanceX;

        auto isWhitespace = Unicode::isBreakingWhitespace(it->character());

        switch (strategy) {
            case LineBreakStrategy::ByWord:
                if (isWhitespace) {
                    if (!prevWasWhitespace) {
                        lastSafeBreakIt = it;
                    }
                } else if (it != begin && !prevWasWhitespace && !it->unsafeToBreak() && it->advanceX > 0 &&
                           canBreakBetween((it - 1)->character(), it->character())) {
                    lastSafeBreakIt = it;
                }
                break;
            case LineBreakStrategy::ByCharacter:
                if (!it->unsafeToBreak() && !prevWasWhitespace) {
                    lastSafeBreakIt = it;
                }
                break;
            case LineBreakStrategy::ByWordOrCharacter:
                if (isWhitespace) {
                    if (!prevWasWhitespace) {
                        lastSafeBreakIt = it;
                    }
                } else if (it != begin && !prevWasWhitespace && it->advanceX > 0) {
                    lastGlyphBreakIt = it;
                    if (it->unsafeToBreak()) {
                        break;
                    }
                    lastCharacterBreakIt = it;
                    if (canBreakBetween((it - 1)->character(), it->character())) {
                        lastSafeBreakIt = it;
                    }
                }
                break;
        }

        if (accumulatedWidth > containerWidth) {
            // Reached the end of our container

            if (strategy == LineBreakStrategy::ByWordOrCharacter && !isWhitespace && lastSafeBreakIt == begin &&
                lineWasEmpty) {
                // Nothing on this line to break after: the word is cut where it reaches the edge. A line holds at least
                // one character, however narrow it is.
                const auto* cut = lastCharacterBreakIt == begin ? lastGlyphBreakIt : lastCharacterBreakIt;
                if (cut == begin) {
                    prevWasWhitespace = false;
                    it++;
                    continue;
                }
                return LineBreakResult(cut, cut, true, false);
            }

            if (!isWhitespace) {
                // If we are not in a whitespace, we move back the iterator down to our first safe breaking point in
                // order to consume all the breaking whitespaces that might be there. This is to set our next iterator
                // on the first word instead of having leading whitespaces.
                it = lastSafeBreakIt;
            }

            // Eat up all the trailing whitespaces
            while (it < end && Unicode::isBreakingWhitespace(it->character())) {
                it++;
            }

            if (strategy == LineBreakStrategy::ByWordOrCharacter && it < end && Unicode::isNewline(it->character())) {
                // The line ends with the newline after its last whitespaces, and not once more after them.
                return LineBreakResult(lastSafeBreakIt, it + 1, true, true);
            }

            return LineBreakResult(lastSafeBreakIt, it, true, false);
        }

        prevWasWhitespace = isWhitespace;
        it++;
    }

    return LineBreakResult(it, it, false, false);
}

} // namespace snap::drawing
