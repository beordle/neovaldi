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
#include "valdi_glass/layer_space.hpp"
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
    uint32_t serial; // GlyphEntry::serial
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
        uv[id] = {ge->atlas_x * s, ge->atlas_y * s, (ge->atlas_x + ge->width) * s, (ge->atlas_y + ge->height) * s, ge->serial};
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
    q.radius = radius;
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
    set_glass_flags(g, 0, mode, nested);
    return g;
}

MonoSpriteInstance sprite(GlyphId id, float x, float y, float w, float h, uint32_t hex, uint32_t vibrancy) {
    const AtlasUv uv = layout_glyphs().uv[id];
    MonoSpriteInstance sp{};
    sp.x = x; sp.y = y; sp.w = w; sp.h = h;
    sp.u0 = uv.u0; sp.v0 = uv.v0; sp.u1 = uv.u1; sp.v1 = uv.v1;
    sp.atlas_serial = uv.serial;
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
    jg.atlas_serial = uv.serial;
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
    button.edge_width = 1.0f;
    button.edge_r = button.edge_g = button.edge_b = 1.0f;
    button.edge_a = 0.35f;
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

// (f2) The ring of (f) inside a clip that ends halfway across it, as inside a scroll area whose
// edge it straddles: the glass, its rim and its soft shadow stop at the clip. The second ring is
// drawn through a clip it lies wholly inside, and is whole.
GlassScene scene_jfa_clipped() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    JfaGlassInstance cut = jfa_glyph(kGlyphRing, kJfaFirst.x, kJfaFirst.y, kJfaFirst.w);
    cut.clip_id = s.push_clip({0.0f, 0.0f, kJfaFirst.x + kJfaFirst.w * 0.5f, kH}, 0.0f);
    s.push_jfa_glass(cut);
    JfaGlassInstance whole = jfa_glyph(kGlyphRing, kJfaSecond.x, kJfaSecond.y, kJfaSecond.w);
    whole.clip_id = s.push_clip({kJfaSecond.x - 40.0f, kJfaSecond.y - 40.0f, kJfaSecond.w + 80.0f, kJfaSecond.h + 80.0f}, 24.0f);
    s.push_jfa_glass(whole);
    return s;
}

constexpr Rect kFadeSameRgb = {40.0f, 200.0f, 120.0f, 240.0f};
constexpr Rect kFadeNearRgb = {200.0f, 200.0f, 120.0f, 240.0f};

// (ad) A card drawn through a LayerSpace, as the scene builder draws a layer under a transform: its
// shadow, body, border and "text", and a rounded clip that cuts a red bar on its right side.
void push_card_in(GlassScene& s, const LayerSpace& space) {
    ShadowInstance sh{};
    set_place(sh, space.place({0, 0, 160, 100}));
    const Vec2 offset = space.vector({0, 8});
    sh.offset_x = offset.x; sh.offset_y = offset.y;
    sh.radius = space.corner_radius(16, 160, 100);
    sh.blur = space.length(14);
    sh.color_a = 0.35f;
    sh.squircle_n = 4.0f;
    s.push_shadow(sh);
    const auto rect = [&](Rect r, uint32_t hex, float radius, uint32_t clip = 0) {
        QuadInstance q = quad(0, 0, 0, 0, hex, 1.0f, space.corner_radius(radius, r.w, r.h), clip);
        set_place(q, space.place(r));
        return q;
    };
    QuadInstance body = rect({0, 0, 160, 100}, 0xF8FAFC, 16);
    body.edge_a = 1.0f;
    body.edge_width = space.length(1.5f);
    s.push_quad(body);
    s.push_quad(rect({12, 12, 36, 36}, 0x2563EB, 10));
    MonoSpriteInstance text = sprite(kGlyphText, 0, 0, 0, 0, 0x0F172A, kSpriteVibrancyNone);
    set_place(text, space.place({56, 14, 80, 16}));
    mirror_picture(text, space);
    s.push_mono_sprite(text);
    const PlacedRect window = space.place({12, 58, 136, 30});
    const uint32_t clip = s.push_child_clip(0, window.box, space.corner_radius(12, 136, 30), 4.0f, window.rotation);
    s.push_quad(rect({12, 58, 136, 30}, 0xE2E8F0, 0, clip));
    s.push_quad(rect({80, 50, 90, 50}, 0xEF4444, 0, clip));
}

GlassScene scene_transformed_cards() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const LayerSpace surface;
    const Rect frame{0, 0, 160, 100};
    push_card_in(s, surface.child(frame, {12, 16}, {1, 1}, 0));
    push_card_in(s, surface.child(frame, {188, 30}, {0.7f, 0.7f}, 0));
    push_card_in(s, surface.child(frame, {30, 180}, {1, 1}, 0.35f));
    push_card_in(s, surface.child(frame, {186, 190}, {-1, 1}, 0.35f));
    push_card_in(s, surface.child(frame, {90, 370}, {1.9f, 1.3f}, 0));
    push_card_in(s, surface.child(frame, {20, 510}, {0.8f, 0.8f}, 1.5707963f));
    return s;
}

// A frosted glass with a blue bar in it, in a clip turned by `turn`: the glass is upright
// and the clip cuts its corners.
GlassScene scene_glass_in_turned_clip(float turn) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const uint32_t clip = s.push_child_clip(0, {60, 180, 240, 240}, 30, 4.0f, turn);
    GlassInstance pane = glass(60, 180, 240, 240, 30);
    pane.clip_id = clip;
    const uint32_t g = s.push_glass_bg(pane);
    s.push_quad(quad(80, 200, 200, 24, 0x1D4ED8, 1.0f, 6, clip));
    s.push_glass_fg(g);
    return s;
}

