#pragma once

#include <cstdint>
#include <string>
#include <vector>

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

// Linear RGBA color helper (converts sRGB 0..1 to linear light for RGBA16F compositing).
Vec4 srgb_to_linear(float r, float g, float b, float a = 1.0f);
Vec4 hex_to_linear(uint32_t rgb_hex, float a = 1.0f);

// GPU-aligned (16-byte) instanced primitives inspired by Zed GPUI & Apple RenderBox.
struct alignas(16) QuadInstance {
    float x, y, w, h;                  // bounds in logical points
    float r0, r1, r2, r3;              // corner radii (TL, TR, BR, BL)
    float fill_r, fill_g, fill_b, fill_a;
    float fill2_r, fill2_g, fill2_b, fill2_a; // bottom/end gradient color (same as fill if solid)
    float border_r, border_g, border_b, border_a;
    float border_width;
    float squircle_n;                  // 2.0 = circular, ~4.0 = Apple continuous squircle
    float grad_angle;                  // 0 = vertical top->bottom, 1 = diagonal
    uint32_t clip_id;
};

struct alignas(16) ShadowInstance {
    float x, y, w, h;
    float radius;
    float blur;
    float offset_x;
    float offset_y;
    float color_r, color_g, color_b, color_a;
    float spread;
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
    uint32_t vibrancy = 0;
    uint32_t _pad2 = 0;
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
    uint32_t _pad0 = 0, _pad1 = 0, _pad2 = 0;
};

// Liquid Glass region rendered via the Apple 26 Two-Layer Sandwich RGBA16F pipeline:
//   Pass 1 (GlassBg): Dual Kawase pyramid + SDF (analytic or JFA) + Outer-Bevel refraction
//                     + 3x4 Linear Vibrancy Color Matrix + internal edge caustic (UNDER children)
//   Pass 2 (Content): Normal Quads / Glyphs / PolySprites / nested Views drawn INSIDE the glass
//   Pass 3 (GlassFg): Narrow Inner-Bevel dual-light (pointer-reactive key+fill) Fresnel specular rim
//                     with EDR (>1.0) headroom + subtle inner rim shadow + outer light-mode hairline (OVER children)
struct alignas(16) GlassInstance {
    float x, y, w, h;
    float radius;                      // uniform squircle radius
    float bevel_width;                 // outer refractive bevel width in points (e.g. 18..28)
    float refract_strength;            // optical refraction displacement in points (e.g. 14..26)
    float blur_lod;                    // continuous blur mipmap LOD (0..2)
    float tint_r, tint_g, tint_b, tint_a; // linear tint overlay
    float rim_intensity;               // Fresnel specular edge highlight strength
    float saturation;                  // 3x4 linear vibrancy saturation boost (e.g. 1.25..1.6)
    float squircle_n;                  // continuous curvature exponent (~4.0)
    uint32_t merge_group;              // elements sharing merge_group > 0 smoothly fuse (smin)
    float inner_bevel_width;           // narrow inner bevel for crisp specular rim & caustic (e.g. 4..8)
    float vibrancy_lift;               // linear luminance lift bias in 3x4 color matrix (e.g. 0.01..0.04)
    float edr_specular_gain;           // EDR specular headroom multiplier (>1.0 glows on XDR)
    float inner_shadow_strength;       // subtle inner rim shadow for physical glass thickness
    float outer_stroke_alpha;          // Light-Mode subtle cool-grey hairline outer rim (e.g. 0.14 on white)
    float vel_x, vel_y;                // spring velocity for subtle liquid squish deformation
    uint32_t is_nested;                // bit field, see pack_glass_flags (the name predates the other bits)
};

// Layout of GlassInstance::is_nested, as shaders/valdi_glass.wgsl decodes it:
//   bit 0        nested inside another glass or variable blur
//   bits 1..3    material profile
//   bits 4..7    frost grain level, 0 (none) to 15
//   bit 8        zero dispersion
//   bits 16..31  clip id
enum class GlassProfile : uint32_t { Liquid = 0, Crystal = 1, Opal = 2, Acrylic = 3, Vinyl = 4 };
constexpr uint32_t kGlassNestedBit = 1u;
constexpr uint32_t kGlassProfileShift = 1;
constexpr uint32_t kGlassProfileMask = 7u;
constexpr uint32_t kGlassFrostGrainShift = 4;
constexpr uint32_t kGlassFrostGrainMask = 15u;
constexpr uint32_t kGlassZeroDispersionShift = 8;
constexpr uint32_t kGlassClipIdShift = 16;
constexpr uint32_t kGlassMaterialMask = 0xFFFEu;

// The material part of the flags: what a glass is made of, without where it sits.
constexpr uint32_t make_glass_material_flags(GlassProfile profile, uint32_t frost_grain_level = 0, bool zero_dispersion = false) {
    return (static_cast<uint32_t>(profile) << kGlassProfileShift) |
           ((frost_grain_level & kGlassFrostGrainMask) << kGlassFrostGrainShift) |
           ((zero_dispersion ? 1u : 0u) << kGlassZeroDispersionShift);
}

