// Renders fixed GlassScenes through the native renderer (glass_renderer.cpp + rhi_vulkan.cpp) on a
// software Vulkan device, off screen, and writes one PNG and one line of statistics per frame.
//
// A sequence is rendered by ONE renderer, frame after frame, so that what the renderer keeps
// between frames (the background pyramid, the content and overlay targets, the damage areas, the
// JFA field) is exercised; each later frame is also rendered by a fresh renderer and the two are
// compared, which is the acceptance rule of PLAN.md A4 stage 4 ("frame N reached through damage
// equals frame N drawn from nothing").
//
// See README.md beside this file for how to build and run it.

#include "valdi_glass/frame_plan.hpp"
#include "valdi_glass/renderer.hpp"
#include "valdi_glass/scene.hpp"
#include "valdi_glass/text_atlas.hpp"

#include <filesystem>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <functional>
#include <map>
#include <memory>
#include <sstream>
#include <string>
#include <vector>

using namespace valdi_glass;

namespace {

// ---------------------------------------------------------------------------------------------
// Images
// ---------------------------------------------------------------------------------------------

struct Image {
    uint32_t w = 0, h = 0;
    std::vector<uint8_t> rgb;
    bool ok() const { return w > 0 && h > 0 && rgb.size() == size_t(w) * h * 3; }
    const uint8_t* at(uint32_t x, uint32_t y) const { return &rgb[(size_t(y) * w + x) * 3]; }
};

// The Vulkan backend's write_bgra_png writes a binary PPM to "<path>.ppm" (it has no PNG encoder).
Image read_ppm(const std::string& path) {
    Image img;
    std::ifstream f(path, std::ios::binary);
    if (!f) return img;
    std::string magic;
    uint32_t maxv = 0;
    f >> magic >> img.w >> img.h >> maxv;
    f.get();
    if (magic != "P6" || maxv != 255) return {};
    img.rgb.resize(size_t(img.w) * img.h * 3);
    f.read(reinterpret_cast<char*>(img.rgb.data()), static_cast<std::streamsize>(img.rgb.size()));
    if (!f) return {};
    return img;
}

uint32_t crc32_of(const uint8_t* p, size_t n, uint32_t crc = 0) {
    static uint32_t table[256];
    static bool init = false;
    if (!init) {
        for (uint32_t i = 0; i < 256; ++i) {
            uint32_t c = i;
            for (int k = 0; k < 8; ++k) c = (c & 1u) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            table[i] = c;
        }
        init = true;
    }
    crc = ~crc;
    for (size_t i = 0; i < n; ++i) crc = table[(crc ^ p[i]) & 0xFFu] ^ (crc >> 8);
    return ~crc;
}

void put_be32(std::vector<uint8_t>& out, uint32_t v) {
    out.push_back(uint8_t(v >> 24));
    out.push_back(uint8_t(v >> 16));
    out.push_back(uint8_t(v >> 8));
    out.push_back(uint8_t(v));
}

void put_chunk(std::vector<uint8_t>& out, const char type[4], const std::vector<uint8_t>& data) {
    put_be32(out, static_cast<uint32_t>(data.size()));
    const size_t start = out.size();
    out.insert(out.end(), type, type + 4);
    out.insert(out.end(), data.begin(), data.end());
    put_be32(out, crc32_of(out.data() + start, out.size() - start));
}

// An 8-bit RGB PNG whose zlib stream is stored (not compressed): no library needed, any reader
// opens it. The files are scratch output, so their size does not matter.
bool write_png(const std::string& path, const Image& img) {
    std::vector<uint8_t> raw;
    raw.reserve((size_t(img.w) * 3 + 1) * img.h);
    for (uint32_t y = 0; y < img.h; ++y) {
        raw.push_back(0);
        raw.insert(raw.end(), img.at(0, y), img.at(0, y) + size_t(img.w) * 3);
    }
    std::vector<uint8_t> z = {0x78, 0x01};
    uint32_t a = 1, b = 0;
    for (uint8_t v : raw) {
        a = (a + v) % 65521u;
        b = (b + a) % 65521u;
    }
    for (size_t off = 0; off < raw.size();) {
        const size_t n = std::min<size_t>(65535, raw.size() - off);
        z.push_back(off + n == raw.size() ? 1 : 0);
        z.push_back(uint8_t(n));
        z.push_back(uint8_t(n >> 8));
        z.push_back(uint8_t(~n));
        z.push_back(uint8_t((~n) >> 8));
        z.insert(z.end(), raw.begin() + static_cast<ptrdiff_t>(off), raw.begin() + static_cast<ptrdiff_t>(off + n));
        off += n;
    }
    put_be32(z, (b << 16) | a);

    std::vector<uint8_t> out = {0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A};
    std::vector<uint8_t> ihdr;
    put_be32(ihdr, img.w);
    put_be32(ihdr, img.h);
    ihdr.insert(ihdr.end(), {8, 2, 0, 0, 0});
    put_chunk(out, "IHDR", ihdr);
    put_chunk(out, "IDAT", z);
    put_chunk(out, "IEND", {});
    std::ofstream f(path, std::ios::binary);
    f.write(reinterpret_cast<const char*>(out.data()), static_cast<std::streamsize>(out.size()));
    return static_cast<bool>(f);
}

struct Mean {
    double r = 0, g = 0, b = 0;
};

// The mean colour (sRGB bytes) of a rectangle given in points.
Mean mean_of(const Image& img, Rect pt, float scale) {
    const uint32_t x0 = static_cast<uint32_t>(std::clamp(pt.x * scale, 0.0f, float(img.w)));
    const uint32_t y0 = static_cast<uint32_t>(std::clamp(pt.y * scale, 0.0f, float(img.h)));
    const uint32_t x1 = static_cast<uint32_t>(std::clamp((pt.x + pt.w) * scale, 0.0f, float(img.w)));
    const uint32_t y1 = static_cast<uint32_t>(std::clamp((pt.y + pt.h) * scale, 0.0f, float(img.h)));
    Mean m;
    double n = 0;
    for (uint32_t y = y0; y < y1; ++y) {
        for (uint32_t x = x0; x < x1; ++x) {
            const uint8_t* p = img.at(x, y);
            m.r += p[0];
            m.g += p[1];
            m.b += p[2];
            n += 1;
        }
    }
    if (n > 0) {
        m.r /= n;
        m.g /= n;
        m.b /= n;
    }
    return m;
}

double mean_distance(Mean a, Mean b) {
    return std::max({std::fabs(a.r - b.r), std::fabs(a.g - b.g), std::fabs(a.b - b.b)});
}

uint64_t hash_of(const Image& img) {
    uint64_t h = 14695981039346656037ull;
    auto mix = [&](const uint8_t* p, size_t n) {
        for (size_t i = 0; i < n; ++i) {
            h ^= p[i];
            h *= 1099511628211ull;
        }
    };
    mix(reinterpret_cast<const uint8_t*>(&img.w), 4);
    mix(reinterpret_cast<const uint8_t*>(&img.h), 4);
    mix(img.rgb.data(), img.rgb.size());
    return h;
}

struct Diff {
    int max = 0;          // largest difference of one channel
    uint64_t count = 0;   // pixels that differ at all
    uint32_t x0 = 0, y0 = 0, x1 = 0, y1 = 0; // their bounding box, in pixels
};

Diff diff_of(const Image& a, const Image& b) {
    Diff d;
    if (a.w != b.w || a.h != b.h) {
        d.max = 255;
        d.count = ~0ull;
        return d;
    }
    d.x0 = a.w;
    d.y0 = a.h;
    for (uint32_t y = 0; y < a.h; ++y) {
        for (uint32_t x = 0; x < a.w; ++x) {
            const uint8_t* p = a.at(x, y);
            const uint8_t* q = b.at(x, y);
            const int m = std::max({std::abs(p[0] - q[0]), std::abs(p[1] - q[1]), std::abs(p[2] - q[2])});
            if (m == 0) continue;
            d.max = std::max(d.max, m);
            ++d.count;
            d.x0 = std::min(d.x0, x);
            d.y0 = std::min(d.y0, y);
            d.x1 = std::max(d.x1, x + 1);
            d.y1 = std::max(d.y1, y + 1);
        }
    }
    return d;
}

std::string describe(const Diff& d) {
    char buf[160];
    if (d.count == 0) return "identical";
    std::snprintf(buf, sizeof(buf), "max=%d count=%llu box=x%u-%u,y%u-%u px", d.max,
                  static_cast<unsigned long long>(d.count), d.x0, d.x1, d.y0, d.y1);
    return buf;
}

// The pixels of `pt` where `img` differs from `base` by more than `threshold`: the footprint of
// whatever `img` draws there and `base` does not.
std::vector<uint8_t> footprint(const Image& img, const Image& base, Rect pt, float scale, int threshold) {
    const uint32_t x0 = static_cast<uint32_t>(pt.x * scale), y0 = static_cast<uint32_t>(pt.y * scale);
    const uint32_t w = static_cast<uint32_t>(pt.w * scale), h = static_cast<uint32_t>(pt.h * scale);
    std::vector<uint8_t> mask(size_t(w) * h, 0);
    for (uint32_t y = 0; y < h; ++y) {
        for (uint32_t x = 0; x < w; ++x) {
            const uint8_t* p = img.at(x0 + x, y0 + y);
            const uint8_t* q = base.at(x0 + x, y0 + y);
            const int m = std::max({std::abs(p[0] - q[0]), std::abs(p[1] - q[1]), std::abs(p[2] - q[2])});
            mask[size_t(y) * w + x] = m > threshold ? 1 : 0;
        }
    }
    return mask;
}

double intersection_over_union(const std::vector<uint8_t>& a, const std::vector<uint8_t>& b) {
    size_t both = 0, either = 0;
    for (size_t i = 0; i < a.size() && i < b.size(); ++i) {
        both += (a[i] & b[i]);
        either += (a[i] | b[i]);
    }
    return either == 0 ? 1.0 : double(both) / double(either);
}

// ---------------------------------------------------------------------------------------------
// The glyph atlas. There is no text rasteriser on this host, so the "glyphs" are masks drawn
// here and put into the R8 atlas through the same insert_r8_glyph the Android and Wasm hosts
// use. The masks go in in a fixed order, so their atlas coordinates never change.
// ---------------------------------------------------------------------------------------------

struct AtlasUv {
    float u0, v0, u1, v1;
};

enum GlyphId : int { kGlyphBar = 0, kGlyphText, kGlyphRing, kGlyphCross, kGlyphCount };

struct Glyphs {
    TextAtlas atlas;
    AtlasUv uv[kGlyphCount]{};

