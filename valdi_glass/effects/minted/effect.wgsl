// A thing of metal with a thickness: `image` is what is laid into its front, enamel or lacquer, and
// where that is clear the metal is bare. In `image2`, how high the metal stands: red on the front,
// and green on the back as it is read there. Both cover the whole effect; the rim is struck here.

// How much of the effect the thing takes, so that it has room to turn.
const FILLS: f32 = 0.8;

// How far outside its outline `q` is.
fn mint_outline(q: vec2<f32>, shape: u32, tall: f32) -> f32 {
    let r = FILLS * 0.5;
    let a = abs(q);
    if (shape == SHAPE_CARD) {
        let corner = 0.045;
        let out = a - vec2<f32>(r, r * tall) + corner;
        return length(max(out, vec2<f32>(0.0))) + min(max(out.x, out.y), 0.0) - corner;
    }
    if (shape == SHAPE_PETAL) { return (length(q) - r * (0.965 + 0.035 * cos(16.0 * atan2(q.y, q.x)))) * 0.85; }
    if (shape == SHAPE_HEXAGON) { return max(dot(a, vec2<f32>(0.866, 0.5)), a.y) - r * 0.9; }
    if (shape == SHAPE_SHIELD) {
        let side = length(vec2<f32>(a.x + r * 0.62, max(q.y + r * 0.3, 0.0))) - r * 1.48;
        return max(side, -q.y - r * (0.9 + 0.06 * cos(q.x / r * 3.6)));
    }
    return length(q) - r;
}

// The same in space: a slab of that outline, `h` thick each way, its edges rounded by `e`.
fn mint_out(outline: f32, z: f32, h: f32, e: f32) -> f32 {
    let w = vec2<f32>(outline + e, abs(z) - h + e);
    return length(max(w, vec2<f32>(0.0))) + min(max(w.x, w.y), 0.0) - e;
}

