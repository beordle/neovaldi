//
//  TextCaretMap.cpp
//  snap_drawing
//

#include "snap_drawing/cpp/Text/TextCaretMap.hpp"

#include <algorithm>
#include <cmath>
#include <limits>

namespace snap::drawing {

// How far the selection of a newline reaches past the line it ends, as part of the line's height.
constexpr Scalar kSelectedNewlineWidthRatio = 0.25f;

static Scalar leadingEdge(const TextCaretCluster& cluster) {
    return cluster.isRightToLeft ? cluster.right : cluster.left;
}

static Scalar trailingEdge(const TextCaretCluster& cluster) {
    return cluster.isRightToLeft ? cluster.left : cluster.right;
}

TextCaretMap::TextCaretMap(std::vector<TextCaretLine>&& lines, std::vector<TextCaretCluster>&& clusters)
    : _lines(std::move(lines)),
      _clusters(std::move(clusters)) {
}

TextCaretMap::~TextCaretMap() = default;

Ref<TextCaretMap> TextCaretMap::makeForEmptyText(TextAlign textAlign,
                                                 Scalar containerWidth,
                                                 const LineMetrics& metrics) {
    std::vector<TextCaretLine> lines;
    lines.emplace_back(TextCaretLine{0, metrics.height(), resolveEmptyLineX(textAlign, containerWidth)});
    return Valdi::makeShared<TextCaretMap>(std::move(lines), std::vector<TextCaretCluster>());
}

Scalar TextCaretMap::resolveEmptyLineX(TextAlign textAlign, Scalar containerWidth) {
    switch (textAlign) {
        case TextAlignLeft:
        case TextAlignJustify:
            return 0;
        case TextAlignCenter:
            return containerWidth / 2;
        case TextAlignRight:
            return containerWidth;
    }
    return 0;
}

TextCaretMap::CaretPlace TextCaretMap::getCaretPlace(int32_t offset) const {
    // The cluster that starts at the offset, or that the offset is inside of
    const auto next =
        std::upper_bound(_clusters.begin(), _clusters.end(), offset, [](int32_t value, const TextCaretCluster& it) {
            return value < it.end;
        });
    const auto isLast = next == _clusters.end();

    if (next != _clusters.begin()) {
        // After the character that was typed last, unless the caret is already on the next line
        const auto& previous = *(next - 1);
        if (!previous.isNewline && (isLast || next->line == previous.line)) {
            return CaretPlace{previous.line, trailingEdge(previous)};
        }
    }
    if (!isLast) {
        return CaretPlace{next->line, leadingEdge(*next)};
    }
    // An empty text, or one that ends with a newline
    return CaretPlace{_lines.size() - 1, _lines.back().emptyX};
}

Rect TextCaretMap::getCaretRect(int32_t offset) const {
    if (_lines.empty()) {
        return Rect::makeEmpty();
    }
    const auto place = getCaretPlace(offset);
    const auto& line = _lines[place.line];
    return Rect::makeLTRB(place.x, line.top, place.x, line.bottom);
}

std::vector<Rect> TextCaretMap::getRangeRects(int32_t start, int32_t end) const {
    std::vector<Rect> rects;
    if (start >= end) {
        return rects;
    }

    std::vector<Rect> rectByLine(_lines.size(), Rect::makeEmpty());
    std::vector<bool> hasRect(_lines.size(), false);
    for (const auto& cluster : _clusters) {
        if (cluster.start >= end || cluster.end <= start) {
            continue;
        }
        const auto& line = _lines[cluster.line];
        auto left = cluster.left;
        auto right = cluster.right;
        if (cluster.isNewline) {
            const auto extent = (line.bottom - line.top) * kSelectedNewlineWidthRatio;
            if (cluster.isRightToLeft) {
                left -= extent;
            } else {
                right += extent;
            }
        }
        auto& rect = rectByLine[cluster.line];
        if (hasRect[cluster.line]) {
            rect.left = std::min(rect.left, left);
            rect.right = std::max(rect.right, right);
        } else {
            hasRect[cluster.line] = true;
            rect = Rect::makeLTRB(left, line.top, right, line.bottom);
        }
    }

    for (const auto& rect : rectByLine) {
        if (!rect.isEmpty()) {
            rects.emplace_back(rect);
        }
    }
    return rects;
}

int32_t TextCaretMap::getOffsetAtPoint(Point point) const {
    if (_lines.empty()) {
        return 0;
    }

    size_t line = 0;
    while (line + 1 < _lines.size() && point.y >= _lines[line].bottom) {
        line++;
    }
    return getNearestOffsetOnLine(line, point.x, false);
}

int32_t TextCaretMap::getOffsetAfterMotion(int32_t offset, TextCaretMotion motion, Scalar x) const {
    if (_lines.empty()) {
        return 0;
    }
    const auto line = getCaretPlace(offset).line;
    const auto textEnd = _clusters.empty() ? 0 : _clusters.back().end;
    switch (motion) {
        case TextCaretMotion::PreviousLine:
            return line == 0 ? 0 : getNearestOffsetOnLine(line - 1, x, true);
        case TextCaretMotion::NextLine:
            return line + 1 == _lines.size() ? textEnd : getNearestOffsetOnLine(line + 1, x, true);
        case TextCaretMotion::LineStart: {
            const auto first = std::find_if(
                _clusters.begin(), _clusters.end(), [&](const TextCaretCluster& it) { return it.line == line; });
            return first != _clusters.end() ? first->start : textEnd;
        }
        case TextCaretMotion::LineEnd: {
            const auto last = std::find_if(
                _clusters.rbegin(), _clusters.rend(), [&](const TextCaretCluster& it) { return it.line == line; });
            if (last == _clusters.rend()) {
                return textEnd;
            }
            return last->isNewline || getCaretPlace(last->end).line != line ? last->start : last->end;
        }
    }
    return offset;
}

int32_t TextCaretMap::getNearestOffsetOnLine(size_t line, Scalar x, bool caretStaysOnLine) const {
    // An empty last line has no cluster: it is after everything
    auto nearest = _clusters.empty() ? 0 : _clusters.back().end;
    auto nearestDistance = std::numeric_limits<Scalar>::max();
    const auto consider = [&](int32_t offset, Scalar offsetX) {
        const auto distance = std::abs(offsetX - x);
        if (distance <= nearestDistance && (!caretStaysOnLine || getCaretPlace(offset).line == line)) {
            nearest = offset;
            nearestDistance = distance;
        }
    };
    for (size_t i = 0; i < _clusters.size(); i++) {
        const auto& cluster = _clusters[i];
        if (cluster.line != line) {
            continue;
        }
        if (cluster.isNewline) {
            consider(cluster.start, leadingEdge(cluster));
        } else if (cluster.isPlaced) {
            consider(cluster.start, leadingEdge(cluster));
            consider(cluster.end, trailingEdge(cluster));
        } else if (i + 1 == _clusters.size()) {
            // Whitespace at the end of the text that found no room
            consider(cluster.end, trailingEdge(cluster));
        }
    }
    return nearest;
}

Scalar TextCaretMap::getHeight() const {
    return _lines.empty() ? 0 : _lines.back().bottom;
}

const std::vector<TextCaretLine>& TextCaretMap::getLines() const {
    return _lines;
}

const std::vector<TextCaretCluster>& TextCaretMap::getClusters() const {
    return _clusters;
}

} // namespace snap::drawing
