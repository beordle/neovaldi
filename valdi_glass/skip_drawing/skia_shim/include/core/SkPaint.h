#pragma once

#include "include/core/SkBlendMode.h"
#include "include/core/SkColor.h"
#include "include/core/SkColorFilter.h"
#include "include/core/SkMaskFilter.h"
#include "include/core/SkPathEffect.h"
#include "include/core/SkRefCnt.h"
#include "include/core/SkScalar.h"
#include "include/core/SkShader.h"

class SkImageFilter : public SkRefCnt {};

class SkPaint {
public:
    enum Style : uint8_t {
        kFill_Style = 0,
        kStroke_Style = 1,
        kStrokeAndFill_Style = 2,
    };
    enum Cap : uint8_t {
        kButt_Cap = 0,
        kRound_Cap = 1,
        kSquare_Cap = 2,
        kDefault_Cap = kButt_Cap,
    };
    enum Join : uint8_t {
        kMiter_Join = 0,
        kRound_Join = 1,
        kBevel_Join = 2,
        kDefault_Join = kMiter_Join,
    };

    SkPaint() = default;

    SkColor getColor() const { return _color; }
    void setColor(SkColor c) { _color = c; }
    SkAlpha getAlpha() const { return SkColorGetA(_color); }
    float getAlphaf() const { return static_cast<float>(getAlpha()) / 255.0f; }
    void setAlpha(uint32_t a) { _color = SkColorSetA(_color, a); }
    void setAlphaf(float a) {
        int ia = static_cast<int>(a * 255.0f + 0.5f);
        if (ia < 0) ia = 0;
        if (ia > 255) ia = 255;
        setAlpha(static_cast<uint32_t>(ia));
    }

    Style getStyle() const { return _style; }
    void setStyle(Style s) { _style = s; }
    void setStroke(bool stroke) { _style = stroke ? kStroke_Style : kFill_Style; }

    SkScalar getStrokeWidth() const { return _strokeWidth; }
    void setStrokeWidth(SkScalar w) { _strokeWidth = w; }

    Cap getStrokeCap() const { return _cap; }
    void setStrokeCap(Cap c) { _cap = c; }

    Join getStrokeJoin() const { return _join; }
    void setStrokeJoin(Join j) { _join = j; }

    SkScalar getStrokeMiter() const { return _miter; }
    void setStrokeMiter(SkScalar m) { _miter = m; }

    bool isAntiAlias() const { return _antiAlias; }
    void setAntiAlias(bool aa) { _antiAlias = aa; }

    SkBlendMode getBlendMode_or(SkBlendMode defaultMode) const { return _blendMode; }
    void setBlendMode(SkBlendMode m) { _blendMode = m; }

    SkShader* getShader() const { return _shader.get(); }
    sk_sp<SkShader> refShader() const { return _shader; }
    void setShader(sk_sp<SkShader> s) { _shader = std::move(s); }

    SkMaskFilter* getMaskFilter() const { return _maskFilter.get(); }
    sk_sp<SkMaskFilter> refMaskFilter() const { return _maskFilter; }
    void setMaskFilter(sk_sp<SkMaskFilter> mf) { _maskFilter = std::move(mf); }

    SkColorFilter* getColorFilter() const { return _colorFilter.get(); }
    sk_sp<SkColorFilter> refColorFilter() const { return _colorFilter; }
    void setColorFilter(sk_sp<SkColorFilter> cf) { _colorFilter = std::move(cf); }

    SkPathEffect* getPathEffect() const { return _pathEffect.get(); }
    sk_sp<SkPathEffect> refPathEffect() const { return _pathEffect; }
    void setPathEffect(sk_sp<SkPathEffect> pe) { _pathEffect = std::move(pe); }

    SkImageFilter* getImageFilter() const { return _imageFilter.get(); }
    void setImageFilter(sk_sp<SkImageFilter> imf) { _imageFilter = std::move(imf); }

private:
    SkColor _color = SK_ColorBLACK;
    Style _style = kFill_Style;
    SkScalar _strokeWidth = 0.0f;
    SkScalar _miter = 4.0f;
    Cap _cap = kDefault_Cap;
    Join _join = kDefault_Join;
    bool _antiAlias = true;
    SkBlendMode _blendMode = SkBlendMode::kSrcOver;
    sk_sp<SkShader> _shader;
    sk_sp<SkMaskFilter> _maskFilter;
    sk_sp<SkColorFilter> _colorFilter;
    sk_sp<SkPathEffect> _pathEffect;
    sk_sp<SkImageFilter> _imageFilter;
};
