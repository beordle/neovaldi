// A sticker of soft vinyl. `image` is the art, cut out with a white edge and with room around it;
// `image2` is how it bulges: red and green the way its face leans, right and down, blue its height.
// tools/stickers draws both.

// The art at `uv` as the lamp shows it on the bulging face: `in.way` is the way halfway between the
// lamp and the eye, so a face shines where it stands across it.
fn lit(uv: vec2<f32>, way: vec3<f32>, gloss: f32) -> vec4<f32> {
    let art = image(uv);
    let relief = to_srgb(image2(uv).rgb);
    let lean = relief.xy * 2.0 - vec2<f32>(1.004);
    let face = vec3<f32>(lean, sqrt(max(1.0 - dot(lean, lean), 0.02)));
    let half_way = normalize(way);
    let across = max(dot(face, half_way), 0.0);
    // Vinyl lets light in, so its far side is dim and not dark.
    let shade = mix(1.0, 0.42 + 0.68 * across * across, gloss);
    // A window in it, sharp, and the glow of it around.
    // What is flat would flash all at once, so it shines less than what is round.
    let round = 0.3 + 0.7 * smoothstep(0.03, 0.2, length(lean));
    let shine = (0.95 * round * smoothstep(0.972, 0.99, across) + 0.32 * pow(across, 18.0)) * relief.z;
    // The sky, at the edges that lean away.
    let rim = pow(1.0 - face.z, 2.0) * max(-face.y, 0.0) * 0.8;
    let color = art.rgb * shade + (vec3<f32>(1.0, 0.98, 0.94) * shine + vec3<f32>(0.55, 0.7, 1.0) * rim) * gloss;
    return vec4<f32>(color, art.a);
}

fn over(top: vec4<f32>, under: vec4<f32>) -> vec4<f32> {
    return top + under * (1.0 - top.a);
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let way = in.way;
    // From the crease on, along `along`, the sticker is off and lies back over the rest.
    let along = vec2<f32>(cos(p.foldAngle), sin(p.foldAngle));
    let from_middle = dot(in.uv - vec2<f32>(0.5), along);
    let crease = select(mix(0.46, -0.4, p.fold), 2.0, p.fold < 0.001);
    let past = crease - from_middle;
    let soft = 1.5 * max(in.pixel.x, in.pixel.y);
    let stays = smoothstep(-soft, soft, past);

    // What it throws on the ground, further away and softer the higher it is.
    let fall = vec2<f32>(0.012, 0.022) + vec2<f32>(0.02, 0.05) * p.lift;
    let spread = 0.012 + 0.032 * p.lift;
    var shadow = 0.0;
    for (var i = 0; i < 8; i++) {
        let turn = f32(i) * 2.4;
        let at = in.uv - fall + vec2<f32>(cos(turn), sin(turn)) * spread * sqrt((f32(i) + 0.5) / 8.0);
        shadow += image(at).a * step(dot(at - vec2<f32>(0.5), along), crease);
    }
    var out = vec4<f32>(0.0, 0.0, 0.0, shadow / 8.0 * (0.42 - 0.12 * p.lift));

    let front = lit(in.uv, way, p.gloss);
    // Light runs over it once as `gleam` goes from 0 to 1.
    let band = (in.uv.x + in.uv.y * 0.6) - mix(-0.25, 1.85, p.gleam);
    let run = exp(-band * band * 90.0) * step(0.001, p.gleam) * step(p.gleam, 0.999);
    var face = front.rgb + vec3<f32>(1.0, 0.97, 0.88) * run * 0.9;
    // The flap keeps the light off what it hangs over.
    let hung = image(in.uv + along * 2.0 * (past + 0.03) * 0.93).a * smoothstep(0.3, 0.0, past) * step(0.001, p.fold);
    face *= 1.0 - 0.45 * hung;
    let front_alpha = front.a * stays;
    out = over(vec4<f32>(face * front_alpha, front_alpha), out);

    // The flap, seen from behind: what lay as far past the crease. It bends, so it reaches less far.
    let reach = past * 1.12;
    let behind = in.uv + along * (past + reach);
    let inside = step(0.0, min(min(behind.x, behind.y), min(1.0 - behind.x, 1.0 - behind.y)));
    let flap_alpha = image(behind).a * inside * stays * step(0.001, p.fold);
    let bend = clamp(past / 0.16, 0.0, 1.0);
    let paper = vec3<f32>(0.80, 0.81, 0.86) * mix(0.42, 1.0, bend) + vec3<f32>(0.55) * exp(-pow((bend - 0.45) * 4.0, 2.0));
    out = over(vec4<f32>(paper * flap_alpha, flap_alpha), out);

    // What is left in the sheet once it is gone.
    let hole = image(in.uv).a;
    let wall = hole * (1.0 - image(in.uv - vec2<f32>(0.012, 0.02)).a);
    let ledge = (1.0 - hole) * image(in.uv - vec2<f32>(0.006, 0.01)).a;
    let dark = hole * 0.2 + wall * 0.34;
    let pressed = vec4<f32>(vec3<f32>(0.02, 0.01, 0.06) * dark + vec3<f32>(ledge * 0.5), dark + ledge * 0.5);
    out = mix(out, pressed, p.hollow);

    return vec4<f32>(out.rgb / max(out.a, 1e-4), out.a);
}
