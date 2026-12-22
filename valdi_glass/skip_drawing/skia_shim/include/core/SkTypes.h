#pragma once

#include <cstddef>
#include <cstdint>
#include <cstring>

#ifndef SK_API
#define SK_API
#endif
#ifndef SK_SPI
#define SK_SPI
#endif

using SkUnichar = int32_t;
using SkGlyphID = uint16_t;

template <typename Dst, typename Src>
constexpr Dst SkTo(Src value) {
    return static_cast<Dst>(value);
}

template <typename T>
inline T* SkTAddOffset(void* ptr, ptrdiff_t byteOffset) {
    return reinterpret_cast<T*>(reinterpret_cast<char*>(ptr) + byteOffset);
}

template <typename T>
inline const T* SkTAddOffset(const void* ptr, ptrdiff_t byteOffset) {
    return reinterpret_cast<const T*>(reinterpret_cast<const char*>(ptr) + byteOffset);
}

namespace SkUTF {
int CountUTF8(const char* utf8, size_t byteLength);
SkUnichar NextUTF8(const char** ptr, const char* end);
size_t ToUTF8(SkUnichar uni, char* utf8);
} // namespace SkUTF
