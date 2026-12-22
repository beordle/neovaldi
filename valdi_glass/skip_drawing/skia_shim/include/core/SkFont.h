#pragma once

#include "include/core/SkFontMetrics.h"
#include "include/core/SkFontTypes.h"
#include "include/core/SkRect.h"
#include "include/core/SkScalar.h"
#include "include/core/SkTypeface.h"

class SkFont {
public:
    enum class Edging {
        kAlias,
        kAntiAlias,
        kSubpixelAntiAlias,
    };

    SkFont() = default;
    SkFont(sk_sp<SkTypeface> typeface, SkScalar size)
        : _typeface(std::move(typeface)), _size(size) {}
    explicit SkFont(sk_sp<SkTypeface> typeface)
        : _typeface(std::move(typeface)), _size(12.0f) {}

    SkTypeface* getTypeface() const { return _typeface.get(); }
    sk_sp<SkTypeface> refTypeface() const { return _typeface; }
    void setTypeface(sk_sp<SkTypeface> tf) { _typeface = std::move(tf); }

    SkScalar getSize() const { return _size; }
    void setSize(SkScalar sz) { _size = sz; }

    SkScalar getScaleX() const { return _scaleX; }
    void setScaleX(SkScalar sx) { _scaleX = sx; }

    SkScalar getSkewX() const { return _skewX; }
    void setSkewX(SkScalar kx) { _skewX = kx; }

    Edging getEdging() const { return _edging; }
    void setEdging(Edging e) { _edging = e; }

    SkFontHinting getHinting() const { return _hinting; }
    void setHinting(SkFontHinting h) { _hinting = h; }

    bool isSubpixel() const { return _subpixel; }
    void setSubpixel(bool sp) { _subpixel = sp; }

    bool isLinearMetrics() const { return _linearMetrics; }
    void setLinearMetrics(bool lm) { _linearMetrics = lm; }

    bool isBaselineSnap() const { return _baselineSnap; }
    void setBaselineSnap(bool bs) { _baselineSnap = bs; }

    bool isEmbolden() const { return _embolden; }
    void setEmbolden(bool eb) { _embolden = eb; }

    SkGlyphID unicharToGlyph(SkUnichar uni) const {
        return _typeface ? _typeface->unicharToGlyph(uni) : 0;
    }

    int textToGlyphs(const void* text,
                     size_t byteLength,
                     SkTextEncoding encoding,
                     SkGlyphID glyphs[],
                     int maxGlyphCount) const;

    void getWidths(const SkGlyphID glyphs[], int count, SkScalar widths[], SkRect bounds[]) const {
        if (_typeface) {
            _typeface->getGlyphMetrics(_size, glyphs, count, widths, bounds);
        } else {
            if (widths) for (int i = 0; i < count; ++i) widths[i] = 0;
            if (bounds) for (int i = 0; i < count; ++i) bounds[i] = SkRect::MakeEmpty();
        }
    }

    void getWidths(const SkGlyphID glyphs[], int count, SkScalar widths[]) const {
        getWidths(glyphs, count, widths, nullptr);
    }

    void getBounds(const SkGlyphID glyphs[], int count, SkRect bounds[], const void* /*paint*/) const {
        getWidths(glyphs, count, nullptr, bounds);
    }

    SkScalar getMetrics(SkFontMetrics* metrics) const {
        return _typeface ? _typeface->getFontMetrics(_size, metrics) : _size * 1.2f;
    }

private:
    sk_sp<SkTypeface> _typeface;
    SkScalar _size = 12.0f;
    SkScalar _scaleX = 1.0f;
    SkScalar _skewX = 0.0f;
    Edging _edging = Edging::kAntiAlias;
    SkFontHinting _hinting = SkFontHinting::kNormal;
    bool _subpixel = true;
    bool _linearMetrics = false;
    bool _baselineSnap = true;
    bool _embolden = false;
};