// (ae) A picture of 1200 x 1200 pixels, larger than a sprite of the atlas holds, over `side` points:
// a chequerboard of 8 pixels in its middle, rings of a few pixels around it and a fine frame, on
// transparent corners. What is lost of it by reducing shows at once.
std::optional<ImagePlace> place_picture(const GlassScene& s, TextAtlas& atlas, uint32_t id, float side) {
    constexpr int kSide = 1200;
    std::vector<uint8_t> px(size_t(kSide) * kSide * 4);
    for (int py = 0; py < kSide; ++py) {
        for (int qx = 0; qx < kSide; ++qx) {
            uint8_t* p = &px[(size_t(py) * kSide + qx) * 4];
            const float r = std::hypot(qx + 0.5f - kSide / 2, py + 0.5f - kSide / 2);
            const bool frame = std::min({qx, py, kSide - 1 - qx, kSide - 1 - py}) < 4;
            const bool ink = r < 150.0f ? ((qx / 8 + py / 8) & 1) != 0 : std::fmod(r, 24.0f) < 6.0f;
            p[0] = ink ? 20 : static_cast<uint8_t>(90 + id * 70 % 160);
            p[1] = ink ? 20 : static_cast<uint8_t>(90 + id * 40 % 160);
            p[2] = ink ? 40 : static_cast<uint8_t>(90 + id * 110 % 160);
            p[3] = r < 640.0f || frame ? 255 : 0;
        }
    }
    const ImageSource image{TextAtlas::image_key(id), kSide, kSide, px.data(), size_t(kSide) * 4};
    return atlas.place_image(image, side * s.scale_factor, side * s.scale_factor);
}

void push_large_picture(GlassScene& s, TextAtlas& atlas, uint32_t id, float x, float y, float side) {
    const auto place = place_picture(s, atlas, id, side);
    if (!place) return;
    PolySpriteInstance ps{};
    ps.x = x; ps.y = y; ps.w = side; ps.h = side;
    ps.opacity = 1.0f;
    ps.squircle_n = 2.0f;
    set_atlas_place(ps, *place);
    s.push_image_sprite(ps, place->texture);
}

// Effect packages (effects/*, each by its id): one alone, one that reads a picture, `progress` of the way
// through, one turned and faded, one that is not in the build, and a lens over the first two.
GlassScene scene_effects(TextAtlas& atlas, float progress) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const auto push = [&s](uint32_t effect, Rect at, std::initializer_list<uint32_t> colors, std::initializer_list<float> values,
                           float radius, float rotation, float opacity, const ImagePlace* picture) {
        EffectInstance e{};
        e.x = at.x; e.y = at.y; e.w = at.w; e.h = at.h;
        e.effect = effect;
        e.radius = radius;
        e.rotation = rotation;
        e.opacity = opacity;
        e.time_sec = 2.0f;
        float* to = &e.params[0][0];
        for (uint32_t c : colors) {
            const Vec4 v = hex_to_linear(c, 1.0f);
            *to++ = v.r; *to++ = v.g; *to++ = v.b; *to++ = 1.0f;
        }
        for (float v : values) *to++ = v;
        std::array<uint32_t, kEffectImages> images{};
        if (picture) {
            const float uv[4] = {picture->u0, picture->v0, picture->u1, picture->v1};
            std::memcpy(e.image_places[0], uv, sizeof(uv));
            e.image_serial = picture->texture != 0 ? picture->texture : picture->atlas_serial;
            images[0] = picture->texture;
        }
        s.push_effect(e, images);
    };
    const auto picture = place_picture(s, atlas, 1, 200.0f);
    push(0x6d6bb12cu, {20, 20, 320, 190}, {0x6B8CFF, 0xFF7AC6, 0xFFD36B, 0x7CF5D6, 0x8B5CFF}, {0.6f, 0.3f}, 24, 0.0f, 1.0f, nullptr); // fluid_gradient
    push(0xd1a3606au, {40, 230, 200, 200}, {0xFFB040}, {progress, 5.0f, 0.04f, 0.7f}, 20, 0.0f, 1.0f, picture ? &*picture : nullptr);   // dissolve
    push(0x93709c76u, {190, 420, 150, 150}, {0xFFD84A, 0x8F7BFF}, {0.6f, 0.6f, 0.3f}, 0, 0.5f, 0.7f, nullptr);                          // light_burst
    push(1u, {20, 460, 100, 100}, {}, {}, 0, 0.0f, 1.0f, nullptr);
    const uint32_t g = s.push_glass_bg(glass(120, 160, 160, 110, 40));
    s.push_glass_fg(g);
    return s;
}

// One picture `side` points wide with glass over it, and the same picture as a thumbnail.
GlassScene scene_large_picture(TextAtlas& atlas, float side) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    push_large_picture(s, atlas, 1, 30, 30, side);
    push_large_picture(s, atlas, 1, 30, 540, 80);
    const uint32_t g = s.push_glass_bg(glass(60, 230, 240, 64, 26));
    s.push_glass_fg(g);
    return s;
}

// Two pictures where the bound leaves room for one in full: the other is drawn with what is left.
// With `other`, a third takes the place of the first.
GlassScene scene_large_pictures_bounded(TextAtlas& atlas, bool other) {
    atlas.set_max_image_texture_bytes(size_t(8) << 20);
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    push_large_picture(s, atlas, other ? 3 : 1, 25, 10, 310);
    push_large_picture(s, atlas, 2, 25, 325, 310);
    return s;
}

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

// (m) The dock scene with a red bar in the page at `bar_y`, and the dark wallpaper if asked.
// A bar just above the dock is outside the dock's rectangle and inside what its blur reaches.
GlassScene scene_dock_with_bar(float bar_y, bool dark = false) {
    GlassScene s = new_scene();
    push_wallpaper(s, dark);
    push_page(s);
    if (bar_y >= 0.0f) s.push_quad(quad(60, bar_y, 240, 10, 0xDC2626, 1.0f, 4));
    push_dock(s);
    return s;
}

// (n) The page with a lens in the overlay at `lens_y`, and the dock under it if asked: one
// overlay glass that moves and one that stays.
GlassScene scene_lens_at(float lens_y, bool with_dock) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    push_page(s);
    if (with_dock) push_dock(s);
    s.active_layer = CompositorLayer::Overlay;
    const uint32_t l = s.push_glass_bg(glass(140, lens_y, 80, 80, 40, GlassSurfaceMode::Lens));
    s.push_glass_fg(l);
    return s;
}

// (o) A scene at another size: the same instances, seen through a viewport of w x h points.
GlassScene resized(GlassScene s, float w, float h) {
    s.viewport_w = w;
    s.viewport_h = h;
    return s;
}

