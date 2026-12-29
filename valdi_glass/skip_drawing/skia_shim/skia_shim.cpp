#include "include/core/SkBitmap.h"
#include "include/core/SkCanvas.h"
#include "include/core/SkData.h"
#include "include/core/SkFont.h"
#include "include/core/SkFontMgr.h"
#include "include/core/SkImage.h"
#include "include/core/SkShader.h"
#include "include/core/SkStream.h"
#include "include/core/SkTypeface.h"
#include "include/core/SkTypes.h"
#include "include/encode/SkPngEncoder.h"

#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_MULTIPLE_MASTERS_H
#include FT_TRUETYPE_TABLES_H
#include FT_OUTLINE_H

#include <png.h>

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#if defined(__APPLE__)
#include <TargetConditionals.h>
#if TARGET_OS_IPHONE
#include <CoreGraphics/CoreGraphics.h>
#include <CoreText/CoreText.h>
#endif
#endif
#include <algorithm>
#include <atomic>
#include <cctype>
#include <cmath>
#include <cstring>
#include <map>
#include <mutex>
#include <string>
#include <vector>

// ============================================================================
// 1. SkUTF
// ============================================================================
namespace SkUTF {

int CountUTF8(const char* utf8, size_t byteLength) {
    if (!utf8 && byteLength > 0) return -1;
    const auto* p = reinterpret_cast<const uint8_t*>(utf8);
    const auto* end = p + byteLength;
    int count = 0;
    while (p < end) {
        uint8_t c = *p;
        size_t adv = 1;
        if ((c & 0x80u) == 0) adv = 1;
        else if ((c & 0xE0u) == 0xC0u) adv = 2;
        else if ((c & 0xF0u) == 0xE0u) adv = 3;
        else if ((c & 0xF8u) == 0xF0u) adv = 4;
        else adv = 1; // recover gracefully from malformed byte
        if (p + adv > end) adv = static_cast<size_t>(end - p);
        p += adv;
        ++count;
    }
    return count;
}

SkUnichar NextUTF8(const char** ptr, const char* end) {
    if (!ptr || !*ptr || *ptr >= end) return -1;
    const auto* p = reinterpret_cast<const uint8_t*>(*ptr);
    const auto* e = reinterpret_cast<const uint8_t*>(end);
    uint8_t c = *p++;
    SkUnichar u = c;
    if ((c & 0x80u) == 0) {
        u = c;
    } else if ((c & 0xE0u) == 0xC0u && p < e) {
        u = ((c & 0x1Fu) << 6) | (*p++ & 0x3Fu);
    } else if ((c & 0xF0u) == 0xE0u && p + 1 < e) {
        u = ((c & 0x0Fu) << 12) | ((p[0] & 0x3Fu) << 6) | (p[1] & 0x3Fu);
        p += 2;
    } else if ((c & 0xF8u) == 0xF0u && p + 2 < e) {
        u = ((c & 0x07u) << 18) | ((p[0] & 0x3Fu) << 12) | ((p[1] & 0x3Fu) << 6) | (p[2] & 0x3Fu);
        p += 3;
    } else {
        u = 0xFFFD;
    }
    *ptr = reinterpret_cast<const char*>(p);
    return u;
}

size_t ToUTF8(SkUnichar uni, char* utf8) {
    if (uni < 0 || uni > 0x10FFFF) uni = 0xFFFD;
    uint8_t buf[4];
    size_t n = 0;
    if (uni <= 0x7F) {
        buf[0] = static_cast<uint8_t>(uni);
        n = 1;
    } else if (uni <= 0x7FF) {
        buf[0] = static_cast<uint8_t>(0xC0 | (uni >> 6));
        buf[1] = static_cast<uint8_t>(0x80 | (uni & 0x3F));
        n = 2;
    } else if (uni <= 0xFFFF) {
        buf[0] = static_cast<uint8_t>(0xE0 | (uni >> 12));
        buf[1] = static_cast<uint8_t>(0x80 | ((uni >> 6) & 0x3F));
        buf[2] = static_cast<uint8_t>(0x80 | (uni & 0x3F));
        n = 3;
    } else {
        buf[0] = static_cast<uint8_t>(0xF0 | (uni >> 18));
        buf[1] = static_cast<uint8_t>(0x80 | ((uni >> 12) & 0x3F));
        buf[2] = static_cast<uint8_t>(0x80 | ((uni >> 6) & 0x3F));
        buf[3] = static_cast<uint8_t>(0x80 | (uni & 0x3F));
        n = 4;
    }
    if (utf8) std::memcpy(utf8, buf, n);
    return n;
}

} // namespace SkUTF

// ============================================================================
// 2. SkImage & PNG Codec (using @libpng already in workspace)
// ============================================================================
namespace {
std::atomic<uint32_t> g_nextImageId{1};
std::atomic<uint32_t> g_nextTypefaceId{1};

sk_sp<SkData> mmapReadOnlyFile(const char* path) {
    if (!path) return nullptr;
    int fd = ::open(path, O_RDONLY);
    if (fd < 0) return nullptr;
    struct stat st{};
    if (::fstat(fd, &st) != 0 || st.st_size <= 0) {
        ::close(fd);
        return nullptr;
    }
    size_t sz = static_cast<size_t>(st.st_size);
    void* addr = ::mmap(nullptr, sz, PROT_READ, MAP_PRIVATE, fd, 0);
    ::close(fd);
    if (addr == MAP_FAILED) return nullptr;

    struct MmapCtx { size_t size; };
    auto* ctx = new MmapCtx{sz};
    return SkData::MakeWithProc(
        addr,
        sz,
        [](const void* ptr, void* c) {
            auto* mc = static_cast<MmapCtx*>(c);
            if (ptr && mc->size > 0) ::munmap(const_cast<void*>(ptr), mc->size);
            delete mc;
        },
        ctx);
}
} // namespace

SkImage::SkImage(const SkImageInfo& info, sk_sp<SkData> pixels, size_t rowBytes)
    : _uniqueId(g_nextImageId.fetch_add(1, std::memory_order_relaxed)),
      _info(info),
      _pixels(std::move(pixels)),
      _rowBytes(rowBytes) {}

bool SkImage::readPixels(const SkImageInfo& dstInfo, void* dstPixels, size_t dstRowBytes, int srcX, int srcY) const {
    if (!_pixels || !dstPixels || dstInfo.isEmpty()) return false;
    int bpp = _info.bytesPerPixel();
    if (bpp <= 0 || bpp != dstInfo.bytesPerPixel()) return false;
    int copyW = std::min(dstInfo.width(), _info.width() - srcX);
    int copyH = std::min(dstInfo.height(), _info.height() - srcY);
    if (copyW <= 0 || copyH <= 0) return false;
    const uint8_t* srcBase = _pixels->bytes() + static_cast<size_t>(srcY) * _rowBytes + static_cast<size_t>(srcX * bpp);
    auto* dstBase = static_cast<uint8_t*>(dstPixels);
    for (int y = 0; y < copyH; ++y) {
        std::memcpy(dstBase + static_cast<size_t>(y) * dstRowBytes,
                    srcBase + static_cast<size_t>(y) * _rowBytes,
                    static_cast<size_t>(copyW * bpp));
    }
    return true;
}

namespace {

// What each pixel of a scaled row or column is made of: `count` source pixels from `first` on,
// their weights beginning at `weights` and adding up to one.
struct ScaleSpan {
    int first;
    int count;
    size_t weights;
};

struct ScaleKernel {
    std::vector<ScaleSpan> spans;
    std::vector<float> weights;
};

// Mitchell and Netravali's cubic with B = C = 1/3: Skia's SkCubicResampler::Mitchell, which is
// what the callers ask for.
float mitchell(float x) {
    x = std::fabs(x);
    if (x < 1.0f) return (7.0f * x * x * x - 12.0f * x * x + 16.0f / 3.0f) / 6.0f;
    if (x < 2.0f) return (-7.0f / 3.0f * x * x * x + 12.0f * x * x - 20.0f * x + 32.0f / 3.0f) / 6.0f;
    return 0.0f;
}

// Going down, the cubic is widened to cover every source pixel a result stands for. Skia, which
// does this on the GPU, reads a mipmap instead: taking only the pixels near the centre leaves
// thin lines out.
ScaleKernel scale_kernel(int src, int dst) {
    ScaleKernel kernel;
    kernel.spans.reserve(static_cast<size_t>(dst));
    const float step = static_cast<float>(src) / static_cast<float>(dst);
    const float widen = std::max(1.0f, step);
    for (int i = 0; i < dst; ++i) {
        if (src == dst) { // The cubic would soften even a copy.
            kernel.spans.push_back({i, 1, kernel.weights.size()});
            kernel.weights.push_back(1.0f);
            continue;
        }
        const float center = (static_cast<float>(i) + 0.5f) * step - 0.5f;
        const int first = std::max(0, static_cast<int>(std::ceil(center - 2.0f * widen)));
        const int last = std::min(src - 1, static_cast<int>(std::floor(center + 2.0f * widen)));
        const size_t at = kernel.weights.size();
        float total = 0.0f;
        for (int s = first; s <= last; ++s) {
            const float weight = mitchell((static_cast<float>(s) - center) / widen);
            kernel.weights.push_back(weight);
            total += weight;
        }
        for (size_t w = at; w < kernel.weights.size(); ++w) kernel.weights[w] /= total;
        kernel.spans.push_back({first, last - first + 1, at});
    }
    return kernel;
}

} // namespace