constexpr uint32_t pack_glass_flags(uint32_t material_flags, bool nested, uint32_t clip_id) {
    return (nested ? kGlassNestedBit : 0u) | (material_flags & kGlassMaterialMask) | ((clip_id & 0xFFFFu) << kGlassClipIdShift);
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
    uint32_t shape_kind;               // 0 = glyph atlas mask, 1 = procedural 4-point star, 2 = procedural heart/drop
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

// One clip of a chain. A point is inside clip `i` when it is inside the rounded rectangle of
// `i` and of every clip reached by following `parent`; clip 0 is the viewport and ends the chain.
// The shader follows at most kMaxClipChainDepth links (CLIP_CHAIN_MAX in valdi_glass.wgsl), and
// GlassScene::push_child_clip never builds a longer chain.
struct alignas(16) ClipRect {
    float x, y, w, h;
    float radius = 0.0f;
    float squircle_n = 4.0f;
    uint32_t parent = 0;
    uint32_t _pad1 = 0;
};

constexpr uint32_t kMaxClipChainDepth = 6;

// Damped spring animator (matches Valdi IViewManager::createAnimator stiffness/damping).
// The Web compositor reads these arrays straight out of Wasm memory at fixed strides
// (web/rhi_webgpu.mjs), and the shader declares the same layouts. A size change here must be
// made in all three.
static_assert(sizeof(ClipRect) == 32);
static_assert(sizeof(ShadowInstance) == 64);
static_assert(sizeof(QuadInstance) == 96);
static_assert(sizeof(MonoSpriteInstance) == 64);
static_assert(sizeof(PolySpriteInstance) == 64);
static_assert(sizeof(GlassInstance) == 96);
static_assert(sizeof(JfaGlassInstance) == 80);
static_assert(sizeof(VariableBlurInstance) == 64);
static_assert(sizeof(MeshGradientInstance) == 256);

struct SpringState {
    float value = 0.0f;
    float velocity = 0.0f;
    float target = 0.0f;
    float stiffness = 320.0f;
    float damping = 28.0f;

    void step(float dt);
    bool is_settled(float eps = 0.01f) const;
};

// Draw batch command preserving exact painter's Z-order across all primitives.
enum class BatchKind : uint32_t {
    Shadow = 0,
    Quad = 1,
    MonoSprite = 2,
    PolySprite = 3,
    GlassBg = 4,
    GlassFg = 5,
    VariableBlur = 6,
    JfaGlass = 7,
    MeshGradient = 8,
};

// Apple QuartzCore / CABackdropLayer 3-Layer Compositor Model:
//   Background: Wallpaper / MeshGradient / background ribbons -> cached in rt_bg_mip_ (4-Mip pyramid, immutable mid-frame!)
//   Content:    Main page cards & controls -> samples rt_bg_mip_, composited & cached in rt_content_
//   Overlay:    Floating Dock, Sheet, Modals, Banners, NavStack -> samples rt_overlay_mip_ (tight ROI blur of rt_content_)
enum class CompositorLayer : uint8_t {
    Auto = 0,
    Background = 1,
    Content = 2,
    Overlay = 3,
};

struct DrawBatch {
    BatchKind kind;
    uint32_t offset;
    uint32_t count;
    uint64_t texture_id = 0; // Optional ExternalTexture ID for BatchKind::PolySprite
    CompositorLayer layer = CompositorLayer::Content;
};

// Immutable per-frame flat scene submitted to the GPU backend.
struct GlassScene {
    float viewport_w = 0.0f;
    float viewport_h = 0.0f;
    float scale_factor = 2.0f;
    float pointer_x = 0.28f;           // normalized 0..1 pointer position for reactive specular light
    float pointer_y = 0.22f;
    float blur_scroll_y = 0.0f;        // active scroll offset (pts) for 120Hz Kawase Texel Snapping
    Vec4 clear_color = {0.0f, 0.0f, 0.0f, 1.0f};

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
    std::vector<DrawBatch> batches;
    CompositorLayer active_layer = CompositorLayer::Auto;
    bool seen_glass_in_auto = false;

    void reset(float w, float h, float scale, Vec4 clear = {0.0f, 0.0f, 0.0f, 1.0f});
    // Adds the clip of a rounded rectangle nested in clip `parent`, and returns its id. What is
    // drawn with that id is clipped by the rectangle and by everything `parent` clips. A chain
    // that would grow past kMaxClipChainDepth keeps its nearest clips exact and replaces the
    // rest by their bounding rectangle, so far ancestors lose their rounded corners only.
    uint32_t push_child_clip(uint32_t parent, Rect r, float radius = 0.0f, float squircle_n = 4.0f);
    // A clip nested in nothing but the viewport.
    uint32_t push_clip(Rect r, float radius = 0.0f, float squircle_n = 4.0f) {
        return push_child_clip(0, r, radius, squircle_n);
    }
    // The rectangle that contains everything clip `clip_id` lets through.
    Rect clip_bounds(uint32_t clip_id) const;
    void push_shadow(const ShadowInstance& s);
    void push_quad(const QuadInstance& q);
    void push_mono_sprite(const MonoSpriteInstance& sp);
    void push_poly_sprite(const PolySpriteInstance& sp, uint64_t external_tex_id = 0);
    // Returns the index in `glasses` so a matching GlassFg batch can be emitted after children.
    uint32_t push_glass_bg(const GlassInstance& g);
    void push_glass_fg(uint32_t glass_offset, uint32_t glass_count = 1);
    void push_variable_blur(const VariableBlurInstance& vb);
    void push_jfa_glass(const JfaGlassInstance& jg);
    void push_mesh_gradient(const MeshGradientInstance& mg);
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
};

} // namespace valdi_glass