// (p) The pointer somewhere else: every glass is lit from it.
GlassScene with_pointer(GlassScene s, float x, float y) {
    s.pointer_x = x;
    s.pointer_y = y;
    return s;
}

// (q) Overlapping content glasses (scene b: each reads a capture of the content under it) with
// the dock over them; `label` recolours a quad inside the first glass.
GlassScene scene_overlapping_content_under_dock(uint32_t label) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const uint32_t a = s.push_glass_bg(glass(30, 90, 260, 280, 30));
    s.push_quad(quad(50, 110, 220, 40, label, 0.85f, 12));
    s.push_glass_fg(a);
    const uint32_t b = s.push_glass_bg(glass(130, 290, 210, 230, 30));
    s.push_quad(quad(150, 310, 170, 40, 0x111827, 0.80f, 12));
    s.push_glass_fg(b);
    push_dock(s);
    return s;
}

// (r) Glyphs in every layer above the background: a JFA glyph glass and a line of text in the
// page, vibrant text in the overlay with a small glass. `text_x` moves the page's text.
GlassScene scene_glyphs(float text_x) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    s.push_quad(quad(20, 120, 320, 300, 0xF8FAFC, 1.0f, 24));
    s.push_jfa_glass(jfa_glyph(kGlyphRing, 132, 150, 96));
    s.push_mono_sprite(sprite(kGlyphText, text_x, 300, 160, 32, 0x0F172A, kSpriteVibrancyNone));
    s.active_layer = CompositorLayer::Overlay;
    const uint32_t g = s.push_glass_bg(glass(100, 360, 160, 48, 24));
    s.push_glass_fg(g);
    s.push_mono_sprite(sprite(kGlyphBar, 116, 380, 128, 16, 0xFFFFFF, kSpriteVibrancyAffordance));
    return s;
}

// `scene` as it is after every glyph was evicted from the atlas and put back `times` times: at the
// same places, each a new entry with a new serial.
GlassScene repacked(GlassScene scene, uint32_t times) {
    for (MonoSpriteInstance& sp : scene.mono_sprites) sp.atlas_serial += times * kGlyphCount;
    for (JfaGlassInstance& jg : scene.jfa_glasses) {
        if (jg.shape_kind == kJfaShapeGlyphMask) jg.atlas_serial += times * kGlyphCount;
    }
    return scene;
}

// (ac) Pictures and masks that need all of both atlas textures: four pictures, the last of which
// is `picture`, and sixteen masks, the last of which is `mask`. Another picture or mask takes the
// place of the one that is no longer drawn, and is drawn where that was: its instance differs in
// nothing but atlas_serial. The first picture is 2000 pixels wide and is reduced.
GlassScene scene_full_atlas(TextAtlas& atlas, uint32_t picture, uint32_t mask) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    s.push_quad(quad(20, 40, 320, 560, 0xF8FAFC, 1.0f, 24));
    const auto draw_picture = [&](uint32_t id, float x, float y) {
        const uint64_t key = TextAtlas::image_key(id);
        const GlyphEntry* entry = atlas.use(key);
        if (!entry) {
            const int w = id == 1 ? 2000 : 500, h = id == 1 ? 2000 : 500;
            std::vector<uint8_t> px(size_t(w) * h * 4);
            for (int py = 0; py < h; ++py) {
                for (int qx = 0; qx < w; ++qx) {
                    uint8_t* p = &px[(size_t(py) * w + qx) * 4];
                    const float u = (qx + 0.5f) / w - 0.5f, v = (py + 0.5f) / h - 0.5f;
                    // Rings, as many as the picture's number, over a colour of its own.
                    const bool ring = std::fmod(std::hypot(u, v) * 2.0f * (id + 1.0f), 1.0f) < 0.4f;
                    p[0] = ring ? 255 : static_cast<uint8_t>(40 + id * 90 % 200);
                    p[1] = ring ? 255 : static_cast<uint8_t>(40 + id * 50 % 200);
                    p[2] = ring ? 255 : static_cast<uint8_t>(40 + id * 130 % 200);
                    p[3] = 255;
                }
            }
            entry = atlas.insert_rgba_sprite(key, w, h, px.data(), size_t(w) * 4);
        }
        if (!entry) return;
        PolySpriteInstance ps{};
        ps.x = x; ps.y = y; ps.w = 140; ps.h = 140;
        ps.opacity = 1.0f;
        ps.radius = 16.0f;
        ps.squircle_n = 4.0f;
        set_atlas_place(ps, *entry);
        s.push_poly_sprite(ps);
    };
    draw_picture(1, 32, 56);
    draw_picture(2, 188, 56);
    draw_picture(3, 32, 208);
    draw_picture(picture, 188, 208);

    const auto use_mask = [&](uint32_t id) {
        const uint64_t key = TextAtlas::hashed_key(id);
        const GlyphEntry* entry = atlas.use(key);
        if (!entry) {
            // Vertical bars, as many as the mask's number says.
            constexpr int kSide = 500;
            std::vector<uint8_t> px(size_t(kSide) * kSide);
            for (int py = 0; py < kSide; ++py) {
                for (int qx = 0; qx < kSide; ++qx) {
                    const float t = std::fmod((qx + 0.5f) / kSide * (id % 4 + 1.0f), 1.0f);
                    px[size_t(py) * kSide + qx] = t > 0.2f && t < 0.8f && py > 40 && py < kSide - 40 ? 255 : 0;
                }
            }
            entry = atlas.insert_r8_glyph(key, kSide, kSide, 0, 0, 0, px.data());
        }
        return entry;
    };
    for (uint32_t id = 100; id < 115; ++id) use_mask(id);
    if (const GlyphEntry* entry = use_mask(mask)) {
        MonoSpriteInstance sp = sprite(kGlyphBar, 32, 372, 100, 100, 0x0F172A, kSpriteVibrancyNone);
        set_atlas_place(sp, *entry);
        s.push_mono_sprite(sp);
        JfaGlassInstance jg = jfa_glyph(kGlyphRing, 200, 372, 100);
        set_atlas_place(jg, *entry);
        s.push_jfa_glass(jg);
    }
    s.active_layer = CompositorLayer::Overlay;
    s.push_glass_fg(s.push_glass_bg(glass(100, 320, 160, 48, 24)));
    return s;
}

