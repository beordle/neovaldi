#include "snap_drawing/cpp/Utils/SVGUtils.hpp"
#include <cstring>

class SkSVGDOM : public SkRefCnt {};

namespace snap::drawing {

bool isSVG(const Valdi::BytesView& data) {
    if (data.size() < 4) return false;
    const char* p = reinterpret_cast<const char*>(data.data());
    size_t n = std::min<size_t>(data.size(), 256);
    std::string_view sv(p, n);
    return sv.find("<svg") != std::string_view::npos;
}

Valdi::Result<sk_sp<SkSVGDOM>> makeSVGDOM(const Valdi::BytesView& /*data*/) {
    return Valdi::Error("SVG DOM disabled in Zero-Skia skip_drawing");
}

Valdi::Result<std::pair<int, int>> getSVGSize(const Valdi::BytesView& /*data*/) {
    return Valdi::Error("SVG DOM disabled in Zero-Skia skip_drawing");
}

Valdi::Result<Valdi::Ref<Valdi::IBitmap>> rasterizeSVG(const Valdi::BytesView& /*data*/,
                                                       const Valdi::Ref<Valdi::IBitmapFactory>& /*bitmapFactory*/,
                                                       int /*preferredWidth*/,
                                                       int /*preferredHeight*/) {
    return Valdi::Error("SVG rasterizer disabled in Zero-Skia skip_drawing");
}

} // namespace snap::drawing