    Glyphs() {
        add(kGlyphBar, 128, 16, [](float x, float y) {
            // A pill: the home bar / grabber.
            const float cx = std::clamp(x, 8.0f, 120.0f), d = std::hypot(x - cx, y - 8.0f);
            return std::clamp(8.0f - d, 0.0f, 1.0f);
        });
        add(kGlyphText, 160, 32, [](float x, float y) {
            // A line of "letters": upright strokes of two heights with gaps, as text is to a renderer.
            const int col = static_cast<int>(x) / 10;
            const bool stroke = (static_cast<int>(x) % 10) < 6 && (col % 5) != 4;
            const float top = (col % 3 == 0) ? 3.0f : 11.0f;
            return (stroke && y >= top && y <= 28.0f) ? 1.0f : 0.0f;
        });
        add(kGlyphRing, 96, 96, [](float x, float y) {
            const float d = std::hypot(x - 48.0f, y - 48.0f);
            return (d >= 26.0f && d <= 44.0f) ? 1.0f : 0.0f;
        });
        add(kGlyphCross, 96, 96, [](float x, float y) {
            const bool h = std::fabs(y - 48.0f) <= 11.0f && x >= 6.0f && x <= 90.0f;
            const bool v = std::fabs(x - 48.0f) <= 11.0f && y >= 6.0f && y <= 90.0f;
            return (h || v) ? 1.0f : 0.0f;
        });
    }

