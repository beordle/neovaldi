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
// vertical, its right side going away. Before either, `turn` turns it on the surface, in radians. A point is given where it would be without the tilt, and
// comes out where it is seen; tilt_point in shaders/valdi_glass.wgsl is the same.
struct Tilt {
    Vec2 center;
    float sin_x = 0.0f;
    float sin_y = 0.0f;
    float turn = 0.0f;

    static float sine(float degrees) {
        return std::sin(std::clamp(degrees, -kMaxTiltDegrees, kMaxTiltDegrees) * 0.01745329252f);
    }
    static Tilt of(const ClipRect& plane) {
        return {{plane.x + plane.w * 0.5f, plane.y + plane.h * 0.5f}, plane.tilt_x, plane.tilt_y, plane.rotation};
    }

    Vec2 seen(Vec2 p) const {
        const Vec2 on_plane = turned({p.x - center.x, p.y - center.y}, turn);
        const float x = on_plane.x;
        const float y = on_plane.y;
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
        const Vec2 back = turned({(x * d - b * y) / det, (a * y - c * x) / det}, -turn);
        return {center.x + back.x, center.y + back.y};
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
    static Vec2 turned(Vec2 v, float angle) {
        if (angle == 0.0f) return v;
        const float c = std::cos(angle);
        const float s = std::sin(angle);
        return {v.x * c - v.y * s, v.x * s + v.y * c};
    }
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

// What a box covers of the surface: an upright box, or the four-sided figure a tilted one is seen as.
struct Footprint {
    Rect bounds;
    // In order around it, where it is tilted.
    Vec2 corners[4] = {};
    bool tilted = false;

    static Footprint upright(const Rect& box) { return {box}; }
    static Footprint of(const std::vector<ClipRect>& clips, const GlassInstance& g) {
        return of(clips, g.clip_id, {g.x, g.y, g.w, g.h});
    }
    // Of a box drawn with clip `clip_id`.
    static Footprint of(const std::vector<ClipRect>& clips, uint32_t clip_id, const Rect& r) {
        if (clip_id >= clips.size() || clips[clip_id].plane == 0) return upright(r);
        const Tilt tilt = Tilt::of(clips[clips[clip_id].plane]);
        return {tilt.bounds(r),
                {tilt.seen({r.x, r.y}), tilt.seen({r.x + r.w, r.y}), tilt.seen({r.x + r.w, r.y + r.h}), tilt.seen({r.x, r.y + r.h})},
                true};
    }

    Vec2 corner(int i) const {
        if (tilted) return corners[i];
        return {i == 0 || i == 3 ? bounds.x : bounds.x + bounds.w, i < 2 ? bounds.y : bounds.y + bounds.h};
    }
};

// Whether two footprints cover a common part of the surface. Things side by side on a tilted wall
// do not, though the upright boxes around them may.
inline bool meet(const Footprint& a, const Footprint& b) {
    // In double, as sums of floats round.
    const auto apart = [](double low, double length, double other_low, double other_length) {
        return low >= other_low + other_length || other_low >= low + length;
    };
    if (apart(a.bounds.x, a.bounds.w, b.bounds.x, b.bounds.w) || apart(a.bounds.y, a.bounds.h, b.bounds.y, b.bounds.h)) return false;
    if (!a.tilted && !b.tilted) return true;
    // Both are convex: they are apart if a line along a side of either has them on its two sides.
    for (const Footprint* sides : {&a, &b}) {
        for (int i = 0; i < 4; ++i) {
            const Vec2 from = sides->corner(i);
            const Vec2 to = sides->corner((i + 1) % 4);
            const double nx = static_cast<double>(to.y) - from.y;
            const double ny = static_cast<double>(from.x) - to.x;
            double low_a = 0.0, high_a = 0.0, low_b = 0.0, high_b = 0.0;
            for (int k = 0; k < 4; ++k) {
                const Vec2 ca = a.corner(k);
                const Vec2 cb = b.corner(k);
                const double da = (ca.x - static_cast<double>(from.x)) * nx + (ca.y - static_cast<double>(from.y)) * ny;
                const double db = (cb.x - static_cast<double>(from.x)) * nx + (cb.y - static_cast<double>(from.y)) * ny;
                low_a = k == 0 ? da : std::min(low_a, da);
                high_a = k == 0 ? da : std::max(high_a, da);
                low_b = k == 0 ? db : std::min(low_b, db);
                high_b = k == 0 ? db : std::max(high_b, db);
            }
            if (high_a <= low_b || high_b <= low_a) return false;
        }
    }
    return true;
}

} // namespace valdi_glass
