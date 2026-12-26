#pragma once

#include "valdi_glass/scene.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

namespace valdi_glass {

// A rectangle the way a scene instance states one: its box, and how far it is turned about the
// centre of that box.
struct PlacedRect {
    Rect box;
    float rotation = 0.0f;
};

// Where a layer's own coordinates land on the surface: its transform and that of every layer
// above it, as one scale along the layer's own axes, one rotation and one translation. It is
// what the scene is built from, and the one place that decides what a transform does to a
// position, a rectangle, a length and a corner.
//
// An instance has a box and at most an angle, so this holds every combination of transforms but
// one: a layer turned inside a layer scaled differently along x and y is sheared, unless it is
// turned by a multiple of 90 degrees. The shear is dropped: the layer keeps its centre, the
// direction of its x axis and its size along both of its axes, and stays a rectangle.
struct LayerSpace {
    // Where the layer's (0, 0) is.
    float x = 0.0f;
    float y = 0.0f;
    // Points on the surface per point of the layer. A negative one mirrors.
    float scale_x = 1.0f;
    float scale_y = 1.0f;
    // Radians from the surface's axes to the layer's.
    float rotation = 0.0f;

    // The layer's transform is applied inside this space: scaled and turned about the centre of
    // its frame, then moved. The frame is `frame` in this space's coordinates.
    LayerSpace child(const Rect& frame, Vec2 translation, Vec2 scale, float turn) const {
        const Vec2 center = point({frame.x + translation.x + frame.w * 0.5f, frame.y + translation.y + frame.h * 0.5f});
        LayerSpace space;
        space.scale_x = scale_x * scale.x;
        space.scale_y = scale_y * scale.y;
        space.rotation = rotation;
        if (turn != 0.0f) {
            // Where the layer's axes point, seen from this space before its own rotation.
            const float c = std::cos(turn);
            const float s = std::sin(turn);
            const Vec2 axis_x{scale_x * c * scale.x, scale_y * s * scale.x};
            const Vec2 axis_y{-scale_x * s * scale.y, scale_y * c * scale.y};
            // Mirroring along one axis is also a half turn and mirroring along the other. A layer
            // mirrored along x stays that, so that its picture and its gradient keep their top.
            const float side = space.scale_x < 0.0f ? -1.0f : 1.0f;
            const bool mirrored = axis_x.x * axis_y.y - axis_x.y * axis_y.x < 0.0f;
            space.scale_x = std::hypot(axis_x.x, axis_x.y) * side;
            space.scale_y = std::hypot(axis_y.x, axis_y.y) * (mirrored ? -side : side);
            space.rotation += std::atan2(axis_x.y * side, axis_x.x * side);
        }
        const float half_w = frame.w * space.scale_x * 0.5f;
        const float half_h = frame.h * space.scale_y * 0.5f;
        const Vec2 corner = space.turned({half_w, half_h});
        space.x = center.x - corner.x;
        space.y = center.y - corner.y;
        return space;
    }

    // The same space with its origin at another of its points.
    LayerSpace moved(Vec2 origin) const {
        LayerSpace space = *this;
        const Vec2 p = point(origin);
        space.x = p.x;
        space.y = p.y;
        return space;
    }

    // The space of what is drawn under a further transform given as a matrix, column by column: its
    // x axis, its y axis and where it puts the origin. A shear in it is dropped, as above.
    LayerSpace under(Vec2 axis_x, Vec2 axis_y, Vec2 origin) const {
        if (axis_x.y == 0.0f && axis_y.x == 0.0f) return child({}, origin, {axis_x.x, axis_y.y}, 0.0f);
        const float length_x = std::hypot(axis_x.x, axis_x.y);
        if (length_x <= 0.0f) return child({}, origin, {0.0f, 0.0f}, 0.0f);
        const float area = axis_x.x * axis_y.y - axis_x.y * axis_y.x;
        return child({}, origin, {length_x, area / length_x}, std::atan2(axis_x.y, axis_x.x));
    }

    // The same space without its turn, about the centre of `r`: how a layer lies in a plane that is
    // turned for it (GlassScene::push_plane).
    LayerSpace unturned(const Rect& r) const {
        LayerSpace space = *this;
        const Vec2 center = point({r.x + r.w * 0.5f, r.y + r.h * 0.5f});
        space.rotation = 0.0f;
        space.x = center.x - (r.x + r.w * 0.5f) * scale_x;
        space.y = center.y - (r.y + r.h * 0.5f) * scale_y;
        return space;
    }

    // Whether the axes run along those of the surface, whichever way round.
    bool is_square_on() const {
        return rotation == 0.0f || std::min(std::fabs(std::sin(rotation)), std::fabs(std::cos(rotation))) < 1e-4f;
    }

    // How finely a picture has to be rasterised to be sharp in this space, as a multiple of the
    // density that is right without a transform. It moves in steps, so that a layer that is being
    // scaled takes a new picture a few times on its way and not on every frame; what lies between
    // the steps is left to filtering, which shows a picture up to 4% enlarged, or reduced by less
    // than half, without visible loss.
    float raster_scale() const {
        const float s = std::max(std::fabs(scale_x), std::fabs(scale_y));
        if (!(s > 0.0f)) return 1.0f;
        if (s <= 1.04f) return s >= 0.5f ? 1.0f : std::max(0.125f, std::exp2(std::ceil(std::log2(s))));
        constexpr float kStep = 1.25f;
        return std::pow(kStep, std::ceil(std::log(s / 1.04f) / std::log(kStep)));
    }

    // Whether a transform is in effect: without one, coordinates are only moved.
    bool is_transformed() const { return scale_x != 1.0f || scale_y != 1.0f || rotation != 0.0f; }