// Like Skia, scales premultiplied colour, so that what is under a transparent pixel does not
// bleed into its neighbours, and leaves the sRGB curve in place.
bool SkImage::scalePixels(const SkPixmap& dst, const SkSamplingOptions& /*sampling*/) const {
    if (!_pixels || !dst.writable_addr() || dst.width() <= 0 || dst.height() <= 0) return false;
    if (_info.width() <= 0 || _info.height() <= 0) return false;
    const int srcW = _info.width(), srcH = _info.height();
    const int dstW = dst.width(), dstH = dst.height();
    const bool sameSize = srcW == dstW && srcH == dstH;
    if (_info.bytesPerPixel() != 4 || dst.info().bytesPerPixel() != 4 || (sameSize && _info.alphaType() == dst.info().alphaType())) {
        return readPixels(dst.info(), dst.writable_addr(), dst.rowBytes(), 0, 0);
    }
    const bool premultiply = _info.alphaType() == kUnpremul_SkAlphaType;
    const bool unpremultiply = dst.info().alphaType() == kUnpremul_SkAlphaType;
    const ScaleKernel across = scale_kernel(srcW, dstW), down = scale_kernel(srcH, dstH);

    // The source rows the current result row is made of, already scaled across. Consecutive
    // result rows share most of them, so they are kept by source row modulo the most one needs.
    int rowsHeld = 1;
    for (const ScaleSpan& span : down.spans) rowsHeld = std::max(rowsHeld, span.count);
    const size_t rowFloats = static_cast<size_t>(dstW) * 4u;
    std::vector<float> rows(rowFloats * static_cast<size_t>(rowsHeld));
    std::vector<float> srcRow(static_cast<size_t>(srcW) * 4u);
    std::vector<float> sum(rowFloats);
    const auto heldRow = [&](int y) { return rows.data() + rowFloats * static_cast<size_t>(y % rowsHeld); };
    const auto scaleAcross = [&](int y) {
        const uint8_t* s = _pixels->bytes() + static_cast<size_t>(y) * _rowBytes;
        for (int x = 0; x < srcW; ++x, s += 4) {
            float* to = &srcRow[static_cast<size_t>(x) * 4u];
            const float scale = premultiply ? static_cast<float>(s[3]) / 255.0f : 1.0f;
            for (int c = 0; c < 3; ++c) to[c] = static_cast<float>(s[c]) * scale;
            to[3] = static_cast<float>(s[3]);
        }
        float* to = heldRow(y);
        for (const ScaleSpan& span : across.spans) {
            float pixel[4] = {0.0f, 0.0f, 0.0f, 0.0f};
            const float* from = &srcRow[static_cast<size_t>(span.first) * 4u];
            for (int k = 0; k < span.count; ++k, from += 4) {
                const float weight = across.weights[span.weights + static_cast<size_t>(k)];
                for (int c = 0; c < 4; ++c) pixel[c] += from[c] * weight;
            }
            for (int c = 0; c < 4; ++c) *to++ = pixel[c];
        }
    };

    int scaled = 0; // The first source row not scaled across yet.
    for (int y = 0; y < dstH; ++y) {
        const ScaleSpan& span = down.spans[static_cast<size_t>(y)];
        for (scaled = std::max(scaled, span.first); scaled < span.first + span.count; ++scaled) scaleAcross(scaled);
        std::fill(sum.begin(), sum.end(), 0.0f);
        for (int k = 0; k < span.count; ++k) {
            const float weight = down.weights[span.weights + static_cast<size_t>(k)];
            const float* from = heldRow(span.first + k);
            for (size_t i = 0; i < rowFloats; ++i) sum[i] += from[i] * weight;
        }
        uint8_t* to = static_cast<uint8_t*>(dst.writable_addr()) + static_cast<size_t>(y) * dst.rowBytes();
        for (size_t i = 0; i < rowFloats; i += 4, to += 4) {
            // The cubic dips below nothing and above everything beside a hard edge.
            const float alpha = std::clamp(sum[i + 3], 0.0f, 255.0f);
            for (size_t c = 0; c < 3; ++c) {
                const float color = std::clamp(sum[i + c], 0.0f, alpha);
                to[c] = static_cast<uint8_t>(std::lround(unpremultiply ? (alpha > 0.0f ? color * 255.0f / alpha : 0.0f) : color));
            }
            to[3] = static_cast<uint8_t>(std::lround(alpha));
        }
    }
    return true;
}

sk_sp<SkShader> SkImage::makeShader(SkTileMode tmx,
                                    SkTileMode /*tmy*/,
                                    const SkSamplingOptions& /*sampling*/,
                                    const SkMatrix* localMatrix) const {
    auto s = sk_make_sp<SkShader>(SkShader::Kind::Image);
    s->_image = sk_ref_sp(const_cast<SkImage*>(this));
    s->_tileMode = tmx;
    if (localMatrix) s->_localMatrix = *localMatrix;
    return s;
}

namespace SkImages {

sk_sp<SkImage> RasterFromBitmap(const SkBitmap& bm) {
    if (bm.empty() || bm.isNull()) return nullptr;
    size_t total = bm.rowBytes() * static_cast<size_t>(bm.height());
    auto copy = SkData::MakeWithCopy(bm.getPixels(), total);
    return sk_make_sp<SkImage>(bm.info(), std::move(copy), bm.rowBytes());
}

sk_sp<SkImage> RasterFromData(const SkImageInfo& info, sk_sp<SkData> pixels, size_t rowBytes) {
    if (info.isEmpty() || !pixels) return nullptr;
    return sk_make_sp<SkImage>(info, std::move(pixels), rowBytes);
}

sk_sp<SkImage> DeferredFromEncodedData(sk_sp<SkData> encoded) {
    if (!encoded || encoded->size() < 8) return nullptr;
    const uint8_t* bytes = encoded->bytes();
    // PNG decode via libpng (zero-exception setjmp API)
    if (png_sig_cmp(bytes, 0, 8) == 0) {
        png_image img{};
        img.version = PNG_IMAGE_VERSION;
        if (png_image_begin_read_from_memory(&img, bytes, encoded->size()) != 0) {
            img.format = PNG_FORMAT_RGBA;
            size_t rowBytes = PNG_IMAGE_ROW_STRIDE(img);
            auto pixels = SkData::MakeUninitialized(PNG_IMAGE_SIZE(img));
            if (pixels && png_image_finish_read(&img, nullptr, pixels->writable_data(), 0, nullptr) != 0) {
                SkImageInfo info = SkImageInfo::Make(
                    static_cast<int>(img.width), static_cast<int>(img.height),
                    kRGBA_8888_SkColorType, kUnpremul_SkAlphaType);
                return sk_make_sp<SkImage>(info, std::move(pixels), rowBytes);
            }
            png_image_free(&img);
        }
    }
    return nullptr;
}

} // namespace SkImages

namespace SkPngEncoder {
bool Encode(SkWStream* dst, const SkPixmap& src, const Options&) {
    if (!dst || !src.addr() || src.width() <= 0 || src.height() <= 0) return false;
    png_image img{};
    img.version = PNG_IMAGE_VERSION;
    img.width = static_cast<png_uint_32>(src.width());
    img.height = static_cast<png_uint_32>(src.height());
    img.format = PNG_FORMAT_RGBA;
    png_alloc_size_t outSize = 0;
    if (png_image_write_to_memory(&img, nullptr, &outSize, 0, src.addr(), static_cast<png_int_32>(src.rowBytes()), nullptr) == 0) {
        return false;
    }
    std::vector<uint8_t> buf(outSize);
    if (png_image_write_to_memory(&img, buf.data(), &outSize, 0, src.addr(), static_cast<png_int_32>(src.rowBytes()), nullptr) == 0) {
        return false;
    }
    return dst->write(buf.data(), outSize);
}
} // namespace SkPngEncoder

// ============================================================================
// 3. FreeType 2 Zero-Skia SkTypeface + SkFont + SkFontMgr (Variable Font + CJK!)
// ============================================================================
using SkipWebMeasureGlyphFn = float (*)(uint32_t codepoint, float pixelSize, int weight);
// In the design that the font has for `designSize`, and `pixelSize` large.
using SkipWebRasterizeGlyphFn = bool (*)(uint32_t codepoint,
                                         float designSize,
                                         float pixelSize,
                                         int weight,
                                         float subpixelX,
                                         int* outW,
                                         int* outH,
                                         int* outBearingX,
                                         int* outBearingY,
                                         uint8_t** outAlpha,
                                         size_t* outAlphaLen);

static SkipWebMeasureGlyphFn g_webMeasureGlyphFn = nullptr;
static SkipWebRasterizeGlyphFn g_webRasterizeGlyphFn = nullptr;

extern "C" void skip_set_web_system_font_callbacks(SkipWebMeasureGlyphFn measureFn,
                                                   SkipWebRasterizeGlyphFn rasterFn) {
    g_webMeasureGlyphFn = measureFn;
    g_webRasterizeGlyphFn = rasterFn;
}

