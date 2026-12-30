#pragma once

#include "valdi_glass/scene.hpp"

#include <span>
#include <vector>

namespace valdi_glass {

// Light in the plane of the screen: where a beam goes among the glasses of a frame.
//
// The glasses are solid shapes of one refractive index in air, with the outline the shader draws,
// necks included. A ray keeps to geometric optics, and each law below has one function, so that it
// can be held against the physics by itself (tests/light_transport_test.cpp):
//
//   Snell              where a ray goes through a surface, and when it cannot (total reflection)
//   Fresnel            how much of it does, and how much is reflected
//   tunnelling         what a totally reflected ray loses to a glass that nearly touches
//   Cauchy             the refractive index of each wavelength, which is what fans white light out
//   Beer-Lambert       what the glass keeps of it on its way
//   optical path       light is n times as slow in glass, so a pulse falls behind there
//   Gaussian beam      how a beam widens as it goes
//   Planck, Stefan-Boltzmann, CIE 1931    the colour of heat, how it cools, and the colour of a wavelength

inline constexpr float kSodiumLine = 0.5893f; // µm, the wavelength a refractive index is quoted for

struct Refraction {
    bool total = false; // nothing gets through
    Vec2 through{};     // the unit direction of what does
    float reflected = 1.0f; // the share of the energy that does not, of unpolarised light
};

// A ray of unit direction `d` at a surface of unit normal `n`, which points against the ray, going
// from a medium of index `from` into one of index `to`.
Refraction refract(Vec2 d, Vec2 n, float from, float to);
Vec2 reflect(Vec2 d, Vec2 n);

// The share of a totally reflected ray that crosses a gap of `gap` to more glass: its field dies
// off in the gap as exp(-κ·gap), κ = 2π/λ·√(n²sin²θ - 1). `wavelength` is in the unit of `gap`.
float tunnelled(float gap, float cos_incidence, float index, float wavelength);

// n(λ) = A + B/λ², with A such that n is `index` at the sodium line. λ in µm, `dispersion` is B in µm².
float cauchy_index(float index, float dispersion, float wavelength);

// w(z)/w(0) = √(1 + (z/z_R)²) of a beam whose Rayleigh length is `rayleigh`; 1 when that is 0.
float beam_widening(float z, float rayleigh);

// The colour of a wavelength in µm: the CIE 1931 observer as linear sRGB. Outside the display's
// range a channel is negative.
Vec4 wavelength_color(float wavelength);

// The colour of a body at `kelvin`, its brightest channel 1, by Planck's law.
Vec4 blackbody_color(float kelvin);
// How bright it looks beside one at kHottest, by its luminance with the eye's compression.
float blackbody_brightness(float kelvin);
inline constexpr float kHottest = 3400.0f;
// The temperature of a thin edge `seconds` after it was at `kelvin`, radiating by the fourth power:
// dT/dt = -k·T⁴, so T = (T₀⁻³ + 3kt)^(-1/3).
float cooled(float kelvin, float seconds);

// The outline of glasses as light meets it: those of one merge group fused as the shader fuses them.
class GlassOutline {
public:
    // `glasses` in the order they are drawn. Those that show no outline of their own, being on another glass, are left out.
    explicit GlassOutline(std::span<const GlassInstance> glasses);

    float distance(Vec2 p) const; // negative inside
    Vec2 normal(Vec2 p) const;    // away from the glass

private:
    struct Shape {
        Vec2 center;
        Vec2 half;
        float radius;
        uint32_t corners;
        float squircle_n;
        float merge_radius;
    };
    std::vector<Shape> _shapes;
    std::vector<size_t> _group_ends; // of each run of `_shapes` that is one body of glass
};

struct LightSource {
    Vec2 at{};
    float angle = 0.0f;       // radians, 0 to the right, clockwise on the screen
    float aperture = 0.0f;    // how wide the beam starts
    float spread = 0.0f;      // radians between its outermost rays
    Vec4 color{1, 1, 1, 0};   // linear, all rays together; alpha is how much it hides of what is behind
    float power = 1.0f;
    uint32_t rays = 1;
    uint32_t bands = 1;       // how many wavelengths white is made of; 1 is the colour alone
    float index = 1.5f;
    float dispersion = 0.0f;  // Cauchy's B, µm²
    float absorption = 0.0f;  // per point of glass
    float reach = 1e6f;       // how far the front has come, as an optical path
    float length = 0.0f;      // of the pulse behind the front, along the same path; 0 for all the way
    float rayleigh = 0.0f;    // 0 for a beam that does not widen
};

struct LightSegment {
    Vec2 from{};
    Vec2 to{};
    Vec4 start{};
    Vec4 end{};
    float widening = 1.0f;
};

// The lit pieces of every ray of `source` among `glasses`, within `region`.
std::vector<LightSegment> trace_light(const LightSource& source, const GlassOutline& glasses, Rect region);

// Draws them, as beams `waist` points wide (to 1/e² of the middle) where they start.
void push_light(GlassScene& scene, std::span<const LightSegment> segments, float waist, uint32_t clip_id);

} // namespace valdi_glass
