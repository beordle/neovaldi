#pragma once

#include "include/core/SkScalar.h"

struct SkISize {
    int32_t fWidth = 0;
    int32_t fHeight = 0;

    static constexpr SkISize Make(int32_t w, int32_t h) { return {w, h}; }
    static constexpr SkISize MakeEmpty() { return {0, 0}; }
    constexpr int32_t width() const { return fWidth; }
    constexpr int32_t height() const { return fHeight; }
    constexpr bool isEmpty() const { return fWidth <= 0 || fHeight <= 0; }
    constexpr bool operator==(const SkISize& o) const { return fWidth == o.fWidth && fHeight == o.fHeight; }
    constexpr bool operator!=(const SkISize& o) const { return !(*this == o); }
};

struct SkSize {
    SkScalar fWidth = 0;
    SkScalar fHeight = 0;

    static constexpr SkSize Make(SkScalar w, SkScalar h) { return {w, h}; }
    static constexpr SkSize MakeEmpty() { return {0, 0}; }
    constexpr SkScalar width() const { return fWidth; }
    constexpr SkScalar height() const { return fHeight; }
    constexpr bool isEmpty() const { return fWidth <= 0 || fHeight <= 0; }
    SkISize toRound() const { return {SkScalarRoundToInt(fWidth), SkScalarRoundToInt(fHeight)}; }
    constexpr bool operator==(const SkSize& o) const { return fWidth == o.fWidth && fHeight == o.fHeight; }
    constexpr bool operator!=(const SkSize& o) const { return !(*this == o); }
};