struct SkipFtFaceImpl {
    std::mutex mutex;
    FT_Library lib = nullptr;
    FT_Face face = nullptr;
    int lastPixelSizeQ6 = -1;
    std::vector<SkFontArguments::VariationPosition::Coordinate> variations;
    bool webSystemFont = false;
    int webWeight = 400;
    bool webTextFont = false;
    // In points; 0 where the font is drawn in the design for the pixels it takes.
    float webDesignSize = 0.0f;
    std::unordered_map<SkUnichar, SkGlyphID> webUniToGlyph;
    std::vector<SkUnichar> webGlyphToUni; // index = glyphId - 1
    std::unordered_map<uint64_t, float> webAdvanceCache;
#if defined(__APPLE__) && TARGET_OS_IPHONE
    CTFontRef ctFont = nullptr;
    CTFontRef ctSizedFont = nullptr;
    float ctLastSize = -1.0f;
#endif

    ~SkipFtFaceImpl() {
        if (face) FT_Done_Face(face);
        if (lib) FT_Done_FreeType(lib);
#if defined(__APPLE__) && TARGET_OS_IPHONE
        if (ctSizedFont) CFRelease(ctSizedFont);
        if (ctFont) CFRelease(ctFont);
#endif
    }

    void ensurePixelSizeLocked(SkScalar size) {
        int q6 = std::max(64, static_cast<int>(std::round(size * 64.0f)));
        if (q6 != lastPixelSizeQ6 && face) {
            FT_Set_Char_Size(face, 0, q6, 72, 72);
            lastPixelSizeQ6 = q6;
        }
    }

#if defined(__APPLE__) && TARGET_OS_IPHONE
    CTFontRef ctFontAtSizeLocked(float size) {
        if (!ctFont) return nullptr;
        const float clamped = std::max(1.0f, size);
        if (!ctSizedFont || std::fabs(ctLastSize - clamped) > 0.01f) {
            if (ctSizedFont) CFRelease(ctSizedFont);
            ctSizedFont = CTFontCreateCopyWithAttributes(ctFont, clamped, nullptr, nullptr);
            ctLastSize = clamped;
        }
        return ctSizedFont ? ctSizedFont : ctFont;
    }
#endif
};

constexpr uint32_t kWeightAxis = FT_MAKE_TAG('w', 'g', 'h', 't');
constexpr uint32_t kOpticalSizeAxis = FT_MAKE_TAG('o', 'p', 's', 'z');

static SkFontStyle styleFromFtFace(FT_Face face, std::optional<SkFontStyle> overrideStyle = std::nullopt) {
    if (overrideStyle) return *overrideStyle;
    int weight = SkFontStyle::kNormal_Weight;
    SkFontStyle::Slant slant = SkFontStyle::kUpright_Slant;
    if (face) {
        if (face->style_flags & FT_STYLE_FLAG_BOLD) weight = SkFontStyle::kBold_Weight;
        if (face->style_flags & FT_STYLE_FLAG_ITALIC) slant = SkFontStyle::kItalic_Slant;
        if (auto* os2 = static_cast<TT_OS2*>(FT_Get_Sfnt_Table(face, FT_SFNT_OS2))) {
            if (os2->usWeightClass >= 100 && os2->usWeightClass <= 1000) {
                weight = (os2->usWeightClass / 100) * 100;
            }
        }
    }
    return SkFontStyle(weight, SkFontStyle::kNormal_Width, slant);
}

SkTypeface::SkTypeface(sk_sp<SkData> fontData, int ttcIndex, std::string familyName, SkFontStyle style, float opticalSize)
    : _uniqueId(g_nextTypefaceId.fetch_add(1, std::memory_order_relaxed)),
      _fontData(std::move(fontData)),
      _ttcIndex(ttcIndex),
      _familyName(std::move(familyName)),
      _style(style),
      _ft(std::make_unique<SkipFtFaceImpl>()) {
    if (_fontData && _fontData->size() > 0) {
        if (FT_Init_FreeType(&_ft->lib) == 0) {
            if (FT_New_Memory_Face(_ft->lib,
                                   _fontData->bytes(),
                                   static_cast<FT_Long>(_fontData->size()),
                                   static_cast<FT_Long>(_ttcIndex),
                                   &_ft->face) == 0 &&
                _ft->face != nullptr) {
                FT_Select_Charmap(_ft->face, FT_ENCODING_UNICODE);
                if (_familyName.empty() && _ft->face->family_name) {
                    _familyName = _ft->face->family_name;
                }
                if (FT_HAS_MULTIPLE_MASTERS(_ft->face)) {
                    FT_MM_Var* mmvar = nullptr;
                    if (FT_Get_MM_Var(_ft->face, &mmvar) == 0 && mmvar != nullptr) {
                        std::vector<FT_Fixed> coords(mmvar->num_axis);
                        for (FT_UInt a = 0; a < mmvar->num_axis; ++a) {
                            const auto& axis = mmvar->axis[a];
                            coords[a] = axis.def;
                            if (axis.tag == kWeightAxis) {
                                coords[a] = static_cast<FT_Fixed>(style.weight()) << 16;
                            } else if (axis.tag == kOpticalSizeAxis && opticalSize > 0.0f) {
                                coords[a] = static_cast<FT_Fixed>(std::lround(opticalSize * 65536.0f));
                            }
                            coords[a] = std::clamp(coords[a], axis.minimum, axis.maximum);
                            _ft->variations.push_back({static_cast<uint32_t>(axis.tag), static_cast<float>(coords[a]) / 65536.0f});
                        }
                        FT_Set_Var_Design_Coordinates(_ft->face, mmvar->num_axis, coords.data());
                        FT_Done_MM_Var(_ft->lib, mmvar);
                    }
                }
            }
        }
    }
}

SkTypeface::~SkTypeface() = default;

bool SkTypeface::isValid() const {
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (_ft && _ft->ctFont != nullptr) return true;
#endif
    if (_ft && _ft->webSystemFont) return true;
    return _ft && (_ft->face != nullptr);
}

sk_sp<SkTypeface> SkTypeface::MakeWebSystemFont(std::string familyName, SkFontStyle style, bool isTextFont, float opticalSize) {
    auto tf = sk_make_sp<SkTypeface>(nullptr, 0, std::move(familyName), style);
    tf->_ft->webSystemFont = true;
    tf->_ft->webWeight = style.weight();
    tf->_ft->webTextFont = isTextFont;
    // The systems' own fonts have a design for each size.
    tf->_ft->webDesignSize = opticalSize;
    tf->_ft->variations.push_back({kOpticalSizeAxis, opticalSize});
    return tf;
}

sk_sp<SkTypeface> SkTypeface::MakeFromCTFont(const void* ctFontRef, std::string familyName, SkFontStyle style) {
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (!ctFontRef) return nullptr;
    auto tf = sk_make_sp<SkTypeface>(nullptr, 0, std::move(familyName), style);
    tf->_ft->ctFont = static_cast<CTFontRef>(CFRetain(ctFontRef));
    return tf;
#else
    (void)ctFontRef;
    (void)familyName;
    (void)style;
    return nullptr;
#endif
}

sk_sp<SkTypeface> SkTypeface::MakeFromData(sk_sp<SkData> data, int ttcIndex, const char* overrideFamily) {
    if (!data || data->isEmpty()) return nullptr;
    // Probe style & family first
    FT_Library tmpLib = nullptr;
    FT_Face tmpFace = nullptr;
    if (FT_Init_FreeType(&tmpLib) != 0) return nullptr;
    if (FT_New_Memory_Face(tmpLib, data->bytes(), static_cast<FT_Long>(data->size()), ttcIndex, &tmpFace) != 0 || !tmpFace) {
        FT_Done_FreeType(tmpLib);
        return nullptr;
    }
    std::string fam = (overrideFamily && overrideFamily[0]) ? overrideFamily
                    : (tmpFace->family_name ? tmpFace->family_name : "System");
    SkFontStyle st = FT_HAS_MULTIPLE_MASTERS(tmpFace)
        ? SkFontStyle::Normal()
        : styleFromFtFace(tmpFace);
    FT_Done_Face(tmpFace);
    FT_Done_FreeType(tmpLib);

    auto tf = sk_make_sp<SkTypeface>(std::move(data), ttcIndex, std::move(fam), st);
    return tf->isValid() ? tf : nullptr;
}

sk_sp<SkTypeface> SkTypeface::MakeFromFile(const char* path, int ttcIndex, const char* overrideFamily) {
    auto data = mmapReadOnlyFile(path);
    if (!data) return nullptr;
    return MakeFromData(std::move(data), ttcIndex, overrideFamily);
}

int SkTypeface::getUnitsPerEm() const {
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (_ft && _ft->ctFont) {
        unsigned upem = CTFontGetUnitsPerEm(_ft->ctFont);
        return upem > 0 ? static_cast<int>(upem) : 1000;
    }
#endif
    if (!_ft || !_ft->face) return 1000;
    std::lock_guard<std::mutex> lk(_ft->mutex);
    return _ft->face->units_per_EM > 0 ? static_cast<int>(_ft->face->units_per_EM) : 1000;
}

