// What a holographic foil throws back to the eye.
//
// `in.way` is where the light comes from and goes to, by how the foil is tilted: a mirror shines
// where its x and y are 0. Grooves `d` apart, across the direction g, send the wavelength
// (d / m) * dot(way, g) to the eye, for each whole m: the grating equation, d (sin i + sin o) = m l.

// What is pressed into it, by `pattern`; FOIL_PATTERNS of glass_kit/src/GlassFoilPattern.ts names them.
const FOIL_PATTERN_RAINBOW: u32 = 0u;
const FOIL_PATTERN_CLOUD: u32 = 1u;
const FOIL_PATTERN_SHATTER: u32 = 2u;
const FOIL_PATTERN_GLITTER: u32 = 3u;
const FOIL_PATTERN_RINGS: u32 = 4u;
const FOIL_PATTERN_PRISM: u32 = 5u;
const FOIL_PATTERN_FILM: u32 = 6u;
const FOIL_PATTERN_BRUSHED: u32 = 7u;
const FOIL_GROOVES: f32 = 1150.0; // nm from one to the next

fn foil_hash(p: vec2<f32>) -> vec3<f32> {
    var q = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yxz + 33.33);
    return fract((q.xxy + q.yzz) * q.zyx);
}
fn foil_noise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let u = f * f * (3.0 - 2.0 * f);
    let top = mix(foil_hash(i).x, foil_hash(i + vec2<f32>(1.0, 0.0)).x, u.x);
    let bottom = mix(foil_hash(i + vec2<f32>(0.0, 1.0)).x, foil_hash(i + vec2<f32>(1.0, 1.0)).x, u.x);
    return mix(top, bottom, u.y);
}
fn foil_smoke(p: vec2<f32>) -> f32 {
    return foil_noise(p) * 0.55 + foil_noise(p * 2.03 + 11.7) * 0.29 + foil_noise(p * 4.1 + 5.3) * 0.16;
}

// The colour of light of wavelength `nm`, black outside what is seen.
fn foil_spectrum(nm: f32) -> vec3<f32> {
    let from_peak = (vec3<f32>(nm) - vec3<f32>(612.0, 541.0, 455.0)) / vec3<f32>(44.0, 40.0, 30.0);
    let violet = (nm - 415.0) / 22.0;
    return exp(-0.5 * from_peak * from_peak) + vec3<f32>(0.22, 0.0, 0.2) * exp(-0.5 * violet * violet);
}

// What grooves across `angle` send to the eye. `loose` is how far off the plane across them light
// is still scattered: a narrow streak for a disc, a wide one for a foil that was pressed softly.
fn foil_grating(way: vec2<f32>, angle: f32, spacing: f32, loose: f32) -> vec3<f32> {
    let across = vec2<f32>(cos(angle), sin(angle));
    let path = abs(dot(way, across)) * spacing;
    let off = dot(way, vec2<f32>(-across.y, across.x)) / loose;
    let light = foil_spectrum(path) + foil_spectrum(path * 0.5) * 0.62 + foil_spectrum(path / 3.0) * 0.4;
    return light * exp(-off * off);
}

