#pragma once

#include "valdi_glass/external_texture.hpp"
#include "valdi_glass/scene.hpp"

#include <algorithm>
#include <array>
#include <cstdint>
#include <limits>
#include <optional>

namespace snap::drawing {

enum class SkipOpticalKind : uint8_t {
    Standard = 0,
    LiquidGlass = 1,
    LiquidGlassGroup = 2,
    MeshGradient = 3,
    VariableBlur = 4,
    JfaGlass = 5,
    ExternalTexture = 6,
    Light = 7,
    Aurora = 8,
    Effect = 9,
};

// Complete Valdi-Glass self-developed optical state attached to every snap::drawing::Layer:
// Preserves 100% of valdi_glass.wgsl's 7 core capabilities & 5 physical material tiers with ZERO 8-bit bitmap fallback.
// Grain of frosted opal, in the shader's 0..15 levels.
inline constexpr uint32_t kOpalFrostGrainLevel = 6;
// The curvature a vinyl layer has unless `squircleN` gives it another.
inline constexpr float kVinylSquircleN = 4.5f;

// What a layer's attributes ask for where several of them decide one optical property. Each is
// empty or false until its attribute is set and again once it is reset; SkipOpticalState::resolve
// turns them into the properties the scene builder reads.
struct SkipOpticalRequests {
    std::optional<valdi_glass::GlassProfile> glass_material; // glassMaterial
    std::optional<valdi_glass::GlassSurfaceMode> glass_mode;  // glassMode: Frosted or Lens
    std::optional<uint32_t> material_flags;                   // materialFlags
    std::optional<float> squircle_n;                          // squircleN
    std::optional<bool> has_shadow;                           // hasShadow
    bool shadow_blur = false;                                 // shadowBlur
    bool shadow_color = false;                                // shadowColor
    bool glass_blur_radius = false;                           // glassBlurRadius
    bool mesh_colors = false;                                 // meshColors
    bool var_blur_max_lod = false;                            // varBlurMaxLod
    bool jfa_shape_kind = false;                              // jfaShapeKind
};

struct SkipOpticalState {
    // Derived by resolve().
    SkipOpticalKind kind = SkipOpticalKind::Standard;
    SkipOpticalRequests requests;

    // 1. Generic Layer Optical Extensions (Vibrancy, Continuous Squircle / PBT Keycap, Dual Shadow, Compositor3L)
    uint32_t vibrancy = valdi_glass::kSpriteVibrancyNone; // MonoSpriteInstance.vibrancy (samples backdropMip for adaptive contrast)
    float squircle_n = 4.0f;        // 2.0=circle, 4.0=Apple continuous squircle, kVinylSquircleN for vinyl; derived by resolve()
    // The layer's rectangles are shaded as matte keycaps (valdi_glass::kQuadKeycapBit): the
    // material is vinyl. Derived by resolve(); the curvature is a shape and says nothing about it.
    bool keycap = false;
    bool inner_shadow = false;
    bool inner_glow = false;
    bool outer_glow = false;
    bool bevel_emboss = false;
    bool smooth_emboss = false;
    bool inner_bevel_emboss = false;
    bool emboss_colorize = false;
    bool brushed_metal = false;
    bool conic_gradient = false;
    bool lens_flare = false;
    bool spot_vignette = false;
    bool atmosphere_glow = false;
    float dissolve = 0.0f;          // 0..1 organic dissolve progress
    uint32_t page_fold = 0;         // 0=none, 1=curl, 2=accordion
    float tap_ripple = 0.0f;        // 0..1 Material/Fluid touch ripple progress on any Quad
    bool sunbeams = false;
    uint32_t surface_material = 0;  // 0=none, 1..31 procedural surface materials
    bool film_halation = false;
    bool crt_scanline = false;
    bool halftone_dots = false;
    bool glitch_chroma = false;
    bool gold_leaf = false;
    uint32_t image_filter = 0;      // 0=none, 1=noir, 2=sepia, 3=duotone, 4=thermal, 5=halftone, 6=pixelate, 7=posterize, 8=crt
    bool image_vignette = false;
    bool image_chroma = false;
    bool image_grain = false;
    bool image_halation = false;
    bool image_bloom = false;
    bool image_sharpen = false;
    bool image_glitch = false;
    bool edge_light = false;
    float edge_light_phase = 0.0f;
    bool has_bg_end = false;
    valdi_glass::Vec4 bg_color_end = {0.0f, 0.0f, 0.0f, 0.0f};
    // gradAngle: the gradient to backgroundColorEnd runs along the diagonal instead of downwards.
    bool diagonal_gradient = false;

