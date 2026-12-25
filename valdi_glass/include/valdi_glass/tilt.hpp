#pragma once

#include "valdi_glass/scene.hpp"

#include <algorithm>
#include <cmath>

namespace valdi_glass {

// How far the eye is from the surface, in points: what is tilted narrows the more the closer it
// is. EYE_DISTANCE in shaders/valdi_glass.wgsl.
inline constexpr float kEyeDistance = 900.0f;
// Past this a layer is all but seen edge on. A tilt stops here and never shows its back.
inline constexpr float kMaxTiltDegrees = 80.0f;

// A plane that was turned out of the surface about the middle of a layer, seen in perspective.
// `sin_x` turns it about the horizontal through the middle, its top going away; `sin_y` about the
// vertical, its right side going away. A point is given where it would be without the tilt, and
// comes out where it is seen; tilt_point in shaders/valdi_glass.wgsl is the same.
struct Tilt {
    Vec2 center;
    float sin_x = 0.0f;
    float sin_y = 0.0f;

    static float sine(float degrees) {
        return std::sin(std::clamp(degrees, -kMaxTiltDegrees, kMaxTiltDegrees) * 0.01745329252f);
    }
    static Tilt of(const ClipRect& plane) {
        return {{plane.x + plane.w * 0.5f, plane.y + plane.h * 0.5f}, plane.tilt_x, plane.tilt_y};
    }

    Vec2 seen(Vec2 p) const {
        const float x = p.x - center.x;
        const float y = p.y - center.y;
        const float w = std::max(0.05f, 1.0f + (sin_y * x - sin_x * cos_y() * y) / kEyeDistance);
        return {center.x + (cos_y() * x + sin_x * sin_y * y) / w, center.y + cos_x() * y / w};
    }

    // The point of the plane that is seen at `p`: what a finger there touches.
    Vec2 touched(Vec2 p) const {
        const float x = p.x - center.x;
        const float y = p.y - center.y;
        const float g = sin_y / kEyeDistance;
        const float h = -sin_x * cos_y() / kEyeDistance;
        const float a = cos_y() - x * g;
        const float b = sin_x * sin_y - x * h;
        const float c = -y * g;
        const float d = cos_x() - y * h;
        const float det = a * d - b * c;
        if (std::fabs(det) < 1e-6f) return center;
        return {center.x + (x * d - b * y) / det, center.y + (a * y - c * x) / det};
    }

    // The upright box around a box of the plane as it is seen.
    Rect bounds(const Rect& r) const {
        const Vec2 corners[4] = {
            seen({r.x, r.y}), seen({r.x + r.w, r.y}), seen({r.x, r.y + r.h}), seen({r.x + r.w, r.y + r.h})};
        Vec2 low = corners[0];
        Vec2 high = corners[0];
        for (const Vec2& c : corners) {
            low = {std::min(low.x, c.x), std::min(low.y, c.y)};
            high = {std::max(high.x, c.x), std::max(high.y, c.y)};
        }
        return {low.x, low.y, high.x - low.x, high.y - low.y};
    }

private:
    float cos_x() const { return std::sqrt(std::max(0.0f, 1.0f - sin_x * sin_x)); }
    float cos_y() const { return std::sqrt(std::max(0.0f, 1.0f - sin_y * sin_y)); }
};

// The upright box on the surface of a box drawn with clip `clip_id`: itself, unless it lies in a
// tilted plane.
inline Rect on_surface(const std::vector<ClipRect>& clips, uint32_t clip_id, const Rect& box) {
    if (clip_id >= clips.size() || clips[clip_id].plane == 0) return box;
    return Tilt::of(clips[clips[clip_id].plane]).bounds(box);
}

// The upright box on the surface of a glass.
inline Rect on_surface(const std::vector<ClipRect>& clips, const GlassInstance& g) {
    return on_surface(clips, g.clip_id, {g.x, g.y, g.w, g.h});
}

} // namespace valdi_glass