sk_sp<SkData> SkTypeface::copyTableData(SkFontTableTag tag) const {
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (_ft && _ft->ctFont) {
        CFDataRef cf = CTFontCopyTable(_ft->ctFont, static_cast<CTFontTableTag>(tag), kCTFontTableOptionNoOptions);
        if (!cf) return nullptr;
        const CFIndex len = CFDataGetLength(cf);
        sk_sp<SkData> out = (len > 0) ? SkData::MakeWithCopy(CFDataGetBytePtr(cf), static_cast<size_t>(len)) : nullptr;
        CFRelease(cf);
        return out;
    }
#endif
    if (!_ft || !_ft->face) return nullptr;
    std::lock_guard<std::mutex> lk(_ft->mutex);
    FT_ULong len = 0;
    if (FT_Load_Sfnt_Table(_ft->face, static_cast<FT_ULong>(tag), 0, nullptr, &len) != 0 || len == 0) {
        return nullptr;
    }
    auto out = SkData::MakeUninitialized(static_cast<size_t>(len));
    if (!out) return nullptr;
    if (FT_Load_Sfnt_Table(_ft->face, static_cast<FT_ULong>(tag), 0, static_cast<FT_Byte*>(out->writable_data()), &len) != 0) {
        return nullptr;
    }
    return out;
}

std::unique_ptr<SkStreamAsset> SkTypeface::openStream(int* ttcIndex) const {
    if (ttcIndex) *ttcIndex = _ttcIndex;
    if (!_fontData) return nullptr;
    return std::make_unique<SkMemoryStream>(_fontData);
}

int SkTypeface::getVariationDesignPosition(SkFontArguments::VariationPosition::Coordinate coordinates[],
                                           int coordinateCount) const {
    if (!_ft) return 0;
    const auto count = static_cast<int>(_ft->variations.size());
    if (coordinates && coordinateCount >= count) {
        std::copy(_ft->variations.begin(), _ft->variations.end(), coordinates);
    }
    return count;
}

sk_sp<SkTypeface> SkTypeface::makeClone(const SkFontArguments& arguments) const {
    const auto position = arguments.getVariationDesignPosition();
    float opticalSize = 0.0f;
    for (int i = 0; i < position.coordinateCount; ++i) {
        if (position.coordinates[i].axis == kOpticalSizeAxis) opticalSize = position.coordinates[i].value;
    }
    auto clone = _ft->webSystemFont ? MakeWebSystemFont(_familyName, _style, _ft->webTextFont, opticalSize)
                                    : sk_make_sp<SkTypeface>(_fontData, _ttcIndex, _familyName, _style, opticalSize);
    return clone->isValid() ? clone : nullptr;
}

SkGlyphID SkTypeface::unicharToGlyph(SkUnichar uni) const {
    if (_ft && _ft->webSystemFont && uni > 0) {
        // system_font_raster.mjs draws the characters before the arrows with the font for text.
        if (_ft->webTextFont && uni >= 0x2190) return 0;
        std::lock_guard<std::mutex> lk(_ft->mutex);
        auto it = _ft->webUniToGlyph.find(uni);
        if (it != _ft->webUniToGlyph.end()) return it->second;
        if (_ft->webGlyphToUni.size() >= 65534) return 0;
        SkGlyphID gid = static_cast<SkGlyphID>(_ft->webGlyphToUni.size() + 1);
        _ft->webGlyphToUni.push_back(uni);
        _ft->webUniToGlyph[uni] = gid;
        return gid;
    }
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (_ft && _ft->ctFont && uni >= 0) {
        UniChar u16[2];
        CGGlyph glyphs[2] = {0, 0};
        CFIndex len = 0;
        if (uni <= 0xFFFF) {
            u16[0] = static_cast<UniChar>(uni);
            len = 1;
        } else {
            uint32_t v = static_cast<uint32_t>(uni) - 0x10000u;
            u16[0] = static_cast<UniChar>(0xD800u + (v >> 10));
            u16[1] = static_cast<UniChar>(0xDC00u + (v & 0x3FFu));
            len = 2;
        }
        CTFontGetGlyphsForCharacters(_ft->ctFont, u16, glyphs, len);
        return static_cast<SkGlyphID>(glyphs[0]);
    }
#endif
    if (!_ft || !_ft->face || uni < 0) return 0;
    std::lock_guard<std::mutex> lk(_ft->mutex);
    return static_cast<SkGlyphID>(FT_Get_Char_Index(_ft->face, static_cast<FT_ULong>(uni)));
}

void SkTypeface::unicharsToGlyphs(const SkUnichar uni[], int count, SkGlyphID glyphs[]) const {
    if (!glyphs || count <= 0) return;
    if (_ft && _ft->webSystemFont && uni) {
        for (int i = 0; i < count; ++i) {
            glyphs[i] = unicharToGlyph(uni[i]);
        }
        return;
    }
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (_ft && _ft->ctFont && uni) {
        for (int i = 0; i < count; ++i) {
            glyphs[i] = unicharToGlyph(uni[i]);
        }
        return;
    }
#endif
    if (!_ft || !_ft->face || !uni) {
        std::memset(glyphs, 0, static_cast<size_t>(count) * sizeof(SkGlyphID));
        return;
    }
    std::lock_guard<std::mutex> lk(_ft->mutex);
    for (int i = 0; i < count; ++i) {
        glyphs[i] = uni[i] >= 0
            ? static_cast<SkGlyphID>(FT_Get_Char_Index(_ft->face, static_cast<FT_ULong>(uni[i])))
            : 0;
    }
}

void SkTypeface::getGlyphMetrics(SkScalar textSize,
                                 const SkGlyphID glyphs[],
                                 int count,
                                 SkScalar widths[],
                                 SkRect bounds[]) const {
    if (count <= 0 || !glyphs) return;
    if (_ft && _ft->webSystemFont) {
        std::lock_guard<std::mutex> lk(_ft->mutex);
        const uint32_t sizeQ2 = static_cast<uint32_t>(std::clamp(static_cast<int>(std::round(textSize * 4.0f)), 1, 65535));
        for (int i = 0; i < count; ++i) {
            const SkGlyphID gid = glyphs[i];
            float adv = textSize;
            if (gid > 0 && static_cast<size_t>(gid - 1) < _ft->webGlyphToUni.size()) {
                const SkUnichar uni = _ft->webGlyphToUni[gid - 1];
                const uint64_t key = (static_cast<uint64_t>(static_cast<uint32_t>(uni)) << 16) | sizeQ2;
                auto it = _ft->webAdvanceCache.find(key);
                if (it != _ft->webAdvanceCache.end()) {
                    adv = it->second;
                } else {
                    if (g_webMeasureGlyphFn) {
                        const float designSize = _ft->webDesignSize > 0.0f ? _ft->webDesignSize : textSize;
                        const float measured = g_webMeasureGlyphFn(static_cast<uint32_t>(uni), designSize, _ft->webWeight);
                        if (measured > 0.0f) adv = measured * textSize / designSize;
                    }
                    _ft->webAdvanceCache[key] = adv;
                }
            } else {
                adv = 0.0f;
            }
            if (widths) widths[i] = adv;
            if (bounds) bounds[i] = SkRect::MakeXYWH(0.0f, -textSize * 0.88f, adv, textSize * 1.12f);
        }
        return;
    }
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (_ft && _ft->ctFont) {
        std::lock_guard<std::mutex> lk(_ft->mutex);
        CTFontRef f = _ft->ctFontAtSizeLocked(textSize);
        std::vector<CGGlyph> cgGlyphs(static_cast<size_t>(count));
        for (int i = 0; i < count; ++i) cgGlyphs[i] = static_cast<CGGlyph>(glyphs[i]);
        if (widths) {
            std::vector<CGSize> adv(static_cast<size_t>(count));
            CTFontGetAdvancesForGlyphs(f, kCTFontOrientationHorizontal, cgGlyphs.data(), adv.data(), count);
            for (int i = 0; i < count; ++i) widths[i] = static_cast<SkScalar>(adv[i].width);
        }
        if (bounds) {
            std::vector<CGRect> rects(static_cast<size_t>(count));
            CTFontGetBoundingRectsForGlyphs(f, kCTFontOrientationHorizontal, cgGlyphs.data(), rects.data(), count);
            for (int i = 0; i < count; ++i) {
                const CGRect& r = rects[i];
                bounds[i] = SkRect::MakeXYWH(
                    static_cast<SkScalar>(r.origin.x),
                    static_cast<SkScalar>(-(r.origin.y + r.size.height)),
                    static_cast<SkScalar>(r.size.width),
                    static_cast<SkScalar>(r.size.height));
            }
        }
        return;
    }
#endif
    if (!_ft || !_ft->face) {
        for (int i = 0; i < count; ++i) {
            if (widths) widths[i] = textSize * 0.5f;
            if (bounds) bounds[i] = SkRect::MakeXYWH(0, -textSize * 0.8f, textSize * 0.5f, textSize);
        }
        return;
    }
    std::lock_guard<std::mutex> lk(_ft->mutex);
    _ft->ensurePixelSizeLocked(textSize);
    for (int i = 0; i < count; ++i) {
        if (FT_Load_Glyph(_ft->face, glyphs[i], FT_LOAD_NO_BITMAP | FT_LOAD_NO_HINTING) == 0) {
            const auto& m = _ft->face->glyph->metrics;
            if (widths) {
                widths[i] = static_cast<SkScalar>(m.horiAdvance) / 64.0f;
            }
            if (bounds) {
                SkScalar left = static_cast<SkScalar>(m.horiBearingX) / 64.0f;
                SkScalar top = -static_cast<SkScalar>(m.horiBearingY) / 64.0f;
                SkScalar w = static_cast<SkScalar>(m.width) / 64.0f;
                SkScalar h = static_cast<SkScalar>(m.height) / 64.0f;
                bounds[i] = SkRect::MakeXYWH(left, top, w, h);
            }
        } else {
            if (widths) widths[i] = 0.0f;
            if (bounds) bounds[i] = SkRect::MakeEmpty();
        }
    }
}

