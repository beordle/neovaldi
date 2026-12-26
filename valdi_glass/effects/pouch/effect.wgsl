// Any picture as a pack of printed film, sealed at the top and the bottom and blown up in between.
// The picture is all that is given: that it is a pack is in how its face leans, and how the lamp then
// shines on it. `puff` goes from the flat picture, 0, to the pack, 1.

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

// How many grooves a seal has.
const RIDGES: f32 = 30.0;

// How high the film is at `uv`, in widths of the pack.
fn film_height(uv: vec2<f32>, crimp: f32, seed: f32, tall: f32) -> f32 {
    let body = clamp((uv.y - crimp) / (1.0 - 2.0 * crimp), 0.0, 1.0);
    let x = uv.x * 2.0 - 1.0;
    let y = body * 2.0 - 1.0;
    // It rises out of the seals without an edge, and is nowhere quite flat: a flat part would shine
    // all at once.
    let along = 1.0 - y * y;
    let belly = pow(max(1.0 - pow(abs(x), 3.4), 0.0), 0.6) * along * along * (3.0 - 2.0 * along);
    // Folds run from the seals into the belly, and die out there.
    let gathered = exp(-(1.0 - abs(y)) * 5.0) * smoothstep(0.0, 0.12, 1.0 - abs(y));
    let folds = (film_noise(vec2<f32>(uv.x * 13.0 + x * y * 2.0, y * 1.3 + seed)) - 0.5) * gathered;
    // And a few long, shallow ones over the whole of it.
    let q = vec2<f32>(uv.x * 2.6 + uv.y * tall * 1.1, uv.y * tall * 1.7 - uv.x) + seed * 3.7;
    let dents = (film_noise(q) - 0.5) * 0.7 + (film_noise(q * 2.3 + 5.0) - 0.5) * 0.25;
    return belly * (0.15 + 0.035 * dents) + folds * 0.035;
}

// How bright the picture is at `uv`.
fn film_light(uv: vec2<f32>) -> f32 {
    let ink = image(uv);
    return dot(ink.rgb, vec3<f32>(0.3, 0.59, 0.11)) * ink.a;
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let tall = in.size.y / in.size.x;
    let soft = 1.5 * in.pixel.x;
    let edge = min(in.uv.y, 1.0 - in.uv.y);

    // Its outline: as good as straight, the corners a little round, the ends just rippled by the
    // ridges, and the sides drawn in a little where it is blown up.
    let ridge = in.uv.x * RIDGES;
    let ripple = 0.0022 * (0.5 - 0.5 * cos(ridge * 6.28318)) * p.puff;
    let drawn_in = 0.009 * (1.0 - pow(abs(in.uv.y * 2.0 - 1.0), 4.0)) * p.puff;
    let round = 0.022 * p.puff;
    let out = abs((in.uv - 0.5) * vec2<f32>(1.0, tall)) - vec2<f32>(0.5 - drawn_in, 0.5 * tall - ripple) + round;
    let inside = round - length(max(out, vec2<f32>(0.0))) - min(max(out.x, out.y), 0.0);
    var alpha = smoothstep(0.0, soft, inside);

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
    // The seal is the same film, pressed flat and into shallow grooves. Both die out into the belly:
    // there is no line where the seal ends. The grooves are not all as deep or as long, and those at
    // the foot are fainter.
    lean *= smoothstep(p.crimp * 0.5, p.crimp * 2.4, edge);
    let luck = film_hash(vec2<f32>(floor(ridge + 0.5), p.seed));
    let reach = p.crimp * (1.0 + 0.35 * luck);
    let pressed = smoothstep(reach, reach * 0.45, edge) * mix(1.0, 0.45, step(0.5, in.uv.y));
    let groove = sin(ridge * 6.28318) * pow(0.5 + 0.5 * cos(ridge * 6.28318), 2.0);
    lean = (lean + vec2<f32>(groove * pressed * (0.3 + 0.25 * luck), 0.0)) * p.puff;

    // What is printed goes with the film: a crease takes it along, the less the nearer to the seal,
    // where it is held.
    let loose = smoothstep(p.crimp, p.crimp + 0.09, edge);
    let at = in.uv + lean * vec2<f32>(0.012, 0.012 / tall) * loose;
    let picture = image(at);
    let ink = mix(p.color.rgb, picture.rgb, picture.a);

    // The bright parts of the picture are stamped in foil, and stand up a little at their edges.
    let bright = max(ink.r, max(ink.g, ink.b));
    let foil = p.foil * smoothstep(0.3, 0.95, bright) * p.puff;
    let d = vec2<f32>(0.007, 0.007 / tall);
    let rise = vec2<f32>(film_light(at - vec2<f32>(d.x, 0.0)) - film_light(at + vec2<f32>(d.x, 0.0)),
                         film_light(at - vec2<f32>(0.0, d.y)) - film_light(at + vec2<f32>(0.0, d.y)));
    lean += rise * 0.32 * p.foil * p.puff * loose;

    let face = normalize(vec3<f32>(lean, 1.0));
    let half_way = normalize(in.way);
    let across = max(dot(face, half_way), 0.0);
    let off = face.xy - half_way.xy;

    // Film lets the ink be seen; foil shows the room in the colour of the ink.
    let tone = vec3<f32>(0.5) + 0.5 * cos(vec3<f32>(0.0, 2.1, 4.2) + (off.x * 2.0 + off.y + here * 9.0) * 5.0);
    let room = 0.5 + 0.5 * cos(6.28318 * (off.x * 0.95 + off.y * 0.6 + here * 0.7));
    let film = ink * (0.3 + 0.82 * across * across * across);
    let metal = ink * (0.42 + 0.95 * room * room) + (tone - 0.35) * 0.2 * room;
    var color = mix(film, metal, foil * 0.75);

    // It shines in long streaks: sharp ones on wide soft ones, which it splits into colours at their sides.
    let streak = exp(-dot(off * vec2<f32>(1.0, 0.55), off * vec2<f32>(1.0, 0.55)) * 85.0);
    let split = mix(vec3<f32>(1.0), 0.35 + 1.1 * tone, 0.35 + 0.65 * (1.0 - streak));
    // Where the film lies nearly flat a streak is wide, and as much weaker: it hides nothing.
    let bent = smoothstep(0.02, 0.22, length(lean));
    color += (vec3<f32>(0.44) * smoothstep(0.45, 0.8, streak) + vec3<f32>(0.3) * streak * streak + vec3<f32>(0.08) * streak) * split * mix(0.16, 1.0, bent) * (1.0 - 0.65 * pressed);
    color = mix(color, vec3<f32>(0.9), white_edge * 0.85);

    // The cut edge of the film catches a little light.
    color += vec3<f32>(0.13) * (1.0 - smoothstep(soft, soft * 2.2, inside));

    // Not blown up, it is the picture and nothing else.
    return vec4<f32>(mix(ink, color, smoothstep(0.0, 0.5, p.puff)), alpha * mix(picture.a, 1.0, p.puff));
}
