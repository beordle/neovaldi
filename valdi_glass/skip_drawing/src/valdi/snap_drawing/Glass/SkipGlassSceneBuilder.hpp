#pragma once

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "valdi_glass/emoji_sprites.hpp"
#include "valdi_glass/layer_space.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <memory>
#include <utility>

namespace snap::drawing {

// Zero-8-Bit-Bitmap Direct GPU Translator:
// Walks a live snap::drawing::LayerRoot (after animations, layout, two-way ViewNode scroll virtualization,
// and HarfBuzz WordCachingTextShaper layout) and emits 100% native valdi_glass.wgsl GPU instances into RGBA16F.
class SkipGlassSceneBuilder {
public:
    SkipGlassSceneBuilder() = default;
    ~SkipGlassSceneBuilder() = default;

    void setPointerNormalized(float normX, float normY) {
        _pointerX = normX;
        _pointerY = normY;
    }

    // The pictures the host platform draws of emoji clusters, which text layouts made with the
    // same object (GlassFontManager) reserve room for. Without it no layout has any.
    void setEmojiSprites(std::shared_ptr<valdi_glass::EmojiSprites> emojiSprites) {
        _emojiSprites = std::move(emojiSprites);
    }

    void buildScene(LayerRoot& root,
                    valdi_glass::GlassScene& outScene,
                    valdi_glass::TextAtlas& atlas,
                    float viewportW,
                    float viewportH,
                    float scaleFactor);

    // Whether a scroll that shows in the scene built last was being dragged or running on.
    bool scrollIsMoving() const {
        return _scrollIsMoving;
    }

private:
    bool _scrollIsMoving = false;
    float _pointerX = 0.28f;
    float _pointerY = 0.22f;
    uint32_t _reported = 0; // What has been said once in the log: what a picture asked for and is not drawn as asked.
    std::shared_ptr<valdi_glass::EmojiSprites> _emojiSprites;
};

} // namespace snap::drawing