SkScalar SkTypeface::getFontMetrics(SkScalar textSize, SkFontMetrics* metrics) const {
    if (_ft && _ft->webSystemFont) {
        const SkScalar asc = -textSize * (_ft->webTextFont ? 0.952f : 0.88f);
        const SkScalar desc = textSize * (_ft->webTextFont ? 0.241f : 0.24f);
        const SkScalar leading = 0.0f;
        if (metrics) {
            *metrics = SkFontMetrics{};
            metrics->fAscent = asc;
            metrics->fDescent = desc;
            metrics->fTop = asc;
            metrics->fBottom = desc;
            metrics->fLeading = leading;
            metrics->fUnderlineThickness = std::max(1.0f, textSize * 0.06f);
            metrics->fUnderlinePosition = textSize * 0.12f;
            metrics->fFlags |= SkFontMetrics::kUnderlineThicknessIsValid_Flag |
                               SkFontMetrics::kUnderlinePositionIsValid_Flag;
        }
        return (desc - asc) + leading;
    }
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (_ft && _ft->ctFont) {
        std::lock_guard<std::mutex> lk(_ft->mutex);
        CTFontRef f = _ft->ctFontAtSizeLocked(textSize);
        SkScalar asc = -static_cast<SkScalar>(CTFontGetAscent(f));
        SkScalar desc = static_cast<SkScalar>(CTFontGetDescent(f));
        asc = std::max(asc, -textSize * 0.96f);
        desc = std::min(desc, textSize * 0.26f);
        SkScalar leading = std::max(0.0f, static_cast<SkScalar>(CTFontGetLeading(f)));
        if (metrics) {
            *metrics = SkFontMetrics{};
            metrics->fAscent = asc;
            metrics->fDescent = desc;
            metrics->fTop = asc;
            metrics->fBottom = desc;
            metrics->fLeading = leading;
            metrics->fUnderlineThickness = std::max(1.0f, static_cast<SkScalar>(CTFontGetUnderlineThickness(f)));
            metrics->fUnderlinePosition = -static_cast<SkScalar>(CTFontGetUnderlinePosition(f));
            metrics->fFlags |= SkFontMetrics::kUnderlineThicknessIsValid_Flag |
                               SkFontMetrics::kUnderlinePositionIsValid_Flag;
        }
        return (desc - asc) + leading;
    }
#endif
    if (!_ft || !_ft->face) {
        if (metrics) {
            *metrics = SkFontMetrics{};
            metrics->fAscent = -textSize * 0.8f;
            metrics->fDescent = textSize * 0.2f;
            metrics->fLeading = 0.0f;
        }
        return textSize * 1.2f;
    }
    std::lock_guard<std::mutex> lk(_ft->mutex);
    _ft->ensurePixelSizeLocked(textSize);
    const auto& sm = _ft->face->size->metrics;
    SkScalar asc = -static_cast<SkScalar>(sm.ascender) / 64.0f;   // negative above baseline (Skia convention)
    SkScalar desc = -static_cast<SkScalar>(sm.descender) / 64.0f; // positive below baseline
    // Clamp bloated CJK vertical-kana hhea metrics (e.g. NotoSansCJK 1.48x em) to clean Apple HIG UI bounds:
    asc = std::max(asc, -textSize * 0.96f);
    desc = std::min(desc, textSize * 0.26f);
    SkScalar height = std::min(static_cast<SkScalar>(sm.height) / 64.0f, textSize * 1.24f);
    SkScalar leading = std::max(0.0f, height - (desc - asc));
    if (metrics) {
        *metrics = SkFontMetrics{};
        metrics->fAscent = asc;
        metrics->fDescent = desc;
        metrics->fTop = asc;
        metrics->fBottom = desc;
        metrics->fLeading = leading;
        if (_ft->face->units_per_EM > 0) {
            SkScalar scale = textSize / static_cast<SkScalar>(_ft->face->units_per_EM);
            metrics->fUnderlineThickness = std::max(1.0f, std::fabs(_ft->face->underline_thickness * scale));
            metrics->fUnderlinePosition = -_ft->face->underline_position * scale;
            metrics->fFlags |= SkFontMetrics::kUnderlineThicknessIsValid_Flag |
                               SkFontMetrics::kUnderlinePositionIsValid_Flag;
        }
    }
    return (desc - asc) + leading;
}

bool SkTypeface::rasterizeGlyph(SkGlyphID glyphId, SkScalar pixelSize, float subpixelX, SkipRasterizedGlyph& out) const {
    out = SkipRasterizedGlyph{};
    if (_ft && _ft->webSystemFont) {
        if (glyphId == 0 || pixelSize <= 0.5f || !g_webRasterizeGlyphFn) return false;
        SkUnichar uni = 0;
        int weight = 400;
        float designSize = pixelSize;
        {
            std::lock_guard<std::mutex> lk(_ft->mutex);
            if (static_cast<size_t>(glyphId - 1) >= _ft->webGlyphToUni.size()) return false;
            uni = _ft->webGlyphToUni[glyphId - 1];
            weight = _ft->webWeight;
            if (_ft->webDesignSize > 0.0f) designSize = _ft->webDesignSize;
        }
        int w = 0, h = 0, bx = 0, by = 0;
        uint8_t* alphaBuf = nullptr;
        size_t alphaLen = 0;
        if (!g_webRasterizeGlyphFn(static_cast<uint32_t>(uni), designSize, pixelSize, weight, subpixelX, &w, &h, &bx, &by, &alphaBuf, &alphaLen)) {
            if (alphaBuf) std::free(alphaBuf);
            return false;
        }
        out.width = w;
        out.height = h;
        out.bearingX = bx;
        out.bearingY = by;
        if (alphaBuf && alphaLen > 0) {
            out.alpha.assign(alphaBuf, alphaBuf + alphaLen);
        }
        if (alphaBuf) std::free(alphaBuf);
        return true;
    }
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (_ft && _ft->ctFont) {
        if (glyphId == 0 || pixelSize <= 0.5f) return false;
        std::lock_guard<std::mutex> lk(_ft->mutex);
        CTFontRef f = _ft->ctFontAtSizeLocked(pixelSize);
        CGGlyph g = static_cast<CGGlyph>(glyphId);
        CGRect bbox = CTFontGetBoundingRectsForGlyphs(f, kCTFontOrientationHorizontal, &g, nullptr, 1);
        if (bbox.size.width <= 0.01 || bbox.size.height <= 0.01) {
            out.width = out.height = 0;
            return true;
        }
        const int x0 = static_cast<int>(std::floor(bbox.origin.x + subpixelX)) - 1;
        const int y0 = static_cast<int>(std::floor(bbox.origin.y)) - 1;
        const int x1 = static_cast<int>(std::ceil(bbox.origin.x + subpixelX + bbox.size.width)) + 1;
        const int y1 = static_cast<int>(std::ceil(bbox.origin.y + bbox.size.height)) + 1;
        const int w = std::max(1, x1 - x0);
        const int h = std::max(1, y1 - y0);
        out.width = w;
        out.height = h;
        out.bearingX = x0;
        out.bearingY = y1;
        out.alpha.assign(static_cast<size_t>(w * h), 0);

        CGContextRef ctx = CGBitmapContextCreate(
            out.alpha.data(),
            static_cast<size_t>(w),
            static_cast<size_t>(h),
            8,
            static_cast<size_t>(w),
            nullptr,
            kCGImageAlphaOnly);
        if (!ctx) return false;
        CGContextSetAllowsAntialiasing(ctx, true);
        CGContextSetShouldAntialias(ctx, true);
        CGContextSetAllowsFontSmoothing(ctx, false);
        CGContextSetShouldSmoothFonts(ctx, false);
        CGContextSetAllowsFontSubpixelPositioning(ctx, true);
        CGContextSetShouldSubpixelPositionFonts(ctx, true);
        CGContextSetRGBFillColor(ctx, 1.0, 1.0, 1.0, 1.0);
        CGPoint pos = CGPointMake(static_cast<CGFloat>(-x0) + subpixelX, static_cast<CGFloat>(-y0));
        CTFontDrawGlyphs(f, &g, &pos, 1, ctx);
        CGContextRelease(ctx);
        return true;
    }
#endif
    if (!_ft || !_ft->face || glyphId == 0 || pixelSize <= 0.5f) return false;
    std::lock_guard<std::mutex> lk(_ft->mutex);
    _ft->ensurePixelSizeLocked(pixelSize);
    if (FT_Load_Glyph(_ft->face, glyphId, FT_LOAD_NO_HINTING) != 0) {
        return false;
    }
    const FT_GlyphSlot slot = _ft->face->glyph;
    if (slot->format == FT_GLYPH_FORMAT_OUTLINE) {
        FT_Outline_Translate(&slot->outline, static_cast<FT_Pos>(std::lround(subpixelX * 64.0f)), 0);
    }
    if (FT_Render_Glyph(slot, FT_RENDER_MODE_NORMAL) != 0) return false;
    const FT_Bitmap& bm = slot->bitmap;
    out.width = static_cast<int>(bm.width);
    out.height = static_cast<int>(bm.rows);
    out.bearingX = slot->bitmap_left;
    out.bearingY = slot->bitmap_top;
    if (out.width <= 0 || out.height <= 0 || !bm.buffer) {
        out.width = out.height = 0;
        return true; // valid whitespace glyph
    }
    out.alpha.resize(static_cast<size_t>(out.width * out.height), 0);
    if (bm.pixel_mode == FT_PIXEL_MODE_GRAY) {
        for (int r = 0; r < out.height; ++r) {
            const uint8_t* srcRow = bm.pitch >= 0
                ? bm.buffer + r * bm.pitch
                : bm.buffer + (out.height - 1 - r) * (-bm.pitch);
            std::memcpy(out.alpha.data() + static_cast<size_t>(r * out.width), srcRow, static_cast<size_t>(out.width));
        }
        return true;
    } else if (bm.pixel_mode == FT_PIXEL_MODE_MONO) {
        for (int r = 0; r < out.height; ++r) {
            const uint8_t* srcRow = bm.buffer + r * std::abs(bm.pitch);
            for (int c = 0; c < out.width; ++c) {
                bool bit = (srcRow[c >> 3] & (0x80 >> (c & 7))) != 0;
                out.alpha[static_cast<size_t>(r * out.width + c)] = bit ? 255 : 0;
            }
        }
        return true;
    } else if (bm.pixel_mode == FT_PIXEL_MODE_BGRA) {
        // Color emoji bitmap -> luminance * alpha fallback so emoji never vanish
        for (int r = 0; r < out.height; ++r) {
            const uint8_t* srcRow = bm.buffer + r * std::abs(bm.pitch);
            for (int c = 0; c < out.width; ++c) {
                out.alpha[static_cast<size_t>(r * out.width + c)] = srcRow[c * 4 + 3];
            }
        }
        return true;
    }
    return false;
}

