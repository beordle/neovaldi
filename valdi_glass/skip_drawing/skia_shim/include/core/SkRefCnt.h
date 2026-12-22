#pragma once

#include "include/core/SkTypes.h"
#include <atomic>
#include <type_traits>
#include <utility>

class SkRefCntBase {
public:
    SkRefCntBase() = default;
    virtual ~SkRefCntBase() = default;
    SkRefCntBase(const SkRefCntBase&) = delete;
    SkRefCntBase& operator=(const SkRefCntBase&) = delete;

    void ref() const { _refCnt.fetch_add(1, std::memory_order_relaxed); }
    void unref() const {
        if (_refCnt.fetch_sub(1, std::memory_order_acq_rel) == 1) {
            delete this;
        }
    }
    bool unique() const { return _refCnt.load(std::memory_order_acquire) == 1; }

private:
    mutable std::atomic<int32_t> _refCnt{1};
};

using SkRefCnt = SkRefCntBase;

template <typename T>
inline T* SkRef(T* obj) {
    if (obj) obj->ref();
    return obj;
}

template <typename T>
inline T* SkSafeRef(T* obj) {
    if (obj) obj->ref();
    return obj;
}

template <typename T>
inline void SkSafeUnref(T* obj) {
    if (obj) obj->unref();
}

template <typename T>
class sk_sp {
public:
    using element_type = T;

    constexpr sk_sp() noexcept : _ptr(nullptr) {}
    constexpr sk_sp(std::nullptr_t) noexcept : _ptr(nullptr) {}

    explicit sk_sp(T* obj) noexcept : _ptr(obj) {}

    sk_sp(const sk_sp<T>& other) noexcept : _ptr(SkSafeRef(other._ptr)) {}

    template <typename U, typename = typename std::enable_if<std::is_convertible<U*, T*>::value>::type>
    sk_sp(const sk_sp<U>& other) noexcept : _ptr(SkSafeRef(other.get())) {}

    sk_sp(sk_sp<T>&& other) noexcept : _ptr(other.release()) {}

    template <typename U, typename = typename std::enable_if<std::is_convertible<U*, T*>::value>::type>
    sk_sp(sk_sp<U>&& other) noexcept : _ptr(other.release()) {}

    ~sk_sp() { SkSafeUnref(_ptr); }

    sk_sp<T>& operator=(std::nullptr_t) noexcept {
        reset();
        return *this;
    }

    sk_sp<T>& operator=(const sk_sp<T>& other) noexcept {
        if (this != &other) {
            reset(SkSafeRef(other._ptr));
        }
        return *this;
    }

    template <typename U, typename = typename std::enable_if<std::is_convertible<U*, T*>::value>::type>
    sk_sp<T>& operator=(const sk_sp<U>& other) noexcept {
        reset(SkSafeRef(other.get()));
        return *this;
    }

    sk_sp<T>& operator=(sk_sp<T>&& other) noexcept {
        if (this != &other) {
            reset(other.release());
        }
        return *this;
    }

    template <typename U, typename = typename std::enable_if<std::is_convertible<U*, T*>::value>::type>
    sk_sp<T>& operator=(sk_sp<U>&& other) noexcept {
        reset(other.release());
        return *this;
    }

    T& operator*() const noexcept { return *_ptr; }
    T* operator->() const noexcept { return _ptr; }
    T* get() const noexcept { return _ptr; }
    explicit operator bool() const noexcept { return _ptr != nullptr; }

    void reset(T* ptr = nullptr) noexcept {
        T* old = _ptr;
        _ptr = ptr;
        SkSafeUnref(old);
    }

    T* release() noexcept {
        T* ptr = _ptr;
        _ptr = nullptr;
        return ptr;
    }

    void swap(sk_sp<T>& other) noexcept { std::swap(_ptr, other._ptr); }

private:
    T* _ptr;
};

template <typename T, typename U>
inline bool operator==(const sk_sp<T>& a, const sk_sp<U>& b) noexcept { return a.get() == b.get(); }
template <typename T>
inline bool operator==(const sk_sp<T>& a, std::nullptr_t) noexcept { return a.get() == nullptr; }
template <typename T>
inline bool operator==(std::nullptr_t, const sk_sp<T>& b) noexcept { return b.get() == nullptr; }
template <typename T, typename U>
inline bool operator!=(const sk_sp<T>& a, const sk_sp<U>& b) noexcept { return a.get() != b.get(); }
template <typename T>
inline bool operator!=(const sk_sp<T>& a, std::nullptr_t) noexcept { return a.get() != nullptr; }
template <typename T>
inline bool operator!=(std::nullptr_t, const sk_sp<T>& b) noexcept { return b.get() != nullptr; }

template <typename T, typename... Args>
sk_sp<T> sk_make_sp(Args&&... args) {
    return sk_sp<T>(new T(std::forward<Args>(args)...));
}

template <typename T>
sk_sp<T> sk_ref_sp(T* obj) {
    return sk_sp<T>(SkSafeRef(obj));
}
