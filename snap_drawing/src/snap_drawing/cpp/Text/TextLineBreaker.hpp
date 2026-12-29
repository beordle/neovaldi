//
//  TextLineBreaker.hpp
//  snap_drawing
//

#pragma once

#include "snap_drawing/cpp/Text/TextLayout.hpp"
#include "snap_drawing/cpp/Text/TextShaper.hpp"

namespace snap::drawing {

struct LineBreakResult {
    const ShapedGlyph* end;
    const ShapedGlyph* next;
    bool reachedEndLine;
    bool brokenByNewLineCharacter;

    constexpr LineBreakResult(const ShapedGlyph* end,
                              const ShapedGlyph* next,
                              bool reachedEndLine,
                              bool brokenByNewLineCharacter)
        : end(end),
          next(next),
          reachedEndLine(reachedEndLine),
          brokenByNewLineCharacter(brokenByNewLineCharacter) {
    }
};

/**
 * Whether a line may end after one character, and the next begin with the other, that follows it.
 */
bool canBreakLineBetween(Character before, Character after);

/**
 * How many of the glyphs from `begin` go on a line of `containerWidth` that already holds `accumulatedWidth`: up to
 * `end`, with `next` the first glyph of the line after.
 */
LineBreakResult breakLine(const ShapedGlyph* begin,
                          const ShapedGlyph* end,
                          LineBreakStrategy strategy,
                          Scalar containerWidth,
                          Scalar accumulatedWidth);

} // namespace snap::drawing
