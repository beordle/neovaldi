#pragma once

#include "snap_drawing/cpp/Layers/LayerRoot.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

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

    void buildScene(LayerRoot& root,
                    valdi_glass::GlassScene& outScene,
                    valdi_glass::TextAtlas& atlas,
                    float viewportW,
                    float viewportH,
                    float scaleFactor,
                    float dtSec);

private:
    void emitLayer(Layer& layer,
                   float parentOriginX,
                   float parentOriginY,
                   float inheritedOpacity,
                   uint32_t clipId,
                   uint32_t glassDepth,
                   uint32_t inheritedVibrancy,
                   float dtSec,
                   valdi_glass::GlassScene& outScene,
                   valdi_glass::TextAtlas& atlas);

    void emitChildrenWithGlassFusion(Layer& parent,
                                     float childOriginX,
                                     float childOriginY,
                                     float childOpacity,
                                     uint32_t childClipId,
                                     uint32_t nextGlassDepth,
                                     uint32_t childVibrancy,
                                     float dtSec,
                                     valdi_glass::GlassScene& outScene,
                                     valdi_glass::TextAtlas& atlas);

    void emitTextLayer(TextLayer& textLayer,
                       float absX,
                       float absY,
                       float w,
                       float h,
                       float opacity,
                       uint32_t clipId,
                       uint32_t vibrancy,
                       valdi_glass::GlassScene& outScene,
                       valdi_glass::TextAtlas& atlas);

    void emitRecordedPictureCommands(const SkPicture& pic,
                                     float absX,
                                     float absY,
                                     float opacity,
                                     uint32_t clipId,
                                     float squircleN,
                                     valdi_glass::GlassScene& outScene,
                                     valdi_glass::TextAtlas& atlas);

    float _pointerX = 0.28f;
    float _pointerY = 0.22f;
};

} // namespace snap::drawing
