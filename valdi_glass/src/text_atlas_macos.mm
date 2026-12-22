#include "valdi_glass/text_atlas.hpp"

#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <sstream>
#include <vector>

namespace valdi_glass {

TextAtlas::TextAtlas()
    : pixels_(size_t(kAtlasSize) * kAtlasSize, 0),
      color_pixels_(size_t(kColorAtlasSize) * kColorAtlasSize * 4, 0) {}
TextAtlas::~TextAtlas() = default;

void TextAtlas::begin_frame() {
    if (cursor_y_ > (kAtlasSize * 82) / 100) {
        std::fill(pixels_.begin(), pixels_.end(), 0);
        for (auto it = cache_.begin(); it != cache_.end(); ) {
            if (!it->second.is_color) it = cache_.erase(it);
            else ++it;
        }
        cursor_x_ = 2;
        cursor_y_ = 2;
        row_h_ = 0;
        mark_full_reset();
    }
    if (color_cy_ > (kColorAtlasSize * 82) / 100) {
        std::fill(color_pixels_.begin(), color_pixels_.end(), 0);
        for (auto it = cache_.begin(); it != cache_.end(); ) {
            if (it->second.is_color) it = cache_.erase(it);
            else ++it;
        }
        color_cx_ = 2;
        color_cy_ = 2;
        color_row_h_ = 0;
        color_dirty_ = true;
        ++reset_epoch_;
    }
}

bool TextAtlas::allocate_color_rect(uint32_t w, uint32_t h, uint16_t& out_x, uint16_t& out_y) {
    uint32_t pad_w = w + 2;
    uint32_t pad_h = h + 2;
    if (pad_w > kColorAtlasSize - 4 || pad_h > kColorAtlasSize - 4) return false;
    if (color_cx_ + pad_w > kColorAtlasSize - 2) {
        color_cx_ = 2;
        color_cy_ += color_row_h_ + 2;
        color_row_h_ = 0;
    }
    if (color_cy_ + pad_h > kColorAtlasSize - 2) return false;
    out_x = static_cast<uint16_t>(color_cx_);
    out_y = static_cast<uint16_t>(color_cy_);
    color_cx_ += pad_w;
    color_row_h_ = std::max(color_row_h_, pad_h);
    return true;
}

bool TextAtlas::allocate_rect(uint32_t w, uint32_t h, uint16_t& out_x, uint16_t& out_y) {
    uint32_t pad_w = w + 2;
    uint32_t pad_h = h + 2;
    if (pad_w > kAtlasSize - 4 || pad_h > kAtlasSize - 4) return false;
    if (cursor_x_ + pad_w > kAtlasSize - 2) {
        cursor_x_ = 2;
        cursor_y_ += row_h_ + 2;
        row_h_ = 0;
    }
    if (cursor_y_ + pad_h > kAtlasSize - 2) {
        return false;
    }
    out_x = static_cast<uint16_t>(cursor_x_);
    out_y = static_cast<uint16_t>(cursor_y_);
    cursor_x_ += pad_w;
    row_h_ = std::max(row_h_, pad_h);
    mark_dirty_rows(out_y, pad_h);
    return true;
}

static NSFontWeight map_weight(int w) {
    if (w >= 700) return NSFontWeightBold;
    if (w >= 600) return NSFontWeightSemibold;
    if (w >= 500) return NSFontWeightMedium;
    if (w <= 300) return NSFontWeightLight;
    return NSFontWeightRegular;
}

// Per-glyph 4-phase horizontal subpixel rasterizer (GPUI / RenderBox style):
// Caches individual (CTFontRef, CGGlyph, px_size, phase) in 2048x2048 R8 atlas -> 10-50x less VRAM!
const GlyphEntry* TextAtlas::rasterize_run_os(const std::string& /*key*/,
                                              const std::string& /*text*/,
                                              const TextStyle& /*style*/,
                                              float /*scale_factor*/) {
    return nullptr;
}

void TextAtlas::draw_svg_icon(GlassScene& scene,
                              const std::string& svg_data_uri,
                              Rect box,
                              Vec4 tint,
                              float scale_factor,
                              uint32_t clip_id) {
    if (svg_data_uri.empty() || box.w <= 0.5f || box.h <= 0.5f) return;
    const std::string prefix = "data:image/svg+xml";
    if (svg_data_uri.compare(0, prefix.size(), prefix) != 0) return;

    const float scale = std::max(scale_factor, 1.0f);
    const uint32_t px_w = std::max(4u, static_cast<uint32_t>(std::ceil(box.w * scale)));
    const uint32_t px_h = std::max(4u, static_cast<uint32_t>(std::ceil(box.h * scale)));

    uint64_t h = 14695981039346656037ULL;
    for (unsigned char c : svg_data_uri) { h ^= c; h *= 1099511628211ULL; }
    char kbuf[64];
    std::snprintf(kbuf, sizeof(kbuf), "SVG:%llx:%u:%u", static_cast<unsigned long long>(h), px_w, px_h);
    std::string key(kbuf);

    const GlyphEntry* entry = nullptr;
    auto it = cache_.find(key);
    if (it != cache_.end()) {
        entry = &it->second;
    } else {
        @autoreleasepool {
            auto comma = svg_data_uri.find(',');
            if (comma == std::string::npos) return;
            std::string header = svg_data_uri.substr(0, comma);
            std::string payload = svg_data_uri.substr(comma + 1);
            NSData* svg_data = nil;
            if (header.find(";base64") != std::string::npos) {
                NSString* b64 = [NSString stringWithUTF8String:payload.c_str()];
                svg_data = [[NSData alloc] initWithBase64EncodedString:b64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
            } else {
                NSString* enc = [NSString stringWithUTF8String:payload.c_str()];
                NSString* dec = [enc stringByRemovingPercentEncoding] ?: enc;
                svg_data = [dec dataUsingEncoding:NSUTF8StringEncoding];
            }
            if (!svg_data) return;
            NSImage* img = [[NSImage alloc] initWithData:svg_data];
            if (!img) return;

            uint16_t ax = 0, ay = 0;
            if (!allocate_rect(px_w, px_h, ax, ay)) return;

            // Render SVG into RGBA bitmap, extract alpha channel into R8 atlas (for arbitrary GPU tinting!)
            std::vector<uint8_t> rgba(size_t(px_w) * px_h * 4, 0);
            CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CGContextRef ctx = CGBitmapContextCreate(
                rgba.data(), px_w, px_h, 8, px_w * 4, srgb,
                static_cast<uint32_t>(kCGImageAlphaPremultipliedLast) | static_cast<uint32_t>(kCGBitmapByteOrder32Big));
            CGColorSpaceRelease(srgb);
            if (!ctx) return;

            NSGraphicsContext* ns_ctx = [NSGraphicsContext graphicsContextWithCGContext:ctx flipped:NO];
            [NSGraphicsContext saveGraphicsState];
            [NSGraphicsContext setCurrentContext:ns_ctx];
            [img drawInRect:NSMakeRect(0, 0, px_w, px_h) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
            [NSGraphicsContext restoreGraphicsState];
            CGContextRelease(ctx);

            for (uint32_t row = 0; row < px_h; ++row) {
                uint8_t* dst = &pixels_[size_t(ay + row) * kAtlasSize + ax];
                const uint8_t* src = &rgba[size_t(row) * px_w * 4];
                for (uint32_t col = 0; col < px_w; ++col) {
                    dst[col] = src[col * 4 + 3]; // Alpha mask -> tinted on GPU by style color!
                }
            }
            dirty_ = true;

            GlyphEntry ne{};
            ne.atlas_x = ax;
            ne.atlas_y = ay;
            ne.width = static_cast<uint16_t>(px_w);
            ne.height = static_cast<uint16_t>(px_h);
            auto [ins, _] = cache_.emplace(key, ne);
            entry = &ins->second;
        }
    }

    if (entry && entry->width > 0 && entry->height > 0) {
        const float inv = 1.0f / static_cast<float>(kAtlasSize);
        MonoSpriteInstance sp{};
        sp.x = box.x;
        sp.y = box.y;
        sp.w = box.w;
        sp.h = box.h;
        sp.u0 = static_cast<float>(entry->atlas_x) * inv;
        sp.v0 = static_cast<float>(entry->atlas_y) * inv;
        sp.u1 = static_cast<float>(entry->atlas_x + entry->width) * inv;
        sp.v1 = static_cast<float>(entry->atlas_y + entry->height) * inv;
        sp.color_r = tint.r;
        sp.color_g = tint.g;
        sp.color_b = tint.b;
        sp.color_a = tint.a;
        sp.clip_id = clip_id;
        scene.push_mono_sprite(sp);
    }
}

void TextAtlas::draw_text(GlassScene& scene,
                          const std::string& text,
                          Rect box,
                          const TextStyle& style,
                          float scale_factor,
                          uint32_t clip_id) {
    if (text.empty()) return;
    const float scale = std::max(scale_factor, 1.0f);
    const float inv_scale = 1.0f / scale;
    const float inv_atlas = 1.0f / static_cast<float>(kAtlasSize);

    @autoreleasepool {
        NSString* ns_str = [NSString stringWithUTF8String:text.c_str()];
        if (!ns_str || ns_str.length == 0) return;

        NSFont* base_font = [NSFont systemFontOfSize:style.font_size weight:map_weight(style.font_weight)];
        NSDictionary* attrs = @{
            (__bridge NSString*)kCTFontAttributeName: base_font,
            (__bridge NSString*)kCTForegroundColorAttributeName: (__bridge id)[NSColor whiteColor].CGColor,
        };
        NSAttributedString* attr_str = [[NSAttributedString alloc] initWithString:ns_str attributes:attrs];

        // Build list of CTLineRefs: multiline CTFramesetter wrap when number_of_lines != 1,
        // or single-line with native Apple "…" truncation when number_of_lines == 1!
        std::vector<CTLineRef> lines_to_draw;
        std::vector<CTLineRef> owned_lines;
        CTFrameRef owned_frame = nullptr;

        if (style.number_of_lines == 1) {
            CTLineRef raw_line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attr_str);
            if (!raw_line) return;
            double raw_w = CTLineGetTypographicBounds(raw_line, nullptr, nullptr, nullptr);
            if (box.w > 16.0f && raw_w > box.w + 1.5) {
                NSAttributedString* ell_str = [[NSAttributedString alloc] initWithString:@"…" attributes:attrs];
                CTLineRef ell_line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)ell_str);
                CTLineRef trunc = CTLineCreateTruncatedLine(raw_line, box.w, kCTLineTruncationEnd, ell_line);
                if (ell_line) CFRelease(ell_line);
                if (trunc) {
                    CFRelease(raw_line);
                    owned_lines.push_back(trunc);
                    lines_to_draw.push_back(trunc);
                } else {
                    owned_lines.push_back(raw_line);
                    lines_to_draw.push_back(raw_line);
                }
            } else {
                owned_lines.push_back(raw_line);
                lines_to_draw.push_back(raw_line);
            }
        } else {
            CTFramesetterRef fs = CTFramesetterCreateWithAttributedString((__bridge CFAttributedStringRef)attr_str);
            if (!fs) return;
            CGFloat wrap_w = (box.w > 10.0f) ? box.w : 10000.0;
            CGPathRef path = CGPathCreateWithRect(CGRectMake(0, 0, wrap_w, 10000.0), nullptr);
            owned_frame = CTFramesetterCreateFrame(fs, CFRangeMake(0, 0), path, nullptr);
            CGPathRelease(path);
            CFRelease(fs);
            if (!owned_frame) return;
            CFArrayRef flines = CTFrameGetLines(owned_frame);
            CFIndex cnt = CFArrayGetCount(flines);
            if (style.number_of_lines > 1 && cnt > style.number_of_lines) cnt = style.number_of_lines;
            for (CFIndex i = 0; i < cnt; ++i) {
                lines_to_draw.push_back((CTLineRef)CFArrayGetValueAtIndex(flines, i));
            }
        }

        if (lines_to_draw.empty()) {
            if (owned_frame) CFRelease(owned_frame);
            return;
        }

        // Compute total block height to vertically center single or multiline block cleanly in `box`
        const float line_step = std::ceil(style.font_size * 1.32f);
        CGFloat first_ascent = 0, first_descent = 0, first_leading = 0;
        CTLineGetTypographicBounds(lines_to_draw[0], &first_ascent, &first_descent, &first_leading);
        float block_h = (lines_to_draw.size() == 1)
                            ? static_cast<float>(first_ascent + first_descent)
                            : static_cast<float>(lines_to_draw.size()) * line_step;
        float block_top_y = box.y + (box.h - block_h) * 0.5f;

        for (size_t li = 0; li < lines_to_draw.size(); ++li) {
            CTLineRef line = lines_to_draw[li];
            CGFloat ascent = 0, descent = 0, leading = 0;
            double line_w = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);

            float origin_x = box.x;
            if (style.align == 1) {
                origin_x = box.x + (box.w - static_cast<float>(line_w)) * 0.5f;
            } else if (style.align == 2) {
                origin_x = box.x + (box.w - static_cast<float>(line_w));
            }
            float baseline_y = std::round((block_top_y + static_cast<float>(li) * line_step + static_cast<float>(ascent)) * scale) * inv_scale;
            if (lines_to_draw.size() == 1 && ns_str.length == 1 && box.w <= 32.0f && box.h <= 32.0f) {
                CGRect ink = CTLineGetImageBounds(line, nullptr);
                if (ink.size.width > 0.5 && ink.size.height > 0.5) {
                    origin_x = box.x + (box.w - static_cast<float>(ink.size.width)) * 0.5f - static_cast<float>(ink.origin.x);
                    baseline_y = std::round((box.y + (box.h + static_cast<float>(ink.size.height)) * 0.5f + static_cast<float>(ink.origin.y)) * scale) * inv_scale;
                }
            }

            CFArrayRef runs = CTLineGetGlyphRuns(line);
            CFIndex run_count = CFArrayGetCount(runs);

            for (CFIndex r = 0; r < run_count; ++r) {
                CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, r);
                CFIndex gcount = CTRunGetGlyphCount(run);
                if (gcount <= 0) continue;

                CFDictionaryRef run_attrs = CTRunGetAttributes(run);
                CTFontRef run_font = (CTFontRef)CFDictionaryGetValue(run_attrs, kCTFontAttributeName);
                if (!run_font) run_font = (__bridge CTFontRef)base_font;

                std::vector<CGGlyph> glyphs(static_cast<size_t>(gcount));
                std::vector<CGPoint> positions(static_cast<size_t>(gcount));
                CTRunGetGlyphs(run, CFRangeMake(0, gcount), glyphs.data());
                CTRunGetPositions(run, CFRangeMake(0, gcount), positions.data());

                uint64_t font_hash = static_cast<uint64_t>(CFHash(run_font));
                int font_px_key = static_cast<int>(std::round(CTFontGetSize(run_font) * scale * 10.0));
                const bool is_color_font = (CTFontGetSymbolicTraits(run_font) & kCTFontTraitColorGlyphs) != 0;

                for (CFIndex i = 0; i < gcount; ++i) {
                    CGGlyph gid = glyphs[static_cast<size_t>(i)];
                    float gx_pts = origin_x + static_cast<float>(positions[static_cast<size_t>(i)].x);
                    float gy_pts = baseline_y - static_cast<float>(positions[static_cast<size_t>(i)].y);

                    float gx_px = gx_pts * scale;
                    float floor_gx_px = std::floor(gx_px);
                    int phase = is_color_font ? 0 : std::clamp(static_cast<int>(std::floor((gx_px - floor_gx_px) * 4.0f)), 0, 3);

                    char key_buf[64];
                    std::snprintf(key_buf, sizeof(key_buf), "%c:%llx:%u:%d:%d",
                                  is_color_font ? 'C' : 'M',
                                  static_cast<unsigned long long>(font_hash),
                                  static_cast<unsigned int>(gid), font_px_key, phase);
                    std::string gkey(key_buf);

                    const GlyphEntry* entry = nullptr;
                    auto it = cache_.find(gkey);
                    if (it != cache_.end()) {
                        entry = &it->second;
                    } else {
                        CGRect bbox = CTFontGetBoundingRectsForGlyphs(run_font, kCTFontOrientationDefault, &gid, nullptr, 1);
                        GlyphEntry ne{};
                        ne.is_color = is_color_font;
                        if (bbox.size.width > 0.01 && bbox.size.height > 0.01) {
                            int min_x = static_cast<int>(std::floor(bbox.origin.x * scale)) - 1;
                            int min_y = static_cast<int>(std::floor(bbox.origin.y * scale)) - 1;
                            int max_x = static_cast<int>(std::ceil((bbox.origin.x + bbox.size.width) * scale)) + 2;
                            int max_y = static_cast<int>(std::ceil((bbox.origin.y + bbox.size.height) * scale)) + 1;
                            uint32_t px_w = static_cast<uint32_t>(std::max(1, max_x - min_x));
                            uint32_t px_h = static_cast<uint32_t>(std::max(1, max_y - min_y));

                            uint16_t ax = 0, ay = 0;
                            bool alloc_ok = is_color_font
                                                ? allocate_color_rect(px_w, px_h, ax, ay)
                                                : allocate_rect(px_w, px_h, ax, ay);
                            if (alloc_ok) {
                                if (is_color_font) {
                                    std::vector<uint8_t> tmp(size_t(px_w) * px_h * 4, 0);
                                    CGColorSpaceRef srgb_cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
                                    CGContextRef ctx = CGBitmapContextCreate(
                                        tmp.data(), px_w, px_h, 8, px_w * 4, srgb_cs,
                                        static_cast<uint32_t>(kCGImageAlphaPremultipliedLast) | static_cast<uint32_t>(kCGBitmapByteOrder32Big));
                                    CGColorSpaceRelease(srgb_cs);
                                    if (ctx) {
                                        CGContextSetAllowsAntialiasing(ctx, true);
                                        CGContextSetShouldAntialias(ctx, true);
                                        CGContextScaleCTM(ctx, scale, scale);
                                        CGPoint draw_pt = CGPointMake((-min_x) * inv_scale, (-min_y) * inv_scale);
                                        CTFontDrawGlyphs(run_font, &gid, &draw_pt, 1, ctx);
                                        CGContextRelease(ctx);
                                        for (uint32_t row = 0; row < px_h; ++row) {
                                            std::memcpy(&color_pixels_[(size_t(ay + row) * kColorAtlasSize + ax) * 4],
                                                        &tmp[size_t(row) * px_w * 4], px_w * 4);
                                        }
                                        color_dirty_ = true;
                                        has_color_glyphs_ = true;
                                        ne.atlas_x = ax; ne.atlas_y = ay;
                                        ne.width = static_cast<uint16_t>(px_w);
                                        ne.height = static_cast<uint16_t>(px_h);
                                        ne.bearing_x = static_cast<float>(min_x);
                                        ne.bearing_y = static_cast<float>(max_y);
                                    }
                                } else {
                                    std::vector<uint8_t> tmp(size_t(px_w) * px_h, 0);
                                    CGColorSpaceRef gray_cs = CGColorSpaceCreateDeviceGray();
                                    CGContextRef ctx = CGBitmapContextCreate(tmp.data(), px_w, px_h, 8, px_w, gray_cs, kCGImageAlphaNone);
                                    CGColorSpaceRelease(gray_cs);
                                    if (ctx) {
                                        CGContextSetAllowsAntialiasing(ctx, true);
                                        CGContextSetShouldAntialias(ctx, true);
                                        CGContextSetAllowsFontSmoothing(ctx, true);
                                        CGContextSetShouldSmoothFonts(ctx, true);
                                        CGContextSetAllowsFontSubpixelPositioning(ctx, true);
                                        CGContextSetShouldSubpixelPositionFonts(ctx, true);
                                        CGContextScaleCTM(ctx, scale, scale);
                                        CGContextSetGrayFillColor(ctx, 1.0, 1.0);
                                        float subpx_pts = (static_cast<float>(phase) * 0.25f) * inv_scale;
                                        CGPoint draw_pt = CGPointMake((-min_x) * inv_scale + subpx_pts, (-min_y) * inv_scale);
                                        CTFontDrawGlyphs(run_font, &gid, &draw_pt, 1, ctx);
                                        CGContextRelease(ctx);
                                        for (uint32_t row = 0; row < px_h; ++row) {
                                            std::memcpy(&pixels_[size_t(ay + row) * kAtlasSize + ax], &tmp[size_t(row) * px_w], px_w);
                                        }
                                        dirty_ = true;
                                        ne.atlas_x = ax; ne.atlas_y = ay;
                                        ne.width = static_cast<uint16_t>(px_w);
                                        ne.height = static_cast<uint16_t>(px_h);
                                        ne.bearing_x = static_cast<float>(min_x);
                                        ne.bearing_y = static_cast<float>(max_y);
                                    }
                                }
                            }
                        }
                        auto [ins_it, _] = cache_.emplace(gkey, ne);
                        entry = &ins_it->second;
                    }

                    if (entry && entry->width > 0 && entry->height > 0) {
                        if (entry->is_color) {
                            const float inv_col = 1.0f / static_cast<float>(kColorAtlasSize);
                            PolySpriteInstance ps{};
                            ps.x = (floor_gx_px + entry->bearing_x) * inv_scale;
                            ps.y = gy_pts - entry->bearing_y * inv_scale;
                            ps.w = static_cast<float>(entry->width) * inv_scale;
                            ps.h = static_cast<float>(entry->height) * inv_scale;
                            ps.u0 = static_cast<float>(entry->atlas_x) * inv_col;
                            ps.v0 = static_cast<float>(entry->atlas_y) * inv_col;
                            ps.u1 = static_cast<float>(entry->atlas_x + entry->width) * inv_col;
                            ps.v1 = static_cast<float>(entry->atlas_y + entry->height) * inv_col;
                            ps.opacity = style.color.a;
                            ps.radius = 0.0f;
                            ps.squircle_n = 2.0f;
                            ps.clip_id = clip_id;
                            scene.push_poly_sprite(ps);
                        } else {
                            MonoSpriteInstance sp{};
                            sp.x = (floor_gx_px + entry->bearing_x) * inv_scale;
                            sp.y = gy_pts - entry->bearing_y * inv_scale;
                            sp.w = static_cast<float>(entry->width) * inv_scale;
                            sp.h = static_cast<float>(entry->height) * inv_scale;
                            sp.u0 = static_cast<float>(entry->atlas_x) * inv_atlas;
                            sp.v0 = static_cast<float>(entry->atlas_y) * inv_atlas;
                            sp.u1 = static_cast<float>(entry->atlas_x + entry->width) * inv_atlas;
                            sp.v1 = static_cast<float>(entry->atlas_y + entry->height) * inv_atlas;
                            sp.color_r = style.color.r;
                            sp.color_g = style.color.g;
                            sp.color_b = style.color.b;
                            sp.color_a = style.color.a;
                            sp.clip_id = clip_id;
                            scene.push_mono_sprite(sp);
                        }
                    }
                }
            }
        }

        for (CTLineRef l : owned_lines) CFRelease(l);
        if (owned_frame) CFRelease(owned_frame);
    }
}

} // namespace valdi_glass