    void add(GlyphId id, int w, int h, const std::function<float(float, float)>& coverage) {
        std::vector<uint8_t> px(size_t(w) * h);
        for (int y = 0; y < h; ++y) {
            for (int x = 0; x < w; ++x) {
                px[size_t(y) * w + x] = static_cast<uint8_t>(std::lround(std::clamp(coverage(x + 0.5f, y + 0.5f), 0.0f, 1.0f) * 255.0f));
            }
        }
        const GlyphEntry* ge = atlas.insert_r8_glyph(static_cast<uint64_t>(id) + 1, w, h, 0, 0, 0, px.data());
        if (!ge) {
            std::fprintf(stderr, "atlas: no room for glyph %d\n", static_cast<int>(id));
            std::exit(2);
        }
        const float s = 1.0f / static_cast<float>(TextAtlas::kAtlasSize);
        uv[id] = {ge->atlas_x * s, ge->atlas_y * s, (ge->atlas_x + ge->width) * s, (ge->atlas_y + ge->height) * s};
    }
};

// Scenes are built against the coordinates of one Glyphs; every Glyphs has the same ones.
const Glyphs& layout_glyphs() {
    static Glyphs g;
    return g;
}

// ---------------------------------------------------------------------------------------------
// Scene building blocks
// ---------------------------------------------------------------------------------------------

constexpr float kW = 360.0f, kH = 640.0f, kScale = 2.0f;

QuadInstance quad(float x, float y, float w, float h, uint32_t hex, float a = 1.0f, float radius = 0.0f, uint32_t clip = 0) {
    QuadInstance q{};
    q.x = x; q.y = y; q.w = w; q.h = h;
    q.r0 = q.r1 = q.r2 = q.r3 = radius;
    const Vec4 c = hex_to_linear(hex, a);
    q.fill_r = q.fill2_r = c.r;
    q.fill_g = q.fill2_g = c.g;
    q.fill_b = q.fill2_b = c.b;
    q.fill_a = q.fill2_a = c.a;
    q.squircle_n = 4.0f;
    q.clip_id = clip;
    return q;
}

// A glass with the defaults of SkipOpticalState (skip_drawing/.../SkipGlassOptical.hpp).
GlassInstance glass(float x, float y, float w, float h, float radius, GlassSurfaceMode mode = GlassSurfaceMode::Frosted, bool nested = false) {
    GlassInstance g{};
    g.x = x; g.y = y; g.w = w; g.h = h;
    g.radius = radius;
    g.bevel_width = 10.0f;
    g.refract_strength = 10.0f;
    g.blur_lod = mode == GlassSurfaceMode::Lens ? 0.0f : 1.5f;
    g.tint_r = g.tint_g = g.tint_b = 1.0f;
    g.tint_a = mode == GlassSurfaceMode::Lens ? 0.02f : 0.12f;
    g.rim_intensity = 0.80f;
    g.saturation = 1.34f;
    g.squircle_n = 4.0f;
    g.inner_bevel_width = 2.8f;
    g.vibrancy_lift = 0.014f;
    g.edr_specular_gain = 1.35f;
    g.inner_shadow_strength = 0.06f;
    set_glass_flags(g, 0, mode, nested, 0);
    return g;
}

MonoSpriteInstance sprite(GlyphId id, float x, float y, float w, float h, uint32_t hex, uint32_t vibrancy) {
    const AtlasUv uv = layout_glyphs().uv[id];
    MonoSpriteInstance sp{};
    sp.x = x; sp.y = y; sp.w = w; sp.h = h;
    sp.u0 = uv.u0; sp.v0 = uv.v0; sp.u1 = uv.u1; sp.v1 = uv.v1;
    const Vec4 c = hex_to_linear(hex, 1.0f);
    sp.color_r = c.r; sp.color_g = c.g; sp.color_b = c.b; sp.color_a = 1.0f;
    sp.vibrancy = vibrancy;
    return sp;
}

JfaGlassInstance jfa_glyph(GlyphId id, float x, float y, float side) {
    const AtlasUv uv = layout_glyphs().uv[id];
    JfaGlassInstance jg{};
    jg.x = x; jg.y = y; jg.w = side; jg.h = side;
    jg.u0 = uv.u0; jg.v0 = uv.v0; jg.u1 = uv.u1; jg.v1 = uv.v1;
    jg.bevel_width = 10.0f;
    jg.refract_strength = 10.0f;
    jg.blur_lod = 1.5f;
    jg.rim_intensity = 0.80f;
    jg.tint_r = jg.tint_g = jg.tint_b = 1.0f;
    jg.tint_a = 0.12f;
    jg.saturation = 1.34f;
    jg.edr_specular_gain = 1.35f;
    jg.vibrancy_lift = 0.014f;
    jg.shape_kind = kJfaShapeGlyphMask;
    return jg;
}

GlassScene new_scene() {
    GlassScene s;
    s.reset(kW, kH, kScale, {0.0f, 0.0f, 0.0f, 1.0f});
    return s;
}

// The wallpaper: a mesh gradient over the whole screen (which takes the renderer's
// quarter-resolution path) and a few sharp shapes, so that blur and refraction have something
// to show.
void push_wallpaper(GlassScene& s, bool dark = false) {
    s.active_layer = CompositorLayer::Background;
    MeshGradientInstance mg{};
    mg.w = kW;
    mg.h = kH;
    const uint32_t light[9] = {0x4F46E5, 0x7C3AED, 0xDB2777, 0x2563EB, 0x9333EA, 0xF97316, 0x06B6D4, 0x10B981, 0xFACC15};
    const uint32_t dim[9] = {0x0B1026, 0x111827, 0x1E1B4B, 0x0F172A, 0x172554, 0x1F2937, 0x020617, 0x0C0A09, 0x111827};
    for (int i = 0; i < 9; ++i) {
        const Vec4 c = hex_to_linear(dark ? dim[i] : light[i], 1.0f);
        mg.colors[i][0] = c.r; mg.colors[i][1] = c.g; mg.colors[i][2] = c.b; mg.colors[i][3] = 1.0f;
        mg.points[i][0] = static_cast<float>(i % 3) * 0.5f;
        mg.points[i][1] = static_cast<float>(i / 3) * 0.5f;
    }
    mg.squircle_n = 4.0f;
    s.push_mesh_gradient(mg);
    if (!dark) {
        s.push_quad(quad(24, 60, 120, 120, 0xFDE047, 1.0f, 60));
        s.push_quad(quad(220, 180, 110, 36, 0xFFFFFF, 1.0f, 8));
        s.push_quad(quad(60, 330, 40, 220, 0x0EA5E9, 1.0f, 12));
        s.push_quad(quad(200, 400, 130, 130, 0xEF4444, 1.0f, 28));
    }
}

// The page: six opaque rows, each with a coloured thumbnail and two dark "text" bars. The last
// rows lie under where the dock goes.
void push_page(GlassScene& s, uint32_t first_thumb = 0xF59E0B) {
    s.active_layer = CompositorLayer::Content;
    const uint32_t thumbs[6] = {first_thumb, 0x10B981, 0x3B82F6, 0xEC4899, 0x8B5CF6, 0x14B8A6};
    for (int i = 0; i < 6; ++i) {
        const float y = 40.0f + static_cast<float>(i) * 96.0f;
        s.push_quad(quad(20, y, 320, 80, 0xF8FAFC, 1.0f, 18));
        s.push_quad(quad(32, y + 12, 56, 56, thumbs[i], 1.0f, 12));
        s.push_quad(quad(100, y + 18, 180, 12, 0x0F172A, 1.0f, 4));
        s.push_quad(quad(100, y + 44, 120, 10, 0x64748B, 1.0f, 4));
    }
}

constexpr Rect kDock = {30.0f, 536.0f, 300.0f, 68.0f};

// A dock: a frosted overlay glass with four icons in it. The second icon is red.
void push_dock(GlassScene& s, float dy = 0.0f) {
    s.active_layer = CompositorLayer::Overlay;
    const uint32_t g = s.push_glass_bg(glass(kDock.x, kDock.y + dy, kDock.w, kDock.h, 34));
    const uint32_t icons[4] = {0xFFFFFF, 0xFF0000, 0x22C55E, 0x1D4ED8};
    for (int i = 0; i < 4; ++i) {
        s.push_quad(quad(kDock.x + 22.0f + static_cast<float>(i) * 70.0f, kDock.y + dy + 12.0f, 44, 44, icons[i], 1.0f, 12));
    }
    s.push_glass_fg(g);
}

// ---------------------------------------------------------------------------------------------
// Scenes
// ---------------------------------------------------------------------------------------------

// (a) Wallpaper and one frosted card with content.
GlassScene scene_card() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    ShadowInstance sh{};
    sh.x = 40; sh.y = 130; sh.w = 280; sh.h = 220;
    sh.radius = 30; sh.blur = 24; sh.offset_y = 10;
    sh.color_a = 0.30f;
    sh.squircle_n = 4.0f;
    s.push_shadow(sh);
    const uint32_t g = s.push_glass_bg(glass(40, 130, 280, 220, 30));
    s.push_quad(quad(60, 150, 64, 64, 0x2563EB, 1.0f, 16));
    s.push_quad(quad(140, 158, 150, 14, 0xFFFFFF, 0.92f, 5));
    s.push_quad(quad(140, 186, 100, 10, 0xFFFFFF, 0.60f, 5));
    QuadInstance button = quad(60, 280, 240, 48, 0x111827, 0.85f, 24);
    button.border_width = 1.0f;
    button.border_r = button.border_g = button.border_b = 1.0f;
    button.border_a = 0.35f;
    s.push_quad(button);
    s.push_glass_fg(g);
    return s;
}