// (y) A long list scrolled by `scroll` points under the dock: 40 rows, each a shadow, a card
// with a thumbnail and a line of text (three batches a row), of which about seven are on screen.
// Off the screen as well: a frosted card and a JFA glyph glass in the list, 2000 points down,
// and a sheet parked below the screen in the overlay. What is off the screen is not planned
// (FramePlanner, "what cannot draw is not planned").
GlassScene scene_scrolled_list(float scroll, bool with_dock = true) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const uint32_t thumbs[6] = {0xF59E0B, 0x10B981, 0x3B82F6, 0xEC4899, 0x8B5CF6, 0x14B8A6};
    for (int i = 0; i < 40; ++i) {
        const float y = 40.0f + static_cast<float>(i) * 96.0f - scroll;
        ShadowInstance sh{};
        sh.x = 20; sh.y = y; sh.w = 320; sh.h = 80;
        sh.radius = 18; sh.blur = 8; sh.offset_y = 4;
        sh.color_a = 0.35f;
        sh.squircle_n = 4.0f;
        s.push_shadow(sh);
        s.push_quad(quad(20, y, 320, 80, 0xF8FAFC, 1.0f, 18));
        s.push_quad(quad(32, y + 12, 56, 56, thumbs[i % 6], 1.0f, 12));
        s.push_mono_sprite(sprite(kGlyphText, 100, y + 24, 160, 32, 0x0F172A, kSpriteVibrancyNone));
    }
    const float far_y = 2000.0f - scroll;
    const uint32_t card = s.push_glass_bg(glass(40, far_y, 280, 120, 28));
    s.push_quad(quad(60, far_y + 20, 80, 80, 0xFFFFFF, 1.0f, 16));
    s.push_glass_fg(card);
    s.push_jfa_glass(jfa_glyph(kGlyphRing, 132, far_y + 200.0f, 96));
    if (with_dock) push_dock(s);
    s.active_layer = CompositorLayer::Overlay;
    const uint32_t sheet = s.push_glass_bg(glass(0, kH + 60.0f, kW, 300, 36));
    s.push_quad(quad(150, kH + 76.0f, 60, 6, 0xFFFFFF, 0.6f, 3));
    s.push_glass_fg(sheet);
    return s;
}

// (aa) The dock over the wallpaper alone: nothing has been drawn over the background when the
// overlay starts, so the overlay reads the Background pyramid and nothing more is captured for
// it. `with_page` puts the page between them.
GlassScene scene_dock_over_wallpaper(bool with_page, float dock_dy = 0.0f) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    if (with_page) push_page(s);
    push_dock(s, dock_dy);
    return s;
}

// (ab) `count` frosted content glasses, each lying over the one before it (a chain): every
// glass after the first must see the one before, so each takes a capture of its own
// (PLAN.md A4, "overlapping content glasses"). `star` lays them all over the first one instead,
// apart from each other.
GlassScene scene_overlapping_glasses(int count, bool star = false) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const uint32_t tints[6] = {0xFFFFFF, 0xF59E0B, 0x10B981, 0x3B82F6, 0xEC4899, 0x8B5CF6};
    if (star) {
        const uint32_t base = s.push_glass_bg(glass(20, 60, 320, 520, 30));
        s.push_glass_fg(base);
        for (int i = 1; i < count; ++i) {
            const float x = 40.0f + static_cast<float>((i - 1) % 2) * 150.0f;
            const float y = 90.0f + static_cast<float>((i - 1) / 2) * 160.0f;
            const uint32_t g = s.push_glass_bg(glass(x, y, 130, 120, 24));
            s.push_quad(quad(x + 16, y + 16, 98, 28, tints[i % 6], 0.85f, 10));
            s.push_glass_fg(g);
        }
        return s;
    }
    for (int i = 0; i < count; ++i) {
        const float x = 20.0f + static_cast<float>(i) * 28.0f;
        const float y = 60.0f + static_cast<float>(i) * 78.0f;
        const uint32_t g = s.push_glass_bg(glass(x, y, 190, 150, 26));
        s.push_quad(quad(x + 16, y + 16, 150, 30, tints[i % 6], 0.85f, 10));
        s.push_glass_fg(g);
    }
    return s;
}

// (s) The page alone, no overlay.
GlassScene scene_page(uint32_t first_thumb = 0xF59E0B) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    push_page(s, first_thumb);
    return s;
}

// (ag) Gradients and corners that differ: linear with three stops across and slanted, radial, on
// boxes with a radius on some corners, turned, with a border over them, and a clip like that.
GlassScene scene_gradients() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const auto gradient = [](float x, float y, float w, float h, Corners corners) {
        GradientInstance g{};
        g.x = x; g.y = y; g.w = w; g.h = h;
        set_corners(g, corners);
        g.squircle_n = 4.0f;
        g.opacity = 1.0f;
        const float stops[3][4] = {{1.0f, 0.2f, 0.2f, 1.0f}, {1.0f, 0.9f, 0.2f, 1.0f}, {0.1f, 0.3f, 1.0f, 1.0f}};
        const float positions[3] = {0.0f, 0.3f, 1.0f};
        for (uint32_t i = 0; i < 3; ++i) {
            const Vec4 color{stops[i][0], stops[i][1], stops[i][2], stops[i][3]};
            set_gradient_stop(g, i, positions[i], gradient_stop(GradientMixing::Encoded, ColorModel::Light, color));
        }
        g.flags = 3u;
        g.line_x1 = w;
        return g;
    };
    s.push_gradient(gradient(30, 60, 300, 70, {30.0f, 0.0f, 30.0f, 0.0f}));
    GradientInstance slanted = gradient(30, 150, 140, 90, {24.0f, 24.0f, 0.0f, 0.0f});
    slanted.line_y1 = slanted.h;
    slanted.rotation = 0.2f;
    s.push_gradient(slanted);
    GradientInstance radial = gradient(200, 150, 130, 90, {20.0f});
    radial.flags |= kGradientRadialBit;
    radial.line_x0 = 65; radial.line_y0 = 45; radial.line_x1 = 65; radial.line_y1 = 45;
    set_gradient_stop(radial, 2, 1.0f, {0.0f, 0.0f, 0.0f, 0.0f});
    s.push_gradient(radial);

    ShadowInstance sh{};
    sh.x = 30; sh.y = 270; sh.w = 130; sh.h = 90;
    set_corners(sh, {40.0f, 6.0f, 40.0f, 6.0f});
    sh.blur = 16; sh.offset_y = 8; sh.color_a = 0.5f; sh.squircle_n = 4.0f;
    s.push_shadow(sh);
    QuadInstance q = quad(30, 270, 130, 90, 0xFFFFFF, 0.9f, 0);
    set_corners(q, {40.0f, 6.0f, 40.0f, 6.0f});
    q.edge_width = 3.0f; q.edge_r = 0.9f; q.edge_a = 1.0f;
    s.push_quad(q);
    const uint32_t clip = s.push_clip({200, 270, 130, 90}, {0.0f, 45.0f, 0.0f, 45.0f});
    QuadInstance cut = quad(190, 260, 150, 110, 0x10B981);
    cut.clip_id = clip;
    s.push_quad(cut);
    GlassInstance corner_glass = glass(30, 390, 300, 110, 0);
    set_corners(corner_glass, {50.0f, 12.0f, 50.0f, 12.0f});
    s.push_glass_fg(s.push_glass_bg(corner_glass));
    return s;
}

