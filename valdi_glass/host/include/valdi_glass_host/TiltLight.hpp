#pragma once

#include <algorithm>
#include <cmath>

namespace valdi_glass::host {

// Where the light on the glass comes from on a device that is held: a point of the surface, each
// side from 0 to 1, that goes with how the device is tilted.
//
// A hand is never still, and every move of the light has all the glass on screen drawn again. So
// the light rests until the device is held noticeably another way, then goes all the way there.
class TiltLight {
public:
    static constexpr float kLeavesAt = 0.03f;  // The light sets off once it is this far from where it should be,
    static constexpr float kArrivesAt = 0.004f; // and is there when it is this close.
    static constexpr float kFollowSeconds = 0.05f;

    TiltLight(float u, float v) : _u(u), _v(v) {}

    float u() const { return _u; }
    float v() const { return _v; }

    // The light belongs at (u, v), `dtSeconds` after the last call. Returns whether it moved.
    bool follow(float u, float v, float dtSeconds) {
        const float away = std::max(std::fabs(u - _u), std::fabs(v - _v));
        if (!_moving && away < kLeavesAt) return false;
        _moving = away > kArrivesAt;
        if (!_moving) return false;
        const float part = 1.0f - std::exp(-std::max(dtSeconds, 0.0f) / kFollowSeconds);
        _u += (u - _u) * part;
        _v += (v - _v) * part;
        return true;
    }

private:
    float _u;
    float _v;
    bool _moving = false;
};

} // namespace valdi_glass::host
