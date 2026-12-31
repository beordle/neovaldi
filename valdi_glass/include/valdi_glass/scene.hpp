#pragma once

#include <array>
#include <cmath>
#include <cstdint>
#include <string>
#include <vector>

// The enums, flag bits and limits the scene shares with the shader, the Web compositor and the
// component library. Generated from abi/scene_abi.json; see tools/gen_scene_abi.mjs.
#include "valdi_glass/scene_abi.hpp"

namespace valdi_glass {

struct Vec2 {
    float x = 0.0f;
    float y = 0.0f;
};

struct Vec4 {
    float r = 0.0f;
    float g = 0.0f;
    float b = 0.0f;
    float a = 1.0f;
};

struct Rect {
    float x = 0.0f;
    float y = 0.0f;
    float w = 0.0f;
    float h = 0.0f;
};

// The box around a rectangle turned by `rotation` radians about its centre.
inline Rect turned_bounds(const Rect& r, float rotation) {
    if (rotation == 0.0f) return r;
    const float c = std::fabs(std::cos(rotation));
    const float s = std::fabs(std::sin(rotation));
    const float w = r.w * c + r.h * s;
    const float h = r.w * s + r.h * c;
    return {r.x + (r.w - w) * 0.5f, r.y + (r.h - h) * 0.5f, w, h};
}

// Linear RGBA color helper (converts sRGB 0..1 to linear light for RGBA16F compositing).
Vec4 srgb_to_linear(float r, float g, float b, float a = 1.0f);
Vec4 hex_to_linear(uint32_t rgb_hex, float a = 1.0f);

// The corners of a rectangle: the radius of the largest and, in `shrink`, how much smaller each one
// is, in 255ths of it, a byte for each from the top left clockwise. 0 when they are all alike,
// which is what a plain radius converts to. corner_radius in shaders/valdi_glass.wgsl reads it.
struct Corners {
    float radius = 0.0f;
    uint32_t shrink = 0;

    constexpr Corners() = default;
    constexpr Corners(float r) : radius(r) {} // NOLINT: a radius is the corners of a rectangle
    // Top left, top right, bottom right, bottom left.
    constexpr Corners(float tl, float tr, float br, float bl) {
        const float each[4] = {tl, tr, br, bl};
        for (float r : each) radius = r > radius ? r : radius;
        if (radius <= 0.0f) return;
        for (int i = 0; i < 4; ++i) {
            const float kept = each[i] > 0.0f ? each[i] / radius : 0.0f;
            shrink |= static_cast<uint32_t>((1.0f - kept) * 255.0f + 0.5f) << (i * 8);
        }
    }