// (ah) Two cards that fade, each with a shadow, a panel and a bar on it: as one on the left, and
// with the opacity on each thing on the right, where the panel shows through the bar.
GlassScene scene_groups(float opacity) {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const auto card = [&s](float x) {
        ShadowInstance sh{};
        sh.x = x; sh.y = 150; sh.w = 130; sh.h = 160;
        sh.radius = 24; sh.blur = 20; sh.offset_y = 8; sh.color_a = 0.6f; sh.squircle_n = 4.0f;
        s.push_shadow(sh);
        s.push_quad(quad(x, 150, 130, 160, 0xFFFFFF, 1.0f, 24));
        s.push_quad(quad(x + 20, 200, 90, 60, 0x111827, 1.0f, 12));
    };
    s.begin_group(opacity);
    card(30);
    s.end_group();
    GlassScene right = new_scene();
    std::swap(right, s);
    s.active_layer = CompositorLayer::Content;
    s.begin_group(opacity);
    card(200);
    s.end_group();
    s.dissolve_groups(/*all=*/true);
    std::swap(right, s);
    for (const auto& shadow : right.shadows) s.push_shadow(shadow);
    for (const auto& q : right.quads) s.push_quad(q);
    return s;
}

// (ai) What a group can be: every blend mode on a card of six colors, a mask with a soft edge over a card that lies over
// itself, and other colors: gray, inverted, and an alpha made of the brightness.
GlassScene scene_group_looks() {
    GlassScene s = new_scene();
    push_wallpaper(s);
    s.active_layer = CompositorLayer::Content;
    const auto swatches = [&s](float x, float y, float w, float h) {
        const uint32_t colors[] = {0xFF3B30, 0xFFCC00, 0x34C759, 0x007AFF, 0x808080, 0xFFFFFF};
        for (int i = 0; i < 6; ++i) s.push_quad(quad(x + i * w / 6, y, w / 6, h, colors[i], 1.0f, 0));
    };
    const auto with = [&s](BlendMode mode, const auto& draw) {
        GroupLook look = kPlainGroupLook;
        look.blend = static_cast<uint32_t>(mode);
        s.begin_group(look);
        draw();
        s.end_group();
    };
    for (uint32_t mode = 0; mode <= static_cast<uint32_t>(BlendMode::PlusLighter); ++mode) {
        const float x = 12.0f + static_cast<float>(mode % 4) * 92.0f, y = 20.0f + static_cast<float>(mode / 4) * 60.0f;
        s.begin_group(1.0f);
        swatches(x, y, 78, 36);
        with(static_cast<BlendMode>(mode), [&] {
            s.push_quad(quad(x + 6, y + 14, 66, 14, 0xFF9500, 1.0f, 0));
            s.push_quad(quad(x + 6, y + 28, 66, 14, 0x5856D6, 0.6f, 0));
        });
        s.end_group();
    }
    s.begin_group(0.9f);
    swatches(20, 400, 160, 120);
    s.push_quad(quad(50, 420, 100, 40, 0x111827, 1.0f, 12));
    with(BlendMode::DestinationIn, [&] {
        ShadowInstance soft{};
        soft.x = 50; soft.y = 430; soft.w = 100; soft.h = 60;
        soft.radius = 30; soft.blur = 24; soft.color_a = 1.0f; soft.squircle_n = 4.0f;
        s.push_shadow(soft);
    });
    s.end_group();
    const float recolors[3][20] = {
        {0.2126f, 0.2126f, 0.2126f, 0, 0.7152f, 0.7152f, 0.7152f, 0, 0.0722f, 0.0722f, 0.0722f, 0, 0, 0, 0, 1, 0, 0, 0, 0},
        {-1, 0, 0, 0, 0, -1, 0, 0, 0, 0, -1, 0, 0, 0, 0, 1, 1, 1, 1, 0},
        {0, 0, 0, 0.2126f, 0, 0, 0, 0.7152f, 0, 0, 0, 0.0722f, 0, 0, 0, 0, 0, 0, 0, 0},
    };
    for (int i = 0; i < 3; ++i) {
        GroupLook look = kPlainGroupLook;
        look.recolors = 1;
        std::memcpy(look.recolor, recolors[i], sizeof(look.recolor));
        s.begin_group(look);
        swatches(200, 400 + i * 45, 160, 36);
        s.end_group();
    }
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
    // With `planned`: let the planner keep layers between frames
    // (IGlassRenderer::set_frame_plan_retained). `--planned` alone draws every frame in full.
    bool retained = false;
    // Render every sequence on the three paths (default, planned in full, planned with
    // retained layers), each with its own renderer, and write what each frame asked of the
    // GPU on each to this file.
    std::string work;
};

