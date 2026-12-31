#pragma once

#include "include/core/SkBlendMode.h"
#include "include/core/SkColor.h"
#include "include/core/SkImage.h"
#include "include/core/SkMatrix.h"
#include "include/core/SkPoint.h"
#include "include/core/SkRefCnt.h"
#include "include/core/SkTileMode.h"
#include <vector>

// What the colors of a gradient are mixed in; SkGradientShader::Interpolation. The glass knows those of
// GradientInterpolation, always premultiplied.
struct SkGradientInterpolation {
    enum class InPremul : bool { kNo = false, kYes = true };
    enum class ColorSpace : uint8_t { kDestination, kSRGBLinear, kOKLab };

    InPremul fInPremul = InPremul::kNo;
    ColorSpace fColorSpace = ColorSpace::kDestination;
};

class SkShader : public SkRefCnt {
public:
    enum class Kind {
        Empty,
        Color,
        LinearGradient,
        RadialGradient,
        SweepGradient,
        Image,
        Blend,
    };

    SkShader() = default;
    explicit SkShader(Kind kind) : _kind(kind) {}

    Kind kind() const { return _kind; }
    SkColor solidColor() const { return _solidColor; }
    const SkPoint* linearPoints() const { return _pts; }
    SkPoint radialCenter() const { return _pts[0]; }
    SkScalar radialRadius() const { return _radius; }
    const std::vector<SkColor>& colors() const { return _colors; }
    const std::vector<SkScalar>& positions() const { return _positions; }
    const SkMatrix& localMatrix() const { return _localMatrix; }
    const SkGradientInterpolation& interpolation() const { return _interpolation; }
    const sk_sp<SkImage>& image() const { return _image; }

    sk_sp<SkShader> makeWithLocalMatrix(const SkMatrix& lm) const {
        auto copy = sk_make_sp<SkShader>(_kind);
        copy->_solidColor = _solidColor;
        copy->_pts[0] = _pts[0];
        copy->_pts[1] = _pts[1];
        copy->_radius = _radius;
        copy->_colors = _colors;
        copy->_positions = _positions;
        copy->_tileMode = _tileMode;
        copy->_interpolation = _interpolation;
        copy->_localMatrix = _localMatrix;
        copy->_localMatrix.preConcat(lm);
        copy->_image = _image;
        copy->_blendMode = _blendMode;
        copy->_dst = _dst;
        copy->_src = _src;
        return copy;
    }

    Kind _kind = Kind::Empty;
    SkColor _solidColor = SK_ColorTRANSPARENT;
    SkPoint _pts[2]{};
    SkScalar _radius = 0.0f;
    std::vector<SkColor> _colors;
    std::vector<SkScalar> _positions;
    SkTileMode _tileMode = SkTileMode::kClamp;
    SkGradientInterpolation _interpolation;
    SkMatrix _localMatrix;
    sk_sp<SkImage> _image;
    SkBlendMode _blendMode = SkBlendMode::kSrcOver;
    sk_sp<SkShader> _dst;
    sk_sp<SkShader> _src;
};

namespace SkShaders {
inline sk_sp<SkShader> Empty() { return sk_make_sp<SkShader>(SkShader::Kind::Empty); }
inline sk_sp<SkShader> Color(SkColor c) {
    auto s = sk_make_sp<SkShader>(SkShader::Kind::Color);
    s->_solidColor = c;
    return s;
}
inline sk_sp<SkShader> Blend(SkBlendMode mode, sk_sp<SkShader> dst, sk_sp<SkShader> src) {
    auto s = sk_make_sp<SkShader>(SkShader::Kind::Blend);
    s->_blendMode = mode;
    s->_dst = std::move(dst);
    s->_src = std::move(src);
    return s;
}
} // namespace SkShaders
