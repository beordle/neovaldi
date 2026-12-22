#pragma once

#include "include/core/SkData.h"
#include "include/core/SkImageInfo.h"

class SkBitmap {
public:
    using ReleaseProc = void (*)(void* addr, void* context);

    SkBitmap() = default;

    const SkImageInfo& info() const { return _pixmap.info(); }
    int width() const { return _pixmap.width(); }
    int height() const { return _pixmap.height(); }
    SkColorType colorType() const { return _pixmap.colorType(); }
    SkAlphaType alphaType() const { return _pixmap.alphaType(); }
    size_t rowBytes() const { return _pixmap.rowBytes(); }
    bool empty() const { return _pixmap.info().isEmpty(); }
    bool isNull() const { return _pixmap.addr() == nullptr; }
    void* getPixels() const { return _pixmap.writable_addr(); }
    const SkPixmap& pixmap() const { return _pixmap; }

    bool peekPixels(SkPixmap* pm) const {
        if (!_pixmap.addr()) return false;
        if (pm) *pm = _pixmap;
        return true;
    }

    bool tryAllocPixels(const SkImageInfo& info, size_t rowBytes = 0) {
        if (rowBytes == 0) rowBytes = info.minRowBytes();
        if (info.isEmpty()) {
            _data.reset();
            _pixmap = SkPixmap(info, nullptr, 0);
            return true;
        }
        size_t total = rowBytes * static_cast<size_t>(info.height());
        auto d = SkData::MakeZeroInitialized(total);
        if (!d) return false;
        _data = std::move(d);
        _pixmap = SkPixmap(info, _data->writable_data(), rowBytes);
        return true;
    }

    void allocPixels(const SkImageInfo& info, size_t rowBytes = 0) {
        tryAllocPixels(info, rowBytes);
    }

    bool installPixels(const SkImageInfo& info,
                       void* pixels,
                       size_t rowBytes,
                       ReleaseProc releaseProc = nullptr,
                       void* context = nullptr) {
        if (!info.validRowBytes(rowBytes)) return false;
        if (releaseProc) {
            struct WrapCtx { ReleaseProc proc; void* ctx; };
            auto* wc = new WrapCtx{releaseProc, context};
            _data = SkData::MakeWithProc(
                pixels,
                rowBytes * static_cast<size_t>(std::max(0, info.height())),
                [](const void* ptr, void* c) {
                    auto* w = static_cast<WrapCtx*>(c);
                    w->proc(const_cast<void*>(ptr), w->ctx);
                    delete w;
                },
                wc);
        } else {
            _data = SkData::MakeWithoutCopy(pixels, rowBytes * static_cast<size_t>(std::max(0, info.height())));
        }
        _pixmap = SkPixmap(info, pixels, rowBytes);
        return true;
    }

    void setImmutable() { _immutable = true; }
    bool isImmutable() const { return _immutable; }

private:
    sk_sp<SkData> _data;
    SkPixmap _pixmap;
    bool _immutable = false;
};
