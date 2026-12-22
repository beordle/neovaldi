#pragma once

#include "include/core/SkScalar.h"

struct SkIPoint {
    int32_t fX = 0;
    int32_t fY = 0;
    static constexpr SkIPoint Make(int32_t x, int32_t y) { return {x, y}; }
    constexpr int32_t x() const { return fX; }
    constexpr int32_t y() const { return fY; }
};

struct SkPoint {
    SkScalar fX = 0;
    SkScalar fY = 0;

    static constexpr SkPoint Make(SkScalar x, SkScalar y) { return {x, y}; }
    constexpr SkScalar x() const { return fX; }
    constexpr SkScalar y() const { return fY; }
    void set(SkScalar x, SkScalar y) { fX = x; fY = y; }
    void offset(SkScalar dx, SkScalar dy) { fX += dx; fY += dy; }
    SkScalar length() const { return std::sqrt(fX * fX + fY * fY); }
    static SkScalar Length(SkScalar x, SkScalar y) { return std::sqrt(x * x + y * y); }

    constexpr bool operator==(const SkPoint& o) const { return fX == o.fX && fY == o.fY; }
    constexpr bool operator!=(const SkPoint& o) const { return !(*this == o); }
    constexpr SkPoint operator+(const SkPoint& o) const { return {fX + o.fX, fY + o.fY}; }
    constexpr SkPoint operator-(const SkPoint& o) const { return {fX - o.fX, fY - o.fY}; }
};

using SkVector = SkPoint;
