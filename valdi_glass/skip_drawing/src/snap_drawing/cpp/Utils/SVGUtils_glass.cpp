#include "snap_drawing/cpp/Utils/SVGUtils.hpp"

#include "valdi_core/cpp/Interfaces/IBitmap.hpp"
#include "valdi_core/cpp/Interfaces/IBitmapFactory.hpp"
#include "valdi_glass/svg_rasterizer.hpp"

#include <algorithm>
#include <cstring>
#include <string_view>
#include <vector>

class SkSVGDOM : public SkRefCnt {};

namespace snap::drawing {

namespace {
std::string_view asStringView(const Valdi::BytesView& data) {
    if (data.data() == nullptr || data.size() == 0) return {};
    return std::string_view(reinterpret_cast<const char*>(data.data()), data.size());
}
} // namespace

bool isSVG(const Valdi::BytesView& data) {
    return valdi_glass::svg::is_svg(asStringView(data));
}

Valdi::Result<sk_sp<SkSVGDOM>> makeSVGDOM(const Valdi::BytesView& /*data*/) {
    return Valdi::Error("SVG DOM disabled in Zero-Skia skip_drawing");
}

Valdi::Result<std::pair<int, int>> getSVGSize(const Valdi::BytesView& data) {
    auto sz = valdi_glass::svg::get_size(asStringView(data));
    if (sz.first < 0 || sz.second < 0) {
        return Valdi::Error("Unable to decode SVG");
    }
    return sz;
}

Valdi::Result<Valdi::Ref<Valdi::IBitmap>> rasterizeSVG(const Valdi::BytesView& data,
                                                       const Valdi::Ref<Valdi::IBitmapFactory>& bitmapFactory,
                                                       int preferredWidth,
                                                       int preferredHeight) {
    if (bitmapFactory == nullptr) {
        return Valdi::Error("SVG rasterization requires a bitmap factory");
    }

    int outW = 0;
    int outH = 0;
    std::vector<uint8_t> rgba;
    if (!valdi_glass::svg::rasterize(asStringView(data), preferredWidth, preferredHeight, outW, outH, rgba) ||
        outW <= 0 || outH <= 0) {
        return Valdi::Error("Unable to rasterize SVG");
    }

    auto created = bitmapFactory->createBitmap(outW, outH);
    if (!created) {
        return created.error().rethrow("Failed to create SVG rasterization bitmap: ");
    }

    auto bitmap = created.moveValue();
    auto info = bitmap->getInfo();
    void* dstBytes = bitmap->lockBytes();
    if (dstBytes == nullptr) {
        return Valdi::Error("Failed to lock SVG rasterization bitmap bytes");
    }

    const size_t srcRowBytes = static_cast<size_t>(outW) * 4u;
    const size_t copyBytes = std::min(srcRowBytes, info.rowBytes);
    auto* dst = static_cast<uint8_t*>(dstBytes);
    for (int y = 0; y < outH && y < info.height; ++y) {
        std::memcpy(dst + static_cast<size_t>(y) * info.rowBytes,
                    rgba.data() + static_cast<size_t>(y) * srcRowBytes,
                    copyBytes);
    }
    bitmap->unlockBytes();
    return bitmap;
}

} // namespace snap::drawing
