#pragma once

#include "include/core/SkPath.h"
#include "include/core/SkPathEffect.h"

class SkPath1DPathEffect {
public:
    enum Style {
        kTranslate_Style,
        kRotate_Style,
        kMorph_Style,
    };

    static sk_sp<SkPathEffect> Make(const SkPath& /*path*/, SkScalar advance, SkScalar phase, Style /*style*/) {
        return sk_make_sp<SkPathEffect>(SkPathEffect::Kind::Path1D, std::vector<SkScalar>{advance}, phase);
    }
};
