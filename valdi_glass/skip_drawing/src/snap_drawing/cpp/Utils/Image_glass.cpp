//
//  Image.cpp
//  valdi-desktop-apple
//
//  Created by Simon Corsin on 7/7/20.
//

#include "snap_drawing/cpp/Utils/Image.hpp"
#include "snap_drawing/cpp/Utils/BytesUtils.hpp"

#include "snap_drawing/cpp/Utils/Bitmap.hpp"
#include "snap_drawing/cpp/Utils/BitmapFactory.hpp"
#include "snap_drawing/cpp/Utils/SVGUtils.hpp"

#include "valdi_core/cpp/Interfaces/IBitmap.hpp"
#include "valdi_core/cpp/Utils/ValueTypedArray.hpp"

#include "snap_drawing/cpp/Utils/BitmapUtils.hpp"

#include "include/core/SkCanvas.h"
#include "include/core/SkColorSpace.h"
#include "include/core/SkStream.h"
#include "include/core/SkSurface.h"
#include "include/encode/SkPngEncoder.h"

#include <algorithm>
#include <cmath>

namespace snap::drawing {

Image::Image(const sk_sp<SkImage>& skImage) : _skImage(skImage) {}

Image::~Image() = default;

void Image::initializeCodecs() {}

Valdi::Value Image::getMetadata() const {
    return Valdi::Value()
        .setMapValue("type", Valdi::Value(Valdi::StringBox::fromCString("image")))
        .setMapValue("width", Valdi::Value(static_cast<int32_t>(_skImage->width())))
        .setMapValue("height", Valdi::Value(static_cast<int32_t>(_skImage->height())));
}

const sk_sp<SkImage>& Image::getSkValue() const {
    return _skImage;
}

int Image::width() const {
    return _skImage->width();
}

int Image::height() const {
    return _skImage->height();
}

Valdi::Result<Valdi::BytesView> Image::toPNG() const {
    return encode(EncodedImageFormatPNG, 1.0);
}

static bool encodeImage(SkWStream* dst, const SkPixmap& src, EncodedImageFormat /*format*/, int /*quality*/) {
    SkPngEncoder::Options opts;
    return SkPngEncoder::Encode(dst, src, opts);
}

sk_sp<SkData> Image::encodeSKImageToSKData(SkImage& image, EncodedImageFormat format, int quality) {
    Image::initializeCodecs();
    SkPixmap pixmap;
    if (!image.peekPixels(&pixmap)) {
        return nullptr;
    }

    SkDynamicMemoryWStream stream;
    if (!encodeImage(&stream, pixmap, format, quality)) {
        return nullptr;
    }
    return stream.detachAsData();
}

Valdi::Result<Valdi::BytesView> Image::encode(EncodedImageFormat format, double qualityRatio) const {
    auto quality = static_cast<int>(round(100.0 * qualityRatio));

    auto encoded = Image::encodeSKImageToSKData(*_skImage, format, quality);
    if (encoded == nullptr) {
        return Valdi::Error("Cannot encode image");
    }

    return bytesFromSkData(encoded);
}

Ref<Image> Image::resized(int width, int height) const {
    SkBitmap bitmap;

    SkImageInfo imageInfo =
        SkImageInfo::Make(width, height, _skImage->colorType(), _skImage->alphaType(), _skImage->refColorSpace());
    bitmap.allocPixels(imageInfo, imageInfo.minRowBytes());

    _skImage->scalePixels(bitmap.pixmap(), SkSamplingOptions(SkCubicResampler::Mitchell()));

    bitmap.setImmutable();

    auto skImage = SkImages::RasterFromBitmap(bitmap);
    return Ref<Image>(Valdi::makeShared<Image>(skImage));
}

void Image::draw(const Valdi::BitmapInfo& bitmapInfo, void* bytes) {
    SkPixmap pixmap(toSkiaImageInfo(bitmapInfo), bytes, bitmapInfo.rowBytes);
    _skImage->scalePixels(pixmap, SkSamplingOptions(SkCubicResampler::Mitchell()));
}

Ref<Image> Image::decoded() const {
    auto raster = _skImage->makeRasterImage();
    auto decodedImage = Valdi::makeShared<Image>(raster != nullptr ? raster : _skImage);
    decodedImage->_filter = _filter;
    decodedImage->_sourceImage = _sourceImage;
    return decodedImage;
}

Ref<Image> Image::withFilter(const Ref<Valdi::ImageFilter>& filter) {
    auto copiedImage = Valdi::makeShared<Image>(_skImage);
    copiedImage->_filter = filter;
    copiedImage->_sourceImage = Valdi::strongSmallRef(this);
    return copiedImage;
}

const Ref<Valdi::ImageFilter>& Image::getFilter() const {
    return _filter;
}

Valdi::Result<Ref<Image>> Image::make(const Valdi::BytesView& data) {
    if (isSVG(data)) {
        return makeFromSVG(data);
    }

    Image::initializeCodecs();
    auto skData = skDataFromBytes(data, DataConversionModeNeverCopy);

    auto skImage = SkImages::DeferredFromEncodedData(skData);

    if (skImage == nullptr) {
        const auto message = describeUndecodablePayload(data, "Unable to decode image");
        return Valdi::Error(std::string_view(message));
    }

    return Ref<Image>(Valdi::makeShared<Image>(skImage));
}

bool Image::isSVG(const Valdi::BytesView& data) {
    return snap::drawing::isSVG(data);
}

Valdi::Result<Ref<Image>> Image::makeFromSVG(const Valdi::BytesView& data, int preferredWidth, int preferredHeight) {
    auto bitmap = rasterizeSVG(
        data, BitmapFactory::getInstance(Valdi::ColorType::ColorTypeRGBA8888), preferredWidth, preferredHeight);
    if (!bitmap) {
        return bitmap.moveError();
    }

    return makeFromBitmap(bitmap.moveValue(), false);
}

Valdi::Result<Ref<Image>> Image::makeFromPixelsData(const Valdi::BitmapInfo& bitmapInfo,
                                                    const Valdi::BytesView& pixelsData,
                                                    bool shouldCopy) {
    return makeFromPixelsData(
        bitmapInfo,
        skDataFromBytes(pixelsData, shouldCopy ? DataConversionModeAlwaysCopy : DataConversionModeNeverCopy));
}

Valdi::Result<Ref<Image>> Image::makeFromPixelsData(const Valdi::BitmapInfo& bitmapInfo,
                                                    const sk_sp<SkData>& pixelsData) {
    auto imageInfo = snap::drawing::toSkiaImageInfo(bitmapInfo);

    auto skImage = SkImages::RasterFromData(imageInfo, pixelsData, bitmapInfo.rowBytes);

    if (skImage == nullptr) {
        return Valdi::Error("Unable to create image");
    }

    return Ref<Image>(Valdi::makeShared<Image>(skImage));
}

Valdi::Result<Ref<Image>> Image::makeFromBitmap(const Valdi::Ref<Valdi::IBitmap>& bitmap, bool shouldCopy) {
    auto info = bitmap->getInfo();

    auto data = bitmapToData(bitmap, info, shouldCopy);
    if (!data) {
        return data.moveError();
    }

    return makeFromPixelsData(info, data.value());
}

Valdi::Ref<Valdi::IBitmap> Image::getBitmap() {
    auto imageInfo = _skImage->imageInfo();
    if (imageInfo.colorType() == kUnknown_SkColorType) {
        return nullptr;
    }

    SkBitmap bitmap;
    bitmap.allocPixels(_skImage->imageInfo(), imageInfo.minRowBytes());
    auto pixmap = bitmap.pixmap();
    _skImage->readPixels(imageInfo, pixmap.writable_addr(), imageInfo.minRowBytes(), 0, 0);

    return Valdi::makeShared<snap::drawing::Bitmap>(std::move(bitmap));
}

Valdi::Ref<Valdi::IBitmap> Image::toConvertedBitmap(const Valdi::BitmapInfo& bitmapInfo) {
    if (bitmapInfo.width < 0 || bitmapInfo.height < 0 || _skImage->colorType() == kUnknown_SkColorType) {
        return nullptr;
    }

    auto imageInfo = toSkiaImageInfo(bitmapInfo).makeColorSpace(SkColorSpace::MakeSRGB());
    SkBitmap bitmap;
    if (!tryAllocBitmapPixels(bitmap, imageInfo, std::max(bitmapInfo.rowBytes, imageInfo.minRowBytes()))) {
        return nullptr;
    }

    if (!_skImage->scalePixels(bitmap.pixmap(), SkSamplingOptions(SkCubicResampler::Mitchell()))) {
        return nullptr;
    }

    return Valdi::makeShared<snap::drawing::Bitmap>(std::move(bitmap));
}

VALDI_CLASS_IMPL(Image)

} // namespace snap::drawing
