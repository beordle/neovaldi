#pragma once

#include "include/core/SkPathEffect.h"

class SkDashPathEffect {
public:
    static sk_sp<SkPathEffect> Make(const SkScalar intervals[], int count, SkScalar phase) {
        if (!intervals || count <= 0) return nullptr;
        return sk_make_sp<SkPathEffect>(
            SkPathEffect::Kind::Dash, std::vector<SkScalar>(intervals, intervals + count), phase);
    }
};
