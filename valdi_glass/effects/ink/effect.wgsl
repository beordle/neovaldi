// Lengths are in points. A stroke is a run of short pieces, each as wide as the pen was pressed there.

fn ink_hash(at: vec2<f32>) -> f32 {
    var v = fract(vec3<f32>(at.xyx) * 0.1031);
    v += dot(v, v.yzx + 33.33);
    return fract((v.x + v.y) * v.z);
}
fn ink_noise(at: vec2<f32>) -> f32 {
    let cell = floor(at);
    let f = fract(at);
    let s = f * f * (3.0 - 2.0 * f);
    return mix(mix(ink_hash(cell), ink_hash(cell + vec2<f32>(1.0, 0.0)), s.x), mix(ink_hash(cell + vec2<f32>(0.0, 1.0)), ink_hash(cell + vec2<f32>(1.0, 1.0)), s.x), s.y);
}

// Where the pen is after `t` of the stroke, 0 to 1 over the effect, and in z how hard it presses.
fn pen_at(t: f32, stroke: u32) -> vec3<f32> {
    if (stroke == STROKE_LINE) {
        return vec3<f32>(0.03 + 0.94 * t, 0.56 - 0.12 * t + 0.10 * sin(t * 5.4 + 0.4), 0.55 + 0.55 * sin(min(t * 1.25 + 0.15, 1.0) * 3.14159));
    }
    if (stroke == STROKE_RING) {
        let turn = -2.2 + t * 6.9;
        let out = 0.40 + 0.045 * t;
        return vec3<f32>(0.5 + cos(turn) * out, 0.5 + sin(turn) * out * 0.92, 0.45 + 0.6 * abs(sin(turn * 0.5 + 0.6)));
    }
    // Down to the foot of the tick, and up out of it in a bow.
    if (t < 0.32) {
        let u = t / 0.32;
        return vec3<f32>(0.14 + 0.22 * u, 0.52 + 0.30 * u * u + 0.02 * u, 0.55 + 0.65 * u);
    }
    let u = (t - 0.32) / 0.68;
    return vec3<f32>(0.36 + 0.52 * u, 0.84 - 0.70 * u + 0.09 * u * (1.0 - u) * 4.0 * -0.6, 1.2 - 0.85 * u);
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let q = in.uv * in.size;
    let px = max(in.pixel.x * in.size.x, 1e-3);
    var deep = -99.0;
    var away = vec2<f32>(0.0);
    var width = 1.0;
    var from_pen = pen_at(0.0, p.stroke);
    for (var i = 1u; i <= 28u; i++) {
        let t = f32(i) / 28.0;
        let next = pen_at(min(t, max(p.written, 0.001)), p.stroke);
        let a = from_pen.xy * in.size;
        let line = next.xy * in.size - a;
        let part = saturate(dot(q - a, line) / max(dot(line, line), 1e-4));
        let off = q - a - line * part;
        let w = mix(from_pen.z, next.z, part) * p.nib * 0.5;
        let inside = w - length(off);
        if (inside > deep) { deep = inside; away = off; width = w; }
        from_pen = next;
        if (t >= p.written) { break; }
    }
    // It creeps along the fibres as it dries.
    let dry = 1.0 - p.wet;
    let creep = (ink_noise(q * vec2<f32>(1.3, 0.7)) - 0.5) * (0.3 + 0.55 * dry);
    let body = smoothstep(-px * 0.6 - 0.25 * dry, px * 0.6 + 0.25 * dry, deep + creep);
    let halo = smoothstep(-2.6, 0.4, deep + creep * 1.6) * 0.16 * dry;

    // Wet it is a bead that shines; dry it is dull, paler, and darkest at its border.
    let on = saturate(1.0 - deep / max(width, 0.1));
    let n = normalize(vec3<f32>(away / max(length(away), 1e-3) * on * 0.95, 0.75));
    let to_lamp = normalize(in.way - vec3<f32>(0.0, 0.0, 1.0) + vec3<f32>((vec2<f32>(p.lightX, p.lightY) + in.tilt) * 0.85, 0.0));
    let half_way = normalize(to_lamp + vec3<f32>(0.0, 0.0, 1.0));
    let shine = pow(max(dot(n, half_way), 0.0), 26.0) * p.wet;
    let border = smoothstep(0.35, 0.95, on) * 0.35 * dry;
    let pale = 0.86 + 0.14 * ink_noise(q * 0.8 + 40.0);
    let color = p.color.rgb * mix(1.0, 0.45, p.wet) * (1.0 - border) + vec3<f32>(0.85, 0.9, 1.0) * shine * 0.8;
    let strong = body * mix(1.0, 0.98 * pale, dry);
    let alpha = min(strong + halo * (1.0 - strong), 1.0) * smoothstep(0.0, 0.02, p.written);
    return vec4<f32>(color, alpha);
}
