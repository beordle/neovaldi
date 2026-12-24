// SkImage::scalePixels of the shim, through Image::resized as the image loader uses it.
#include "snap_drawing/cpp/Utils/Image.hpp"
#include "valdi_core/cpp/Interfaces/IBitmap.hpp"
#include "valdi_core/cpp/Utils/Bytes.hpp"

#include <gtest/gtest.h>

#include <array>
#include <cstdint>
#include <functional>

using snap::drawing::Image;
using Pixel = std::array<int, 4>;

namespace {

snap::drawing::Ref<Image> makeImage(int width, int height, const std::function<Pixel(int, int)>& at) {
    auto bytes = Valdi::makeShared<Valdi::Bytes>();
    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            for (int channel : at(x, y)) {
                bytes->push_back(static_cast<Valdi::Byte>(channel));
            }
        }
    }
    const Valdi::BitmapInfo info(width, height, Valdi::ColorType::ColorTypeRGBA8888, Valdi::AlphaType::AlphaTypeUnpremul,
                                 static_cast<size_t>(width) * 4u);
    return Image::makeFromPixelsData(info, Valdi::BytesView(bytes), true).value();
}

Pixel pixelAt(const snap::drawing::Ref<Image>& image, int x, int y) {
    auto bitmap = image->getBitmap();
    const auto info = bitmap->getInfo();
    const auto* bytes = static_cast<const uint8_t*>(bitmap->lockBytes());
    const auto* p = bytes + static_cast<size_t>(y) * info.rowBytes + static_cast<size_t>(x) * 4u;
    const Pixel pixel = {p[0], p[1], p[2], p[3]};
    bitmap->unlockBytes();
    return pixel;
}

} // namespace

// Lines one pixel wide: the nearest pixel alone gives all of them or none.
TEST(ImageScaling, ThinLinesBecomeAnEvenGreyWhenReduced) {
    auto image = makeImage(64, 64, [](int x, int) {
        const int v = x % 2 == 0 ? 0 : 255;
        return Pixel{v, v, v, 255};
    });
    auto reduced = image->resized(16, 16);
    ASSERT_EQ(reduced->width(), 16);
    for (int x = 2; x < 14; ++x) {
        EXPECT_NEAR(pixelAt(reduced, x, 8)[0], 128, 3) << x;
    }
}

TEST(ImageScaling, WhatIsUnderATransparentPixelDoesNotBleed) {
    auto image = makeImage(32, 32, [](int x, int) { return x < 17 ? Pixel{255, 0, 0, 255} : Pixel{0, 255, 0, 0}; });
    auto reduced = image->resized(8, 8);
    for (int x = 0; x < 8; ++x) {
        const auto pixel = pixelAt(reduced, x, 4);
        EXPECT_EQ(pixel[1], 0) << x;
        if (pixel[3] > 0) {
            EXPECT_EQ(pixel[0], 255) << x;
        }
    }
    EXPECT_EQ(pixelAt(reduced, 7, 4)[3], 0);
}

TEST(ImageScaling, AFlatColourStaysItselfEitherWay) {
    const Pixel colour = {12, 200, 77, 255};
    auto image = makeImage(9, 7, [&](int, int) { return colour; });
    for (int side : {3, 9, 31}) {
        auto scaled = image->resized(side, side);
        EXPECT_EQ(pixelAt(scaled, 0, 0), colour);
        EXPECT_EQ(pixelAt(scaled, side - 1, side - 1), colour);
        EXPECT_EQ(pixelAt(scaled, side / 2, side / 2), colour);
    }
}