    constexpr float at(int corner) const {
        return radius * (1.0f - static_cast<float>((shrink >> (corner * 8)) & 255u) / 255.0f);
    }
};

// Writes the corners of an instance that has them.
template <typename Instance>
constexpr void set_corners(Instance& instance, const Corners& corners) {
    instance.radius = corners.radius;
    instance.corners = corners.shrink;
}

// GPU-aligned (16-byte) instanced primitives inspired by Zed GPUI & Apple RenderBox.
//
// The shader declares each of these structs again and the Web compositor reads them out of Wasm
// memory, so their layout is part of abi/scene_abi.json: to add, move or retype a member, change
// it here, there and in shaders/valdi_glass.wgsl, then run tools/gen_scene_abi.mjs. The build
// fails on a struct that does not match (scene_abi_check.hpp, included at the end of this file).
struct alignas(16) QuadInstance {
    float x, y, w, h;                  // bounds in logical points
    float fill_r, fill_g, fill_b, fill_a;
    float fill2_r, fill2_g, fill2_b, fill2_a; // bottom/end gradient color (same as fill if solid)
    float edge_r, edge_g, edge_b, edge_a;     // the border of a Fill; the glow of a Glow
    float radius;                      // with `corners`, see set_corners
    float squircle_n;                  // 2.0 = circular, ~4.0 = Apple continuous squircle
    float rotation = 0.0f;             // radians about the centre of the bounds
    float edge_width;                  // Fill: the border's width, inside the outline. Glow, Beam: how far the light reaches outside it
    uint32_t clip_id;
    uint32_t flags = 0;                // bit field, see QuadFlags in scene_abi.hpp
    uint32_t corners = 0;
    float phase = 0.0f;                // EdgeLight animation phase in radians (0 = pointer-coupled)
};

// What a quad draws is stated once, by whoever builds the scene. The frame planner, the renderers
// and the shader read the flags; none of them looks at the sign of a width, at a curvature or at
// an angle to work it out.
constexpr QuadMode quad_mode(const QuadInstance& q) {
    return static_cast<QuadMode>((q.flags >> kQuadModeShift) & kQuadModeMask);
}

constexpr void set_quad_mode(QuadInstance& q, QuadMode mode) {
    q.flags = (q.flags & ~(kQuadModeMask << kQuadModeShift)) | (static_cast<uint32_t>(mode) << kQuadModeShift);
}

struct alignas(16) ShadowInstance {
    float x, y, w, h;
    float radius;
    float blur;
    float offset_x;
    float offset_y;
    float color_r, color_g, color_b, color_a;
    uint32_t corners = 0;
    float squircle_n;
    uint32_t clip_id;
    float rotation = 0.0f;
};

struct alignas(16) MonoSpriteInstance {
    float x, y, w, h;
    float u0, v0, u1, v1;
    float color_r, color_g, color_b, color_a;
    uint32_t clip_id;
    float rotation = 0.0f;
    uint32_t vibrancy = kSpriteVibrancyNone;
    uint32_t atlas_serial = 0;         // which picture is at u0..v1 (GlyphEntry::serial, set_atlas_place); no shader reads it
};

// Full-color RGBA sprite (photos, avatars, app icons, color emoji) with analytic Squircle clipping.
struct alignas(16) PolySpriteInstance {
    float x, y, w, h;
    float u0, v0, u1, v1;
    float opacity;
    float radius;
    float squircle_n;
    uint32_t clip_id;
    float rotation = 0.0f;
    uint32_t atlas_serial = 0;         // as on MonoSpriteInstance, or the id of an image texture; 0 with an external texture
    uint32_t corners = 0;
    uint32_t flags = 0;
};

// Liquid Glass region rendered via the Apple 26 Two-Layer Sandwich RGBA16F pipeline:
//   Pass 1 (GlassBg): Dual Kawase pyramid + SDF (analytic or JFA) + Outer-Bevel refraction
//                     + 3x4 Linear Vibrancy Color Matrix + internal edge caustic (UNDER children)
//   Pass 2 (Content): Normal Quads / Glyphs / PolySprites / nested Views drawn INSIDE the glass
//   Pass 3 (GlassFg): Narrow Inner-Bevel dual-light (pointer-reactive key+fill) Fresnel specular rim
//                     with EDR (>1.0) headroom + subtle inner rim shadow + outer light-mode hairline (OVER children)
struct alignas(16) GlassInstance {
    float x, y, w, h;
    float radius;                      // squircle radius, with `corners`
    float bevel_width;                 // outer refractive bevel width in points (e.g. 18..28)
    float refract_strength;            // optical refraction displacement in points (e.g. 14..26)
    float blur_lod;                    // continuous blur mipmap LOD (0..4)
    float tint_r, tint_g, tint_b, tint_a; // linear tint overlay
    float rim_intensity;               // Fresnel specular edge highlight strength
    float saturation;                  // 3x4 linear vibrancy saturation boost (e.g. 1.25..1.6)
    float squircle_n;                  // continuous curvature exponent (~4.0)
    uint32_t merge_group;              // elements sharing merge_group > 0 flow together, see merge_radius
    float inner_bevel_width;           // narrow inner bevel for crisp specular rim & caustic (e.g. 4..8)
    float vibrancy_lift;               // linear luminance lift bias in 3x4 color matrix (e.g. 0.01..0.04)
    float edr_specular_gain;           // EDR specular headroom multiplier (>1.0 glows on XDR)
    float inner_shadow_strength;       // subtle inner rim shadow for physical glass thickness
    float outer_stroke_alpha;          // Light-Mode subtle cool-grey hairline outer rim (e.g. 0.14 on white)
    float vel_x, vel_y;                // spring velocity for subtle liquid squish deformation
    uint32_t flags;                    // bit field, see pack_glass_flags
    uint32_t clip_id = 0;              // a whole word, as on every other instance: a scene has as many clips as it needs
    float roughness = 0.0f;            // of the face: 0 polished, 1 ground glass, which scatters what is behind it and shows its grain
    float body_inset = 0.0f;           // its body (tint, blur, roughness) comes in over this many points from the edge, which is left bare
    uint32_t corners = 0;
    float merge_radius = 16.0f;        // of the fillet between it and the others of its merge_group
    uint32_t _pad0 = 0, _pad1 = 0, _pad2 = 0;
};

// The material part of the flags: what a glass is made of, without where it sits.
constexpr uint32_t make_glass_material_flags(GlassProfile profile, uint32_t frost_grain_level = 0, bool zero_dispersion = false) {
    return (static_cast<uint32_t>(profile) << kGlassProfileShift) |
           ((frost_grain_level & kGlassFrostGrainMask) << kGlassFrostGrainShift) |
           ((zero_dispersion ? 1u : 0u) << kGlassZeroDispersionShift);
}

// How a glass is drawn is stated once, by whoever builds the scene, with the three functions
// below. The frame planner, the renderers and the shader read the flags; none of them compares a
// blur, a gain or a size with a limit to work out a mode again.

// The default for content that states no `glassMode`: a glass blurred less than
// kLegacyLensBlurLimit is a lens. This is the only comparison of a blur with that limit. It is
// made in float, so a blur of exactly the limit (the kit's slider thumb) is frosted.
constexpr bool legacy_glass_is_lens(float blur_lod) {
    return blur_lod < kLegacyLensBlurLimit;
}

// The mode of a glass that is a lens or not, and sits on another glass or not. A lens stays a
// lens wherever it sits; a frosted glass on another glass is a platter.
constexpr GlassSurfaceMode place_glass_surface(bool lens, bool nested) {
    return lens ? GlassSurfaceMode::Lens : (nested ? GlassSurfaceMode::Platter : GlassSurfaceMode::Frosted);
}

// The flags that say on which side of a limit a magnitude of the glass lies, compared in float:
// PressBloom above kPressBloomOnsetGain (a gain of exactly that has no bloom), Compact up to and
// including kCompactGlassMaxSide.
constexpr uint32_t glass_magnitude_flags(float w, float h, float edr_specular_gain) {
    return (edr_specular_gain > kPressBloomOnsetGain ? kGlassPressBloomBit : 0u) |
           ((w < h ? w : h) <= kCompactGlassMaxSide ? kGlassCompactBit : 0u);
}

constexpr uint32_t pack_glass_flags(uint32_t material_flags, GlassSurfaceMode mode, bool nested) {
    return (nested ? kGlassNestedBit : 0u) | (material_flags & kGlassMaterialMask) |
           (static_cast<uint32_t>(mode) << kGlassSurfaceModeShift);
}

// Writes the flags of `g`, whose bounds and specular gain are already set. Its clip is its
// clip_id member, which this leaves alone.
constexpr void set_glass_flags(GlassInstance& g, uint32_t material_flags, GlassSurfaceMode mode, bool nested) {
    g.flags = pack_glass_flags(material_flags, mode, nested) | glass_magnitude_flags(g.w, g.h, g.edr_specular_gain);
}

constexpr GlassSurfaceMode glass_surface_mode(const GlassInstance& g) {
    return static_cast<GlassSurfaceMode>((g.flags >> kGlassSurfaceModeShift) & kGlassSurfaceModeMask);
}

// Arbitrary-shape Liquid Glass powered by Jump Flooding Algorithm (JFA):
// Renders any alpha-masked glyph/icon into a seed mask -> log2(N) JFA jump passes -> exact RGBA16F SDF + normal!
struct alignas(16) JfaGlassInstance {
    float x, y, w, h;                  // bounds of the arbitrary mask in logical points
    float u0, v0, u1, v1;              // UV rect inside the glyph/mask atlas
    float bevel_width;
    float refract_strength;
    float blur_lod;
    float rim_intensity;
    float tint_r, tint_g, tint_b, tint_a;
    float saturation;
    float edr_specular_gain;
    float vibrancy_lift;
    uint32_t shape_kind;               // kJfaShape*: glyph atlas mask, or a procedural shape
    uint32_t clip_id = 0;              // what it draws, its soft shadow included, is clipped like any other instance
    uint32_t atlas_serial = 0;         // for a glyph mask, as on MonoSpriteInstance; 0 for a procedural shape
    uint32_t _pad0 = 0, _pad1 = 0;
};

// Progressive Variable Blur region (Apple 26 scroll-edge blur under toolbars/headers).
struct alignas(16) VariableBlurInstance {
    float x, y, w, h;                  // bounds in logical points
    float grad_x0, grad_y0;            // UV point where blur = max_blur_lod (e.g. 0, 0 = top)
    float grad_x1, grad_y1;            // UV point where blur = 0 (sharp) (e.g. 0, 1 = bottom)
    float tint_r, tint_g, tint_b, tint_a; // progressive tint (modulated by blur mask)
    float max_blur_lod;                // max Kawase pyramid LOD (0..2)
    float radius;                      // optional corner radius
    float squircle_n;                  // curvature exponent
    uint32_t clip_id;
};

// Native GPU 3x3 Bicubic MeshGradient (Apple 26 / SwiftUI fluid mesh background in linear RGBA16F).
struct alignas(16) MeshGradientInstance {
    float x, y, w, h;
    float colors[9][4];                // 3x3 grid of linear RGBA control colors
    float points[9][2];                // 3x3 grid of normalized (0..1) control positions (animated!)
    float radius;
    float squircle_n;
    float time_sec;
    uint32_t clip_id;
};

// A box, or a mask of the glyph atlas (a glyph, a path), filled with a gradient.
struct alignas(16) GradientInstance {
    float x, y, w, h;
    float u0 = 0.0f, v0 = 0.0f, u1 = 0.0f, v1 = 0.0f; // of the mask
    // In points from the top left of the box, before it is turned. Along a line: where it starts
    // and where it ends. Radial: its centre, and its radii along x and y. Conic: its centre, then
    // where it starts, in turns from the left, and by how much y counts more than x for an angle.
    float line_x0, line_y0, line_x1, line_y1;
    float stops[8][4];                 // see set_gradient_stop
    float positions[2][4];             // 0 to 1, not decreasing
    float radius = 0.0f;               // with `corners`, of a box
    float squircle_n = 4.0f;
    float rotation = 0.0f;             // radians about the centre of the bounds
    float opacity = 1.0f;
    uint32_t clip_id = 0;
    uint32_t flags = 0;                // bit field, see GradientFlags in scene_abi.hpp
    uint32_t corners = 0;
    uint32_t atlas_serial = 0;         // of the mask, as on MonoSpriteInstance
    float stroke_width = 0.0f;         // of a box: only a line this wide inside its outline; 0 fills it
    float _pad0 = 0.0f, _pad1 = 0.0f, _pad2 = 0.0f;
};

inline constexpr uint32_t kMaxGradientStops = 8;

// A colour of a scene of `model`, not premultiplied, as what a gradient mixes: in the numbers of
// `mixing`, and premultiplied. Colours are taken as they are, also those that sRGB does not have.
Vec4 gradient_stop(GradientMixing mixing, ColorModel model, const Vec4& color);

// Gives stop `index` a colour that gradient_stop() made for the mixing in the flags of `g`, or a
// mixture of such.
inline void set_gradient_stop(GradientInstance& g, uint32_t index, float position, const Vec4& color) {
    g.positions[index / 4u][index % 4u] = position;
    g.stops[index][0] = color.r;
    g.stops[index][1] = color.g;
    g.stops[index][2] = color.b;
    g.stops[index][3] = color.a;
}

// A box filled by the shader of an effect package (valdi_glass/effects). The engine cuts it to its
// corners and clips and fades it; the effect says only what colour a point of it is.
struct alignas(16) EffectInstance {
    float x, y, w, h;
    float params[8][4];                // laid out as the package's generated code reads them
    float radius = 0.0f;               // with `corners`
    float squircle_n = 4.0f;
    float rotation = 0.0f;             // radians about the centre of the bounds
    float opacity = 1.0f;
    uint32_t clip_id = 0;
    uint32_t corners = 0;
    uint32_t effect = 0;               // the id of the package, the hash of its name (tools/gen_effects.mjs)
    float time_sec = 0.0f;
    // For each of its images, what of the texture covers the bounds: u0, v0, u1, v1.
    float image_places[2][4];
    // Which picture is there, as on PolySpriteInstance; 0 while there is none.
    uint32_t image_serial = 0;
    uint32_t image2_serial = 0;
    // Where it is touched, 0 to 1 across and down, and how much, 0 to 1; how far the device leans, -1
    // to 1 each way (device_tilt.hpp). All 0 for an effect that does not go by them.
    float touch_on = 0.0f;
    uint32_t _pad0 = 0;
    float touch_x = 0.0f, touch_y = 0.0f;
    float tilt_x = 0.0f, tilt_y = 0.0f;
};

inline constexpr uint32_t kEffectParamVectors = 8;
inline constexpr uint32_t kEffectImages = 2;

// What an effect goes by besides its parameters, as bits: the `effectSenses` of its layer.
inline constexpr uint32_t kEffectSensesTouch = 1u << 0;
inline constexpr uint32_t kEffectSensesTilt = 1u << 1;

// One clip of a chain. A point is inside clip `i` when it is inside the rounded rectangle of
// `i` and of every clip reached by following `parent`; clip 0 is the viewport and ends the chain.
// The shader follows at most kMaxClipChainDepth links, and GlassScene::push_child_clip never
// builds a longer chain.
struct alignas(16) ClipRect {
    float x, y, w, h;
    float radius = 0.0f;
    float squircle_n = 4.0f;
    uint32_t parent = 0;
    float rotation = 0.0f;             // radians about the centre of the rectangle; of a plane, its turn
    uint32_t corners = 0;              // with `radius`
    // The link of the tilted plane this clip lies in, 0 for the surface itself. What is drawn with
    // the clip lies in the same plane, and is placed as if there were no tilt.
    uint32_t plane = 0;
    // The sines of the tilt (valdi_glass::Tilt). A link that is its own `plane` clips nothing: the
    // links under it are in the plane, the ones above it are not.
    float tilt_x = 0.0f, tilt_y = 0.0f;
    // Over how many points inside each side what is drawn comes to be seen whole (ClipFade); 0 cuts hard.
    float fade_left = 0.0f, fade_top = 0.0f, fade_right = 0.0f, fade_bottom = 0.0f;
};

// What scrolls out of a clip fades towards these sides of it instead of being cut there.
struct ClipFade {
    float left = 0.0f, top = 0.0f, right = 0.0f, bottom = 0.0f;
    bool any() const { return left > 0.0f || top > 0.0f || right > 0.0f || bottom > 0.0f; }
};

inline bool is_plane(const std::vector<ClipRect>& clips, uint32_t id) { return id != 0 && clips[id].plane == id; }

// How far in from an edge of the surface GlassScene::edge_colors samples, in points.
inline constexpr float kSurfaceEdgeInset = 2.0f;

// One run of instances of one kind, in painter's order.
struct DrawBatch {
    BatchKind kind;
    uint32_t offset;
    uint32_t count;
    uint64_t texture_id = 0; // Optional ExternalTexture ID for BatchKind::PolySprite
    CompositorLayer layer = CompositorLayer::Content;
    // For BatchKind::PolySprite and the first image of BatchKind::Effect: the texture of a single image (ImageTextures::Texture::id), 0 for
    // the colour atlas. Unlike an external texture it never changes, and its instances state it as
    // their atlas_serial, so what was drawn from it can be kept.
    uint32_t image_texture = 0;
    // What fades as one with the batches of the same group beside it, 0 for none
    // (GlassScene::begin_group).
    uint32_t group = 0;
    // The same as image_texture for the second image of BatchKind::Effect.
    uint32_t image2_texture = 0;
};

// The colour of the surface along its top and its bottom edge, for what a host paints beside the
// surface in one flat colour: a status bar, a navigation bar, the page around a canvas. sRGB as
// presented (the SDR present pass of shaders/valdi_glass.wgsl), 0 to 1, opaque.
struct SurfaceEdgeColors {
    Vec4 top;
    Vec4 bottom;
};

// Immutable per-frame flat scene submitted to the GPU backend.
// How many groups can be in one another (GlassScene::begin_group).
inline constexpr uint32_t kMaxGroupLevels = 8;
inline constexpr GroupLook kPlainGroupLook{1.0f, 0.0f, 0u, 0u, 0u, 0u, 0u, 0u, {}};
inline bool is_only_faded(const GroupLook& look) {
    return look.blur <= 0.0f && look.recolors == 0u && look.blend == static_cast<uint32_t>(BlendMode::Normal);
}

struct GlassScene {
    float viewport_w = 0.0f;
    float viewport_h = 0.0f;
    float scale_factor = 2.0f;
    float pointer_x = 0.28f;           // normalized 0..1 pointer position for reactive specular light
    float pointer_y = 0.22f;
    Vec4 clear_color = {0.0f, 0.0f, 0.0f, 1.0f};
    // What the scene's colours mean and how they are blended. Whoever owns the scene sets it once;
    // reset() keeps it.
    ColorModel color_model = ColorModel::Light;

