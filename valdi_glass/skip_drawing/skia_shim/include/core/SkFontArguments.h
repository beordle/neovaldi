#pragma once

#include <cstdint>

struct SkFontArguments {
    struct VariationPosition {
        struct Coordinate {
            uint32_t axis = 0;
            float value = 0.0f;
        };
        const Coordinate* coordinates = nullptr;
        int coordinateCount = 0;
    };

    SkFontArguments& setVariationDesignPosition(VariationPosition position) {
        _position = position;
        return *this;
    }
    VariationPosition getVariationDesignPosition() const { return _position; }

private:
    VariationPosition _position;
};
