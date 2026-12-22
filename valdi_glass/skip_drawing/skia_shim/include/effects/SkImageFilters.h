#pragma once

#include "include/core/SkPaint.h"
#include "include/core/SkRect.h"
#include "include/core/SkTileMode.h"

class SkBlurImageFilter final : public SkImageFilter {
public:
    SkBlurImageFilter(SkScalar sx, SkScalar sy, SkTileMode tm)
        : _sigmaX(sx), _sigmaY(sy), _tileMode(tm) {}
    SkScalar sigmaX() const { return _sigmaX; }
    SkScalar sigmaY() const { return _sigmaY; }
    SkTileMode tileMode() const { return _tileMode; }

private:
    SkScalar _sigmaX;
    SkScalar _sigmaY;
    SkTileMode _tileMode;
};

class SkImageFilters {
public:
    struct CropRect {
        CropRect() = default;
        CropRect(std::nullptr_t) {}
        CropRect(const SkRect&) {}
    };

    static sk_sp<SkImageFilter> Blur(SkScalar sigmaX,
                                     SkScalar sigmaY,
                                     SkTileMode tileMode,
                                     sk_sp<SkImageFilter> /*input*/,
                                     const CropRect& /*cropRect*/ = {}) {
        if (sigmaX <= 0.0f && sigmaY <= 0.0f) return nullptr;
        return sk_make_sp<SkBlurImageFilter>(sigmaX, sigmaY, tileMode);
    }

    static sk_sp<SkImageFilter> Blur(SkScalar sigmaX,
                                     SkScalar sigmaY,
                                     sk_sp<SkImageFilter> input = nullptr,
                                     const CropRect& cropRect = {}) {
        return Blur(sigmaX, sigmaY, SkTileMode::kDecal, std::move(input), cropRect);
    }
};
