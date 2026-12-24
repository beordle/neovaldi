//
//  TextLayoutBuilderCaretMap.cpp
//  snap_drawing
//
//  The part of TextLayoutBuilder that says where each character of a layout
//  went. It reads the glyphs, runs and segments the builder ended up with, so
//  that breaking, aligning and reordering lines is decided in one place.
//

#include "snap_drawing/cpp/Text/TextCaretMap.hpp"
#include "snap_drawing/cpp/Text/TextLayoutBuilder.hpp"
#include "snap_drawing/cpp/Text/Unicode.hpp"

#ifdef SNAP_DRAWING_BACKEND_GLASS
#include "valdi_glass/emoji_clusters.hpp"
#endif

#include <algorithm>

namespace snap::drawing {

namespace {

// Where a glyph, or the character it stands for, was placed. Line numbers start
// at 1; 0 is nowhere.
struct Placement {
    size_t lineNumber = 0;
    Scalar left = 0;
    Scalar right = 0;
    bool isRightToLeft = false;

    void join(const Placement& other) {
        if (other.lineNumber == 0) {
            return;
        }
        if (lineNumber == 0) {
            *this = other;
        } else if (lineNumber == other.lineNumber) {
            left = std::min(left, other.left);
            right = std::max(right, other.right);
        }
    }

