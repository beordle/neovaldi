#pragma once

#include "include/core/SkScalar.h"
#include <cstdint>

struct SkFontMetrics {
    enum FontMetricsFlags : uint32_t {
        kUnderlineThicknessIsValid_Flag = 1 << 0,
        kUnderlinePositionIsValid_Flag  = 1 << 1,
        kStrikeoutThicknessIsValid_Flag = 1 << 2,
        kStrikeoutPositionIsValid_Flag  = 1 << 3,
        kBoundsInvalid_Flag             = 1 << 4,
    };

    uint32_t fFlags = 0;
    SkScalar fTop = 0;
    SkScalar fAscent = 0;
    SkScalar fDescent = 0;
    SkScalar fBottom = 0;
    SkScalar fLeading = 0;
    SkScalar fAvgCharWidth = 0;
    SkScalar fMaxCharWidth = 0;
    SkScalar fXMin = 0;
    SkScalar fXMax = 0;
    SkScalar fXHeight = 0;
    SkScalar fCapHeight = 0;
    SkScalar fUnderlineThickness = 0;
    SkScalar fUnderlinePosition = 0;
    SkScalar fStrikeoutThickness = 0;
    SkScalar fStrikeoutPosition = 0;

    bool hasUnderlineThickness(SkScalar* thickness) const {
        if (fFlags & kUnderlineThicknessIsValid_Flag) {
            if (thickness) *thickness = fUnderlineThickness;
            return true;
        }
        return false;
    }
    bool hasUnderlinePosition(SkScalar* position) const {
        if (fFlags & kUnderlinePositionIsValid_Flag) {
            if (position) *position = fUnderlinePosition;
            return true;
        }
        return false;
    }
    bool hasStrikeoutThickness(SkScalar* thickness) const {
        if (fFlags & kStrikeoutThicknessIsValid_Flag) {
            if (thickness) *thickness = fStrikeoutThickness;
            return true;
        }
        return false;
    }
    bool hasStrikeoutPosition(SkScalar* position) const {
        if (fFlags & kStrikeoutPositionIsValid_Flag) {
            if (position) *position = fStrikeoutPosition;
            return true;
        }
        return false;
    }
};
