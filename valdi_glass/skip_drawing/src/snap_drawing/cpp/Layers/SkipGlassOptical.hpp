#pragma once

#include "valdi_glass/external_texture.hpp"
#include "valdi_glass/scene.hpp"

#include <cstdint>

namespace snap::drawing {

enum class SkipOpticalKind : uint8_t {
    Standard = 0,
    LiquidGlass = 1,
    LiquidGlassGroup = 2,
    MeshGradient = 3,
    VariableBlur = 4,
    JfaGlass = 5,
    ExternalTexture = 6,
};

// Complete Valdi-Glass self-developed optical state attached to every snap::drawing::Layer:
// Preserves 100% of valdi_glass.wgsl's 7 core capabilities & 5 physical material tiers with ZERO 8-bit bitmap fallback.
// Layout of a glass instance's material flags, as valdi_glass.wgsl decodes them. Bit 0 is the
// nested flag and bits 16..31 the clip id; both are filled in when the instance is emitted.
enum class SkipGlassProfile : uint32_t { Liquid = 0, Crystal = 1, Opal = 2, Acrylic = 3, Vinyl = 4 };
constexpr uint32_t kGlassProfileShift = 1;      // bits 1..3
constexpr uint32_t kGlassFrostGrainShift = 4;   // bits 4..7: grain level, 0 (none) to 15
constexpr uint32_t kGlassZeroDispersionBit = 1u << 8;

constexpr uint32_t makeMaterialFlags(SkipGlassProfile profile, uint32_t frostGrainLevel = 0, bool zeroDispersion = false) {
    return (static_cast<uint32_t>(profile) << kGlassProfileShift) | ((frostGrainLevel & 15u) << kGlassFrostGrainShift) |
           (zeroDispersion ? kGlassZeroDispersionBit : 0u);
}

struct SkipOpticalState {
    SkipOpticalKind kind = SkipOpticalKind::Standard;

    // 1. Generic Layer Optical Extensions (Vibrancy, AI Aura, Continuous Squircle / PBT Keycap, Dual Shadow, Compositor3L)
    uint32_t vibrancy = 0;          // MonoSpriteInstance.vibrancy (samples backdropMip for adaptive contrast)
    float squircle_n = 4.0f;        // 2.0=circle, 4.0=Apple continuous squircle, 4.5=matte Vinyl/PBT keycap
    bool has_bg_end = false;
    valdi_glass::Vec4 bg_color_end = {0.0f, 0.0f, 0.0f, 0.0f};
    float grad_angle = 0.0f;        // < -0.5 triggers WGSL AI Aura / Focus outer shockwave glow!
    bool ai_aura = false;

    bool has_apple_shadow = false;
    float shadow_blur = 20.0f;
    float shadow_offset_y = 8.0f;
    valdi_glass::Vec4 shadow_color = {0.0f, 0.0f, 0.0f, 0.25f};

    valdi_glass::CompositorLayer compositor_layer = valdi_glass::CompositorLayer::Auto;

    // 2. LiquidGlassLayer (GlassInstance + 5 physical materials: 0=liquid, 1=crystal, 2=opal, 3=acrylic, 4=vinyl)
    float bevel_width = 10.0f;
    float refract_strength = 10.0f;
    float blur_lod = 1.5f;
    valdi_glass::Vec4 glass_tint = {1.0f, 1.0f, 1.0f, 0.12f};
    float rim_intensity = 0.80f;
    float saturation = 1.34f;
    uint32_t merge_group = 0;       // >0 smoothly fuses sibling glass nodes (smin Metaball)
    float inner_bevel_width = 2.8f;
    float vibrancy_lift = 0.014f;
    float edr_specular_gain = 1.35f;
    float inner_shadow_strength = 0.06f;
    float outer_stroke_alpha = 0.0f;
    float vel_x = 0.0f;             // live spring velocity (pt/s) for WGSL liquid squish deformation
    float vel_y = 0.0f;
    uint32_t material_flags = 0;    // see makeMaterialFlags

    // 3. VariableBlurLayer (VariableBlurInstance: Apple 26 progressive Kawase Mip scroll-edge blur)
    float var_blur_grad_x0 = 0.0f;
    float var_blur_grad_y0 = 0.0f;
    float var_blur_grad_x1 = 0.0f;
    float var_blur_grad_y1 = 1.0f;
    float var_blur_max_lod = 1.85f;

    // 4. JfaGlassLayer (JfaGlassInstance: Jump Flooding Algorithm arbitrary-shape SDF refraction)
    uint32_t jfa_shape_kind = 1;    // 0 = glyph/SVG atlas mask, 1 = 4-point star, 2 = water drop / heart
    float image_u0 = 0.0f;
    float image_v0 = 0.0f;
    float image_u1 = 1.0f;
    float image_v1 = 1.0f;

    // 5. MeshGradientLayer (MeshGradientInstance: 3x3 Bicubic OKLab fluid wallpaper)
    valdi_glass::Vec4 mesh_colors[9] = {
        {0.89f, 0.09f, 0.14f, 1.0f}, {0.30f, 0.15f, 0.71f, 1.0f}, {0.02f, 0.16f, 0.91f, 1.0f},
        {0.83f, 0.18f, 0.21f, 1.0f}, {0.15f, 0.20f, 0.64f, 1.0f}, {0.03f, 0.21f, 0.87f, 1.0f},
        {0.16f, 0.05f, 0.48f, 1.0f}, {0.06f, 0.07f, 0.57f, 1.0f}, {0.11f, 0.04f, 0.67f, 1.0f},
    };
    valdi_glass::Vec2 mesh_points[9] = {
        {0.0f, 0.0f}, {0.5f, 0.0f}, {1.0f, 0.0f},
        {0.0f, 0.5f}, {0.5f, 0.5f}, {1.0f, 0.5f},
        {0.0f, 1.0f}, {0.5f, 1.0f}, {1.0f, 1.0f},
    };
    float mesh_time = 0.0f;

    // 6. ExternalTextureLayer (zero-copy Video / Camera / WebView / MapView external GPU texture)
    valdi_glass::ExternalTextureDescriptor external_texture{};

    // 7. Declarative C++ VSync AppleSpring config & live velocity tracker
    float spring_duration = 0.0f;
    float spring_bounce = 0.15f;
    bool has_layout_frame = false;
    float prev_abs_x = 0.0f;
    float prev_abs_y = 0.0f;
    bool has_prev_pos = false;
    float press_pulse = 0.0f;       // tactile water-drop press refraction inflation
};

} // namespace snap::drawing