int SkFont::textToGlyphs(const void* text,
                         size_t byteLength,
                         SkTextEncoding encoding,
                         SkGlyphID glyphs[],
                         int maxGlyphCount) const {
    if (!text || byteLength == 0) return 0;
    std::vector<SkUnichar> chars;
    if (encoding == SkTextEncoding::kUTF32) {
        size_t n = byteLength / sizeof(SkUnichar);
        const auto* p = static_cast<const SkUnichar*>(text);
        chars.assign(p, p + n);
    } else if (encoding == SkTextEncoding::kUTF8) {
        const char* p = static_cast<const char*>(text);
        const char* e = p + byteLength;
        while (p < e) chars.push_back(SkUTF::NextUTF8(&p, e));
    } else if (encoding == SkTextEncoding::kGlyphID) {
        int n = static_cast<int>(byteLength / sizeof(SkGlyphID));
        if (glyphs && maxGlyphCount >= n) {
            std::memcpy(glyphs, text, static_cast<size_t>(n) * sizeof(SkGlyphID));
        }
        return n;
    } else {
        // UTF-16
        size_t n16 = byteLength / 2;
        const auto* u16 = static_cast<const uint16_t*>(text);
        for (size_t i = 0; i < n16; ++i) {
            uint32_t c = u16[i];
            if (c >= 0xD800 && c <= 0xDBFF && i + 1 < n16 && u16[i + 1] >= 0xDC00 && u16[i + 1] <= 0xDFFF) {
                c = 0x10000 + (((c - 0xD800) << 10) | (u16[++i] - 0xDC00));
            }
            chars.push_back(static_cast<SkUnichar>(c));
        }
    }
    int total = static_cast<int>(chars.size());
    if (!glyphs || maxGlyphCount < total) return total;
    if (_typeface) {
        _typeface->unicharsToGlyphs(chars.data(), total, glyphs);
    } else {
        std::memset(glyphs, 0, static_cast<size_t>(total) * sizeof(SkGlyphID));
    }
    return total;
}

namespace {

std::string lowerAscii(std::string_view sv) {
    std::string out(sv);
    for (char& c : out) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return out;
}

class SkipFontStyleSet final : public SkFontStyleSet {
public:
    SkipFontStyleSet(std::string familyName, sk_sp<SkData> primaryData, int ttcIndex, std::vector<sk_sp<SkTypeface>> faces)
        : _familyName(std::move(familyName)),
          _primaryData(std::move(primaryData)),
          _ttcIndex(ttcIndex),
          _faces(std::move(faces)) {}

    int count() override { return static_cast<int>(_faces.size()); }

    void getStyle(int index, SkFontStyle* style, SkString* name) override {
        if (index >= 0 && index < static_cast<int>(_faces.size())) {
            if (style) *style = _faces[index]->fontStyle();
            if (name) name->set("Normal");
        }
    }

    sk_sp<SkTypeface> createTypeface(int index) override {
        if (index >= 0 && index < static_cast<int>(_faces.size())) {
            return _faces[index];
        }
        return _faces.empty() ? nullptr : _faces[0];
    }

