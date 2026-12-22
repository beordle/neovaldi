#pragma once

#include "include/core/SkRefCnt.h"
#include <cstdlib>
#include <cstring>

class SkData final : public SkRefCnt {
public:
    using ReleaseProc = void (*)(const void* ptr, void* context);

    size_t size() const { return _size; }
    bool isEmpty() const { return _size == 0; }
    const void* data() const { return _ptr; }
    const uint8_t* bytes() const { return static_cast<const uint8_t*>(_ptr); }
    void* writable_data() { return _ptr; }

    static sk_sp<SkData> MakeEmpty() {
        static sk_sp<SkData> empty(new SkData(nullptr, 0, nullptr, nullptr, false));
        return empty;
    }

    static sk_sp<SkData> MakeUninitialized(size_t size) {
        if (size == 0) return MakeEmpty();
        void* buf = std::malloc(size);
        if (!buf) return nullptr;
        return sk_sp<SkData>(new SkData(buf, size, nullptr, nullptr, true));
    }

    static sk_sp<SkData> MakeZeroInitialized(size_t size) {
        if (size == 0) return MakeEmpty();
        void* buf = std::calloc(1, size);
        if (!buf) return nullptr;
        return sk_sp<SkData>(new SkData(buf, size, nullptr, nullptr, true));
    }

    static sk_sp<SkData> MakeWithCopy(const void* src, size_t length) {
        if (length == 0 || !src) return MakeEmpty();
        void* buf = std::malloc(length);
        if (!buf) return nullptr;
        std::memcpy(buf, src, length);
        return sk_sp<SkData>(new SkData(buf, length, nullptr, nullptr, true));
    }

    static sk_sp<SkData> MakeWithoutCopy(const void* data, size_t length) {
        return sk_sp<SkData>(new SkData(const_cast<void*>(data), length, nullptr, nullptr, false));
    }

    static sk_sp<SkData> MakeWithProc(const void* ptr, size_t length, ReleaseProc proc, void* ctx) {
        return sk_sp<SkData>(new SkData(const_cast<void*>(ptr), length, proc, ctx, false));
    }

    ~SkData() override {
        if (_releaseProc) {
            _releaseProc(_ptr, _releaseCtx);
        } else if (_ownsMalloc && _ptr) {
            std::free(_ptr);
        }
    }

private:
    SkData(void* ptr, size_t size, ReleaseProc proc, void* ctx, bool ownsMalloc)
        : _ptr(ptr), _size(size), _releaseProc(proc), _releaseCtx(ctx), _ownsMalloc(ownsMalloc) {}

    void* _ptr = nullptr;
    size_t _size = 0;
    ReleaseProc _releaseProc = nullptr;
    void* _releaseCtx = nullptr;
    bool _ownsMalloc = false;
};
