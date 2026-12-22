#pragma once

#include "include/core/SkRefCnt.h"

class SkColorSpace : public SkRefCnt {
public:
    SkColorSpace() = default;
    static sk_sp<SkColorSpace> MakeSRGB() {
        static sk_sp<SkColorSpace> srgb = sk_make_sp<SkColorSpace>();
        return srgb;
    }
};
