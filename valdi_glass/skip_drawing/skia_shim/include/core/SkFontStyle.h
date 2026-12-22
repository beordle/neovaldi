#pragma once

#include <cstdint>

class SkFontStyle {
public:
    enum Weight {
        kInvisible_Weight   =    0,
        kThin_Weight        =  100,
        kExtraLight_Weight  =  200,
        kLight_Weight       =  300,
        kNormal_Weight      =  400,
        kMedium_Weight      =  500,
        kSemiBold_Weight    =  600,
        kBold_Weight        =  700,
        kExtraBold_Weight   =  800,
        kBlack_Weight       =  900,
        kExtraBlack_Weight  = 1000,
    };

    enum Width {
        kUltraCondensed_Width = 1,
        kExtraCondensed_Width = 2,
        kCondensed_Width      = 3,
        kSemiCondensed_Width  = 4,
        kNormal_Width         = 5,
        kSemiExpanded_Width   = 6,
        kExpanded_Width       = 7,
        kExtraExpanded_Width  = 8,
        kUltraExpanded_Width  = 9,
    };

    enum Slant {
        kUpright_Slant,
        kItalic_Slant,
        kOblique_Slant,
    };

    constexpr SkFontStyle(int weight, int width, Slant slant)
        : _weight(static_cast<int16_t>(weight)),
          _width(static_cast<int8_t>(width)),
          _slant(static_cast<int8_t>(slant)) {}

    constexpr SkFontStyle() : SkFontStyle(kNormal_Weight, kNormal_Width, kUpright_Slant) {}

    constexpr int weight() const { return _weight; }
    constexpr int width() const { return _width; }
    constexpr Slant slant() const { return static_cast<Slant>(_slant); }

    static constexpr SkFontStyle Normal() { return SkFontStyle(kNormal_Weight, kNormal_Width, kUpright_Slant); }
    static constexpr SkFontStyle Bold() { return SkFontStyle(kBold_Weight, kNormal_Width, kUpright_Slant); }
    static constexpr SkFontStyle Italic() { return SkFontStyle(kNormal_Weight, kNormal_Width, kItalic_Slant); }
    static constexpr SkFontStyle BoldItalic() { return SkFontStyle(kBold_Weight, kNormal_Width, kItalic_Slant); }

    constexpr bool operator==(const SkFontStyle& o) const {
        return _weight == o._weight && _width == o._width && _slant == o._slant;
    }
    constexpr bool operator!=(const SkFontStyle& o) const { return !(*this == o); }

private:
    int16_t _weight;
    int8_t _width;
    int8_t _slant;
};
