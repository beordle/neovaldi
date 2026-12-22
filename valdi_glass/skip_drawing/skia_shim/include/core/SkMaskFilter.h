#pragma once

#include "include/core/SkBlurTypes.h"
#include "include/core/SkRefCnt.h"
#include "include/core/SkScalar.h"

class SkMaskFilter : public SkRefCnt {
public:
    SkMaskFilter(SkBlurStyle style, SkScalar sigma) : _style(style), _sigma(sigma) {}
    SkBlurStyle blurStyle() const { return _style; }
    SkScalar sigma() const { return _sigma; }

    static sk_sp<SkMaskFilter> MakeBlur(SkBlurStyle style, SkScalar sigma, bool /*respectCTM*/ = true) {
        if (sigma <= 0.0f) return nullptr;
        return sk_make_sp<SkMaskFilter>(style, sigma);
    }

private:
    SkBlurStyle _style;
    SkScalar _sigma;
};
