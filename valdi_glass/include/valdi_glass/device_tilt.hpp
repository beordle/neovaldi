#pragma once

#include "valdi_glass/scene.hpp"

#include <algorithm>
#include <cmath>
#include <optional>

namespace valdi_glass {

// How far the device leans from how it is being held, out of where gravity pulls: all a platform
// has to report. What is "straight" is not a fixed pose but the one the person holds it in: the
// first one seen, dragged along once they lean further than kMostDegrees from it, so that after they
// lie down with it the whole range is there again.
class DeviceTilt {
public:
    static constexpr float kMostDegrees = 25.0f;
    // A hand and a sensor are never still. Less than this is not a movement, and costs no frame.
    static constexpr float kNoiseDegrees = 0.25f;

    // Gravity in the axes of the screen as it is shown: x to its right, y to its bottom, z into it.
    // Upright it is (0, 1, 0), flat on a table (0, 0, 1); its length does not matter. Returns
    // whether the tilt changed.
    bool gravity(float x, float y, float z) {
        const float length = std::sqrt(x * x + y * y + z * z);
        if (!(length > 1e-3f) || !std::isfinite(length)) return false;
        const Vec2 pose{std::atan2(x, std::hypot(y, z)) * kDegrees, std::atan2(y, z) * kDegrees};
        if (pose_ && std::fabs(pose.x - pose_->x) < kNoiseDegrees && std::fabs(turn(pose_->y, pose.y)) < kNoiseDegrees) return false;
        pose_ = pose;
        if (!straight_) straight_ = pose;
        const Vec2 lean{pose.x - straight_->x, turn(straight_->y, pose.y)};
        const Vec2 held{std::clamp(lean.x, -kMostDegrees, kMostDegrees), std::clamp(lean.y, -kMostDegrees, kMostDegrees)};
        straight_->x += lean.x - held.x;
        straight_->y += lean.y - held.y;
        tilt_ = {held.x / kMostDegrees, held.y / kMostDegrees};
        return true;
    }

    // Nothing is known of the pose any more, as when the sensor stops: the next one is straight.
    void forget() { *this = {}; }

    // -1 to 1 each way: positive where the right side, or the bottom, is the lower one.
    Vec2 tilt() const { return tilt_; }

private:
    static constexpr float kDegrees = 57.2957795f;
    // The short way round from one angle to another.
    static float turn(float from, float to) { return std::remainder(to - from, 360.0f); }

    std::optional<Vec2> pose_;
    std::optional<Vec2> straight_;
    Vec2 tilt_{0.0f, 0.0f};
};

} // namespace valdi_glass
