#pragma once

#include "include/core/SkColorSpace.h"
#include "include/core/SkRect.h"
#include "include/core/SkSize.h"
#include <cstddef>
#include <cstdint>

enum SkColorType : int {
    kUnknown_SkColorType = 0,
    kAlpha_8_SkColorType,
    kRGB_565_SkColorType,
    kARGB_4444_SkColorType,
    kRGBA_8888_SkColorType,
    kRGB_888x_SkColorType,
    kBGRA_8888_SkColorType,
    kRGBA_1010102_SkColorType,
    kBGRA_1010102_SkColorType,
    kRGB_101010x_SkColorType,
    kBGR_101010x_SkColorType,
    kGray_8_SkColorType,
    kRGBA_F16Norm_SkColorType,
    kRGBA_F16_SkColorType,
    kRGBA_F32_SkColorType,
};

enum SkAlphaType : int {
    kUnknown_SkAlphaType = 0,
    kOpaque_SkAlphaType,
    kPremul_SkAlphaType,
    kUnpremul_SkAlphaType,
};

class SkImageInfo {
public:
    SkImageInfo() = default;

    static SkImageInfo Make(int width,
                            int height,
                            SkColorType ct,
                            SkAlphaType at,
                            sk_sp<SkColorSpace> cs = nullptr) {
        SkImageInfo info;
        info._width = width;
        info._height = height;
        info._colorType = ct;
        info._alphaType = at;
        info._colorSpace = std::move(cs);
        return info;
    }

    static SkImageInfo MakeN32Premul(int width, int height, sk_sp<SkColorSpace> cs = nullptr) {
        return Make(width, height, kRGBA_8888_SkColorType, kPremul_SkAlphaType, std::move(cs));
    }

    int width() const { return _width; }
    int height() const { return _height; }
    SkISize dimensions() const { return {_width, _height}; }
    SkColorType colorType() const { return _colorType; }
    SkAlphaType alphaType() const { return _alphaType; }
    SkColorSpace* colorSpace() const { return _colorSpace.get(); }
    sk_sp<SkColorSpace> refColorSpace() const { return _colorSpace; }
    bool isEmpty() const { return _width <= 0 || _height <= 0; }

    int bytesPerPixel() const {
        switch (_colorType) {
            case kAlpha_8_SkColorType:
            case kGray_8_SkColorType: return 1;
            case kRGB_565_SkColorType:
            case kARGB_4444_SkColorType: return 2;
            case kRGBA_F16Norm_SkColorType:
            case kRGBA_F16_SkColorType: return 8;
            case kRGBA_F32_SkColorType: return 16;
            case kUnknown_SkColorType: return 0;
            default: return 4;
        }
    }

    size_t minRowBytes() const {
        return _width > 0 ? static_cast<size_t>(_width) * static_cast<size_t>(bytesPerPixel()) : 0;
    }

    size_t computeByteSize(size_t rowBytes) const {
        if (_height <= 0) return 0;
        return rowBytes * static_cast<size_t>(_height - 1) + minRowBytes();
    }

    bool validRowBytes(size_t rowBytes) const {
        return rowBytes >= minRowBytes();
    }

    SkImageInfo makeWH(int newWidth, int newHeight) const {
        return Make(newWidth, newHeight, _colorType, _alphaType, _colorSpace);
    }

    SkImageInfo makeColorSpace(sk_sp<SkColorSpace> cs) const {
        return Make(_width, _height, _colorType, _alphaType, std::move(cs));
    }

private:
    int _width = 0;
    int _height = 0;
    SkColorType _colorType = kUnknown_SkColorType;
    SkAlphaType _alphaType = kUnknown_SkAlphaType;
    sk_sp<SkColorSpace> _colorSpace;
};

class SkPixmap {
public:
    SkPixmap() = default;
    SkPixmap(const SkImageInfo& info, const void* addr, size_t rowBytes)
        : _info(info), _pixels(const_cast<void*>(addr)), _rowBytes(rowBytes) {}

    const SkImageInfo& info() const { return _info; }
    int width() const { return _info.width(); }
    int height() const { return _info.height(); }
    SkColorType colorType() const { return _info.colorType(); }
    SkAlphaType alphaType() const { return _info.alphaType(); }
    size_t rowBytes() const { return _rowBytes; }
    const void* addr() const { return _pixels; }
    void* writable_addr() const { return _pixels; }

private:
    SkImageInfo _info;
    void* _pixels = nullptr;
    size_t _rowBytes = 0;
};