// (b) A content glass over a content glass, each holding a nested lens.
GlassScene scene_content_over_content() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const uint32_t a = s.push_glass_bg(glass(30, 90, 260, 280, 30));
    s.push_quad(quad(50, 110, 220, 40, 0xFFFFFF, 0.85f, 12));
    const uint32_t la = s.push_glass_bg(glass(60, 170, 72, 72, 36, GlassSurfaceMode::Lens, /*nested=*/true));
    s.push_glass_fg(la);
    s.push_glass_fg(a);
    const uint32_t b = s.push_glass_bg(glass(130, 290, 210, 230, 30));
    s.push_quad(quad(150, 310, 170, 40, 0x111827, 0.80f, 12));
    const uint32_t lb = s.push_glass_bg(glass(240, 420, 72, 72, 36, GlassSurfaceMode::Lens, /*nested=*/true));
    s.push_glass_fg(lb);
    s.push_glass_fg(b);
    return s;
}

// (c) A dock: an overlay glass over the page. `dock_dy` moves it; `first_thumb` recolours a
// thumbnail far from it; `under_dock` recolours the row beneath it.
GlassScene scene_dock(float dock_dy = 0.0f, uint32_t first_thumb = 0xF59E0B, bool under_dock = false) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    push_page(s, first_thumb);
    if (under_dock) s.push_quad(quad(100, 538, 180, 12, 0xDC2626, 1.0f, 4));
    push_dock(s, dock_dy);
    return s;
}

constexpr Rect kLens = {86.0f, 530.0f, 80.0f, 80.0f};
constexpr Rect kLensCore = {106.0f, 550.0f, 40.0f, 40.0f};

// (d) An overlay lens over the page, with nothing else in the overlay.
GlassScene scene_overlay_lens() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    push_page(s);
    s.active_layer = CompositorLayer::Overlay;
    const uint32_t l = s.push_glass_bg(glass(kLens.x, kLens.y, kLens.w, kLens.h, 40, GlassSurfaceMode::Lens));
    s.push_glass_fg(l);
    return s;
}

