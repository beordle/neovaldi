#pragma once

#include "include/core/SkScalar.h"
#include "include/core/SkTypes.h"

using SkAlpha = uint8_t;
using SkColor = uint32_t;

constexpr inline SkColor SkColorSetARGB(uint32_t a, uint32_t r, uint32_t g, uint32_t b) {
    return ((a & 0xFFu) << 24) | ((r & 0xFFu) << 16) | ((g & 0xFFu) << 8) | (b & 0xFFu);
}
constexpr inline SkColor SkColorSetRGB(uint32_t r, uint32_t g, uint32_t b) {
    return SkColorSetARGB(0xFFu, r, g, b);
}
constexpr inline uint8_t SkColorGetA(SkColor c) { return (c >> 24) & 0xFFu; }
constexpr inline uint8_t SkColorGetR(SkColor c) { return (c >> 16) & 0xFFu; }
constexpr inline uint8_t SkColorGetG(SkColor c) { return (c >> 8) & 0xFFu; }
constexpr inline uint8_t SkColorGetB(SkColor c) { return c & 0xFFu; }
constexpr inline SkColor SkColorSetA(SkColor c, uint32_t a) {
    return (c & 0x00FFFFFFu) | ((a & 0xFFu) << 24);
}

constexpr SkColor SK_ColorTRANSPARENT = 0x00000000u;
constexpr SkColor SK_ColorBLACK       = 0xFF000000u;
constexpr SkColor SK_ColorDKGRAY      = 0xFF444444u;
constexpr SkColor SK_ColorGRAY        = 0xFF888888u;
constexpr SkColor SK_ColorLTGRAY      = 0xFFCCCCCCu;
constexpr SkColor SK_ColorWHITE       = 0xFFFFFFFFu;
constexpr SkColor SK_ColorRED         = 0xFFFF0000u;
constexpr SkColor SK_ColorGREEN       = 0xFF00FF00u;
constexpr SkColor SK_ColorBLUE        = 0xFF0000FFu;
constexpr SkColor SK_ColorYELLOW      = 0xFFFFFF00u;
constexpr SkColor SK_ColorCYAN        = 0xFF00FFFFu;
constexpr SkColor SK_ColorMAGENTA     = 0xFFFF00FFu;

struct SkColor4f {
    float fR = 0.0f;
    float fG = 0.0f;
    float fB = 0.0f;
    float fA = 0.0f;

    static constexpr SkColor4f FromColor(SkColor c) {
        return {
            static_cast<float>(SkColorGetR(c)) / 255.0f,
            static_cast<float>(SkColorGetG(c)) / 255.0f,
            static_cast<float>(SkColorGetB(c)) / 255.0f,
            static_cast<float>(SkColorGetA(c)) / 255.0f,
        };
    }
    SkColor toSkColor() const {
        auto clamp8 = [](float v) -> uint32_t {
            if (v <= 0.0f) return 0;
            if (v >= 1.0f) return 255;
            return static_cast<uint32_t>(v * 255.0f + 0.5f);
        };
        return SkColorSetARGB(clamp8(fA), clamp8(fR), clamp8(fG), clamp8(fB));
    }
};
