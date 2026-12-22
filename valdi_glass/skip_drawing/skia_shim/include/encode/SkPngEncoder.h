#pragma once
#include "include/core/SkImageInfo.h"
#include "include/core/SkStream.h"
namespace SkPngEncoder {
struct Options {};
bool Encode(SkWStream* dst, const SkPixmap& src, const Options& options);
} // namespace SkPngEncoder
