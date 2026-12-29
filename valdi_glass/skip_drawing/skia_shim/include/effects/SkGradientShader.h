#pragma once

#include "include/core/SkColor.h"
#include "include/core/SkMatrix.h"
#include "include/core/SkPoint.h"
#include "include/core/SkShader.h"
#include "include/core/SkTileMode.h"

class SkGradientShader {
public:
    static sk_sp<SkShader> MakeLinear(const SkPoint pts[2],
                                      const SkColor colors[],
                                      const SkScalar pos[],
                                      int count,
                                      SkTileMode mode,
                                      uint32_t /*flags*/ = 0,
                                      const SkMatrix* localMatrix = nullptr) {
        if (count <= 0 || !colors) return SkShaders::Empty();
        auto s = sk_make_sp<SkShader>(SkShader::Kind::LinearGradient);
        s->_pts[0] = pts[0];
        s->_pts[1] = pts[1];
        s->_colors.assign(colors, colors + count);
        if (pos) {
            s->_positions.assign(pos, pos + count);
        } else {
            s->_positions.resize(count);
            for (int i = 0; i < count; ++i) {
                s->_positions[i] = count > 1 ? static_cast<float>(i) / static_cast<float>(count - 1) : 0.0f;
            }
        }
        s->_tileMode = mode;
        if (localMatrix) s->_localMatrix = *localMatrix;
        return s;
    }

    static sk_sp<SkShader> MakeRadial(const SkPoint& center,
                                      SkScalar radius,
                                      const SkColor colors[],
                                      const SkScalar pos[],
                                      int count,
                                      SkTileMode mode,
                                      uint32_t /*flags*/ = 0,
                                      const SkMatrix* localMatrix = nullptr) {
        if (count <= 0 || !colors) return SkShaders::Empty();
        auto s = sk_make_sp<SkShader>(SkShader::Kind::RadialGradient);
        s->_pts[0] = center;
        s->_radius = radius;
        s->_colors.assign(colors, colors + count);
        if (pos) {
            s->_positions.assign(pos, pos + count);
        } else {
            s->_positions.resize(count);
            for (int i = 0; i < count; ++i) {
                s->_positions[i] = count > 1 ? static_cast<float>(i) / static_cast<float>(count - 1) : 0.0f;
            }
        }
        s->_tileMode = mode;
        if (localMatrix) s->_localMatrix = *localMatrix;
        return s;
    }

    // Around a point, clockwise from the right.
    static sk_sp<SkShader> MakeSweep(SkScalar cx,
                                     SkScalar cy,
                                     const SkColor colors[],
                                     const SkScalar pos[],
                                     int count,
                                     uint32_t flags = 0,
                                     const SkMatrix* localMatrix = nullptr) {
        auto s = MakeRadial({cx, cy}, 1.0f, colors, pos, count, SkTileMode::kClamp, flags, localMatrix);
        if (s->_kind == SkShader::Kind::RadialGradient) s->_kind = SkShader::Kind::SweepGradient;
        return s;
    }
};
