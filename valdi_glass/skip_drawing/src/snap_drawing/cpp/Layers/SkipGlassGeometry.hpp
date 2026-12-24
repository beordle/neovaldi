#pragma once

#include "snap_drawing/cpp/Layers/Layer.hpp"
#include "valdi_glass/layer_space.hpp"

namespace snap::drawing {

// Where a layer's own coordinates land on the surface, given its parent's: the forward transform
// of Layer::convertPointToParent, carried down the tree instead of walked up it. The scene builder
// places what it draws with this and LayerRoot measures the velocity of a glass surface with it,
// so the two cannot disagree. What a transform does to an instance is LayerSpace's to say.
inline valdi_glass::LayerSpace skipLayerSpace(const Layer& layer, const valdi_glass::LayerSpace& parent) {
    const Rect& f = layer.getFrame();
    return parent.child({static_cast<float>(f.x()),
                         static_cast<float>(f.y()),
                         static_cast<float>(f.width()),
                         static_cast<float>(f.height())},
                        {static_cast<float>(layer.getTranslationX()), static_cast<float>(layer.getTranslationY())},
                        {static_cast<float>(layer.getScaleX()), static_cast<float>(layer.getScaleY())},
                        static_cast<float>(layer.getRotation()));
}

} // namespace snap::drawing
