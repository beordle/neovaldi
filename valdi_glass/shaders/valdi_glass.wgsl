// ============================================================================
// Valdi-Glass Single-Source-of-Truth (SSOT) WGSL Shader Pipeline
//   Compiled AOT by `tools/compile_shaders.mjs` via `naga` into:
//     1) Vulkan 1.1 SPIR-V (23 .spv modules for Android 10+ / Linux / MoltenVK)
//     2) Apple Metal MSL   (build/valdi_glass.metal for macOS / iOS)
//     3) WebGPU WGSL       (direct zero-transpile execution in Chrome / Safari)
//
//   Unified Binding Contract (@group(0)):
//     binding(0) : Uniform Buffer (FrameUniforms / BlurParams / GlassBatchUniforms / JfaUniforms)
//     binding(1) : Storage Buffer 1 (per-primitive Instance array)
//     binding(2) : Storage Buffer 2 (ClipRect array with hardware Squircle SDF clip)
//     binding(3) : Texture 0 (t_tex0)
//     binding(4) : Texture 1 (t_tex1)
//     binding(5) : Sampler 0 (s_linear, clamp-to-edge trilinear)
// ============================================================================

// @common-begin
// The scene ABI, as abi/scene_abi.json has it: the structs below that are bound as buffers, and
// these constants. tools/gen_scene_abi.mjs checks both, and refuses a literal where one of the
// constants belongs. A constant the shader does not use need not be declared.
const GLASS_FLAG_NESTED_BIT: u32 = 1u;
const GLASS_FLAG_PROFILE_SHIFT: u32 = 1u;
const GLASS_FLAG_PROFILE_MASK: u32 = 7u;
const GLASS_FLAG_FROST_GRAIN_SHIFT: u32 = 4u;
const GLASS_FLAG_FROST_GRAIN_MASK: u32 = 15u;
const GLASS_FLAG_ZERO_DISPERSION_SHIFT: u32 = 8u;
const GLASS_FLAG_ZERO_DISPERSION_MASK: u32 = 1u;
const GLASS_FLAG_SURFACE_MODE_SHIFT: u32 = 9u;
const GLASS_FLAG_SURFACE_MODE_MASK: u32 = 3u;
const GLASS_FLAG_PRESS_BLOOM_BIT: u32 = 2048u;
const GLASS_FLAG_COMPACT_BIT: u32 = 4096u;
const GLASS_FLAG_NO_BLEED_BIT: u32 = 8192u;
const GLASS_FLAG_CONIC_SPECULAR_BIT: u32 = 16384u;
const GLASS_FLAG_MOTION_BLUR_BIT: u32 = 32768u;
const GLASS_FLAG_RIPPLE_SHIFT: u32 = 16u;
const GLASS_FLAG_RIPPLE_MASK: u32 = 63u;
const GLASS_FLAG_BLOOM_GLOOM_SHIFT: u32 = 22u;
const GLASS_FLAG_BLOOM_GLOOM_MASK: u32 = 3u;
const GLASS_FLAG_DISTORT_SHIFT: u32 = 24u;
const GLASS_FLAG_DISTORT_MASK: u32 = 3u;
const GLASS_FLAG_MOSAIC_SHIFT: u32 = 26u;
const GLASS_FLAG_MOSAIC_MASK: u32 = 3u;
const GLASS_FLAG_ZOOM_BLUR_BIT: u32 = 268435456u;
const GLASS_FLAG_CHROMATIC_RIM_BIT: u32 = 536870912u;
const GLASS_FLAG_FLUTED_BIT: u32 = 1073741824u;
const GLASS_FLAG_THERMAL_BIT: u32 = 2147483648u;
const GLASS_MODE_FROSTED: u32 = 0u;
const GLASS_MODE_LENS: u32 = 1u;
const GLASS_MODE_PLATTER: u32 = 2u;
// The specular gain above which a glass shows its press bloom. The bloom grows with the excess;
// whether a glass has any is GLASS_FLAG_PRESS_BLOOM_BIT, which the scene builder sets.
const PRESS_BLOOM_ONSET_GAIN: f32 = 1.95;
const GLASS_PROFILE_LIQUID: u32 = 0u;
const GLASS_PROFILE_CRYSTAL: u32 = 1u;
const GLASS_PROFILE_OPAL: u32 = 2u;
const GLASS_PROFILE_ACRYLIC: u32 = 3u;
const GLASS_PROFILE_VINYL: u32 = 4u;
const GLASS_PROFILE_ICE: u32 = 5u;
const GLASS_PROFILE_RAINDROP: u32 = 6u;
const GLASS_PROFILE_FROST: u32 = 7u;
const JFA_SHAPE_GLYPH_MASK: u32 = 0u;
const JFA_SHAPE_HEART: u32 = 2u;
// QuadInstance.flags (QuadFlags in abi/scene_abi.json): what a quad draws is stated there by the
// scene builder, never read off a width, a curvature or an angle.
const QUAD_FLAG_MODE_SHIFT: u32 = 0u;
const QUAD_FLAG_MODE_MASK: u32 = 3u;
const QUAD_FLAG_DIAGONAL_GRADIENT_BIT: u32 = 4u;
const QUAD_FLAG_KEYCAP_BIT: u32 = 8u;
const QUAD_FLAG_INNER_SHADOW_BIT: u32 = 16u;
const QUAD_FLAG_INNER_GLOW_BIT: u32 = 32u;
const QUAD_FLAG_BEVEL_EMBOSS_BIT: u32 = 64u;
const QUAD_FLAG_SMOOTH_EMBOSS_BIT: u32 = 128u;
const QUAD_FLAG_INNER_BEVEL_EMBOSS_BIT: u32 = 256u;
const QUAD_FLAG_EMBOSS_COLORIZE_BIT: u32 = 512u;
const QUAD_FLAG_BRUSHED_METAL_BIT: u32 = 1024u;
const QUAD_FLAG_CONIC_GRADIENT_BIT: u32 = 2048u;
const QUAD_FLAG_LENS_FLARE_BIT: u32 = 4096u;
const QUAD_FLAG_SPOT_VIGNETTE_BIT: u32 = 8192u;
const QUAD_FLAG_ATMOSPHERE_BIT: u32 = 16384u;
const QUAD_FLAG_DISSOLVE_SHIFT: u32 = 15u;
const QUAD_FLAG_DISSOLVE_MASK: u32 = 15u;
const QUAD_FLAG_PAGE_FOLD_SHIFT: u32 = 19u;
const QUAD_FLAG_PAGE_FOLD_MASK: u32 = 3u;
const QUAD_FLAG_SUNBEAMS_BIT: u32 = 2097152u;
const QUAD_FLAG_SURFACE_MATERIAL_SHIFT: u32 = 22u;
const QUAD_FLAG_SURFACE_MATERIAL_MASK: u32 = 31u;
const QUAD_FLAG_FILM_HALATION_BIT: u32 = 134217728u;
const QUAD_FLAG_CRT_SCANLINE_BIT: u32 = 268435456u;
const QUAD_FLAG_HALFTONE_DOTS_BIT: u32 = 536870912u;
const QUAD_FLAG_GLITCH_CHROMA_BIT: u32 = 1073741824u;
const QUAD_FLAG_GOLD_LEAF_BIT: u32 = 2147483648u;
const QUAD_MODE_FILL: u32 = 0u;
const QUAD_MODE_BEAM: u32 = 2u;
const QUAD_MODE_EDGE_LIGHT: u32 = 3u;
const GRADIENT_FLAG_STOPS_MASK: u32 = 15u;
const GRADIENT_FLAG_RADIAL_BIT: u32 = 16u;
const GRADIENT_FLAG_MASKED_BIT: u32 = 32u;
const GRADIENT_FLAG_CONIC_BIT: u32 = 64u;
const GRADIENT_FLAG_MIXING_SHIFT: u32 = 7u;
const GRADIENT_FLAG_MIXING_MASK: u32 = 3u;
const GRADIENT_MIXING_ENCODED: u32 = 0u;
const GRADIENT_MIXING_LIGHT: u32 = 2u;
const POLY_FLAG_FILTER_SHIFT: u32 = 0u;
const POLY_FLAG_FILTER_MASK: u32 = 15u;
const POLY_FLAG_VIGNETTE_BIT: u32 = 16u;
const POLY_FLAG_CHROMA_BIT: u32 = 32u;
const POLY_FLAG_GRAIN_BIT: u32 = 64u;
const POLY_FLAG_HALATION_BIT: u32 = 128u;
const POLY_FLAG_BLOOM_BIT: u32 = 256u;
const POLY_FLAG_SHARPEN_BIT: u32 = 512u;
const POLY_FLAG_GLITCH_BIT: u32 = 1024u;
const COLOR_MODEL_LIGHT: u32 = 0u;
const COLOR_MODEL_DISPLAY: u32 = 1u;
const BLEND_MODE_NORMAL: u32 = 0u;
const BLEND_MODE_MULTIPLY: u32 = 1u;
const BLEND_MODE_SCREEN: u32 = 2u;
const BLEND_MODE_OVERLAY: u32 = 3u;
const BLEND_MODE_DARKEN: u32 = 4u;
const BLEND_MODE_LIGHTEN: u32 = 5u;
const BLEND_MODE_COLOR_DODGE: u32 = 6u;
const BLEND_MODE_COLOR_BURN: u32 = 7u;
const BLEND_MODE_SOFT_LIGHT: u32 = 8u;
const BLEND_MODE_HARD_LIGHT: u32 = 9u;
const BLEND_MODE_DIFFERENCE: u32 = 10u;
const BLEND_MODE_EXCLUSION: u32 = 11u;
const BLEND_MODE_HUE: u32 = 12u;
const BLEND_MODE_SATURATION: u32 = 13u;
const BLEND_MODE_COLOR: u32 = 14u;
const BLEND_MODE_LUMINOSITY: u32 = 15u;
const BLEND_MODE_SOURCE_ATOP: u32 = 16u;
const BLEND_MODE_DESTINATION_OVER: u32 = 17u;
const BLEND_MODE_DESTINATION_OUT: u32 = 18u;
const BLEND_MODE_DESTINATION_IN: u32 = 19u;
const BLEND_MODE_PLUS_DARKER: u32 = 20u;
const BLEND_MODE_PLUS_LIGHTER: u32 = 21u;
const SPRITE_VIBRANCY_NONE: u32 = 0u;
const SPRITE_VIBRANCY_AFFORDANCE: u32 = 2u;

struct FrameUniforms {
    viewport_pts: vec2<f32>,
    inv_viewport_pts: vec2<f32>,
    scale_factor: f32,
    color_model: u32,
    pointer_uv: vec2<f32>,
};

struct BlurParams {
    texel_size: vec2<f32>,
    offset: f32,
    _pad0: f32,
};

struct GroupParams {
    opacity: f32,
    blur: f32,
    blend: u32,
    color_model: u32,
    recolors: u32,
    _pad0: u32,
    _pad1: u32,
    _pad2: u32,
    recolor: array<vec4<f32>, 5>,
};

struct GlassBatchUniforms {
    viewport_pts: vec2<f32>,
    inv_viewport_pts: vec2<f32>,
    batch_offset: u32,
    batch_count: u32,
    pointer_uv: vec2<f32>,
    inv_scale: f32,
    color_model: u32,
};

struct JfaUniforms {
    tex_size: vec2<f32>,
    inv_tex_size: vec2<f32>,
    viewport_pts: vec2<f32>,
    inv_viewport_pts: vec2<f32>,
    pointer_uv: vec2<f32>,
    jump_step: f32,
    inst_index: u32,
    inv_scale: f32,
    color_model: u32,
};

// One clip of a chain (valdi_glass::ClipRect): a point is inside when it is inside this rounded
// rectangle and every clip reached through `parent`. Clip 0 is the viewport and ends the chain.
// A link that is its own `plane` clips nothing: the links under it, and what is drawn with them,
// are placed as if there were no tilt. `plane` is that link, 0 on the surface itself.
struct ClipRect {
    rect: vec4<f32>,
    radius: f32,
    squircle_n: f32,
    parent: u32,
    rotation: f32,
    corners: u32,
    plane: u32,
    tilt_x: f32,
    tilt_y: f32,
    fade: vec4<f32>,
};

// valdi_glass::kMaxClipChainDepth (MaxClipChainDepth in abi/scene_abi.json).
const CLIP_CHAIN_MAX: u32 = 6u;

struct QuadInstance {
    bounds: vec4<f32>,
    fill: vec4<f32>,
    fill2: vec4<f32>,
    edge_color: vec4<f32>,
    radius: f32,
    squircle_n: f32,
    rotation: f32,
    edge_width: f32,
    clip_id: u32,
    flags: u32,
    corners: u32,
    phase: f32,
};

struct ShadowInstance {
    bounds: vec4<f32>,
    radius: f32,
    blur: f32,
    offset_x: f32,
    offset_y: f32,
    color: vec4<f32>,
    corners: u32,
    squircle_n: f32,
    clip_id: u32,
    rotation: f32,
};

struct MonoSpriteInstance {
    bounds: vec4<f32>,
    uv: vec4<f32>,
    color: vec4<f32>,
    clip_id: u32,
    rotation: f32,
    vibrancy: u32,
    atlas_serial: u32,
};

struct PolySpriteInstance {
    bounds: vec4<f32>,
    uv: vec4<f32>,
    opacity: f32,
    radius: f32,
    squircle_n: f32,
    clip_id: u32,
    rotation: f32,
    atlas_serial: u32,
    corners: u32,
    flags: u32,
};

struct GlassInstance {
    bounds: vec4<f32>,
    radius: f32,
    bevel_width: f32,
    refract_strength: f32,
    blur_lod: f32,
    tint: vec4<f32>,
    rim_intensity: f32,
    saturation: f32,
    squircle_n: f32,
    merge_group: u32,
    inner_bevel_width: f32,
    vibrancy_lift: f32,
    edr_specular_gain: f32,
    inner_shadow_strength: f32,
    outer_stroke_alpha: f32,
    vel_x: f32,
    vel_y: f32,
    flags: u32,
    clip_id: u32,
    roughness: f32,
    body_inset: f32,
    corners: u32,
    merge_radius: f32,
    _pad0: u32,
    _pad1: u32,
    _pad2: u32,
};

struct JfaGlassInstance {
    bounds: vec4<f32>,
    uv: vec4<f32>,
    bevel_width: f32,
    refract_strength: f32,
    blur_lod: f32,
    rim_intensity: f32,
    tint: vec4<f32>,
    saturation: f32,
    edr_specular_gain: f32,
    vibrancy_lift: f32,
    shape_kind: u32,
    clip_id: u32,
    atlas_serial: u32,
    _pad0: u32,
    _pad1: u32,
};

struct VariableBlurInstance {
    bounds: vec4<f32>,
    grad_start: vec2<f32>,
    grad_end: vec2<f32>,
    tint: vec4<f32>,
    max_blur_lod: f32,
    radius: f32,
    squircle_n: f32,
    clip_id: u32,
};

struct MeshGradientInstance {
    bounds: vec4<f32>,
    colors: array<vec4<f32>, 9>,
    points: array<vec2<f32>, 9>,
    radius: f32,
    squircle_n: f32,
    time_sec: f32,
    clip_id: u32,
};

// A box, or a mask of the glyph atlas at `uv`, filled with a gradient. `line` counts from the top
// left of the box before it is turned: start and end, the centre and the radii of a radial one, or
// the centre of a conic one, where it starts and by how much y counts more than x for an angle.
// The stops are in what they are mixed in (GRADIENT_MIXING_*), and premultiplied.
struct GradientInstance {
    bounds: vec4<f32>,
    uv: vec4<f32>,
    line: vec4<f32>,
    stops: array<vec4<f32>, 8>,
    positions: array<vec4<f32>, 2>,
    radius: f32,
    squircle_n: f32,
    rotation: f32,
    opacity: f32,
    clip_id: u32,
    flags: u32,
    corners: u32,
    atlas_serial: u32,
    stroke_width: f32,
    _pad0: f32,
    _pad1: f32,
    _pad2: f32,
};

// A box filled by the shader of an effect package.
struct EffectInstance {
    bounds: vec4<f32>,
    params: array<vec4<f32>, 8>,
    radius: f32,
    squircle_n: f32,
    rotation: f32,
    opacity: f32,
    clip_id: u32,
    corners: u32,
    effect: u32,
    time_sec: f32,
    image_places: array<vec4<f32>, 2>,
    image_serial: u32,
    image2_serial: u32,
    touch_on: f32,
    _pad0: u32,
    touch: vec2<f32>,
    tilt: vec2<f32>,
};

fn quad_corner(vid: u32) -> vec2<f32> {
    if (vid == 0u) { return vec2<f32>(0.0, 0.0); }
    if (vid == 1u) { return vec2<f32>(1.0, 0.0); }
    if (vid == 2u) { return vec2<f32>(0.0, 1.0); }
    if (vid == 3u) { return vec2<f32>(1.0, 0.0); }
    if (vid == 4u) { return vec2<f32>(1.0, 1.0); }
    return vec2<f32>(0.0, 1.0);
}

// WGSL / Metal NDC: y = +1 top, y = -1 bottom.
// Naga automatically converts to Vulkan NDC (y = -1 top) on SPIR-V output!
fn pts_to_ndc(pos: vec2<f32>, inv_vp: vec2<f32>) -> vec4<f32> {
    let uv = pos * inv_vp;
    return vec4<f32>(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
}

fn safe_normalize(v: vec2<f32>, fallback: vec2<f32>) -> vec2<f32> {
    let l2 = dot(v, v);
    if (l2 > 1e-8) { return v * inverseSqrt(l2); }
    return fallback;
}

// The radius of the corner on whose side `p` lies, measured from the middle of the box. `radius`
// is that of the largest corner; `corners` holds how much smaller each one is, in 255ths of it, a
// byte for each from the top left clockwise. 0: they are all alike.
fn corner_radius(radius: f32, corners: u32, p: vec2<f32>) -> f32 {
    if (corners == 0u) { return radius; }
    let right = p.x >= 0.0;
    let index = select(select(0u, 1u, right), select(3u, 2u, right), p.y >= 0.0);
    return radius * (1.0 - f32((corners >> (index * 8u)) & 255u) / 255.0);
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
    if (abs(a) < 1e-5) { return p; }
    let cs = cos(a);
    let sn = sin(a);
    return vec2<f32>(p.x * cs - p.y * sn, p.x * sn + p.y * cs);
}

fn linear_srgb_to_oklab(c: vec3<f32>) -> vec3<f32> {
    let l = max(0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b, 0.0);
    let m = max(0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b, 0.0);
    let s = max(0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b, 0.0);
    let l_ = pow(l, 1.0 / 3.0);
    let m_ = pow(m, 1.0 / 3.0);
    let s_ = pow(s, 1.0 / 3.0);
    return vec3<f32>(
        0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
        1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
        0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
    );
}

fn oklab_to_linear_srgb(lab: vec3<f32>) -> vec3<f32> {
    let l_ = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
    let m_ = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
    let s_ = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
    let l = l_ * l_ * l_;
    let m = m_ * m_ * m_;
    let s = s_ * s_ * s_;
    return vec3<f32>(
         4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    );
}

fn srgb_encode(c: vec3<f32>) -> vec3<f32> {
    let v = max(c, vec3<f32>(0.0));
    return select(1.055 * pow(v, vec3<f32>(1.0 / 2.4)) - vec3<f32>(0.055), v * 12.92, v <= vec3<f32>(0.0031308));
}

fn srgb_decode(c: vec3<f32>) -> vec3<f32> {
    let v = max(c, vec3<f32>(0.0));
    return select(pow((v + vec3<f32>(0.055)) / 1.055, vec3<f32>(2.4)), v / 12.92, v <= vec3<f32>(0.04045));
}

// The ColorModel of the scene, which every fragment shader takes from its uniforms before anything
// else. Shaders reckon in linear light under both; what differs is what the layers hold, and with it
// how one thing is blended over another: light, or the values that a display is sent.
var<private> color_model: u32 = COLOR_MODEL_LIGHT;

// A premultiplied color, from linear light to what a layer holds, and back.
fn to_layer(c: vec4<f32>) -> vec4<f32> {
    if (color_model != COLOR_MODEL_DISPLAY) { return c; }
    let a = max(c.a, 1e-4);
    return vec4<f32>(srgb_encode(c.rgb / a) * a, c.a);
}

fn from_layer(c: vec4<f32>) -> vec4<f32> {
    if (color_model != COLOR_MODEL_DISPLAY) { return c; }
    let a = max(c.a, 1e-4);
    return vec4<f32>(srgb_decode(c.rgb / a) * a, c.a);
}

fn tpdf_ign_dither(pixel_pos: vec2<f32>) -> vec3<f32> {
    // Half a step of the display's, which in linear light is many steps in the dark. A scene of
    // display values must come out as it was stated, and is dithered once, when it is presented.
    if (color_model == COLOR_MODEL_DISPLAY) { return vec3<f32>(0.0); }
    let n1 = fract(52.9829189 * fract(dot(pixel_pos, vec2<f32>(0.06711056, 0.00583715))));
    let n2 = fract(52.9829189 * fract(dot(pixel_pos + vec2<f32>(17.0, 31.0), vec2<f32>(0.06711056, 0.00583715))));
    return vec3<f32>((n1 - n2) * (0.5 / 255.0));
}

// Apple macOS 26 Tahoe QuartzCore bit-exact Continuous-Curvature Supercircle SDF + outward normal
// Extends corner radius by 1.528665x with 4th-degree rational polynomial G2 continuity,
// smoothly degenerating per-axis to circular arc as r approaches half-size (zero curvature kink!).
//
// `corners_differ`: the continuous curve of a corner with little room is still turning where it
// reaches the middle of a side. It meets its like there, but not a corner of another radius: the two
// would leave a step in the side. So such a curve goes over to the arc, which is done turning by
// then, a quarter of the way into the lack of room rather than at the end of it, and on both axes.
fn sd_squircle_corner(p: vec2<f32>, hs: vec2<f32>, r_in: f32, n: f32, corners_differ: bool) -> vec3<f32> {
    let r = min(abs(r_in), min(hs.x, hs.y));
    let sp = vec2<f32>(select(-1.0, 1.0, p.x >= 0.0), select(-1.0, 1.0, p.y >= 0.0));
    let ap = abs(p);
    if (r < 1e-4) {
        let q = ap - hs;
        let d = max(q.x, q.y);
        let en = select(vec2<f32>(0.0, sp.y), vec2<f32>(sp.x, 0.0), q.x > q.y);
        return vec3<f32>(d, en.x, en.y);
    }
    if (n <= 2.1) {
        let q = ap - (hs - vec2<f32>(r));
        let qp = max(q, vec2<f32>(0.0));
        let l = length(qp);
        let d = l + min(max(q.x, q.y), 0.0) - r;
        let en = select(vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), q.x > q.y);
        let cn = select(en, qp / max(l, 1e-6), l > 1e-5) * sp;
        return vec3<f32>(d, cn.x, cn.y);
    }
    let r_ext = r * 1.5286649466;
    let q_ext = ap - hs + vec2<f32>(r_ext);
    // Bit-exact fast-path for all interior & straight-edge pixels (~85% of every panel/card):
    // when hs >= r_ext and at least one axis is inside the flat region, u_min == 0 -> t == 0 -> exact box SDF!
    if (hs.x >= r_ext && hs.y >= r_ext && (q_ext.x <= 0.0 || q_ext.y <= 0.0)) {
        let q = ap - hs;
        let d = max(q.x, q.y);
        let en = select(vec2<f32>(0.0, sp.y), vec2<f32>(sp.x, 0.0), q.x > q.y);
        return vec3<f32>(d, en.x, en.y);
    }
    let lack = (vec2<f32>(r_ext) - hs) / max(r * 0.5286650062, 1e-4);
    let corner_t = clamp(select(lack, vec2<f32>(max(lack.x, lack.y) * 4.0), corners_differ), vec2<f32>(0.0), vec2<f32>(1.0));
    let r_blend = mix(r_ext, r, max(corner_t.x, corner_t.y));
    let q_edge = ap - hs + vec2<f32>(r_blend);
    let u = max(vec2<f32>(0.0), q_ext / r_ext);
    let u_len = length(u);
    let u_max = max(u.x, u.y);
    let u_min = min(u.x, u.y);
    let t = select(clamp(u_min / u_max, 0.0, 1.0), 0.0, u_max == 0.0);
    let poly = (((-0.9260540009 * t + 3.1560099125) * t - 3.6412200928) * t + 1.2680300474) * t + 0.2685309947;
    let d_super = (u_len + 1.0) - 1.0 / (1.0 - t * t * clamp(u_len, 0.0, 1.0) * poly);
    let u_circ = max(vec2<f32>(0.0), u * 1.5286649466 - vec2<f32>(0.5286650062));
    let d_circ = length(u_circ) * 0.6541655660 + 0.3458344340;
    let dx = mix(d_super, d_circ, corner_t.x);
    let dy = mix(d_super, d_circ, corner_t.y);
    // Each side of a corner turns as long as there is room along it: the ends of a capsule are
    // round, and ease into its long sides.
    let w_xy = select(1.0 - 0.5 * t, 0.5 * t, u.y > u.x);
    let d_corner = (mix(dx, dy, w_xy) - 1.0) * r_ext;
    let d_inside = min(max(q_edge.x, q_edge.y), 0.0);
    let dist = d_inside + d_corner;
    let q_pos = max(vec2<f32>(0.0), q_edge);
    let edge_n = select(vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), q_edge.x > q_edge.y);
    let corner_n = safe_normalize(q_pos, edge_n);
    let n_out = select(edge_n, corner_n, (q_pos.x + q_pos.y) > 0.0) * sp;
    return vec3<f32>(dist, n_out.x, n_out.y);
}

fn sd_squircle_grad(p: vec2<f32>, hs: vec2<f32>, r_in: f32, n: f32) -> vec3<f32> {
    return sd_squircle_corner(p, hs, r_in, n, false);
}

// The same for a box whose corners may each have a radius of their own.
fn sd_box_grad(p: vec2<f32>, hs: vec2<f32>, radius: f32, corners: u32, n: f32) -> vec3<f32> {
    return sd_squircle_corner(p, hs, corner_radius(radius, corners, p), n, corners != 0u);
}

// Apple QuartzCore piecewise log2 mip mapping + refraction-coupled dynamic Blur LOD
// The last level of a pyramid. It holds the backdrop only in a frame with a glass that blurs past
// the third (FramePlanner::kUsualBlurLod), so nothing else may read that far.
const WIDEST_BLUR_LOD: f32 = 4.0;

fn apple_blur_radius_to_lod(blur_radius: f32) -> f32 {
    let r = select(blur_radius, blur_radius * 0.5 + 1.0, blur_radius < 2.0);
    return max(0.0, log2(max(r, 1e-4)));
}

fn apple_refract_blur_lod(d_eff: f32, base_blur_radius: f32, bevel_w: f32) -> f32 {
    let b = max(bevel_w, 1.0);
    let blur_dist = vec4<f32>(-b, -b * 0.55, -b * 0.20, 0.0);
    let blur_alpha = vec4<f32>(1.0, 0.18, 0.26, 0.34);
    let d_lo = blur_dist.xyz;
    let d_hi = blur_dist.yzw;
    let t3 = clamp((vec3<f32>(d_eff) - d_lo) / max(d_hi - d_lo, vec3<f32>(1e-4)), vec3<f32>(0.0), vec3<f32>(1.0));
    let scale = max(blur_alpha.x - dot(blur_alpha.yzw, t3), 0.0);
    return clamp(apple_blur_radius_to_lod(base_blur_radius * scale), 0.0, WIDEST_BLUR_LOD);
}

// Apple QuartzCore 3x4 affine color matrix (Face / Bleed / Transmissive Shadow)
fn apply_color_matrix_3x4(rgb: vec3<f32>, cm0: vec4<f32>, cm1: vec4<f32>, cm2: vec4<f32>) -> vec3<f32> {
    return vec3<f32>(
        dot(rgb, cm0.xyz) + cm0.w,
        dot(rgb, cm1.xyz) + cm1.w,
        dot(rgb, cm2.xyz) + cm2.w
    );
}

// Apple QuartzCore Holding Tone (premultiplied soft luminance hold near light edges)
fn apply_holding_tone(col: vec4<f32>, dist: f32, opacity: f32, d0: f32, d1: f32, sdr_white: f32) -> vec4<f32> {
    if (opacity <= 0.0) { return col; }
    let t = clamp((dist - d0) / max(d1 - d0, 1e-4), 0.0, 1.0);
    let w = (1.0 - t) * opacity;
    let a_clamped = clamp(col.a, 0.0, 1.0);
    let scaled_rgb = (col.rgb * sdr_white * a_clamped) / max(col.a, 1e-4);
    return mix(col, vec4<f32>(scaled_rgb, a_clamped), w);
}

// The distance to two shapes with a fillet of radius `k` between them: it changes nothing of either
// further than that from the other.
fn fused_distance(a: f32, b: f32, k: f32) -> f32 {
    let u = max(vec2<f32>(k - a, k - b), vec2<f32>(0.0));
    return max(k, min(a, b)) - length(u);
}

fn fused_grad(a: vec3<f32>, b: vec3<f32>, k: f32) -> vec3<f32> {
    let u = max(vec2<f32>(k - a.x, k - b.x), vec2<f32>(0.0));
    let nearest = select(b.yz, a.yz, a.x < b.x);
    let both = u.x * a.yz + u.y * b.yz;
    // Between two that face each other it goes through zero, and turns about there softly.
    let sum = u.x + u.y;
    let g = select(nearest, both / max(sum, 1e-4), sum > 1e-4);
    let n = g * inverseSqrt(dot(g, g) + 0.04);
    return vec3<f32>(fused_distance(a.x, b.x, k), n.x, n.y);
}

fn bevel_arc(t: f32) -> f32 {
    let tc = clamp(t, 0.0, 1.0);
    return 1.0 - sqrt(max(tc * (2.0 - tc), 0.0));
}

fn gaussian_erfc_poly(d: f32, sigma: f32) -> f32 {
    let x = d / max(sigma * 1.41421356, 1e-3);
    let ax = abs(x);
    let t = 1.0 / (1.0 + 0.3275911 * ax);
    let poly = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
    let erfc_ax = poly * exp(-ax * ax);
    return select(1.0 - 0.5 * erfc_ax, 0.5 * erfc_ax, x >= 0.0);
}

fn apply_vibrancy_matrix(rgb: vec3<f32>, sat: f32, lift: f32) -> vec3<f32> {
    let luma = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    return max(mix(vec3<f32>(luma), rgb, sat) + vec3<f32>(lift), vec3<f32>(-0.75));
}

fn preserve_hue_clamp(rgb: vec3<f32>, limit: f32) -> vec3<f32> {
    let mx = max(max(rgb.r, rgb.g), rgb.b);
    if (mx > limit) { return rgb * (limit / mx); }
    return max(rgb, vec3<f32>(-0.75));
}

