#pragma once

#include "include/core/SkTypes.h"
#include <cmath>
#include <limits>

using SkScalar = float;

constexpr SkScalar SK_Scalar1 = 1.0f;
constexpr SkScalar SK_ScalarHalf = 0.5f;
constexpr SkScalar SK_ScalarPI = 3.14159265358979323846f;
constexpr SkScalar SK_ScalarMax = 3.402823466e+38f;
constexpr SkScalar SK_ScalarMin = -SK_ScalarMax;
constexpr SkScalar SK_ScalarInfinity = std::numeric_limits<float>::infinity();
constexpr SkScalar SK_ScalarNegativeInfinity = -std::numeric_limits<float>::infinity();
constexpr SkScalar SK_ScalarNaN = std::numeric_limits<float>::quiet_NaN();
constexpr SkScalar SK_ScalarNearlyZero = 1.0f / (1 << 12);

inline int SkScalarRoundToInt(SkScalar x) {
    return static_cast<int>(std::floor(x + 0.5f));
}
inline int SkScalarFloorToInt(SkScalar x) {
    return static_cast<int>(std::floor(x));
}
inline int SkScalarCeilToInt(SkScalar x) {
    return static_cast<int>(std::ceil(x));
}
inline SkScalar SkRadiansToDegrees(SkScalar rad) {
    return rad * (180.0f / SK_ScalarPI);
}
inline SkScalar SkDegreesToRadians(SkScalar deg) {
    return deg * (SK_ScalarPI / 180.0f);
}
inline bool SkScalarIsFinite(SkScalar x) {
    return std::isfinite(x);
}
inline bool SkScalarIsNaN(SkScalar x) {
    return std::isnan(x);
}
inline bool SkScalarNearlyZero(SkScalar x, SkScalar tolerance = SK_ScalarNearlyZero) {
    return std::fabs(x) <= tolerance;
}
inline bool SkScalarNearlyEqual(SkScalar a, SkScalar b, SkScalar tolerance = SK_ScalarNearlyZero) {
    return std::fabs(a - b) <= tolerance;
}
