// A pack of printed film, sealed at the top and the bottom and blown up in between. What is printed
// on it is flat; that it is a pack is all in how its face leans, and how the lamp then shines on it.

fn film_hash(p: vec2<f32>) -> f32 {
    var q = fract(vec3<f32>(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
fn film_noise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(film_hash(i), film_hash(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(film_hash(i + vec2<f32>(0.0, 1.0)), film_hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

// How high the film is at `uv`, in widths of the pack.
fn film_height(uv: vec2<f32>, crimp: f32, seed: f32, tall: f32) -> f32 {
    let body = clamp((uv.y - crimp) / (1.0 - 2.0 * crimp), 0.0, 1.0);
    let x = uv.x * 2.0 - 1.0;
    let y = body * 2.0 - 1.0;
    let belly = pow(max((1.0 - pow(abs(x), 3.4)) * (1.0 - pow(abs(y), 5.0)), 0.0), 0.6);
    // Folds run from the seals into the belly, and die out there.
    let gathered = exp(-(1.0 - abs(y)) * 5.0) * step(0.001, 1.0 - abs(y));
    let folds = (film_noise(vec2<f32>(uv.x * 13.0 + x * y * 2.0, y * 1.3 + seed)) - 0.5) * gathered;
    // And a few long, shallow ones over the whole of it.
    let q = vec2<f32>(uv.x * 2.6 + uv.y * tall * 1.1, uv.y * tall * 1.7 - uv.x) + seed * 3.7;
    let dents = (film_noise(q) - 0.5) * 0.7 + (film_noise(q * 2.3 + 5.0) - 0.5) * 0.25;
    return belly * (0.15 + 0.035 * dents) + folds * 0.035;
}

fn film_print(kind: u32, at: vec2<f32>, soft: f32) -> f32 {
    if (kind == 0u) { // dots
        let q = fract(vec2<f32>(at.x + at.y, at.x - at.y) * 4.2) - 0.5;
        return 1.0 - smoothstep(0.2 - soft * 6.0, 0.2 + soft * 6.0, length(q));
    }
    if (kind == 1u) { // stripes
        let q = abs(fract((at.x + at.y * 0.55) * 3.4) - 0.5);
        return 1.0 - smoothstep(0.2 - soft * 4.0, 0.2 + soft * 4.0, q);
    }
    if (kind == 2u) { // rays from the middle
        let q = abs(fract(atan2(at.y + 0.06, at.x) * 14.0 / 6.28318 + 0.25) - 0.5);
        return (1.0 - smoothstep(0.22, 0.28, q)) * smoothstep(0.05, 0.3, length(at));
    }
    // waves
    let q = abs(fract(at.y * 4.4 + sin(at.x * 11.0) * 0.12) - 0.5);
    return 1.0 - smoothstep(0.17 - soft * 5.0, 0.17 + soft * 5.0, q);
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let tall = in.size.y / in.size.x;
    let soft = 1.5 * in.pixel.x;
    let edge = min(in.uv.y, 1.0 - in.uv.y);
    let sealed = 1.0 - smoothstep(p.crimp - in.pixel.y, p.crimp + in.pixel.y, edge);

    // Its outline: pinked ends, and sides drawn in a little where it is blown up.
    let tooth = abs(fract(in.uv.x * 26.0) - 0.5) * 0.03 / tall;
    let drawn_in = 0.012 * (1.0 - pow(abs(in.uv.y * 2.0 - 1.0), 4.0));
    let side = min(in.uv.x, 1.0 - in.uv.x) - drawn_in;
    var alpha = smoothstep(0.0, soft, side) * smoothstep(0.0, 1.5 * in.pixel.y, edge - tooth);

    // Torn from the left, a little below the seal.
    let rip = p.crimp * 1.5 + (film_noise(vec2<f32>(in.uv.x * 16.0, p.seed)) - 0.5) * 0.022 + (film_noise(vec2<f32>(in.uv.x * 60.0, p.seed)) - 0.5) * 0.008;
    let gone = step(0.001, p.torn) * step(in.uv.x, p.torn * 1.02);
    alpha *= mix(1.0, smoothstep(0.0, 1.5 * in.pixel.y, in.uv.y - rip), gone);
    let white_edge = gone * (1.0 - smoothstep(0.004, 0.011, in.uv.y - rip));

    let e = 0.006;
    let here = film_height(in.uv, p.crimp, p.seed, tall);
    let right = film_height(in.uv + vec2<f32>(e, 0.0), p.crimp, p.seed, tall);
    let down = film_height(in.uv + vec2<f32>(0.0, e / tall), p.crimp, p.seed, tall);
    var lean = vec2<f32>(here - right, here - down) / e;
    // The seal is pressed into ridges.
    lean = mix(lean, vec2<f32>(sin(in.uv.x * 6.28318 * 34.0) * 0.55, 0.0), sealed);
    let face = normalize(vec3<f32>(lean, 1.0));
    let half_way = normalize(in.way);
    let across = max(dot(face, half_way), 0.0);

    let at = vec2<f32>(in.uv.x - 0.5, (in.uv.y - 0.5) * tall);
    var ink = mix(p.color.rgb, p.colorEnd.rgb, smoothstep(0.1, 0.95, in.uv.y));
    let printed = film_print(u32(p.print + 0.5), at, soft) * p.accent.a * (1.0 - sealed);
    ink = mix(ink, p.accent.rgb, printed);
    ink = mix(ink, p.accent.rgb, sealed * 0.75);

    // Film shines in long streaks: sharp ones on wide soft ones, a little off white where it is thin.
    let off = face.xy - half_way.xy;
    let streak = exp(-dot(off * vec2<f32>(1.0, 0.55), off * vec2<f32>(1.0, 0.55)) * 60.0);
    let tone = vec3<f32>(0.5) + 0.5 * cos(vec3<f32>(0.0, 2.1, 4.2) + (off.x * 2.0 + off.y + here * 9.0) * 5.0);
    var color = ink * (0.3 + 0.82 * across * across * across);
    // The film splits what it throws back a little, the more the further from the middle of a streak.
    let split = mix(vec3<f32>(1.0), 0.35 + 1.1 * tone, 0.35 + 0.65 * (1.0 - streak));
    color += (vec3<f32>(0.5) * smoothstep(0.45, 0.8, streak) + vec3<f32>(0.42) * streak * streak + vec3<f32>(0.1) * streak) * split;
    // Flakes in the printed ink: each shines only when it lies as a mirror from the lamp to the eye.
    let cell = floor(at * 74.0);
    let lie = vec2<f32>(film_hash(cell), film_hash(cell + 41.0)) - 0.5;
    let miss = off - lie * 1.1;
    let flake = 1.0 - smoothstep(0.2, 0.42, length(fract(at * 74.0) - 0.5));
    color += tone * flake * exp(-dot(miss, miss) * 90.0) * printed * 1.5;
    color = mix(color, vec3<f32>(0.9), white_edge * 0.85);
    return vec4<f32>(color, alpha);
}