// Apple QuartzCore home_affordance_base_lph: luminance-inverted premultiplied Overlay
// Ideal for Sheet Grabber pills, Home Indicators, and adaptive glass dividers.
fn eval_adaptive_affordance(bg_rgb: vec3<f32>, map_opacity: f32, overlay_opacity: f32) -> vec3<f32> {
    let luma = clamp(dot(max(bg_rgb, vec3<f32>(0.0)), vec3<f32>(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
    // Smooth polarity inversion: dark backdrop -> crisp bright (~0.88), bright backdrop -> deep charcoal (~0.18)
    let inv_tone = mix(0.88, 0.18, smoothstep(0.28, 0.72, luma));
    let mapped = mix(bg_rgb, vec3<f32>(inv_tone), clamp(map_opacity, 0.0, 1.0));
    // Standard Overlay blend with backdrop so it stays glassy & tinted instead of flat opaque gray
    let ov_lo = 2.0 * bg_rgb * mapped;
    let ov_hi = vec3<f32>(1.0) - 2.0 * (vec3<f32>(1.0) - bg_rgb) * (vec3<f32>(1.0) - mapped);
    let overlay_rgb = select(ov_hi, ov_lo, bg_rgb < vec3<f32>(0.5));
    return clamp(mix(mapped, overlay_rgb, clamp(overlay_opacity, 0.0, 1.0)), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Apple QuartzCore rim_outline_lph: zero-exp 7th-degree Horner Gaussian rim falloff + interior cutout.
// dist_px: outward distance from edge (>= 0 outside), rim_width: glow radius in px, body_alpha: interior coverage [0,1].
fn apple_soft_rim_alpha(dist_px: f32, rim_width: f32, body_alpha: f32) -> f32 {
    let w = max(rim_width, 1.0);
    let edge_fade = clamp(w + 1.0 - dist_px, 0.0, 1.0);
    let t = clamp((dist_px - 1.0) / w, 0.0, 1.0);
    let x = clamp(t * 0.5 + 0.5, 0.0, 1.0) * 4.0 - 2.0;
    let x2 = x * x;
    let poly = (((0.00295448 * x2 - 0.03445435) * x2 + 0.16821289) * x2 - 0.56054688) * x + 0.5;
    let soft_a = edge_fade * 2.0 * clamp(poly, 0.0, 0.5);
    // Exact interior cutout so glow hugs the outer rim without fogging interior glyphs
    let cutout = clamp(1.0 - max(dist_px * dist_px, 1.0) * body_alpha, 0.0, 1.0);
    return soft_a * cutout;
}

// The share of a point `x` along a line of half length `hl` that a Gaussian of `sigma` lights: the
// line smeared by it. Two lines that meet add up to one, so a joint is neither bright nor dark.
fn lit_length(x: f32, hl: f32, sigma: f32) -> f32 {
    return gaussian_erfc_poly(x - hl, sigma) - gaussian_erfc_poly(x + hl, sigma);
}

// How bright a beam is at `p`, whose line runs along x for `hl` to both sides of the middle, and
// which has faded out at `reach` from it: the Gaussian profile of a laser, and the wide faint one of
// the light that scatters out of it.
const BEAM_SCATTER: f32 = 0.09;
fn beam_intensity(p: vec2<f32>, hl: f32, reach: f32) -> f32 {
    let halo = reach / 3.0;
    let core = halo * 0.25;
    let sigma = vec2<f32>(core, halo);
    let across = exp(-0.5 * p.y * p.y / (sigma * sigma));
    return across.x * lit_length(p.x, hl, core) + BEAM_SCATTER * across.y * lit_length(p.x, hl, halo);
}

// Apple QuartzCore asg_frag_lph: zero-exp 7th-order even Horner subpixel Gaussian weight
fn apple_subpixel_gauss_weight(dist: f32, inv_sigma: f32) -> f32 {
    let x = clamp(abs(dist) * inv_sigma, 0.0, 2.5);
    let x2 = x * x;
    return max(0.0, (((-0.00412 * x2 + 0.04166) * x2 - 0.1998) * x2 + 0.5) * 2.0 - x2 * 0.08);
}
// Where a point of a tilted plane is seen: its place on the surface times its distance from the eye,
// and that distance, 1 at the surface (valdi_glass::Tilt).
const EYE_DISTANCE: f32 = 900.0; // valdi_glass::kEyeDistance
fn tilt_point(plane: ClipRect, pt: vec2<f32>) -> vec3<f32> {
    let center = plane.rect.xy + plane.rect.zw * 0.5;
    let p = rot2(pt - center, plane.rotation);
    let sn = vec2<f32>(plane.tilt_x, plane.tilt_y);
    let cs = sqrt(max(vec2<f32>(1.0) - sn * sn, vec2<f32>(0.0)));
    let w = max(0.05, 1.0 + (sn.y * p.x - sn.x * cs.y * p.y) / EYE_DISTANCE);
    return vec3<f32>(center * w + vec2<f32>(cs.y * p.x + sn.x * sn.y * p.y, cs.x * p.y), w);
}

// How many points of a tilted plane the pixels cover, for one of the surface: what an edge is
// smoothed over.
fn tilt_stretch(plane: ClipRect, w: f32) -> f32 {
    let sn = max(abs(plane.tilt_x), abs(plane.tilt_y));
    return w / max(sqrt(max(1.0 - sn * sn, 0.0)), 0.17);
}

// How much of what is `at` from the upper left corner of a clip is left where it fades towards its sides.
fn clip_fade(cr: ClipRect, at: vec2<f32>) -> f32 {
    if (all(cr.fade == vec4<f32>(0.0))) { return 1.0; }
    let nearer = min(at / max(cr.fade.xy, vec2<f32>(1e-3)), (cr.rect.zw - at) / max(cr.fade.zw, vec2<f32>(1e-3)));
    let left = clamp(nearer, vec2<f32>(0.0), vec2<f32>(1.0));
    return left.x * left.y;
}

// How much of a pixel at `pt` one clip of a chain lets through. `aa_half` is half the width of
// the rounded edge, in points; the straight sides cut hard.
fn clip_rect_coverage(cr: ClipRect, pt: vec2<f32>, aa_half: f32) -> f32 {
    let cl = cr.rect;
    if (cr.rotation != 0.0) {
        // The clip of a turned layer. No side of it runs along the pixels, so all of it is smoothed.
        let hs = cl.zw * 0.5;
        let turned_pt = rot2(pt - (cl.xy + hs), -cr.rotation);
        let edge = 1.0 - smoothstep(-aa_half, aa_half, sd_box_grad(turned_pt, hs, cr.radius, cr.corners, max(cr.squircle_n, 2.0)).x);
        return edge * clip_fade(cr, turned_pt + hs);
    }
    if (pt.x < cl.x || pt.y < cl.y || pt.x > cl.x + cl.z || pt.y > cl.y + cl.w) { return 0.0; }
    let faded = clip_fade(cr, pt - cl.xy);
    if (cr.radius <= 0.5) { return faded; }
    let ch = cl.zw * 0.5;
    let cp = pt - (cl.xy + ch);
    let cd = sd_box_grad(cp, ch, cr.radius, cr.corners, max(cr.squircle_n, 2.0)).x;
    return faded * (1.0 - smoothstep(-aa_half, aa_half, cd));
}
// @common-end

// @stage fullscreen
struct FullscreenOut {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
};

@vertex
fn fullscreen_vs(@builtin(vertex_index) vid: u32) -> FullscreenOut {
    let c = quad_corner(vid);
    var o: FullscreenOut;
    o.position = vec4<f32>(c.x * 2.0 - 1.0, 1.0 - c.y * 2.0, 0.0, 1.0);
    o.uv = c;
    return o;
}

// @stage quad
const OPT_QUAD_FX: bool = true;
@group(0) @binding(0) var<uniform> u_frame: FrameUniforms;
@group(0) @binding(1) var<storage, read> s_quads: array<QuadInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;

// How much of a pixel at `pt` the chain of clips starting at `clip_id` lets through. Each stage
// that binds s_clips declares this same function, since a stage is compiled on its own.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

// Where `pt`, drawn with clip `clip_id`, is seen, and over how many points an edge there is smoothed.
struct Seen {
    position: vec4<f32>,
    aa: f32,
};
fn seen_at(clip_id: u32, pt: vec2<f32>) -> Seen {
    let aa = 1.0 / max(u_frame.scale_factor, 1.0);
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return Seen(pts_to_ndc(pt, u_frame.inv_viewport_pts), aa); }
    let plane = s_clips[plane_id];
    let seen = tilt_point(plane, pt);
    return Seen(pts_to_ndc(seen.xy / seen.z, u_frame.inv_viewport_pts) * seen.z, aa * tilt_stretch(plane, seen.z));
}

struct QuadOut {
    @builtin(position) position: vec4<f32>,
    @location(0) local_pt: vec2<f32>,
    @location(1) half_size: vec2<f32>,
    @location(2) world_pt: vec2<f32>,
    @location(3) fill: vec4<f32>,
    @location(4) fill2: vec4<f32>,
    @location(5) edge_color: vec4<f32>,
    @location(6) params: vec4<f32>,
    @location(7) inv_scale: f32,
    @location(8) @interpolate(flat) clip_id: u32,
    @location(9) @interpolate(flat) flags: u32,
    @location(10) @interpolate(flat) corners: u32,
    @location(11) @interpolate(flat) tilt_shift: vec2<f32>,
};

// What a quad draws (QUAD_MODE_*), from its flags.
fn quad_mode_of(flags: u32) -> u32 {
    return (flags >> QUAD_FLAG_MODE_SHIFT) & QUAD_FLAG_MODE_MASK;
}

@vertex
fn quad_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> QuadOut {
    let q = s_quads[iid];
    let c = quad_corner(vid);
    // A fill reaches its outline; a glow and a beam reach edge_width past it.
    let quad_mode = quad_mode_of(q.flags);
    let pad = select(q.edge_width + 2.0, 1.5, quad_mode == QUAD_MODE_FILL);
    let center = q.bounds.xy + q.bounds.zw * 0.5;
    let local = (c - vec2<f32>(0.5)) * (q.bounds.zw + vec2<f32>(pad * 2.0));
    let pos = center + rot2(local, q.rotation);
    var o: QuadOut;
    let seen = seen_at(q.clip_id, pos);
    o.position = seen.position;
    o.local_pt = local;
    o.half_size = q.bounds.zw * 0.5;
    o.world_pt = pos;
    o.fill = q.fill;
    o.fill2 = q.fill2;
    o.edge_color = q.edge_color;
    o.params = vec4<f32>(q.radius, q.edge_width, max(q.squircle_n, 2.0), q.phase);
    o.inv_scale = seen.aa;
    o.clip_id = q.clip_id;
    o.flags = q.flags;
    o.corners = q.corners;
    let plane_id = s_clips[q.clip_id].plane;
    var t_shift = vec2<f32>(0.0);
    if (plane_id != 0u) {
        let pl = s_clips[plane_id];
        t_shift = vec2<f32>(pl.tilt_y, -pl.tilt_x) * 1.15;
    }
    o.tilt_shift = t_shift;
    return o;
}

@fragment
fn quad_fs(in: QuadOut) -> @location(0) vec4<f32> {
    color_model = u_frame.color_model;
    let clip_cov = clip_coverage(in.clip_id, in.world_pt, in.inv_scale * 0.5);
    if (clip_cov <= 0.001) { discard; }
    let dn = sd_box_grad(in.local_pt, in.half_size, in.params.x, in.corners, in.params.z);
    let d = dn.x;
    let aa = in.inv_scale;
    let alpha = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, d);
    // A Glow: Apple rim_outline_lph zero-exp 7th-degree Gaussian outer glow, nothing inside the outline.
    // A Beam: light added to what is behind it.
    let quad_mode = quad_mode_of(in.flags);
    if (OPT_QUAD_FX && quad_mode != QUAD_MODE_FILL) {
        if (quad_mode == QUAD_MODE_BEAM) {
            let lit = beam_intensity(in.local_pt, in.half_size.x, in.params.y) * clip_cov;
            if (lit <= 0.0005) { discard; }
            let along = clamp(in.local_pt.x / max(in.half_size.x * 2.0, 0.001) + 0.5, 0.0, 1.0);
            let light = mix(in.fill, in.fill2, along) * lit;
            return vec4<f32>(light.rgb, min(light.a, 1.0)); // Light, which a layer has added to it as it is.
        }
        if (quad_mode == QUAD_MODE_EDGE_LIGHT) {
            // Apple Intelligence SiriUICore-style perimeter light ribbon with organic wave modulation.
            let phase = in.params.w + (u_frame.pointer_uv.x * 6.2831853) + (u_frame.pointer_uv.y * 3.1415926);
            let ang = atan2(in.local_pt.y, in.local_pt.x);
            let wave = 0.5 + 0.5 * (sin(ang * 3.0 + phase) * 0.58 + sin(ang * 5.0 - phase * 1.35 + 1.2) * 0.42);
            let base_w = max(in.params.y, 4.0);
            let in_w = base_w * (0.72 + 0.46 * wave);
            let out_w = base_w * (0.42 + 0.28 * wave);
            let in_band = select(0.0, exp(-((-d) * (-d)) / max(in_w * in_w * 0.42, 0.25)), d <= 0.0);
            let out_band = select(0.0, apple_soft_rim_alpha(d, out_w, alpha), d > 0.0);
            let edge_core = exp(-(d * d) / max(aa * aa * 2.25, 0.25)) * 0.42;
            let glow_a = clamp((max(in_band, out_band) + edge_core) * (0.68 + 0.32 * wave), 0.0, 1.0) * max(in.edge_color.a, in.fill.a) * clip_cov;
            if (glow_a <= 0.001) { discard; }
            let cyc = fract((ang + phase) * 0.15915494);
            let lab_a = linear_srgb_to_oklab(in.fill.rgb);
            let lab_b = linear_srgb_to_oklab(in.fill2.rgb);
            let lab_c = linear_srgb_to_oklab(in.edge_color.rgb);
            var lab_mix: vec3<f32>;
            if (cyc < 0.3333333) {
                lab_mix = mix(lab_a, lab_b, cyc * 3.0);
            } else if (cyc < 0.6666667) {
                lab_mix = mix(lab_b, lab_c, (cyc - 0.3333333) * 3.0);
            } else {
                lab_mix = mix(lab_c, lab_a, (cyc - 0.6666667) * 3.0);
            }
            let ribbon_rgb = preserve_hue_clamp(max(oklab_to_linear_srgb(lab_mix), vec3<f32>(0.0)) * (1.0 + edge_core * 0.65), 1.85) + tpdf_ign_dither(in.position.xy);
            return to_layer(vec4<f32>(ribbon_rgb * glow_a, glow_a));
        }
        let rim_a = apple_soft_rim_alpha(max(d, 0.0), in.params.y, alpha) * in.edge_color.a * clip_cov;
        if (rim_a <= 0.001) { discard; }
        let rcol = in.edge_color.rgb + tpdf_ign_dither(in.position.xy);
        return to_layer(vec4<f32>(rcol * rim_a, rim_a));
    }
    if (alpha <= 0.001) { discard; }
    var col = in.fill;
    if (OPT_QUAD_FX) {
        if ((in.flags & QUAD_FLAG_CONIC_GRADIENT_BIT) != 0u) {
            // QuartzCore conic_shading / SwiftUI AngularGradient in perceptual OKLab space.
            let c_ang = atan2(in.local_pt.y, in.local_pt.x) + in.params.w;
            let cyc = fract(c_ang * 0.15915494 + 0.5);
            let lab0 = linear_srgb_to_oklab(in.fill.rgb);
            let lab1 = linear_srgb_to_oklab(in.fill2.rgb);
            if (in.edge_color.a > 0.01) {
                let lab2 = linear_srgb_to_oklab(in.edge_color.rgb);
                var lab_m: vec3<f32>;
                var a_m: f32;
                if (cyc < 0.3333333) {
                    let u = cyc * 3.0;
                    lab_m = mix(lab0, lab1, u);
                    a_m = mix(in.fill.a, in.fill2.a, u);
                } else if (cyc < 0.6666667) {
                    let u = (cyc - 0.3333333) * 3.0;
                    lab_m = mix(lab1, lab2, u);
                    a_m = mix(in.fill2.a, in.edge_color.a, u);
                } else {
                    let u = (cyc - 0.6666667) * 3.0;
                    lab_m = mix(lab2, lab0, u);
                    a_m = mix(in.edge_color.a, in.fill.a, u);
                }
                col = vec4<f32>(max(oklab_to_linear_srgb(lab_m), vec3<f32>(-0.75)), a_m);
            } else {
                let u = abs(cyc * 2.0 - 1.0);
                let lab_m = mix(lab0, lab1, u * u * (3.0 - 2.0 * u));
                col = vec4<f32>(max(oklab_to_linear_srgb(lab_m), vec3<f32>(-0.75)), mix(in.fill.a, in.fill2.a, u));
            }
        } else {
            let uv = (in.local_pt + in.half_size) / max(in.half_size * 2.0, vec2<f32>(1.0));
            let t_lin = select(clamp(uv.y, 0.0, 1.0), clamp((uv.x + uv.y) * 0.5, 0.0, 1.0), (in.flags & QUAD_FLAG_DIAGONAL_GRADIENT_BIT) != 0u);
            let t = t_lin * t_lin * (3.0 - 2.0 * t_lin);
            let diff = in.fill.rgb - in.fill2.rgb;
            if (dot(diff, diff) > 1e-4) {
                let lab = mix(linear_srgb_to_oklab(in.fill.rgb), linear_srgb_to_oklab(in.fill2.rgb), t);
                col = vec4<f32>(max(oklab_to_linear_srgb(lab), vec3<f32>(-0.75)), mix(in.fill.a, in.fill2.a, t));
            } else {
                col = mix(in.fill, in.fill2, t);
            }
        }
    }
    // LightVela Precision Matte PBT Keycap (the Keycap bit): crisp 3pt molded chamfer + subtle concave finger dish + tactile matte grain!
    // The shading needs a corner to chamfer, a cap of a key's size and enough of a body to shade.
    let min_hs_q = min(in.half_size.x, in.half_size.y);
    let is_vinyl_toy = OPT_QUAD_FX && (in.flags & QUAD_FLAG_KEYCAP_BIT) != 0u && in.params.x >= 4.0 && col.a > 0.25 && min_hs_q >= 4.0 && min_hs_q <= 56.0;
    if (is_vinyl_toy) {
        let chamfer_w = min(min_hs_q * 0.24, 3.5);
        let t_chamfer = clamp(-d / max(chamfer_w, 1.0), 0.0, 1.0);
        let on_chamfer = 1.0 - t_chamfer;
        let l2d = normalize(vec2<f32>(-0.46, -0.89));
        let edge_ndl = dot(dn.yz, l2d);
        // 1) Crisp 3pt precision chamfer: soft bright upper-left bevel + clean darker lower-right wall (solid keycap thickness, zero puffiness!)
        let top_bevel = on_chamfer * clamp(edge_ndl, 0.0, 1.0) * 0.14;
        let bot_wall  = on_chamfer * clamp(-edge_ndl, 0.0, 1.0) * 0.22;
        // 2) Subtle concave PBT finger-dish shading across flat top face (modern Teenage Engineering / Braun keycap feel)
        let dish_dir = dot(in.local_pt / max(in.half_size, vec2<f32>(1.0)), -l2d);
        let dish_grad = t_chamfer * dish_dir * 0.055;
        let luma_q = dot(max(col.rgb, vec3<f32>(0.0)), vec3<f32>(0.2126, 0.7152, 0.0722));
        // 3) Visible fine PBT bead-blasted matte micro-grain (luma-scaled so it reads cleanly on both dark & pastel caps)
        let p_g = floor(in.position.xy * 0.75);
        let n_coarse = fract(52.9829189 * fract(dot(p_g, vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
        let n_fine   = fract(52.9829189 * fract(dot(in.position.xy, vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
        let pbt_grain = (n_coarse * 0.55 + n_fine * 0.45) * (0.016 + 0.048 * sqrt(max(luma_q, 0.02)));
        var v_rgb = col.rgb * (1.0 - bot_wall + dish_grad) + vec3<f32>(1.0, 0.994, 0.988) * top_bevel + vec3<f32>(pbt_grain);
        col = vec4<f32>(max(v_rgb, vec3<f32>(0.0)), col.a);
    }
    // CoreUI-style analytical SDF emboss (OuterBevel, Smooth, InnerBevel, Colorize), inner shadow, and inner glow.
    if (OPT_QUAD_FX) {
        let inward_q = max(-d, 0.0);
        let l_emb = normalize(vec2<f32>(-0.44, -0.90));
        let emb_ndl = dot(dn.yz, l_emb);
        let has_colorize = (in.flags & QUAD_FLAG_EMBOSS_COLORIZE_BIT) != 0u;
        let has_outer_bevel = (in.flags & QUAD_FLAG_BEVEL_EMBOSS_BIT) != 0u;
        let has_smooth = (in.flags & QUAD_FLAG_SMOOTH_EMBOSS_BIT) != 0u;
        let has_inner_bevel = (in.flags & QUAD_FLAG_INNER_BEVEL_EMBOSS_BIT) != 0u;
        // Tint for CUIEmbossColorize: uses edge_color when supplied, otherwise a vibrant lift of the fill hue.
        let tint_hi = select(
            vec3<f32>(1.0),
            select(preserve_hue_clamp(col.rgb * 1.45 + vec3<f32>(0.18), 1.6), in.edge_color.rgb, in.edge_color.a > 0.01),
            has_colorize
        );
        let tint_lo = select(
            vec3<f32>(0.0),
            select(col.rgb * 0.25, in.edge_color.rgb * 0.22, in.edge_color.a > 0.01),
            has_colorize
        );
        // 1) CUIOuterBevelEmboss: crisp raised bevel (upper-left highlight, lower-right dark wall)
        if (has_outer_bevel) {
            let emb_w = clamp(min_hs_q * 0.18, 1.5, 4.0);
            let on_emb = 1.0 - clamp(inward_q / emb_w, 0.0, 1.0);
            let emb_hi = on_emb * on_emb * clamp(emb_ndl, 0.0, 1.0) * 0.24;
            let emb_lo = on_emb * on_emb * clamp(-emb_ndl, 0.0, 1.0) * 0.26;
            let shaded = mix(col.rgb * (1.0 - emb_lo), tint_lo, emb_lo * select(0.0, 0.45, has_colorize)) + tint_hi * emb_hi;
            col = vec4<f32>(preserve_hue_clamp(max(shaded, vec3<f32>(0.0)), 1.9), col.a);
        }
        // 2) CUISmoothEmboss (also default carrier when EmbossColorize is set standalone): wide pillowy S-curve relief
        if (has_smooth || (has_colorize && !has_outer_bevel && !has_inner_bevel)) {
            let sm_w = clamp(min_hs_q * 0.42, 3.0, 12.0);
            let t_sm = clamp(inward_q / sm_w, 0.0, 1.0);
            // Smoothstep derivative bell (peaks softly inside the rim, zero hard crease)
            let bell = (1.0 - t_sm) * (1.0 - t_sm) * (1.0 + 2.0 * t_sm);
            let sm_hi = bell * clamp(emb_ndl * 0.85 + 0.15, 0.0, 1.0) * 0.20;
            let sm_lo = bell * clamp(-emb_ndl * 0.85 + 0.10, 0.0, 1.0) * 0.22;
            let shaded = mix(col.rgb * (1.0 - sm_lo), tint_lo, sm_lo * select(0.0, 0.50, has_colorize)) + tint_hi * sm_hi;
            col = vec4<f32>(preserve_hue_clamp(max(shaded, vec3<f32>(0.0)), 1.9), col.a);
        }
        // 3) CUIInnerBevelEmboss (InvertMask + MultiplyMask): recessed stamped/engraved bevel (inverted light!)
        if (has_inner_bevel) {
            let ib_w = clamp(min_hs_q * 0.22, 2.0, 5.5);
            let on_ib = 1.0 - clamp(inward_q / ib_w, 0.0, 1.0);
            let profile = on_ib * on_ib;
            // Upper-left edge casts a recessed shadow inward; lower-right edge catches light!
            let rec_sh = profile * clamp(emb_ndl, 0.0, 1.0) * 0.34;
            let rec_hi = profile * clamp(-emb_ndl, 0.0, 1.0) * 0.24;
            let mul_depth = 1.0 - profile * 0.08;
            let shaded = mix(col.rgb * mul_depth * (1.0 - rec_sh), tint_lo, rec_sh * select(0.0, 0.45, has_colorize)) + tint_hi * rec_hi;
            col = vec4<f32>(preserve_hue_clamp(max(shaded, vec3<f32>(0.0)), 1.9), col.a);
        }
        // 4) CUIInnerShadow
        if ((in.flags & QUAD_FLAG_INNER_SHADOW_BIT) != 0u) {
            let sh_w = clamp(max(in.params.y * 2.5, min_hs_q * 0.22), 2.5, 10.0);
            let sh_fall = exp(-inward_q / max(sh_w * 0.45, 0.5));
            let top_bias = 0.35 + 0.65 * clamp(dot(dn.yz, normalize(vec2<f32>(-0.32, -0.95))), 0.0, 1.0);
            let sh_dark = sh_fall * top_bias * 0.28;
            col = vec4<f32>(col.rgb * max(1.0 - sh_dark, 0.55), col.a);
        }
        // 5) CUIInnerGlow
        if ((in.flags & QUAD_FLAG_INNER_GLOW_BIT) != 0u) {
            let gl_w = clamp(max(in.params.y * 2.5, min_hs_q * 0.25), 3.0, 12.0);
            let gl_fall = exp(-inward_q / max(gl_w * 0.48, 0.5));
            let gl_col = select(vec3<f32>(1.0), in.edge_color.rgb, in.edge_color.a > 0.01);
            let gl_a = select(0.32, in.edge_color.a * 0.55, in.edge_color.a > 0.01);
            col = vec4<f32>(preserve_hue_clamp(col.rgb + gl_col * (gl_fall * gl_a), 1.8), col.a);
        }
        // 6) Anisotropic Brushed Titanium / Satin Metal (Apple Card / brushed dial bow-tie sheen)
        if ((in.flags & QUAD_FLAG_BRUSHED_METAL_BIT) != 0u) {
            let r_len = max(length(in.local_pt), 1e-3);
            let ang = atan2(in.local_pt.y, in.local_pt.x);
            let ptr_ang = atan2(u_frame.pointer_uv.y - 0.5, u_frame.pointer_uv.x - 0.5) + in.params.w;
            let delta = ang - ptr_ang;
            // Classic anisotropic dual-lobe bow-tie specular band
            let primary_lobe = pow(0.5 + 0.5 * cos(delta * 2.0), 3.2);
            let cross_lobe = pow(0.5 + 0.5 * sin(delta * 2.0), 5.0) * 0.35;
            // Fine concentric brushed micro-grooves (energy-conserving zero-mean)
            let groove = (sin(r_len * 2.6 + sin(ang * 6.0) * 0.4) * 0.5 + (fract(52.9829189 * fract(floor(r_len * 1.4) * 0.06711056)) - 0.5)) * 0.045;
            let rim_fresnel = exp(-inward_q / max(min_hs_q * 0.14, 2.0)) * 0.16;
            let metal_tint = mix(col.rgb, vec3<f32>(0.94, 0.96, 1.0), 0.45);
            let brushed = col.rgb * (0.86 + groove + primary_lobe * 0.24) + metal_tint * ((primary_lobe * 0.28 + cross_lobe * 0.14 + rim_fresnel));
            col = vec4<f32>(preserve_hue_clamp(max(brushed, vec3<f32>(0.0)), 1.95), col.a);
        }
        // 7) Group B1: CoreImage _lenticularHalo / _starshine chromatic lens flare & 6-ray starshine
        if ((in.flags & QUAD_FLAG_LENS_FLARE_BIT) != 0u) {
            let norm_p = in.local_pt / max(min_hs_q, 1.0);
            let f_off = vec2<f32>(cos(in.params.w) * 0.35, sin(in.params.w) * 0.25) + (u_frame.pointer_uv - vec2<f32>(0.5)) * 0.6;
            let q = norm_p - f_off;
            let r = max(length(q), 1e-4);
            let ang = atan2(q.y, q.x) + in.params.w * 0.5;
            let core = exp(-r * r * 14.0) * 0.85;
            let rays = pow(abs(cos(ang * 3.0)), 16.0) * exp(-r * 2.6) * 0.55;
            // Chromatic lenticular halo ring (R/G/B slightly offset rings)
            let halo_r = exp(-pow((r - 0.62) * 11.0, 2.0));
            let halo_g = exp(-pow((r - 0.58) * 11.0, 2.0));
            let halo_b = exp(-pow((r - 0.54) * 11.0, 2.0));
            let flare_rgb = vec3<f32>(1.0, 0.96, 0.90) * (core + rays) + vec3<f32>(halo_r, halo_g, halo_b) * 0.38;
            col = vec4<f32>(preserve_hue_clamp(col.rgb + flare_rgb, 2.0), col.a);
        }
        // 7b) CoreImage _sunbeams warm volumetric radial rays
        if ((in.flags & QUAD_FLAG_SUNBEAMS_BIT) != 0u) {
            let norm_p = in.local_pt / max(min_hs_q, 1.0);
            let r = max(length(norm_p), 1e-4);
            let ang = atan2(norm_p.y, norm_p.x);
            let beam_a = 0.5 + 0.5 * sin(ang * 12.0 + in.params.w * 1.4);
            let beam_b = 0.5 + 0.5 * sin(ang * 7.0 - in.params.w * 0.9 + 1.1);
            let beams = pow(beam_a * 0.65 + beam_b * 0.35, 2.2) * exp(-r * 1.35) * 0.62;
            let sun_core = exp(-r * r * 6.5) * 0.55;
            let sun_col = select(vec3<f32>(1.0, 0.84, 0.48), in.edge_color.rgb, in.edge_color.a > 0.01);
            col = vec4<f32>(preserve_hue_clamp(col.rgb + sun_col * (beams + sun_core), 2.0), col.a);
        }
        // 8) Group B2: CoreImage _spotLight & _vignetteeffect (focused illumination + velvet edge vignette)
        if ((in.flags & QUAD_FLAG_SPOT_VIGNETTE_BIT) != 0u) {
            let norm_p = in.local_pt / max(in.half_size, vec2<f32>(1.0));
            let spot_c = (u_frame.pointer_uv - vec2<f32>(0.5)) * 0.7 + vec2<f32>(cos(in.params.w) * 0.22, sin(in.params.w) * 0.18);
            let sd2 = dot(norm_p - spot_c, norm_p - spot_c);
            let spot = exp(-sd2 * 1.85);
            let vig = clamp(1.0 - dot(norm_p, norm_p) * 0.52, 0.28, 1.0);
            let lit_rgb = col.rgb * (0.48 + 0.72 * spot) * vig + vec3<f32>(1.0, 0.98, 0.94) * (spot * 0.14);
            col = vec4<f32>(preserve_hue_clamp(max(lit_rgb, vec3<f32>(0.0)), 1.9), col.a);
        }
        // 9) Group B4: NanoUniverse calliope_atmosphere Rayleigh blue-to-amber planetary limb glow
        if ((in.flags & QUAD_FLAG_ATMOSPHERE_BIT) != 0u) {
            let limb_w = clamp(min_hs_q * 0.38, 6.0, 24.0);
            let limb = exp(-inward_q / max(limb_w * 0.42, 1.0));
            let sun_dir = normalize(vec2<f32>(cos(in.params.w - 0.7), sin(in.params.w - 0.7)));
            let sun_dot = dot(dn.yz, sun_dir);
            let day = smoothstep(-0.35, 0.65, sun_dot);
            let twilight = exp(-pow((sun_dot + 0.08) * 3.2, 2.0));
            let rayleigh = vec3<f32>(0.22, 0.58, 1.0) * (0.45 + 0.85 * day);
            let mie_amber = vec3<f32>(1.0, 0.52, 0.18) * (twilight * 0.75);
            col = vec4<f32>(preserve_hue_clamp(col.rgb + (rayleigh + mie_amber) * (limb * 0.68), 2.0), col.a);
        }
        // 10) Group C4: CoreImage _pageCurlWithShadow / _accordionFold physical paper fold shading
        let fold_mode = (in.flags >> QUAD_FLAG_PAGE_FOLD_SHIFT) & QUAD_FLAG_PAGE_FOLD_MASK;
        if (fold_mode == 1u) {
            // PageCurl: bottom-right diagonal fold with curled back-face, specular cylinder crest & contact shadow
            let uv_p = (in.local_pt + in.half_size) / max(in.half_size * 2.0, vec2<f32>(1.0));
            let curl_amt = 0.28 + 0.18 * (0.5 + 0.5 * sin(in.params.w));
            let diag = (1.0 - uv_p.x) + (1.0 - uv_p.y);
            let fold_d = diag - curl_amt * 1.4;
            if (0.0 > fold_d) {
                // Curled back-face showing fill2 (or light paper underside) with cylindrical highlight
                let back_c = select(mix(col.rgb, vec3<f32>(0.92, 0.94, 0.98), 0.55), in.fill2.rgb, dot(in.fill2.rgb - in.fill.rgb, in.fill2.rgb - in.fill.rgb) > 1e-4);
                let cyl = exp(-pow((fold_d + 0.06) * 14.0, 2.0)) * 0.32;
                let back_shade = clamp(0.76 + (-fold_d) * 0.55, 0.65, 1.05);
                col = vec4<f32>(preserve_hue_clamp(back_c * back_shade + vec3<f32>(1.0) * cyl, 1.9), col.a);
            } else {
                // Soft contact shadow cast onto underlying page
                let c_sh = exp(-fold_d * 10.5) * 0.34;
                col = vec4<f32>(col.rgb * (1.0 - c_sh), col.a);
            }
        } else if (fold_mode == 2u) {
            // AccordionFold: 4-panel alternating lit/shaded paper pleats with crease valley shadows
            let uv_x = clamp((in.local_pt.x + in.half_size.x) / max(in.half_size.x * 2.0, 1.0), 0.0, 1.0);
            let depth = 0.55 + 0.45 * (0.5 + 0.5 * cos(in.params.w));
            let pleat_t = uv_x * 4.0;
            let pleat_f = fract(pleat_t);
            let odd = (u32(floor(pleat_t)) & 1u) != 0u;
            let slope_lit = select(1.0 + 0.18 * depth, 1.0 - 0.26 * depth, odd);
            let crease = exp(-min(pleat_f, 1.0 - pleat_f) * 16.0) * (0.18 * depth);
            col = vec4<f32>(max(col.rgb * (slope_lit - crease), vec3<f32>(0.0)), col.a);
        } else if (fold_mode == 3u) {
            // Material / Fluid Tap Ripple: expanding pointer-centered wave crest + press fill + edge conduction
            let rp = clamp(in.params.w, 0.0, 1.0);
            if (rp > 0.002 && rp < 0.998) {
                let origin_pt = u_frame.pointer_uv * u_frame.viewport_pts;
                let r_dist = length(in.world_pt - origin_pt);
                let max_rad = max(length(in.half_size * 2.0), 60.0);
                let wave_r = rp * max_rad * 1.12;
                let band_w = max(14.0, max_rad * 0.14);
                let ring_d = r_dist - wave_r;
                let fade = (1.0 - rp) * smoothstep(0.0, 0.06, rp);
                let crest = exp(-(ring_d * ring_d) / (band_w * band_w)) * fade;
                let fill_disc = (1.0 - smoothstep(wave_r - band_w * 0.6, wave_r + band_w * 0.4, r_dist)) * (fade * 0.22);
                let edge_cond = exp(-inward_q / max(min_hs_q * 0.18, 2.5)) * (crest * 0.55);
                let rip_col = select(vec3<f32>(1.0, 0.98, 0.96), in.edge_color.rgb, in.edge_color.a > 0.01);
                col = vec4<f32>(preserve_hue_clamp(col.rgb + rip_col * (fill_disc + crest * 0.34 + edge_cond), 2.1), col.a);
            }
        }
        // 11) Procedural Surface Materials (5-bit SurfaceMaterial enum: 1..31; coupled to pointer_uv + 3D tiltX/tiltY!)
        let surf_mat = (in.flags >> QUAD_FLAG_SURFACE_MATERIAL_SHIFT) & QUAD_FLAG_SURFACE_MATERIAL_MASK;
        let holo_uv = (u_frame.pointer_uv - vec2<f32>(0.5)) + in.tilt_shift;
        if (surf_mat > 0u) {
            if (surf_mat == 1u) {
                // 1: Thin-Film Optical Interference Iridescent Foil (Airy OPD + anisotropic micro-groove + 3D tilt sweep)
                let uv_i = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let view_shift = holo_uv * 2.4;
                let tilt_v = dot(uv_i, normalize(vec2<f32>(0.68, 0.73) + view_shift * 0.48));
                let micro_groove = sin(dot(in.local_pt, vec2<f32>(0.82, -0.57)) * 1.45) * 0.14;
                let opd = 2.8 + tilt_v * 3.8 + sin(uv_i.x * 3.1 - uv_i.y * 2.4 + in.params.w) * 0.65 + micro_groove;
                let spec_rgb = vec3<f32>(0.5) + vec3<f32>(0.5) * cos(opd * 2.0943951 + vec3<f32>(0.0, 2.0943951, 4.1887902));
                let fresnel = pow(clamp(1.0 - abs(dot(normalize(vec3<f32>(uv_i * 0.58 - view_shift * 0.36, 1.0)), vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 1.5);
                let foil_band = exp(-pow((tilt_v - sin(in.params.w * 0.7) * 0.48) * 2.6, 2.0)) * 0.44;
                let rim_foil = exp(-inward_q / max(min_hs_q * 0.22, 2.0)) * 0.26;
                let foil_rgb = mix(col.rgb, col.rgb * (0.68 + 0.62 * spec_rgb) + spec_rgb * (0.15 + 0.34 * fresnel + foil_band + rim_foil), 0.82);
                col = vec4<f32>(preserve_hue_clamp(max(foil_rgb, vec3<f32>(0.0)), 2.0), col.a);
            } else if (surf_mat == 2u) {
                // 2: 2x2 Twill Carbon-Fiber Weave (procedural normal field + crevice AO + dual-axis anisotropic sheen + clearcoat)
                let cell = in.local_pt * 0.28;
                let cell_i = vec2<i32>(floor(cell));
                let cell_f = fract(cell);
                let twill = ((cell_i.x + cell_i.y) & 3) < 2;
                let fiber_u = select(cell_f.x, cell_f.y, twill);
                let fiber_v = select(cell_f.y, cell_f.x, twill);
                let arch = sin(fiber_u * 3.14159265);
                let slope_c = cos(fiber_u * 3.14159265) * 0.65;
                let strand = 0.86 + 0.14 * sin(fiber_v * 25.132741);
                let crevice_ao = smoothstep(0.0, 0.16, fiber_u) * smoothstep(0.0, 0.16, 1.0 - fiber_u);
                let n_carb = normalize(select(vec3<f32>(slope_c, 0.0, 1.0), vec3<f32>(0.0, slope_c, 1.0), twill));
                let l_carb = normalize(vec3<f32>(holo_uv * 1.5 + vec2<f32>(-0.35, -0.55), 0.92));
                let h_carb = normalize(l_carb + vec3<f32>(0.0, 0.0, 1.0));
                let spec_c = pow(clamp(dot(n_carb, h_carb), 0.0, 1.0), 20.0) * (0.34 + 0.28 * arch);
                let clearcoat = pow(clamp(dot(vec3<f32>(0.0, 0.0, 1.0), h_carb), 0.0, 1.0), 42.0) * 0.16;
                let diff_c = (0.50 + 0.50 * arch * (0.72 + 0.28 * crevice_ao)) * strand;
                col = vec4<f32>(preserve_hue_clamp(col.rgb * diff_c + vec3<f32>(0.90, 0.93, 0.98) * (spec_c + clearcoat), 1.9), col.a);
            } else if (surf_mat == 3u) {
                // 3: Dual-Layer Refractive Water Caustics (interference network + node bloom + chromatic dispersion)
                let p_w = in.local_pt * 0.055;
                let t_w = in.params.w * 0.85;
                let w1 = sin(p_w.x * 2.1 + t_w + sin(p_w.y * 1.9 - t_w * 0.7));
                let w2 = cos(p_w.y * 2.3 - t_w * 0.9 + cos(p_w.x * 1.7 + t_w * 0.6));
                let w3 = sin((p_w.x + p_w.y) * 1.65 + t_w * 0.55);
                let w4 = cos((p_w.x - p_w.y) * 2.45 - t_w * 0.72);
                let c_r = pow(clamp(1.0 - abs(w1 + w2 * 0.72 + w3 * 0.35 + w4 * 0.20) * 0.54, 0.0, 1.0), 4.4);
                let c_g = pow(clamp(1.0 - abs(w1 * 0.96 + w2 * 0.76 + w3 * 0.38 + w4 * 0.18) * 0.54, 0.0, 1.0), 4.4);
                let c_b = pow(clamp(1.0 - abs(w1 * 0.92 + w2 * 0.80 + w3 * 0.42 + w4 * 0.16) * 0.54, 0.0, 1.0), 4.4);
                let node_bloom = pow(clamp((c_r + c_g + c_b) * 0.333, 0.0, 1.0), 2.2) * 0.42;
                let caust_tint = select(vec3<f32>(0.52, 0.90, 1.0), in.edge_color.rgb, in.edge_color.a > 0.01);
                let caust_rgb = vec3<f32>(c_r, c_g, c_b) * caust_tint * 0.62 + vec3<f32>(0.85, 0.97, 1.0) * node_bloom;
                col = vec4<f32>(preserve_hue_clamp(col.rgb + caust_rgb, 2.0), col.a);
            } else if (surf_mat == 4u) {
                // 4: 3-Layer Domain-Warped Aurora Silk Curtain (OKLab interpolation + vertical geomagnetic striations)
                let uv_a = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let ph_a = in.params.w * 0.75 + (u_frame.pointer_uv.x - 0.5) * 1.8;
                let w_a1 = sin(uv_a.x * 2.6 + ph_a + sin(uv_a.y * 2.1 - ph_a * 0.6) * 0.9);
                let w_a2 = sin(uv_a.x * 4.1 - ph_a * 0.8 + cos(uv_a.y * 3.2 + ph_a * 0.5) * 0.75);
                let w_a3 = cos(uv_a.x * 6.2 + ph_a * 1.15 - sin(uv_a.y * 2.7 + ph_a * 0.4) * 0.6);
                let ribbon1 = exp(-pow((uv_a.y * 1.15 - w_a1 * 0.36) * 2.8, 2.0));
                let ribbon2 = exp(-pow((uv_a.y * 1.15 + 0.16 - w_a2 * 0.30) * 3.4, 2.0));
                let ribbon3 = exp(-pow((uv_a.y * 1.15 - 0.22 - w_a3 * 0.22) * 4.2, 2.0));
                let striation = 0.78 + 0.22 * sin(uv_a.x * 26.0 + w_a1 * 3.5 + ph_a * 1.4);
                let c1 = select(vec3<f32>(0.10, 0.90, 0.74), in.fill2.rgb, dot(in.fill2.rgb - in.fill.rgb, in.fill2.rgb - in.fill.rgb) > 1e-4);
                let c2 = select(vec3<f32>(0.58, 0.32, 1.0), in.edge_color.rgb, in.edge_color.a > 0.01);
                let lab_a = mix(linear_srgb_to_oklab(max(c1, vec3<f32>(0.0))), linear_srgb_to_oklab(max(c2, vec3<f32>(0.0))), clamp(0.5 + 0.5 * sin(uv_a.x * 1.8 + ph_a), 0.0, 1.0));
                let silk_rgb = max(oklab_to_linear_srgb(lab_a), vec3<f32>(0.0)) * ((ribbon1 * 0.52 + ribbon2 * 0.36 + ribbon3 * 0.24) * striation);
                col = vec4<f32>(preserve_hue_clamp(col.rgb + silk_rgb, 2.0), col.a);
            } else if (surf_mat == 5u) {
                // 5: Charlie-Sheen Grazing-Angle Microfiber Velvet / Suede (inverted Fresnel rim + directional nap)
                let uv_v = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let nap_dir = normalize(holo_uv * 1.6 + vec2<f32>(0.25, -0.45));
                let nap_n = fract(52.9829189 * fract(dot(floor(in.position.xy * 0.85), vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
                let n_vel = normalize(vec3<f32>(uv_v * 0.65 + nap_dir * 0.25, 1.0));
                let ndv = clamp(n_vel.z, 0.0, 1.0);
                let sin2_h = max(1.0 - ndv * ndv, 0.0);
                let charlie = pow(sin2_h, 0.85) * 0.65;
                let edge_nap = exp(-inward_q / max(min_hs_q * 0.35, 3.0)) * 0.36;
                let sheen_tint = mix(col.rgb, vec3<f32>(1.0, 0.96, 0.94), 0.55);
                let vel_rgb = col.rgb * (0.72 + 0.14 * dot(uv_v, nap_dir) + nap_n * 0.06) + sheen_tint * (charlie + edge_nap);
                col = vec4<f32>(preserve_hue_clamp(max(vel_rgb, vec3<f32>(0.0)), 1.9), col.a);
            } else if (surf_mat == 6u) {
                // 6: Liquid Mercury / Studio-Softbox Chrome Reflection (flowing normal ripples + 3D tilt studio env)
                let uv_m = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let t_m = in.params.w * 0.9;
                let gx = cos(uv_m.x * 3.4 + t_m + sin(uv_m.y * 2.8 - t_m * 0.6)) * 0.42;
                let gy = sin(uv_m.y * 3.1 - t_m * 0.8 + cos(uv_m.x * 2.6 + t_m * 0.5)) * 0.42;
                let n_m = normalize(vec3<f32>(gx + holo_uv.x * 0.95, gy + holo_uv.y * 0.95, 1.0));
                let r_m = reflect(vec3<f32>(0.0, 0.0, -1.0), n_m);
                let horizon = smoothstep(-0.18, 0.24, r_m.y);
                let softbox1 = smoothstep(0.55, 0.88, dot(r_m, normalize(vec3<f32>(-0.45, -0.65, 0.60))));
                let softbox2 = smoothstep(0.62, 0.92, dot(r_m, normalize(vec3<f32>(0.65, 0.35, 0.65))));
                let env_base = mix(vec3<f32>(0.10, 0.12, 0.16), vec3<f32>(0.82, 0.86, 0.94), horizon);
                let env_hi = vec3<f32>(1.25, 1.28, 1.35) * softbox1 + vec3<f32>(0.95, 0.88, 0.80) * (softbox2 * 0.72);
                let chrome_tint = mix(vec3<f32>(0.88, 0.91, 0.96), col.rgb * 1.4, 0.35);
                let merc_rgb = (env_base + env_hi) * chrome_tint;
                col = vec4<f32>(preserve_hue_clamp(max(merc_rgb, vec3<f32>(0.0)), 2.2), col.a);
            } else if (surf_mat == 7u) {
                // 7: Dual-Layer Pointer & 3D-Tilt Parallax Starfield + Cosmic Nebula Clouds
                let uv_s = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let par = holo_uv * 0.48;
                let neb_p = uv_s * 2.2 + par * 0.8;
                let neb_w = sin(neb_p.x * 1.9 + in.params.w * 0.35 + sin(neb_p.y * 2.3)) * cos(neb_p.y * 1.7 - in.params.w * 0.25);
                let neb_m = smoothstep(-0.15, 0.85, neb_w) * 0.45;
                let neb_c = mix(vec3<f32>(0.24, 0.12, 0.68), vec3<f32>(0.08, 0.62, 0.86), clamp(0.5 + 0.5 * uv_s.x, 0.0, 1.0));
                var star_acc = vec3<f32>(0.0);
                for (var layer = 0u; layer < 2u; layer++) {
                    let scale_l = select(14.0, 24.0, layer == 1u);
                    let shift_l = par * select(1.6, 0.7, layer == 1u) + vec2<f32>(f32(layer) * 19.3, f32(layer) * 7.1);
                    let g_p = (uv_s + shift_l) * scale_l;
                    let g_id = floor(g_p);
                    let g_f = fract(g_p) - vec2<f32>(0.5);
                    let h1 = fract(sin(dot(g_id, vec2<f32>(127.1, 311.7))) * 43758.5453);
                    let h2 = fract(sin(dot(g_id, vec2<f32>(269.5, 183.3))) * 43758.5453);
                    if (h1 > 0.78) {
                        let jitter = (vec2<f32>(h1, h2) - vec2<f32>(0.5)) * 0.62;
                        let d_star = length(g_f - jitter);
                        let twinkle = 0.65 + 0.35 * sin(in.params.w * 2.6 + h1 * 40.0);
                        let bright = exp(-d_star * d_star * select(42.0, 75.0, layer == 1u)) * twinkle;
                        let s_col = mix(vec3<f32>(0.72, 0.86, 1.0), vec3<f32>(1.0, 0.88, 0.68), h2);
                        star_acc += s_col * bright * select(1.15, 0.75, layer == 1u);
                    }
                }
                col = vec4<f32>(preserve_hue_clamp(col.rgb + neb_c * neb_m + star_acc, 2.2), col.a);
            } else if (surf_mat == 8u) {
                // 8: Walnut / Oak Wood Grain (domain-warped growth rings + fine vessel pores + satin varnish sheen)
                let p_wd = in.local_pt * vec2<f32>(0.025, 0.11);
                let warp_w = sin(p_wd.x * 2.4 + cos(p_wd.y * 1.1)) * 0.85 + sin(p_wd.x * 5.7 - p_wd.y * 0.6) * 0.25;
                let ring_v = fract((p_wd.y + warp_w) * 1.35);
                let ring = smoothstep(0.0, 0.18, ring_v) * (1.0 - smoothstep(0.75, 1.0, ring_v));
                let pore = 0.90 + 0.10 * sin(in.local_pt.x * 0.45 + sin(in.local_pt.y * 2.8) * 3.0);
                let dark_wd = col.rgb * 0.56;
                let light_wd = col.rgb * 1.24 + vec3<f32>(0.06, 0.03, 0.01);
                let varnish = pow(clamp(1.0 - abs(in.local_pt.y / max(in.half_size.y, 1.0) - (u_frame.pointer_uv.y - 0.5) * 1.2), 0.0, 1.0), 6.0) * 0.14;
                col = vec4<f32>(preserve_hue_clamp(mix(dark_wd, light_wd, ring) * pore + vec3<f32>(1.0, 0.95, 0.88) * varnish, 1.9), col.a);
            } else if (surf_mat == 9u) {
                // 9: Carrara / Nero Marquina Marble Vein (multi-octave domain-warped mineral veins + polished gloss)
                let uv_mb = in.local_pt * 0.028;
                let w_m1 = sin(uv_mb.x * 1.8 + cos(uv_mb.y * 2.1) * 1.3) + 0.5 * cos(uv_mb.y * 3.5 - uv_mb.x * 2.2);
                let w_m2 = sin((uv_mb.x * 2.4 + uv_mb.y * 1.9 + w_m1 * 1.6) * 2.2);
                let vein_main = pow(clamp(1.0 - abs(w_m2), 0.0, 1.0), 7.5);
                let vein_fine = pow(clamp(1.0 - abs(sin((uv_mb.x * 4.2 - uv_mb.y * 3.8 + w_m1 * 2.4) * 2.0)), 0.0, 1.0), 12.0) * 0.55;
                let vein_c = select(mix(vec3<f32>(0.36, 0.39, 0.44), vec3<f32>(0.85, 0.72, 0.42), clamp(1.0 - dot(col.rgb, vec3<f32>(0.333)) * 2.0, 0.0, 1.0)), in.edge_color.rgb, in.edge_color.a > 0.01);
                let polish = pow(clamp(1.0 - length(in.local_pt / max(in.half_size, vec2<f32>(1.0)) - (u_frame.pointer_uv - vec2<f32>(0.5)) * 1.4), 0.0, 1.0), 4.0) * 0.14;
                col = vec4<f32>(preserve_hue_clamp(mix(col.rgb, vein_c, clamp(vein_main * 0.72 + vein_fine, 0.0, 0.92)) + vec3<f32>(1.0) * polish, 2.0), col.a);
            } else if (surf_mat == 10u) {
                // 10: Luxury Watch Dial Guilloche Engraving (dual-frequency rose-engine lathe interference + metallic glint)
                let p_g = in.local_pt / max(min_hs_q, 1.0);
                let r_g = length(p_g);
                let a_g = atan2(p_g.y, p_g.x);
                let wave_g1 = sin(r_g * 34.0 + sin(a_g * 12.0 + in.params.w * 0.4) * 2.2);
                let wave_g2 = sin(r_g * 34.0 - sin(a_g * 12.0 - in.params.w * 0.4) * 2.2);
                let engrave = (wave_g1 + wave_g2) * 0.25 + 0.5;
                let lathe_ang = a_g - atan2(u_frame.pointer_uv.y - 0.5, u_frame.pointer_uv.x - 0.5);
                let glint = pow(abs(cos(lathe_ang * 2.0)), 6.0) * (0.22 + 0.32 * engrave);
                col = vec4<f32>(preserve_hue_clamp(col.rgb * (0.76 + 0.34 * engrave) + vec3<f32>(0.96, 0.94, 0.90) * glint, 2.0), col.a);
            } else if (surf_mat == 11u) {
                // 11: Brushed Rose-Copper / Aged Patina (anisotropic hairline brush + warm copper Fresnel + rim patina)
                let uv_cp = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let brush_n = sin(in.local_pt.y * 2.6 + sin(in.local_pt.x * 0.15) * 1.8) * 0.5 + 0.5;
                let fine_n = fract(52.9829189 * fract(dot(vec2<f32>(floor(in.local_pt.x * 0.25), floor(in.local_pt.y * 1.5)), vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
                let sweep = exp(-pow((uv_cp.x - (u_frame.pointer_uv.x - 0.5) * 1.6) * 2.2, 2.0));
                let copper_base = mix(col.rgb, vec3<f32>(0.78, 0.42, 0.28), 0.55);
                let patina = exp(-inward_q / max(min_hs_q * 0.25, 2.0)) * 0.32;
                let patina_c = vec3<f32>(0.18, 0.54, 0.48);
                let cop_rgb = mix(copper_base * (0.78 + 0.22 * brush_n + fine_n * 0.08) + vec3<f32>(1.0, 0.72, 0.56) * (sweep * 0.42), patina_c, patina);
                col = vec4<f32>(preserve_hue_clamp(max(cop_rgb, vec3<f32>(0.0)), 2.0), col.a);
            } else if (surf_mat == 12u) {
                // 12: Mother-of-Pearl / Abalone Pearlescent Shell (organic warped nacre layers + milky opalescence)
                let uv_pl = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let warp_p = sin(uv_pl.x * 3.2 + sin(uv_pl.y * 2.7 + in.params.w * 0.5)) + cos(uv_pl.y * 3.8 - uv_pl.x * 2.1);
                let view_p = dot(uv_pl, holo_uv * 2.0);
                let nacre_ph = warp_p * 1.8 + view_p * 2.5 + in.params.w * 0.4;
                let pastel = vec3<f32>(0.76, 0.78, 0.82) + vec3<f32>(0.24, 0.22, 0.20) * cos(nacre_ph + vec3<f32>(0.2, 2.3, 4.3));
                let luster = pow(clamp(1.0 - length(uv_pl - holo_uv * 0.9), 0.0, 1.0), 2.5) * 0.34;
                col = vec4<f32>(preserve_hue_clamp(mix(col.rgb, pastel, 0.72) + vec3<f32>(1.0, 0.98, 0.96) * luster, 2.0), col.a);
            } else if (surf_mat == 13u) {
                // 13: Topographic Contour Elevation Map (smooth terrain field + crisp major/minor contour lines)
                let p_tp = in.local_pt * 0.024 + (u_frame.pointer_uv - vec2<f32>(0.5)) * 0.6;
                let elev = sin(p_tp.x * 1.7 + cos(p_tp.y * 1.4)) * cos(p_tp.y * 1.9 - sin(p_tp.x * 1.2))
                         + 0.45 * sin(p_tp.x * 3.4 - p_tp.y * 2.9 + in.params.w * 0.25);
                let band_minor = abs(fract(elev * 6.0) - 0.5);
                let band_major = abs(fract(elev * 1.5) - 0.5);
                let line_minor = 1.0 - smoothstep(0.03, 0.09, band_minor);
                let line_major = 1.0 - smoothstep(0.025, 0.075, band_major);
                let line_c = select(vec3<f32>(0.28, 0.92, 0.74), in.edge_color.rgb, in.edge_color.a > 0.01);
                let elev_shade = 0.86 + 0.22 * clamp(elev * 0.5 + 0.5, 0.0, 1.0);
                col = vec4<f32>(preserve_hue_clamp(col.rgb * elev_shade + line_c * (line_minor * 0.24 + line_major * 0.65), 2.0), col.a);
            } else if (surf_mat == 14u) {
                // 14: Pebbled Calfskin Leather Grain (Voronoi cell bump normals + matte pore sheen + stitched rim vignette)
                let p_lt = in.local_pt * 0.22;
                let id_lt = floor(p_lt);
                let f_lt = fract(p_lt);
                var d1_lt = 9.0;
                var d2_lt = 9.0;
                var best_v = vec2<f32>(0.0);
                for (var oy = -1; oy <= 1; oy++) {
                    for (var ox = -1; ox <= 1; ox++) {
                        let nb = vec2<f32>(f32(ox), f32(oy));
                        let cell_id = id_lt + nb;
                        let rnd = vec2<f32>(
                            fract(sin(dot(cell_id, vec2<f32>(127.1, 311.7))) * 43758.5453),
                            fract(sin(dot(cell_id, vec2<f32>(269.5, 183.3))) * 43758.5453)
                        );
                        let diff = nb + rnd * 0.75 - f_lt;
                        let dl = length(diff);
                        if (dl < d1_lt) { d2_lt = d1_lt; d1_lt = dl; best_v = diff; } else if (dl < d2_lt) { d2_lt = dl; }
                    }
                }
                let pebble = smoothstep(0.0, 0.14, d2_lt - d1_lt);
                let n_lt = normalize(vec3<f32>(-best_v * 1.4, 1.0));
                let l_lt = normalize(vec3<f32>((u_frame.pointer_uv - vec2<f32>(0.5)) * 1.2 + vec2<f32>(-0.3, -0.6), 1.0));
                let spec_lt = pow(clamp(dot(n_lt, normalize(l_lt + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 14.0) * 0.22 * pebble;
                let diff_lt = (0.70 + 0.34 * pebble) * clamp(dot(n_lt, l_lt) * 0.45 + 0.65, 0.5, 1.2);
                col = vec4<f32>(preserve_hue_clamp(col.rgb * diff_lt + vec3<f32>(0.96, 0.92, 0.88) * spec_lt, 1.9), col.a);
            } else if (surf_mat == 15u) {
                // 15: Faceted Prism Crystal / Diamond Fire (Voronoi gem facets + pointer-coupled spectral fire)
                let p_cr = in.local_pt * 0.045;
                let id_cr = floor(p_cr);
                let f_cr = fract(p_cr);
                var best_d = 9.0;
                var facet_id = vec2<f32>(0.0);
                for (var oy = -1; oy <= 1; oy++) {
                    for (var ox = -1; ox <= 1; ox++) {
                        let nb = vec2<f32>(f32(ox), f32(oy));
                        let cid = id_cr + nb;
                        let rnd = vec2<f32>(
                            fract(sin(dot(cid, vec2<f32>(127.1, 311.7))) * 43758.5453),
                            fract(sin(dot(cid, vec2<f32>(269.5, 183.3))) * 43758.5453)
                        );
                        let dl = length(nb + rnd * 0.85 - f_cr);
                        if (dl < best_d) { best_d = dl; facet_id = cid; }
                    }
                }
                let f_ang = fract(sin(dot(facet_id, vec2<f32>(41.3, 289.1))) * 43758.5453) * 6.2831853;
                let n_cr = normalize(vec3<f32>(cos(f_ang) * 0.55, sin(f_ang) * 0.55, 1.0));
                let l_cr = normalize(vec3<f32>(holo_uv * 1.9 + vec2<f32>(cos(in.params.w * 0.6) * 0.35, sin(in.params.w * 0.6) * 0.35), 0.85));
                let glint_cr = pow(clamp(dot(n_cr, normalize(l_cr + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 10.0);
                let fire_rgb = vec3<f32>(0.5) + vec3<f32>(0.5) * cos(f_ang * 2.0 + in.params.w + vec3<f32>(0.0, 2.0943951, 4.1887902));
                let facet_shade = 0.72 + 0.36 * clamp(dot(n_cr, l_cr), 0.0, 1.0);
                col = vec4<f32>(preserve_hue_clamp(col.rgb * facet_shade + mix(vec3<f32>(1.0), fire_rgb, 0.65) * (glint_cr * 0.85), 2.2), col.a);
            } else if (surf_mat == 16u) {
                // 16: Terrazzo Stone Aggregate (multi-color speckled mineral chips in matte cement matrix)
                let p_tz = in.local_pt * 0.085;
                let id_tz = floor(p_tz);
                let f_tz = fract(p_tz);
                var min_d = 9.0;
                var chip_id = vec2<f32>(0.0);
                for (var oy = -1; oy <= 1; oy++) {
                    for (var ox = -1; ox <= 1; ox++) {
                        let nb = vec2<f32>(f32(ox), f32(oy));
                        let cid = id_tz + nb;
                        let rnd = vec2<f32>(
                            fract(sin(dot(cid, vec2<f32>(127.1, 311.7))) * 43758.5453),
                            fract(sin(dot(cid, vec2<f32>(269.5, 183.3))) * 43758.5453)
                        );
                        let dl = length((nb + rnd * 0.8 - f_tz) * vec2<f32>(1.0 + (rnd.x - 0.5) * 0.5, 1.0 + (rnd.y - 0.5) * 0.5));
                        if (dl < min_d) { min_d = dl; chip_id = cid; }
                    }
                }
                let h_tz = fract(sin(dot(chip_id, vec2<f32>(41.3, 289.1))) * 43758.5453);
                let is_chip = step(0.42, h_tz) * (1.0 - smoothstep(0.24, 0.30, min_d));
                let chip_c = select(select(vec3<f32>(0.76, 0.42, 0.28), vec3<f32>(0.22, 0.38, 0.36), h_tz > 0.65), vec3<f32>(0.88, 0.74, 0.42), h_tz > 0.84);
                let cement_n = (fract(52.9829189 * fract(dot(floor(in.position.xy * 0.7), vec2<f32>(0.06711056, 0.00583715)))) - 0.5) * 0.04;
                col = vec4<f32>(preserve_hue_clamp(mix(col.rgb + vec3<f32>(cement_n), chip_c, is_chip * 0.88), 1.9), col.a);
            } else if (surf_mat == 17u) {
                // 17: Song Dynasty Celadon Ceramic Glaze (translucent jade depth + fine ice-crackle crazing)
                let p_cg = in.local_pt * 0.052;
                let id_cg = floor(p_cg);
                let f_cg = fract(p_cg);
                var d1_cg = 9.0;
                var d2_cg = 9.0;
                for (var oy = -1; oy <= 1; oy++) {
                    for (var ox = -1; ox <= 1; ox++) {
                        let nb = vec2<f32>(f32(ox), f32(oy));
                        let cid = id_cg + nb;
                        let rnd = vec2<f32>(
                            fract(sin(dot(cid, vec2<f32>(127.1, 311.7))) * 43758.5453),
                            fract(sin(dot(cid, vec2<f32>(269.5, 183.3))) * 43758.5453)
                        );
                        let dl = length(nb + rnd * 0.82 - f_cg);
                        if (dl < d1_cg) { d2_cg = d1_cg; d1_cg = dl; } else if (dl < d2_cg) { d2_cg = dl; }
                    }
                }
                let craze = 1.0 - smoothstep(0.012, 0.042, d2_cg - d1_cg);
                let uv_cg = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let glaze_spec = pow(clamp(1.0 - length(uv_cg - (u_frame.pointer_uv - vec2<f32>(0.5)) * 1.1), 0.0, 1.0), 5.0) * 0.28;
                let rim_pool = exp(-inward_q / max(min_hs_q * 0.35, 3.0)) * 0.16;
                let celadon = mix(col.rgb, col.rgb * 0.68, craze * 0.45) + vec3<f32>(0.88, 0.98, 0.95) * (glaze_spec + rim_pool);
                col = vec4<f32>(preserve_hue_clamp(celadon, 2.0), col.a);
            } else if (surf_mat == 18u) {
                // 18: Damascus Folded Forged Steel (high-frequency folded steel bands + sharp anisotropic metal sheen)
                let p_dm = in.local_pt * 0.055;
                let fold1 = sin(p_dm.x * 1.5 + sin(p_dm.y * 1.8) * 1.6) + 0.5 * cos(p_dm.y * 2.4 - p_dm.x * 1.3);
                let bands = sin((p_dm.x * 3.8 + p_dm.y * 2.2 + fold1 * 2.8) * 3.4);
                let steel_t = smoothstep(-0.35, 0.45, bands);
                let uv_dm = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let sheen_dm = pow(clamp(1.0 - abs(dot(uv_dm, normalize(vec2<f32>(0.7, -0.7))) - (u_frame.pointer_uv.x - 0.5) * 1.6), 0.0, 1.0), 6.0) * (0.24 + 0.22 * steel_t);
                let dark_st = col.rgb * 0.48;
                let bright_st = col.rgb * 1.32 + vec3<f32>(0.10, 0.12, 0.15);
                col = vec4<f32>(preserve_hue_clamp(mix(dark_st, bright_st, steel_t) + vec3<f32>(0.92, 0.95, 1.0) * sheen_dm, 2.0), col.a);
            } else if (surf_mat == 19u) {
                // 19: Hand-Hammered Silver / Brass Dimples (Voronoi concave dimple normals + warm metallic specular)
                let p_hm = in.local_pt * 0.068;
                let id_hm = floor(p_hm);
                let f_hm = fract(p_hm);
                var best_d = 9.0;
                var best_v = vec2<f32>(0.0);
                for (var oy = -1; oy <= 1; oy++) {
                    for (var ox = -1; ox <= 1; ox++) {
                        let nb = vec2<f32>(f32(ox), f32(oy));
                        let cid = id_hm + nb;
                        let rnd = vec2<f32>(
                            fract(sin(dot(cid, vec2<f32>(127.1, 311.7))) * 43758.5453),
                            fract(sin(dot(cid, vec2<f32>(269.5, 183.3))) * 43758.5453)
                        );
                        let diff = nb + rnd * 0.72 - f_hm;
                        let dl = length(diff);
                        if (dl < best_d) { best_d = dl; best_v = diff; }
                    }
                }
                let n_hm = normalize(vec3<f32>(best_v * 1.35, 1.0));
                let l_hm = normalize(vec3<f32>((u_frame.pointer_uv - vec2<f32>(0.5)) * 1.6 + vec2<f32>(-0.35, -0.5), 0.9));
                let diff_hm = 0.64 + 0.48 * clamp(dot(n_hm, l_hm), 0.0, 1.0);
                let spec_hm = pow(clamp(dot(n_hm, normalize(l_hm + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 22.0) * 0.52;
                col = vec4<f32>(preserve_hue_clamp(col.rgb * diff_hm + mix(vec3<f32>(1.0), col.rgb * 1.4, 0.4) * spec_hm, 2.0), col.a);
            } else if (surf_mat == 20u) {
                // 20: Handmade Washi / Cotton Rag Paper (long organic kozo fibers + warm diffused scatter)
                let f1 = sin(in.local_pt.x * 0.18 + sin(in.local_pt.y * 0.07) * 4.0) * cos(in.local_pt.y * 0.22 - cos(in.local_pt.x * 0.09) * 3.0);
                let f2 = sin(in.local_pt.y * 0.35 + cos(in.local_pt.x * 0.14) * 2.5);
                let fiber = smoothstep(0.55, 0.92, abs(f1)) * 0.09 + smoothstep(0.70, 0.98, abs(f2)) * 0.06;
                let pulp = (fract(52.9829189 * fract(dot(floor(in.position.xy * 0.8), vec2<f32>(0.06711056, 0.00583715)))) - 0.5) * 0.045;
                let warm_edge = exp(-inward_q / max(min_hs_q * 0.4, 4.0)) * 0.05;
                col = vec4<f32>(preserve_hue_clamp(col.rgb * (0.96 + pulp - warm_edge) + vec3<f32>(0.98, 0.95, 0.88) * fiber, 1.9), col.a);
            } else if (surf_mat == 21u) {
                // 21: Woven Linen / Denim Fabric (organic irregular warp & weft threads + soft diffuse sheen)
                let p_ln = in.local_pt * 0.72;
                let wx = sin(p_ln.x * 3.14159265 + sin(p_ln.y * 0.25) * 0.6);
                let wy = sin(p_ln.y * 3.14159265 + cos(p_ln.x * 0.25) * 0.6);
                let slub_x = 0.88 + 0.12 * sin(p_ln.x * 0.31 + p_ln.y * 0.08);
                let slub_y = 0.88 + 0.12 * cos(p_ln.y * 0.29 - p_ln.x * 0.07);
                let weave_l = (0.5 + 0.5 * wx * wy) * 0.18 + (slub_x * slub_y - 0.82) * 0.22;
                let uv_ln = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let fabric_lit = 0.88 + 0.18 * clamp(1.0 - length(uv_ln - (u_frame.pointer_uv - vec2<f32>(0.5)) * 0.8) * 0.5, 0.0, 1.0);
                col = vec4<f32>(preserve_hue_clamp(col.rgb * (fabric_lit + weave_l), 1.9), col.a);
            } else if (surf_mat == 22u) {
                // 22: Liquid Oil Slick / Soap Bubble Film (organic domain-warped dark thin-film interference)
                let uv_os = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let t_os = in.params.w * 0.65;
                let q1 = vec2<f32>(sin(uv_os.y * 3.2 + t_os), cos(uv_os.x * 2.9 - t_os * 0.8));
                let q2 = vec2<f32>(cos((uv_os.x + q1.x) * 3.5 - t_os * 0.6), sin((uv_os.y + q1.y) * 3.1 + t_os * 0.7));
                let thickness = dot(q1, q2) * 2.8 + dot(uv_os, holo_uv * 3.4);
                let oil_rgb = vec3<f32>(0.5) + vec3<f32>(0.5) * cos(thickness * 2.6 + vec3<f32>(0.0, 2.0943951, 4.1887902));
                let wet_hi = pow(clamp(abs(sin(thickness * 1.4)), 0.0, 1.0), 4.0) * 0.42;
                col = vec4<f32>(preserve_hue_clamp(col.rgb * 0.35 + oil_rgb * (0.48 + wet_hi), 2.1), col.a);
            } else if (surf_mat == 23u) {
                // 23: Micro-Crystal Sparkle Glitter (discrete pointer + 3D-tilt coupled metallic micro-flakes)
                let p_sp = in.local_pt * 0.42;
                let id_sp = floor(p_sp);
                let f_sp = fract(p_sp) - vec2<f32>(0.5);
                let h_sp1 = fract(sin(dot(id_sp, vec2<f32>(127.1, 311.7))) * 43758.5453);
                let h_sp2 = fract(sin(dot(id_sp, vec2<f32>(269.5, 183.3))) * 43758.5453);
                let flake_dir = vec2<f32>(cos(h_sp1 * 6.2831853), sin(h_sp1 * 6.2831853));
                let view_dir = normalize(holo_uv * 2.2 + vec2<f32>(cos(in.params.w * 0.7) * 0.35, sin(in.params.w * 0.7) * 0.35));
                let align = pow(clamp(dot(flake_dir, view_dir), 0.0, 1.0), 14.0);
                let dot_m = exp(-dot(f_sp, f_sp) * 18.0);
                let flake_c = mix(vec3<f32>(1.0, 0.96, 0.88), vec3<f32>(0.78, 0.90, 1.0), h_sp2);
                col = vec4<f32>(preserve_hue_clamp(col.rgb + flake_c * (align * dot_m * 1.65 * step(0.35, h_sp1)), 2.2), col.a);
            } else if (surf_mat == 24u) {
                // 24: Large-Aperture Bokeh Lights (multi-layer out-of-focus luminous aperture discs)
                let uv_bk = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                var bk_acc = vec3<f32>(0.0);
                for (var bi = 0u; bi < 6u; bi++) {
                    let bf = f32(bi);
                    let ang = bf * 1.0471975 + in.params.w * (0.18 + bf * 0.04);
                    let rad = 0.25 + fract(bf * 0.37) * 0.55;
                    let center_b = vec2<f32>(cos(ang) * rad, sin(ang * 0.85) * rad * 0.75) + (u_frame.pointer_uv - vec2<f32>(0.5)) * (0.15 + bf * 0.04);
                    let r_b = 0.22 + fract(bf * 0.61) * 0.20;
                    let d_b = length(uv_bk - center_b);
                    let disc = (1.0 - smoothstep(r_b * 0.78, r_b, d_b)) * (0.65 + 0.35 * smoothstep(r_b * 0.45, r_b * 0.85, d_b));
                    let tint_b = vec3<f32>(0.55) + vec3<f32>(0.45) * cos(bf * 1.3 + vec3<f32>(0.0, 1.8, 3.6));
                    bk_acc += tint_b * (disc * 0.28);
                }
                col = vec4<f32>(preserve_hue_clamp(col.rgb + bk_acc, 2.2), col.a);
            } else if (surf_mat == 25u) {
                // 25: Volcanic Basalt Lava Magma (cooled dark rock crust + pulsing incandescent magma fissures)
                let p_lv = in.local_pt * 0.036;
                let t_lv = in.params.w * 0.75;
                let w_l1 = sin(p_lv.x * 1.9 + sin(p_lv.y * 2.1 + t_lv * 0.4) * 1.2);
                let w_l2 = cos(p_lv.y * 2.3 - cos(p_lv.x * 1.7 - t_lv * 0.3) * 1.2);
                let fissure = pow(clamp(1.0 - abs(w_l1 + w_l2 * 0.85) * 0.65, 0.0, 1.0), 4.4);
                let pulse = 0.78 + 0.22 * sin(t_lv * 2.2 + p_lv.x + p_lv.y);
                let magma = mix(vec3<f32>(0.85, 0.12, 0.02), vec3<f32>(1.0, 0.86, 0.22), clamp(fissure * 1.4, 0.0, 1.0)) * (fissure * 1.45 * pulse);
                let basalt = col.rgb * (0.28 + 0.14 * abs(w_l1));
                col = vec4<f32>(preserve_hue_clamp(basalt + magma, 2.2), col.a);
            } else if (surf_mat == 26u) {
                // 26: Gothic Stained Glass (Voronoi translucent jewel panes + dark lead cames + backlit gradient)
                let p_sg = in.local_pt * 0.042;
                let id_sg = floor(p_sg);
                let f_sg = fract(p_sg);
                var d1_sg = 9.0;
                var d2_sg = 9.0;
                var pane_id = vec2<f32>(0.0);
                for (var oy = -1; oy <= 1; oy++) {
                    for (var ox = -1; ox <= 1; ox++) {
                        let nb = vec2<f32>(f32(ox), f32(oy));
                        let cid = id_sg + nb;
                        let rnd = vec2<f32>(
                            fract(sin(dot(cid, vec2<f32>(127.1, 311.7))) * 43758.5453),
                            fract(sin(dot(cid, vec2<f32>(269.5, 183.3))) * 43758.5453)
                        );
                        let dl = length(nb + rnd * 0.82 - f_sg);
                        if (dl < d1_sg) { d2_sg = d1_sg; d1_sg = dl; pane_id = cid; } else if (dl < d2_sg) { d2_sg = dl; }
                    }
                }
                let lead = 1.0 - smoothstep(0.035, 0.075, d2_sg - d1_sg);
                let h_sg = fract(sin(dot(pane_id, vec2<f32>(41.3, 289.1))) * 43758.5453);
                let jewel = vec3<f32>(0.5) + vec3<f32>(0.5) * cos(h_sg * 6.2831853 + vec3<f32>(0.0, 2.0943951, 4.1887902));
                let backlit = 0.72 + 0.45 * (1.0 - clamp(d1_sg, 0.0, 1.0));
                let glass_pane = mix(col.rgb, jewel, 0.72) * backlit;
                col = vec4<f32>(preserve_hue_clamp(mix(glass_pane, vec3<f32>(0.06, 0.06, 0.08), lead * 0.92), 2.0), col.a);
            } else if (surf_mat == 27u) {
                // 27: Harmonic Audio Equalizer Wave (multi-harmonic Siri-style glowing acoustic ribbons)
                let uv_eq = in.local_pt / max(in.half_size, vec2<f32>(1.0));
                let t_eq = in.params.w * 1.4;
                let env_eq = exp(-uv_eq.x * uv_eq.x * 2.2);
                let y1 = sin(uv_eq.x * 5.2 + t_eq) * 0.42 * env_eq;
                let y2 = sin(uv_eq.x * 8.4 - t_eq * 1.3 + 1.1) * 0.30 * env_eq;
                let y3 = cos(uv_eq.x * 11.6 + t_eq * 0.9) * 0.22 * env_eq;
                let g1 = exp(-abs(uv_eq.y - y1) * 14.0);
                let g2 = exp(-abs(uv_eq.y - y2) * 16.0);
                let g3 = exp(-abs(uv_eq.y - y3) * 18.0);
                let wave_rgb = vec3<f32>(0.18, 0.82, 1.0) * g1 + vec3<f32>(0.76, 0.32, 1.0) * g2 + vec3<f32>(1.0, 0.38, 0.62) * g3;
                col = vec4<f32>(preserve_hue_clamp(col.rgb + wave_rgb * 0.85, 2.2), col.a);
            } else if (surf_mat == 28u) {
                // 28: Precision Gold-Plated PCB Circuit Board (orthogonal/45-deg copper traces + via pads + signal pulse)
                let p_cb = in.local_pt * 0.095;
                let id_cb = floor(p_cb);
                let f_cb = fract(p_cb) - vec2<f32>(0.5);
                let h_cb = fract(sin(dot(id_cb, vec2<f32>(127.1, 311.7))) * 43758.5453);
                let trace_d = select(min(abs(f_cb.x), abs(f_cb.y)), abs(f_cb.x - f_cb.y) * 0.7071, h_cb > 0.55);
                let trace_m = 1.0 - smoothstep(0.05, 0.10, trace_d);
                let via_d = length(f_cb);
                let via_m = (1.0 - smoothstep(0.14, 0.19, via_d)) * smoothstep(0.06, 0.10, via_d) * step(0.65, h_cb);
                let pulse_c = pow(0.5 + 0.5 * sin(in.local_pt.x * 0.04 - in.params.w * 2.5 + h_cb * 6.28), 6.0);
                let gold_t = vec3<f32>(0.92, 0.74, 0.28) * (0.75 + 0.55 * pulse_c);
                col = vec4<f32>(preserve_hue_clamp(mix(col.rgb, gold_t, clamp(trace_m * 0.45 + via_m * 0.92, 0.0, 1.0)), 2.0), col.a);
            } else if (surf_mat == 29u) {
                // 29: Precision Acoustic Honeycomb Grid (machined hexagonal recesses + rim edge highlight)
                let p_hc = in.local_pt / 11.0;
                let r_hc = vec2<f32>(1.0, 1.7320508);
                let h_hc = r_hc * 0.5;
                let a_hc = p_hc - r_hc * floor(p_hc / r_hc) - h_hc;
                let b_hc = (p_hc - h_hc) - r_hc * floor((p_hc - h_hc) / r_hc) - h_hc;
                let gv_hc = select(b_hc, a_hc, dot(a_hc, a_hc) < dot(b_hc, b_hc));
                let hex_d = max(dot(abs(gv_hc), normalize(vec2<f32>(1.0, 1.7320508))), abs(gv_hc.x));
                let wall = smoothstep(0.39, 0.45, hex_d);
                let bevel_h = exp(-abs(hex_d - 0.41) * 32.0) * 0.28;
                let pit_ao = 0.52 + 0.48 * wall;
                col = vec4<f32>(preserve_hue_clamp(col.rgb * pit_ao + vec3<f32>(0.85, 0.90, 0.96) * bevel_h, 2.0), col.a);
            } else if (surf_mat == 30u) {
                // 30: Sonar / Tactical Radar Sweep (concentric range rings + rotating phosphor sweep + target blips)
                let p_rd = in.local_pt / max(min_hs_q, 1.0);
                let r_rd = length(p_rd);
                let a_rd = atan2(p_rd.y, p_rd.x);
                let rings = 1.0 - smoothstep(0.015, 0.04, abs(fract(r_rd * 3.5) - 0.5));
                let cross_l = (1.0 - smoothstep(0.008, 0.02, abs(p_rd.x))) + (1.0 - smoothstep(0.008, 0.02, abs(p_rd.y)));
                let sweep_a = fract((a_rd - in.params.w * 1.15) * 0.15915494);
                let sweep = pow(1.0 - sweep_a, 5.0) * smoothstep(1.05, 0.0, r_rd);
                let blip = exp(-length(p_rd - vec2<f32>(0.38, -0.26)) * 18.0) * (0.5 + 0.5 * sin(in.params.w * 3.5));
                let radar_c = select(vec3<f32>(0.12, 0.96, 0.52), in.edge_color.rgb, in.edge_color.a > 0.01);
                col = vec4<f32>(preserve_hue_clamp(col.rgb + radar_c * (rings * 0.24 + cross_l * 0.12 + sweep * 0.65 + blip * 1.15), 2.2), col.a);
            } else if (surf_mat == 31u) {
                // 31: Engineering Blueprint Coordinate Grid (major/minor drafting lines + crosshair ticks)
                let minor_x = 1.0 - smoothstep(0.4, 1.1, abs(fract(in.local_pt.x / 10.0 + 0.5) - 0.5) * 10.0);
                let minor_y = 1.0 - smoothstep(0.4, 1.1, abs(fract(in.local_pt.y / 10.0 + 0.5) - 0.5) * 10.0);
                let major_x = 1.0 - smoothstep(0.5, 1.3, abs(fract(in.local_pt.x / 50.0 + 0.5) - 0.5) * 50.0);
                let major_y = 1.0 - smoothstep(0.5, 1.3, abs(fract(in.local_pt.y / 50.0 + 0.5) - 0.5) * 50.0);
                let grid_l = max(minor_x, minor_y) * 0.16 + max(major_x, major_y) * 0.42;
                let bp_line = select(vec3<f32>(0.76, 0.90, 1.0), in.edge_color.rgb, in.edge_color.a > 0.01);
                col = vec4<f32>(preserve_hue_clamp(col.rgb + bp_line * grid_l, 2.0), col.a);
            }
        }
        // 12) Combinable Post/Overlay FX (bits 27..31: stackable on top of any SurfaceMaterial!)
        // 12a) 35mm Cinema Film Grain + Dual-Radius Red-Amber Halation + Kodak Shadow Toe
        if ((in.flags & QUAD_FLAG_FILM_HALATION_BIT) != 0u) {
            let luma_f = dot(col.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
            let mid_w = 4.0 * luma_f * (1.0 - clamp(luma_f, 0.0, 1.0));
            let frame_s = floor(in.params.w * 24.0);
            let grain_p = floor(in.position.xy * 0.75) + vec2<f32>(frame_s * 13.7, frame_s * 7.3);
            let g_r = fract(52.9829189 * fract(dot(grain_p, vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
            let g_b = fract(52.9829189 * fract(dot(grain_p + vec2<f32>(17.0, 31.0), vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
            let grain_rgb = vec3<f32>(g_r, (g_r + g_b) * 0.5, g_b) * (0.045 + 0.058 * mid_w);
            let hi_l = max(luma_f - 0.48, 0.0);
            let halation_in = vec3<f32>(1.0, 0.22, 0.05) * (hi_l * hi_l * 0.78);
            let halation_out = vec3<f32>(1.0, 0.52, 0.18) * (pow(hi_l, 1.4) * 0.24);
            let toe_lift = vec3<f32>(0.012, 0.020, 0.022) * clamp(1.0 - luma_f * 2.5, 0.0, 1.0);
            let uv_f = in.local_pt / max(in.half_size, vec2<f32>(1.0));
            let film_vig = clamp(1.0 - dot(uv_f, uv_f) * 0.26, 0.62, 1.0);
            col = vec4<f32>(preserve_hue_clamp(max((col.rgb + toe_lift + halation_in + halation_out) * film_vig + grain_rgb, vec3<f32>(0.0)), 2.0), col.a);
        }
        // 12b) Trinitron CRT Aperture-Grille RGB Phosphor Triad + Horizontal Scanlines + Tube Vignette
        if ((in.flags & QUAD_FLAG_CRT_SCANLINE_BIT) != 0u) {
            let px_c = floor(in.position.xy);
            let triad = u32(px_c.x) % 3u;
            let mask_rgb = select(select(vec3<f32>(0.76, 0.76, 1.18), vec3<f32>(0.76, 1.18, 0.76), triad == 1u), vec3<f32>(1.18, 0.76, 0.76), triad == 0u);
            let scan = 0.76 + 0.24 * cos(in.position.y * 1.5707963);
            let uv_crt = in.local_pt / max(in.half_size, vec2<f32>(1.0));
            let tube_vig = clamp(1.0 - dot(uv_crt * uv_crt, vec2<f32>(0.24, 0.28)), 0.58, 1.0);
            let phos_glow = max(col.rgb - vec3<f32>(0.35), vec3<f32>(0.0)) * 0.22;
            col = vec4<f32>(preserve_hue_clamp((col.rgb * mask_rgb * scan + phos_glow) * tube_vig, 2.0), col.a);
        }
        // 12c) CoreImage dotScreen / CMYK 45-Degree Anti-Aliased Pop-Art Halftone Dot Matrix
        if ((in.flags & QUAD_FLAG_HALFTONE_DOTS_BIT) != 0u) {
            let rot_ht = vec2<f32>(in.local_pt.x * 0.70710678 - in.local_pt.y * 0.70710678, in.local_pt.x * 0.70710678 + in.local_pt.y * 0.70710678) / 5.5;
            let cell_ht = fract(rot_ht) - vec2<f32>(0.5);
            let dist_ht = length(cell_ht);
            let luma_ht = clamp(dot(col.rgb, vec3<f32>(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
            let dot_r = 0.14 + 0.34 * sqrt(1.0 - luma_ht);
            let ink_mask = 1.0 - smoothstep(dot_r - 0.08, dot_r + 0.08, dist_ht);
            let paper_rgb = mix(col.rgb, vec3<f32>(0.97, 0.95, 0.90), 0.32);
            let ink_rgb = col.rgb * 0.36;
            col = vec4<f32>(mix(paper_rgb, ink_rgb, ink_mask * 0.78), col.a);
        }
        // 12d) Cyberpunk Glitch Chromatic Shear + Scanline Tear Bands
        if ((in.flags & QUAD_FLAG_GLITCH_CHROMA_BIT) != 0u) {
            let slice_y = floor(in.local_pt.y * 0.16);
            let tick_g = floor(in.params.w * 8.0);
            let rnd_g = fract(sin(slice_y * 91.7 + tick_g * 17.3) * 43758.5453);
            let tear = smoothstep(0.82, 0.96, rnd_g);
            let glitch_tint = mix(vec3<f32>(0.0, 0.96, 1.0), vec3<f32>(1.0, 0.12, 0.56), step(0.90, rnd_g));
            let scan_j = 0.92 + 0.08 * sin(in.position.y * 3.14159265 + in.params.w * 12.0);
            let chroma_fringe = vec3<f32>(col.r * (1.0 + tear * 0.55), col.g * (1.0 - tear * 0.25), col.b * (1.0 + tear * 0.45));
            col = vec4<f32>(preserve_hue_clamp(chroma_fringe * scan_j + glitch_tint * (tear * 0.45), 2.2), col.a);
        }
        // 12e) Kintsugi Gold Leaf Cracks (Voronoi crack veins filled with anisotropic specular metallic gold)
        if ((in.flags & QUAD_FLAG_GOLD_LEAF_BIT) != 0u) {
            let p_gl = in.local_pt * 0.038;
            let id_gl = floor(p_gl);
            let f_gl = fract(p_gl);
            var d1_gl = 9.0;
            var d2_gl = 9.0;
            for (var oy = -1; oy <= 1; oy++) {
                for (var ox = -1; ox <= 1; ox++) {
                    let nb = vec2<f32>(f32(ox), f32(oy));
                    let cid = id_gl + nb;
                    let rnd = vec2<f32>(
                        fract(sin(dot(cid, vec2<f32>(127.1, 311.7))) * 43758.5453),
                        fract(sin(dot(cid, vec2<f32>(269.5, 183.3))) * 43758.5453)
                    );
                    let dl = length(nb + rnd * 0.8 - f_gl);
                    if (dl < d1_gl) { d2_gl = d1_gl; d1_gl = dl; } else if (dl < d2_gl) { d2_gl = dl; }
                }
            }
            let crack = 1.0 - smoothstep(0.015, 0.055, d2_gl - d1_gl);
            let glint_g = 0.72 + 0.58 * pow(abs(sin(dot(in.local_pt * 0.04, normalize((u_frame.pointer_uv - vec2<f32>(0.5)) + vec2<f32>(0.4, 0.6))) + in.params.w * 0.8)), 4.0);
            let gold_rgb = vec3<f32>(1.0, 0.78, 0.26) * glint_g;
            col = vec4<f32>(preserve_hue_clamp(mix(col.rgb, gold_rgb, crack * 0.92), 2.2), col.a);
        }
    }
    if (in.params.y > 0.01 && in.edge_color.a > 0.001) {
        let bw = max(in.params.y, aa); // Crisp 1-physical-pixel minimum hairline
        let border_mask = smoothstep(-aa * 0.5, aa * 0.5, d + bw);
        if (color_model == COLOR_MODEL_DISPLAY) {
            // A line of the color that was asked for, all the way round, over the fill.
            let edge = to_layer(vec4<f32>(in.edge_color.rgb, 1.0) * (in.edge_color.a * border_mask));
            let fill = to_layer(vec4<f32>(col.rgb, 1.0) * col.a);
            let both = from_layer(edge + fill * (1.0 - edge.a));
            col = vec4<f32>(both.rgb / max(both.a, 1e-4), both.a);
        } else {
            let n = dn.yz;
            let top_lit = clamp(dot(n, normalize(vec2<f32>(-0.32, -0.95))), 0.0, 1.0);
            let bot_lit = clamp(dot(n, normalize(vec2<f32>(0.32, 0.95))), 0.0, 1.0);
            let rim_mod = (0.28 + 0.72 * top_lit * sqrt(max(top_lit, 0.0)) + 0.18 * bot_lit * bot_lit) * select(1.0, 0.35, is_vinyl_toy);
            col = mix(col, in.edge_color, border_mask * in.edge_color.a * rim_mod);
        }
    }
    // Group C2: QuartzCore alpha_smooth_threshold / CoreImage _disintegrateWithMask organic dissolve (after border so border dissolves too!)
    if (OPT_QUAD_FX) {
        let dis_q = (in.flags >> QUAD_FLAG_DISSOLVE_SHIFT) & QUAD_FLAG_DISSOLVE_MASK;
        if (dis_q > 0u) {
            let dis_p = f32(dis_q) * (1.0 / 15.0);
            let p_c = in.local_pt * 0.14;
            let n1 = sin(p_c.x * 1.7 + sin(p_c.y * 1.3 + in.params.w)) * cos(p_c.y * 1.9 - cos(p_c.x * 1.1));
            let n2 = fract(52.9829189 * fract(dot(floor(in.position.xy * 0.5), vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
            let mask_v = clamp(0.5 + n1 * 0.36 + n2 * 0.24, 0.0, 1.0);
            let dis_a = smoothstep(dis_p - 0.08, dis_p + 0.08, mask_v);
            if (dis_a <= 0.002) { discard; }
            let ember = (1.0 - abs(dis_a * 2.0 - 1.0)) * 0.75;
            let ember_col = select(vec3<f32>(1.0, 0.58, 0.20), in.edge_color.rgb, in.edge_color.a > 0.01);
            col = vec4<f32>(preserve_hue_clamp(col.rgb + ember_col * ember, 2.0), col.a * dis_a);
        }
    }
    col = vec4<f32>(col.rgb + tpdf_ign_dither(in.position.xy), col.a * alpha * clip_cov);
    return to_layer(vec4<f32>(col.rgb * col.a, col.a));
}

// @stage shadow
@group(0) @binding(0) var<uniform> u_frame: FrameUniforms;
@group(0) @binding(1) var<storage, read> s_shadows: array<ShadowInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;

// How much of a pixel at `pt` the chain of clips starting at `clip_id` lets through. Each stage
// that binds s_clips declares this same function, since a stage is compiled on its own.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

// Where `pt`, drawn with clip `clip_id`, is seen, and over how many points an edge there is smoothed.
struct Seen {
    position: vec4<f32>,
    aa: f32,
};
fn seen_at(clip_id: u32, pt: vec2<f32>) -> Seen {
    let aa = 1.0 / max(u_frame.scale_factor, 1.0);
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return Seen(pts_to_ndc(pt, u_frame.inv_viewport_pts), aa); }
    let plane = s_clips[plane_id];
    let seen = tilt_point(plane, pt);
    return Seen(pts_to_ndc(seen.xy / seen.z, u_frame.inv_viewport_pts) * seen.z, aa * tilt_stretch(plane, seen.z));
}

struct ShadowOut {
    @builtin(position) position: vec4<f32>,
    @location(0) local_pt: vec2<f32>,
    @location(1) half_size: vec2<f32>,
    @location(2) world_pt: vec2<f32>,
    @location(3) color: vec4<f32>,
    @location(4) params: vec3<f32>,
    @location(5) @interpolate(flat) clip_id: u32,
    @location(6) caster_pt: vec2<f32>,
    @location(7) caster_hs: vec2<f32>,
    @location(8) @interpolate(flat) corners: u32,
};

@vertex
fn shadow_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> ShadowOut {
    let s = s_shadows[iid];
    let c = quad_corner(vid);
    let expand = s.blur * 2.5 + 4.0;
    let origin = s.bounds.xy + vec2<f32>(s.offset_x, s.offset_y);
    let center = origin + s.bounds.zw * 0.5;
    let caster_center = s.bounds.xy + s.bounds.zw * 0.5;
    let local = (c - vec2<f32>(0.5)) * (s.bounds.zw + vec2<f32>(expand * 2.0));
    let pos = center + rot2(local, s.rotation);
    var o: ShadowOut;
    let seen = seen_at(s.clip_id, pos);
    o.position = seen.position;
    o.local_pt = local;
    o.half_size = s.bounds.zw * 0.5;
    o.caster_pt = rot2(pos - caster_center, -s.rotation);
    o.caster_hs = s.bounds.zw * 0.5;
    o.world_pt = pos;
    o.color = s.color;
    o.params = vec3<f32>(s.radius, max(s.blur, 1.0), max(s.squircle_n, 2.0));
    o.corners = s.corners;
    o.clip_id = s.clip_id;
    return o;
}

@fragment
fn shadow_fs(in: ShadowOut) -> @location(0) vec4<f32> {
    color_model = u_frame.color_model;
    // One physical pixel of edge, as on quads and glass.
    let clip_cov = clip_coverage(in.clip_id, in.world_pt, 0.5 / max(u_frame.scale_factor, 1.0));
    if (clip_cov <= 0.001) { discard; }
    let d_caster = sd_box_grad(in.caster_pt, in.caster_hs, in.params.x, in.corners, in.params.z).x;
    if (d_caster < -0.75) { discard; }
    let outside_mask = smoothstep(-0.75, 0.75, d_caster);
    let d = sd_box_grad(in.local_pt, in.half_size, in.params.x, in.corners, in.params.z).x;
    let g = gaussian_erfc_poly(d, in.params.y * 0.58);
    let out_a = in.color.a * g * outside_mask * clip_cov;
    if (out_a <= 0.001) { discard; }
    return to_layer(vec4<f32>(in.color.rgb * out_a, out_a));
}

// @stage sprite
@group(0) @binding(0) var<uniform> u_frame: FrameUniforms;
@group(0) @binding(1) var<storage, read> s_sprites: array<MonoSpriteInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(4) var t_tex1: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

// How much of a pixel at `pt` the chain of clips starting at `clip_id` lets through. Each stage
// that binds s_clips declares this same function, since a stage is compiled on its own.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

// Where `pt`, drawn with clip `clip_id`, is seen, and over how many points an edge there is smoothed.
struct Seen {
    position: vec4<f32>,
    aa: f32,
};
fn seen_at(clip_id: u32, pt: vec2<f32>) -> Seen {
    let aa = 1.0 / max(u_frame.scale_factor, 1.0);
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return Seen(pts_to_ndc(pt, u_frame.inv_viewport_pts), aa); }
    let plane = s_clips[plane_id];
    let seen = tilt_point(plane, pt);
    return Seen(pts_to_ndc(seen.xy / seen.z, u_frame.inv_viewport_pts) * seen.z, aa * tilt_stretch(plane, seen.z));
}

struct SpriteOut {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
    @location(1) world_pt: vec2<f32>,
    @location(2) color: vec4<f32>,
    @location(3) @interpolate(flat) clip_id: u32,
    @location(4) screen_uv: vec2<f32>,
    @location(5) @interpolate(flat) vibrancy: u32,
};

@vertex
fn sprite_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> SpriteOut {
    let sp = s_sprites[iid];
    let c = quad_corner(vid);
    let center = sp.bounds.xy + sp.bounds.zw * 0.5;
    let local = (c - vec2<f32>(0.5)) * sp.bounds.zw;
    let pos = center + rot2(local, sp.rotation);
    var o: SpriteOut;
    let seen = seen_at(sp.clip_id, pos);
    o.position = seen.position;
    o.uv = mix(sp.uv.xy, sp.uv.zw, c);
    o.world_pt = pos;
    o.color = sp.color;
    o.clip_id = sp.clip_id;
    o.screen_uv = pos * u_frame.inv_viewport_pts;
    o.vibrancy = sp.vibrancy;
    return o;
}

@fragment
fn sprite_fs(in: SpriteOut) -> @location(0) vec4<f32> {
    color_model = u_frame.color_model;
    // One physical pixel of edge, as on quads and glass.
    let clip_cov = clip_coverage(in.clip_id, in.world_pt, 0.5 / max(u_frame.scale_factor, 1.0));
    if (clip_cov <= 0.001) { discard; }
    // Works identically for native R8Unorm (r=cov, a=1) AND WebGPU Canvas2D RGBA8 white text (r=1, a=cov)!
    // Use textureSampleLevel(..., 0.0) so WebGPU/Tint uniformity validator passes after clip discard.
    let tex = textureSampleLevel(t_tex0, s_linear, in.uv, 0.0);
    var cov = tex.r * tex.a;
    let fg_luma = dot(in.color.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    // Blending light thins dark letters and fattens light ones; blending display values does neither.
    if (color_model == COLOR_MODEL_LIGHT) {
        cov = pow(clamp(cov, 0.0, 1.0), mix(0.86, 1.06, clamp(fg_luma, 0.0, 1.0)));
    }
    let a = cov * in.color.a * clip_cov;
    if (a <= 0.002) { discard; }
    var rgb = in.color.rgb;
    if (in.vibrancy != SPRITE_VIBRANCY_NONE) {
        let bg = from_layer(textureSampleLevel(t_tex1, s_linear, clamp(in.screen_uv, vec2<f32>(0.0), vec2<f32>(1.0)), 2.5)).rgb;
        if (in.vibrancy == SPRITE_VIBRANCY_AFFORDANCE) {
            // Apple home_affordance_base_lph: luminance-inverted premultiplied Overlay (Grabber / Home Bar)
            rgb = eval_adaptive_affordance(bg, 0.65, 0.55);
        } else {
            // Apple Vibrancy (PlusLighter on dark glass / PlusDarker on light glass)
            let bg_luma = dot(bg, vec3<f32>(0.2126, 0.7152, 0.0722));
            let light_mode = smoothstep(0.35, 0.70, bg_luma);
            let dark_vib = min(rgb + bg * 0.28, vec3<f32>(1.45));
            let light_vib = mix(rgb, rgb * (0.72 + bg * 0.36) + bg * 0.08, 0.35);
            rgb = mix(mix(rgb, dark_vib, 0.32), light_vib, light_mode);
        }
    }
    return to_layer(vec4<f32>(rgb * a, a));
}

// @stage poly
@group(0) @binding(0) var<uniform> u_frame: FrameUniforms;
@group(0) @binding(1) var<storage, read> s_polys: array<PolySpriteInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

// How much of a pixel at `pt` the chain of clips starting at `clip_id` lets through. Each stage
// that binds s_clips declares this same function, since a stage is compiled on its own.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

// Where `pt`, drawn with clip `clip_id`, is seen, and over how many points an edge there is smoothed.
struct Seen {
    position: vec4<f32>,
    aa: f32,
};
fn seen_at(clip_id: u32, pt: vec2<f32>) -> Seen {
    let aa = 1.0 / max(u_frame.scale_factor, 1.0);
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return Seen(pts_to_ndc(pt, u_frame.inv_viewport_pts), aa); }
    let plane = s_clips[plane_id];
    let seen = tilt_point(plane, pt);
    return Seen(pts_to_ndc(seen.xy / seen.z, u_frame.inv_viewport_pts) * seen.z, aa * tilt_stretch(plane, seen.z));
}

struct PolyOut {
    @builtin(position) position: vec4<f32>,
    @location(0) local_pt: vec2<f32>,
    @location(1) half_size: vec2<f32>,
    @location(2) uv: vec2<f32>,
    @location(3) world_pt: vec2<f32>,
    @location(4) params: vec4<f32>,
    @location(5) @interpolate(flat) clip_id: u32,
    @location(6) @interpolate(flat) corners: u32,
    @location(7) @interpolate(flat) flags: u32,
    @location(8) @interpolate(flat) uv_bounds: vec4<f32>,
};

@vertex
fn poly_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> PolyOut {
    let sp = s_polys[iid];
    let c = quad_corner(vid);
    let center = sp.bounds.xy + sp.bounds.zw * 0.5;
    let local = (c - vec2<f32>(0.5)) * sp.bounds.zw;
    let pos = center + rot2(local, sp.rotation);
    var o: PolyOut;
    let seen = seen_at(sp.clip_id, pos);
    o.position = seen.position;
    o.local_pt = local;
    o.half_size = sp.bounds.zw * 0.5;
    o.uv = mix(sp.uv.xy, sp.uv.zw, c);
    o.world_pt = pos;
    o.params = vec4<f32>(sp.opacity, sp.radius, max(sp.squircle_n, 2.0), seen.aa);
    o.clip_id = sp.clip_id;
    o.corners = sp.corners;
    o.flags = sp.flags;
    o.uv_bounds = sp.uv;
    return o;
}

@fragment
fn poly_fs(in: PolyOut) -> @location(0) vec4<f32> { return poly_color(in, false); }
// Of a picture that something else drew, which has its opacity in its colors (page_mesh_renderer.mjs).
@fragment
fn poly_premultiplied_fs(in: PolyOut) -> @location(0) vec4<f32> { return poly_color(in, true); }

fn poly_color(in: PolyOut, is_premultiplied: bool) -> vec4<f32> {
    color_model = u_frame.color_model;
    let clip_cov = clip_coverage(in.clip_id, in.world_pt, 0.5 / max(u_frame.scale_factor, 1.0));
    if (clip_cov <= 0.001) { discard; }
    var cov = clip_cov;
    if (in.params.y > 0.01) {
        let d = sd_box_grad(in.local_pt, in.half_size, in.params.y, in.corners, in.params.z).x;
        let aa = in.params.w;
        cov = clip_cov * (1.0 - smoothstep(-aa * 0.5, aa * 0.5, d));
        if (cov <= 0.001) { discard; }
    }
    if (in.flags == 0u) {
        let texel = textureSampleLevel(t_tex0, s_linear, in.uv, 0.0);
        let a = texel.a * in.params.x * cov;
        if (a <= 0.002) { discard; }
        return to_layer(select(vec4<f32>(texel.rgb * a, a), texel * (in.params.x * cov), is_premultiplied));
    }
    let uv_lo = min(in.uv_bounds.xy, in.uv_bounds.zw);
    let uv_hi = max(in.uv_bounds.xy, in.uv_bounds.zw);
    let filter_id = (in.flags >> POLY_FLAG_FILTER_SHIFT) & POLY_FLAG_FILTER_MASK;
    var sample_uv = in.uv;
    if (filter_id == 6u) {
        // Pixelate: snap to crisp 24x24 mosaic cells inside sprite UV bounds
        let uv_span = max(uv_hi - uv_lo, vec2<f32>(1e-5));
        let rel_uv = (in.uv - uv_lo) / uv_span;
        let snapped = (floor(rel_uv * 24.0) + vec2<f32>(0.5)) / 24.0;
        sample_uv = clamp(uv_lo + snapped * uv_span, uv_lo, uv_hi);
    }
    let base_tex = textureSampleLevel(t_tex0, s_linear, sample_uv, 0.0);
    let a = base_tex.a * in.params.x * cov;
    if (a <= 0.002) { discard; }
    var rgb = select(base_tex.rgb, base_tex.rgb / max(base_tex.a, 1e-4), is_premultiplied);
    let uv_span_p = max(uv_hi - uv_lo, vec2<f32>(1e-5));
    // Unsharp Mask edge sharpening (5-tap cross kernel clamped inside sprite UV rect)
    if ((in.flags & POLY_FLAG_SHARPEN_BIT) != 0u) {
        let step_s = uv_span_p / max(in.half_size * 2.0, vec2<f32>(16.0));
        let n_t = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + vec2<f32>(0.0, -step_s.y), uv_lo, uv_hi), 0.0).rgb;
        let s_t = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + vec2<f32>(0.0, step_s.y), uv_lo, uv_hi), 0.0).rgb;
        let e_t = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + vec2<f32>(step_s.x, 0.0), uv_lo, uv_hi), 0.0).rgb;
        let w_t = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + vec2<f32>(-step_s.x, 0.0), uv_lo, uv_hi), 0.0).rgb;
        let blur_s = (n_t + s_t + e_t + w_t) * 0.25;
        rgb = max(rgb + (rgb - blur_s) * 1.15, vec3<f32>(0.0));
    }
    // RGB Chromatic Aberration & Cyberpunk Glitch Slice Shear
    if ((in.flags & (POLY_FLAG_CHROMA_BIT | POLY_FLAG_GLITCH_BIT)) != 0u) {
        var shift_x = select(0.0, 0.012, (in.flags & POLY_FLAG_CHROMA_BIT) != 0u);
        var glitch_tear = 0.0;
        if ((in.flags & POLY_FLAG_GLITCH_BIT) != 0u) {
            let slice_id = floor(in.local_pt.y * 0.18);
            let h_gl = fract(sin(slice_id * 91.7 + floor(u_frame.pointer_uv.x * 16.0) * 17.3) * 43758.5453);
            glitch_tear = smoothstep(0.76, 0.94, h_gl);
            shift_x += glitch_tear * select(-0.032, 0.032, h_gl > 0.86);
        }
        let shift_uv = vec2<f32>(uv_span_p.x * shift_x, 0.0);
        let r_ch = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + shift_uv, uv_lo, uv_hi), 0.0).r;
        let b_ch = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv - shift_uv, uv_lo, uv_hi), 0.0).b;
        rgb = vec3<f32>(r_ch, rgb.g, b_ch) + vec3<f32>(0.0, 0.72, 0.95) * (glitch_tear * 0.18);
    }
    // 5-Tap Portrait / Highlight Soft Bloom Halo
    if ((in.flags & POLY_FLAG_BLOOM_BIT) != 0u) {
        let step_b = uv_span_p * 0.018;
        let b1 = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + vec2<f32>(step_b.x, step_b.y), uv_lo, uv_hi), 0.0).rgb;
        let b2 = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + vec2<f32>(-step_b.x, step_b.y), uv_lo, uv_hi), 0.0).rgb;
        let b3 = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + vec2<f32>(step_b.x, -step_b.y), uv_lo, uv_hi), 0.0).rgb;
        let b4 = textureSampleLevel(t_tex0, s_linear, clamp(sample_uv + vec2<f32>(-step_b.x, -step_b.y), uv_lo, uv_hi), 0.0).rgb;
        let b_avg = (rgb + b1 + b2 + b3 + b4) * 0.2;
        let b_hi = max(b_avg - vec3<f32>(0.42), vec3<f32>(0.0));
        rgb += b_hi * 0.85;
    }
    let luma = clamp(dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
    if (filter_id == 1u) {
        // Noir: high-contrast silver-gelatin monochrome
        let s_n = pow(max(smoothstep(0.06, 0.94, luma), 1e-4), 1.18);
        rgb = vec3<f32>(s_n) * vec3<f32>(0.98, 1.0, 1.02);
    } else if (filter_id == 2u) {
        // Sepia: warm archival photographic tone
        rgb = vec3<f32>(
            clamp(dot(rgb, vec3<f32>(0.393, 0.769, 0.189)), 0.0, 1.0),
            clamp(dot(rgb, vec3<f32>(0.349, 0.686, 0.168)), 0.0, 1.0),
            clamp(dot(rgb, vec3<f32>(0.272, 0.534, 0.131)), 0.0, 1.0)
        );
    } else if (filter_id == 3u) {
        // Duotone: Spotify / Apple Music 3-stop editorial poster (deep indigo -> vibrant coral -> warm gold highlight)
        let dt = smoothstep(0.06, 0.94, luma);
        let dark_dt = vec3<f32>(0.07, 0.05, 0.25);
        let mid_dt = vec3<f32>(0.98, 0.28, 0.36);
        let hi_dt = vec3<f32>(1.00, 0.86, 0.32);
        rgb = select(mix(mid_dt, hi_dt, (dt - 0.55) / 0.45), mix(dark_dt, mid_dt, dt / 0.55), dt < 0.55);
    } else if (filter_id == 4u) {
        // Thermal: FLIR ironbow false-color infrared
        let c0 = vec3<f32>(0.05, 0.02, 0.18);
        let c1 = vec3<f32>(0.38, 0.04, 0.56);
        let c2 = vec3<f32>(0.88, 0.14, 0.18);
        let c3 = vec3<f32>(1.00, 0.72, 0.08);
        let c4 = vec3<f32>(1.00, 0.98, 0.90);
        if (luma < 0.25) { rgb = mix(c0, c1, luma * 4.0); }
        else if (luma < 0.50) { rgb = mix(c1, c2, (luma - 0.25) * 4.0); }
        else if (luma < 0.75) { rgb = mix(c2, c3, (luma - 0.50) * 4.0); }
        else { rgb = mix(c3, c4, (luma - 0.75) * 4.0); }
    } else if (filter_id == 5u) {
        // Halftone: 45-degree rotated pop-art print screen
        let rot_p = vec2<f32>(in.local_pt.x * 0.70710678 - in.local_pt.y * 0.70710678, in.local_pt.x * 0.70710678 + in.local_pt.y * 0.70710678) / 5.0;
        let dist_p = length(fract(rot_p) - vec2<f32>(0.5));
        let dot_r = 0.12 + 0.36 * sqrt(1.0 - luma);
        let ink = 1.0 - smoothstep(dot_r - 0.08, dot_r + 0.08, dist_p);
        rgb = mix(mix(rgb, vec3<f32>(0.97, 0.95, 0.90), 0.35), rgb * 0.28, ink * 0.85);
    } else if (filter_id == 7u) {
        // Posterize: 5-level silk-screen color quantization
        rgb = floor(rgb * 5.0 + vec3<f32>(0.5)) / 5.0;
    } else if (filter_id == 8u) {
        // CRT: aperture-grille phosphor triad + scanlines
        let triad = u32(floor(in.position.x)) % 3u;
        let mask_p = select(select(vec3<f32>(0.76, 0.76, 1.18), vec3<f32>(0.76, 1.18, 0.76), triad == 1u), vec3<f32>(1.18, 0.76, 0.76), triad == 0u);
        let scan_p = 0.78 + 0.22 * cos(in.position.y * 1.5707963);
        rgb = rgb * mask_p * scan_p;
    }
    if ((in.flags & POLY_FLAG_HALATION_BIT) != 0u) {
        let hi_p = max(luma - 0.48, 0.0);
        let hal_p = vec3<f32>(1.0, 0.24, 0.06) * (hi_p * hi_p * 0.85) + vec3<f32>(1.0, 0.54, 0.18) * (pow(hi_p, 1.4) * 0.25);
        let toe_p = vec3<f32>(0.012, 0.020, 0.022) * clamp(1.0 - luma * 2.5, 0.0, 1.0);
        rgb += hal_p + toe_p;
    }
    if ((in.flags & POLY_FLAG_VIGNETTE_BIT) != 0u) {
        let uv_v = in.local_pt / max(in.half_size, vec2<f32>(1.0));
        rgb *= clamp(1.0 - dot(uv_v, uv_v) * 0.38, 0.45, 1.0);
    }
    if ((in.flags & POLY_FLAG_GRAIN_BIT) != 0u) {
        let mid_w = 4.0 * luma * (1.0 - luma);
        let gn = fract(52.9829189 * fract(dot(floor(in.position.xy * 0.8), vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
        rgb = max(rgb + vec3<f32>(gn * (0.04 + 0.06 * mid_w)), vec3<f32>(0.0));
    }
    return to_layer(vec4<f32>(preserve_hue_clamp(rgb, 2.0) * a, a));
}

// @stage mesh
@group(0) @binding(0) var<uniform> u_frame: FrameUniforms;
@group(0) @binding(1) var<storage, read> s_meshes: array<MeshGradientInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;

// How much of a pixel at `pt` the chain of clips starting at `clip_id` lets through. Each stage
// that binds s_clips declares this same function, since a stage is compiled on its own.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

// Where `pt`, drawn with clip `clip_id`, is seen, and over how many points an edge there is smoothed.
struct Seen {
    position: vec4<f32>,
    aa: f32,
};
fn seen_at(clip_id: u32, pt: vec2<f32>) -> Seen {
    let aa = 1.0 / max(u_frame.scale_factor, 1.0);
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return Seen(pts_to_ndc(pt, u_frame.inv_viewport_pts), aa); }
    let plane = s_clips[plane_id];
    let seen = tilt_point(plane, pt);
    return Seen(pts_to_ndc(seen.xy / seen.z, u_frame.inv_viewport_pts) * seen.z, aa * tilt_stretch(plane, seen.z));
}

struct MeshOut {
    @builtin(position) position: vec4<f32>,
    @location(0) local_pt: vec2<f32>,
    @location(1) half_size: vec2<f32>,
    @location(2) uv: vec2<f32>,
    @location(3) world_pt: vec2<f32>,
    @location(4) params: vec3<f32>,
    @location(5) @interpolate(flat) inst_id: u32,
    @location(6) @interpolate(flat) clip_id: u32,
};

@vertex
fn mesh_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> MeshOut {
    let mg = s_meshes[iid];
    let c = quad_corner(vid);
    let pos = mg.bounds.xy + c * mg.bounds.zw;
    let center = mg.bounds.xy + mg.bounds.zw * 0.5;
    var o: MeshOut;
    let seen = seen_at(mg.clip_id, pos);
    o.position = seen.position;
    o.local_pt = pos - center;
    o.half_size = mg.bounds.zw * 0.5;
    o.uv = c;
    o.world_pt = pos;
    o.params = vec3<f32>(mg.radius, max(mg.squircle_n, 2.0), seen.aa);
    o.inst_id = iid;
    o.clip_id = mg.clip_id;
    return o;
}

@fragment
fn mesh_fs(in: MeshOut) -> @location(0) vec4<f32> {
    color_model = u_frame.color_model;
    let clip_cov = clip_coverage(in.clip_id, in.world_pt, 0.5 / max(u_frame.scale_factor, 1.0));
    if (clip_cov <= 0.001) { discard; }
    var cov = clip_cov;
    if (in.params.x > 0.01) {
        let d = sd_squircle_grad(in.local_pt, in.half_size, in.params.x, in.params.y).x;
        let aa = in.params.z;
        cov = clip_cov * (1.0 - smoothstep(-aa * 0.5, aa * 0.5, d));
        if (cov <= 0.001) { discard; }
    }
    let mg = s_meshes[in.inst_id];
    let t = mg.time_sec;
    // RenderBox MeshGradient::CubicPatch — silky 2D bicubic Hermite tensor-product folds in OKLab (zero circular blobs!)
    var p = in.uv;
    p.x = clamp(p.x + 0.055 * sin(in.uv.y * 3.6 + t * 0.72) + 0.025 * cos(in.uv.x * 4.2 - t * 0.58), 0.0, 1.0);
    p.y = clamp(p.y + 0.055 * cos(in.uv.x * 3.4 - t * 0.66) + 0.025 * sin(in.uv.y * 4.0 + t * 0.84), 0.0, 1.0);
    // Fast mobile-friendly 2x2 quadrant bicubic Hermite OKLab patch (only 4 OKLab evals instead of 9, 0 sin/cos in loop!)
    let gx = clamp(p.x * 2.0, 0.0, 1.9999);
    let gy = clamp(p.y * 2.0, 0.0, 1.9999);
    let ix = select(0u, 1u, gx >= 1.0);
    let iy = select(0u, 1u, gy >= 1.0);
    let fx = gx - select(0.0, 1.0, gx >= 1.0);
    let fy = gy - select(0.0, 1.0, gy >= 1.0);
    let sx = fx * fx * (3.0 - 2.0 * fx);
    let sy = fy * fy * (3.0 - 2.0 * fy);
    let c00 = linear_srgb_to_oklab(mg.colors[iy * 3u + ix].rgb);
    let c10 = linear_srgb_to_oklab(mg.colors[iy * 3u + ix + 1u].rgb);
    let c01 = linear_srgb_to_oklab(mg.colors[(iy + 1u) * 3u + ix].rgb);
    let c11 = linear_srgb_to_oklab(mg.colors[(iy + 1u) * 3u + ix + 1u].rgb);
    let lab = mix(mix(c00, c10, sx), mix(c01, c11, sx), sy);
    let rgb = max(oklab_to_linear_srgb(lab), vec3<f32>(-0.75)) + tpdf_ign_dither(in.position.xy);
    return to_layer(vec4<f32>(rgb * cov, cov));
}

// @stage gradient
@group(0) @binding(0) var<uniform> u_frame: FrameUniforms;
@group(0) @binding(1) var<storage, read> s_gradients: array<GradientInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

// See clip_coverage in the quad stage.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

// Where `pt`, drawn with clip `clip_id`, is seen, and over how many points an edge there is smoothed.
struct Seen {
    position: vec4<f32>,
    aa: f32,
};
fn seen_at(clip_id: u32, pt: vec2<f32>) -> Seen {
    let aa = 1.0 / max(u_frame.scale_factor, 1.0);
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return Seen(pts_to_ndc(pt, u_frame.inv_viewport_pts), aa); }
    let plane = s_clips[plane_id];
    let seen = tilt_point(plane, pt);
    return Seen(pts_to_ndc(seen.xy / seen.z, u_frame.inv_viewport_pts) * seen.z, aa * tilt_stretch(plane, seen.z));
}

struct GradientOut {
    @builtin(position) position: vec4<f32>,
    @location(0) local_pt: vec2<f32>,
    @location(1) world_pt: vec2<f32>,
    @location(2) uv: vec2<f32>,
    @location(3) @interpolate(flat) inst_idx: u32,
    @location(4) aa: f32,
};

@vertex
fn gradient_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> GradientOut {
    let g = s_gradients[iid];
    let c = quad_corner(vid);
    // A box is drawn with room for its smoothed edge; a mask holds its own.
    let pad = select(1.5, 0.0, (g.flags & GRADIENT_FLAG_MASKED_BIT) != 0u);
    let local = (c - vec2<f32>(0.5)) * (g.bounds.zw + vec2<f32>(pad * 2.0));
    let pos = g.bounds.xy + g.bounds.zw * 0.5 + rot2(local, g.rotation);
    var o: GradientOut;
    let seen = seen_at(g.clip_id, pos);
    o.position = seen.position;
    o.local_pt = local;
    o.world_pt = pos;
    o.uv = mix(g.uv.xy, g.uv.zw, c);
    o.inst_idx = iid;
    o.aa = seen.aa;
    return o;
}

fn srgb_to_display_p3(light: vec3<f32>) -> vec3<f32> {
    return vec3<f32>(
        dot(light, vec3<f32>(0.8224621, 0.1775380, 0.0)),
        dot(light, vec3<f32>(0.0331942, 0.9668058, 0.0)),
        dot(light, vec3<f32>(0.0170826, 0.0723974, 0.9105199))
    );
}

// Linear light of what the stops of a gradient were mixed in (gradient_stop in scene.cpp is the
// other way round), in the primaries of the scene.
fn gradient_light(mixing: u32, c: vec3<f32>) -> vec3<f32> {
    if (mixing == GRADIENT_MIXING_ENCODED) { return srgb_decode(c); }
    if (mixing == GRADIENT_MIXING_LIGHT) { return c; }
    let light = oklab_to_linear_srgb(c);
    return select(light, srgb_to_display_p3(light), color_model == COLOR_MODEL_DISPLAY);
}

@fragment
fn gradient_fs(in: GradientOut) -> @location(0) vec4<f32> {
    color_model = u_frame.color_model;
    let g = s_gradients[in.inst_idx];
    let aa = in.aa;
    var cov = textureSampleLevel(t_tex0, s_linear, in.uv, 0.0).r;
    if ((g.flags & GRADIENT_FLAG_MASKED_BIT) == 0u) {
        let d = sd_box_grad(in.local_pt, g.bounds.zw * 0.5, g.radius, g.corners, max(g.squircle_n, 2.0)).x;
        cov = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, d);
        if (g.stroke_width > 0.0) {
            // Paint, not a lit rim as the border of a quad is: the same colour all the way round.
            let width = max(g.stroke_width, aa);
            cov *= smoothstep(-aa * 0.5, aa * 0.5, d + width);
        }
    }
    cov *= clip_coverage(g.clip_id, in.world_pt, aa * 0.5) * g.opacity;
    if (cov <= 0.001) { discard; }
    // How far along the gradient this pixel is, 0 to 1.
    let from_start = in.local_pt + g.bounds.zw * 0.5 - g.line.xy;
    var t = 0.0;
    if ((g.flags & GRADIENT_FLAG_CONIC_BIT) != 0u) {
        t = fract(atan2(from_start.y * g.line.w, from_start.x) * 0.15915494 + 0.5 + g.line.z);
    } else if ((g.flags & GRADIENT_FLAG_RADIAL_BIT) != 0u) {
        t = length(from_start / max(g.line.zw, vec2<f32>(1e-4)));
    } else {
        let along = g.line.zw - g.line.xy;
        t = dot(from_start, along) / max(dot(along, along), 1e-6);
    }
    let count = g.flags & GRADIENT_FLAG_STOPS_MASK;
    var col = g.stops[0];
    var from_pos = g.positions[0].x;
    for (var i = 1u; i < count; i++) {
        let to_pos = g.positions[i / 4u][i % 4u];
        // Two stops at one place are an edge between their colours.
        let part = select(select(0.0, 1.0, t >= to_pos), clamp((t - from_pos) / max(to_pos - from_pos, 1e-6), 0.0, 1.0), to_pos > from_pos);
        col = mix(col, g.stops[i], part);
        from_pos = to_pos;
    }
    let mixing = (g.flags >> GRADIENT_FLAG_MIXING_SHIFT) & GRADIENT_FLAG_MIXING_MASK;
    let rgb = gradient_light(mixing, col.rgb / max(col.a, 1e-4)) + tpdf_ign_dither(in.position.xy);
    let a = col.a * cov;
    return to_layer(vec4<f32>(rgb * a, a));
}

// @stage effect
// The shell around the shader of an effect package (valdi_glass/effects). It is not a module by
// itself: shaderModules in web/shader_stages.mjs puts the code of one package behind it, which has
//   struct Params, fn effect_params(v: array<vec4<f32>, 8>) -> Params    written by tools/gen_effects.mjs,
//   and fn image(uv), fn image2(uv) with their textures, if it declares them
//   fn effect(in: EffectInput, p: Params) -> vec4<f32>                   written by the author
@group(0) @binding(0) var<uniform> u_frame: FrameUniforms;
@group(0) @binding(1) var<storage, read> s_effects: array<EffectInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;

// What an effect is told of the point it colours. Members are only ever added.
struct EffectInput {
    uv: vec2<f32>,    // 0 to 1 from the top left
    size: vec2<f32>,  // of the effect, in points
    time: f32,        // seconds
    pixel: vec2<f32>, // the size of a pixel of the screen, in uv
    way: vec3<f32>,   // see way_of_light
    touch: vec3<f32>, // where a finger or the pointer is, or last was, in uv, and in z how much it is there: 0 to 1
    tilt: vec2<f32>,  // how far the device leans, -1 to 1: positive where the right side, or the bottom, is lower
};

// Of the instance being drawn: where in their textures its images are, and whether each is there.
var<private> effect_image_places: array<vec4<f32>, 2>;
var<private> effect_has_image: vec2<bool>;

fn to_srgb(c: vec3<f32>) -> vec3<f32> {
    return srgb_encode(c);
}

fn to_linear(c: vec3<f32>) -> vec3<f32> {
    return srgb_decode(c);
}

// For an effect that shows a thing in space and not a face: the thing stands in the middle of the
// effect, x runs right, y down and z toward the eye, and a width of the effect is 1.

// How a thing is turned, in degrees: `y` about its upright, its right side going away, and then `x`
// about the horizontal, its foot coming forward. Its columns are where its own axes point.
fn posed(degrees: vec2<f32>) -> mat3x3<f32> {
    let sn = sin(radians(degrees));
    let cs = cos(radians(degrees));
    return mat3x3<f32>(vec3<f32>(cs.y, sn.y * sn.x, -sn.y * cs.x), vec3<f32>(0.0, cs.x, sn.x), vec3<f32>(sn.y, -cs.y * sn.x, cs.y * cs.x));
}

// How much further it is turned by itself, up to `degrees` each way and never the same way round
// twice in a row, and by the device, if the effect declares `tilt`.
fn swayed(in: EffectInput, degrees: f32) -> vec2<f32> {
    return degrees * vec2<f32>(0.55 * sin(in.time * 0.83), sin(in.time * 1.19)) + vec2<f32>(in.tilt.y, in.tilt.x) * 22.0;
}

// Where the eye is for such a thing, and which way it looks through the point `uv` of the effect.
const EYE_OF_THING: vec3<f32> = vec3<f32>(0.0, 0.0, 3.4);
fn eye_through(uv: vec2<f32>, size: vec2<f32>) -> vec3<f32> {
    return normalize(vec3<f32>((uv - 0.5) * vec2<f32>(1.0, size.y / size.x), 0.0) - EYE_OF_THING);
}

// A lamp with a face of `half_size`, seen in the direction `d`: 0 to 1, softer the rougher.
fn soft_box(d: vec3<f32>, at: vec3<f32>, across: vec3<f32>, half_size: vec2<f32>, rough: f32) -> f32 {
    let ahead = dot(d, at);
    if (ahead <= 0.02) { return 0.0; }
    let on = abs(vec2<f32>(dot(d, across), dot(d, cross(at, across)))) / ahead;
    let soft = vec2<f32>(0.03 + rough * 1.1);
    let lit = vec2<f32>(1.0) - smoothstep(half_size - soft, half_size + soft, on);
    let spread = half_size / (half_size + soft * 0.6);
    return lit.x * lit.y * spread.x * spread.y;
}

// The room such a thing is in, as it is seen in the direction `d`: a photographer's, dark, with a
// wide lamp above, a tall one at the right, and a faint cool one low at the left. What shines, shines
// by reflecting it. `rough` is 0 for a mirror and 1 for what has no gloss.
fn studio(d: vec3<f32>, rough: f32) -> vec3<f32> {
    let up = 0.5 - 0.5 * d.y;
    var light = mix(vec3<f32>(0.018, 0.018, 0.024), vec3<f32>(0.2, 0.21, 0.25), up * up);
    light += vec3<f32>(3.0, 2.95, 2.85) * soft_box(d, vec3<f32>(-0.3511, -0.7022, 0.6194), vec3<f32>(0.8944, -0.4472, 0.0), vec2<f32>(0.75, 0.32), rough);
    light += vec3<f32>(1.9, 1.75, 1.55) * soft_box(d, vec3<f32>(0.8638, -0.0987, 0.4942), vec3<f32>(-0.4966, 0.0, 0.868), vec2<f32>(0.1, 1.1), rough);
    light += vec3<f32>(0.35, 0.55, 0.95) * soft_box(d, vec3<f32>(-0.8018, 0.2673, 0.5345), vec3<f32>(-0.5547, 0.0, -0.8321), vec2<f32>(0.14, 0.8), rough);
    return light;
}

// Light as strong as it comes, as a screen can show it: only what is near white gives way.
fn shown(light: vec3<f32>) -> vec3<f32> {
    let over = max(light - vec3<f32>(0.6), vec3<f32>(0.0));
    return min(light, vec3<f32>(0.6)) + 0.4 * over / (over + vec3<f32>(0.4));
}

// Four materials, one worth more than the other: where between them a thing is at `along`, from 0
// at one side of it to 1 at the other. Going from one to the next, the new comes over it from that
// side. In `y` how near this is to the line where they meet.
fn rank_at(rank: f32, along: f32) -> vec2<f32> {
    let low = floor(clamp(rank, 0.0, 2.999));
    let past = (clamp(rank, 0.0, 3.0) - low) * 1.5 - 0.25 - along;
    return vec2<f32>(low + smoothstep(-0.05, 0.05, past), exp(-past * past * 260.0));
}
fn of_rank(rank: f32, first: vec3<f32>, second: vec3<f32>, third: vec3<f32>, fourth: vec3<f32>) -> vec3<f32> {
    return mix(mix(mix(first, second, saturate(rank)), third, saturate(rank - 1.0)), fourth, saturate(rank - 2.0));
}

// The colours a film splits light into, by how far round them `turn` is.
fn film_tone(turn: f32) -> vec3<f32> {
    return vec3<f32>(0.5) + 0.5 * cos(6.28318 * (vec3<f32>(0.0, 0.33, 0.67) + turn));
}

// See clip_coverage in the quad stage.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

// Where `pt`, drawn with clip `clip_id`, is seen, and over how many points an edge there is smoothed.
struct Seen {
    position: vec4<f32>,
    aa: f32,
};
fn seen_at(clip_id: u32, pt: vec2<f32>) -> Seen {
    let aa = 1.0 / max(u_frame.scale_factor, 1.0);
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return Seen(pts_to_ndc(pt, u_frame.inv_viewport_pts), aa); }
    let plane = s_clips[plane_id];
    let seen = tilt_point(plane, pt);
    return Seen(pts_to_ndc(seen.xy / seen.z, u_frame.inv_viewport_pts) * seen.z, aa * tilt_stretch(plane, seen.z));
}

// How the light of a lamp over the screen gets to the eye by way of `pt`: the sum of the directions
// to the two, in the frame of an effect that is turned by `rotation` and drawn with clip `clip_id`.
// x and y run along the effect and z off it: a mirror would shine where x and y are 0.
const LAMP: vec3<f32> = vec3<f32>(-190.0, -470.0, 760.0); // from the middle of the screen, in points
fn way_of_light(clip_id: u32, pt: vec2<f32>, rotation: f32) -> vec3<f32> {
    let middle = vec3<f32>(0.5 / u_frame.inv_viewport_pts, 0.0);
    let plane_id = s_clips[clip_id].plane;
    var right = vec3<f32>(1.0, 0.0, 0.0);
    var down = vec3<f32>(0.0, 1.0, 0.0);
    var at = vec3<f32>(pt, 0.0);
    var turn = rotation;
    if (plane_id != 0u) {
        // The plane as tilt_point has it, with z toward the eye.
        let plane = s_clips[plane_id];
        let sn = vec2<f32>(plane.tilt_x, plane.tilt_y);
        let cs = sqrt(max(vec2<f32>(1.0) - sn * sn, vec2<f32>(0.0)));
        right = vec3<f32>(cs.y, 0.0, -sn.y);
        down = vec3<f32>(sn.x * sn.y, cs.x, sn.x * cs.y);
        let center = plane.rect.xy + plane.rect.zw * 0.5;
        let on_plane = rot2(pt - center, plane.rotation);
        at = vec3<f32>(center, 0.0) + right * on_plane.x + down * on_plane.y;
        turn += plane.rotation;
    }
    let way = normalize(middle + vec3<f32>(0.0, 0.0, EYE_DISTANCE) - at) + normalize(middle + LAMP - at);
    return vec3<f32>(rot2(vec2<f32>(dot(way, right), dot(way, down)), -turn), dot(way, cross(right, down)));
}

struct EffectOut {
    @builtin(position) position: vec4<f32>,
    @location(0) local_pt: vec2<f32>,
    @location(1) world_pt: vec2<f32>,
    @location(2) @interpolate(flat) inst_idx: u32,
    @location(3) aa: f32,
};

@vertex
fn effect_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> EffectOut {
    let e = s_effects[iid];
    // With room for the smoothed edge.
    let local = (quad_corner(vid) - vec2<f32>(0.5)) * (e.bounds.zw + vec2<f32>(3.0));
    let pos = e.bounds.xy + e.bounds.zw * 0.5 + rot2(local, e.rotation);
    var o: EffectOut;
    let seen = seen_at(e.clip_id, pos);
    o.position = seen.position;
    o.local_pt = local;
    o.world_pt = pos;
    o.inst_idx = iid;
    o.aa = seen.aa;
    return o;
}

@fragment
fn effect_fs(in: EffectOut) -> @location(0) vec4<f32> {
    color_model = u_frame.color_model;
    let e = s_effects[in.inst_idx];
    let aa = in.aa;
    let d = sd_box_grad(in.local_pt, e.bounds.zw * 0.5, e.radius, e.corners, max(e.squircle_n, 2.0)).x;
    var cov = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, d);
    cov *= clip_coverage(e.clip_id, in.world_pt, aa * 0.5) * e.opacity;
    if (cov <= 0.001) { discard; }
    let size = max(e.bounds.zw, vec2<f32>(1e-3));
    var point: EffectInput;
    point.uv = clamp(in.local_pt / size + vec2<f32>(0.5), vec2<f32>(0.0), vec2<f32>(1.0));
    point.size = size;
    point.time = e.time_sec;
    point.pixel = vec2<f32>(aa) / size;
    point.way = way_of_light(e.clip_id, in.world_pt, e.rotation);
    point.touch = vec3<f32>(e.touch, e.touch_on);
    point.tilt = e.tilt;
    effect_image_places = e.image_places;
    effect_has_image = vec2<bool>(e.image_serial != 0u, e.image2_serial != 0u);
    let col = effect(point, effect_params(e.params));
    let a = clamp(col.a, 0.0, 1.0) * cov;
    return to_layer(vec4<f32>((max(col.rgb, vec3<f32>(0.0)) + tpdf_ign_dither(in.position.xy)) * a, a));
}

// @stage blur
@group(0) @binding(0) var<uniform> u_blur: BlurParams;
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

// Karis-weighted 13-tap anti-firefly downsample (Jimenez/Apple creamy Gaussian pyramid).
// Per Jimenez, Karis luminance weighting applies ONLY on first downsample (Mip 0->1, offset < 1.8)
// so higher mip levels preserve exact energy without darkening bright whites!
fn karis_weight(c: vec4<f32>, k: f32) -> f32 {
    if (k <= 0.0) { return 1.0; }
    let luma = dot(max(c.rgb, vec3<f32>(0.0)), vec3<f32>(0.2126, 0.7152, 0.0722));
    return 1.0 / (1.0 + luma * k);
}

@fragment
fn blur_down_fs(@location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    let uv = clamp(v_uv, vec2<f32>(0.0), vec2<f32>(1.0));
    // Higher mips (offset >= 1.8, already low-passed) use fast 5-tap Dual Kawase (62% fewer texture fetches, uniform branch!)
    if (u_blur.offset >= 1.8) {
        let hp = u_blur.texel_size * u_blur.offset;
        var sum = textureSampleLevel(t_tex0, s_linear, uv, 0.0) * 4.0;
        sum += textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>(-hp.x, -hp.y), 0.0);
        sum += textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( hp.x, -hp.y), 0.0);
        sum += textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>(-hp.x,  hp.y), 0.0);
        sum += textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( hp.x,  hp.y), 0.0);
        return sum * 0.125;
    }
    let d = u_blur.texel_size * (u_blur.offset * 0.65);
    let c0 = textureSampleLevel(t_tex0, s_linear, uv, 0.0);
    let i0 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>(-d.x, -d.y), 0.0);
    let i1 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( d.x, -d.y), 0.0);
    let i2 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>(-d.x,  d.y), 0.0);
    let i3 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( d.x,  d.y), 0.0);
    let o0 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>(-2.0 * d.x,  0.0), 0.0);
    let o1 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( 2.0 * d.x,  0.0), 0.0);
    let o2 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( 0.0, -2.0 * d.y), 0.0);
    let o3 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( 0.0,  2.0 * d.y), 0.0);
    let k0 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>(-2.0 * d.x, -2.0 * d.y), 0.0);
    let k1 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( 2.0 * d.x, -2.0 * d.y), 0.0);
    let k2 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>(-2.0 * d.x,  2.0 * d.y), 0.0);
    let k3 = textureSampleLevel(t_tex0, s_linear, uv + vec2<f32>( 2.0 * d.x,  2.0 * d.y), 0.0);

    let g0 = (i0 + i1 + i2 + i3) * 0.25;
    let g1 = (k0 + o2 + o0 + c0) * 0.25;
    let g2 = (o2 + k1 + c0 + o1) * 0.25;
    let g3 = (o0 + c0 + k2 + o3) * 0.25;
    let g4 = (c0 + o1 + o3 + k3) * 0.25;

    let w0 = karis_weight(g0, 0.35) * 0.50;
    let w1 = karis_weight(g1, 0.35) * 0.125;
    let w2 = karis_weight(g2, 0.35) * 0.125;
    let w3 = karis_weight(g3, 0.35) * 0.125;
    let w4 = karis_weight(g4, 0.35) * 0.125;
    return (g0 * w0 + g1 * w1 + g2 * w2 + g3 * w3 + g4 * w4) / max(w0 + w1 + w2 + w3 + w4, 1e-4);
}

@fragment
fn blur_up_fs(@location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    // Apple QuartzCore asg_frag_lph: subpixel-aligned texel-center Gaussian reconstruction (zero exp()!)
    let ts = u_blur.texel_size;
    let p_tex = v_uv / ts;
    let base_c = floor(p_tex - vec2<f32>(0.5)) + vec2<f32>(0.5);
    let hp = ts * u_blur.offset;
    let inv_sig = 1.0 / max(u_blur.offset * 1.45, 0.5);
    var sum = vec4<f32>(0.0);
    var w_sum = 0.0;
    let offsets = array<vec2<f32>, 9>(
        vec2<f32>( 0.0,  0.0),
        vec2<f32>(-2.0,  0.0), vec2<f32>( 2.0,  0.0),
        vec2<f32>( 0.0, -2.0), vec2<f32>( 0.0,  2.0),
        vec2<f32>(-1.0, -1.0), vec2<f32>( 1.0, -1.0),
        vec2<f32>(-1.0,  1.0), vec2<f32>( 1.0,  1.0)
    );
    for (var i = 0u; i < 9u; i++) {
        let s_uv = clamp(base_c * ts + offsets[i] * hp, vec2<f32>(0.0), vec2<f32>(1.0));
        let d = length((s_uv - v_uv) / ts);
        let w = apple_subpixel_gauss_weight(d, inv_sig);
        sum += textureSample(t_tex0, s_linear, s_uv) * w;
        w_sum += w;
    }
    return sum / max(w_sum, 1e-4);
}

// @stage var_blur
@group(0) @binding(0) var<uniform> u_frame: FrameUniforms;
@group(0) @binding(1) var<storage, read> s_var_blurs: array<VariableBlurInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

// How much of a pixel at `pt` the chain of clips starting at `clip_id` lets through. Each stage
// that binds s_clips declares this same function, since a stage is compiled on its own.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

struct VarBlurOut {
    @builtin(position) position: vec4<f32>,
    @location(0) local_pt: vec2<f32>,
    @location(1) half_size: vec2<f32>,
    @location(2) local_uv: vec2<f32>,
    // The place on the screen times the distance from the eye, and that distance.
    @location(3) screen: vec3<f32>,
    @location(4) world_pt: vec2<f32>,
    @location(5) grad: vec4<f32>,
    @location(6) tint: vec4<f32>,
    @location(7) params: vec4<f32>,
    @location(8) @interpolate(flat) clip_id: u32,
};

@vertex
fn var_blur_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> VarBlurOut {
    let vb = s_var_blurs[iid];
    let c = quad_corner(vid);
    let pos = vb.bounds.xy + c * vb.bounds.zw;
    let center = vb.bounds.xy + vb.bounds.zw * 0.5;
    var o: VarBlurOut;
    var seen = vec3<f32>(pos, 1.0);
    let plane_id = s_clips[vb.clip_id].plane;
    if (plane_id != 0u) { seen = tilt_point(s_clips[plane_id], pos); }
    o.position = pts_to_ndc(seen.xy / seen.z, u_frame.inv_viewport_pts) * seen.z;
    o.local_pt = pos - center;
    o.half_size = vb.bounds.zw * 0.5;
    o.local_uv = c;
    o.screen = vec3<f32>(seen.xy * u_frame.inv_viewport_pts, seen.z);
    o.world_pt = pos;
    o.grad = vec4<f32>(vb.grad_start, vb.grad_end);
    o.tint = vb.tint;
    o.params = vec4<f32>(vb.max_blur_lod, vb.radius, max(vb.squircle_n, 2.0), 1.0 / max(u_frame.scale_factor, 1.0));
    o.clip_id = vb.clip_id;
    return o;
}

@fragment
fn var_blur_fs(in: VarBlurOut) -> @location(0) vec4<f32> {
    color_model = u_frame.color_model;
    let clip_cov = clip_coverage(in.clip_id, in.world_pt, 0.5 / max(u_frame.scale_factor, 1.0));
    if (clip_cov <= 0.001) { discard; }
    var cov = clip_cov;
    if (in.params.y > 0.01) {
        let d = sd_squircle_grad(in.local_pt, in.half_size, in.params.y, in.params.z).x;
        cov = clip_cov * (1.0 - smoothstep(-in.params.w * 0.5, in.params.w * 0.5, d));
        if (cov <= 0.001) { discard; }
    }
    let gdir = in.grad.zw - in.grad.xy;
    let proj = clamp(dot(in.local_uv - in.grad.xy, gdir) / max(dot(gdir, gdir), 1e-4), 0.0, 1.0);
    // MSL/WGSL smoothstep(edge0, edge1, x) is undefined when edge0 >= edge1 (Apple GPU collapses it to a hard 0/1 step).
    // Apple QuartzCore variableBlur / iOS 26 .scrollEdgeEffectStyle(.soft):
    //   1) Full-range perceptual ramp so radius decays smoothly to 0 with no cutoff shelf.
    //   2) Monotonic mip pyramid (mip 0..3 = 0 -> 2 -> 6 -> 14pt) + 9-tap concentric disk kernel
    //      scaled continuously by physical radius, giving real sub-1-LOD blur at the transition edge.
    let ramp = 1.0 - smoothstep(0.0, 1.0, proj);
    let mask = pow(ramp, 1.55);
    let max_lod = clamp(in.params.x, 0.0, 3.0);
    let base_r = select(pow(2.0, max_lod), (pow(2.0, max_lod) - 1.0) * 2.0, max_lod < 1.0);
    let eff_r = base_r * mask;
    let lod = clamp(apple_blur_radius_to_lod(eff_r), 0.0, 3.0);
    // Physical sample radius in points: continuously grows from 0pt at mask=0 to ~eff_r*1.15pt at peak.
    let spread = u_frame.inv_viewport_pts * (eff_r * 0.95);
    let screen_uv = in.screen.xy / in.screen.z;
    let uv_min = vec2<f32>(0.0);
    let uv_max = vec2<f32>(1.0);
    // 9-tap Gaussian-weighted concentric disk (center + 4 inner cardinal + 4 outer diagonal)
    let c0 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv, uv_min, uv_max), lod);
    let r1 = spread * 0.52;
    let a0 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv + vec2<f32>( r1.x,  0.0), uv_min, uv_max), lod);
    let a1 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv + vec2<f32>(-r1.x,  0.0), uv_min, uv_max), lod);
    let a2 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv + vec2<f32>( 0.0,  r1.y), uv_min, uv_max), lod);
    let a3 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv + vec2<f32>( 0.0, -r1.y), uv_min, uv_max), lod);
    let r2 = spread * 0.85;
    let b0 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv + vec2<f32>( r2.x,  r2.y), uv_min, uv_max), lod);
    let b1 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv + vec2<f32>( r2.x, -r2.y), uv_min, uv_max), lod);
    let b2 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv + vec2<f32>(-r2.x,  r2.y), uv_min, uv_max), lod);
    let b3 = textureSampleLevel(t_tex0, s_linear, clamp(screen_uv + vec2<f32>(-r2.x, -r2.y), uv_min, uv_max), lod);
    let sum = from_layer(c0 * 0.24 + (a0 + a1 + a2 + a3) * 0.12 + (b0 + b1 + b2 + b3) * 0.07);
    // Premultiplied alpha normalization (prevents dark fringe near viewport edges)
    var col = sum.rgb / max(sum.a, 1e-4);
    // Soft surface veil (iOS 26 .scrollEdgeEffectStyle(.soft)): stronger near edge, smooth S-curve to 0
    let veil = pow(ramp, 1.85);
    col = mix(col, in.tint.rgb, clamp(in.tint.a * veil, 0.0, 0.92)) + tpdf_ign_dither(in.position.xy);
    let a = cov * smoothstep(0.0, 0.85, ramp);
    return to_layer(vec4<f32>(col * a, a));
}