fn mint_hash(p: vec2<f32>) -> f32 {
    var q = fract(vec3<f32>(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
// Noise along lines that run across: long in x, one line for each step in y.
fn mint_line(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(mint_hash(i), mint_hash(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(mint_hash(i + vec2<f32>(0.0, 1.0)), mint_hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y) - 0.5;
}

// How high the face stands at `q`, by what is struck in it and by its rim.
fn mint_height(q: vec2<f32>, front: bool, p: Params, tall: f32) -> f32 {
    let uv = vec2<f32>(select(-q.x, q.x, front), q.y / tall) + 0.5;
    let struck = to_srgb(image2(uv).rgb);
    let inside = -mint_outline(q, p.shape, tall);
    let rim = select(0.034, 0.008, p.shape == SHAPE_CARD);
    let raised = 1.0 - smoothstep(rim * 0.72, rim, inside);
    return max(select(struck.g, struck.r, front), raised);
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let tall = in.size.y / in.size.x;
    let axes = posed(vec2<f32>(p.turnX, p.turnY) + swayed(in, p.sway));
    let eye = EYE_OF_THING * axes;
    let toward = eye_through(in.uv, in.size) * axes;
    let h = p.thickness * 0.5;
    let e = min(h * 0.7, 0.014);

    // Along the ray until it is there. What it only passes covers a pixel in part.
    let reach = 0.5 * FILLS * length(vec2<f32>(1.0, max(tall, 1.0)));
    var t = max(-dot(eye, toward) - reach - h, 0.0);
    let last = t + 2.0 * (reach + h);
    var near = 1.0;
    var near_t = t;
    for (var i = 0u; i < 56u; i++) {
        let at = eye + toward * t;
        let d = mint_out(mint_outline(at.xy, p.shape, tall), at.z, h, e);
        if (d < near) { near = d; near_t = t; }
        t += max(d, 0.0007);
        if (d < 0.0006 || t > last) { break; }
    }
    let alpha = 1.0 - smoothstep(0.0, in.pixel.x, near - 0.0006);
    if (alpha <= 0.0) { return vec4<f32>(0.0); }
    let at = eye + toward * near_t;
    let q = at.xy;

    // Which way it faces: out of a face, out of the side, or between them on the rounded edge.
    let outline = mint_outline(q, p.shape, tall);
    let d2 = vec2<f32>(0.0015, 0.0);
    let away = vec2<f32>(mint_outline(q + d2.xy, p.shape, tall) - mint_outline(q - d2.xy, p.shape, tall),
                         mint_outline(q + d2.yx, p.shape, tall) - mint_outline(q - d2.yx, p.shape, tall));
    let front = at.z > 0.0;
    let side = select(-1.0, 1.0, front);
    let w = max(vec2<f32>(outline + e, abs(at.z) - h + e), vec2<f32>(0.0));
    let round = w / max(length(w), 1e-5);
    var face = normalize(vec3<f32>(away / max(length(away), 1e-5) * round.x, side * max(round.y, 1e-3)));
    let flat = smoothstep(0.9, 0.999, round.y);

    // What is struck in it leans it.
    let s = 0.0035;
    let here = mint_height(q, front, p, tall);
    let slope = vec2<f32>(mint_height(q + vec2<f32>(s, 0.0), front, p, tall) - mint_height(q - vec2<f32>(s, 0.0), front, p, tall),
                          mint_height(q + vec2<f32>(0.0, s), front, p, tall) - mint_height(q - vec2<f32>(0.0, s), front, p, tall));
    let lean = -slope * 1.25 * flat;

    // Brushed along x: the finer the lines, the sooner they are too fine to be seen one by one.
    let fine = smoothstep(0.012, 0.002, in.pixel.x);
    let lines = mint_line(vec2<f32>(q.x * 5.0, q.y * 330.0)) * fine + mint_line(vec2<f32>(q.x * 2.0 + 9.0, q.y * 90.0)) * 0.6;
    let laid = image(q / vec2<f32>(1.0, tall) + 0.5);
    let coat = select(0.0, laid.a * flat, front);
    let bare = normalize(face + vec3<f32>(lean + vec2<f32>(0.0, lines * 0.16 * p.brushed * flat), 0.0));

    // The metal, by its rank, shows the room in its own colour.
    let along = 0.5 + (q.x - q.y * 0.5) / 1.3;
    let rank = rank_at(p.rank, along);
    let mirrored = axes * reflect(toward, bare);
    let glancing = pow(1.0 - saturate(-dot(toward, bare)), 5.0);
    let rainbow = 0.22 + 1.0 * film_tone(mirrored.x * 0.75 + mirrored.y * 0.55 + (q.x + q.y) * 0.8);
    let metal = of_rank(rank.x, vec3<f32>(0.72, 0.33, 0.17), vec3<f32>(0.86, 0.88, 0.92), vec3<f32>(1.0, 0.66, 0.23), rainbow);
    let rough = 0.07 + 0.22 * p.brushed;
    // A brushed face draws every light out across its lines.
    let spread = vec3<f32>(0.0, 0.3 * p.brushed * flat, 0.0);
    let room = (studio(normalize(mirrored + spread), rough) + studio(mirrored, rough) + studio(normalize(mirrored - spread), rough)) / 3.0;
    let sunk = mix(1.0, 0.62 + 0.38 * here, flat);
    var light = mix(metal, vec3<f32>(1.0), glancing) * (room * 1.15 + vec3<f32>(0.07)) * sunk;

    // What is laid in it has its own colour, and a clear face over that.
    if (coat > 0.0) {
        let glazed = normalize(face + vec3<f32>(lean * 0.35 + vec2<f32>(0.0, lines * 0.05 * (1.0 - p.gloss)), 0.0));
        let off = axes * reflect(toward, glazed);
        let shine = 0.045 + 0.955 * pow(1.0 - saturate(-dot(toward, glazed)), 5.0);
        let lit = studio(axes * glazed, 1.0);
        let glaze = laid.rgb * (vec3<f32>(0.42) + lit * 0.75) + studio(off, mix(0.42, 0.05, p.gloss)) * shine * mix(0.75, 1.5, p.gloss);
        light = mix(light, glaze, coat);
    }
    light += mix(vec3<f32>(1.0, 0.92, 0.75), rainbow, 0.4) * rank.y * 0.85;
    return vec4<f32>(shown(light), alpha);
}