    sk_sp<SkTypeface> matchStyle(const SkFontStyle& pattern) override {
        std::lock_guard<std::mutex> lk(_mutex);
        for (const auto& f : _faces) {
            if (f->fontStyle() == pattern) return f;
        }
        // Synthesize exact variable-font weight instance on demand!
        if (_primaryData) {
            auto varFace = sk_make_sp<SkTypeface>(_primaryData, _ttcIndex, _familyName, pattern);
            if (varFace->isValid()) {
                _faces.push_back(varFace);
                return varFace;
            }
        }
        // Closest static weight match
        sk_sp<SkTypeface> best = _faces.empty() ? nullptr : _faces[0];
        int bestDist = 999999;
        for (const auto& f : _faces) {
            int d = std::abs(f->fontStyle().weight() - pattern.weight()) +
                    (f->fontStyle().slant() != pattern.slant() ? 150 : 0);
            if (d < bestDist) {
                bestDist = d;
                best = f;
            }
        }
        return best;
    }

private:
    std::mutex _mutex;
    std::string _familyName;
    sk_sp<SkData> _primaryData;
    int _ttcIndex = 0;
    std::vector<sk_sp<SkTypeface>> _faces;
};

struct PreloadedFontBlob {
    sk_sp<SkData> data;
    int ttcIndex;
    std::string canonicalName;
    std::vector<std::string> aliases;
};

std::vector<PreloadedFontBlob>& preloadedFontBlobs() {
    static std::vector<PreloadedFontBlob> s_blobs;
    return s_blobs;
}

static int resolveTtcIndex(const sk_sp<SkData>& data, int ttcIndex) {
    if (ttcIndex >= 0 || !data || data->isEmpty()) return std::max(0, ttcIndex);
    int resolved = 0;
    FT_Library tmpLib = nullptr;
    if (FT_Init_FreeType(&tmpLib) == 0 && tmpLib) {
        FT_Face probe = nullptr;
        if (FT_New_Memory_Face(tmpLib, data->bytes(), static_cast<FT_Long>(data->size()), 0, &probe) == 0 && probe) {
            const FT_Long numFaces = std::min<FT_Long>(probe->num_faces, 32);
            int firstCjk = -1;
            int scCjk = -1;
            for (FT_Long i = 0; i < numFaces; ++i) {
                FT_Face f = (i == 0) ? probe : nullptr;
                if (i > 0) {
                    if (FT_New_Memory_Face(tmpLib, data->bytes(), static_cast<FT_Long>(data->size()), i, &f) != 0) {
                        f = nullptr;
                    }
                }
                if (f) {
                    FT_Select_Charmap(f, FT_ENCODING_UNICODE);
                    if (FT_Get_Char_Index(f, 0x4E2D) != 0) {
                        if (firstCjk < 0) firstCjk = static_cast<int>(i);
                        if (f->family_name && std::strstr(f->family_name, "SC") != nullptr && scCjk < 0) {
                            scCjk = static_cast<int>(i);
                        }
                    }
                    if (i > 0) FT_Done_Face(f);
                }
            }
            FT_Done_Face(probe);
            if (scCjk >= 0) resolved = scCjk;
            else if (firstCjk >= 0) resolved = firstCjk;
        }
        FT_Done_FreeType(tmpLib);
    }
    return resolved;
}

struct SkipWebSystemFamily {
    std::string name;
    bool isTextFont = false;
};
static std::vector<SkipWebSystemFamily>& preloadedWebSystemFamilies() {
    static std::vector<SkipWebSystemFamily> families;
    return families;
}

// The names that text without a font of its own asks for.
static const std::vector<std::string>& textFontAliases() {
    static const std::vector<std::string> aliases = {
        "helvetica", "Helvetica", "system", "sans-serif", "SF Pro", "Arial", ".AppleSystemUIFont"};
    return aliases;
}
static const std::vector<std::string>& cjkFontAliases() {
    static const std::vector<std::string> aliases = {
        "PingFang SC", "Noto Sans CJK", "Noto Sans CJK SC", "Microsoft YaHei"};
    return aliases;
}

class SkipSystemFontMgr final : public SkFontMgr {
public:
    SkipSystemFontMgr() {
        // The first family is the default one.
        for (const auto& family : preloadedWebSystemFamilies()) {
            if (family.isTextFont) addWebSystemFamilyPublic(family.name.c_str(), true);
        }
        for (const auto& b : preloadedFontBlobs()) {
            addMemoryFontData(b.data, b.ttcIndex, b.canonicalName.c_str(), b.aliases);
        }
        for (const auto& family : preloadedWebSystemFamilies()) {
            if (!family.isTextFont) addWebSystemFamilyPublic(family.name.c_str(), false);
        }
        // 1. Primary Latin / Variable UI System Font
#if defined(__ANDROID__)
        addSystemFontFile("/system/fonts/Roboto-Regular.ttf", 0, "Roboto",
                          {"helvetica", "Helvetica", "system", "sans-serif", "SF Pro", "Arial"});
        addSystemFontFile("/system/fonts/Roboto-Medium.ttf", 0, "Roboto", {});
        addSystemFontFile("/system/fonts/Roboto-Bold.ttf", 0, "Roboto", {});
        addSystemFontFile("/system/fonts/RobotoStatic-Regular.ttf", 0, "RobotoStatic", {});
        // 2. Simplified Chinese + CJK + Box-drawing + Geometric Symbols (TTC index 2 = SC, 0 = JP)
        addSystemFontFile("/system/fonts/NotoSansCJK-Regular.ttc", 2, "Noto Sans CJK SC", {"PingFang SC", "Noto Sans CJK"});
        addSystemFontFile("/system/fonts/DroidSansFallback.ttf", 0, "Droid Sans Fallback", {});
        // 3. Math / UI Dingbats / Checkmarks / Arrows / Lightning
        addSystemFontFile("/system/fonts/NotoSansSymbols-Regular-Subsetted.ttf", 0, "Noto Sans Symbols", {});
        addSystemFontFile("/system/fonts/NotoSansSymbols-Regular-Subsetted2.ttf", 0, "Noto Sans Symbols 2", {});
        addSystemFontFile("/system/fonts/DroidSansMono.ttf", 0, "monospace", {"Menlo", "Courier"});
        addSystemFontFile("/system/fonts/NotoColorEmoji.ttf", 0, "Noto Color Emoji", {});
#elif defined(__APPLE__) && TARGET_OS_IPHONE
        addSystemFontFile("/System/Library/Fonts/CoreUI/SFUI.ttf", 0, "Helvetica",
                          {"helvetica", "system", "sans-serif", "Roboto", "SF Pro", ".AppleSystemUIFont"});
        addSystemFontFile("/System/Library/Fonts/Core/SFUI.ttf", 0, "Helvetica",
                          {"helvetica", "system", "sans-serif", "Roboto", "SF Pro", ".AppleSystemUIFont"});
        addSystemFontFile("/System/Library/Fonts/Core/HelveticaNeue.ttc", 0, "HelveticaNeue",
                          {"helvetica", "Helvetica", "system", "sans-serif"});
        addSystemFontFile("/System/Library/Fonts/Core/Helvetica.ttc", 0, "HelveticaFallback", {});
        // Native Apple CoreText PingFang SC (zero memory copy, full iOS 16..26+ CJK & weights!)
        {
            CTFontRef uiBase = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, 16.0, nullptr);
            if (uiBase) {
                CFStringRef sample = CFSTR("中文测试");
                CTFontRef cjkBase = CTFontCreateForString(uiBase, sample, CFRangeMake(0, CFStringGetLength(sample)));
                if (cjkBase) {
                    std::vector<sk_sp<SkTypeface>> faces;
                    auto makeWeighted = [&](int skWeight, const char* pingFangName) {
                        CTFontRef wf = nullptr;
                        if (pingFangName) {
                            CFStringRef nm = CFStringCreateWithCString(nullptr, pingFangName, kCFStringEncodingUTF8);
                            if (nm) {
                                wf = CTFontCreateWithName(nm, 16.0, nullptr);
                                CFRelease(nm);
                            }
                        }
                        if (!wf) wf = static_cast<CTFontRef>(CFRetain(cjkBase));
                        auto tf = SkTypeface::MakeFromCTFont(wf, "PingFang SC", SkFontStyle(skWeight, SkFontStyle::kNormal_Width, SkFontStyle::kUpright_Slant));
                        CFRelease(wf);
                        if (tf && tf->isValid()) faces.push_back(std::move(tf));
                    };
                    makeWeighted(SkFontStyle::kNormal_Weight, "PingFangSC-Regular");
                    makeWeighted(SkFontStyle::kMedium_Weight, "PingFangSC-Medium");
                    makeWeighted(SkFontStyle::kSemiBold_Weight, "PingFangSC-Semibold");
                    makeWeighted(SkFontStyle::kBold_Weight, "PingFangSC-Semibold");
                    if (!faces.empty()) {
                        size_t idx = _families.size();
                        auto set = sk_make_sp<SkipFontStyleSet>("PingFang SC", nullptr, 0, std::move(faces));
                        _families.push_back({"PingFang SC", set});
                        _aliasToIndex["pingfang sc"] = idx;
                        _aliasToIndex["noto sans cjk sc"] = idx;
                        _aliasToIndex["noto sans cjk"] = idx;
                    }
                    CFRelease(cjkBase);
                }
                CFRelease(uiBase);
            }
        }
        addSystemFontFile("/System/Library/Fonts/Core/AppleSymbols.ttf", 0, "Apple Symbols", {});
        // Native Apple CoreText Menlo / Fixed-Pitch Monospace (zero memory copy, full iOS 16..26+ support!)
        {
            std::vector<sk_sp<SkTypeface>> monoFaces;
            auto makeMono = [&](int skWeight, const char* ctName) {
                CTFontRef mf = nullptr;
                if (ctName) {
                    CFStringRef nm = CFStringCreateWithCString(nullptr, ctName, kCFStringEncodingUTF8);
                    if (nm) {
                        mf = CTFontCreateWithName(nm, 16.0, nullptr);
                        CFRelease(nm);
                    }
                }
                if (!mf) {
                    mf = CTFontCreateUIFontForLanguage(kCTFontUIFontUserFixedPitch, 16.0, nullptr);
                }
                if (mf) {
                    auto tf = SkTypeface::MakeFromCTFont(
                        mf, "Menlo",
                        SkFontStyle(skWeight, SkFontStyle::kNormal_Width, SkFontStyle::kUpright_Slant));
                    CFRelease(mf);
                    if (tf && tf->isValid()) monoFaces.push_back(std::move(tf));
                }
            };
            makeMono(SkFontStyle::kNormal_Weight, "Menlo-Regular");
            makeMono(SkFontStyle::kBold_Weight, "Menlo-Bold");
            if (!monoFaces.empty()) {
                size_t idx = _families.size();
                auto set = sk_make_sp<SkipFontStyleSet>("Menlo", nullptr, 0, std::move(monoFaces));
                _families.push_back({"Menlo", set});
                _aliasToIndex["menlo"] = idx;
                _aliasToIndex["menlo-regular"] = idx;
                _aliasToIndex["menlo-bold"] = idx;
                _aliasToIndex["monospace"] = idx;
                _aliasToIndex["sfmono"] = idx;
                _aliasToIndex["sfmono-regular"] = idx;
                _aliasToIndex["sfmono-bold"] = idx;
                _aliasToIndex["courier"] = idx;
                _aliasToIndex["courier new"] = idx;
            } else {
                addSystemFontFile("/System/Library/Fonts/Core/Menlo.ttc", 0, "Menlo", {"monospace"});
            }
        }
#elif defined(__APPLE__)
        addSystemFontFile("/System/Library/Fonts/SFNS.ttf", 0, "Helvetica",
                          {"helvetica", "system", "sans-serif", "Roboto", "SF Pro", ".AppleSystemUIFont"});
        addSystemFontFile("/System/Library/Fonts/Helvetica.ttc", 0, "HelveticaFallback", {});
        addSystemFontFile("/System/Library/Fonts/PingFang.ttc", 2, "PingFang SC", {"Noto Sans CJK SC"});
        addSystemFontFile("/System/Library/Fonts/Supplemental/Arial Unicode.ttf", 0, "Arial Unicode MS", {});
        addSystemFontFile("/System/Library/Fonts/Apple Symbols.ttf", 0, "Apple Symbols", {});
        addSystemFontFile("/System/Library/Fonts/Menlo.ttc", 0, "Menlo", {"monospace"});
#else
        addSystemFontFile("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 0, "Helvetica",
                          {"helvetica", "system", "sans-serif", "Roboto"});
#endif
    }

    int countFamilies() const override {
        return static_cast<int>(_families.size());
    }