// @stage glass
const OPT_GLASS_MERGE: bool = true;
const OPT_GLASS_EXTENDED: bool = true;
const OPT_GLASS_PRESS: bool = true;
@group(0) @binding(0) var<uniform> u_glass: GlassBatchUniforms;
@group(0) @binding(1) var<storage, read> s_glasses: array<GlassInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

// What is behind the glass, in linear light.
fn backdrop(uv: vec2<f32>, lod: f32) -> vec4<f32> {
    return from_layer(textureSampleLevel(t_tex0, s_linear, uv, lod));
}

// How a glass shows its backdrop (GLASS_MODE_*), from its flags. The scene builder states it;
// no stage works it out from the blur.
fn glass_surface_mode(flags: u32) -> u32 {
    return (flags >> GLASS_FLAG_SURFACE_MODE_SHIFT) & GLASS_FLAG_SURFACE_MODE_MASK;
}

fn is_liquid(flags: u32) -> bool {
    return ((flags >> GLASS_FLAG_PROFILE_SHIFT) & GLASS_FLAG_PROFILE_MASK) == GLASS_PROFILE_LIQUID;
}

// How swollen a pressed glass is: resting glass stays taut, an active press swells it.
fn glass_press(g: GlassInstance) -> f32 {
    return clamp((g.edr_specular_gain - PRESS_BLOOM_ONSET_GAIN) * 0.95, 0.0, 1.0);
}

