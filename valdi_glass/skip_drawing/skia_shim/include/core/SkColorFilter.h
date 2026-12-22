#pragma once

#include "include/core/SkBlendMode.h"
#include "include/core/SkColor.h"
#include "include/core/SkRefCnt.h"
#include <array>
#include <cstring>

class SkColorFilter : public SkRefCnt {
public:
    enum class Kind { Blend, Matrix, Compose };

    SkColorFilter(SkColor color, SkBlendMode mode)
        : _kind(Kind::Blend), _color(color), _mode(mode) {}

    explicit SkColorFilter(const float rowMajor[20]) : _kind(Kind::Matrix) {
        if (rowMajor) std::memcpy(_matrix.data(), rowMajor, 20 * sizeof(float));
    }

    SkColorFilter(sk_sp<SkColorFilter> outer, sk_sp<SkColorFilter> inner)
        : _kind(Kind::Compose), _outer(std::move(outer)), _inner(std::move(inner)) {}

    Kind kind() const { return _kind; }
    SkColor color() const { return _color; }
    SkBlendMode mode() const { return _mode; }
    const std::array<float, 20>& matrix() const { return _matrix; }
    const sk_sp<SkColorFilter>& outer() const { return _outer; }
    const sk_sp<SkColorFilter>& inner() const { return _inner; }

private:
    Kind _kind = Kind::Blend;
    SkColor _color = SK_ColorTRANSPARENT;
    SkBlendMode _mode = SkBlendMode::kSrcOver;
    std::array<float, 20> _matrix{};
    sk_sp<SkColorFilter> _outer;
    sk_sp<SkColorFilter> _inner;
};

namespace SkColorFilters {
inline sk_sp<SkColorFilter> Blend(SkColor c, SkBlendMode mode) {
    return sk_make_sp<SkColorFilter>(c, mode);
}
inline sk_sp<SkColorFilter> Matrix(const float rowMajor[20]) {
    return sk_make_sp<SkColorFilter>(rowMajor);
}
inline sk_sp<SkColorFilter> Compose(sk_sp<SkColorFilter> outer, sk_sp<SkColorFilter> inner) {
    if (!outer) return inner;
    if (!inner) return outer;
    return sk_make_sp<SkColorFilter>(std::move(outer), std::move(inner));
}
} // namespace SkColorFilters
