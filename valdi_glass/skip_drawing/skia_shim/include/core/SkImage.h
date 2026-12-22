#pragma once

#include "include/core/SkBitmap.h"
#include "include/core/SkMatrix.h"
#include "include/core/SkRefCnt.h"
#include "include/core/SkSamplingOptions.h"
#include "include/core/SkTileMode.h"
#include <atomic>

class SkShader;

class SkImage : public SkRefCnt {
public:
    SkImage(const SkImageInfo& info, sk_sp<SkData> pixels, size_t rowBytes);
    ~SkImage() override = default;

    uint32_t uniqueID() const { return _uniqueId; }
    int width() const { return _info.width(); }
    int height() const { return _info.height(); }
    const SkImageInfo& imageInfo() const { return _info; }
    SkColorType colorType() const { return _info.colorType(); }
    SkAlphaType alphaType() const { return _info.alphaType(); }
    sk_sp<SkColorSpace> refColorSpace() const { return _info.refColorSpace(); }

    size_t rowBytes() const { return _rowBytes; }
    const sk_sp<SkData>& pixelData() const { return _pixels; }
    bool peekPixels(SkPixmap* pm) const {
        if (!_pixels || !_pixels->data()) return false;
        if (pm) *pm = SkPixmap(_info, _pixels->data(), _rowBytes);
        return true;
    }

    bool readPixels(const SkImageInfo& dstInfo, void* dstPixels, size_t dstRowBytes, int srcX, int srcY) const;
    bool scalePixels(const SkPixmap& dst, const SkSamplingOptions& sampling) const;
    sk_sp<SkImage> makeRasterImage() const { return sk_ref_sp(const_cast<SkImage*>(this)); }

    sk_sp<SkShader> makeShader(SkTileMode tmx,
                               SkTileMode tmy,
                               const SkSamplingOptions& sampling,
                               const SkMatrix* localMatrix = nullptr) const;

private:
    uint32_t _uniqueId;
    SkImageInfo _info;
    sk_sp<SkData> _pixels;
    size_t _rowBytes = 0;
};

namespace SkImages {
sk_sp<SkImage> RasterFromBitmap(const SkBitmap& bm);
sk_sp<SkImage> RasterFromData(const SkImageInfo& info, sk_sp<SkData> pixels, size_t rowBytes);
sk_sp<SkImage> DeferredFromEncodedData(sk_sp<SkData> encoded);
} // namespace SkImages
