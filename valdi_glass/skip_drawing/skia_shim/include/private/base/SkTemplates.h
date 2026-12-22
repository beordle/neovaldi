#pragma once

#include <cstddef>
#include <cstdlib>

namespace skia_private {

template <size_t kCountRequested, typename T>
class AutoSTMalloc {
public:
    AutoSTMalloc() : _ptr(_storage) {}
    explicit AutoSTMalloc(size_t count) {
        if (count > kCountRequested) {
            _ptr = static_cast<T*>(std::malloc(count * sizeof(T)));
        } else {
            _ptr = _storage;
        }
    }
    ~AutoSTMalloc() {
        if (_ptr != _storage) {
            std::free(_ptr);
        }
    }
    AutoSTMalloc(const AutoSTMalloc&) = delete;
    AutoSTMalloc& operator=(const AutoSTMalloc&) = delete;

    T* get() const { return _ptr; }
    operator T*() { return _ptr; }
    operator const T*() const { return _ptr; }
    T& operator[](size_t i) { return _ptr[i]; }
    const T& operator[](size_t i) const { return _ptr[i]; }

private:
    T* _ptr;
    T _storage[kCountRequested > 0 ? kCountRequested : 1];
};

} // namespace skia_private
