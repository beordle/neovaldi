#pragma once

#include "include/core/SkData.h"
#include "include/core/SkFontArguments.h"
#include "include/core/SkFontMetrics.h"
#include "include/core/SkFontStyle.h"
#include "include/core/SkRect.h"
#include "include/core/SkRefCnt.h"
#include "include/core/SkStream.h"
#include "include/core/SkString.h"
#include "include/core/SkTypes.h"
#include <memory>
#include <mutex>
#include <string>
#include <vector>

using SkFontTableTag = uint32_t;
using SkTypefaceID = uint32_t;

struct SkipRasterizedGlyph {
    int width = 0;
    int height = 0;
    int bearingX = 0; // left offset in pixels from glyph origin
    int bearingY = 0; // top offset (y-up from baseline, so draw top = baseline - bearingY)
    std::vector<uint8_t> alpha; // R8 coverage (width * height)
};

struct SkipFtFaceImpl;

class SkTypeface : public SkRefCnt {
public:
    /// `opticalSize` is the size in points that it is drawn for, if the font distinguishes them.
    SkTypeface(sk_sp<SkData> fontData, int ttcIndex, std::string familyName, SkFontStyle style, float opticalSize = 0.0f);
    ~SkTypeface() override;

    static sk_sp<SkTypeface> MakeFromFile(const char* path, int ttcIndex = 0, const char* overrideFamily = nullptr);
    static sk_sp<SkTypeface> MakeFromData(sk_sp<SkData> data, int ttcIndex = 0, const char* overrideFamily = nullptr);
    static sk_sp<SkTypeface> MakeFromCTFont(const void* ctFontRef, std::string familyName, SkFontStyle style);
    /// A font of the browser's. The one that text is written in has letters and punctuation and leaves
    /// the rest to the fonts after it; the other one has every character.
    static sk_sp<SkTypeface> MakeWebSystemFont(std::string familyName, SkFontStyle style, bool isTextFont = false, float opticalSize = 0.0f);

    bool isValid() const;
    uint32_t uniqueID() const { return _uniqueId; }
    SkFontStyle fontStyle() const { return _style; }
    void getFamilyName(SkString* name) const {
        if (name) name->set(_familyName.c_str());
    }
    const std::string& familyNameStr() const { return _familyName; }

    int getUnitsPerEm() const;
    sk_sp<SkData> copyTableData(SkFontTableTag tag) const;
    std::unique_ptr<SkStreamAsset> openStream(int* ttcIndex) const;
    int getVariationDesignPosition(SkFontArguments::VariationPosition::Coordinate coordinates[],
                                   int coordinateCount) const;
    /// The same font for another optical size, the only variation that is taken from the arguments.
    sk_sp<SkTypeface> makeClone(const SkFontArguments& arguments) const;

    SkGlyphID unicharToGlyph(SkUnichar uni) const;
    void unicharsToGlyphs(const SkUnichar uni[], int count, SkGlyphID glyphs[]) const;
    void getGlyphMetrics(SkScalar textSize,
                         const SkGlyphID glyphs[],
                         int count,
                         SkScalar widths[],
                         SkRect bounds[]) const;
    SkScalar getFontMetrics(SkScalar textSize, SkFontMetrics* metrics) const;

    // Zero-Skia FreeType direct 8-bit grayscale glyph rasterization for Valdi-Glass R8 TextAtlas!
    // The outline as it is, not fitted to the pixels, moved `subpixelX` of one to the right.
    bool rasterizeGlyph(SkGlyphID glyphId, SkScalar pixelSize, float subpixelX, SkipRasterizedGlyph& out) const;

    const sk_sp<SkData>& rawFontData() const { return _fontData; }
    int ttcIndex() const { return _ttcIndex; }

private:
    uint32_t _uniqueId = 0;
    sk_sp<SkData> _fontData;
    int _ttcIndex = 0;
    std::string _familyName;
    SkFontStyle _style;
    std::unique_ptr<SkipFtFaceImpl> _ft;
};