    std::vector<ClipRect> clips;
    // For each clip, what its whole chain amounts to: the rectangle every clip of the chain
    // contains, and how many clips the shader visits. Kept for building and culling, not drawn.
    struct ClipChain {
        Rect bounds;
        uint32_t depth = 0;
    };
    std::vector<ClipChain> clip_chains;
    std::vector<ShadowInstance> shadows;
    std::vector<QuadInstance> quads;
    std::vector<MonoSpriteInstance> mono_sprites;
    std::vector<PolySpriteInstance> poly_sprites;
    std::vector<GlassInstance> glasses;
    std::vector<JfaGlassInstance> jfa_glasses;
    std::vector<VariableBlurInstance> var_blurs;
    std::vector<MeshGradientInstance> mesh_grads;
    std::vector<GradientInstance> gradients;
    std::vector<EffectInstance> effects;
    std::vector<DrawBatch> batches;
    // The look of each group; group g is entry g - 1.
    std::vector<GroupLook> group_looks;
    uint32_t open_group = 0;
    CompositorLayer active_layer = CompositorLayer::Auto;
    bool seen_glass_in_auto = false;

    // What a layer that nothing is drawn into yet holds: the clear colour as the colour model has it.
    Vec4 clear_layer_color() const;
    void reset(float w, float h, float scale, Vec4 clear = {0.0f, 0.0f, 0.0f, 1.0f});
    // Adds the clip of a rounded rectangle nested in clip `parent`, and returns its id. What is
    // drawn with that id is clipped by the rectangle and by everything `parent` clips. A chain
    // that would grow past kMaxClipChainDepth keeps its nearest clips exact and replaces the
    // rest by their bounding rectangle, so far ancestors lose their rounded corners only.
    // `rotation` turns the rectangle about its centre; a turned clip dropped from a full chain is
    // replaced by the box around it, as a rounded one is, and so is one with a `fade`.
    uint32_t push_child_clip(uint32_t parent, Rect r, Corners corners = {}, float squircle_n = 4.0f, float rotation = 0.0f, ClipFade fade = {});
    // A clip nested in nothing but the viewport.
    uint32_t push_clip(Rect r, Corners corners = {}, float squircle_n = 4.0f) {
        return push_child_clip(0, r, corners, squircle_n);
    }
    // A plane tilted, and turned by `turn`, about the middle of `r` (valdi_glass::Tilt), inside clip `parent`: what is
    // drawn with the id this returns, or with a clip nested in it, is tilted as one. There is one
    // plane at a time: inside another, the tilt is dropped and `parent` returned.
    uint32_t push_plane(uint32_t parent, Rect r, float sin_x, float sin_y, float turn = 0.0f);
    // Whether what is drawn with clip `clip_id` lies in a tilted plane.
    bool in_plane(uint32_t clip_id) const { return clip_id < clips.size() && clips[clip_id].plane != 0; }
    // The upright rectangle that contains everything clip `clip_id` lets through, in the plane it
    // lies in. A plane has no bounds of its own.
    Rect clip_bounds(uint32_t clip_id) const;
    // Whether what a clip lets through is `clip_bounds` and nothing less: no corner, turn or plane in its chain.
    bool is_rect_clip(uint32_t clip_id) const;
    void push_shadow(const ShadowInstance& s);
    void push_quad(const QuadInstance& q);
    void push_mono_sprite(const MonoSpriteInstance& sp);
    void push_poly_sprite(const PolySpriteInstance& sp, uint64_t external_tex_id = 0);
    // A sprite of the image texture `image_texture`, or of the colour atlas when that is 0
    // (TextAtlas::place_image).
    void push_image_sprite(const PolySpriteInstance& sp, uint32_t image_texture);
    // Returns the index in `glasses` so a matching GlassFg batch can be emitted after children.
    uint32_t push_glass_bg(const GlassInstance& g);
    void push_glass_fg(uint32_t glass_offset, uint32_t glass_count = 1);
    // The edge of a glass that has no body of its own: a platter, over the fill that is its tint.
    void push_glass_edge(const GlassInstance& g);
    void push_variable_blur(const VariableBlurInstance& vb);
    void push_jfa_glass(const JfaGlassInstance& jg);
    void push_mesh_gradient(const MeshGradientInstance& mg);
    void push_gradient(const GradientInstance& g);
    // `images` are the textures its images are in (ImagePlace::texture).
    void push_effect(const EffectInstance& e, const std::array<uint32_t, kEffectImages>& images = {});
    // What is pushed between the two is drawn as if it were by itself, and the picture of it is what gets
    // the look: `opacity`, so that what lies under something in the group does not show through it, a
    // blur, other colors, a way to be put on what is beneath. Whoever pushes leaves that opacity out of the
    // instances. A group can be in another, kMaxGroupLevels deep; `parent` and `level` are filled in here.
    // False, and nothing begins, where that is reached, and for a mask (BlendMode::DestinationIn) that is
    // not in a group: it would take from everything there is.
    //
    // A blur carries over an edge what a clip has taken away beyond it, so what is in a blurred group is not
    // to be cut by the clip the group is in: that is the look's `clip_id`, when it is a rectangle.
    //
    // What reads the backdrop (a glass, a blur, a vibrant glyph) cannot be drawn apart from it and
    // is never in a group: a glyph is given the opacity here, and for a glass, which fades in more
    // than its alpha, whoever pushes it multiplies in open_group_opacity(). It parts what comes
    // before it from what comes after: a group is as many pictures as it has runs of batches. So a group
    // whose look has to be that of one picture (is_only_faded is false) must have none in it.
    bool begin_group(GroupLook look);
    bool begin_group(float opacity, float blur = 0.0f);
    void end_group() { open_group = group_look(open_group).parent; }
    float open_group_opacity() const { return group_opacity(open_group); }
    // Of all the groups `group` is in, and its own.
    float group_opacity(uint32_t group) const;
    GroupLook group_look(uint32_t group) const {
        return group != 0 && group <= group_looks.size() ? group_looks[group - 1] : kPlainGroupLook;
    }
    // The group that `group` is, or is in, which is in `level` others; 0 when there is none.
    uint32_t group_at(uint32_t group, uint32_t level) const;
    // Gives the opacity of a group to the instances themselves in each run where that looks the
    // same, because it is only faded and nothing in it lies over anything else, and saves a
    // renderer the picture. With `all`, everywhere, for a renderer that cannot make one: it shows neither
    // blur nor blending nor other colors, and leaves out what a mask is made of.
    void dissolve_groups(bool all = false);
    // Universal spatial batch coalescer: merges non-overlapping consecutive batches of identical kind & layer.
    void coalesce_disjoint_batches();