// How far in from the edge a glass bends what is behind it, before a press swells it. A thin one
// has no room for all of it; a liquid one is a lens for a third of the way through.
fn glass_bevel(g: GlassInstance) -> f32 {
    let share = select(0.22, 0.34, is_liquid(g.flags));
    return min(max(g.bevel_width, 1.0), max(min(g.bounds.z, g.bounds.w) * share, 2.5));
}

// ---- Liquid glass. It is reckoned in display values whatever the scene blends in, so that it is
// the same glass in both. The numbers were measured off a display.
//
// The body lets what is behind it through with its hue, and lays its tint over that. Two things
// brighten its edge, both seen where the edge faces up or down and hardly at the sides: a hairline a
// point wide, and a glow that runs out with the bevel. They add the same light to a dark glass and to
// a light one. Outside, a dark line hugs the sides and none is above and below.
const LIQUID_HAIRLINE: f32 = 0.25;
const LIQUID_HAIRLINE_PT: f32 = 1.5;
const LIQUID_GLOW: f32 = 0.065;
const LIQUID_SHADE: f32 = 0.95;
const LIQUID_SHADE_PT: f32 = 0.6;

fn liquid_body(behind: vec3<f32>, g: GlassInstance) -> vec3<f32> {
    let through = srgb_encode(apply_vibrancy_matrix(behind, g.saturation, g.vibrancy_lift));
    return mix(through, srgb_encode(g.tint.rgb), g.tint.a);
}