// (d2) The same lens on top of the dock, over the dock's red icon: an overlay glass over an
// overlay glass (PLAN A2 #5).
GlassScene scene_overlay_lens_on_dock() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    push_page(s);
    push_dock(s);
    const uint32_t l = s.push_glass_bg(glass(kLens.x, kLens.y, kLens.w, kLens.h, 40, GlassSurfaceMode::Lens));
    s.push_glass_fg(l);
    return s;
}

constexpr Rect kVibrantPanel = {20.0f, 360.0f, 320.0f, 240.0f};
constexpr Rect kAffordance = {116.0f, 470.0f, 128.0f, 16.0f};
constexpr Rect kAdaptiveText = {100.0f, 500.0f, 160.0f, 32.0f};

// (e) An overlay that holds vibrant sprites only, over a white panel on a dark wallpaper
// (PLAN A2 #3). `glass_at`: 0 = no glass in the overlay; 1 = a small overlay glass far from the
// sprites; 2 = one right above them, so that they lie inside what the renderer captures for it.
GlassScene scene_overlay_vibrant(int glass_at) {
    GlassScene s = new_scene();
    push_wallpaper(s, /*dark=*/true);
    s.active_layer = CompositorLayer::Content;
    s.push_quad(quad(kVibrantPanel.x, kVibrantPanel.y, kVibrantPanel.w, kVibrantPanel.h, 0xFFFFFF, 1.0f, 24));
    s.active_layer = CompositorLayer::Overlay;
    if (glass_at == 1) {
        const uint32_t g = s.push_glass_bg(glass(140, 40, 80, 40, 20));
        s.push_glass_fg(g);
    } else if (glass_at == 2) {
        const uint32_t g = s.push_glass_bg(glass(100, 400, 160, 48, 24));
        s.push_glass_fg(g);
    }
    s.push_mono_sprite(sprite(kGlyphBar, kAffordance.x, kAffordance.y, kAffordance.w, kAffordance.h, 0xFFFFFF, kSpriteVibrancyAffordance));
    s.push_mono_sprite(sprite(kGlyphText, kAdaptiveText.x, kAdaptiveText.y, kAdaptiveText.w, kAdaptiveText.h, 0x808080, kSpriteVibrancyAdaptive));
    return s;
}

constexpr Rect kJfaFirst = {40.0f, 220.0f, 96.0f, 96.0f};
constexpr Rect kJfaSecond = {220.0f, 220.0f, 96.0f, 96.0f};

// (f) Two JFA glyph glasses of one size with different masks, a quad between them in paint
// order as a builder would emit (PLAN A2 #8). `which`: bit 0 = the ring, bit 1 = the cross.
GlassScene scene_jfa(int which) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    if (which & 1) s.push_jfa_glass(jfa_glyph(kGlyphRing, kJfaFirst.x, kJfaFirst.y, kJfaFirst.w));
    s.push_quad(quad(150, 250, 56, 36, 0xFFFFFF, 0.9f, 8));
    if (which & 2) s.push_jfa_glass(jfa_glyph(kGlyphCross, kJfaSecond.x, kJfaSecond.y, kJfaSecond.w));
    return s;
}

constexpr Rect kFadeSameRgb = {40.0f, 200.0f, 120.0f, 240.0f};
constexpr Rect kFadeNearRgb = {200.0f, 200.0f, 120.0f, 240.0f};

// (g) Two quads whose alpha runs from 1 at the top to 0 at the bottom. The left one has the same
// RGB at both ends; the right one differs by just enough to count as a colour gradient.
GlassScene scene_alpha_gradient(bool with_quads) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    if (with_quads) {
        QuadInstance same = quad(kFadeSameRgb.x, kFadeSameRgb.y, kFadeSameRgb.w, kFadeSameRgb.h, 0x000000, 1.0f, 0);
        same.fill2_a = 0.0f;
        s.push_quad(same);
        // In their own batch: the renderer picks one shader for a whole batch.
        s.push_shadow(ShadowInstance{});
        QuadInstance near = quad(kFadeNearRgb.x, kFadeNearRgb.y, kFadeNearRgb.w, kFadeNearRgb.h, 0x000000, 1.0f, 0);
        near.fill2_r = 0.02f;
        near.fill2_a = 0.0f;
        s.push_quad(near);
    }
    return s;
}

// (h) A background instance drawn through a clip. `clip_x` is where the clip is (PLAN A2 #7).
GlassScene scene_clipped_background(float clip_x) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    const uint32_t clip = s.push_clip({clip_x, 200.0f, 140.0f, 240.0f}, 30.0f);
    s.active_layer = CompositorLayer::Background;
    s.push_quad(quad(0, 180, kW, 280, 0xFFFFFF, 1.0f, 0, clip));
    s.active_layer = CompositorLayer::Content;
    const uint32_t g = s.push_glass_bg(glass(60, 480, 240, 100, 30));
    s.push_glass_fg(g);
    return s;
}

constexpr Rect kInterleavedOverlap = {150.0f, 290.0f, 60.0f, 60.0f};

// (l) Layers out of order in the scene: a red Overlay quad, then a blue Content quad that
// overlaps it and comes later in paint order (PLAN A2 #1).
GlassScene scene_interleaved_layers() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Overlay;
    s.push_quad(quad(60, 240, 160, 160, 0xFF0000, 1.0f, 20));
    s.active_layer = CompositorLayer::Content;
    s.push_quad(quad(140, 280, 160, 160, 0x0000FF, 1.0f, 20));
    return s;
}

// ---------------------------------------------------------------------------------------------
// Running
// ---------------------------------------------------------------------------------------------

struct Options {
    std::string spv_dir;
    std::string out_dir;
    std::string only;
    std::string write_golden;
    std::string check_golden;
    bool keep_fresh = true;
    // Render through the renderer's frame plan path (IGlassRenderer::set_use_frame_plan).
    bool planned = false;
    // With `planned`: also render every frame through the default path and write how the two
    // differ, one line a frame, to this file.
    std::string versus_old;
};

struct Frame {
    std::string name;
    GlassScene scene;
};

