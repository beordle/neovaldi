//
//  TextCaretMap.hpp
//  snap_drawing
//

#pragma once

#include "snap_drawing/cpp/Text/TextLayout.hpp"
#include "snap_drawing/cpp/Utils/Aliases.hpp"
#include "snap_drawing/cpp/Utils/Geometry.hpp"

#include <cstdint>
#include <vector>

namespace snap::drawing {

/** A line of a laid out text, from its top to where the next one starts. */
struct TextCaretLine {
    Scalar top = 0;
    Scalar bottom = 0;
    /** Where the caret stands when nothing is on the line. */
    Scalar emptyX = 0;
};

/**
 * What a caret goes before or after but never inside: a character, with the marks that attach to it, or a whole emoji.
 * Whitespace that a line break swallowed and newlines have no width, at the end of the line they are on.
 */
struct TextCaretCluster {
    // UTF-16 code units, which is how input methods count
    int32_t start = 0;
    int32_t end = 0;
    size_t line = 0;
    Scalar left = 0;
    Scalar right = 0;
    bool isRightToLeft = false;
    bool isNewline = false;
    // Whether the text layout gave the cluster a place of its own
    bool isPlaced = false;
};

/** A move of the caret by the lines the text is laid out on, as the vertical arrows, Home and End make. */
enum class TextCaretMotion {
    PreviousLine = 0,
    NextLine = 1,
    LineStart = 2,
    LineEnd = 3,
};

/**
 * Where each offset of a laid out text is, in the coordinates of its TextLayout: for the caret, the selection, and
 * finding the offset under a finger. Made by TextLayoutBuilder. Offsets are in UTF-16 code units; one inside a cluster
 * counts as the cluster's start.
 */
class TextCaretMap : public Valdi::SimpleRefCountable {
public:
    /** `clusters` are in logical order and without gaps, and name lines that exist. */
    TextCaretMap(std::vector<TextCaretLine>&& lines, std::vector<TextCaretCluster>&& clusters);
    ~TextCaretMap() override;

    /** The map of a text without characters: one line, for the caret to stand on. */
    static Ref<TextCaretMap> makeForEmptyText(TextAlign textAlign, Scalar containerWidth, const LineMetrics& metrics);

    /** Where an empty line starts, which is also where the first character typed on it appears. */
    static Scalar resolveEmptyLineX(TextAlign textAlign, Scalar containerWidth);

    /** A rectangle without width, as tall as the line the caret at `offset` is on. */
    Rect getCaretRect(int32_t offset) const;

    /**
     * One rectangle for each line that text from `start` to `end` is on. A line whose newline is in the range extends a
     * little past its text, so that an empty line shows as selected.
     */
    std::vector<Rect> getRangeRects(int32_t start, int32_t end) const;

    /** The offset nearest to `point` on the line at its height, or on the first or last line above or below them. */
    int32_t getOffsetAtPoint(Point point) const;

    /**
     * The offset the caret at `offset` moves to. To another line it goes as near to `x` as that line has an offset, and
     * past the first or last line to the start or end of the text. Unlike getOffsetAtPoint, it never answers with the
     * offset after the last character of a line that is cut between two characters: its caret stands on the line below.
     */
    int32_t getOffsetAfterMotion(int32_t offset, TextCaretMotion motion, Scalar x) const;

    Scalar getHeight() const;

    const std::vector<TextCaretLine>& getLines() const;
    const std::vector<TextCaretCluster>& getClusters() const;

private:
    std::vector<TextCaretLine> _lines;
    std::vector<TextCaretCluster> _clusters;

    struct CaretPlace {
        size_t line = 0;
        Scalar x = 0;
    };

    /** Where the caret stands. There must be a line. */
    CaretPlace getCaretPlace(int32_t offset) const;
    int32_t getNearestOffsetOnLine(size_t line, Scalar x, bool caretStaysOnLine) const;
};

} // namespace snap::drawing
