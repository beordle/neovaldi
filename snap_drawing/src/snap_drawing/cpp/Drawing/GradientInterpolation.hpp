//
//  GradientInterpolation.hpp
//  snap_drawing
//

#pragma once

#include "snap_drawing/cpp/Utils/Aliases.hpp"
#include "snap_drawing/cpp/Utils/Color.hpp"
#include "snap_drawing/cpp/Utils/Scalar.hpp"

#include "include/effects/SkGradientShader.h"

#include <vector>

namespace snap::drawing {

/**
 * What the colors between two stops of a gradient are mixed in. As in CSS, a color counts by its
 * opacity in all of them.
 * The numbers are those of preprocessGradient() in valdi/runtime/Attributes.
 */
enum class GradientInterpolation {
    /** the values that a display is sent */
    Encoded = 0,
    /** "in oklab": as the eye sees what is between two colors */
    Oklab = 1,
    /** "in srgb-linear": light */
    Linear = 2,
};

/** Of a gradient whose colors go around the center of what it fills. */
struct GradientSweep {
    /** In radians, clockwise from the right. */
    Scalar start = 0;
    /**
     * Whether the angles are those of a circle that was stretched with a square to what is filled,
     * so that the diagonals of any box are at 45 degrees.
     */
    bool isElliptical = false;

    bool operator==(const GradientSweep& other) const {
        return start == other.start && isElliptical == other.isElliptical;
    }
    bool operator!=(const GradientSweep& other) const {
        return !(*this == other);
    }
};

inline SkGradientShader::Interpolation toSkInterpolation(GradientInterpolation interpolation) {
    using Interpolation = SkGradientShader::Interpolation;
    Interpolation out;
    out.fInPremul = Interpolation::InPremul::kYes;
    switch (interpolation) {
        case GradientInterpolation::Encoded:
            out.fColorSpace = Interpolation::ColorSpace::kDestination;
            break;
        case GradientInterpolation::Oklab:
            out.fColorSpace = Interpolation::ColorSpace::kOKLab;
            break;
        case GradientInterpolation::Linear:
            out.fColorSpace = Interpolation::ColorSpace::kSRGBLinear;
            break;
    }
    return out;
}

inline std::vector<SkColor4f> toSkColors(const std::vector<Color>& colors) {
    std::vector<SkColor4f> out;
    out.reserve(colors.size());
    for (const auto& color : colors) {
        out.emplace_back(SkColor4f::FromColor(color.getSkValue()));
    }
    return out;
}

} // namespace snap::drawing