    void getFamilyName(int index, SkString* familyName) const override {
        if (index >= 0 && index < static_cast<int>(_families.size()) && familyName) {
            familyName->set(_families[index].name.c_str());
        }
    }

    sk_sp<SkFontStyleSet> createStyleSet(int index) const override {
        if (index >= 0 && index < static_cast<int>(_families.size())) {
            return _families[index].styleSet;
        }
        return nullptr;
    }

    sk_sp<SkFontStyleSet> matchFamily(const char familyName[]) const override {
        if (_families.empty()) return nullptr;
        if (!familyName || !familyName[0]) {
            return _families[0].styleSet;
        }
        auto it = _aliasToIndex.find(lowerAscii(familyName));
        if (it != _aliasToIndex.end()) {
            return _families[it->second].styleSet;
        }
        return nullptr;
    }

    sk_sp<SkTypeface> matchFamilyStyle(const char familyName[], const SkFontStyle& style) const override {
        auto set = matchFamily(familyName);
        if (!set && !_families.empty()) set = _families[0].styleSet;
        return set ? set->matchStyle(style) : nullptr;
    }

    sk_sp<SkTypeface> matchFamilyStyleCharacter(const char /*familyName*/[],
                                                const SkFontStyle& style,
                                                const char* /*bcp47*/[],
                                                int /*bcp47Count*/,
                                                SkUnichar character) const override {
        for (const auto& fam : _families) {
            auto tf = fam.styleSet->matchStyle(style);
            if (tf && tf->unicharToGlyph(character) != 0) {
                return tf;
            }
        }
        return _families.empty() ? nullptr : _families[0].styleSet->matchStyle(style);
    }

    sk_sp<SkTypeface> makeFromData(sk_sp<SkData> data, int ttcIndex) const override {
        return SkTypeface::MakeFromData(std::move(data), ttcIndex);
    }

    sk_sp<SkTypeface> makeFromFile(const char path[], int ttcIndex) const override {
        return SkTypeface::MakeFromFile(path, ttcIndex);
    }

    void addWebSystemFamilyPublic(const char* canonicalName, bool isTextFont) {
        if (!canonicalName || !canonicalName[0]) return;
        std::string key = lowerAscii(canonicalName);
        if (_aliasToIndex.find(key) != _aliasToIndex.end()) return;
        std::vector<sk_sp<SkTypeface>> faces = {
            SkTypeface::MakeWebSystemFont(canonicalName, SkFontStyle(SkFontStyle::kNormal_Weight, SkFontStyle::kNormal_Width, SkFontStyle::kUpright_Slant), isTextFont),
            SkTypeface::MakeWebSystemFont(canonicalName, SkFontStyle(SkFontStyle::kMedium_Weight, SkFontStyle::kNormal_Width, SkFontStyle::kUpright_Slant), isTextFont),
            SkTypeface::MakeWebSystemFont(canonicalName, SkFontStyle(SkFontStyle::kSemiBold_Weight, SkFontStyle::kNormal_Width, SkFontStyle::kUpright_Slant), isTextFont),
            SkTypeface::MakeWebSystemFont(canonicalName, SkFontStyle(SkFontStyle::kBold_Weight, SkFontStyle::kNormal_Width, SkFontStyle::kUpright_Slant), isTextFont),
        };
        size_t idx = _families.size();
        auto set = sk_make_sp<SkipFontStyleSet>(canonicalName, nullptr, 0, std::move(faces));
        _families.push_back({canonicalName, set});
        _aliasToIndex[key] = idx;
        for (const auto& a : isTextFont ? textFontAliases() : cjkFontAliases()) {
            _aliasToIndex[lowerAscii(a.c_str())] = idx;
        }
    }

    void addMemoryFontDataPublic(sk_sp<SkData> data,
                                 int ttcIndex,
                                 const char* canonicalName,
                                 const std::vector<std::string>& aliases) {
        addMemoryFontData(std::move(data), ttcIndex, canonicalName, aliases);
    }

    void addFontFileDynamic(const char* path,
                            int ttcIndex,
                            const char* canonicalName,
                            const std::vector<std::string>& aliases) {
        if (!path || !path[0] || !canonicalName || !canonicalName[0]) return;
        auto data = mmapReadOnlyFile(path);
        if (!data) return;
        const int resolvedIndex = resolveTtcIndex(data, ttcIndex);
        addMemoryFontData(std::move(data), resolvedIndex, canonicalName, aliases);
    }

private:
    struct FamilyEntry {
        std::string name;
        sk_sp<SkipFontStyleSet> styleSet;
    };

    void addMemoryFontData(sk_sp<SkData> data,
                           int ttcIndex,
                           const char* canonicalName,
                           const std::vector<std::string>& aliases) {
        if (!data) return;
        auto tf = SkTypeface::MakeFromData(data, ttcIndex, canonicalName);
        if (!tf) return;
        std::string key = lowerAscii(canonicalName);
        if (_aliasToIndex.find(key) != _aliasToIndex.end()) {
            return;
        }
        size_t idx = _families.size();
        auto set = sk_make_sp<SkipFontStyleSet>(canonicalName, data, ttcIndex, std::vector<sk_sp<SkTypeface>>{tf});
        _families.push_back({canonicalName, set});
        _aliasToIndex[key] = idx;
        for (const auto& a : aliases) {
            _aliasToIndex[lowerAscii(a.c_str())] = idx;
        }
    }

    void addSystemFontFile(const char* path,
                           int ttcIndex,
                           const char* canonicalName,
                           std::initializer_list<const char*> aliases) {
        auto data = mmapReadOnlyFile(path);
        if (!data) return;
        auto tf = SkTypeface::MakeFromData(data, ttcIndex, canonicalName);
        if (!tf) return;

        std::string key = lowerAscii(canonicalName);
        auto it = _aliasToIndex.find(key);
        if (it != _aliasToIndex.end()) {
            // Add extra static face to existing family
            return;
        }
        size_t idx = _families.size();
        auto set = sk_make_sp<SkipFontStyleSet>(canonicalName, data, ttcIndex, std::vector<sk_sp<SkTypeface>>{tf});
        _families.push_back({canonicalName, set});
        _aliasToIndex[key] = idx;
        for (const char* a : aliases) {
            _aliasToIndex[lowerAscii(a)] = idx;
        }
    }

    std::vector<FamilyEntry> _families;
    std::map<std::string, size_t> _aliasToIndex;
};

} // namespace

static SkipSystemFontMgr* g_liveFontMgr = nullptr;

sk_sp<SkFontMgr> SkFontMgr::MakeSkipSystemFontMgr() {
    auto mgr = sk_make_sp<SkipSystemFontMgr>();
    g_liveFontMgr = mgr.get();
    return mgr;
}

extern "C" void skip_register_font_file(const char* path,
                                        int ttcIndex,
                                        const char* canonicalName) {
    if (!path || !path[0] || !canonicalName || !canonicalName[0]) return;
    std::vector<std::string> aliases;
    if (preloadedFontBlobs().empty() && g_liveFontMgr == nullptr) {
        aliases = {"helvetica", "Helvetica", "system", "sans-serif", "SF Pro", "Arial", ".AppleSystemUIFont"};
    } else if (std::strstr(canonicalName, "CJK") != nullptr || std::strstr(canonicalName, "SC") != nullptr) {
        aliases = {"PingFang SC", "Noto Sans CJK", "Noto Sans CJK SC"};
    }
    if (g_liveFontMgr) {
        g_liveFontMgr->addFontFileDynamic(path, ttcIndex, canonicalName, aliases);
    } else {
        auto data = mmapReadOnlyFile(path);
        if (data) {
            const int resolvedIndex = resolveTtcIndex(data, ttcIndex);
            preloadedFontBlobs().push_back({std::move(data), resolvedIndex, canonicalName, std::move(aliases)});
        }
    }
}

extern "C" void skip_register_web_system_font(const char* canonicalName, bool isTextFont) {
    if (!canonicalName || !canonicalName[0]) return;
    if (g_liveFontMgr) {
        g_liveFontMgr->addWebSystemFamilyPublic(canonicalName, isTextFont);
    } else {
        preloadedWebSystemFamilies().push_back({canonicalName, isTextFont});
    }
}

extern "C" void skip_register_memory_font(const uint8_t* bytes,
                                          size_t length,
                                          int ttcIndex,
                                          const char* canonicalName) {
    if (!bytes || length == 0 || !canonicalName) return;
    auto copy = SkData::MakeWithCopy(bytes, length);
    std::vector<std::string> aliases;
    if (preloadedFontBlobs().empty() && preloadedWebSystemFamilies().empty() && g_liveFontMgr == nullptr) {
        // The first registered font is the one that text is written in.
        aliases = textFontAliases();
    } else if (std::strstr(canonicalName, "CJK") != nullptr || std::strstr(canonicalName, "SC") != nullptr) {
        aliases = {"PingFang SC", "Noto Sans CJK", "Noto Sans CJK SC"};
    }
    if (g_liveFontMgr) {
        g_liveFontMgr->addMemoryFontDataPublic(std::move(copy), std::max(0, ttcIndex), canonicalName, aliases);
    } else {
        preloadedFontBlobs().push_back({
            std::move(copy),
            std::max(0, ttcIndex),
            canonicalName,
            std::move(aliases),
        });
    }
}