// How much light the edge adds to the body, `inward` points in.
fn liquid_edge(g: GlassInstance, normal: vec2<f32>, inward: f32, bevel: f32, aa: f32) -> f32 {
    let toward = safe_normalize(vec2<f32>(0.0, -1.0) + (u_glass.pointer_uv - vec2<f32>(0.5)) * 0.35, vec2<f32>(0.0, -1.0));
    let facing = dot(normal, toward);
    let lit = facing * facing;
    let out = 1.0 - clamp(inward / bevel, 0.0, 1.0);
    let hairline = LIQUID_HAIRLINE * smoothstep(max(LIQUID_HAIRLINE_PT, 1.6 * aa), 0.0, inward);
    return clamp((hairline + LIQUID_GLOW * out * out * out) * lit * g.rim_intensity, 0.0, 1.0);
}

// Whether only the edge of a glass is drawn as glass. A frosted glass alone on another one shows no
// backdrop: that would be what lies behind both. Its tint is a fill, which the scene builder draws,
// and the edge is laid over it.
fn is_edge_only(g: GlassInstance) -> bool {
    return glass_surface_mode(g.flags) == GLASS_MODE_PLATTER && g.merge_group == 0u && is_liquid(g.flags);
}

// How dark the line around it is, `outward` points out.
fn liquid_shade(g: GlassInstance, normal: vec2<f32>, outward: f32) -> f32 {
    return LIQUID_SHADE * smoothstep(LIQUID_SHADE_PT, 0.0, outward) * normal.x * normal.x * min(g.rim_intensity, 1.0);
}

// How much of a pixel at `pt` the chain of clips starting at `clip_id` lets through. Each stage
// that binds s_clips declares this same function, since a stage is compiled on its own.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

// The rectangle every clip of a chain contains (`outer`), and that rectangle pulled in past each
// clip's rounded corners and fades (`inner`), where no clip of the chain cuts anything. Both are
// xy = min, zw = max.
struct ClipChainBox {
    outer: vec4<f32>,
    inner: vec4<f32>,
};

fn clip_chain_box(clip_id: u32) -> ClipChainBox {
    var box: ClipChainBox;
    box.outer = vec4<f32>(-1e9, -1e9, 1e9, 1e9);
    box.inner = box.outer;
    var id = clip_id;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        // What a plane lies in is measured on the surface; clip_coverage holds the glass to it.
        if (cr.plane == id) { break; }
        var lo = cr.rect.xy;
        var hi = cr.rect.xy + cr.rect.zw;
        var pad = vec2<f32>(max(cr.radius, 0.0) + 1.0);
        if (cr.rotation != 0.0) {
            // The box around the turned rectangle. It may cut anywhere inside that box, so there is no inner part.
            let c = (lo + hi) * 0.5;
            let hs = cr.rect.zw * 0.5;
            let cs = abs(cos(cr.rotation));
            let sn = abs(sin(cr.rotation));
            let reach = vec2<f32>(hs.x * cs + hs.y * sn, hs.x * sn + hs.y * cs) + vec2<f32>(1.0);
            lo = c - reach;
            hi = c + reach;
            pad = reach;
        }
        box.outer = vec4<f32>(max(box.outer.xy, lo), min(box.outer.zw, hi));
        box.inner = vec4<f32>(max(box.inner.xy, lo + pad + cr.fade.xy), min(box.inner.zw, hi - pad - cr.fade.zw));
        id = cr.parent;
    }
    return box;
}

fn is_tilted(clip_id: u32) -> bool {
    return s_clips[clip_id].plane != 0u;
}

// Where a corner of a glass goes.
fn glass_position(clip_id: u32, pt: vec2<f32>) -> vec4<f32> {
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return pts_to_ndc(pt, u_glass.inv_viewport_pts); }
    let seen = tilt_point(s_clips[plane_id], pt);
    return pts_to_ndc(seen.xy / seen.z, u_glass.inv_viewport_pts) * seen.z;
}

// Where on the backdrop a point of a glass is seen, and over how many points an edge there is
// smoothed.
struct GlassSeen {
    uv: vec2<f32>,
    aa: f32,
};
fn glass_seen(clip_id: u32, pt: vec2<f32>) -> GlassSeen {
    // Analytic: fwidth() works on 2x2 blocks, which shows as steps along a curved rim.
    let aa = max(u_glass.inv_scale, 0.25);
    let plane_id = s_clips[clip_id].plane;
    if (plane_id == 0u) { return GlassSeen(pt * u_glass.inv_viewport_pts, aa); }
    let plane = s_clips[plane_id];
    let seen = tilt_point(plane, pt);
    return GlassSeen(seen.xy / seen.z * u_glass.inv_viewport_pts, aa * tilt_stretch(plane, seen.z));
}

struct GlassOut {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
    @location(1) world_pt: vec2<f32>,
    @location(2) local_pt: vec2<f32>,
    @location(3) @interpolate(flat) inst_idx: u32,
};

// A point of a merged group: its distance and normal, and the glasses whose material it shows.
struct GlassGroupPoint {
    dist: f32,
    normal: vec2<f32>,
    // The nearest glass of the group and the next one, and how much of the next one's material
    // shows here: half where both are as near, none GLASS_MATERIAL_BLEND points further on.
    nearest: u32,
    next: u32,
    next_share: f32,
};

const GLASS_MATERIAL_BLEND: f32 = 14.0;

fn eval_glass_group(pt: vec2<f32>, offset: u32, count: u32) -> GlassGroupPoint {
    var best = vec3<f32>(1e6, 0.0, -1.0);
    var best_local = 0u;
    var best_raw_d = 1e6;
    var next_local = 0u;
    var next_raw_d = 1e6;
    let first_mg = s_glasses[offset].merge_group;
    for (var i = 0u; i < count; i++) {
        let g = s_glasses[offset + i];
        let center = g.bounds.xy + g.bounds.zw * 0.5;
        let sx = 1.0 + clamp(abs(g.vel_x) * 0.00016 - abs(g.vel_y) * 0.00008, -0.055, 0.065);
        let sy = 1.0 / sx;
        let hs = g.bounds.zw * 0.5 * vec2<f32>(sx, sy);
        let rel = pt - center;
        let d_box = max(abs(rel.x) - hs.x, abs(rel.y) - hs.y);
        if (i > 0u && d_box >= best.x + g.merge_radius) { continue; }
        var dn = sd_box_grad(rel, hs, g.radius, g.corners, max(g.squircle_n, 2.0));
        let aspect = hs.x / max(hs.y, 1.0);
        let dome_n = safe_normalize(vec2<f32>(rel.x, rel.y * aspect), dn.yz);
        let pill_factor = clamp(1.0 - min(hs.x, hs.y) / 140.0, 0.0, 1.0);
        let mixed_n = safe_normalize(mix(dn.yz, dome_n, mix(0.03, 0.08, pill_factor)), dn.yz);
        dn = vec3<f32>(dn.x, mixed_n.x, mixed_n.y);
        if (i == 0u) {
            best = dn; best_raw_d = dn.x; best_local = 0u;
        } else {
            if (dn.x < best_raw_d) {
                next_raw_d = best_raw_d; next_local = best_local;
                best_raw_d = dn.x; best_local = i;
            } else if (dn.x < next_raw_d) {
                next_raw_d = dn.x; next_local = i;
            }
            if (g.merge_group != 0u && first_mg == g.merge_group) {
                best = fused_grad(best, dn, g.merge_radius);
            } else if (dn.x < best.x) {
                best = dn;
            }
        }
    }
    let next_share = 0.5 - 0.5 * smoothstep(0.0, GLASS_MATERIAL_BLEND, next_raw_d - best_raw_d);
    return GlassGroupPoint(best.x, best.yz, best_local, next_local, next_share);
}

