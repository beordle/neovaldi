#pragma once

#include "include/core/SkPoint.h"
#include "include/core/SkSize.h"
#include <algorithm>

struct SkIRect {
    int32_t fLeft = 0;
    int32_t fTop = 0;
    int32_t fRight = 0;
    int32_t fBottom = 0;

    static constexpr SkIRect MakeEmpty() { return {0, 0, 0, 0}; }
    static constexpr SkIRect MakeWH(int32_t w, int32_t h) { return {0, 0, w, h}; }
    static constexpr SkIRect MakeLTRB(int32_t l, int32_t t, int32_t r, int32_t b) { return {l, t, r, b}; }
    static constexpr SkIRect MakeXYWH(int32_t x, int32_t y, int32_t w, int32_t h) { return {x, y, x + w, y + h}; }
    constexpr int32_t left() const { return fLeft; }
    constexpr int32_t top() const { return fTop; }
    constexpr int32_t right() const { return fRight; }
    constexpr int32_t bottom() const { return fBottom; }
    constexpr int32_t x() const { return fLeft; }
    constexpr int32_t y() const { return fTop; }
    constexpr int32_t width() const { return fRight - fLeft; }
    constexpr int32_t height() const { return fBottom - fTop; }
    constexpr SkISize size() const { return {width(), height()}; }
    constexpr bool isEmpty() const { return fLeft >= fRight || fTop >= fBottom; }
    constexpr bool operator==(const SkIRect& o) const {
        return fLeft == o.fLeft && fTop == o.fTop && fRight == o.fRight && fBottom == o.fBottom;
    }
    constexpr bool operator!=(const SkIRect& o) const { return !(*this == o); }
};

struct SkRect {
    SkScalar fLeft = 0;
    SkScalar fTop = 0;
    SkScalar fRight = 0;
    SkScalar fBottom = 0;

    static constexpr SkRect MakeEmpty() { return {0, 0, 0, 0}; }
    static constexpr SkRect MakeWH(SkScalar w, SkScalar h) { return {0, 0, w, h}; }
    static constexpr SkRect MakeSize(const SkSize& sz) { return {0, 0, sz.fWidth, sz.fHeight}; }
    static constexpr SkRect MakeLTRB(SkScalar l, SkScalar t, SkScalar r, SkScalar b) { return {l, t, r, b}; }
    static constexpr SkRect MakeXYWH(SkScalar x, SkScalar y, SkScalar w, SkScalar h) { return {x, y, x + w, y + h}; }
    static constexpr SkRect Make(const SkIRect& r) {
        return {static_cast<SkScalar>(r.fLeft), static_cast<SkScalar>(r.fTop),
                static_cast<SkScalar>(r.fRight), static_cast<SkScalar>(r.fBottom)};
    }
    static constexpr SkRect Make(const SkISize& s) {
        return {0, 0, static_cast<SkScalar>(s.fWidth), static_cast<SkScalar>(s.fHeight)};
    }

    constexpr SkScalar left() const { return fLeft; }
    constexpr SkScalar top() const { return fTop; }
    constexpr SkScalar right() const { return fRight; }
    constexpr SkScalar bottom() const { return fBottom; }
    constexpr SkScalar x() const { return fLeft; }
    constexpr SkScalar y() const { return fTop; }
    constexpr SkScalar width() const { return fRight - fLeft; }
    constexpr SkScalar height() const { return fBottom - fTop; }
    constexpr SkScalar centerX() const { return 0.5f * (fLeft + fRight); }
    constexpr SkScalar centerY() const { return 0.5f * (fTop + fBottom); }
    constexpr bool isEmpty() const { return !(fLeft < fRight && fTop < fBottom); }

    void setEmpty() { fLeft = fTop = fRight = fBottom = 0; }
    void setLTRB(SkScalar l, SkScalar t, SkScalar r, SkScalar b) { fLeft = l; fTop = t; fRight = r; fBottom = b; }
    void setXYWH(SkScalar x, SkScalar y, SkScalar w, SkScalar h) { fLeft = x; fTop = y; fRight = x + w; fBottom = y + h; }
    void setWH(SkScalar w, SkScalar h) { fLeft = 0; fTop = 0; fRight = w; fBottom = h; }
    void set(const SkIRect& r) {
        fLeft = static_cast<SkScalar>(r.fLeft);
        fTop = static_cast<SkScalar>(r.fTop);
        fRight = static_cast<SkScalar>(r.fRight);
        fBottom = static_cast<SkScalar>(r.fBottom);
    }

    SkIRect roundOut() const {
        return {SkScalarFloorToInt(fLeft), SkScalarFloorToInt(fTop),
                SkScalarCeilToInt(fRight), SkScalarCeilToInt(fBottom)};
    }
    SkIRect round() const {
        return {SkScalarRoundToInt(fLeft), SkScalarRoundToInt(fTop),
                SkScalarRoundToInt(fRight), SkScalarRoundToInt(fBottom)};
    }

    void offset(SkScalar dx, SkScalar dy) {
        fLeft += dx; fRight += dx; fTop += dy; fBottom += dy;
    }
    SkRect makeOffset(SkScalar dx, SkScalar dy) const {
        return {fLeft + dx, fTop + dy, fRight + dx, fBottom + dy};
    }
    void inset(SkScalar dx, SkScalar dy) {
        fLeft += dx; fRight -= dx; fTop += dy; fBottom -= dy;
    }
    void outset(SkScalar dx, SkScalar dy) { inset(-dx, -dy); }

    bool intersects(const SkRect& r) const {
        SkScalar L = std::max(fLeft, r.fLeft);
        SkScalar R = std::min(fRight, r.fRight);
        SkScalar T = std::max(fTop, r.fTop);
        SkScalar B = std::min(fBottom, r.fBottom);
        return L < R && T < B;
    }

    bool intersect(const SkRect& r) {
        SkScalar L = std::max(fLeft, r.fLeft);
        SkScalar R = std::min(fRight, r.fRight);
        SkScalar T = std::max(fTop, r.fTop);
        SkScalar B = std::min(fBottom, r.fBottom);
        if (L >= R || T >= B) return false;
        fLeft = L; fRight = R; fTop = T; fBottom = B;
        return true;
    }

    void join(const SkRect& r) {
        if (r.isEmpty()) return;
        if (isEmpty()) { *this = r; return; }
        fLeft = std::min(fLeft, r.fLeft);
        fTop = std::min(fTop, r.fTop);
        fRight = std::max(fRight, r.fRight);
        fBottom = std::max(fBottom, r.fBottom);
    }

    bool contains(SkScalar x, SkScalar y) const {
        return x >= fLeft && x < fRight && y >= fTop && y < fBottom;
    }

    constexpr bool operator==(const SkRect& o) const {
        return fLeft == o.fLeft && fTop == o.fTop && fRight == o.fRight && fBottom == o.fBottom;
    }
    constexpr bool operator!=(const SkRect& o) const { return !(*this == o); }
};