struct Sequence {
    std::string name;
    std::vector<Frame> frames;
};

struct Runner {
    Options opt;
    std::map<std::string, Image> images;
    std::vector<std::string> stat_lines;
    std::vector<std::string> versus_lines;

    struct Session {
        Glyphs glyphs;
        std::unique_ptr<IGlassRenderer> renderer;
    };

    std::unique_ptr<Session> new_session() { return new_session(opt.planned); }

    std::unique_ptr<Session> new_session(bool planned) {
        auto s = std::make_unique<Session>();
        s->renderer = create_vulkan_renderer(opt.spv_dir, nullptr);
        if (s->renderer) s->renderer->set_use_frame_plan(planned);
        if (!s->renderer) {
            std::fprintf(stderr,
                         "create_vulkan_renderer failed. Is VK_ICD_FILENAMES set to a software Vulkan ICD, and does "
                         "%s hold the .spv files of tools/compile_shaders.mjs?\n",
                         opt.spv_dir.c_str());
            std::exit(2);
        }
        return s;
    }

    Image render(Session& session, const GlassScene& scene, const std::string& name) {
        const std::string png = opt.out_dir + "/" + name + ".png";
        if (!session.renderer->render_to_png(scene, session.glyphs.atlas, png)) {
            std::fprintf(stderr, "%s: render_to_png failed\n", name.c_str());
            std::exit(2);
        }
        Image img = read_ppm(png + ".ppm");
        std::remove((png + ".ppm").c_str());
        if (!img.ok()) {
            std::fprintf(stderr, "%s: could not read back %s.ppm\n", name.c_str(), png.c_str());
            std::exit(2);
        }
        write_png(png, img);
        return img;
    }

    void record(const std::string& name, const Image& img) {
        const Mean m = mean_of(img, {0, 0, kW, kH}, kScale);
        char buf[200];
        std::snprintf(buf, sizeof(buf), "%s %ux%u mean=%.2f,%.2f,%.2f hash=%016llx", name.c_str(), img.w, img.h, m.r, m.g, m.b,
                      static_cast<unsigned long long>(hash_of(img)));
        stat_lines.emplace_back(buf);
        std::printf("  %s\n", buf);
        images[name] = img;
    }

    static std::string plan_summary(FramePlanner& planner, const GlassScene& scene, bool first) {
        FramePlanInputs in;
        in.atlas_epoch = 1;
        in.lost = first ? (kFrameLostPyramids | kFrameLostJfaFields) : 0u;
        const auto& steps = planner.plan(scene, in);
        int captures = 0, fields = 0, draws = 0, restored = 0;
        for (const auto& st : steps) {
            const auto kind = static_cast<FrameStepKind>(st.kind);
            if (kind == FrameStepKind::CopyToPyramid && st.level == 0) ++captures;
            if (kind == FrameStepKind::BuildJfaField) ++fields;
            if (kind == FrameStepKind::DrawBatch || kind == FrameStepKind::DrawJfaGlass) ++draws;
            if (kind == FrameStepKind::RestoreBackground) ++restored;
        }
        char buf[160];
        std::snprintf(buf, sizeof(buf), "plan: steps=%zu draws=%d captures=%d jfa_fields=%d background=%s", steps.size(), draws,
                      captures, fields, restored ? "kept" : "drawn");
        return buf;
    }

    bool wanted(const std::string& name) const { return opt.only.empty() || name.find(opt.only) != std::string::npos; }

    void run(const Sequence& seq) {
        if (!wanted(seq.name)) return;
        std::printf("%s\n", seq.name.c_str());
        auto session = new_session();
        // The default path, frame after frame like `session`, to compare the planned path with.
        std::unique_ptr<Session> old_path;
        if (opt.planned && !opt.versus_old.empty()) old_path = new_session(false);
        FramePlanner planner;
        for (size_t i = 0; i < seq.frames.size(); ++i) {
            const Frame& f = seq.frames[i];
            const std::string name = seq.frames.size() == 1 ? seq.name : seq.name + "." + f.name;
            const Image img = render(*session, f.scene, name);
            record(name, img);
            if (opt.planned) {
                const FramePlanStats st = session->renderer->last_frame_plan_stats();
                char buf[240];
                std::snprintf(buf, sizeof(buf),
                              "%s executed steps=%u draws=%u captures=%u blur_passes=%u jfa_fields=%u scene_passes=%u background=%s",
                              name.c_str(), st.steps, st.draws, st.captures, st.blur_passes, st.jfa_fields, st.scene_passes,
                              st.background_kept ? "kept" : "drawn");
                stat_lines.emplace_back(buf);
                std::printf("    %s\n", buf + name.size() + 1);
            } else {
                std::printf("    %s\n", plan_summary(planner, f.scene, i == 0).c_str());
            }
            if (old_path) {
                const Image old_img = render(*old_path, f.scene, name + ".old");
                const Diff d = diff_of(img, old_img);
                std::printf("    old vs planned: %s\n", describe(d).c_str());
                versus_lines.push_back(name + " old-vs-planned " + describe(d));
                if (!opt.keep_fresh) std::remove((opt.out_dir + "/" + name + ".old.png").c_str());
            }
            if (i == 0) continue;
            // The same scene from a renderer that holds nothing.
            auto fresh = new_session();
            const Image ref = render(*fresh, f.scene, name + ".fresh");
            const Diff d = diff_of(img, ref);
            std::printf("    retained vs fresh: %s\n", describe(d).c_str());
            char buf[240];
            std::snprintf(buf, sizeof(buf), "%s retained-vs-fresh %s", name.c_str(), describe(d).c_str());
            stat_lines.emplace_back(buf);
            images[name + ".fresh"] = ref;
            if (!opt.keep_fresh) std::remove((opt.out_dir + "/" + name + ".fresh.png").c_str());
        }
    }

    const Image* image(const std::string& name) const {
        auto it = images.find(name);
        return it == images.end() ? nullptr : &it->second;
    }