// The glass at a point of a merged group: the nearest one's place and shape, its material
// running into the next one's, so that two materials meet in the neck without a seam.
fn glass_at_group_point(p: GlassGroupPoint, offset: u32) -> GlassInstance {
    var g = s_glasses[offset + p.nearest];
    if (p.next_share <= 0.001) { return g; }
    let o = s_glasses[offset + p.next];
    let w = p.next_share;
    g.bevel_width = mix(g.bevel_width, o.bevel_width, w);
    g.refract_strength = mix(g.refract_strength, o.refract_strength, w);
    g.blur_lod = mix(g.blur_lod, o.blur_lod, w);
    g.tint = mix(g.tint, o.tint, w);
    g.rim_intensity = mix(g.rim_intensity, o.rim_intensity, w);
    g.saturation = mix(g.saturation, o.saturation, w);
    g.inner_bevel_width = mix(g.inner_bevel_width, o.inner_bevel_width, w);
    g.vibrancy_lift = mix(g.vibrancy_lift, o.vibrancy_lift, w);
    g.inner_shadow_strength = mix(g.inner_shadow_strength, o.inner_shadow_strength, w);
    g.outer_stroke_alpha = mix(g.outer_stroke_alpha, o.outer_stroke_alpha, w);
    g.roughness = mix(g.roughness, o.roughness, w);
    g.body_inset = mix(g.body_inset, o.body_inset, w);
    return g;
}

