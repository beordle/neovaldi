// Adapted from PerlinDissolve of GL Transitions by Rich Harris, https://github.com/gl-transitions/gl-transitions
// (transitions/PerlinDissolve.glsl), MIT License; see LICENSE here.
// Changed: translated from GLSL to WGSL; noise of its own, in two octaves, that is as coarse across
// as down; the glowing edge; exact at both ends; clear images.

// 0 to 1, the same for a whole number on every GPU, which `fract(sin(x))` is not.
fn grain(cell: vec2<f32>) -> f32 {
    let at = vec2<u32>(vec2<i32>(cell));
    var h = at.x * 0x9E3779B1u + at.y * 0x85EBCA77u;
    h = (h ^ (h >> 15u)) * 0x2C1B3C6Du;
    h = (h ^ (h >> 12u)) * 0x297A2D39u;
    return f32((h ^ (h >> 15u)) >> 8u) / 16777215.0;
}

fn noise(at: vec2<f32>) -> f32 {
    let cell = floor(at);
    let f = at - cell;
    let s = f * f * (3.0 - 2.0 * f);
    let above = mix(grain(cell), grain(cell + vec2<f32>(1.0, 0.0)), s.x);
    let below = mix(grain(cell + vec2<f32>(0.0, 1.0)), grain(cell + vec2<f32>(1.0, 1.0)), s.x);
    return mix(above, below, s.y);
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let old = image(in.uv);
    let new_one = image2(in.uv);

    let at = in.uv * in.size / min(in.size.x, in.size.y) * p.patches;
    let n = 0.7 * noise(at) + 0.3 * noise(at * 2.7 + vec2<f32>(19.0, 7.0));

    // What is below the line has gone. The glow runs ahead of it, so the line starts and ends
    // where neither the soft edge nor the glow is in the picture.
    let soft = max(p.softness, 0.005);
    let reach = 0.12 * p.glow;
    let line = mix(-soft - reach, 1.0 + soft, p.progress);
    let left = smoothstep(line - soft, line + soft, n);
    let heat = p.glow * left * (1.0 - smoothstep(line, line + soft + reach, n)) * old.a;

    let alpha = mix(new_one.a, old.a, left);
    let light = mix(new_one.rgb * new_one.a, old.rgb * old.a, left) + p.glowColor.rgb * heat * 1.5;
    return vec4<f32>(light / max(alpha, 1e-4), alpha);
}