    void finding(const char* id, bool observed, const std::string& evidence) {
        char buf[600];
        std::snprintf(buf, sizeof(buf), "finding %s %s | %s", id, observed ? "OBSERVED" : "not-observed", evidence.c_str());
        stat_lines.emplace_back(buf);
        std::printf("  %s\n", buf);
    }
};

std::string fmt_mean(Mean m) {
    char buf[64];
    std::snprintf(buf, sizeof(buf), "(%.0f,%.0f,%.0f)", m.r, m.g, m.b);
    return buf;
}

// What the frames say about the differences of PLAN.md A2. Each line names the difference, says
// whether these frames show it, and gives the numbers it was decided on.
void report_findings(Runner& r) {
    std::printf("findings\n");

    // #1: the scene paints a blue Content quad after a red Overlay quad. In scene order (the
    // plan) blue covers red where they overlap; natively the Overlay layer is drawn last.
    if (const Image* il = r.image("l_interleaved_layers")) {
        const Mean m = mean_of(*il, kInterleavedOverlap, kScale);
        r.finding("A2#1-overlay-lifted-above-later-content", m.r > 200.0 && m.b < 60.0,
                  "where a later blue Content quad overlaps an earlier red Overlay quad the frame is " + fmt_mean(m) +
                      " (blue in scene order)");
    }

    // #3: vibrant sprites in an overlay without glass take their colour from the wallpaper (dark
    // here) instead of the content under them (a white panel). The Affordance sprite is the
    // inverse of what it reads, so it comes out light on white where it should be dark.
    const Image* v0 = r.image("e_overlay_vibrant_only");
    const Image* v1 = r.image("e_overlay_vibrant_glass_far");
    const Image* v2 = r.image("e_overlay_vibrant_glass_near");
    if (v0 && v1 && v2) {
        const Rect core = {kAffordance.x + 16, kAffordance.y + 5, kAffordance.w - 32, 6};
        const Mean m0 = mean_of(*v0, core, kScale), m1 = mean_of(*v1, core, kScale), m2 = mean_of(*v2, core, kScale);
        r.finding("A2#3-overlay-vibrant-text-without-glass", mean_distance(m0, m2) > 24.0,
                  "affordance bar on a white panel: no overlay glass " + fmt_mean(m0) + ", glass right above it " + fmt_mean(m2) +
                      " (the bar should be the same in both)");
        r.finding("A2#3-overlay-vibrant-text-outside-glass-range", mean_distance(m1, m2) > 24.0,
                  "same bar with an overlay glass 400 pt away " + fmt_mean(m1) + " against glass right above it " + fmt_mean(m2));
    }

    // #5: an overlay lens on an overlay glass. In the plan it does not see the glass beneath it,
    // so its middle shows what the lens alone over the page shows; natively it shows the dock
    // and the dock's red icon.
    const Image* lens = r.image("d_overlay_lens");
    const Image* lens_dock = r.image("d2_overlay_lens_on_dock");
    if (lens && lens_dock) {
        const Mean a = mean_of(*lens, kLensCore, kScale), b = mean_of(*lens_dock, kLensCore, kScale);
        r.finding("A2#5-overlay-glass-sees-overlay-glass-beneath", mean_distance(a, b) > 24.0,
                  "middle of the lens: alone over the page " + fmt_mean(a) + ", on the dock over its red icon " + fmt_mean(b) +
                      " (equal under the plan's rule)");
    }

    // #8: the second glyph glass is drawn with the first one's distance field.
    const Image* jfa_none = r.image("f_jfa_none");
    const Image* jfa_both = r.image("f_jfa_two_glyphs");
    const Image* jfa_cross = r.image("f_jfa_cross_alone");
    if (jfa_none && jfa_both && jfa_cross) {
        const auto ring_shape = footprint(*jfa_both, *jfa_none, kJfaFirst, kScale, 6);
        const auto second_shape = footprint(*jfa_both, *jfa_none, kJfaSecond, kScale, 6);
        const auto cross_shape = footprint(*jfa_cross, *jfa_none, kJfaSecond, kScale, 6);
        const double like_ring = intersection_over_union(second_shape, ring_shape);
        const double like_cross = intersection_over_union(second_shape, cross_shape);
        char buf[200];
        std::snprintf(buf, sizeof(buf),
                      "shape of the second (cross) glass: overlap with the ring %.2f, with the cross drawn alone %.2f (IoU of footprints)",
                      like_ring, like_cross);
        r.finding("A2#8-two-glyph-glasses-share-one-field", like_ring > like_cross, buf);
    }

    // QuadSimple: a quad with one RGB and an alpha gradient is drawn opaque to its bottom edge.
    const Image* fade = r.image("g_alpha_gradient");
    const Image* fade_base = r.image("g_alpha_gradient_none");
    if (fade && fade_base) {
        auto bottom = [](Rect q) { return Rect{q.x + 10, q.y + q.h - 24, q.w - 20, 16}; };
        const double same = mean_distance(mean_of(*fade, bottom(kFadeSameRgb), kScale), mean_of(*fade_base, bottom(kFadeSameRgb), kScale));
        const double near = mean_distance(mean_of(*fade, bottom(kFadeNearRgb), kScale), mean_of(*fade_base, bottom(kFadeNearRgb), kScale));
        char buf[200];
        std::snprintf(buf, sizeof(buf),
                      "how far the bottom 8%% of a black quad fading to alpha 0 is from the wallpaper: same RGB %.1f, RGB off by 0.02 %.1f (of 255; both should be near 0)",
                      same, near);
        r.finding("QuadSimple-drops-alpha-gradient", same > 24.0 && near < 24.0, buf);
    }
}

