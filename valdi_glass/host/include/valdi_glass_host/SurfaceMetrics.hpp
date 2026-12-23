#pragma once

#include <algorithm>

// What a host knows about the surface it presents to. Plain data: no runtime, no drawing.
namespace valdi_glass::host {

// The edges of the surface that system UI covers, in points.
struct SafeArea {
    float top = 0.0f;
    float right = 0.0f;
    float bottom = 0.0f;
    float left = 0.0f;

    bool operator==(const SafeArea&) const = default;
};

// Everything about the surface that layout depends on. A host changes the fields it has news of
// and hands the whole struct to EngineSession::apply(), the one place that pushes it on.
struct SurfaceMetrics {
    // The surface's size in points, and how many pixels a point is.
    float widthPts = 1.0f;
    float heightPts = 1.0f;
    float density = 1.0f;
    SafeArea safeArea;
    // How much of the surface's bottom the on-screen keyboard covers, in points. Zero while hidden.
    float keyboardInset = 0.0f;
    // The bottom edge of the field being edited where it is laid out, in points from the top of
    // the surface. Meaningful while the keyboard is up. The session fills it in at every step,
    // so a value a host puts here lasts until the next one.
    float editingFieldBottom = 0.0f;

    bool operator==(const SurfaceMetrics&) const = default;

    bool sameSurface(const SurfaceMetrics& other) const {
        return widthPts == other.widthPts && heightPts == other.heightPts && density == other.density;
    }

    // The same metrics with every value in the range the engine can lay out.
    SurfaceMetrics sanitized() const {
        SurfaceMetrics out = *this;
        out.widthPts = std::max(1.0f, widthPts);
        out.heightPts = std::max(1.0f, heightPts);
        out.density = std::max(1.0f, density);
        out.safeArea = {
            std::max(0.0f, safeArea.top),
            std::max(0.0f, safeArea.right),
            std::max(0.0f, safeArea.bottom),
            std::max(0.0f, safeArea.left),
        };
        out.keyboardInset = std::max(0.0f, keyboardInset);
        return out;
    }
};

} // namespace valdi_glass::host