// What is done to the renderer of a sequence before a frame.
enum class Before {
    Nothing,
    // The whole atlas is uploaded again, as after every glyph was put into it anew (repacked()).
    RepackAtlas,
    // The renderer is switched to its default path, or back to the frame plan
    // (IGlassRenderer::set_use_frame_plan). Only for the renderer under test of a planned run.
    UseDefaultPath,
    UseFramePlan,
};

struct Frame {
    std::string name;
    GlassScene scene;
    Before before = Before::Nothing;
    // Builds the scene in the atlas of the renderer it is drawn by, as a host does, instead of
    // `scene`: what is evicted and what takes its place is then the atlas's own doing.
    std::function<GlassScene(TextAtlas&)> build;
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
    std::vector<std::string> work_lines;

    struct Session {
        Glyphs glyphs;
        std::unique_ptr<IGlassRenderer> renderer;
    };

    std::unique_ptr<Session> new_session() { return new_session(opt.planned, opt.retained); }

    std::unique_ptr<Session> new_session(bool planned, bool retained) {
        auto s = std::make_unique<Session>();
        s->renderer = create_vulkan_renderer(opt.spv_dir, nullptr);
        if (s->renderer) {
            s->renderer->set_use_frame_plan(planned);
            s->renderer->set_frame_plan_retained(retained);
            s->renderer->set_measure_frame_work(true);
        }
        if (!s->renderer) {
            std::fprintf(stderr,
                         "create_vulkan_renderer failed. Is VK_ICD_FILENAMES set to a software Vulkan ICD, and does "
                         "%s hold the .spv files of tools/compile_shaders.mjs?\n",
                         opt.spv_dir.c_str());
            std::exit(2);
        }
        return s;
    }

    static GlassScene scene_of(const Frame& frame, Session& session) {
        if (!frame.build) return frame.scene;
        session.glyphs.atlas.begin_frame();
        GlassScene scene = frame.build(session.glyphs.atlas);
        if (session.glyphs.atlas.wants_frame()) {
            // A host builds another frame then; here that is the one that is drawn.
            session.glyphs.atlas.begin_frame();
            scene = frame.build(session.glyphs.atlas);
        }
        if (session.glyphs.atlas.shortfall().count != 0) {
            std::fprintf(stderr, "%s: the atlas has no room for what the frame draws\n", frame.name.c_str());
            std::exit(2);
        }
        return scene;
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
        char buf[240];
        std::snprintf(buf, sizeof(buf), "%s %ux%u mean=%.2f,%.2f,%.2f hash=%016llx", name.c_str(), img.w, img.h, m.r, m.g, m.b,
                      static_cast<unsigned long long>(hash_of(img)));
        stat_lines.emplace_back(buf);
        std::printf("  %s\n", buf);
        images[name] = img;
    }

