#pragma once

enum class SkFilterMode {
    kNearest,
    kLinear,
    kLast = kLinear,
};

enum class SkMipmapMode {
    kNone,
    kNearest,
    kLinear,
    kLast = kLinear,
};

struct SkCubicResampler {
    float B = 0.0f;
    float C = 0.0f;
    static constexpr SkCubicResampler Mitchell() { return {1.0f / 3.0f, 1.0f / 3.0f}; }
    static constexpr SkCubicResampler CatmullRom() { return {0.0f, 0.5f}; }
};

struct SkSamplingOptions {
    bool useCubic = false;
    SkCubicResampler cubic{};
    SkFilterMode filter = SkFilterMode::kNearest;
    SkMipmapMode mipmap = SkMipmapMode::kNone;

    constexpr SkSamplingOptions() = default;
    constexpr explicit SkSamplingOptions(SkFilterMode fm, SkMipmapMode mm = SkMipmapMode::kNone)
        : useCubic(false), filter(fm), mipmap(mm) {}
    constexpr explicit SkSamplingOptions(SkCubicResampler c)
        : useCubic(true), cubic(c) {}
};