fn foil_light(pattern: u32, way: vec3<f32>, p: vec2<f32>, hs: vec2<f32>, grain: f32, seed: f32) -> vec3<f32> {
    let slope = way.xy / max(way.z, 0.2);
    // The clear coat over it is a mirror, not quite even.
    let coat = vec3<f32>(0.3 * exp(-dot(slope, slope) * 22.0));
    let shift = vec2<f32>(seed * 17.31, seed * 9.73);
    if (pattern == FOIL_PATTERN_RAINBOW) {
        return coat + foil_grating(way.xy, 1.15, FOIL_GROOVES, 0.7) * 0.85;
    }
    if (pattern == FOIL_PATTERN_CLOUD) {
        let q = p / grain + shift;
        let bent = vec2<f32>(foil_smoke(q), foil_smoke(q + 19.1));
        let smoke = foil_smoke(q + bent * 1.6);
        let light = foil_grating(way.xy, 0.5 + bent.x * 2.2, FOIL_GROOVES * (0.8 + 1.1 * bent.y), 0.9);
        // Where the smoke is thin the foil is all but bare.
        return coat + light * (0.1 + 1.15 * smoothstep(0.34, 0.7, smoke));
    }
    if (pattern == FOIL_PATTERN_SHATTER) {
        let q = p / grain + shift;
        let cell = floor(q);
        var nearest = 9.0;
        var second = 9.0;
        var id = vec2<f32>(0.0);
        for (var y = 0; y < 3; y++) {
            for (var x = 0; x < 3; x++) {
                let c = cell + vec2<f32>(f32(x), f32(y)) - 1.0;
                let away = c + foil_hash(c).xy - q;
                let far = dot(away, away);
                if (far < nearest) { second = nearest; nearest = far; id = c; } else { second = min(second, far); }
            }
        }
        let own = foil_hash(id + 71.0);
        let leaning = way.xy + (own.xy - 0.5) * 0.5;
        let crack = 1.0 - smoothstep(0.0, 0.07, sqrt(second) - sqrt(nearest));
        return coat + foil_grating(leaning, own.z * 6.2832, FOIL_GROOVES, 0.6) * (0.35 + 0.8 * own.x) + vec3<f32>(crack * 0.22 * exp(-dot(slope, slope) * 2.0));
    }
    if (pattern == FOIL_PATTERN_GLITTER) {
        let q = p / grain + shift;
        let own = foil_hash(floor(q));
        let size = 0.16 + 0.24 * own.z * own.z;
        let within = length(fract(q) - 0.5 - (own.yx - 0.5) * (1.0 - 2.0 * size));
        // A flake shines when it lies so that it is a mirror from the lamp to the eye.
        let off = slope - (own.xy - 0.5) * 1.9;
        let glint = exp(-dot(off, off) * 14.0) * (1.0 - smoothstep(size * 0.55, size, within));
        let tone = foil_spectrum(430.0 + 210.0 * own.z) + 0.35;
        return coat + tone * glint * 3.2 + foil_grating(way.xy, 0.9, FOIL_GROOVES, 0.8) * 0.2;
    }
    if (pattern == FOIL_PATTERN_RINGS) {
        let q = p + vec2<f32>(0.0, hs.y * 0.12);
        return coat + foil_grating(way.xy, atan2(q.y, q.x), FOIL_GROOVES * 1.25, 0.2) * 1.25;
    }
    if (pattern == FOIL_PATTERN_PRISM) {
        // Four faces to a pyramid, on a lattice that stands on its corner.
        let q = vec2<f32>(p.x + p.y, p.x - p.y) / (grain * 1.41421);
        let f = fract(q) - 0.5;
        let along_x = abs(f.x) > abs(f.y);
        let face = select(vec2<f32>(0.0, sign(f.y)), vec2<f32>(sign(f.x), 0.0), along_x);
        let lean = vec2<f32>(face.x + face.y, face.x - face.y) * 0.17;
        let edge = smoothstep(0.0, 0.05, min(0.5 - max(abs(f.x), abs(f.y)), abs(abs(f.x) - abs(f.y))));
        return coat + foil_grating(way.xy + lean, select(0.35, 1.92, along_x), FOIL_GROOVES, 0.75) * (0.35 + 0.65 * edge);
    }
    if (pattern == FOIL_PATTERN_FILM) {
        // Light thrown back by the top of the film and by its bottom meets out of step, by twice
        // its thickness times its index (1.4) and the cosine of the angle inside.
        let q = p / grain + shift;
        let bent = vec2<f32>(foil_smoke(q), foil_smoke(q + 7.7));
        let thickness = 180.0 + 620.0 * foil_smoke(q * 0.7 + bent * 1.8);
        let slant = 1.0 - way.z * way.z / max(dot(way, way), 0.0001);
        let path = 2.8 * thickness * sqrt(max(1.0 - slant / 1.96, 0.0)) * (1.0 + 0.8 * length(way.xy));
        let step = vec3<f32>(path) / vec3<f32>(612.0, 541.0, 455.0);
        let thrown = 0.5 - 0.5 * cos(6.2832 * step);
        return coat + thrown * thrown * (0.2 + 0.75 * smoothstep(0.3, 0.7, bent.y));
    }
    // Brushed: each hair is a mirror along itself, and none across.
    let hair = foil_noise(vec2<f32>(p.x / (grain * 9.0) + seed, p.y / 0.8)) - 0.5 + (foil_noise(vec2<f32>(p.x / (grain * 30.0), p.y / 2.6 + seed)) - 0.5) * 0.7;
    let off = slope.x + slope.y * 0.35 + hair * 0.34;
    return coat + vec3<f32>(1.15 * exp(-off * off * 16.0) + 0.16);
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let at = (in.uv - vec2<f32>(0.5)) * in.size;
    let light = foil_light(u32(p.pattern + 0.5), in.way, at, in.size * 0.5, max(p.grain, 1.0), p.seed) * p.tint.rgb * p.tint.a;
    let bright = max(light.r, max(light.g, light.b));
    // It hides a part of the print under it where it shines, or the print would burn out; the rest
    // of its light is added, which is a colour brighter than its alpha.
    let hides = clamp(bright * 0.5, 0.004, 0.8);
    return vec4<f32>(light / (1.0 + 0.45 * bright) / hides, hides * p.strength);
}