    Vec2 point(Vec2 p) const {
        const Vec2 v = vector(p);
        return {x + v.x, y + v.y};
    }

    // The point of the layer that lands at `p` of the surface; the origin when the layer has no size.
    Vec2 local(Vec2 p) const {
        if (scale_x == 0.0f || scale_y == 0.0f) return {0.0f, 0.0f};
        const float c = std::cos(rotation);
        const float s = std::sin(rotation);
        const float dx = p.x - x;
        const float dy = p.y - y;
        return {(dx * c + dy * s) / scale_x, (dy * c - dx * s) / scale_y};
    }

    // A distance with a direction, such as the offset of a shadow.
    Vec2 vector(Vec2 v) const { return turned({v.x * scale_x, v.y * scale_y}); }

    // A distance without one: a border, a blur. Scaled by the geometric mean of the two scales,
    // since no instance has a border that is wider on two of its sides.
    float length(float v) const {
        const float sx = std::fabs(scale_x);
        const float sy = std::fabs(scale_y);
        return v * (sx == sy ? sx : std::sqrt(sx * sy));
    }

    // The radius of the corners of a rectangle of `w` by `h`. An instance has round corners, not
    // elliptical ones, so the larger scale counts, up to half the shorter side: a capsule and a
    // circle stay as round as their box allows, however they are stretched.
    float corner_radius(float radius, float w, float h) const {
        const float sx = std::fabs(scale_x);
        const float sy = std::fabs(scale_y);
        if (sx == 1.0f && sy == 1.0f) return radius;
        return std::min(radius * std::max(sx, sy), 0.5f * std::max(0.0f, std::min(w * sx, h * sy)));
    }

    // The same for corners that each have a radius of their own, of an instance placed by place(),
    // or by place_upright() when `upright`. Mirrored and turned with the layer.
    Corners corners(const Corners& c, float w, float h, bool upright = false) const {
        if (c.shrink == 0) return {corner_radius(c.radius, w, h)};
        // Clockwise from the top left, as on the layer.
        float r[4];
        for (int i = 0; i < 4; ++i) r[i] = corner_radius(c.at(i), w, h);
        if (scale_x < 0.0f) {
            std::swap(r[0], r[1]);
            std::swap(r[2], r[3]);
        }
        if (scale_y < 0.0f) {
            std::swap(r[0], r[3]);
            std::swap(r[1], r[2]);
        }
        int turns = 0;
        if (upright && rotation != 0.0f) {
            turns = static_cast<int>(std::lround(rotation / 1.57079632679f)) % 4;
            if (turns < 0) turns += 4;
        }
        return {r[(4 - turns) % 4], r[(5 - turns) % 4], r[(6 - turns) % 4], r[(7 - turns) % 4]};
    }

    // A point of the rectangle `r` of the layer, counted from the top left of the box place(r)
    // gives and along the sides of that box.
    Vec2 in_box(const Rect& r, Vec2 p) const {
        const float dx = scale_x < 0.0f ? r.x + r.w - p.x : p.x - r.x;
        const float dy = scale_y < 0.0f ? r.y + r.h - p.y : p.y - r.y;
        return {dx * std::fabs(scale_x), dy * std::fabs(scale_y)};
    }

    // A rectangle of the layer, for an instance that has a rotation.
    PlacedRect place(const Rect& r) const {
        Rect box{x + r.x * scale_x, y + r.y * scale_y, r.w * scale_x, r.h * scale_y};
        if (rotation != 0.0f) {
            const Vec2 center = point({r.x + r.w * 0.5f, r.y + r.h * 0.5f});
            box.x = center.x - box.w * 0.5f;
            box.y = center.y - box.h * 0.5f;
        }
        // Mirrored: the box starts at what was its far side.
        if (box.w < 0.0f) {
            box.x += box.w;
            box.w = -box.w;
        }
        if (box.h < 0.0f) {
            box.y += box.h;
            box.h = -box.h;
        }
        return {box, rotation};
    }

    // The same for an instance that has none (glass, a progressive blur, a mesh gradient): upright
    // about the same centre, on its side when that is nearer to how it is turned. Exact at every
    // multiple of 90 degrees.
    Rect place_upright(const Rect& r) const {
        const PlacedRect placed = place(r);
        const Rect& b = placed.box;
        if (rotation == 0.0f || std::fabs(std::cos(rotation)) >= std::fabs(std::sin(rotation))) return b;
        return {b.x + (b.w - b.h) * 0.5f, b.y + (b.h - b.w) * 0.5f, b.h, b.w};
    }

    // The upright box around a rectangle of the layer.
    Rect bounds(const Rect& r) const {
        const PlacedRect placed = place(r);
        return turned_bounds(placed.box, placed.rotation);
    }

private:
    Vec2 turned(Vec2 v) const {
        if (rotation == 0.0f) return v;
        const float c = std::cos(rotation);
        const float s = std::sin(rotation);
        return {v.x * c - v.y * s, v.x * s + v.y * c};
    }
};

// Writes the bounds of an instance.
template <typename Instance>
void set_bounds(Instance& instance, const Rect& box) {
    instance.x = box.x;
    instance.y = box.y;
    instance.w = box.w;
    instance.h = box.h;
}

// Writes the bounds and the rotation of an instance that has one.
template <typename Instance>
void set_place(Instance& instance, const PlacedRect& placed) {
    set_bounds(instance, placed.box);
    instance.rotation = placed.rotation;
}

// Turns the picture of a sprite over with a mirrored space.
template <typename Sprite>
void mirror_picture(Sprite& sprite, const LayerSpace& space) {
    if (space.scale_x < 0.0f) std::swap(sprite.u0, sprite.u1);
    if (space.scale_y < 0.0f) std::swap(sprite.v0, sprite.v1);
}

} // namespace valdi_glass
