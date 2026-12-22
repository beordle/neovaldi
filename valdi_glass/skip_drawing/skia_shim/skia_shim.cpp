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

bool SkImage::scalePixels(const SkPixmap& dst, const SkSamplingOptions& /*sampling*/) const {
    if (!_pixels || !dst.writable_addr() || dst.width() <= 0 || dst.height() <= 0) return false;
    if (_info.width() <= 0 || _info.height() <= 0) return false;
    int srcW = _info.width(), srcH = _info.height();
    int dstW = dst.width(), dstH = dst.height();
    int bpp = _info.bytesPerPixel();
    if (bpp != 4 || dst.info().bytesPerPixel() != 4) {
        return readPixels(dst.info(), dst.writable_addr(), dst.rowBytes(), 0, 0);
    }
    const uint8_t* srcBuf = _pixels->bytes();
    auto* dstBuf = static_cast<uint8_t*>(dst.writable_addr());
    for (int dy = 0; dy < dstH; ++dy) {
        int sy = std::clamp((dy * srcH) / dstH, 0, srcH - 1);
        const uint8_t* srow = srcBuf + static_cast<size_t>(sy) * _rowBytes;
        uint8_t* drow = dstBuf + static_cast<size_t>(dy) * dst.rowBytes();
        for (int dx = 0; dx < dstW; ++dx) {
            int sx = std::clamp((dx * srcW) / dstW, 0, srcW - 1);
            std::memcpy(drow + dx * 4, srow + sx * 4, 4);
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
struct SkipFtFaceImpl {
    std::mutex mutex;
    FT_Library lib = nullptr;
    FT_Face face = nullptr;
    int lastPixelSizeQ6 = -1;
    bool isVarFont = false;
    int appliedWeight = 400;

    ~SkipFtFaceImpl() {
        if (face) FT_Done_Face(face);
        if (lib) FT_Done_FreeType(lib);
    }

    void ensurePixelSizeLocked(SkScalar size) {
        int q6 = std::max(64, static_cast<int>(std::round(size * 64.0f)));
        if (q6 != lastPixelSizeQ6 && face) {
            FT_Set_Char_Size(face, 0, q6, 72, 72);
            lastPixelSizeQ6 = q6;
        }
    }
};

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

SkTypeface::SkTypeface(sk_sp<SkData> fontData, int ttcIndex, std::string familyName, SkFontStyle style)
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
                // Apply variable-font 'wght' axis if supported (e.g. Android Roboto-Regular.ttf / macOS SFNS.ttf!)
                if (FT_HAS_MULTIPLE_MASTERS(_ft->face)) {
                    FT_MM_Var* mmvar = nullptr;
                    if (FT_Get_MM_Var(_ft->face, &mmvar) == 0 && mmvar != nullptr) {
                        constexpr FT_ULong kWghtTag = FT_MAKE_TAG('w', 'g', 'h', 't');
                        std::vector<FT_Fixed> coords(mmvar->num_axis);
                        for (FT_UInt a = 0; a < mmvar->num_axis; ++a) {
                            coords[a] = mmvar->axis[a].def;
                            if (mmvar->axis[a].tag == kWghtTag) {
                                _ft->isVarFont = true;
                                FT_Fixed req = static_cast<FT_Fixed>(style.weight()) << 16;
                                coords[a] = std::clamp(req, mmvar->axis[a].minimum, mmvar->axis[a].maximum);
                                _ft->appliedWeight = style.weight();
                            }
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
    return _ft && _ft->face != nullptr;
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
    if (!_ft || !_ft->face) return 1000;
    std::lock_guard<std::mutex> lk(_ft->mutex);
    return _ft->face->units_per_EM > 0 ? static_cast<int>(_ft->face->units_per_EM) : 1000;
}

sk_sp<SkData> SkTypeface::copyTableData(SkFontTableTag tag) const {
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
    if (!_ft || !_ft->isVarFont) return 0;
    if (coordinates && coordinateCount >= 1) {
        constexpr uint32_t kWghtTag = (uint32_t('w') << 24) | (uint32_t('g') << 16) | (uint32_t('h') << 8) | uint32_t('t');
        coordinates[0].axis = kWghtTag;
        coordinates[0].value = static_cast<float>(_ft->appliedWeight);
    }
    return 1;
}

SkGlyphID SkTypeface::unicharToGlyph(SkUnichar uni) const {
    if (!_ft || !_ft->face || uni < 0) return 0;
    std::lock_guard<std::mutex> lk(_ft->mutex);
    return static_cast<SkGlyphID>(FT_Get_Char_Index(_ft->face, static_cast<FT_ULong>(uni)));
}

void SkTypeface::unicharsToGlyphs(const SkUnichar uni[], int count, SkGlyphID glyphs[]) const {
    if (!glyphs || count <= 0) return;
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

bool SkTypeface::rasterizeGlyph(SkGlyphID glyphId, SkScalar pixelSize, SkipRasterizedGlyph& out) const {
    out = SkipRasterizedGlyph{};
    if (!_ft || !_ft->face || glyphId == 0 || pixelSize <= 0.5f) return false;
    std::lock_guard<std::mutex> lk(_ft->mutex);
    _ft->ensurePixelSizeLocked(pixelSize);
    if (FT_Load_Glyph(_ft->face, glyphId, FT_LOAD_RENDER | FT_LOAD_TARGET_NORMAL) != 0) {
        return false;
    }
    const FT_GlyphSlot slot = _ft->face->glyph;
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

class SkipSystemFontMgr final : public SkFontMgr {
public:
    SkipSystemFontMgr() {
        for (const auto& b : preloadedFontBlobs()) {
            addMemoryFontData(b.data, b.ttcIndex, b.canonicalName.c_str(), b.aliases);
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

sk_sp<SkFontMgr> SkFontMgr::MakeSkipSystemFontMgr() {
    return sk_make_sp<SkipSystemFontMgr>();
}

extern "C" void skip_register_memory_font(const uint8_t* bytes,
                                          size_t length,
                                          int ttcIndex,
                                          const char* canonicalName) {
    if (!bytes || length == 0 || !canonicalName) return;
    auto copy = SkData::MakeWithCopy(bytes, length);
    std::vector<std::string> aliases;
    if (preloadedFontBlobs().empty()) {
        // First registered font becomes the default system UI Latin family
        aliases = {"helvetica", "Helvetica", "system", "sans-serif", "SF Pro", "Arial", ".AppleSystemUIFont"};
    } else if (std::strstr(canonicalName, "CJK") != nullptr || std::strstr(canonicalName, "SC") != nullptr) {
        aliases = {"PingFang SC", "Noto Sans CJK"};
    }
    preloadedFontBlobs().push_back({
        std::move(copy),
        ttcIndex,
        canonicalName,
        std::move(aliases),
    });
}
