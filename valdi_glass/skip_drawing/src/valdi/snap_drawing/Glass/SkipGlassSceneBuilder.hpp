#pragma once

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "valdi_glass/emoji_sprites.hpp"
#include "valdi_glass/layer_space.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <memory>
#include <utility>

namespace snap::drawing {

class TextLayer;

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

private:
    // `parentSpace` is where the parent's coordinates land on the surface; each function below it
    // takes the space of the layer it draws.
    void emitLayer(Layer& layer,
                   const valdi_glass::LayerSpace& parentSpace,
                   float inheritedOpacity,
                   uint32_t clipId,
                   uint32_t glassDepth,
                   uint32_t inheritedVibrancy,
                   valdi_glass::GlassScene& outScene,
                   valdi_glass::TextAtlas& atlas);

    void emitChildrenWithGlassFusion(Layer& parent,
                                     const valdi_glass::LayerSpace& space,
                                     float childOpacity,
                                     uint32_t childClipId,
                                     uint32_t nextGlassDepth,
                                     uint32_t childVibrancy,
                                     valdi_glass::GlassScene& outScene,
                                     valdi_glass::TextAtlas& atlas);

    void emitTextLayer(TextLayer& textLayer,
                       const valdi_glass::LayerSpace& space,
                       float opacity,
                       uint32_t clipId,
                       uint32_t vibrancy,
                       valdi_glass::GlassScene& outScene,
                       valdi_glass::TextAtlas& atlas);

    // What a recorded picture can ask for that is not drawn as asked.
    enum class Unsupported : uint32_t { ClipPath };
    // Says so in the log, once for each kind.
    void reportUnsupported(Valdi::ILogger& logger, Unsupported what, const char* description);

    void emitRecordedPictureCommands(const SkPicture& pic,
                                     Valdi::ILogger& logger,
                                     const valdi_glass::LayerSpace& space,
                                     float opacity,
                                     uint32_t clipId,
                                     float squircleN,
                                     uint32_t quadFlags,
                                     valdi_glass::GlassScene& outScene,
                                     valdi_glass::TextAtlas& atlas);

    float _pointerX = 0.28f;
    float _pointerY = 0.22f;
    uint32_t _reported = 0; // Bits by Unsupported.
    std::shared_ptr<valdi_glass::EmojiSprites> _emojiSprites;
};

} // namespace snap::drawing
