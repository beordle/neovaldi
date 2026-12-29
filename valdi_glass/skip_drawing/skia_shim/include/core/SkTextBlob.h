#pragma once

#include "include/core/SkFont.h"
#include "include/core/SkPoint.h"
#include "include/core/SkRect.h"
#include "include/core/SkRefCnt.h"
#include <vector>

class SkTextBlob : public SkRefCnt {
public:
    struct Run {
        SkFont font;
        std::vector<SkGlyphID> glyphs;
        std::vector<SkPoint> points;
        SkRect bounds = SkRect::MakeEmpty();
        // The glyph atlas's entries for `glyphs`, good while its eviction_epoch() is
        // cachedAtlasEpoch (which is never 0) and the run is drawn at cachedRasterScale, beginning
        // cachedPhase quarters after the edge of a pixel.
        mutable uint64_t cachedAtlasEpoch = 0;
        mutable float cachedRasterScale = 1.0f;
        mutable uint32_t cachedPhase = 0;
        mutable std::vector<const void*> cachedGlyphEntries;
    };

    SkTextBlob(std::vector<Run> runs, const SkRect& bounds)
        : _runs(std::move(runs)), _bounds(bounds) {}

    const SkRect& bounds() const { return _bounds; }
    const std::vector<Run>& runs() const { return _runs; }

private:
    std::vector<Run> _runs;
    SkRect _bounds;
};

class SkTextBlobBuilder {
public:
    struct RunBuffer {
        SkGlyphID* glyphs = nullptr;
        SkScalar* pos = nullptr;
        char* utf8text = nullptr;
        uint32_t* clusters = nullptr;

        SkPoint* points() const { return reinterpret_cast<SkPoint*>(pos); }
    };

    SkTextBlobBuilder() = default;

    const RunBuffer& allocRunPos(const SkFont& font, int count, const SkRect* bounds = nullptr) {
        auto& run = _runs.emplace_back();
        run.font = font;
        run.glyphs.resize(count > 0 ? static_cast<size_t>(count) : 0);
        run.points.resize(count > 0 ? static_cast<size_t>(count) : 0);
        if (bounds) {
            run.bounds = *bounds;
            _totalBounds.join(*bounds);
        }
        _curBuf.glyphs = run.glyphs.empty() ? nullptr : run.glyphs.data();
        _curBuf.pos = run.points.empty() ? nullptr : reinterpret_cast<SkScalar*>(run.points.data());
        return _curBuf;
    }

    sk_sp<SkTextBlob> make() {
        if (_runs.empty()) return nullptr;
        if (_totalBounds.isEmpty()) {
            for (const auto& r : _runs) _totalBounds.join(r.bounds);
        }
        auto blob = sk_make_sp<SkTextBlob>(std::move(_runs), _totalBounds);
        _runs.clear();
        _totalBounds.setEmpty();
        return blob;
    }

private:
    std::vector<SkTextBlob::Run> _runs;
    SkRect _totalBounds = SkRect::MakeEmpty();
    RunBuffer _curBuf{};
};