    // A hash of everything a renderer draws this scene from. Two scenes with the same hash
    // render the same image, so a host can skip presenting a frame whose hash did not change.
    uint64_t content_hash() const;

    // A hash of what the Background layer draws, or 0 when its picture cannot be reused: it
    // shows an external texture, or it is not drawn wholly before the other layers. A renderer
    // that kept the background and its blur pyramid for the same non-zero hash can reuse them.
    // Clips count by value and only where a background instance is drawn through them, so a
    // clip that moves in another layer leaves the hash alone.
    uint64_t background_hash() const;

    // A hash of everything instance `index` of a batch of kind `kind` is drawn from, or 0 when
    // there is no such instance: its fields, the clips it is drawn through by value (as in
    // background_hash), and for a glass or JFA glass the pointer, which lights it wherever it is.
    uint64_t instance_hash(BatchKind kind, uint32_t index) const;

    // A hash of the groups batch `index` is in: how they look, by value, and which of them the batch before
    // is in too.
    uint64_t group_hash(uint32_t index) const;

    // A hash of what the Content layer draws over the background, and of what the Overlay layer
    // draws over that, by the rules of background_hash: the instances of the layer's batches in
    // order with their clips by value, the viewport and the scale factor; the pointer only when
    // the layer has a glass. 0 when the layer cannot be told to be unchanged, because one of its
    // batches shows an external texture. A renderer that kept a layer's picture for the same
    // non-zero hash, over the same picture beneath it, can keep it (FramePlanner).
    uint64_t content_layer_hash() const;
    uint64_t overlay_layer_hash() const;

    // What the surface shows along its top and bottom edges: the clear colour, under each mesh
    // gradient, rectangle and glass that lies on the edge, layer by layer in painter's order.
    // That is the wallpaper, whatever dims all of it (the scrim of a sheet), and a panel on the
    // edge (a sheet through the bottom inset, a bar), where it covers. In the Content layer only
    // what spans the whole edge counts: a card scrolled under an edge is left out, so the colour
    // holds still while content moves.
    // Each is the mean along the line kSurfaceEdgeInset points in from the edge, worked out from
    // the instances the way the shaders draw them; no pixel is read. A glass is its body over
    // the colour found so far: the vibrancy matrix, the tint and the sheen of the interior
    // shader. Its blur, bevel and rim are not modelled, nor is content that lies under it, nor
    // are images, text and shadows. A few microseconds.
    SurfaceEdgeColors edge_colors() const;

private:
    uint64_t layer_hash(CompositorLayer layer) const;

private:
    uint32_t depth_under(uint32_t link) const;
    uint32_t push_stand_in(uint32_t clip);
};

} // namespace valdi_glass

#include "valdi_glass/scene_abi_check.hpp"
