#pragma once

#include "valdi_glass/light_transport.hpp"

#include <vector>

namespace valdi_glass {

// A curtain of northern lights, from what makes one:
//
//   the lines of its spectrum    oxygen's green (557.7 nm) and red (630.0 nm), nitrogen's violet (427.8 nm)
//   Chapman's layer              how bright each of them is at each height of the atmosphere
//   how deep electrons get       the more energy they have, the lower the light, down to a violet hem
//   a folded sheet seen edge on  is bright where it folds, as the eye looks along more of it
//   field lines                  every ray points to the one place overhead where they seem to meet
//
// It is a sheet of beams, drawn by push_light.
struct Aurora {
    Rect sky{};           // from the highest light at the top to the lowest at the bottom
    float time = 0.0f;    // seconds; the folds drift by it
    float energy = 0.5f;  // 0 dark, 1 a storm
    Vec2 touch{};         // where the field is disturbed
    float pull = 0.0f;    // and how much, 0..1
};

// q(z)/q(peak) = exp(1 - z - e^(-z)), z in scale heights above the peak.
float chapman(float z);

// Its colour `height` kilometres up, for electrons of `energy` as above.
Vec4 aurora_color(float height, float energy);

std::vector<LightSegment> aurora_curtain(const Aurora& aurora);
// Half of how wide one of its rays is drawn, for push_light.
float aurora_waist(const Aurora& aurora);

} // namespace valdi_glass
