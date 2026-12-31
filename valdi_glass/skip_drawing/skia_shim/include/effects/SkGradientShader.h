#pragma once

#include "include/core/SkColor.h"
#include "include/core/SkColorSpace.h"
#include "include/core/SkMatrix.h"
#include "include/core/SkPoint.h"
#include "include/core/SkShader.h"
#include "include/core/SkTileMode.h"

class SkGradientShader {
public:
    using Interpolation = SkGradientInterpolation;

    static sk_sp<SkShader> MakeLinear(const SkPoint pts[2],
                                      const SkColor4f colors[],
                                      sk_sp<SkColorSpace> /*colorSpace*/,
                                      const SkScalar pos[],
                                      int count,
                                      SkTileMode mode,
                                      const Interpolation& interpolation,
                                      const SkMatrix* localMatrix) {
        auto s = make(SkShader::Kind::LinearGradient, colors, pos, count, mode, interpolation, localMatrix);
        s->_pts[0] = pts[0];
        s->_pts[1] = pts[1];
        return s;
    }

    static sk_sp<SkShader> MakeRadial(const SkPoint& center,
                                      SkScalar radius,
                                      const SkColor4f colors[],
                                      sk_sp<SkColorSpace> /*colorSpace*/,
                                      const SkScalar pos[],
                                      int count,
                                      SkTileMode mode,
                                      const Interpolation& interpolation,
                                      const SkMatrix* localMatrix) {
        auto s = make(SkShader::Kind::RadialGradient, colors, pos, count, mode, interpolation, localMatrix);
        s->_pts[0] = center;
        s->_radius = radius;
        return s;
    }

    // Around a point, clockwise from the right: always a whole turn.
    static sk_sp<SkShader> MakeSweep(SkScalar cx,
                                     SkScalar cy,
                                     const SkColor4f colors[],
                                     sk_sp<SkColorSpace> /*colorSpace*/,
                                     const SkScalar pos[],
                                     int count,
                                     SkTileMode mode,
                                     SkScalar /*startAngle*/,
                                     SkScalar /*endAngle*/,
                                     const Interpolation& interpolation,
                                     const SkMatrix* localMatrix) {
        auto s = make(SkShader::Kind::SweepGradient, colors, pos, count, mode, interpolation, localMatrix);
        s->_pts[0] = {cx, cy};
        return s;
    }

private:
    static sk_sp<SkShader> make(SkShader::Kind kind,
                                const SkColor4f colors[],
                                const SkScalar pos[],
                                int count,
                                SkTileMode mode,
                                const Interpolation& interpolation,
                                const SkMatrix* localMatrix) {
        if (count <= 0 || !colors) return SkShaders::Empty();
        auto s = sk_make_sp<SkShader>(kind);
        s->_colors.reserve(count);
        s->_positions.reserve(count);
        for (int i = 0; i < count; ++i) {
            s->_colors.push_back(colors[i].toSkColor());
            s->_positions.push_back(pos ? pos[i] : count > 1 ? static_cast<float>(i) / static_cast<float>(count - 1) : 0.0f);
        }
        s->_tileMode = mode;
        s->_interpolation = interpolation;
        if (localMatrix) s->_localMatrix = *localMatrix;
        return s;
    }
};
