// Adapted from the mesh gradient of Paper Shaders, https://github.com/paper-design/shaders
// (packages/shaders/src/shaders/mesh-gradient.ts), Apache License 2.0; see LICENSE and NOTICE here.
// Changed: translated from GLSL to WGSL; five colours instead of up to ten; the grain is left out.

// Where spot `i` is at time `t`: each goes round at a pace of its own.
fn spot_position(i: f32, t: f32) -> vec2<f32> {
    let a = i * 0.37;
    let b = 0.6 + fract(i / 3.0) * 0.9;
    let c = 0.8 + fract((i + 1.0) / 4.0);
    return vec2<f32>(0.5) + 0.5 * vec2<f32>(sin(t * b + a), cos(t * c + a * 1.5));
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    // The spots stand apart from the first frame on.
    let t = 0.5 * (in.time + 41.5);
    var uv = in.uv;
    let radius = smoothstep(0.0, 1.0, length(uv - vec2<f32>(0.5)));
    let center = 1.0 - radius;
    for (var i = 1; i <= 2; i++) {
        let n = f32(i);
        let y = smoothstep(0.0, 1.0, uv.y);
        uv.x += p.distortion * center / n * sin(t + n * 0.4 * y) * cos(0.2 * t + n * 2.4 * y);
        uv.y += p.distortion * center / n * cos(t + n * 2.0 * smoothstep(0.0, 1.0, uv.x));
    }
    let angle = -3.0 * p.swirl * radius;
    let from_center = uv - vec2<f32>(0.5);
    let turned = vec2<f32>(
        from_center.x * cos(angle) - from_center.y * sin(angle),
        from_center.x * sin(angle) + from_center.y * cos(angle),
    ) + vec2<f32>(0.5);

    // Mixed as they are written, which is what the original does.
    let colors = array<vec4<f32>, 5>(p.color1, p.color2, p.color3, p.color4, p.color5);
    var sum = vec4<f32>(0.0);
    var weights = 0.0;
    for (var i = 0; i < 5; i++) {
        let color = colors[i];
        let near = 1.0 / (pow(length(turned - spot_position(f32(i), t)), 3.5) + 1e-3);
        sum += vec4<f32>(to_srgb(color.rgb) * color.a, color.a) * near;
        weights += near;
    }
    let mixed = sum / weights;
    return vec4<f32>(to_linear(mixed.rgb / max(mixed.a, 1e-4)), mixed.a);
}