fn grain_hash(p: vec2<f32>) -> f32 {
    var q = fract(vec3<f32>(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// The grains of ground glass, a little over half a point wide.
fn grain_cell(px: vec2<f32>) -> vec2<f32> {
    return floor(px * u_glass.inv_scale * 1.6);
}

// What is behind ground glass: every grain of its face throws the light somewhere else, so the
// backdrop is gathered from around each grain, from places that differ grain by grain.
fn ground_backdrop(uv: vec2<f32>, px: vec2<f32>, lod: f32, roughness: f32, uv_min: vec2<f32>, uv_max: vec2<f32>) -> vec3<f32> {
    let cell = grain_cell(px);
    let a = grain_hash(cell);
    let b = grain_hash(cell + vec2<f32>(71.3, 71.3));
    let reach = 34.0 * roughness * u_glass.inv_viewport_pts;
    let centre = uv + (vec2<f32>(a, b) - vec2<f32>(0.5)) * reach * 0.5;
    var sum = vec4<f32>(0.0);
    for (var i = 0u; i < 6u; i++) {
        let turn = f32(i) * 2.39996 + a * 6.2832;
        let at = centre + vec2<f32>(cos(turn), sin(turn)) * sqrt((f32(i) + 0.5) / 6.0) * reach;
        sum += backdrop(clamp(at, uv_min, uv_max), lod);
    }
    return sum.rgb / max(sum.a, 1e-4);
}

// How much of the polished backdrop the ground one replaces: a trace of roughness blurs less.
fn ground_share(roughness: f32) -> f32 {
    return smoothstep(0.0, 0.3, roughness);
}

// The light the grains themselves catch: each a little more or less, and a few of them a glint.
fn ground_face(rgb: vec3<f32>, px: vec2<f32>, roughness: f32) -> vec3<f32> {
    let cell = grain_cell(px);
    let coarse = grain_hash(cell) - 0.5;
    let fine = grain_hash(floor(px) + vec2<f32>(13.0, 13.0)) - 0.5;
    let glint = smoothstep(0.94, 1.0, grain_hash(cell + vec2<f32>(29.7, 29.7)));
    return max(rgb * (1.0 + (coarse + fine) * 0.30 * roughness) + vec3<f32>(glint * 0.10 * roughness), vec3<f32>(0.0));
}

// ---- Ice: what is behind it, frozen into the underside of a sheet some millimetres thick.
//
// Ice does not blur what is in it. It parts the light in two. What meets no bubble on its way comes
// through sharp (Beer and Lambert's law, by the scattering of bubbly ice); what meets one, or more,
// turns off by a small angle each time and lands beside where it came from, a glow around a sharp
// picture (Henyey and Greenstein's phase function, drawn from as a Monte Carlo tracer does). A little
// is turned back, and that is the white of cloudy ice (the two-stream solution for a slab).
// Where the numbers are from:
//   index and absorption       Warren & Brandt 2008, at 610, 550 and 465 nm
//   scattering, 290 a metre    Dadic et al. 2013, as given in The Cryosphere Discuss. tc-2018-79
//   clear ice first, then bubbles, once the water ahead of the front holds too much air
//                              Madrazo et al. 2009
// The evenness of the face and where the clear ice ends are not measured: those are drawn by eye.
const ICE_INDEX: f32 = 1.311;
const ICE_ABSORBS: vec3<f32> = vec3<f32>(0.1419, 0.0523, 0.0044); // a metre
const ICE_SCATTERS: f32 = 0.29;                                   // a millimetre
const ICE_FORWARD: f32 = 0.86;                                    // the mean cosine of one turn
const ICE_THICK_MM: f32 = 14.0;
const ICE_PT_PER_MM: f32 = 6.2;
const ICE_TAPS: i32 = 11;

fn ice_noise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let u = f * f * f * (f * (f * 6.0 - vec2<f32>(15.0)) + vec2<f32>(10.0));
    return mix(mix(grain_hash(i), grain_hash(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(grain_hash(i + vec2<f32>(0.0, 1.0)), grain_hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

// Octaves turned against each other, so that the lattice of the noise does not show.
fn ice_swell(p: vec2<f32>) -> f32 {
    let q = vec2<f32>(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) * 2.1 + vec2<f32>(17.0, 5.0);
    return ice_noise(p) * 0.68 + ice_noise(q) * 0.32;
}

fn ice_backdrop(uv: vec2<f32>, lod: f32, uv_min: vec2<f32>, uv_max: vec2<f32>) -> vec3<f32> {
    let raw = backdrop(clamp(uv, uv_min, uv_max), lod);
    return raw.rgb / max(raw.a, 1e-4);
}

// What reaches the eye here after turns whose mean cosine is `g`, in ice cloudy for `depth` points.
// Every tap is a path: how far it turned, how deep in the cloud, and to which side.
fn ice_glow(uv: vec2<f32>, depth: f32, g: f32, px_per_pt: f32, uv_min: vec2<f32>, uv_max: vec2<f32>) -> vec3<f32> {
    // Turned about from pixel to pixel, or the few taps would show as copies of the picture.
    let px = floor(uv / u_glass.inv_viewport_pts * px_per_pt);
    let about = 6.2831853 * fract(52.9829189 * fract(dot(px, vec2<f32>(0.06711056, 0.00583715))));
    var sum = vec3<f32>(0.0);
    for (var i = 0; i < ICE_TAPS; i++) {
        // The widest twelfth turns past what a flat sheet lets out, and is in the white instead.
        let chi = 1.0 - (f32(i) + 0.5) / f32(ICE_TAPS) * 0.92;
        let k = (1.0 - g * g) / (1.0 - g + 2.0 * g * chi);
        let cosine = clamp((1.0 + g * g - k * k) / (2.0 * g), 0.45, 1.0);
        let up = fract(f32(i) * 0.618034 + 0.31) * depth;
        let off = up * sqrt(1.0 - cosine * cosine) / cosine;
        let side = f32(i) * 2.399963 + about;
        // Each tap stands for the paths around it: as wide as the gap to the next.
        let lod = clamp(log2(max(off * px_per_pt * 0.8, 1.0)), 0.0, 3.0);
        sum += ice_backdrop(uv + vec2<f32>(cos(side), sin(side)) * off * u_glass.inv_viewport_pts, lod, uv_min, uv_max);
    }
    return sum / f32(ICE_TAPS);
}

// `frozen` is how far the front has got through the water: at 0 there is no ice.
fn ice_body(uv: vec2<f32>, pt: vec2<f32>, frozen: f32, uv_min: vec2<f32>, uv_max: vec2<f32>) -> vec3<f32> {
    let thick_mm = ICE_THICK_MM * clamp(frozen, 0.0, 1.0);
    if (thick_mm <= 0.0) { return ice_backdrop(uv, 0.0, uv_min, uv_max); }
    let px_per_pt = f32(textureDimensions(t_tex0).x) * u_glass.inv_viewport_pts.x;
    let there = min(thick_mm, 1.0);

    // The face, and the shift Snell's law gives for how it leans.
    let e = 3.0;
    let face = pt / 96.0;
    let h0 = ice_swell(face);
    let lean = vec2<f32>(ice_swell(face + vec2<f32>(e / 96.0, 0.0)) - h0, ice_swell(face + vec2<f32>(0.0, e / 96.0)) - h0) * (15.0 / e) * there;
    let at = uv + lean * thick_mm * ICE_PT_PER_MM * (1.0 - 1.0 / ICE_INDEX) * u_glass.inv_viewport_pts;

    // Clear down to where the bubbles begin, cloudy from there on.
    let clear_mm = mix(3.0, 17.0, ice_swell(pt / 150.0 + vec2<f32>(3.0, 71.0)));
    let past = thick_mm - clear_mm;
    let cloudy_mm = 0.5 * (past + sqrt(past * past + 2.0));
    let turns = ICE_SCATTERS * cloudy_mm * there;

    // How many bubbles a path meets is Poisson's: none, one, or more.
    let none = exp(-turns);
    let one = turns * none;
    let more = max(1.0 - none - one, 0.0);
    let depth = cloudy_mm * ICE_PT_PER_MM;
    var through = ice_backdrop(at, 0.0, uv_min, uv_max) * none;
    if (turns > 0.004) {
        through += ice_glow(at, depth, ICE_FORWARD, px_per_pt, uv_min, uv_max) * one
                 + ice_glow(at, depth, ICE_FORWARD * ICE_FORWARD * ICE_FORWARD, px_per_pt, uv_min, uv_max) * more;
    }
    through *= exp(-ICE_ABSORBS * thick_mm * 0.001);

    // The light of a cold sky, as bright as the backdrop lets one believe it is.
    let about = dot(ice_backdrop(uv, 3.0, uv_min, uv_max), vec3<f32>(0.2126, 0.7152, 0.0722));
    let sky = vec3<f32>(0.68, 0.87, 1.0) * (0.10 + 0.82 * sqrt(about));
    let back = 0.866 * (1.0 - ICE_FORWARD) * turns;
    let white = back / (1.0 + back);

    // The wet face mirrors that sky, which is brighter overhead (Fresnel's equations, Schlick's fit).
    let n = normalize(vec3<f32>(-lean, 1.0));
    let mirrored = (0.0181 + 0.9819 * pow(1.0 - n.z, 5.0)) * there;
    let overhead = 1.0 + 2.5 * smoothstep(-0.25, 0.25, -n.y);
    return (through * (1.0 - white) + sky * white) * (1.0 - mirrored) + sky * mirrored * overhead;
}

fn is_ice(flags: u32) -> bool {
    return ((flags >> GLASS_FLAG_PROFILE_SHIFT) & GLASS_FLAG_PROFILE_MASK) == GLASS_PROFILE_ICE;
}

fn ice_strip_edge_fade(g: GlassInstance, world_pt: vec2<f32>) -> f32 {
    // Full-bleed edge-to-edge ice strips (radius <= 0.5) feather smoothly into the backdrop
    // whenever their top or bottom edge sits inside the viewport; full-screen IceSheets stay 1.0.
    if (g.radius > 0.5) { return 1.0; }
    let fade_pts = min(28.0, g.bounds.w * 0.35);
    if (fade_pts <= 0.5) { return 1.0; }
    let top_y = g.bounds.y;
    let bot_y = g.bounds.y + g.bounds.w;
    let top_fade = select(1.0, smoothstep(0.0, fade_pts, world_pt.y - top_y), top_y > 1.0);
    let bot_fade = select(1.0, smoothstep(0.0, fade_pts, bot_y - world_pt.y), bot_y < u_glass.viewport_pts.y - 1.0);
    return top_fade * bot_fade;
}

// Hollow 4-strip ring vertex shader (24 verts = 8 tris) for GlassBg:
// Runs the full optical bevel/refraction/shadow shader ONLY on the outer rim of large panels,
// while the flat interior core [hmin, hmax] is shaded by the ultra-lean ~2KB glass_interior_fs
// at 100% GPU wave occupancy (zero register spilling on mobile TBDR GPUs, 100% bit-identical!).
// Extended optical glass effects must run glass_bg_fs across the whole glass instead of delegating
// the centre to the lean glass_interior_fs pass.
fn glass_uses_hollow_interior(flags: u32) -> bool {
    if (glass_surface_mode(flags) == GLASS_MODE_LENS) { return false; }
    let prof = (flags >> GLASS_FLAG_PROFILE_SHIFT) & GLASS_FLAG_PROFILE_MASK;
    if (prof == GLASS_PROFILE_RAINDROP || prof == GLASS_PROFILE_FROST) { return false; }
    let ext_mask = GLASS_FLAG_NO_BLEED_BIT | GLASS_FLAG_MOTION_BLUR_BIT |
                   (GLASS_FLAG_RIPPLE_MASK << GLASS_FLAG_RIPPLE_SHIFT) |
                   (GLASS_FLAG_BLOOM_GLOOM_MASK << GLASS_FLAG_BLOOM_GLOOM_SHIFT) |
                   (GLASS_FLAG_DISTORT_MASK << GLASS_FLAG_DISTORT_SHIFT) |
                   (GLASS_FLAG_MOSAIC_MASK << GLASS_FLAG_MOSAIC_SHIFT) |
                   GLASS_FLAG_ZOOM_BLUR_BIT |
                   GLASS_FLAG_FLUTED_BIT | GLASS_FLAG_THERMAL_BIT;
    return (flags & ext_mask) == 0u;
}

@vertex
fn glass_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> GlassOut {
    let strip = vid / 6u;
    let lvid = vid % 6u;
    let base_offset = select(u_glass.batch_offset, u_glass.batch_offset + iid, u_glass.batch_count == 1u);
    var bmin = vec2<f32>(1e9);
    var bmax = vec2<f32>(-1e9);
    for (var i = 0u; i < u_glass.batch_count; i++) {
        let g = s_glasses[base_offset + i];
        let has_sh = glass_surface_mode(g.flags) == GLASS_MODE_FROSTED && !is_liquid(g.flags);
        let pad_min = select(vec2<f32>(3.0, 3.0), vec2<f32>(18.0, 12.0), has_sh);
        let pad_max = select(vec2<f32>(3.0, 3.0), vec2<f32>(18.0, 24.0), has_sh);
        bmin = min(bmin, g.bounds.xy - pad_min);
        bmax = max(bmax, g.bounds.xy + g.bounds.zw + pad_max);
    }
    let g0 = s_glasses[base_offset];
    // A tilted glass is one piece: where pieces meet at a slant, a pixel could fall between them.
    let tilted = is_tilted(g0.clip_id);
    if (!tilted) {
        bmin = clamp(bmin, vec2<f32>(0.0), u_glass.viewport_pts);
        bmax = clamp(bmax, vec2<f32>(0.0), u_glass.viewport_pts);
    }
    let clip_box = clip_chain_box(g0.clip_id);
    bmin = max(bmin, clip_box.outer.xy);
    bmax = min(bmax, clip_box.outer.zw);
    if (bmax.x <= bmin.x || bmax.y <= bmin.y) {
        var d0: GlassOut;
        d0.position = vec4<f32>(-2.0, -2.0, 0.0, 1.0);
        d0.uv = vec2<f32>(0.0);
        d0.world_pt = vec2<f32>(0.0);
        d0.local_pt = vec2<f32>(0.0);
        d0.inst_idx = base_offset;
        return d0;
    }

    var smin = bmin;
    var smax = bmax;
    var use_hollow = false;
    if (u_glass.batch_count == 1u && !tilted) {
        let g = g0;
        let outer_bevel = glass_bevel(g) * (1.0 + 0.18 * glass_press(g));
        let margin = g.radius * 0.34 + outer_bevel + 3.0;
        var hmin = g.bounds.xy + vec2<f32>(margin);
        var hmax = g.bounds.xy + g.bounds.zw - vec2<f32>(margin);
        hmin = max(hmin, clip_box.inner.xy);
        hmax = min(hmax, clip_box.inner.zw);
        hmin = clamp(hmin, bmin, bmax);
        hmax = clamp(hmax, bmin, bmax);
        if (glass_uses_hollow_interior(g.flags) && hmax.x > hmin.x + 8.0 && hmax.y > hmin.y + 8.0) {
            use_hollow = true;
            if (strip == 0u) {
                smin = bmin; smax = vec2<f32>(bmax.x, hmin.y);
            } else if (strip == 1u) {
                smin = vec2<f32>(bmin.x, hmax.y); smax = bmax;
            } else if (strip == 2u) {
                smin = vec2<f32>(bmin.x, hmin.y); smax = vec2<f32>(hmin.x, hmax.y);
            } else {
                smin = vec2<f32>(hmax.x, hmin.y); smax = vec2<f32>(bmax.x, hmax.y);
            }
        }
    }
    if ((!use_hollow && strip > 0u) || smax.x <= smin.x || smax.y <= smin.y) {
        var d: GlassOut;
        d.position = vec4<f32>(-2.0, -2.0, 0.0, 1.0);
        d.uv = vec2<f32>(0.0);
        d.world_pt = vec2<f32>(0.0);
        d.local_pt = vec2<f32>(0.0);
        d.inst_idx = base_offset;
        return d;
    }
    let pos = mix(smin, smax, quad_corner(lvid));
    var o: GlassOut;
    o.position = glass_position(g0.clip_id, pos);
    o.uv = pos * u_glass.inv_viewport_pts;
    o.world_pt = pos;
    o.local_pt = pos - (g0.bounds.xy + g0.bounds.zw * 0.5);
    o.inst_idx = base_offset;
    return o;
}

@vertex
fn glass_interior_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> GlassOut {
    let base_offset = u_glass.batch_offset + iid;
    if (u_glass.batch_count == 1u && !is_tilted(s_glasses[base_offset].clip_id)) {
        let g = s_glasses[base_offset];
        let clip_box = clip_chain_box(g.clip_id);
        let outer_bevel = glass_bevel(g) * (1.0 + 0.18 * glass_press(g));
        let margin = g.radius * 0.34 + outer_bevel + 3.0;
        var hmin = clamp(g.bounds.xy + vec2<f32>(margin), vec2<f32>(0.0), u_glass.viewport_pts);
        var hmax = clamp(g.bounds.xy + g.bounds.zw - vec2<f32>(margin), vec2<f32>(0.0), u_glass.viewport_pts);
        hmin = max(hmin, clip_box.inner.xy);
        hmax = min(hmax, clip_box.inner.zw);
        if (glass_uses_hollow_interior(g.flags) && hmax.x > hmin.x + 8.0 && hmax.y > hmin.y + 8.0) {
            let pos = mix(hmin, hmax, quad_corner(vid));
            var o: GlassOut;
            o.position = pts_to_ndc(pos, u_glass.inv_viewport_pts);
            o.uv = pos * u_glass.inv_viewport_pts;
            o.world_pt = pos;
            o.local_pt = pos - (g.bounds.xy + g.bounds.zw * 0.5);
            o.inst_idx = base_offset;
            return o;
        }
    }
    var d: GlassOut;
    d.position = vec4<f32>(-2.0, -2.0, 0.0, 1.0);
    d.uv = vec2<f32>(0.0);
    d.world_pt = vec2<f32>(0.0);
    d.local_pt = vec2<f32>(0.0);
    d.inst_idx = base_offset;
    return d;
}

// Ultra-lean interior fragment shader (~2KB SPIR-V, ~12 regs -> 100% GPU wave occupancy!):
// 100% bit-identical to the t_outer >= 0.999 interior branch of glass_bg_fs.
@fragment
fn glass_interior_fs(in: GlassOut) -> @location(0) vec4<f32> {
    color_model = u_glass.color_model;
    return to_layer(glass_interior(in));
}

fn glass_interior(in: GlassOut) -> vec4<f32> {
    let g = s_glasses[in.inst_idx];
    let frost_grain = f32((g.flags >> GLASS_FLAG_FROST_GRAIN_SHIFT) & GLASS_FLAG_FROST_GRAIN_MASK) * 0.0028;
    let uv_min = u_glass.inv_viewport_pts * 2.0;
    let uv_max = vec2<f32>(1.0) - uv_min;
    if (is_ice(g.flags)) {
        let fade = ice_strip_edge_fade(g, in.world_pt);
        let ice = ice_body(in.uv, in.world_pt, g.roughness * fade, uv_min, uv_max);
        return vec4<f32>(mix(ice, g.tint.rgb, g.tint.a * fade) + tpdf_ign_dither(in.position.xy), 1.0);
    }
    let coarse_bg = backdrop(clamp(in.uv, uv_min, uv_max), 3.0).rgb;
    let bright_adapt = smoothstep(0.62, 0.96, dot(coarse_bg, vec3<f32>(0.2126, 0.7152, 0.0722)));
    let adapt_sat = mix(g.saturation * 1.06, max(min(g.saturation, 1.12), g.saturation * 0.90), bright_adapt);
    let adapt_lift = mix(g.vibrancy_lift + 0.014, g.vibrancy_lift * 0.55, bright_adapt);
    let lod = clamp(g.blur_lod, 0.0, WIDEST_BLUR_LOD);
    let uv_c = clamp(in.uv, uv_min, uv_max);
    let raw = backdrop(uv_c, lod);
    var behind = raw.rgb / max(raw.a, 1e-4);
    if (g.roughness > 0.001) {
        behind = mix(behind, ground_backdrop(in.uv, in.position.xy, lod, g.roughness, uv_min, uv_max), ground_share(g.roughness));
    }
    let liquid = is_liquid(g.flags);
    var glass_rgb: vec3<f32>;
    if (liquid) {
        glass_rgb = srgb_decode(liquid_body(behind, g));
    } else {
        glass_rgb = mix(apply_vibrancy_matrix(behind, adapt_sat, adapt_lift), g.tint.rgb, g.tint.a);
    }
    if (g.roughness > 0.001) {
        glass_rgb = ground_face(glass_rgb, in.position.xy, g.roughness);
    }
    if (frost_grain > 0.0001) {
        let g_noise = fract(52.9829189 * fract(dot(floor(in.position.xy), vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
        glass_rgb = max(glass_rgb + vec3<f32>(g_noise * frost_grain), vec3<f32>(0.0));
    }
    // Match glass_bg_fs top ambient sky-sheen & clamp limit exactly for zero 9-slice seam!
    let inv_y = 1.0 - clamp((in.world_pt.y - g.bounds.y) / max(g.bounds.w, 1.0), 0.0, 1.0);
    glass_rgb += vec3<f32>(select((inv_y * inv_y * mix(1.0, inv_y, 0.2)) * (0.009 + 0.014 * bright_adapt), 0.0, liquid));
    let out_rgb = preserve_hue_clamp(glass_rgb, 2.2) + tpdf_ign_dither(in.position.xy);
    return vec4<f32>(out_rgb, 1.0);
}

// Hollow 4-strip ring vertex shader (24 verts = 8 tris) for GlassFg:
// Completely skips the ~80% interior pixels of large glass panels before rasterization
// (0 discard overhead, 100% bit-identical rim specular + 7-tap spectral dispersion!).
@vertex
fn glass_fg_vs(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> GlassOut {
    let strip = vid / 6u;
    let lvid = vid % 6u;
    let base_offset = select(u_glass.batch_offset, u_glass.batch_offset + iid, u_glass.batch_count == 1u);
    var bmin = vec2<f32>(1e9);
    var bmax = vec2<f32>(-1e9);
    for (var i = 0u; i < u_glass.batch_count; i++) {
        let g = s_glasses[base_offset + i];
        // glass_fg_fs strictly discards dist > 1.25 -> 2.5pt pad covers 100% of rim + AA with zero wasted exterior pixels!
        let pad = vec2<f32>(2.5, 2.5);
        bmin = min(bmin, g.bounds.xy - pad);
        bmax = max(bmax, g.bounds.xy + g.bounds.zw + pad);
    }
    let g0 = s_glasses[base_offset];
    // A tilted glass is one piece: where pieces meet at a slant, a pixel could fall between them.
    let tilted = is_tilted(g0.clip_id);
    if (!tilted) {
        bmin = clamp(bmin, vec2<f32>(0.0), u_glass.viewport_pts);
        bmax = clamp(bmax, vec2<f32>(0.0), u_glass.viewport_pts);
    }
    let clip_box = clip_chain_box(g0.clip_id);
    bmin = max(bmin, clip_box.outer.xy);
    bmax = min(bmax, clip_box.outer.zw);
    if (bmax.x <= bmin.x || bmax.y <= bmin.y) {
        var d0: GlassOut;
        d0.position = vec4<f32>(-2.0, -2.0, 0.0, 1.0);
        d0.uv = vec2<f32>(0.0);
        d0.world_pt = vec2<f32>(0.0);
        d0.local_pt = vec2<f32>(0.0);
        d0.inst_idx = base_offset;
        return d0;
    }

    var smin = bmin;
    var smax = bmax;
    var use_hollow = false;
    if (u_glass.batch_count == 1u && !tilted) {
        let g = g0;
        // Safe interior cutout margin covering corner squircle curvature + inner_bevel * 1.55
        let edge = select(0.0, glass_bevel(g), is_edge_only(g));
        let margin = g.radius * 0.34 + max(max(g.inner_bevel_width, 1.0) * 1.6, edge) + 6.0;
        let hmin = clamp(g.bounds.xy + vec2<f32>(margin), bmin, bmax);
        let hmax = clamp(g.bounds.xy + g.bounds.zw - vec2<f32>(margin), bmin, bmax);
        if ((g.flags & GLASS_FLAG_PRESS_BLOOM_BIT) == 0u && hmax.x > hmin.x + 8.0 && hmax.y > hmin.y + 8.0) {
            use_hollow = true;
            if (strip == 0u) {
                smin = bmin; smax = vec2<f32>(bmax.x, hmin.y); // top strip
            } else if (strip == 1u) {
                smin = vec2<f32>(bmin.x, hmax.y); smax = bmax; // bottom strip
            } else if (strip == 2u) {
                smin = vec2<f32>(bmin.x, hmin.y); smax = vec2<f32>(hmin.x, hmax.y); // left strip
            } else {
                smin = vec2<f32>(hmax.x, hmin.y); smax = vec2<f32>(bmax.x, hmax.y); // right strip
            }
        }
    }
    if ((!use_hollow && strip > 0u) || smax.x <= smin.x || smax.y <= smin.y) {
        // Degenerate zero-area triangle for strips 1..3 when falling back to solid quad (small/merged pills)
        var d: GlassOut;
        d.position = vec4<f32>(-2.0, -2.0, 0.0, 1.0);
        d.uv = vec2<f32>(0.0);
        d.world_pt = vec2<f32>(0.0);
        d.local_pt = vec2<f32>(0.0);
        d.inst_idx = base_offset;
        return d;
    }
    let pos = mix(smin, smax, quad_corner(lvid));
    var o: GlassOut;
    o.position = glass_position(g0.clip_id, pos);
    o.uv = pos * u_glass.inv_viewport_pts;
    o.world_pt = pos;
    o.local_pt = pos - (g0.bounds.xy + g0.bounds.zw * 0.5);
    o.inst_idx = base_offset;
    return o;
}

// Apple QuartzCore Colored Transmissive Glass Shadow (tints elevation shadow by refracted backdrop!)
fn eval_glass_shadow_sdf(pt: vec2<f32>, offset: u32, count: u32) -> f32 {
    var best = 1e6;
    let first_mg = s_glasses[offset].merge_group;
    for (var i = 0u; i < count; i++) {
        let g = s_glasses[offset + i];
        let rel = pt - (g.bounds.xy + g.bounds.zw * 0.5);
        let sx = 1.0 + clamp(abs(g.vel_x) * 0.00016 - abs(g.vel_y) * 0.00008, -0.055, 0.065);
        let hs = g.bounds.zw * 0.5 * vec2<f32>(sx, 1.0 / sx);
        let d_box = max(abs(rel.x) - hs.x, abs(rel.y) - hs.y);
        if (i > 0u && d_box >= best + g.merge_radius) { continue; }
        let d = sd_round_box_fast(rel, hs, corner_radius(g.radius, g.corners, rel));
        if (i == 0u) {
            best = d;
        } else if (g.merge_group != 0u && first_mg == g.merge_group) {
            best = fused_distance(best, d, g.merge_radius);
        } else {
            best = min(best, d);
        }
    }
    return best;
}

fn eval_apple_transmissive_shadow(
    uv: vec2<f32>,
    world_pt: vec2<f32>,
    normal: vec2<f32>,
    g: GlassInstance,
    inv_vp: vec2<f32>,
    uv_min: vec2<f32>,
    uv_max: vec2<f32>,
    bright_adapt_in: f32,
) -> vec4<f32> {
    var sh_d: f32;
    if (u_glass.batch_count > 1u && g.merge_group != 0u) {
        // Seamless merged shadow across the necks of a group (fast rounded-box SDF before 8.5pt Gaussian!)
        sh_d = eval_glass_shadow_sdf(world_pt - vec2<f32>(0.0, 5.5), u_glass.batch_offset, u_glass.batch_count);
    } else {
        let sh_center = g.bounds.xy + g.bounds.zw * 0.5 + vec2<f32>(0.0, 5.5);
        let sx = 1.0 + clamp(abs(g.vel_x) * 0.00016 - abs(g.vel_y) * 0.00008, -0.055, 0.065);
        let hs = g.bounds.zw * 0.5 * vec2<f32>(sx, 1.0 / sx);
        sh_d = sd_round_box_fast(world_pt - sh_center, hs, corner_radius(g.radius, g.corners, world_pt - sh_center));
    }
    let raw_sh_a = gaussian_erfc_poly(sh_d, 8.5);
    if (raw_sh_a < 0.006) { return vec4<f32>(0.0); }
    let sh_uv = clamp(uv - normal * (6.0 * inv_vp), uv_min, uv_max);
    let raw = backdrop(sh_uv, 2.2);
    let bg = raw.rgb / max(raw.a, 1e-4);
    let bright_adapt = select(bright_adapt_in, smoothstep(0.62, 0.96, dot(bg, vec3<f32>(0.2126, 0.7152, 0.0722))), bright_adapt_in < 0.0);
    let sh_a = raw_sh_a * mix(0.28, 0.14, bright_adapt);
    if (sh_a < 0.0015) { return vec4<f32>(0.0); }
    let cm0 = vec4<f32>(0.36, -0.06, -0.06, 0.01);
    let cm1 = vec4<f32>(-0.06, 0.36, -0.06, 0.01);
    let cm2 = vec4<f32>(-0.06, -0.06, 0.40, 0.02);
    let trans_rgb = max(apply_color_matrix_3x4(bg, cm0, cm1, cm2), vec3<f32>(0.0));
    let shadow_contrib = mix(0.68, 0.32, bright_adapt);
    let final_sh = trans_rgb * shadow_contrib;
    return vec4<f32>(final_sh * sh_a, sh_a);
}

// Material Gene Axis: 5 physical height profiles h(t) obeying |grad d| ~ 1 & center zero-distortion!
// 0 = Liquid Arc (surface-tension droplet), 1 = Faceted Crystal (2-stage linear bevel),
// 2 = Frosted Opal (broad subsurface ramp), 3 = Precision Acrylic (sharp narrow chamfer),
// 4 = Soft Vinyl Macaron (LightVela acrylic showcase x fine matte soft vinyl puffy dome)
fn eval_bevel_profile(t_in: f32, profile_mode: u32) -> f32 {
    let t = clamp(t_in, 0.0, 1.0);
    if (profile_mode == GLASS_PROFILE_CRYSTAL) {
        // t=0 -> 1.0, t=0.35 -> 0.482, t=1.0 -> 0.0 (C0-continuous two-stage faceted bevel)
        return select(max(0.0, (1.0 - t) * 0.7415), 1.0 - t * 1.48, t < 0.35);
    }
    if (profile_mode == GLASS_PROFILE_OPAL) {
        return pow(1.0 - t, 1.35) * 0.62;
    }
    if (profile_mode == GLASS_PROFILE_ACRYLIC) {
        return pow(clamp(1.0 - t * 2.8, 0.0, 1.0), 1.2) * 0.85;
    }
    if (profile_mode == GLASS_PROFILE_VINYL) {
        return pow(1.0 - t, 1.55) * 0.72;
    }
    return bevel_arc(t);
}

// Fast 3-instruction rounded-box SDF used exclusively for soft Gaussian elevation shadows (blur >= 8.5pt),
// where sub-point squircle corner differences are completely smoothed out by the Gaussian kernel.
fn sd_round_box_fast(p: vec2<f32>, hs: vec2<f32>, r_in: f32) -> f32 {
    let r = min(abs(r_in), min(hs.x, hs.y));
    let q = abs(p) - (hs - vec2<f32>(r));
    return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// WeatherUI-inspired procedural Raindrop refraction over the shared backdrop pyramid.
fn raindrop_layer(pt: vec2<f32>, cell: f32, seed: f32) -> vec3<f32> {
    let p = pt / cell;
    let id = floor(p);
    let f = fract(p) - vec2<f32>(0.5);
    let h1 = fract(sin(dot(id + vec2<f32>(seed, seed * 1.7), vec2<f32>(127.1, 311.7))) * 43758.5453);
    let h2 = fract(sin(dot(id + vec2<f32>(seed * 2.3, seed), vec2<f32>(269.5, 183.3))) * 43758.5453);
    let h3 = fract(sin(dot(id + vec2<f32>(seed * 0.7, seed * 3.1), vec2<f32>(419.2, 371.9))) * 43758.5453);
    if (h3 < 0.42) { return vec3<f32>(0.0); }
    let off = (vec2<f32>(h1, h2) - vec2<f32>(0.5)) * 0.44;
    let q = (f - off) * vec2<f32>(1.0, 0.82); // slightly elongated gravity droplet
    let r = 0.14 + 0.16 * h3;
    let d2 = dot(q, q);
    let r2 = r * r;
    if (d2 >= r2) { return vec3<f32>(0.0); }
    let h = sqrt(max(1.0 - d2 / r2, 0.0));
    let n = q / max(r, 1e-3);
    return vec3<f32>(n * h, h);
}

fn raindrop_body(uv: vec2<f32>, world_pt: vec2<f32>, blur_lod: f32, uv_min: vec2<f32>, uv_max: vec2<f32>) -> vec3<f32> {
    let d_lg = raindrop_layer(world_pt, 34.0, 1.3);
    let d_sm = raindrop_layer(world_pt + vec2<f32>(13.7, 7.1), 19.0, 4.9);
    let drop = select(d_sm, d_lg, d_lg.z >= d_sm.z);
    let mist_raw = backdrop(clamp(uv, uv_min, uv_max), clamp(max(blur_lod, 1.35), 0.0, 3.0));
    let mist = mist_raw.rgb / max(mist_raw.a, 1e-4);
    if (drop.z <= 0.001) {
        return mist;
    }
    let mask = smoothstep(0.0, 0.28, drop.z);
    let refr_uv = clamp(uv - drop.xy * (14.0 * u_glass.inv_viewport_pts), uv_min, uv_max);
    let clear_raw = backdrop(refr_uv, 0.0);
    let clear_rgb = clear_raw.rgb / max(clear_raw.a, 1e-4);
    let l_dir = normalize(vec2<f32>(-0.45, -0.89));
    let spec = pow(clamp(dot(-drop.xy, l_dir), 0.0, 1.0), 6.0) * 0.55;
    let bot_shade = clamp(dot(drop.xy, l_dir), 0.0, 1.0) * 0.14;
    let drop_rgb = clear_rgb * (1.0 - bot_shade) + vec3<f32>(1.0) * spec;
    return mix(mist, drop_rgb, mask);
}

// WeatherUI-inspired crystalline Frost normal perturbation & edge frosting.
fn frost_body(uv: vec2<f32>, world_pt: vec2<f32>, dist: f32, outer_bevel: f32, blur_lod: f32, uv_min: vec2<f32>, uv_max: vec2<f32>) -> vec3<f32> {
    let p1 = world_pt * 0.24;
    let p2 = vec2<f32>(world_pt.x * 0.42 - world_pt.y * 0.28, world_pt.x * 0.28 + world_pt.y * 0.42);
    let c1 = vec2<f32>(
        fract(52.9829189 * fract(dot(floor(p1), vec2<f32>(0.06711056, 0.00583715)))) - 0.5,
        fract(52.9829189 * fract(dot(floor(p1) + vec2<f32>(17.0, 31.0), vec2<f32>(0.06711056, 0.00583715)))) - 0.5
    );
    let c2 = vec2<f32>(
        fract(52.9829189 * fract(dot(floor(p2), vec2<f32>(0.06711056, 0.00583715)))) - 0.5,
        fract(52.9829189 * fract(dot(floor(p2) + vec2<f32>(29.0, 11.0), vec2<f32>(0.06711056, 0.00583715)))) - 0.5
    );
    let edge_frost = smoothstep(max(outer_bevel * 3.2, 18.0), 0.0, max(-dist, 0.0));
    let jitter = (c1 * 0.65 + c2 * 0.35) * (5.5 + 4.5 * edge_frost) * u_glass.inv_viewport_pts;
    let f_lod = clamp(mix(blur_lod * 0.85, max(blur_lod, 1.8), edge_frost), 0.0, 3.0);
    let raw = backdrop(clamp(uv + jitter, uv_min, uv_max), f_lod);
    let base_rgb = raw.rgb / max(raw.a, 1e-4);
    let sparkle = clamp((c2.x * c1.y + 0.25) * 2.2, 0.0, 1.0) * (0.04 + 0.08 * edge_frost);
    let frost_veil = vec3<f32>(0.93, 0.97, 1.0);
    return mix(base_rgb, frost_veil, 0.12 + 0.24 * edge_frost) + frost_veil * sparkle;
}

@fragment
fn glass_bg_fs(at_vertex: GlassOut) -> @location(0) vec4<f32> {
    color_model = u_glass.color_model;
    return to_layer(glass_body(at_vertex));
}

fn glass_body(at_vertex: GlassOut) -> vec4<f32> {
    let seen = glass_seen(s_glasses[at_vertex.inst_idx].clip_id, at_vertex.world_pt);
    var in = at_vertex;
    in.uv = seen.uv;
    var dist: f32;
    var normal_f: vec2<f32>;
    var g: GlassInstance;
    if (OPT_GLASS_MERGE) {
        let at = eval_glass_group(in.world_pt, in.inst_idx, u_glass.batch_count);
        dist = at.dist;
        normal_f = at.normal;
        g = glass_at_group_point(at, in.inst_idx);
    } else {
        g = s_glasses[in.inst_idx];
        let sx = 1.0 + clamp(abs(g.vel_x) * 0.00016 - abs(g.vel_y) * 0.00008, -0.055, 0.065);
        let sy = 1.0 / sx;
        let hs = g.bounds.zw * 0.5 * vec2<f32>(sx, sy);
        let dn = sd_box_grad(in.local_pt, hs, g.radius, g.corners, max(g.squircle_n, 2.0));
        dist = dn.x;
        let dome_n = safe_normalize(in.local_pt / max(hs, vec2<f32>(1.0)), dn.yz);
        normal_f = safe_normalize(mix(dn.yz, dome_n, 0.05), dn.yz);
    }
    let aa = seen.aa;
    let clip_cov = clip_coverage(g.clip_id, in.world_pt, aa * 0.5);
    if (clip_cov <= 0.001) { discard; }
    let cov = smoothstep(0.65 * aa, -0.65 * aa, dist);
    if (dist > 24.0) { discard; }
    let is_nested_flag = (g.flags & GLASS_FLAG_NESTED_BIT) != 0u;
    // How the glass shows its backdrop is stated in its flags; nothing here reads it off the blur.
    let surface_mode = glass_surface_mode(g.flags);
    let is_lens = surface_mode == GLASS_MODE_LENS;
    let is_compact = (g.flags & GLASS_FLAG_COMPACT_BIT) != 0u;
    let profile_mode = select(GLASS_PROFILE_LIQUID, (g.flags >> GLASS_FLAG_PROFILE_SHIFT) & GLASS_FLAG_PROFILE_MASK, OPT_GLASS_EXTENDED);
    let frost_grain = select(0.0, f32((g.flags >> GLASS_FLAG_FROST_GRAIN_SHIFT) & GLASS_FLAG_FROST_GRAIN_MASK) * 0.0028, OPT_GLASS_EXTENDED);
    let zero_disp = ((g.flags >> GLASS_FLAG_ZERO_DISPERSION_SHIFT) & GLASS_FLAG_ZERO_DISPERSION_MASK) != 0u;
    let no_bleed = OPT_GLASS_EXTENDED && (g.flags & GLASS_FLAG_NO_BLEED_BIT) != 0u;
    let motion_blur_on = OPT_GLASS_EXTENDED && (g.flags & GLASS_FLAG_MOTION_BLUR_BIT) != 0u;
    let ripple_q = select(0u, (g.flags >> GLASS_FLAG_RIPPLE_SHIFT) & GLASS_FLAG_RIPPLE_MASK, OPT_GLASS_EXTENDED);
    let ripple_p = f32(ripple_q) * (1.0 / 63.0);
    let bloom_gloom_mode = select(0u, (g.flags >> GLASS_FLAG_BLOOM_GLOOM_SHIFT) & GLASS_FLAG_BLOOM_GLOOM_MASK, OPT_GLASS_EXTENDED);
    let distort_mode = select(0u, (g.flags >> GLASS_FLAG_DISTORT_SHIFT) & GLASS_FLAG_DISTORT_MASK, OPT_GLASS_EXTENDED);
    let mosaic_mode = select(0u, (g.flags >> GLASS_FLAG_MOSAIC_SHIFT) & GLASS_FLAG_MOSAIC_MASK, OPT_GLASS_EXTENDED);
    let zoom_blur_on = OPT_GLASS_EXTENDED && (g.flags & GLASS_FLAG_ZOOM_BLUR_BIT) != 0u;
    let vp_uv_min = u_glass.inv_viewport_pts * 2.0;
    let vp_uv_max = vec2<f32>(1.0) - vp_uv_min;
    let uv_min = select(vp_uv_min, clamp((g.bounds.xy + vec2<f32>(1.0)) * u_glass.inv_viewport_pts, vp_uv_min, vp_uv_max), no_bleed);
    let uv_max = select(vp_uv_max, clamp((g.bounds.xy + g.bounds.zw - vec2<f32>(1.0)) * u_glass.inv_viewport_pts, uv_min, vp_uv_max), no_bleed);
    let liquid = profile_mode == GLASS_PROFILE_LIQUID;
    if (cov <= 0.001) {
        if (surface_mode != GLASS_MODE_FROSTED) { discard; }
        if (liquid) {
            let shade = liquid_shade(g, normal_f, dist);
            if (shade <= 0.0015) { discard; }
            return vec4<f32>(0.0, 0.0, 0.0, shade * clip_cov);
        }
        if (OPT_GLASS_MERGE) {
            let sh_m = eval_apple_transmissive_shadow(in.uv, in.world_pt, normal_f, g, u_glass.inv_viewport_pts, uv_min, uv_max, -1.0);
            if (sh_m.a <= 0.0015) { discard; }
            return sh_m * clip_cov;
        }
        let sx = 1.0 + clamp(abs(g.vel_x) * 0.00016 - abs(g.vel_y) * 0.00008, -0.055, 0.065);
        let hs = g.bounds.zw * 0.5 * vec2<f32>(sx, 1.0 / sx);
        let sh_pt = in.local_pt - vec2<f32>(0.0, 5.5);
        let sh_d = sd_round_box_fast(sh_pt, hs, corner_radius(g.radius, g.corners, sh_pt));
        let raw_sh_a = gaussian_erfc_poly(sh_d, 8.5);
        if (raw_sh_a < 0.006) { discard; }
        let sh_uv = clamp(in.uv - normal_f * (6.0 * u_glass.inv_viewport_pts), uv_min, uv_max);
        let raw_sh = backdrop(sh_uv, 2.2);
        let bg_sh = raw_sh.rgb / max(raw_sh.a, 1e-4);
        let bright_sh = smoothstep(0.62, 0.96, dot(bg_sh, vec3<f32>(0.2126, 0.7152, 0.0722)));
        let sh_a = raw_sh_a * mix(0.28, 0.14, bright_sh);
        if (sh_a < 0.0015) { discard; }
        let trans_rgb = max(apply_color_matrix_3x4(
            bg_sh,
            vec4<f32>(0.36, -0.06, -0.06, 0.01),
            vec4<f32>(-0.06, 0.36, -0.06, 0.01),
            vec4<f32>(-0.06, -0.06, 0.40, 0.02)), vec3<f32>(0.0));
        return vec4<f32>(trans_rgb * mix(0.68, 0.32, bright_sh) * sh_a, sh_a) * clip_cov;
    }
    if (OPT_GLASS_EXTENDED && profile_mode == GLASS_PROFILE_ICE) {
        let fade = ice_strip_edge_fade(g, in.world_pt);
        let ice = ice_body(in.uv, in.world_pt, g.roughness * fade, uv_min, uv_max);
        return vec4<f32>(mix(ice, g.tint.rgb, g.tint.a * fade) + tpdf_ign_dither(in.position.xy), 1.0) * (cov * clip_cov);
    }
    let coarse_bg = backdrop(clamp(in.uv, uv_min, uv_max), 3.0).rgb;
    let bright_adapt = smoothstep(0.62, 0.96, dot(coarse_bg, vec3<f32>(0.2126, 0.7152, 0.0722)));
    var sh_col = vec4<f32>(0.0);
    if (liquid && surface_mode == GLASS_MODE_FROSTED) {
        sh_col = vec4<f32>(0.0, 0.0, 0.0, liquid_shade(g, normal_f, max(dist, 0.0)));
    } else if (OPT_GLASS_MERGE && dist > -1.0 && surface_mode == GLASS_MODE_FROSTED) {
        sh_col = eval_apple_transmissive_shadow(in.uv, in.world_pt, normal_f, g, u_glass.inv_viewport_pts, uv_min, uv_max, bright_adapt);
    }
    let refract_scale = select(1.0, 0.35, is_nested_flag);
    let press_pulse = select(0.0, glass_press(g), OPT_GLASS_PRESS);
    let outer_bevel = glass_bevel(g) * (1.0 + 0.18 * press_pulse);
    let t_outer = clamp(-dist / outer_bevel, 0.0, 1.0);
    // Adaptive Material Polarity: smoothly modulate saturation & luminance lift across dark <-> bright backdrops
    let adapt_sat = mix(g.saturation * 1.06, max(min(g.saturation, 1.12), g.saturation * 0.90), bright_adapt);
    let adapt_lift = mix(g.vibrancy_lift + 0.014, g.vibrancy_lift * 0.55, bright_adapt);
    // Apple iOS 26 Plano-Convex Liquid Lens Magnification (for a glass whose mode is Lens)
    var base_uv = in.uv;
    if (OPT_GLASS_EXTENDED && is_lens) {
        let c_uv = glass_seen(g.clip_id, g.bounds.xy + g.bounds.zw * 0.5).uv;
        let min_hs = max(min(g.bounds.z, g.bounds.w) * 0.5, 1.0);
        let dome = smoothstep(0.0, 0.45, clamp(-dist / min_hs, 0.0, 1.0));
        let mag = 1.0 + 0.075 * dome;
        base_uv = clamp(c_uv + (in.uv - c_uv) / mag, uv_min, uv_max);
    }
    // CoreImage _rippleTransition-style pointer-centered damped refractive wave ring.
    var ripple_spec = 0.0;
    if (OPT_GLASS_EXTENDED && ripple_q > 0u) {
        let origin_pt = u_glass.pointer_uv * u_glass.viewport_pts;
        let to_pt = in.world_pt - origin_pt;
        let r_pt = max(length(to_pt), 1e-3);
        let max_r = max(length(g.bounds.zw), 80.0);
        let wave_r = ripple_p * max_r * 0.85;
        let ring_d = r_pt - wave_r;
        let band_w = max(14.0, max_r * 0.14);
        let env = exp(-(ring_d * ring_d) / (band_w * band_w)) * (1.0 - ripple_p) * smoothstep(0.0, 0.08, ripple_p);
        let wave_slope = cos(ring_d * 0.28) * env;
        let r_dir = to_pt / r_pt;
        base_uv = clamp(base_uv - r_dir * (wave_slope * 12.0) * u_glass.inv_viewport_pts, uv_min, uv_max);
        ripple_spec = max(wave_slope, 0.0) * 0.22;
    }
    // Group C1: CoreImage _bumpDistortion / _pinchDistortion / _twirl local optical warp
    if (distort_mode > 0u) {
        let c_pt = g.bounds.xy + g.bounds.zw * 0.5;
        let d_r = max(min(g.bounds.z, g.bounds.w) * 0.55, 24.0);
        let rel = in.world_pt - c_pt;
        let rl = length(rel);
        if (rl < d_r && rl > 1e-3) {
            let t_w = 1.0 - rl / d_r;
            let k = t_w * t_w;
            var warped = rel;
            if (distort_mode == 1u) {
                // Bump (convex magnify)
                warped = rel * (1.0 - 0.42 * k);
            } else if (distort_mode == 2u) {
                // Pinch (inward pull)
                warped = rel * (1.0 + 0.55 * k);
            } else {
                // Twirl (vortex rotation)
                let a = k * 2.2;
                let ca = cos(a);
                let sa = sin(a);
                warped = vec2<f32>(rel.x * ca - rel.y * sa, rel.x * sa + rel.y * ca);
            }
            base_uv = clamp((c_pt + warped) * u_glass.inv_viewport_pts, uv_min, uv_max);
        }
    }
    // Group C3: CoreImage _hexagonalPixellate / _crystallize privacy & artistic backdrop mosaic
    var mosaic_facet = 0.0;
    if (mosaic_mode == 1u) {
        // Hexagonal pixellate (exact axial hex grid snap)
        let s = 12.0;
        let p_h = in.world_pt / s;
        let r_h = vec2<f32>(1.0, 1.7320508);
        let h_h = r_h * 0.5;
        let a_h = p_h - r_h * floor(p_h / r_h) - h_h;
        let b_h = (p_h - h_h) - r_h * floor((p_h - h_h) / r_h) - h_h;
        let gv = select(b_h, a_h, dot(a_h, a_h) < dot(b_h, b_h));
        let hex_center = (p_h - gv) * s;
        base_uv = clamp(hex_center * u_glass.inv_viewport_pts, uv_min, uv_max);
        mosaic_facet = (0.5 - length(gv)) * 0.06;
    } else if (mosaic_mode == 2u) {
        // Crystallize (jittered Voronoi crystal facets)
        let cell_sz = 16.0;
        let p_c = in.world_pt / cell_sz;
        let id_c = floor(p_c);
        var best_d = 99.0;
        var best_pt = in.world_pt;
        for (var oy = -1; oy <= 1; oy++) {
            for (var ox = -1; ox <= 1; ox++) {
                let nb = id_c + vec2<f32>(f32(ox), f32(oy));
                let jx = fract(sin(dot(nb, vec2<f32>(127.1, 311.7))) * 43758.5453);
                let jy = fract(sin(dot(nb, vec2<f32>(269.5, 183.3))) * 43758.5453);
                let cp = (nb + vec2<f32>(jx, jy)) * cell_sz;
                let dv = in.world_pt - cp;
                let d2 = dot(dv, dv);
                if (d2 < best_d) {
                    best_d = d2;
                    best_pt = cp;
                }
            }
        }
        base_uv = clamp(best_pt * u_glass.inv_viewport_pts, uv_min, uv_max);
        mosaic_facet = (fract(sin(dot(best_pt, vec2<f32>(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.10;
    } else if (mosaic_mode == 3u) {
        // CoreImage _triangleKaleidoscope: 6-fold mirrored angular wedge refraction over backdrop
        let c_pt = g.bounds.xy + g.bounds.zw * 0.5;
        let rel = in.world_pt - c_pt;
        let r_k = length(rel);
        let seg = 1.04719755; // pi / 3 (6 wedges)
        var a_k = atan2(rel.y, rel.x);
        a_k = a_k - seg * floor(a_k / seg);
        a_k = abs(a_k - seg * 0.5);
        let k_pt = c_pt + vec2<f32>(cos(a_k), sin(a_k)) * r_k;
        base_uv = clamp(k_pt * u_glass.inv_viewport_pts, uv_min, uv_max);
        mosaic_facet = (0.5 - abs(a_k / (seg * 0.5) - 0.5)) * 0.05;
    }
    // Architectural Fluted / Reeded Cylindrical Lens Glass: periodic horizontal lens refraction + ridge specular
    var fluted_spec = 0.0;
    var fluted_shade = 1.0;
    if (OPT_GLASS_EXTENDED && ((g.flags & GLASS_FLAG_FLUTED_BIT) != 0u)) {
        let reed_x = (in.world_pt.x - g.bounds.x) / 10.0;
        let reed_f = fract(reed_x) * 2.0 - 1.0; // -1..1 across each vertical cylindrical flute
        let flute_warp = sin(reed_f * 1.5707963) * (1.0 - reed_f * reed_f * 0.35);
        base_uv = clamp(base_uv + vec2<f32>(flute_warp * 8.5 * u_glass.inv_viewport_pts.x, 0.0), uv_min, uv_max);
        let ridge_l = clamp(dot(normalize(vec2<f32>(reed_f, 1.0)), normalize(vec2<f32>(-0.45 + (u_glass.pointer_uv.x - 0.5) * 0.9, 1.0))), 0.0, 1.0);
        fluted_spec = pow(ridge_l, 12.0) * 0.14;
        fluted_shade = 0.88 + 0.16 * (1.0 - reed_f * reed_f);
    }
    if (OPT_GLASS_EXTENDED && g.body_inset > 0.0) {
        // Whole by the end of the bevel, where the interior draw takes over.
        let body = smoothstep(0.0, min(g.body_inset, outer_bevel), -dist);
        g.tint.a *= body;
        g.blur_lod *= body;
        g.roughness *= body;
    }
    let is_ground = OPT_GLASS_EXTENDED && g.roughness > 0.001;
    var glass_rgb: vec3<f32>;
    if (t_outer >= 0.999) {
        let lod = clamp(g.blur_lod, 0.0, WIDEST_BLUR_LOD);
        let uv_c = clamp(base_uv, uv_min, uv_max);
        let raw = backdrop(uv_c, lod);
        var behind = raw.rgb / max(raw.a, 1e-4);
        if (zoom_blur_on) {
            let c_uv = (g.bounds.xy + g.bounds.zw * 0.5) * u_glass.inv_viewport_pts;
            let rad = (uv_c - c_uv) * 0.14;
            let z1 = backdrop(clamp(uv_c - rad * 0.35, uv_min, uv_max), lod);
            let z2 = backdrop(clamp(uv_c - rad * 0.70, uv_min, uv_max), lod);
            let z3 = backdrop(clamp(uv_c - rad * 1.05, uv_min, uv_max), lod);
            let z4 = backdrop(clamp(uv_c - rad * 1.40, uv_min, uv_max), lod);
            behind = behind * 0.32 + (z1.rgb / max(z1.a, 1e-4)) * 0.24 + (z2.rgb / max(z2.a, 1e-4)) * 0.20 + (z3.rgb / max(z3.a, 1e-4)) * 0.14 + (z4.rgb / max(z4.a, 1e-4)) * 0.10;
        }
        if (motion_blur_on) {
            let v_vec = vec2<f32>(g.vel_x, g.vel_y);
            let v_mag = length(v_vec);
            if (v_mag > 20.0) {
                let mb_step = (v_vec / v_mag) * min(v_mag * 0.008, 18.0) * u_glass.inv_viewport_pts;
                let s1 = backdrop(clamp(uv_c + mb_step * 0.5, uv_min, uv_max), lod);
                let s2 = backdrop(clamp(uv_c - mb_step * 0.5, uv_min, uv_max), lod);
                let s3 = backdrop(clamp(uv_c + mb_step, uv_min, uv_max), lod);
                let s4 = backdrop(clamp(uv_c - mb_step, uv_min, uv_max), lod);
                behind = behind * 0.30 + (s1.rgb / max(s1.a, 1e-4) + s2.rgb / max(s2.a, 1e-4)) * 0.22 + (s3.rgb / max(s3.a, 1e-4) + s4.rgb / max(s4.a, 1e-4)) * 0.13;
            }
        }
        if (is_ground) {
            behind = mix(behind, ground_backdrop(base_uv, in.position.xy, lod, g.roughness, uv_min, uv_max), ground_share(g.roughness));
        } else if (OPT_GLASS_EXTENDED && profile_mode == GLASS_PROFILE_RAINDROP) {
            behind = raindrop_body(base_uv, in.world_pt, lod, uv_min, uv_max);
        } else if (OPT_GLASS_EXTENDED && profile_mode == GLASS_PROFILE_FROST) {
            behind = frost_body(base_uv, in.world_pt, dist, outer_bevel, lod, uv_min, uv_max);
        }
        if (liquid) {
            glass_rgb = srgb_decode(liquid_body(behind, g));
        } else {
            glass_rgb = mix(apply_vibrancy_matrix(behind, adapt_sat, adapt_lift), g.tint.rgb, g.tint.a);
        }
    } else {
        let inner_bevel = max(g.inner_bevel_width, 1.0);
        let t_inner = clamp(-dist / max(inner_bevel * 2.2, 1.0), 0.0, 1.0);
        // A liquid edge is one lens: it bends more the nearer the edge, so much that it shows what
        // is behind the bevel mirrored. The others lay a second, narrower bend over the first.
        let is_one_lens = is_lens || liquid;
        let bend_inner = select(bevel_arc(t_outer), eval_bevel_profile(t_outer, profile_mode), OPT_GLASS_EXTENDED);
        let bend_outer = select(bevel_arc(t_inner), eval_bevel_profile(t_inner, profile_mode), OPT_GLASS_EXTENDED);
        let r_str = g.refract_strength * refract_scale * (1.0 + 0.22 * press_pulse);
        let disp_in = bend_inner * r_str * select(0.55, 1.15, liquid && !is_lens);
        let disp_out = bend_outer * r_str * 1.15;
        // Exact piecewise inverse of apple_blur_radius_to_lod: 0->0->0, 1->2->1, 3->8->3, 4->16->4!
        let clod = clamp(g.blur_lod, 0.0, WIDEST_BLUR_LOD);
        let base_blur_r = select(exp2(clod), (exp2(clod) - 1.0) * 2.0, clod < 1.0);
        // The lens of a liquid edge is in better focus than the middle, but in no sharp one; none
        // where the middle is blurred past the usual levels.
        let focus = mix(0.62, 1.0, max(t_outer, clamp(clod - 3.0, 0.0, 1.0)));
        let lod_in = select(apple_refract_blur_lod(dist + disp_in, base_blur_r, outer_bevel), clod * focus, liquid && !is_lens);
        let lod_out = apple_refract_blur_lod(dist + disp_out, base_blur_r, outer_bevel);
        let uv_in = clamp(base_uv - normal_f * disp_in * u_glass.inv_viewport_pts, uv_min, uv_max);
        let off_out = -normal_f * disp_out * u_glass.inv_viewport_pts;
        let raw_in = backdrop(uv_in, lod_in);
        let c_in = raw_in.rgb / max(raw_in.a, 1e-4);
        let is_small_pill = OPT_GLASS_EXTENDED && (is_compact || is_lens) && !liquid;
        var c_out = c_in;
        if (is_one_lens) {
            // Nothing is laid over the one bend.
        } else if ((is_small_pill || profile_mode == GLASS_PROFILE_CRYSTAL) && !zero_disp) {
            let disp = select(0.08, 0.055, profile_mode == GLASS_PROFILE_CRYSTAL) * bend_outer * refract_scale;
            let uv_r = clamp(base_uv + off_out * (1.0 + disp), uv_min, uv_max);
            let uv_g = clamp(base_uv + off_out, uv_min, uv_max);
            let uv_b = clamp(base_uv + off_out * (1.0 - disp), uv_min, uv_max);
            let raw_g = backdrop(uv_g, lod_out);
            let inv_a_out = 1.0 / max(raw_g.a, 1e-4);
            c_out = vec3<f32>(
                backdrop(uv_r, lod_out).r,
                raw_g.g,
                backdrop(uv_b, lod_out).b
            ) * inv_a_out;
        } else {
            let raw_out = backdrop(clamp(base_uv + off_out, uv_min, uv_max), lod_out);
            c_out = raw_out.rgb / max(raw_out.a, 1e-4);
        }
        var mixed_bg = select(mix(c_in, c_out, smoothstep(0.0, 0.85, bend_outer) * 0.78), c_in, is_one_lens);
        if (is_ground) {
            let ground_uv = base_uv - normal_f * disp_in * u_glass.inv_viewport_pts;
            mixed_bg = mix(mixed_bg, ground_backdrop(ground_uv, in.position.xy, clod, g.roughness, uv_min, uv_max), ground_share(g.roughness));
        } else if (OPT_GLASS_EXTENDED && profile_mode == GLASS_PROFILE_RAINDROP) {
            mixed_bg = mix(mixed_bg, raindrop_body(uv_in, in.world_pt, clod, uv_min, uv_max), 0.78);
        } else if (OPT_GLASS_EXTENDED && profile_mode == GLASS_PROFILE_FROST) {
            mixed_bg = mix(mixed_bg, frost_body(uv_in, in.world_pt, dist, outer_bevel, clod, uv_min, uv_max), 0.85);
        }
        if (zoom_blur_on && t_outer > 0.15) {
            let c_uv = (g.bounds.xy + g.bounds.zw * 0.5) * u_glass.inv_viewport_pts;
            let rad = (uv_in - c_uv) * 0.14;
            let z1 = backdrop(clamp(uv_in - rad * 0.5, uv_min, uv_max), lod_in);
            let z2 = backdrop(clamp(uv_in - rad * 1.0, uv_min, uv_max), lod_in);
            let z_rgb = mixed_bg * 0.44 + (z1.rgb / max(z1.a, 1e-4)) * 0.32 + (z2.rgb / max(z2.a, 1e-4)) * 0.24;
            mixed_bg = mix(mixed_bg, z_rgb, smoothstep(0.15, 0.95, t_outer));
        }
        if (motion_blur_on && t_outer > 0.15) {
            let v_vec = vec2<f32>(g.vel_x, g.vel_y);
            let v_mag = length(v_vec);
            if (v_mag > 20.0) {
                let mb_step = (v_vec / v_mag) * min(v_mag * 0.008, 18.0) * u_glass.inv_viewport_pts;
                let s1 = backdrop(clamp(uv_in + mb_step * 0.65, uv_min, uv_max), lod_in);
                let s2 = backdrop(clamp(uv_in - mb_step * 0.65, uv_min, uv_max), lod_in);
                let mb_rgb = mixed_bg * 0.46 + (s1.rgb / max(s1.a, 1e-4) + s2.rgb / max(s2.a, 1e-4)) * 0.27;
                mixed_bg = mix(mixed_bg, mb_rgb, smoothstep(0.15, 0.95, t_outer));
            }
        }
        if (liquid) {
            glass_rgb = srgb_decode(liquid_body(mixed_bg, g));
        } else {
            // Apple QuartzCore Edge Bleed (skip texture fetch when bleed weight is negligible or NoBleed is set!)
            let bleed_strength = select(0.085, 0.14, is_small_pill);
            let bleed_w = select(smoothstep(outer_bevel * 0.88, 0.0, max(-dist, 0.0)) * bleed_strength * (1.0 - bright_adapt * 0.45), 0.0, no_bleed);
            if (bleed_w > 0.002) {
                let bleed_uv = clamp(in.uv + normal_f * (11.0 * refract_scale) * u_glass.inv_viewport_pts, uv_min, uv_max);
                let bleed_raw = backdrop(bleed_uv, min(g.blur_lod + 1.4, 3.0));
                let bleed_rgb = apply_vibrancy_matrix(bleed_raw.rgb / max(bleed_raw.a, 1e-4), 1.32, 0.0);
                mixed_bg = mix(mixed_bg, bleed_rgb, bleed_w);
            }
            // Apple QuartzCore bleed_darken (glass side-wall absorption) + SDR edge contrast toe
            let rim_absorb = smoothstep(outer_bevel * 0.42, 0.0, max(-dist, 0.0));
            let bleed_darken = mix(0.13, 0.07, bright_adapt);
            let sdr_toe = smoothstep(outer_bevel * 0.24, 0.0, max(-dist, 0.0)) * mix(0.05, 0.10, bright_adapt);
            mixed_bg *= max(1.0 - rim_absorb * bleed_darken - sdr_toe, 0.72);
            let bg = apply_vibrancy_matrix(mixed_bg, adapt_sat, adapt_lift);
            glass_rgb = mix(bg, g.tint.rgb, g.tint.a);
            if (is_small_pill) {
                let caustic_uv = clamp(in.uv + normal_f * (bend_inner * r_str * 0.42) * u_glass.inv_viewport_pts, uv_min, uv_max);
                glass_rgb += backdrop(caustic_uv, 1.0).rgb * (bend_inner * bend_inner * (0.45 + 0.55 * bend_outer) * 0.09 * g.rim_intensity);
            }
            let key_dir = safe_normalize(vec2<f32>(-0.46, -0.89) + (u_glass.pointer_uv - vec2<f32>(0.5)) * 0.7, vec2<f32>(-0.46, -0.89));
            let shoulder = smoothstep(0.0, 0.30, t_outer) * (1.0 - smoothstep(0.30, 0.92, t_outer));
            glass_rgb += vec3<f32>(1.0) * (shoulder * (0.006 + 0.018 * clamp(dot(normal_f, key_dir), 0.0, 1.0)) * g.rim_intensity);
        }
    }
    // LightVela Soft Vinyl Macaron (profile_mode == GLASS_PROFILE_VINYL):
    // Large containers stay crisp clear-acrylic showcases; compact pills/controls gain puffy dome Wrap-SSS matte vinyl shading!
    if (OPT_GLASS_EXTENDED && profile_mode == GLASS_PROFILE_VINYL) {
        let is_toy_pill = is_compact;
        let vinyl_w = select(0.08, 0.20, is_toy_pill);
        let dome_t = clamp(-dist / max(min(g.bounds.z, g.bounds.w) * 0.18, 4.5), 0.0, 1.0);
        let slope = pow(1.0 - dome_t, 2.0) * select(0.16, 0.26, is_toy_pill);
        let n3 = normalize(vec3<f32>(normal_f * slope, 1.0));
        let l_key = normalize(vec3<f32>(-0.46, -0.78, 0.92));
        let ndl = dot(n3, l_key);
        let wrap_diff = clamp((ndl + 0.78) / 1.78, 0.0, 1.0);
        let sss_band = pow(clamp(1.0 - max(ndl, 0.0), 0.0, 1.0), 1.8) * smoothstep(-0.25, 0.5, ndl);
        let sss_col = pow(max(glass_rgb, vec3<f32>(0.02)), vec3<f32>(1.18)) * 1.08;
        let vinyl_lit = glass_rgb * (0.90 + 0.14 * wrap_diff) + sss_col * (sss_band * 0.06);
        glass_rgb = mix(glass_rgb, vinyl_lit, vinyl_w);
    }
    if (is_ground) {
        glass_rgb = ground_face(glass_rgb, in.position.xy, g.roughness);
    }
    // Optional zero-mean Frosted Opal / Soft Vinyl micro-grain (energy-conserving!)
    if (OPT_GLASS_EXTENDED && frost_grain > 0.0001) {
        let g_n = fract(52.9829189 * fract(dot(in.position.xy, vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
        glass_rgb = max(glass_rgb + vec3<f32>(g_n * frost_grain), vec3<f32>(0.0));
    }
    // Group B3: CoreImage _bloom / _gloom filmic highlight halo & soft dark veil over backdrop pyramid
    if (bloom_gloom_mode == 1u) {
        let mip_b = backdrop(clamp(base_uv, uv_min, uv_max), 2.6).rgb;
        let hi_b = max(mip_b - vec3<f32>(0.48), vec3<f32>(0.0));
        glass_rgb = preserve_hue_clamp(glass_rgb + hi_b * 0.72, 2.2);
    } else if (bloom_gloom_mode == 2u) {
        let mip_g = backdrop(clamp(base_uv, uv_min, uv_max), 2.6).rgb;
        let gloom_rgb = glass_rgb * (0.62 + 0.38 * clamp(mip_g, vec3<f32>(0.0), vec3<f32>(1.0)));
        glass_rgb = mix(glass_rgb, gloom_rgb, 0.65);
    } else if (bloom_gloom_mode == 3u) {
        // CoreImage CIPhotoEffectNoir: high-contrast silver-gelatin monochrome cinema film with subtle silver grain
        let l_noir = clamp(dot(glass_rgb, vec3<f32>(0.299, 0.587, 0.114)), 0.0, 1.0);
        let s_curve = smoothstep(0.06, 0.94, l_noir);
        let s_noir = pow(max(s_curve, 1e-4), 1.18);
        let g_noir = (fract(52.9829189 * fract(dot(floor(in.position.xy * 0.85), vec2<f32>(0.06711056, 0.00583715)))) - 0.5) * 0.065;
        glass_rgb = vec3<f32>(clamp(s_noir + g_noir, 0.0, 1.25)) * vec3<f32>(0.99, 1.0, 1.02);
    }
    // QuartzCore chromatic_aberration_map-style prismatic RGB spectral rim dispersion + corner caustic
    if (OPT_GLASS_EXTENDED && ((g.flags & GLASS_FLAG_CHROMATIC_RIM_BIT) != 0u)) {
        let rim_band = smoothstep(outer_bevel * 1.20, 0.0, max(-dist, 0.0));
        if (rim_band > 0.01) {
            let tangent_f = vec2<f32>(-normal_f.y, normal_f.x);
            let disp_n = normal_f * (rim_band * 3.6) * u_glass.inv_viewport_pts;
            let disp_t = tangent_f * (rim_band * 1.2) * u_glass.inv_viewport_pts;
            let cr_r = backdrop(clamp(base_uv + disp_n + disp_t, uv_min, uv_max), 0.35).r;
            let cr_g = backdrop(clamp(base_uv, uv_min, uv_max), 0.35).g;
            let cr_b = backdrop(clamp(base_uv - disp_n - disp_t, uv_min, uv_max), 0.35).b;
            let prism_rgb = vec3<f32>(cr_r, cr_g, cr_b);
            let corner_caustic = vec3<f32>(0.5) + vec3<f32>(0.5) * cos(atan2(normal_f.y, normal_f.x) * 2.0 + vec3<f32>(0.0, 2.0943951, 4.1887902));
            let rim_boost = abs(prism_rgb - glass_rgb) * 0.42 + corner_caustic * (rim_band * rim_band * 0.14);
            glass_rgb = mix(glass_rgb, preserve_hue_clamp(mix(glass_rgb, prism_rgb, 0.65) + rim_boost, 2.2), rim_band * 0.88);
        }
    }
    if (OPT_GLASS_EXTENDED && ((g.flags & GLASS_FLAG_FLUTED_BIT) != 0u)) {
        glass_rgb = glass_rgb * fluted_shade + vec3<f32>(fluted_spec);
    }
    // CoreImage falseColor / FLIR Thermal Infrared Ironbow Colormap + Isotherm Contours
    if (OPT_GLASS_EXTENDED && ((g.flags & GLASS_FLAG_THERMAL_BIT) != 0u)) {
        let t_luma = clamp(dot(glass_rgb, vec3<f32>(0.2126, 0.7152, 0.0722)) * 1.15, 0.0, 1.0);
        let c_t0 = vec3<f32>(0.05, 0.02, 0.18);
        let c_t1 = vec3<f32>(0.38, 0.04, 0.56);
        let c_t2 = vec3<f32>(0.88, 0.14, 0.18);
        let c_t3 = vec3<f32>(1.00, 0.72, 0.08);
        let c_t4 = vec3<f32>(1.00, 0.98, 0.90);
        var therm: vec3<f32>;
        if (t_luma < 0.25) {
            therm = mix(c_t0, c_t1, t_luma * 4.0);
        } else if (t_luma < 0.50) {
            therm = mix(c_t1, c_t2, (t_luma - 0.25) * 4.0);
        } else if (t_luma < 0.75) {
            therm = mix(c_t2, c_t3, (t_luma - 0.50) * 4.0);
        } else {
            therm = mix(c_t3, c_t4, (t_luma - 0.75) * 4.0);
        }
        let iso = smoothstep(0.92, 0.99, abs(sin(t_luma * 18.849556))) * 0.12;
        let ir_scan = 0.94 + 0.06 * cos(in.position.y * 1.5707963);
        glass_rgb = preserve_hue_clamp((therm + vec3<f32>(iso)) * ir_scan, 2.0);
    }
    // Apple iOS 26 Top Ambient Sky-Sheen + Ripple Crest + Mosaic Facet + QuartzCore Holding Tone
    let inv_y = 1.0 - clamp((in.world_pt.y - g.bounds.y) / max(g.bounds.w, 1.0), 0.0, 1.0);
    let sky_sheen = select((inv_y * inv_y * mix(1.0, inv_y, 0.2)) * (0.009 + 0.014 * bright_adapt), 0.0, liquid);
    glass_rgb = max(glass_rgb + vec3<f32>(sky_sheen + ripple_spec + mosaic_facet), vec3<f32>(0.0));
    if (liquid) {
        let light = liquid_edge(g, normal_f, max(-dist, 0.0), outer_bevel, aa);
        glass_rgb = srgb_decode(min(srgb_encode(glass_rgb) + vec3<f32>(light), vec3<f32>(1.0)));
    }
    let hold_weight = select(max(g.outer_stroke_alpha, bright_adapt * 0.08) * bright_adapt, 0.0, liquid || g.outer_stroke_alpha <= 0.01);
    let out_prem = apply_holding_tone(vec4<f32>(glass_rgb * cov, cov), dist, hold_weight, -outer_bevel * 0.65, 0.0, 0.975);
    let final_rgb = preserve_hue_clamp(out_prem.rgb / max(out_prem.a, 1e-4), 2.2) + tpdf_ign_dither(in.position.xy);
    let glass_out = vec4<f32>(final_rgb * out_prem.a, out_prem.a);
    return (glass_out + sh_col * (1.0 - glass_out.a)) * clip_cov;
}

// The rim is light added to what the layer holds, whatever that is, so nothing here is converted.
@fragment
fn glass_fg_fs(at_vertex: GlassOut) -> @location(0) vec4<f32> {
    color_model = u_glass.color_model;
    let seen = glass_seen(s_glasses[at_vertex.inst_idx].clip_id, at_vertex.world_pt);
    var in = at_vertex;
    in.uv = seen.uv;
    var dist: f32;
    var normal: vec2<f32>;
    var g: GlassInstance;
    if (OPT_GLASS_MERGE) {
        let at = eval_glass_group(in.world_pt, in.inst_idx, u_glass.batch_count);
        dist = at.dist;
        normal = at.normal;
        g = glass_at_group_point(at, in.inst_idx);
    } else {
        g = s_glasses[in.inst_idx];
        let sx = 1.0 + clamp(abs(g.vel_x) * 0.00016 - abs(g.vel_y) * 0.00008, -0.055, 0.065);
        let hs = g.bounds.zw * 0.5 * vec2<f32>(sx, 1.0 / sx);
        let dn = sd_box_grad(in.local_pt, hs, g.radius, g.corners, max(g.squircle_n, 2.0));
        dist = dn.x;
        let dome_n = safe_normalize(in.local_pt / max(hs, vec2<f32>(1.0)), dn.yz);
        normal = safe_normalize(mix(dn.yz, dome_n, 0.05), dn.yz);
    }
    let aa = seen.aa;
    if (dist > 1.25) { discard; }
    let clip_cov = clip_coverage(g.clip_id, in.world_pt, aa * 0.5);
    if (clip_cov <= 0.001) { discard; }
    let inward = max(-dist, 0.0);
    let inner_bevel = max(g.inner_bevel_width, 1.0);
    let press_bloom = select(0.0, glass_press(g), OPT_GLASS_PRESS);
    let cov = smoothstep(0.65 * aa, -0.65 * aa, dist);
    var edge = vec4<f32>(0.0);
    if (is_edge_only(g)) {
        // What is under it is not known here; it is taken to be a dim pane, which it brightens as liquid_edge says.
        let pane = vec3<f32>(0.25);
        let light = srgb_decode(pane + vec3<f32>(liquid_edge(g, normal, inward, glass_bevel(g), aa))) - srgb_decode(pane);
        edge = vec4<f32>(light * cov, liquid_shade(g, normal, max(dist, 0.0)) * (1.0 - cov)) * clip_cov;
    }
    if (cov <= 0.001 || (inward > inner_bevel * 1.45 && press_bloom < 0.005)) {
        if (max(edge.r, edge.a) < 0.001) { discard; }
        return edge;
    }
    let profile_mode = select(GLASS_PROFILE_LIQUID, (g.flags >> GLASS_FLAG_PROFILE_SHIFT) & GLASS_FLAG_PROFILE_MASK, OPT_GLASS_EXTENDED);
    let zero_disp = ((g.flags >> GLASS_FLAG_ZERO_DISPERSION_SHIFT) & GLASS_FLAG_ZERO_DISPERSION_MASK) != 0u;
    let inner_arc = select(bevel_arc(clamp(inward / inner_bevel, 0.0, 1.0)), eval_bevel_profile(clamp(inward / inner_bevel, 0.0, 1.0), profile_mode), OPT_GLASS_EXTENDED);
    let key_dir = safe_normalize(vec2<f32>(-0.46, -0.89) + (u_glass.pointer_uv - vec2<f32>(0.5)) * 0.75, vec2<f32>(-0.46, -0.89));
    let key_ndl = clamp(dot(normal, key_dir), 0.0, 1.0);
    let fill_ndl = clamp(dot(normal, -key_dir), 0.0, 1.0);
    let spec_pow = select(select(1.5, 0.85, profile_mode == GLASS_PROFILE_OPAL || profile_mode == GLASS_PROFILE_VINYL), 2.8, profile_mode == GLASS_PROFILE_CRYSTAL || profile_mode == GLASS_PROFILE_ACRYLIC);
    let key_spec = select(key_ndl * sqrt(max(key_ndl, 1e-4)), pow(max(key_ndl, 1e-4), spec_pow), OPT_GLASS_EXTENDED);
    let fill_spec = fill_ndl * fill_ndl * select(0.46, 0.30, profile_mode == GLASS_PROFILE_ACRYLIC);
    // Apple edge_start/edge_end rim taper: peak ~0.65px inside edge so bright 1px highlight never aliases on silhouette!
    let rim_outer_taper = smoothstep(0.0, 0.65 * aa, inward);
    let contour_1px = smoothstep(select(select(1.45, 1.75, profile_mode == GLASS_PROFILE_VINYL), 1.15, profile_mode == GLASS_PROFILE_ACRYLIC), 0.15 * aa, inward) * rim_outer_taper;
    // The rim of liquid glass is part of its body (liquid_edge); here it has only what a press lights up.
    let liquid = profile_mode == GLASS_PROFILE_LIQUID;
    let spec_mask = select((0.14 + 0.86 * (key_spec + fill_spec)) * (contour_1px * 0.85 + inner_arc * inner_arc * 0.34), 0.0, liquid);
    var touch_glow = 0.0;
    var rim_touch = 0.0;
    if (OPT_GLASS_PRESS && press_bloom >= 0.005) {
        let ptr_pt = u_glass.pointer_uv * u_glass.viewport_pts;
        let ptr_d = length(in.world_pt - ptr_pt);
        let bloom_r = max(48.0, min(g.bounds.z, g.bounds.w) * 1.15);
        touch_glow = press_bloom * exp(-(ptr_d * ptr_d) / (bloom_r * bloom_r));
        rim_touch = press_bloom * exp(-ptr_d / 64.0) * contour_1px * 0.65;
    }
    // Environment-Tinted Specular Rim: blend surrounding ambient backdrop hue into the 1px Fresnel highlight!
    let env_bg = textureSampleLevel(t_tex0, s_linear, clamp(in.uv, vec2<f32>(0.0), vec2<f32>(1.0)), 3.0).rgb;
    let env_max = max(max(env_bg.r, env_bg.g), max(env_bg.b, 0.15));
    let env_hue = clamp(env_bg / env_max, vec3<f32>(0.65), vec3<f32>(1.0));
    let prism_tint = select(mix(vec3<f32>(0.92, 0.97, 1.04), vec3<f32>(1.04, 0.99, 0.94), contour_1px), vec3<f32>(1.0), zero_disp);
    let spec_tint = mix(prism_tint, vec3<f32>(1.0), key_spec * 0.65) * mix(vec3<f32>(1.0), env_hue, select(0.18, 0.08, profile_mode == GLASS_PROFILE_ACRYLIC));
    var spec_rgb = spec_tint * ((spec_mask * g.rim_intensity * 0.58 + rim_touch) * max(g.edr_specular_gain, 1.0))
                 + vec3<f32>(0.94, 0.97, 1.0) * (touch_glow * 0.24);
    // QuartzCore conic_shading_frag-style dual-lobe angular specular sweep coupled to pointer/gyroscope.
    if (OPT_GLASS_EXTENDED && (g.flags & GLASS_FLAG_CONIC_SPECULAR_BIT) != 0u) {
        let conic_theta = atan2(normal.y, normal.x) - atan2(key_dir.y, key_dir.x);
        let lobe = pow(0.5 + 0.5 * cos(conic_theta * 2.0), 2.6);
        let conic_band = (contour_1px * 0.92 + inner_arc * 0.36) * lobe;
        let conic_hue = select(
            mix(vec3<f32>(0.88, 0.96, 1.08), vec3<f32>(1.08, 0.96, 0.88), 0.5 + 0.5 * sin(conic_theta)),
            vec3<f32>(1.0),
            zero_disp
        );
        spec_rgb += conic_hue * (conic_band * g.rim_intensity * 0.42 * max(g.edr_specular_gain, 1.0));
    }
    // Early-out: skip 7-tap spectral dispersion fetches when inner_arc contribution is invisible (< 0.0005 alpha)
    var fg_refract_rgb = vec3<f32>(0.0);
    var fg_refract_src_a = 0.0;
    if (inner_arc >= 0.06 && !liquid) {
        let uv_min = u_glass.inv_viewport_pts * 2.0;
        let uv_max = vec2<f32>(1.0) - uv_min;
        let fg_off = -normal * (inner_arc * 3.2) * u_glass.inv_viewport_pts;
        let base_fg_uv = in.uv + fg_off;
        if (zero_disp) {
            let fg_g_raw = textureSampleLevel(t_tex0, s_linear, clamp(base_fg_uv, uv_min, uv_max), 0.0);
            fg_refract_rgb = fg_g_raw.rgb / max(fg_g_raw.a, 1e-4);
            fg_refract_src_a = fg_g_raw.a;
        } else {
            // Apple QuartzCore 7-Tap Continuous Spectral Dispersion with rotated aberration axis (~18 deg)
            let aber_rot = vec2<f32>(0.9511, 0.3090);
            let aber_dir = vec2<f32>(
                normal.x * aber_rot.x - normal.y * aber_rot.y,
                normal.x * aber_rot.y + normal.y * aber_rot.x
            );
            let aber_vec = -aber_dir * (inner_arc * 1.25) * u_glass.inv_viewport_pts;
            var acc_rgb = vec3<f32>(0.0);
            var acc_a = 0.0;
            // Positive branch (3 taps: w = 1.0, 2/3, 1/3 -> R*w + G*(1-w))
            for (var i = 0u; i < 3u; i++) {
                let w = 1.0 - f32(i) * (1.0 / 3.0);
                let s = textureSampleLevel(t_tex0, s_linear, clamp(base_fg_uv + aber_vec * w, uv_min, uv_max), 0.0);
                let c = s.rg / max(s.a, 1e-4);
                acc_rgb.r += c.x * w;
                acc_rgb.g += c.y * (1.0 - w);
                acc_a += s.a;
            }
            // Negative branch (4 taps: w = 0.0, 1/3, 2/3, 1.0 -> G*(1-w) + B*w)
            for (var i = 0u; i < 4u; i++) {
                let w = f32(i) * (1.0 / 3.0);
                let s = textureSampleLevel(t_tex0, s_linear, clamp(base_fg_uv - aber_vec * w, uv_min, uv_max), 0.0);
                let c = s.gb / max(s.a, 1e-4);
                acc_rgb.g += c.x * (1.0 - w);
                acc_rgb.b += c.y * w;
                acc_a += s.a;
            }
            fg_refract_rgb = acc_rgb * vec3<f32>(0.5, 1.0 / 3.0, 0.5);
            fg_refract_src_a = acc_a * (1.0 / 7.0);
        }
    }
    // Apple edge_start/edge_end smooth rim attenuation to prevent dirty outer fringe
    let edge_fade = 1.0 - mix(0.36, 0.0, clamp((inward - 0.5) / max(inner_bevel * 0.45, 1.0), 0.0, 1.0));
    let fg_refract_a = inner_arc * inner_arc * (1.0 - contour_1px * 0.5) * 0.14 * cov * edge_fade * fg_refract_src_a;
    let shadow_a = smoothstep(inner_bevel * 1.4, 0.0, inward) * (1.0 - contour_1px * 0.65) * fill_ndl * sqrt(max(fill_ndl, 0.0)) * g.inner_shadow_strength * cov;
    let hairline_a = contour_1px * g.outer_stroke_alpha * (0.45 + 0.55 * fill_ndl) * cov;
    let total_a = clamp(shadow_a + hairline_a + fg_refract_a, 0.0, 0.58);
    let out_rgb = spec_rgb * cov + fg_refract_rgb * fg_refract_a + vec3<f32>(0.42, 0.45, 0.52) * hairline_a;
    if (dot(out_rgb, out_rgb) < 1e-6 && total_a < 0.001 && max(edge.r, edge.a) < 0.001) { discard; }
    return vec4<f32>(out_rgb, total_a) * clip_cov + edge;
}

// @stage jfa
@group(0) @binding(0) var<uniform> u_jfa: JfaUniforms;
@group(0) @binding(1) var<storage, read> s_jfas: array<JfaGlassInstance>;
@group(0) @binding(2) var<storage, read> s_clips: array<ClipRect>;
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(4) var t_tex1: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

// The procedural shapes, each a function of `q`, which runs from -1 to 1 across the glass with y
// down: negative inside, zero on the outline.
fn jfa_shape_value(kind: u32, q: vec2<f32>) -> f32 {
    if (kind == JFA_SHAPE_HEART) {
        // A right-angled tip under two arcs: the exact distance, after Inigo Quilez's sdHeart, with
        // the tip at the origin and y up; centred, and 0.85 of the width across.
        let p = vec2<f32>(abs(q.x), 0.7773 - q.y) * 0.71;
        if (p.x + p.y > 1.0) {
            return length(p - vec2<f32>(0.25, 0.75)) - 0.35355;
        }
        let to_cleft = p - vec2<f32>(0.0, 1.0);
        let to_side = p - vec2<f32>(0.5 * max(p.x + p.y, 0.0));
        return sqrt(min(dot(to_cleft, to_cleft), dot(to_side, to_side))) * sign(p.x - p.y);
    }
    let ap = abs(q);
    let ax = sqrt(ap.x * ap.x + 1e-4);
    let ay = sqrt(ap.y * ap.y + 1e-4);
    return pow(ax, 0.62) + pow(ay, 0.62) - 0.88;
}

// How fast jfa_shape_value changes along each axis of `q`; only its length is used, so the signs
// the star's symmetry drops do not matter.
fn jfa_shape_gradient(kind: u32, q: vec2<f32>) -> vec2<f32> {
    if (kind == JFA_SHAPE_HEART) {
        let e = 0.004;
        return vec2<f32>(
            jfa_shape_value(kind, q + vec2<f32>(e, 0.0)) - jfa_shape_value(kind, q - vec2<f32>(e, 0.0)),
            jfa_shape_value(kind, q + vec2<f32>(0.0, e)) - jfa_shape_value(kind, q - vec2<f32>(0.0, e))
        ) / (2.0 * e);
    }
    let ap = abs(q);
    let ax = sqrt(ap.x * ap.x + 1e-4);
    let ay = sqrt(ap.y * ap.y + 1e-4);
    return vec2<f32>(0.62 * pow(ax, -1.38) * ap.x, 0.62 * pow(ay, -1.38) * ap.y);
}

@fragment
fn jfa_init_fs(@location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    let jg = s_jfas[u_jfa.inst_index];
    // Translation-invariant local shape space: v_uv in [0.25, 0.75] maps to shape [0, 1],
    // leaving 50% border padding for shadows/glows. Moving a JFA widget never invalidates the JFA cache!
    let luv = v_uv * 2.0 - vec2<f32>(0.5);
    var alpha = 0.0;
    if (luv.x >= 0.0 && luv.x <= 1.0 && luv.y >= 0.0 && luv.y <= 1.0) {
        if (jg.shape_kind == JFA_SHAPE_GLYPH_MASK) {
            alpha = textureSampleLevel(t_tex0, s_linear, mix(jg.uv.xy, jg.uv.zw, luv), 0.0).r;
        } else {
            alpha = 1.0 - smoothstep(-0.02, 0.02, jfa_shape_value(jg.shape_kind, luv * 2.0 - vec2<f32>(1.0)));
        }
    }
    let px = v_uv * u_jfa.tex_size;
    return select(vec4<f32>(px.x, px.y, -1.0, -1.0), vec4<f32>(-1.0, -1.0, px.x, px.y), alpha >= 0.5);
}

@fragment
fn jfa_jump_fs(@location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    let px = v_uv * u_jfa.tex_size;
    let max_c = vec2<i32>(i32(u_jfa.tex_size.x) - 1, i32(u_jfa.tex_size.y) - 1);
    let base_c = vec2<i32>(floor(px));
    let step_i = max(1, i32(u_jfa.jump_step + 0.5));
    var best_out = vec2<f32>(-1.0);
    var best_in = vec2<f32>(-1.0);
    var d_out = 1e9;
    var d_in = 1e9;
    for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
            let sc = clamp(base_c + vec2<i32>(dx * step_i, dy * step_i), vec2<i32>(0), max_c);
            let sd = textureLoad(t_tex0, sc, 0);
            if (sd.x >= 0.0) {
                let d = dot(sd.xy - px, sd.xy - px);
                if (d < d_out) { d_out = d; best_out = sd.xy; }
            }
            if (sd.z >= 0.0) {
                let d = dot(sd.zw - px, sd.zw - px);
                if (d < d_in) { d_in = d; best_in = sd.zw; }
            }
        }
    }
    return vec4<f32>(best_out, best_in);
}

fn jfa_sd_texel(ipx: vec2<i32>) -> f32 {
    let c = clamp(ipx, vec2<i32>(0), vec2<i32>(i32(u_jfa.tex_size.x) - 1, i32(u_jfa.tex_size.y) - 1));
    let sd = textureLoad(t_tex0, c, 0);
    let px = vec2<f32>(c) + vec2<f32>(0.5);
    let d_out = select(1e4, length(sd.xy - px), sd.x >= 0.0);
    let d_in  = select(1e4, length(sd.zw - px), sd.z >= 0.0);
    return select(d_in - 0.5, -(d_out - 0.5), d_in <= 0.5);
}

fn jfa_sd(uv: vec2<f32>) -> f32 {
    let f = uv * u_jfa.tex_size - vec2<f32>(0.5);
    let i0 = vec2<i32>(floor(f));
    let fr = f - vec2<f32>(i0);
    return mix(
        mix(jfa_sd_texel(i0), jfa_sd_texel(i0 + vec2<i32>(1, 0)), fr.x),
        mix(jfa_sd_texel(i0 + vec2<i32>(0, 1)), jfa_sd_texel(i0 + vec2<i32>(1, 1)), fr.x),
        fr.y
    );
}

// How much of a pixel at `pt` the chain of clips starting at `clip_id` lets through. Each stage
// that binds s_clips declares this same function, since a stage is compiled on its own.
fn clip_coverage(clip_id: u32, pt: vec2<f32>, aa_half: f32) -> f32 {
    var cov = 1.0;
    var id = clip_id;
    var at = pt;
    for (var depth = 0u; depth < CLIP_CHAIN_MAX && id != 0u; depth++) {
        let cr = s_clips[id];
        if (cr.plane == id) {
            let seen = tilt_point(cr, at);
            at = seen.xy / seen.z;
        } else {
            cov *= clip_rect_coverage(cr, at, aa_half);
            if (cov <= 0.001) { return 0.0; }
        }
        id = cr.parent;
    }
    return cov;
}

struct JfaCompOut {
    @builtin(position) position: vec4<f32>,
    @location(0) uv: vec2<f32>,
};

@vertex
fn jfa_comp_vs(@builtin(vertex_index) vid: u32) -> JfaCompOut {
    let jg = s_jfas[u_jfa.inst_index];
    let pad = vec2<f32>(32.0);
    let bmin = clamp(jg.bounds.xy - pad, vec2<f32>(0.0), u_jfa.viewport_pts);
    let bmax = clamp(jg.bounds.xy + jg.bounds.zw + pad, vec2<f32>(0.0), u_jfa.viewport_pts);
    let pos = mix(bmin, bmax, quad_corner(vid));
    var o: JfaCompOut;
    o.position = pts_to_ndc(pos, u_jfa.inv_viewport_pts);
    o.uv = pos * u_jfa.inv_viewport_pts;
    return o;
}

@fragment
fn jfa_comp_fs(@builtin(position) frag_pos: vec4<f32>, @location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    color_model = u_jfa.color_model;
    let jg = s_jfas[u_jfa.inst_index];
    let luv = (v_uv * u_jfa.viewport_pts - jg.bounds.xy) / max(jg.bounds.zw, vec2<f32>(1.0));
    let jfa_uv = luv * 0.5 + vec2<f32>(0.25);
    let px_to_pts = max(jg.bounds.z, jg.bounds.w) * 2.0 / max(u_jfa.tex_size.x, 1.0);
    var dist = jfa_sd(jfa_uv) * px_to_pts;
    // Subpixel boundary refinement (brim_outline_lph): exact C-infinity smooth silhouette with zero JFA staircasing!
    if (jg.shape_kind != JFA_SHAPE_GLYPH_MASK) {
        let q = luv * 2.0 - vec2<f32>(1.0);
        let f = jfa_shape_value(jg.shape_kind, q);
        let grad_f = jfa_shape_gradient(jg.shape_kind, q) * (2.0 / max(jg.bounds.zw, vec2<f32>(1.0)));
        let exact_d = f / max(length(grad_f), 1e-4);
        let blend_edge = 1.0 - smoothstep(2.0, 5.0, abs(dist));
        dist = mix(dist, exact_d, blend_edge);
    }
    // Isotropic Euclidean AA width BEFORE discard (no L1 fwidth() 1.41x diagonal inflation!)
    let aa = clamp(length(vec2<f32>(dpdx(dist), dpdy(dist))), 0.35, 1.0);
    if (dist > 28.0) { discard; }
    // The glass, its rim and its shadow are all inside the clips it is drawn through.
    let clip_cov = clip_coverage(jg.clip_id, v_uv * u_jfa.viewport_pts, u_jfa.inv_scale * 0.5);
    if (clip_cov <= 0.001) { discard; }
    // Apple sdf_gen_gradients_lph: continuous bilinear sub-texel gradient + soft-regularized normal
    // (eliminates 128x128 integer texel stripes & cusp-axis creases inside star tips!)
    let e1 = u_jfa.inv_tex_size * 2.0;
    let e2 = u_jfa.inv_tex_size * 4.0;
    let gx = (jfa_sd(jfa_uv + vec2<f32>(e1.x, 0.0)) - jfa_sd(jfa_uv - vec2<f32>(e1.x, 0.0))) * 0.45
           + (jfa_sd(jfa_uv + vec2<f32>(e2.x, 0.0)) - jfa_sd(jfa_uv - vec2<f32>(e2.x, 0.0))) * 0.55;
    let gy = (jfa_sd(jfa_uv + vec2<f32>(0.0, e1.y)) - jfa_sd(jfa_uv - vec2<f32>(0.0, e1.y))) * 0.45
           + (jfa_sd(jfa_uv + vec2<f32>(0.0, e2.y)) - jfa_sd(jfa_uv - vec2<f32>(0.0, e2.y))) * 0.55;
    let g_vec = vec2<f32>(gx, gy);
    let normal = g_vec * inverseSqrt(dot(g_vec, g_vec) + 0.16);
    let cov = smoothstep(0.75 * aa, -0.75 * aa, dist);
    var sh_a = 0.0;
    if (dist > -1.0) {
        let sh_ic = vec2<i32>(floor((jfa_uv - vec2<f32>(0.0, 3.0 / max(jg.bounds.w, 1.0))) * u_jfa.tex_size));
        let sh_d = jfa_sd_texel(sh_ic) * px_to_pts;
        sh_a = clamp(gaussian_erfc_poly(sh_d, 9.0) * 0.30, 0.0, 0.35) * (1.0 - cov);
    }
    if (cov <= 0.001) {
        if (sh_a <= 0.002) { discard; }
        return to_layer(vec4<f32>(0.0, 0.0, 0.0, sh_a * clip_cov));
    }
    let uv_min = u_jfa.inv_viewport_pts * 2.0;
    let uv_max = vec2<f32>(1.0) - uv_min;
    let outer_bend = bevel_arc(clamp(-dist / max(jg.bevel_width, 1.0), 0.0, 1.0));
    let refract_uv = -normal * (outer_bend * jg.refract_strength) * u_jfa.inv_viewport_pts;
    let disp = 0.11 * outer_bend;
    let lod = clamp(jg.blur_lod * (1.0 - 0.45 * outer_bend), 0.0, 3.0);
    let raw_bg = vec3<f32>(
        from_layer(textureSampleLevel(t_tex1, s_linear, clamp(v_uv + refract_uv * (1.0 + disp), uv_min, uv_max), lod)).r,
        from_layer(textureSampleLevel(t_tex1, s_linear, clamp(v_uv + refract_uv, uv_min, uv_max), lod)).g,
        from_layer(textureSampleLevel(t_tex1, s_linear, clamp(v_uv + refract_uv * (1.0 - disp), uv_min, uv_max), lod)).b
    );
    var col = mix(apply_vibrancy_matrix(raw_bg, jg.saturation, jg.vibrancy_lift), jg.tint.rgb, jg.tint.a);
    let key_dir = safe_normalize(vec2<f32>(-0.46, -0.89) + (u_jfa.pointer_uv - vec2<f32>(0.5)) * 0.75, vec2<f32>(-0.46, -0.89));
    let key_ndl = clamp(dot(normal, key_dir), 0.0, 1.0);
    let fill_ndl = clamp(dot(normal, -key_dir), 0.0, 1.0);
    let inward = max(-dist, 0.0);
    let inner_arc = bevel_arc(clamp(inward / max(jg.bevel_width * 0.35, 1.0), 0.0, 1.0));
    let brim_taper = smoothstep(0.0, 0.85 * aa, inward);
    let brim_sharp = smoothstep(1.5, 0.15 * aa, inward) * brim_taper;
    let brim_glow  = smoothstep(4.5, 0.0, inward) * 0.35;
    let spec = (0.18 + 0.82 * (key_ndl * sqrt(max(key_ndl, 0.0)) + fill_ndl * fill_ndl * 0.45))
             * (brim_sharp * 0.92 + brim_glow + inner_arc * inner_arc * 0.38);
    col += vec3<f32>(1.0) * (spec * jg.rim_intensity * 0.65 * max(jg.edr_specular_gain, 1.0));
    col = preserve_hue_clamp(col, 2.4) + tpdf_ign_dither(frag_pos.xy);
    return to_layer(vec4<f32>(col * cov, clamp(cov + sh_a, 0.0, 1.0)) * clip_cov);
}

// @stage group
@group(0) @binding(0) var<uniform> u_group: GroupParams;
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(4) var t_tex1: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

// The picture of a group, texel on texel of what it is put on, or smaller for a large blur. It is premultiplied.
// Out of focus, each texel within three standard deviations (`blur` is two) counts as a normal distribution
// says; one tap between two by two of them reads all four. A distribution wider than the planner leaves to
// this has its taps further apart, over a picture that is smooth by then.
fn group_picture(v_uv: vec2<f32>) -> vec4<f32> {
    if (u_group.blur < 0.5) {
        return textureSampleLevel(t_tex0, s_linear, v_uv, 0.0);
    }
    let size = vec2<f32>(textureDimensions(t_tex0));
    let deviation = 0.5 * u_group.blur;
    let stride = max(1.0, deviation / 3.0);
    let fall = -0.5 / (deviation * deviation);
    let pairs = i32(ceil((3.0 * deviation / stride - 1.0) * 0.5));
    let at = v_uv * size;
    let base = floor(at - 0.5) + 0.5;
    var sum = vec4<f32>(0.0);
    var weights = 0.0;
    for (var j = -pairs; j <= pairs; j++) {
        for (var i = -pairs; i <= pairs; i++) {
            let first = base + 2.0 * stride * vec2<f32>(f32(i), f32(j)) - 0.5 * (stride - 1.0);
            let off = first - at;
            let w0 = exp(fall * off * off);
            let w1 = exp(fall * (off + 1.0) * (off + 1.0));
            let both = w0 + w1;
            let weight = both.x * both.y;
            sum += textureSampleLevel(t_tex0, s_linear, (first + w1 / both) / size, 0.0) * weight;
            weights += weight;
        }
    }
    return sum / weights;
}

// A premultiplied color from what a layer holds to the values that a display is sent, and back.
fn layer_to_display(c: vec4<f32>) -> vec4<f32> {
    if (color_model == COLOR_MODEL_DISPLAY) { return c; }
    let a = max(c.a, 1e-4);
    return vec4<f32>(srgb_encode(c.rgb / a) * a, c.a);
}

fn display_to_layer(c: vec4<f32>) -> vec4<f32> {
    if (color_model == COLOR_MODEL_DISPLAY) { return c; }
    let a = max(c.a, 1e-4);
    return vec4<f32>(srgb_decode(c.rgb / a) * a, c.a);
}

// The picture as it is put on what is beneath: recolored, then faded.
fn group_color(v_uv: vec2<f32>) -> vec4<f32> {
    let c = group_picture(v_uv);
    if (u_group.recolors == 0u) { return c * u_group.opacity; }
    let shown = layer_to_display(c);
    let plain = vec4<f32>(shown.rgb / max(shown.a, 1e-4), shown.a);
    let m = u_group.recolor;
    let turned = clamp(m[0] * plain.r + m[1] * plain.g + m[2] * plain.b + m[3] * plain.a + m[4], vec4<f32>(0.0), vec4<f32>(1.0));
    return display_to_layer(vec4<f32>(turned.rgb * turned.a, turned.a)) * u_group.opacity;
}

@fragment
fn group_fs(@location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    color_model = u_group.color_model;
    return group_color(v_uv);
}

fn blend_lum(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.3, 0.59, 0.11)); }

fn blend_sat(c: vec3<f32>) -> f32 { return max(max(c.r, c.g), c.b) - min(min(c.r, c.g), c.b); }

fn blend_set_lum(c: vec3<f32>, lum: f32) -> vec3<f32> {
    let moved = c + (lum - blend_lum(c));
    let low = min(min(moved.r, moved.g), moved.b);
    let high = max(max(moved.r, moved.g), moved.b);
    var out = moved;
    if (low < 0.0) { out = lum + (out - lum) * (lum / max(lum - low, 1e-5)); }
    if (high > 1.0) { out = lum + (out - lum) * ((1.0 - lum) / max(high - lum, 1e-5)); }
    return out;
}

fn blend_set_sat(c: vec3<f32>, sat: f32) -> vec3<f32> {
    let low = min(min(c.r, c.g), c.b);
    let range = blend_sat(c);
    if (range <= 0.0) { return vec3<f32>(0.0); }
    return (c - low) * (sat / range);
}

// What color `s` makes of an opaque `d` beneath it, both plain colors: the separable and the other
// formulas of compositing (W3C Compositing and Blending, 10).
fn blend_colors(mode: u32, d: vec3<f32>, s: vec3<f32>) -> vec3<f32> {
    let one = vec3<f32>(1.0);
    switch (mode) {
        case BLEND_MODE_MULTIPLY: { return d * s; }
        case BLEND_MODE_SCREEN: { return d + s - d * s; }
        case BLEND_MODE_OVERLAY: { return select(one - 2.0 * (one - d) * (one - s), 2.0 * d * s, d <= vec3<f32>(0.5)); }
        case BLEND_MODE_HARD_LIGHT: { return select(one - 2.0 * (one - d) * (one - s), 2.0 * d * s, s <= vec3<f32>(0.5)); }
        case BLEND_MODE_DARKEN: { return min(d, s); }
        case BLEND_MODE_LIGHTEN: { return max(d, s); }
        case BLEND_MODE_COLOR_DODGE: {
            return select(min(one, d / max(one - s, vec3<f32>(1e-5))), vec3<f32>(0.0), d <= vec3<f32>(0.0));
        }
        case BLEND_MODE_COLOR_BURN: {
            return select(one - min(one, (one - d) / max(s, vec3<f32>(1e-5))), one, d >= one);
        }
        case BLEND_MODE_SOFT_LIGHT: {
            let steep = select(sqrt(max(d, vec3<f32>(0.0))), ((16.0 * d - 12.0) * d + 4.0) * d, d <= vec3<f32>(0.25));
            return select(d + (2.0 * s - one) * (steep - d), d - (one - 2.0 * s) * d * (one - d), s <= vec3<f32>(0.5));
        }
        case BLEND_MODE_DIFFERENCE: { return abs(d - s); }
        case BLEND_MODE_EXCLUSION: { return d + s - 2.0 * d * s; }
        case BLEND_MODE_HUE: { return blend_set_lum(blend_set_sat(s, blend_sat(d)), blend_lum(d)); }
        case BLEND_MODE_SATURATION: { return blend_set_lum(blend_set_sat(d, blend_sat(s)), blend_lum(d)); }
        case BLEND_MODE_COLOR: { return blend_set_lum(s, blend_lum(d)); }
        case BLEND_MODE_LUMINOSITY: { return blend_set_lum(d, blend_lum(s)); }
        default: { return s; }
    }
}

// Premultiplied `s` put on premultiplied `d`.
fn blend_onto(mode: u32, d: vec4<f32>, s: vec4<f32>) -> vec4<f32> {
    switch (mode) {
        case BLEND_MODE_NORMAL: { return s + d * (1.0 - s.a); }
        case BLEND_MODE_SOURCE_ATOP: { return vec4<f32>(s.rgb * d.a + d.rgb * (1.0 - s.a), d.a); }
        case BLEND_MODE_DESTINATION_OVER: { return d + s * (1.0 - d.a); }
        case BLEND_MODE_DESTINATION_OUT: { return d * (1.0 - s.a); }
        case BLEND_MODE_DESTINATION_IN: { return d * s.a; }
        case BLEND_MODE_PLUS_LIGHTER: { return min(d + s, vec4<f32>(1.0)); }
        case BLEND_MODE_PLUS_DARKER: {
            let a = min(d.a + s.a, 1.0);
            return vec4<f32>(max(vec3<f32>(a) - (vec3<f32>(d.a) - d.rgb) - (vec3<f32>(s.a) - s.rgb), vec3<f32>(0.0)), a);
        }
        default: {
            let both = blend_colors(mode, d.rgb / max(d.a, 1e-4), s.rgb / max(s.a, 1e-4));
            return vec4<f32>(s.rgb * (1.0 - d.a) + d.rgb * (1.0 - s.a) + both * (s.a * d.a), s.a + d.a - s.a * d.a);
        }
    }
}

// A group with a blend mode, in place of what is in the target; `t_tex1` is a copy of that.
@fragment
fn group_blend_fs(@location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    color_model = u_group.color_model;
    let under = textureSampleLevel(t_tex1, s_linear, v_uv, 0.0);
    let over = group_color(v_uv);
    return display_to_layer(blend_onto(u_group.blend, layer_to_display(under), layer_to_display(over)));
}

// @stage present
@group(0) @binding(3) var t_tex0: texture_2d<f32>;
@group(0) @binding(5) var s_linear: sampler;

@fragment
fn present_sdr_fs(@builtin(position) frag_pos: vec4<f32>, @location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    let c = max(textureSample(t_tex0, s_linear, v_uv).rgb, vec3<f32>(0.0));
    let knee = vec3<f32>(0.88);
    let over = max(c - knee, vec3<f32>(0.0));
    let mapped = select(c, knee + (over / (vec3<f32>(1.0) + over * 2.2)) * 0.24, c > knee);
    let srgb = srgb_encode(mapped) + tpdf_ign_dither(frag_pos.xy);
    return vec4<f32>(clamp(srgb, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}

@fragment
fn present_edr_fs(@location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    // QuartzCore color_edr / p3_clamp-style hue-preserving EDR soft knee (keeps wide-gamut negatives intact).
    let raw = max(textureSample(t_tex0, s_linear, v_uv).rgb, vec3<f32>(-0.75));
    let peak = max(max(raw.r, raw.g), raw.b);
    let knee = 2.8;
    let ceiling = 4.0;
    if (peak > knee) {
        let excess = peak - knee;
        let compressed = knee + (ceiling - knee) * (excess / (excess + (ceiling - knee)));
        let scale = compressed / max(peak, 1e-5);
        return vec4<f32>(raw * scale, 1.0);
    }
    return vec4<f32>(raw, 1.0);
}

// A scene of the Display model already holds what a Display P3 surface is sent.
@fragment
fn present_display_p3_fs(@builtin(position) frag_pos: vec4<f32>, @location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    let c = textureSample(t_tex0, s_linear, v_uv).rgb + tpdf_ign_dither(frag_pos.xy);
    return vec4<f32>(clamp(c, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}

fn display_p3_to_srgb(light: vec3<f32>) -> vec3<f32> {
    return vec3<f32>(
        dot(light, vec3<f32>(1.2249401763, -0.2249401763, 0.0)),
        dot(light, vec3<f32>(-0.0420569547, 1.0420569547, 0.0)),
        dot(light, vec3<f32>(-0.0196375546, -0.0786360456, 1.0982736001))
    );
}

// The same for a surface that takes sRGB: what lies outside of it goes to its edge.
@fragment
fn present_display_srgb_fs(@builtin(position) frag_pos: vec4<f32>, @location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    let c = srgb_encode(display_p3_to_srgb(srgb_decode(textureSample(t_tex0, s_linear, v_uv).rgb))) + tpdf_ign_dither(frag_pos.xy);
    return vec4<f32>(clamp(c, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}

// The same for a surface of extended linear sRGB, which has room for all of it.
@fragment
fn present_display_edr_fs(@location(0) v_uv: vec2<f32>) -> @location(0) vec4<f32> {
    return vec4<f32>(display_p3_to_srgb(srgb_decode(textureSample(t_tex0, s_linear, v_uv).rgb)), 1.0);
}
