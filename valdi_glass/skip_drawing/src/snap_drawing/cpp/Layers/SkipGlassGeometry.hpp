#pragma once

#include "snap_drawing/cpp/Layers/Layer.hpp"

namespace snap::drawing {

struct SkipLayerBox {
    float x = 0.0f;
    float y = 0.0f;
    float w = 0.0f;
    float h = 0.0f;
};

// Where a layer's box lands on screen, given where its parent's box starts: its frame, moved by
// its translation and scaled about its centre. The scene builder places what it draws with this
// and LayerRoot measures the velocity of a glass surface with it, so the two cannot disagree.
// Rotation is left to the instance that carries it, and an ancestor's scale is not applied.
inline SkipLayerBox skipLayerBoxInParent(const Layer& layer, float parentOriginX, float parentOriginY) {
    const Rect& f = layer.getFrame();
    const float w = static_cast<float>(f.width() * layer.getScaleX());
    const float h = static_cast<float>(f.height() * layer.getScaleY());
    const float cx = parentOriginX + static_cast<float>(f.x() + layer.getTranslationX() + f.width() * 0.5f);
    const float cy = parentOriginY + static_cast<float>(f.y() + layer.getTranslationY() + f.height() * 0.5f);
    return {cx - w * 0.5f, cy - h * 0.5f, w, h};
}

} // namespace snap::drawing
