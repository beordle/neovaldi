#include "snap_drawing/cpp/Utils/AnimatedImage.hpp"
#include "snap_drawing/cpp/Drawing/DrawingContext.hpp"
#include "snap_drawing/cpp/Drawing/Surface/DrawableSurfaceCanvas.hpp"
#include "valdi_core/cpp/Utils/JSONReader.hpp"

namespace snap::drawing {

AnimatedImage::AnimatedImage() = default;
AnimatedImage::~AnimatedImage() = default;

void AnimatedImage::draw(SkCanvas* canvas,
                         const Rect& drawBounds,
                         const Duration& time,
                         FittingSizeMode fittingSizeMode) {
    doDraw(canvas, drawBounds, time, fittingSizeMode);
}

void AnimatedImage::drawInCanvas(const DrawableSurfaceCanvas& canvas,
                                 const Rect& drawBounds,
                                 const Duration& time,
                                 FittingSizeMode fittingSizeMode) {
    doDraw(canvas.getSkiaCanvas(), drawBounds, time, fittingSizeMode);
}

Valdi::Result<Ref<AnimatedImage>> AnimatedImage::make(const Ref<IFontManager>& /*fontManager*/,
                                                      const Valdi::Byte* /*data*/,
                                                      size_t /*length*/) {
    return Valdi::Error("AnimatedImage codec disabled in Zero-Skia skip_drawing");
}

bool AnimatedImage::isJsonObject(const Valdi::Byte* data, size_t length) {
    Valdi::JSONReader reader(std::string_view(reinterpret_cast<const char*>(data), length));
    return reader.parseBeginObject();
}

} // namespace snap::drawing
