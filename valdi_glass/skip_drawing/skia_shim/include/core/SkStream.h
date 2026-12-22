#pragma once

#include "include/core/SkData.h"
#include <algorithm>
#include <cstring>
#include <memory>
#include <vector>

class SkStream {
public:
    virtual ~SkStream() = default;
    virtual size_t read(void* buffer, size_t size) = 0;
    virtual bool isAtEnd() const = 0;
    virtual bool rewind() { return false; }
    virtual bool hasPosition() const { return false; }
    virtual size_t getPosition() const { return 0; }
    virtual bool seek(size_t) { return false; }
    virtual bool hasLength() const { return false; }
    virtual size_t getLength() const { return 0; }
    virtual const void* getMemoryBase() { return nullptr; }
};

class SkStreamAsset : public SkStream {
public:
    bool hasPosition() const override { return true; }
    bool hasLength() const override { return true; }
};

class SkMemoryStream : public SkStreamAsset {
public:
    SkMemoryStream() : _data(SkData::MakeEmpty()) {}
    explicit SkMemoryStream(sk_sp<SkData> data) : _data(data ? std::move(data) : SkData::MakeEmpty()) {}
    SkMemoryStream(const void* data, size_t length, bool copyData = false)
        : _data(copyData ? SkData::MakeWithCopy(data, length) : SkData::MakeWithoutCopy(data, length)) {}

    static std::unique_ptr<SkMemoryStream> Make(sk_sp<SkData> data) {
        return std::make_unique<SkMemoryStream>(std::move(data));
    }
    static std::unique_ptr<SkMemoryStream> MakeDirect(const void* data, size_t length) {
        return std::make_unique<SkMemoryStream>(data, length, false);
    }

    size_t read(void* buffer, size_t size) override {
        size_t avail = _data->size() - _offset;
        size_t toRead = std::min(size, avail);
        if (buffer && toRead > 0) {
            std::memcpy(buffer, _data->bytes() + _offset, toRead);
        }
        _offset += toRead;
        return toRead;
    }
    bool isAtEnd() const override { return _offset >= _data->size(); }
    bool rewind() override { _offset = 0; return true; }
    size_t getPosition() const override { return _offset; }
    bool seek(size_t pos) override {
        _offset = std::min(pos, _data->size());
        return true;
    }
    size_t getLength() const override { return _data->size(); }
    const void* getMemoryBase() override { return _data->data(); }

private:
    sk_sp<SkData> _data;
    size_t _offset = 0;
};

class SkWStream {
public:
    virtual ~SkWStream() = default;
    virtual bool write(const void* buffer, size_t size) = 0;
    virtual void flush() {}
    virtual size_t bytesWritten() const = 0;
    bool writeText(const char* text) {
        return text ? write(text, std::strlen(text)) : true;
    }
};

class SkDynamicMemoryWStream : public SkWStream {
public:
    bool write(const void* buffer, size_t size) override {
        if (size > 0 && buffer) {
            const auto* b = static_cast<const uint8_t*>(buffer);
            _buf.insert(_buf.end(), b, b + size);
        }
        return true;
    }
    size_t bytesWritten() const override { return _buf.size(); }
    void copyTo(void* dst) const {
        if (dst && !_buf.empty()) std::memcpy(dst, _buf.data(), _buf.size());
    }
    sk_sp<SkData> detachAsData() {
        auto d = SkData::MakeWithCopy(_buf.data(), _buf.size());
        _buf.clear();
        return d;
    }

private:
    std::vector<uint8_t> _buf;
};