    static std::string plan_summary(FramePlanner& planner, const GlassScene& scene, bool first) {
        FramePlanInputs in;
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

    static void apply(Before before, Session& session, bool under_test) {
        switch (before) {
            case Before::Nothing: break;
            case Before::RepackAtlas: session.glyphs.atlas.mark_all_dirty(); break;
            case Before::UseDefaultPath: if (under_test) session.renderer->set_use_frame_plan(false); break;
            case Before::UseFramePlan: if (under_test) session.renderer->set_use_frame_plan(true); break;
        }
    }

    // One line of the work table: what the session's renderer was asked for by its last frame.
    void work_line(const std::string& name, const char* path, Session& session) {
        const IGlassRenderer& r = *session.renderer;
        const FrameWork w = r.last_frame_work();
        char steps[16] = "-";
        if (r.uses_frame_plan()) std::snprintf(steps, sizeof(steps), "%u", r.last_frame_plan_stats().steps);
        char buf[320];
        std::snprintf(buf, sizeof(buf),
                      "%s work %s steps=%s batch_draws=%u captures=%u blur_passes=%u passes=%u pass_px=%llu draw_calls=%u copies=%u copy_px=%llu",
                      name.c_str(), path, steps, w.batch_draws, w.captures, w.blur_passes, w.passes,
                      static_cast<unsigned long long>(w.pass_px), w.draw_calls, w.copies, static_cast<unsigned long long>(w.copy_px));
        work_lines.emplace_back(buf);
    }

    void run(const Sequence& seq) {
        if (!wanted(seq.name)) return;
        std::printf("%s\n", seq.name.c_str());
        auto session = new_session();
        // The default path, frame after frame like `session`, to compare the planned path with.
        std::unique_ptr<Session> old_path;
        if (opt.planned && !opt.versus_old.empty()) old_path = new_session(false, false);
        // The three paths side by side, for the work table.
        std::unique_ptr<Session> work_old, work_full, work_kept;
        if (!opt.work.empty()) {
            work_old = new_session(false, false);
            work_full = new_session(true, false);
            work_kept = new_session(true, true);
        }
        FramePlanner planner;
        for (size_t i = 0; i < seq.frames.size(); ++i) {
            const Frame& f = seq.frames[i];
            const std::string name = seq.frames.size() == 1 ? seq.name : seq.name + "." + f.name;
            apply(f.before, *session, opt.planned);
            const GlassScene scene = scene_of(f, *session);
            const Image img = render(*session, scene, name);
            record(name, img);
            if (opt.planned && session->renderer->uses_frame_plan()) {
                const FramePlanStats st = session->renderer->last_frame_plan_stats();
                char buf[360];
                int n = std::snprintf(buf, sizeof(buf),
                                      "%s executed steps=%u draws=%u captures=%u blur_passes=%u jfa_fields=%u scene_passes=%u background=%s",
                                      name.c_str(), st.steps, st.draws, st.captures, st.blur_passes, st.jfa_fields, st.scene_passes,
                                      st.background_kept ? "kept" : "drawn");
                if (opt.retained) {
                    const char* shown = st.presented == static_cast<uint32_t>(FrameTarget::Content)
                                            ? "content"
                                            : st.presented == static_cast<uint32_t>(FrameTarget::Composite) ? "composite" : "scene";
                    std::snprintf(buf + n, sizeof(buf) - static_cast<size_t>(n), " target_copies=%u damage_rects=%u damage_px=%llu shown=%s",
                                  st.target_copies, st.damage_rects, static_cast<unsigned long long>(st.damage_px), shown);
                }
                stat_lines.emplace_back(buf);
                std::printf("    %s\n", buf + name.size() + 1);
            } else if (opt.planned) {
                stat_lines.push_back(name + " executed by the default path");
                std::printf("    executed by the default path\n");
            } else {
                std::printf("    %s\n", plan_summary(planner, scene, i == 0).c_str());
            }
            if (old_path) {
                apply(f.before, *old_path, false);
                const Image old_img = render(*old_path, scene_of(f, *old_path), name + ".old");
                const Diff d = diff_of(img, old_img);
                std::printf("    old vs planned: %s\n", describe(d).c_str());
                versus_lines.push_back(name + " old-vs-planned " + describe(d));
                if (!opt.keep_fresh) std::remove((opt.out_dir + "/" + name + ".old.png").c_str());
            }
            if (work_old) {
                const std::pair<const char*, Session*> paths[] = {{"default", work_old.get()}, {"planned-full", work_full.get()}, {"planned-retained", work_kept.get()}};
                Image kept_img, full_img;
                for (const auto& [label, s] : paths) {
                    apply(f.before, *s, false);
                    const Image w = render(*s, scene_of(f, *s), name + ".work");
                    std::remove((opt.out_dir + "/" + name + ".work.png").c_str());
                    work_line(name, label, *s);
                    if (s == work_full.get()) full_img = w;
                    if (s == work_kept.get()) kept_img = w;
                }
                work_lines.push_back(name + " work planned-retained-vs-planned-full " + describe(diff_of(kept_img, full_img)));
            }
            if (i == 0) continue;
            // The same scene from a renderer that holds nothing; on the frame plan, one that
            // also keeps nothing (every frame in full), whatever path the frame was drawn by.
            auto fresh = new_session(opt.planned, false);
            // What was done to the atlas before this frame and the ones before it.
            for (size_t k = 0; k <= i; ++k) {
                const Before b = seq.frames[k].before;
                if (k == i && b == Before::RepackAtlas) apply(b, *fresh, false);
            }
            const Image ref = render(*fresh, scene_of(f, *fresh), name + ".fresh");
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
    s.push_back({"f_jfa_clipped", {{"f1", scene_jfa_clipped()}}});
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
    // What a renderer that keeps layers between frames must get right (PLAN.md A4 stage 4).
    s.push_back({"m_seq_nothing_changes", {{"f1", scene_dock()}, {"f2_same", scene_dock()}, {"f3_same", scene_dock()}}});
    s.push_back({"n_seq_page_alone", {{"f1", scene_page()}, {"f2_same", scene_page()}, {"f3_thumb", scene_page(0xDC2626)}, {"f4_same", scene_page(0xDC2626)}}});
    s.push_back({"o_seq_lens_crosses",
                 {{"f1_y520", scene_lens_at(520, false)}, {"f2_y440", scene_lens_at(440, false)}, {"f3_y360", scene_lens_at(360, false)},
                  {"f4_y280", scene_lens_at(280, false)}, {"f5_y200", scene_lens_at(200, false)}, {"f6_y120", scene_lens_at(120, false)},
                  {"f7_y40", scene_lens_at(40, false)}, {"f8_y40_same", scene_lens_at(40, false)}}});
    s.push_back({"p_seq_lens_moves_dock_stays",
                 {{"f1_y60", scene_lens_at(60, true)}, {"f2_y180", scene_lens_at(180, true)}, {"f3_y300", scene_lens_at(300, true)},
                  {"f4_y420_near_dock", scene_lens_at(420, true)}, {"f5_y500_on_dock", scene_lens_at(500, true)}}});
    s.push_back({"q_seq_content_near_overlay",
                 {{"f1", scene_dock_with_bar(-1)}, {"f2_bar_far", scene_dock_with_bar(70)}, {"f3_bar_above_dock", scene_dock_with_bar(508)},
                  {"f4_bar_under_dock", scene_dock_with_bar(560)}, {"f5_bar_below_dock", scene_dock_with_bar(618)},
                  {"f6_bar_gone", scene_dock_with_bar(-1)}}});
    s.push_back({"r_seq_wallpaper_changes",
                 {{"f1", scene_dock_with_bar(-1)}, {"f2_dark", scene_dock_with_bar(-1, true)}, {"f3_dark_same", scene_dock_with_bar(-1, true)},
                  {"f4_light_and_bar", scene_dock_with_bar(70)}}});
    s.push_back({"s_seq_resize",
                 {{"f1", scene_dock()}, {"f2_smaller", resized(scene_dock(), 300, 560)}, {"f3_smaller_thumb", resized(scene_dock(0.0f, 0xDC2626), 300, 560)},
                  {"f4_back", scene_dock(0.0f, 0xDC2626)}, {"f5_dock_up", scene_dock(-40.0f, 0xDC2626)}}});
    s.push_back({"t_seq_atlas_repacked",
                 {{"f1", scene_glyphs(100)}, {"f2_repacked", repacked(scene_glyphs(100), 1), Before::RepackAtlas}, {"f3_text_moves", repacked(scene_glyphs(60), 1)},
                  {"f4_repacked_and_moved", repacked(scene_glyphs(140), 2), Before::RepackAtlas}}});
    s.push_back({"u_seq_path_switched",
                 {{"f1", scene_dock()}, {"f2_dock_up", scene_dock(-40.0f)}, {"f3_default_path_dock_back", scene_dock(), Before::UseDefaultPath},
                  {"f4_default_path_thumb", scene_dock(0.0f, 0xDC2626)}, {"f5_frame_plan_dock_up", scene_dock(-40.0f, 0xDC2626), Before::UseFramePlan},
                  {"f6_thumb_back", scene_dock(-40.0f)}, {"f7_same", scene_dock(-40.0f)}}});
    s.push_back({"v_seq_pointer_moves",
                 {{"f1", with_pointer(scene_dock(), 0.2f, 0.2f)}, {"f2_pointer", with_pointer(scene_dock(), 0.8f, 0.6f)},
                  {"f3_pointer_card", with_pointer(scene_card(), 0.8f, 0.6f)}, {"f4_card_pointer", with_pointer(scene_card(), 0.3f, 0.9f)}}});
    s.push_back({"w_seq_overlapping_content",
                 {{"f1", scene_overlapping_content_under_dock(0xFFFFFF)}, {"f2_label", scene_overlapping_content_under_dock(0xDC2626)},
                  {"f3_same", scene_overlapping_content_under_dock(0xDC2626)}}});
    s.push_back({"x_seq_overlay_comes_and_goes",
                 {{"f1_page", scene_page()}, {"f2_dock", scene_dock()}, {"f3_page", scene_page()}, {"f4_dock_thumb", scene_dock(0.0f, 0xDC2626)},
                  {"f5_vibrant", scene_overlay_vibrant(2)}, {"f6_vibrant_no_glass", scene_overlay_vibrant(0)}}});
    // What is off the screen (the planner culls; PLAN.md A2 #2).
    s.push_back({"y_offscreen_list", {{"f1", scene_scrolled_list(0)}}});
    s.push_back({"y_seq_list_scrolls",
                 {{"f1_top", scene_scrolled_list(0)}, {"f2_300", scene_scrolled_list(300)}, {"f3_324", scene_scrolled_list(324)},
                  {"f4_1500", scene_scrolled_list(1500)}, {"f5_1500_same", scene_scrolled_list(1500)},
                  {"f6_glass_card_in_view", scene_scrolled_list(1700)}, {"f7_no_dock", scene_scrolled_list(1700, false)}}});
    // An overlay over the bare background reads the Background pyramid.
    s.push_back({"aa_seq_dock_over_wallpaper",
                 {{"f1", scene_dock_over_wallpaper(false)}, {"f2_dock_up", scene_dock_over_wallpaper(false, -120.0f)},
                  {"f3_page_arrives", scene_dock_over_wallpaper(true, -120.0f)}, {"f4_page_gone", scene_dock_over_wallpaper(false, -120.0f)},
                  {"f5_dock_back", scene_dock_over_wallpaper(false)}}});
    // Content glasses over one another: one capture for each after the first.
    s.push_back({"ab_overlapping_2", {{"f1", scene_overlapping_glasses(2)}}});
    s.push_back({"ab_overlapping_3", {{"f1", scene_overlapping_glasses(3)}}});
    s.push_back({"ab_overlapping_6", {{"f1", scene_overlapping_glasses(6)}}});
    s.push_back({"ab_overlapping_star_5", {{"f1", scene_overlapping_glasses(5, /*star=*/true)}}});
    // The atlas's own eviction: a place changes hands under an instance that is otherwise the same.
    const auto full_atlas = [](uint32_t picture, uint32_t mask) {
        return [=](TextAtlas& atlas) { return scene_full_atlas(atlas, picture, mask); };
    };
    s.push_back({"ac_seq_atlas_evicts",
                 {{"f1", {}, Before::Nothing, full_atlas(4, 200)}, {"f2_other_picture", {}, Before::Nothing, full_atlas(5, 200)},
                  {"f3_other_mask", {}, Before::Nothing, full_atlas(5, 201)}, {"f4_same", {}, Before::Nothing, full_atlas(5, 201)},
                  {"f5_first_ones_return", {}, Before::Nothing, full_atlas(4, 200)}}});
    s.push_back({"ad_transformed_cards", {{"f1", scene_transformed_cards()}}});
    s.push_back({"ad_seq_clip_turns",
                 {{"f1", scene_glass_in_turned_clip(0.0f)}, {"f2_turned", scene_glass_in_turned_clip(0.6f)},
                  {"f3_same", scene_glass_in_turned_clip(0.6f)}, {"f4_back", scene_glass_in_turned_clip(0.0f)}}});
    s.push_back({"ag_gradients_and_corners", {{"f1", scene_gradients()}}});
    s.push_back({"ai_group_looks", {{"f1", scene_group_looks()}}});
    s.push_back({"ah_seq_group_fades",
                 {{"f1", scene_groups(0.5f)}, {"f2_fainter", scene_groups(0.25f)}, {"f3_same", scene_groups(0.25f)}, {"f4_opaque", scene_groups(1.0f)}}});
    const auto large_picture = [](float side) {
        return [=](TextAtlas& atlas) { return scene_large_picture(atlas, side); };
    };
    const auto large_pictures = [](bool other) {
        return [=](TextAtlas& atlas) { return scene_large_pictures_bounded(atlas, other); };
    };
    // Grows past the size a sprite of the atlas is enough for, and shrinks again.
    s.push_back({"ae_seq_large_picture",
                 {{"f1_sprite", {}, Before::Nothing, large_picture(250)}, {"f2_own_texture", {}, Before::Nothing, large_picture(300)},
                  {"f3_same", {}, Before::Nothing, large_picture(300)}, {"f4_sprite_again", {}, Before::Nothing, large_picture(250)},
                  {"f5_lost_textures", {}, Before::RepackAtlas, large_picture(300)}}});
    s.push_back({"ae_seq_large_pictures_bounded",
                 {{"f1", {}, Before::Nothing, large_pictures(false)}, {"f2_other", {}, Before::Nothing, large_pictures(true)},
                  {"f3_same", {}, Before::Nothing, large_pictures(true)}}});
    const auto effects = [](float progress) {
        return [=](TextAtlas& atlas) { return scene_effects(atlas, progress); };
    };
    s.push_back({"ai_seq_effects",
                 {{"f1", {}, Before::Nothing, effects(0.3f)}, {"f2_on", {}, Before::Nothing, effects(0.6f)}, {"f3_same", {}, Before::Nothing, effects(0.6f)}}});
    return s;
}

int usage() {
    std::fprintf(stderr,
                 "usage: native_golden --spv <dir of .spv> --out <dir> [--only <substring>]\n"
                 "                     [--write-golden <file>] [--check <file>] [--no-fresh-png]\n"
                 "                     [--planned [--retained] [--versus-old <file>]] [--work <file>]\n");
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
        else if (a == "--retained") r.opt.planned = r.opt.retained = true;
        else if (a == "--work") r.opt.work = value();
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

    if (!r.opt.work.empty()) {
        std::ofstream f(r.opt.work);
        for (const auto& l : r.work_lines) f << l << "\n";
        std::printf("wrote %s\n", r.opt.work.c_str());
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