    // How far out of focus the layer is drawn, with what is in it but the glasses, in points of the
    // surface.
    float content_blur = 0.0f;
    // How the layer, with what is in it, is put on what its parent has drawn before it. A mask
    // (DestinationIn) is one of the parent's children and takes from the others.
    valdi_glass::BlendMode blend_mode = valdi_glass::BlendMode::Normal;
    // Drawn by itself before it is put on what is beneath, which no blend mode in it then reaches. A layer that
    // holds a mask has to be.
    bool isolated = false;
    // Other colors for the layer with what is in it (valdi_glass::GroupLook::recolor), when `recolors`.
    bool recolors = false;
    std::array<float, 20> recolor{};

    bool has_apple_shadow = false;  // derived by resolve()
    float shadow_blur = 20.0f;
    float shadow_offset_y = 8.0f;
    valdi_glass::Vec4 shadow_color = {0.0f, 0.0f, 0.0f, 0.25f};

    // Turned out of the surface about the middle of the layer, in degrees, with everything in it
    // (valdi_glass::Tilt): the top goes away from the eye, and the right side.
    float tilt_x = 0.0f;
    float tilt_y = 0.0f;

    valdi_glass::CompositorLayer compositor_layer = valdi_glass::CompositorLayer::Auto;

    // 2. LiquidGlassLayer (GlassInstance + 5 physical materials: 0=liquid, 1=crystal, 2=opal, 3=acrylic, 4=vinyl)
    float bevel_width = 10.0f;
    float refract_strength = 10.0f;
    float blur_lod = 1.5f;
    // The larger of the blurs that an animation goes from and to. A spring swings past its end, but
    // a glass is not blurred further than it was asked to be: a little past the usual levels would
    // cost the frame a deeper capture (valdi_glass::FramePlanner::kUsualBlurLod).
    float most_blur_lod = std::numeric_limits<float>::infinity();
    valdi_glass::Vec4 glass_tint = {1.0f, 1.0f, 1.0f, 0.12f};
    float rim_intensity = 0.80f;
    float saturation = 1.0f;
    uint32_t merge_group = 0;       // >0 fuses sibling glasses that come close
    float merge_radius = 16.0f;     // pt of the fillet between them: those of a group have the same
    float inner_bevel_width = 2.8f;
    float vibrancy_lift = 0.0f;
    float edr_specular_gain = 1.35f;
    float inner_shadow_strength = 0.06f;
    float outer_stroke_alpha = 0.0f;
    float roughness = 0.0f;         // of the face: 0 polished, 1 ground glass
    float body_inset = 0.0f;        // pt the tint, blur and roughness take to come in from the edge
    // Velocity of the surface across the screen (pt/s), which the shader turns into a squish.
    // LayerRoot filters it once per frame step; the velX and velY attributes set it directly.
    float vel_x = 0.0f;
    float vel_y = 0.0f;
    bool rigid = false;             // keeps its shape as it moves: LayerRoot gives it no velocity
    bool glass_no_bleed = false;
    bool glass_conic_specular = false;
    bool glass_motion_blur = false;
    float glass_ripple = 0.0f;
    bool glass_bloom = false;
    bool glass_gloom = false;
    bool glass_noir = false;
    uint32_t glass_distort = 0;     // 0=none, 1=bump, 2=pinch, 3=twirl
    uint32_t glass_mosaic = 0;      // 0=none, 1=hex, 2=crystal, 3=kaleidoscope
    bool glass_zoom_blur = false;
    bool glass_chromatic_rim = false;
    bool glass_fluted = false;
    bool glass_thermal = false;
    uint32_t material_flags = 0;    // valdi_glass::make_glass_material_flags; derived by resolve()

    // 3. VariableBlurLayer (VariableBlurInstance: Apple 26 progressive Kawase Mip scroll-edge blur)
    float var_blur_grad_x0 = 0.0f;
    float var_blur_grad_y0 = 0.0f;
    float var_blur_grad_x1 = 0.0f;
    float var_blur_grad_y1 = 1.0f;
    float var_blur_max_lod = 1.85f;

    // 4. JfaGlassLayer (JfaGlassInstance: Jump Flooding Algorithm arbitrary-shape SDF refraction)
    uint32_t jfa_shape_kind = valdi_glass::kJfaShapeStar; // one of valdi_glass::kJfaShape*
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

