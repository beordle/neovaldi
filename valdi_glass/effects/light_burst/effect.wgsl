const TAU: f32 = 6.2831853;

// 0 to 1, the same for a whole number on every GPU.
fn grain(cell: vec2<f32>, salt: u32) -> f32 {
    let at = vec2<u32>(vec2<i32>(cell));
    var h = at.x * 0x9E3779B1u + at.y * 0x85EBCA77u + salt * 0xC2B2AE3Du;
    h = (h ^ (h >> 15u)) * 0x2C1B3C6Du;
    h = (h ^ (h >> 12u)) * 0x297A2D39u;
    return f32((h ^ (h >> 15u)) >> 8u) / 16777215.0;
}

// Rays about the middle: `count` of them, whole, so that they meet where the turn closes.
fn rays(turn: f32, count: f32, salt: u32) -> f32 {
    let at = fract(turn) * count;
    let which = floor(at);
    let f = abs(fract(at) - 0.5) * 2.0;
    let wide = 0.35 + 0.6 * grain(vec2<f32>(which, 0.0), salt);
    return (0.35 + 0.65 * grain(vec2<f32>(which, 1.0), salt)) * smoothstep(wide, wide * 0.25, f);
}

// Sparks: one to a cell of a sheet that rises, each with a sway and a flicker of its own.
fn sparks(off: vec2<f32>, time: f32) -> f32 {
    var light = 0.0;
    for (var i = 0; i < 3; i++) {
        let salt = u32(i) * 5u + 3u;
        let scale = 5.0 + f32(i) * 2.5;
        let p = off * scale + vec2<f32>(f32(i) * 3.7, time * (0.55 + 0.25 * f32(i)));
        let cell = floor(p);
        let phase = grain(cell, salt) * TAU;
        let middle = vec2<f32>(0.5 + 0.28 * sin(phase + time * 1.3), 0.5 + 0.28 * cos(phase * 1.7));
        let d = abs(p - cell - middle) / (0.08 + 0.18 * grain(cell, salt + 1u));
        let shape = max(0.0, 1.0 - sqrt(d.x) - sqrt(d.y)) * 2.0 + 0.35 * max(0.0, 1.0 - length(d));
        light += shape * (0.5 + 0.5 * sin(time * 4.0 + phase * 3.0)) * step(0.45, grain(cell, salt + 2u));
    }
    return light;
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let off = (in.uv - vec2<f32>(0.5)) * in.size / min(in.size.x, in.size.y);
    let far = length(off);
    let turn = atan2(off.y, off.x) / TAU + 0.5;
    // Gone before the edge of the box is reached, so that the box is never seen.
    let edge = 1.0 - smoothstep(0.5, 1.0, length(in.uv - vec2<f32>(0.5)) * 2.0);

    // The ring sets out fast and thins as it widens; what it leaves behind glows.
    let reach = 1.0 - pow(1.0 - p.burst, 3.0);
    let going = (1.0 - p.burst) * smoothstep(0.0, 0.04, p.burst);
    let wave = (far - reach * 0.75) / (0.02 + 0.10 * reach);
    let ring = exp(-wave * wave) * going * 1.1;
    let flash = exp(-far * far * 16.0) * going * going * 1.5;
    let streaks = rays(turn * 1.0 + 0.13, 46.0, 9u) * exp(-abs(far - reach * 0.6) * 9.0) * going;

    let beams = rays(turn + in.time * 0.016, 15.0, 1u) + 0.7 * rays(1.0 - turn + in.time * 0.011, 23.0, 2u);
    let halo = exp(-far * far * 9.0);
    let glow = p.rays * (beams * exp(-far * 2.7) * 0.75 + halo * 0.8);
    let dots = p.sparks * sparks(off, in.time) * smoothstep(0.75, 0.2, far) * 1.5;

    let core = glow + flash + dots;
    let light = (p.color.rgb * core + mix(p.color.rgb, p.color2.rgb, 0.7) * (ring + streaks + p.rays * beams * far * 0.35 * exp(-far * 2.0))
        + vec3<f32>(0.6) * (flash + dots * 0.7)) * edge;
    // Light is laid over what is there: the stronger, the less of that is seen.
    let alpha = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    return vec4<f32>(light / max(alpha, 1e-4), alpha);
}
