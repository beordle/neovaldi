#include "valdi_glass/aurora.hpp"

#include <algorithm>
#include <cmath>
#include <numbers>

namespace valdi_glass {

namespace {

constexpr float kTurn = 2.0f * std::numbers::pi_v<float>;
constexpr float kLowest = 85.0f;   // km
constexpr float kHighest = 330.0f;
constexpr int kPieces = 9;         // of one ray, closer together where the light changes faster, low down

struct Line {
    float wavelength;    // µm
    float peak;          // km, for the weakest electrons that make it
    float deeper;        // km lower at full energy
    float scale;         // km, the height over which the air thins out by e
    float strength;
    float strengthens;   // power of the energy
};
constexpr Line kLines[] = {
    {0.5577f, 126.0f, 20.0f, 17.0f, 1.0f, 1.0f},   // O(¹S)
    {0.6300f, 225.0f, 12.0f, 42.0f, 0.42f, 0.6f},  // O(¹D), which collisions quench lower down
    {0.4278f, 108.0f, 14.0f, 9.0f, 0.85f, 2.2f},   // N₂⁺, the hem of a strong one
};

float wave(float turns) { return std::sin(kTurn * turns); }

struct Sheet {
    int rays;
    float base;      // where its foot is, 0..1 down the sky
    float fold;      // how far it folds, in widths of the sky
    float speed;
    float phase;
    float strength;
};
constexpr Sheet kSheets[] = {
    {52, 0.93f, 0.105f, 1.0f, 0.0f, 1.0f},
    {30, 0.74f, 0.150f, -0.7f, 0.37f, 0.5f},
};

} // namespace

float chapman(float z) { return std::exp(1.0f - z - std::exp(-z)); }

Vec4 aurora_color(float height, float energy) {
    const float e = std::clamp(energy, 0.0f, 1.0f);
    Vec4 sum{0, 0, 0, 0};
    for (const Line& line : kLines) {
        const Vec4 c = wavelength_color(line.wavelength);
        const float most = std::max({c.r, c.g, c.b});
        const float q = chapman((height - line.peak + line.deeper * e) / line.scale) * line.strength * std::pow(e, line.strengthens);
        // A pure line is outside of what a display can show; a little white brings it in.
        sum.r += q * (std::max(c.r / most, 0.0f) * 0.94f + 0.06f);
        sum.g += q * (std::max(c.g / most, 0.0f) * 0.94f + 0.06f);
        sum.b += q * (std::max(c.b / most, 0.0f) * 0.94f + 0.06f);
    }
    return sum;
}

float aurora_waist(const Aurora& aurora) { return aurora.sky.w / 95.0f; }

std::vector<LightSegment> aurora_curtain(const Aurora& aurora) {
    std::vector<LightSegment> light;
    const Rect& sky = aurora.sky;
    if (aurora.energy <= 0.004f || sky.w <= 0.0f || sky.h <= 0.0f) return light;
    const Vec2 zenith{sky.x + sky.w * 0.5f, sky.y - sky.h * 1.9f};
    for (const Sheet& sheet : kSheets) {
        const float t = aurora.time * sheet.speed;
        for (int i = 0; i < sheet.rays; ++i) {
            // Evenly along the sheet, not across the sky: where the sheet turns back on itself the
            // rays crowd, and that is all the brightness of a fold there is.
            const float u = (static_cast<float>(i) + 0.5f) / static_cast<float>(sheet.rays);
            const float s = u + sheet.phase;
            const float across = u * 1.3f - 0.15f + sheet.fold * (wave(1.6f * s - 0.045f * t) + 0.45f * wave(3.7f * s + 0.07f * t + 0.2f));
            const float nearer = 0.055f * wave(1.6f * s - 0.045f * t + 0.25f) + 0.02f * wave(5.3f * s - 0.1f * t);
            Vec2 foot{sky.x + sky.w * across, sky.y + sky.h * (sheet.base + nearer)};

            // Where electrons rain in moves along the sheet, faster than its folds.
            const float rain = 0.62f + 0.26f * wave(2.3f * s + 0.21f * t) + 0.12f * wave(9.1f * s - 0.47f * t);
            float energy = aurora.energy * rain;
            if (aurora.pull > 0.0f) {
                // A finger is a storm: the field lines are drawn to it, and it is brighter there.
                const float away = (foot.x - aurora.touch.x) / (sky.w * 0.24f);
                const float held = aurora.pull * std::exp(-away * away);
                foot.x += (aurora.touch.x - foot.x) * held * 0.55f;
                foot.y += std::clamp(aurora.touch.y - foot.y, -sky.h * 0.45f, sky.h * 0.2f) * held * 0.75f;
                energy = std::min(energy + held * 0.55f, 1.0f);
            }

            const Vec2 up{zenith.x - foot.x, zenith.y - foot.y};
            const float reach = sky.h * sheet.base / std::hypot(up.x, up.y);
            const auto at = [&](float share) { return Vec2{foot.x + up.x * reach * share, foot.y + up.y * reach * share}; };
            const auto shine = [&](float share) {
                const Vec4 c = aurora_color(kLowest + (kHighest - kLowest) * share, energy);
                const float power = 0.34f * sheet.strength * (0.35f + 0.65f * energy);
                return Vec4{c.r * power, c.g * power, c.b * power, 0.0f};
            };
            for (int k = 0; k < kPieces; ++k) {
                const float a = static_cast<float>(k) / kPieces, b = static_cast<float>(k + 1) / kPieces;
                light.push_back({at(a * a), at(b * b), shine(a * a), shine(b * b), 1.0f});
            }
        }
    }
    return light;
}

} // namespace valdi_glass