    // The share of character `index` among `count` that one glyph stands for, as a ligature does.
    Placement share(size_t index, size_t count) const {
        auto out = *this;
        const auto width = (right - left) / static_cast<Scalar>(count);
        const auto position = static_cast<Scalar>(isRightToLeft ? count - 1 - index : index);
        out.left = left + width * position;
        out.right = out.left + width;
        return out;
    }
};

int32_t utf16LengthOf(Character character) {
    return character >= 0x10000 ? 2 : 1;
}

size_t clusterLength(const Character* characters, size_t length) {
#ifdef SNAP_DRAWING_BACKEND_GLASS
    static_assert(sizeof(Character) == sizeof(uint32_t));
    return std::max<size_t>(valdi_glass::grapheme_cluster_length(characters, length), 1);
#else
    size_t count = 1;
    while (count < length && Unicode::isUnbreakableMarker(characters[count])) {
        count++;
    }
    return count;
#endif
}

} // namespace

void TextLayoutBuilder::setIncludeCaretMap(bool includeCaretMap) {
    _includeCaretMap = includeCaretMap;
}

void TextLayoutBuilder::appendShapedRunForCaretMap(const Character* characters,
                                                   size_t charactersLength,
                                                   const ShapeResult& shapeResult) {
    auto& run = _shapedRuns.emplace_back();
    run.charactersStart = static_cast<size_t>(characters - _characters.data());
    run.charactersEnd = run.charactersStart + charactersLength;
    run.glyphsStart = static_cast<size_t>(shapeResult.glyphsStart - _glyphs.data());
    run.glyphsEnd = static_cast<size_t>(shapeResult.glyphsEnd - _glyphs.data());
}

Ref<TextCaretMap> TextLayoutBuilder::makeCaretMap(
    Scalar containerWidth, const Valdi::Function<Scalar(size_t)>& getLineHorizontalOffset) const {
    const auto emptyX = TextCaretMap::resolveEmptyLineX(_textAlign, containerWidth);

    // 1. Where each glyph is, and which lines have any. A line's bottom stays at its top until its height is known.
    std::vector<Placement> glyphPlacements(_glyphs.size());
    std::vector<TextCaretLine> lines;
    std::vector<bool> lineHasText;
    const auto growLines = [&](size_t count) {
        if (lines.size() < count) {
            lines.resize(count, TextCaretLine{0, 0, emptyX});
            lineHasText.resize(count, false);
        }
    };

    for (const auto& segment : _segments) {
        growLines(segment.lineNumber);
        auto& line = lines[segment.lineNumber - 1];
        line.top = segment.drawPosition.y;
        line.bottom = std::max(line.bottom, line.top + segment.lineMetrics.height());
        lineHasText[segment.lineNumber - 1] = true;

        auto x = segment.drawPosition.x + getLineHorizontalOffset(segment.lineNumber);
        if (const auto* backgroundStyle = getBackgroundStyle(segment.backgroundStyleIndex)) {
            x += backgroundStyle->padding.left;
        }
        for (size_t i = 0; i < segment.glyphsCount; i++) {
            // Drawn from left to right, which for a right-to-left segment is from its last glyph
            const auto glyphIndex = segment.glyphsStart + (segment.isRightToLeft ? segment.glyphsCount - 1 - i : i);
            const auto right = x + _glyphs[glyphIndex].advanceX;
            glyphPlacements[glyphIndex] = Placement{segment.lineNumber, x, right, segment.isRightToLeft};
            x = right;
        }
    }

    // 2. Where each character is. A glyph only knows the first character it was shaped from, so the two are walked
    // side by side.
    std::vector<Placement> characterPlacements(_characters.size());
    for (const auto& run : _shapedRuns) {
        auto current = run.charactersStart;
        auto currentPlacement = Placement();
        const auto finishCurrent = [&](size_t next) {
            const auto count = next - current;
            for (size_t i = 0; i < count; i++) {
                characterPlacements[current + i] =
                    currentPlacement.lineNumber == 0 ? currentPlacement : currentPlacement.share(i, count);
            }
        };
        for (auto glyphIndex = run.glyphsStart; glyphIndex < run.glyphsEnd; glyphIndex++) {
            const auto character = _glyphs[glyphIndex].character();
            if (glyphIndex != run.glyphsStart) {
                auto next = current + 1;
                if (next < run.charactersEnd && _characters[next] != character && _characters[current] != character) {
                    // The glyph before stood for several characters
                    while (next < run.charactersEnd && _characters[next] != character) {
                        next++;
                    }
                }
                if (next < run.charactersEnd && _characters[next] == character) {
                    finishCurrent(next);
                    current = next;
                    currentPlacement = Placement();
                }
            }
            currentPlacement.join(glyphPlacements[glyphIndex]);
        }
        finishCurrent(run.charactersEnd);
    }

    // 3. The clusters in logical order, and with them the lines that have no text.
    std::vector<TextCaretCluster> clusters;
    clusters.reserve(_characters.size());
    size_t lineNumber = 1;
    growLines(1);
    int32_t offset = 0;
    for (size_t i = 0; i < _characters.size();) {
        const auto length = clusterLength(_characters.data() + i, _characters.size() - i);
        auto& cluster = clusters.emplace_back();
        cluster.start = offset;
        Placement placement;
        for (size_t j = i; j < i + length; j++) {
            placement.join(characterPlacements[j]);
            offset += utf16LengthOf(_characters[j]);
            cluster.isNewline = cluster.isNewline || Unicode::isNewline(_characters[j]);
        }
        cluster.end = offset;
        i += length;

        cluster.isPlaced = placement.lineNumber != 0 && !cluster.isNewline;
        if (cluster.isPlaced) {
            lineNumber = placement.lineNumber;
            cluster.line = lineNumber - 1;
            cluster.left = placement.left;
            cluster.right = placement.right;
            cluster.isRightToLeft = placement.isRightToLeft;
            continue;
        }

        // At the end of what the line has so far
        cluster.line = lineNumber - 1;
        cluster.left = lines[cluster.line].emptyX;
        if (clusters.size() > 1) {
            const auto& previous = clusters[clusters.size() - 2];
            if (previous.line == cluster.line && !previous.isNewline) {
                cluster.left = previous.isRightToLeft ? previous.left : previous.right;
                cluster.isRightToLeft = previous.isRightToLeft;
            }
        }
        cluster.right = cluster.left;
        if (cluster.isNewline) {
            lineNumber++;
            growLines(lineNumber);
        }
    }

    // 4. The height of the lines without text: that of the text's own font, or what is left between their neighbours.
    Scalar emptyLineHeight = 0;
    if (!_entries.empty()) {
        const auto& specs = _entries.back().specs;
        emptyLineHeight = specs.lineHeight.getLineMetrics(specs.font->metrics()).height();
    }
    for (size_t i = 0; i < lines.size();) {
        if (lineHasText[i]) {
            i++;
            continue;
        }
        auto end = i;
        while (end < lines.size() && !lineHasText[end]) {
            end++;
        }
        auto top = i > 0 ? lines[i - 1].bottom : 0;
        const auto height = end < lines.size()
                              ? std::max<Scalar>(lines[end].top - top, 0) / static_cast<Scalar>(end - i)
                              : emptyLineHeight;
        for (; i < end; i++) {
            lines[i].top = top;
            lines[i].bottom = top + height;
            top += height;
        }
    }

    return Valdi::makeShared<TextCaretMap>(std::move(lines), std::move(clusters));
}

} // namespace snap::drawing