std::vector<Sequence> all_sequences() {
    std::vector<Sequence> s;
    s.push_back({"a_card", {{"f1", scene_card()}}});
    s.push_back({"b_content_over_content", {{"f1", scene_content_over_content()}}});
    s.push_back({"c_dock", {{"f1", scene_dock()}}});
    s.push_back({"d_overlay_lens", {{"f1", scene_overlay_lens()}}});
    s.push_back({"d2_overlay_lens_on_dock", {{"f1", scene_overlay_lens_on_dock()}}});
    s.push_back({"e_overlay_vibrant_only", {{"f1", scene_overlay_vibrant(0)}}});
    s.push_back({"e_overlay_vibrant_glass_far", {{"f1", scene_overlay_vibrant(1)}}});
    s.push_back({"e_overlay_vibrant_glass_near", {{"f1", scene_overlay_vibrant(2)}}});
    s.push_back({"f_jfa_two_glyphs", {{"f1", scene_jfa(3)}}});
    s.push_back({"f_jfa_cross_alone", {{"f1", scene_jfa(2)}}});
    s.push_back({"f_jfa_none", {{"f1", scene_jfa(0)}}});
    s.push_back({"g_alpha_gradient", {{"f1", scene_alpha_gradient(true)}}});
    s.push_back({"g_alpha_gradient_none", {{"f1", scene_alpha_gradient(false)}}});
    s.push_back({"h_clipped_background", {{"f1", scene_clipped_background(40.0f)}}});
    s.push_back({"l_interleaved_layers", {{"f1", scene_interleaved_layers()}}});
    // Multi-frame: one renderer, frame after frame.
    s.push_back({"h_seq_background_clip_moves", {{"f1_clip_left", scene_clipped_background(40.0f)}, {"f2_clip_right", scene_clipped_background(180.0f)}}});
    s.push_back({"i_seq_dock_moves", {{"f1", scene_dock()}, {"f2_dock_up_40", scene_dock(-40.0f)}, {"f3_back", scene_dock()}}});
    s.push_back({"j_seq_content_changes",
                 {{"f1", scene_dock()},
                  {"f2_thumb_far_from_dock", scene_dock(0.0f, 0xDC2626)},
                  {"f3_bar_under_dock", scene_dock(0.0f, 0xDC2626, true)},
                  {"f4_unchanged", scene_dock(0.0f, 0xDC2626, true)}}});
    s.push_back({"k_seq_jfa_glyph_changes", {{"f1_ring", scene_jfa(1)}, {"f2_both", scene_jfa(3)}, {"f3_cross", scene_jfa(2)}}});
    return s;
}

int usage() {
    std::fprintf(stderr,
                 "usage: native_golden --spv <dir of .spv> --out <dir> [--only <substring>]\n"
                 "                     [--write-golden <file>] [--check <file>] [--no-fresh-png]\n"
                 "                     [--planned [--versus-old <file>]]\n");
    return 2;
}

} // namespace

int main(int argc, char** argv) {
    Runner r;
    for (int i = 1; i < argc; ++i) {
        const std::string a = argv[i];
        auto value = [&]() -> std::string { return (i + 1 < argc) ? argv[++i] : std::string(); };
        if (a == "--spv") r.opt.spv_dir = value();
        else if (a == "--out") { r.opt.out_dir = value(); std::filesystem::create_directories(r.opt.out_dir); }
        else if (a == "--only") r.opt.only = value();
        else if (a == "--write-golden") r.opt.write_golden = value();
        else if (a == "--check") r.opt.check_golden = value();
        else if (a == "--no-fresh-png") r.opt.keep_fresh = false;
        else if (a == "--planned") r.opt.planned = true;
        else if (a == "--versus-old") r.opt.versus_old = value();
        else return usage();
    }
    if (r.opt.spv_dir.empty() || r.opt.out_dir.empty()) return usage();

    for (const Sequence& seq : all_sequences()) r.run(seq);

    // i: the dock moved away and back. Frame 3 is the scene of frame 1.
    const Image* i1 = r.image("i_seq_dock_moves.f1");
    const Image* i3 = r.image("i_seq_dock_moves.f3_back");
    if (i1 && i3) {
        const std::string line = "i_seq_dock_moves f3-vs-f1 " + describe(diff_of(*i3, *i1));
        r.stat_lines.push_back(line);
        std::printf("  %s\n", line.c_str());
    }
    if (r.opt.only.empty()) report_findings(r);
    if (r.opt.planned && !r.opt.versus_old.empty()) {
        std::ofstream f(r.opt.versus_old);
        for (const auto& l : r.versus_lines) f << l << "\n";
        std::printf("wrote %s\n", r.opt.versus_old.c_str());
    }

    if (!r.opt.write_golden.empty()) {
        std::ofstream f(r.opt.write_golden);
        for (const auto& l : r.stat_lines) f << l << "\n";
        std::printf("wrote %s\n", r.opt.write_golden.c_str());
    }
    if (!r.opt.check_golden.empty()) {
        std::ifstream f(r.opt.check_golden);
        if (!f) {
            std::fprintf(stderr, "cannot read %s\n", r.opt.check_golden.c_str());
            return 2;
        }
        std::map<std::string, std::string> want;
        for (std::string l; std::getline(f, l);) {
            if (l.empty() || l[0] == '#') continue;
            // The key is the first word, or the first two for the comparison and finding lines.
            std::istringstream is(l);
            std::string k1, k2;
            is >> k1 >> k2;
            const bool two = k1 == "finding" || k2 == "retained-vs-fresh" || k2 == "f3-vs-f1" || k2 == "executed";
            want[two ? k1 + " " + k2 : k1] = l;
        }
        int changed = 0, checked = 0;
        for (const auto& l : r.stat_lines) {
            std::istringstream is(l);
            std::string k1, k2;
            is >> k1 >> k2;
            const bool two = k1 == "finding" || k2 == "retained-vs-fresh" || k2 == "f3-vs-f1" || k2 == "executed";
            auto it = want.find(two ? k1 + " " + k2 : k1);
            if (it == want.end()) continue;
            ++checked;
            if (it->second != l) {
                ++changed;
                std::printf("CHANGED\n  was: %s\n  now: %s\n", it->second.c_str(), l.c_str());
            }
        }
        std::printf("checked %d lines against %s: %d changed\n", checked, r.opt.check_golden.c_str(), changed);
        if (changed) return 1;
    }
    return 0;
}
