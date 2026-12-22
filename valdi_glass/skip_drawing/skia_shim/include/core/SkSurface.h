#pragma once

#include "include/core/SkBitmap.h"
#include "include/core/SkCanvas.h"
#include "include/core/SkImage.h"
#include "include/core/SkImageInfo.h"
#include "include/core/SkRefCnt.h"
#include <memory>

class SkSurfaceProps {};

class SkSurface : public SkRefCnt {
public:
    explicit SkSurface(const SkImageInfo& info)
        : _info(info), _canvas(std::make_unique<SkCanvas>(SkRect::MakeWH(info.width(), info.height()))) {
        _bitmap.tryAllocPixels(info);
    }

    SkSurface(const SkImageInfo& info, void* pixels, size_t rowBytes)
        : _info(info), _canvas(std::make_unique<SkCanvas>(SkRect::MakeWH(info.width(), info.height()))) {
        _bitmap.installPixels(info, pixels, rowBytes);
    }

    int width() const { return _info.width(); }
    int height() const { return _info.height(); }
    const SkImageInfo& imageInfo() const { return _info; }
    SkCanvas* getCanvas() { return _canvas.get(); }

    sk_sp<SkImage> makeImageSnapshot() {
        return SkImages::RasterFromBitmap(_bitmap);
    }

private:
    SkImageInfo _info;
    SkBitmap _bitmap;
    std::unique_ptr<SkCanvas> _canvas;
};

namespace SkSurfaces {
inline sk_sp<SkSurface> Raster(const SkImageInfo& info, size_t rowBytes = 0, const SkSurfaceProps* /*props*/ = nullptr) {
    (void)rowBytes;
    if (info.isEmpty()) return nullptr;
    return sk_make_sp<SkSurface>(info);
}
inline sk_sp<SkSurface> WrapPixels(const SkImageInfo& info,
                                   void* pixels,
                                   size_t rowBytes,
                                   const SkSurfaceProps* /*props*/ = nullptr) {
    if (info.isEmpty() || !pixels) return nullptr;
    return sk_make_sp<SkSurface>(info, pixels, rowBytes);
}
} // namespace SkSurfaces