    // 7. LightLayer: a beam that starts in the middle of the layer and goes through the glasses drawn
    // before it (valdi_glass::LightSource). Lengths are points of the layer, angles are in degrees.
    valdi_glass::Vec4 light_color = {1.0f, 1.0f, 1.0f, 1.0f};
    float light_power = 1.0f;
    float light_angle = 0.0f;
    float light_aperture = 0.0f;
    float light_spread = 0.0f;
    float light_waist = 1.2f;
    float light_rays = 1.0f;
    float light_bands = 1.0f;
    float light_index = 1.5f;
    float light_dispersion = 0.0f;
    float light_absorption = 0.0f;  // per 100 points of glass
    float light_reach = 1e5f;
    float light_length = 0.0f;
    float light_rayleigh = 0.0f;
    float light_cover = 0.0f;
    float light_temperature = 0.0f; // kelvin it started to cool from; 0 for light that is not of heat
    float light_age = 0.0f;         // seconds it has cooled for
    bool light_through_glass = true;

    // 8. AuroraLayer: northern lights over the whole layer. It moves by its time, in seconds.
    float aurora_time = 0.0f;
    float aurora_energy = 0.5f;
    float aurora_touch_x = 0.0f;
    float aurora_touch_y = 0.0f;
    float aurora_pull = 0.0f;

    // 9. EffectLayer: an effect package (valdi_glass::EffectInstance). LayerRoot's motion pass
    // moves its time on while the layer can be seen, `effect_speed` of its seconds to one.
    uint32_t effect_id = 0;
    valdi_glass::Vec4 effect_params[valdi_glass::kEffectParamVectors] = {};
    float effect_time = 0.0f;
    float effect_speed = 0.0f;
    // What it goes by (kEffectSenses...), and that as the pass has it follow the finger and the device.
    uint32_t effect_senses = 0;
    float effect_touch_on = 0.0f;
    valdi_glass::Vec2 effect_touch{0.0f, 0.0f};
    valdi_glass::Vec2 effect_tilt{0.0f, 0.0f};

    // 10. Whether the layer has been laid out: its first frame is not animated to.
    bool has_layout_frame = false;

    // 11. Where LayerRoot's motion pass last saw the surface, and in which pass. A layer the
    // previous pass did not see (hidden, or not in the tree) has no velocity to measure.
    float prev_abs_x = 0.0f;
    float prev_abs_y = 0.0f;
    uint64_t motion_pass = 0;

    float drawn_blur_lod() const { return std::min(blur_lod, most_blur_lod); }

    // Whether the glass is a clear lens rather than frosted. `glassMode` says so. Content that
    // does not set it gets the legacy default, by its blur (valdi_glass::legacy_glass_is_lens).
    // That default is read here rather than stored by resolve(): the blur animates, and no
    // attribute is applied on a step of an animation. The scene builder asks once per glass and
    // writes the answer into the instance's flags; nothing after it looks at the blur for this.
    bool is_lens() const {
        if (requests.glass_mode.has_value()) return *requests.glass_mode == valdi_glass::GlassSurfaceMode::Lens;
        return valdi_glass::legacy_glass_is_lens(blur_lod);
    }

    // Derives kind, material_flags, squircle_n and has_apple_shadow from `requests`. Call it
    // after changing a request. `classKind` is the kind of the layer's class
    // (Layer::defaultOpticalKind); only a Standard layer takes its kind from attributes.
    void resolve(SkipOpticalKind classKind) {
        if (classKind != SkipOpticalKind::Standard) {
            kind = classKind;
        } else if (requests.mesh_colors) {
            kind = SkipOpticalKind::MeshGradient;
        } else if (requests.var_blur_max_lod) {
            kind = SkipOpticalKind::VariableBlur;
        } else if (requests.jfa_shape_kind) {
            kind = SkipOpticalKind::JfaGlass;
        } else if (requests.glass_blur_radius) {
            kind = SkipOpticalKind::LiquidGlass;
        } else {
            kind = SkipOpticalKind::Standard;
        }

        // materialFlags is the raw bit field, for what glassMaterial cannot name, so it wins.
        const auto profile = requests.glass_material.value_or(valdi_glass::GlassProfile::Liquid);
        const bool vinyl = profile == valdi_glass::GlassProfile::Vinyl;
        material_flags = requests.material_flags.value_or(valdi_glass::make_glass_material_flags(
            profile, profile == valdi_glass::GlassProfile::Opal ? kOpalFrostGrainLevel : 0u, vinyl));
        squircle_n = requests.squircle_n.value_or(vinyl ? kVinylSquircleN : 4.0f);
        keycap = vinyl;

        // A shadow colour or blur asks for the shadow unless hasShadow says otherwise.
        has_apple_shadow = requests.has_shadow.value_or(requests.shadow_blur || requests.shadow_color);
    }
};

} // namespace snap::drawing
