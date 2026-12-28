// A thing of a real material, lying on what is behind it or let into it. All seven are lit by the
// lamp of the screen, moved by `lightX`, `lightY` and the device, and shine by the same room, so
// that things of different materials belong together. Lengths are in points.
//
// The picture is a mark in the material, by its alpha: pressed in, or standing out.

fn grain_hash(at: vec2<f32>) -> vec2<f32> {
    var v = fract(vec3<f32>(at.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    v += dot(v, v.yzx + 33.33);
    return fract((v.xx + v.yz) * v.zy);
}
fn grain(at: vec2<f32>) -> f32 {
    let cell = floor(at);
    let f = fract(at);
    let s = f * f * (3.0 - 2.0 * f);
    return mix(mix(grain_hash(cell).x, grain_hash(cell + vec2<f32>(1.0, 0.0)).x, s.x),
               mix(grain_hash(cell + vec2<f32>(0.0, 1.0)).x, grain_hash(cell + vec2<f32>(1.0, 1.0)).x, s.x), s.y);
}
fn cloud(at: vec2<f32>) -> f32 {
    return (grain(at) * 4.0 + grain(at * 2.03 + 17.0) * 2.0 + grain(at * 4.1 + 5.0)) / 7.0;
}

// How far outside a rounded box, and which way out is.
fn slab(q: vec2<f32>, half_size: vec2<f32>, radius: f32) -> vec3<f32> {
    let in_corner = abs(q) - half_size + radius;
    let past = max(in_corner, vec2<f32>(0.0));
    let l = length(past);
    let away = select(select(vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), in_corner.x > in_corner.y), past / max(l, 1e-4), l > 1e-4);
    return vec3<f32>(l + min(max(in_corner.x, in_corner.y), 0.0) - radius, away * select(vec2<f32>(-1.0), vec2<f32>(1.0), q >= vec2<f32>(0.0)));
}

// How far along the outline of a slab `q` is, from the middle of a side, and how long a quarter is.
fn along_slab(q: vec2<f32>, half_size: vec2<f32>, radius: f32) -> vec2<f32> {
    let a = abs(q);
    let flat = half_size - radius;
    let bend = radius * 1.5708;
    let quarter = flat.x + bend + flat.y;
    if (a.x <= flat.x && a.y > flat.y) { return vec2<f32>(a.x, quarter); }
    if (a.y <= flat.y) { return vec2<f32>(quarter - a.y, quarter); }
    return vec2<f32>(flat.x + atan2(a.x - flat.x, a.y - flat.y) * radius, quarter);
}

// The nearest cell of a hide: how near its border is, which way that is, and which cell it is.
fn hide(at: vec2<f32>) -> vec4<f32> {
    let cell = floor(at);
    let f = at - cell;
    var near = vec3<f32>(9.0, 0.0, 0.0);
    var next = vec3<f32>(9.0, 0.0, 0.0);
    var who = 0.0;
    for (var i = 0u; i < 9u; i++) {
        let step_to = vec2<f32>(f32(i % 3u), f32(i / 3u)) - 1.0;
        let lot = grain_hash(cell + step_to);
        let to = step_to + 0.12 + lot * 0.76 - f;
        let d = length(to);
        if (d < near.x) { next = near; near = vec3<f32>(d, to); who = lot.x; } else if (d < next.x) { next = vec3<f32>(d, to); }
    }
    let between = next.yz - near.yz;
    return vec4<f32>(next.x - near.x, between / max(length(between), 1e-4), who);
}

// What a finger does: how deep at `q`, and how that leans the face.
fn dent(q: vec2<f32>, at: vec2<f32>, reach: f32) -> vec3<f32> {
    let off = (q - at) / reach;
    let deep = exp(-dot(off, off));
    return vec3<f32>(deep, off * deep * 2.0);
}

fn mark_at(q: vec2<f32>, size: vec2<f32>) -> f32 {
    let uv = q / size + 0.5;
    return image(clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0))).a;
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let q = (in.uv - 0.5) * in.size;
    let half_size = in.size * 0.5 - p.room;
    let radius = min(p.radius, min(half_size.x, half_size.y));
    let px = max(in.pixel.x * in.size.x, 1e-3);
    let lamp = vec2<f32>(p.lightX, p.lightY) + in.tilt;
    let eye = vec3<f32>(0.0, 0.0, 1.0);
    let to_lamp = normalize(in.way - eye + vec3<f32>(lamp * 0.85, 0.0));
    let half_way = normalize(to_lamp + eye);

    // Paper is torn and not cut.
    let torn = select(0.0, (cloud(q * 0.42) - 0.5) * 2.6 + (grain(q * 1.7) - 0.5) * 0.9, p.kind == KIND_COTTON && p.lift > 0.0);
    let shape = slab(q, half_size, radius);
    let outside = shape.x + torn;
    let cover = 1.0 - smoothstep(-px * 0.5, px * 0.5, outside);

    // The shadow falls away from the lamp, longer and softer the higher the thing is.
    let high = max(p.lift, 0.0);
    let thrown = -to_lamp.xy / max(to_lamp.z, 0.35) * high;
    let blur = high * 1.35 + 0.8;
    let far_shade = 1.0 - smoothstep(-blur, blur * 1.25, slab(q - thrown * 1.3, half_size, radius).x);
    let near_shade = 1.0 - smoothstep(-high * 0.25, high * 0.45 + 0.6, slab(q - thrown * 0.35, half_size, radius).x);
    let to_border = in.size * 0.5 - abs(q);
    let kept = smoothstep(0.0, max(p.room * 0.5, 1.0), min(to_border.x, to_border.y));
    let shade = select(0.0, 1.0 - (1.0 - far_shade * 0.34) * (1.0 - near_shade * 0.3), high > 0.0) * kept;
    if (cover <= 0.0) { return vec4<f32>(0.0, 0.0, 0.0, shade); }

    // The rounded edge: a quarter of a circle, up to the face or down to the floor.
    let up = select(-1.0, 1.0, p.lift >= 0.0);
    let on = clamp(-outside / max(p.edge, 0.5), 0.0, 1.0);
    let steep = (1.0 - on) * select(1.0, 0.35, p.kind == KIND_COTTON);
    var lean = shape.yz * steep * up;
    let flat = smoothstep(0.55, 1.0, on);

    // The mark, softened as far as the material is soft.
    let s = select(0.55, 0.9, p.kind == KIND_RUBBER || p.kind == KIND_CERAMIC || p.kind == KIND_VELVET);
    let mark = mark_at(q, in.size);
    let climb = vec2<f32>(mark_at(q + vec2<f32>(s, 0.0), in.size) - mark_at(q - vec2<f32>(s, 0.0), in.size),
                          mark_at(q + vec2<f32>(0.0, s), in.size) - mark_at(q - vec2<f32>(0.0, s), in.size));
    let struck = -climb * p.marked * 0.62;
    let sunk = mark * max(-p.marked, 0.0);

    let to = vec2<f32>(p.toX, p.toY);
    let base = p.color.rgb;
    var color = base;
    // What a pit is robbed of by its own rim, on the side of the lamp.
    let rim = slab(q - cast_into(to_lamp, p.lift), half_size, radius).x;
    let robbed = select(1.0, mix(0.42, 1.0, smoothstep(-0.5, -max(-p.lift, 0.0) * 1.1 - 1.5, rim)), p.lift < 0.0);

    if (p.kind == KIND_CERAMIC) {
        // Glaze over clay: deep where it has run together, thin and pale where it is drawn over an edge.
        let wavy = vec2<f32>(grain(q * 0.022) - grain(q * 0.022 + vec2<f32>(0.12, 0.0)), grain(q * 0.022) - grain(q * 0.022 + vec2<f32>(0.0, 0.12))) * 0.5;
        let n = normalize(vec3<f32>(lean * 0.96 + struck + wavy, sqrt(max(1.0 - dot(lean, lean) * 0.92, 0.02))));
        let thin = select(0.0, smoothstep(0.62, 0.98, steep) * 0.85, p.lift >= 0.0) + max(p.marked, 0.0) * length(climb) * 0.5;
        let pool = sunk * 0.75 + smoothstep(0.75, 0.35, on) * smoothstep(0.0, 0.3, on) * 0.35 + (cloud(q * 0.014 + 30.0) - 0.5) * 0.30;
        let clay = vec3<f32>(0.55, 0.38, 0.25);
        var body = mix(base * exp(-(vec3<f32>(1.0) - base) * clamp(pool, -0.4, 1.4) * 1.5), mix(base, clay, 0.62), saturate(thin));
        // Iron in the clay comes through as specks.
        let cell = floor(q * 0.30);
        let lot = grain_hash(cell + 3.0);
        let speck = smoothstep(0.55, 0.0, length((fract(q * 0.30) - 0.25 - lot * 0.5) * 3.3 / (0.55 + lot.y)) - 0.35) * step(0.965, grain_hash(cell + 71.0).x);
        body = mix(body, body * vec3<f32>(0.42, 0.33, 0.26), speck * 0.7);
        let lit = 0.34 + 0.78 * max(dot(n, to_lamp), 0.0);
        // The face is a little domed: a window lies on it, and slides as the lamp moves.
        let off = reflect(-eye, n) + vec3<f32>(q / 170.0 - lamp * 1.1 + vec2<f32>(-0.10, -0.42), 0.0);
        let fresnel = 0.085 + 0.75 * pow(1.0 - saturate(n.z), 4.0);
        color = body * lit * robbed + studio(normalize(off), 0.04) * fresnel * robbed + vec3<f32>(0.75) * pow(max(dot(n, half_way), 0.0), 900.0);
    } else if (p.kind == KIND_METAL) {
        // Fine lines along x draw every light out across them.
        let lines = grain(vec2<f32>(q.x * 0.035, q.y * 2.4)) * 0.6 + grain(vec2<f32>(q.x * 0.012 + 40.0, q.y * 0.9)) * 0.4 - 0.5;
        let n = normalize(vec3<f32>(lean * 0.9 + struck * 1.2 + vec2<f32>(0.0, lines * 0.12 * flat), sqrt(max(1.0 - dot(lean, lean) * 0.8, 0.05))));
        let off = reflect(-eye, n) + vec3<f32>(lamp * -0.9 + q / 700.0, 0.0);
        let out = vec3<f32>(0.0, 0.34, 0.0) * mix(0.25, 1.0, flat);
        let room = (studio(normalize(off + out), 0.2) + studio(normalize(off), 0.2) + studio(normalize(off - out), 0.2)) / 3.0;
        // A band of light runs over the face as the lamp goes by.
        let band = exp(-pow((q.x / max(half_size.x, 60.0) - lamp.x * 1.6 - to_lamp.x * 0.5 + q.y / 900.0) * 1.7, 2.0)) * flat;
        color = base * (room * 0.85 + 0.2 + band * (0.42 + lines * 0.35)) * (1.0 + lines * 0.22 * flat) * (1.0 - min(sunk * 0.62, 0.8)) * robbed;
        color += mix(base, vec3<f32>(1.0), 0.5) * pow(max(dot(n, half_way), 0.0), 60.0) * steep * 0.5;
    } else if (p.kind == KIND_RUBBER) {
        // Soft: it gives under a finger, and lets light through where it is thin.
        let into = dent(q, to, 34.0);
        let give = into * p.pressed;
        let skin = (cloud(q * 1.1) - 0.5) * 0.05;
        let n = normalize(vec3<f32>(lean * 0.9 + struck * 0.8 - give.yz * 0.85 + skin, sqrt(max(1.0 - dot(lean, lean) * 0.8, 0.05))));
        let wrap = saturate((dot(n, to_lamp) + 0.45) / 1.45);
        let through = steep * steep * 0.55 + (1.0 - smoothstep(0.0, 22.0, -outside)) * 0.22;
        let warm = pow(max(base, vec3<f32>(0.002)), vec3<f32>(0.72));
        color = (base * (0.26 + 0.86 * wrap) + warm * through * (0.55 + 0.45 * dot(shape.yz, -to_lamp.xy))) * (1.0 - give.x * 0.26) * robbed;
        color += vec3<f32>(0.34) * pow(max(dot(n, half_way), 0.0), 34.0) + studio(normalize(reflect(-eye, n) + vec3<f32>(lamp * -0.5, 0.0)), 0.45) * 0.045;
    } else if (p.kind == KIND_LEATHER) {
        let bend = vec2<f32>(cloud(q * 0.09), cloud(q * 0.09 + 50.0)) * 3.2;
        let cell = hide(q * vec2<f32>(0.40, 0.46) + bend * 0.5);
        let small = hide(q * 0.9 + bend);
        let into = dent(q, to, 30.0) * p.pressed;
        // Pressed smooth in the mark and by the finger, and where the seam pulls it down.
        let worn = (1.0 - sunk * 0.75) * (1.0 - into.x * 0.45);
        let crease = (1.0 - smoothstep(0.02, 0.42, cell.x)) * worn * (0.55 + 0.6 * cloud(q * 0.05 + 12.0));
        let fine = (1.0 - smoothstep(0.0, 0.34, small.x)) * worn;
        var n2 = lean * 0.85 + struck * 1.15 + (cell.yz * crease * 0.62 + small.yz * fine * 0.20) - into.yz * 0.4;
        let seam_in = 9.0;
        let line = slab(q, half_size - seam_in, max(radius - seam_in, 2.0));
        let seam = abs(line.x);
        n2 += line.yz * sign(line.x) * exp(-seam * seam / 9.0) * 0.38 * p.stitched;
        let n = normalize(vec3<f32>(n2, 1.0));
        let tint = 0.82 + 0.36 * cloud(q * 0.022) + (cell.w - 0.5) * 0.10;
        let lit = 0.24 + 0.9 * max(dot(n, to_lamp), 0.0);
        color = base * tint * lit * (1.0 - crease * crease * 0.30) * (1.0 - fine * 0.10) * (1.0 - sunk * 0.30) * robbed;
        color += (vec3<f32>(0.10) + base * 0.35) * pow(max(dot(n, half_way), 0.0), 30.0) * (1.0 - crease) * 0.75;
        if (p.stitched > 0.0) {
            // Whole stitches to a quarter of the way round, each a short twisted cord.
            let way = along_slab(q, half_size - seam_in, max(radius - seam_in, 2.0));
            let count = max(floor(way.y / 7.6), 1.0);
            let at = (fract(way.x / way.y * count) - 0.5) * way.y / count;
            let cord = length(vec2<f32>(max(abs(at) - 1.9, 0.0), line.x)) - 1.05;
            let hole = 1.0 - smoothstep(0.2, 1.6, length(vec2<f32>(abs(at) - 3.8, line.x)));
            color *= 1.0 - hole * 0.6 * p.stitched;
            color *= 1.0 - (1.0 - smoothstep(0.0, 1.8, cord)) * 0.35 * p.stitched;
            let round = clamp(line.x / 1.05, -1.0, 1.0);
            let thread = mix(base, vec3<f32>(0.80, 0.66, 0.46), 0.82) * (0.42 + 0.7 * saturate(0.6 + dot(line.yz, to_lamp.xy) * round)) * (0.82 + 0.18 * cos(at * 5.2 + line.x * 2.6));
            color = mix(color, thread, (1.0 - smoothstep(-px * 0.5, px * 0.5, cord)) * p.stitched);
        }
    } else if (p.kind == KIND_VELVET) {
        // A pile stands up from it and lights where one looks along it: the way it lies is all there is to see.
        let line = to - vec2<f32>(p.fromX, p.fromY);
        let length_of = length(line);
        let part = saturate(dot(q - vec2<f32>(p.fromX, p.fromY), line) / max(length_of * length_of, 1.0));
        let beside = length(q - vec2<f32>(p.fromX, p.fromY) - line * part);
        let combed = (1.0 - smoothstep(6.0, 27.0, beside + (cloud(q * 0.2) - 0.5) * 9.0)) * p.pressed;
        let nap = vec2<f32>(cloud(q * 0.016) - 0.5, cloud(q * 0.016 + 60.0) - 0.42) * 1.5;
        let laid = mix(nap, line / max(length_of, 1.0) * 0.95, combed * smoothstep(0.0, 14.0, length_of));
        let tuft = (grain(q * 2.1) - 0.5) * 0.6 + (grain(q * vec2<f32>(0.7, 1.1) + 4.0) - 0.5) * 0.4;
        let pile = normalize(vec3<f32>(laid + lean * 1.3 + struck * 0.8 + tuft * 0.22, 1.0));
        let sheen = pow(1.0 - saturate(dot(pile, half_way)), 1.25) * (0.35 + 0.65 * saturate(0.5 - dot(laid, to_lamp.xy)));
        let deep = base * mix(base, vec3<f32>(1.0), 0.35);
        color = deep * (0.18 + 0.55 * saturate(dot(pile, to_lamp))) + mix(base, vec3<f32>(dot(base, vec3<f32>(0.34))), 0.22) * sheen * 3.6;
        color = max(color, vec3<f32>(0.0)) * (1.0 + tuft * 0.38) * (1.0 - sunk * 0.62) * robbed;
        color += mix(base, vec3<f32>(1.0), 0.06) * steep * steep * 0.42;
    } else if (p.kind == KIND_FOIL) {
        // A silver film, never quite smooth, with lines pressed in it too fine to see: they split what
        // it reflects, along long folds that run askew.
        let folds = vec2<f32>(grain(q * vec2<f32>(0.010, 0.022)) - 0.5, grain(q * vec2<f32>(0.022, 0.010) + 21.0) - 0.5);
        let give = dent(q, to, 40.0) * p.pressed;
        let ripple = vec2<f32>(cloud(q * 0.10) - 0.5, cloud(q * 0.10 + 40.0) - 0.5);
        let n = normalize(vec3<f32>(lean * 0.8 + struck + folds * 0.6 + ripple * 0.05 - give.yz * 0.4, 1.0));
        let off = n.xy - half_way.xy * 0.9 - lamp * 0.35 + q / 520.0;
        let mirrored = normalize(reflect(-eye, n) + vec3<f32>(q / 260.0 - lamp * 0.9 + vec2<f32>(-0.05, -0.3), 0.0));
        let room = studio(mirrored, 0.22);
        let tone = film_tone(dot(off, vec2<f32>(1.0, 0.62)) * 1.15);
        let strength = 0.30 + 0.55 * exp(-pow((dot(off, vec2<f32>(0.8, 0.6)) + 0.05) * 2.4, 2.0));
        let rays = 0.94 + 0.12 * grain(vec2<f32>(dot(q, vec2<f32>(0.85, -0.53)) * 1.6, 3.0));
        color = base * (vec3<f32>(0.40) + room * 0.45) * mix(vec3<f32>(1.0), 0.3 + tone * 1.25, strength) * rays;
        color += tone * tone * strength * 0.10;
        color = color * (1.0 - mark * 0.42) * robbed + vec3<f32>(0.6) * steep * pow(max(dot(n, half_way), 0.0), 8.0);
    } else {
        // Cotton paper: soft fibres every way, a few long ones on top, and never quite flat.
        let e = 0.6;
        let felt = cloud(q * 0.55) + 0.5 * grain(q * vec2<f32>(1.5, 0.35) + 9.0);
        let slope = vec2<f32>(cloud((q + vec2<f32>(e, 0.0)) * 0.55) + 0.5 * grain((q + vec2<f32>(e, 0.0)) * vec2<f32>(1.5, 0.35) + 9.0) - felt,
                              cloud((q + vec2<f32>(0.0, e)) * 0.55) + 0.5 * grain((q + vec2<f32>(0.0, e)) * vec2<f32>(1.5, 0.35) + 9.0) - felt);
        let into = dent(q, to, 26.0) * p.pressed;
        let calm = 1.0 - sunk * 0.6;
        let n = normalize(vec3<f32>(lean * 0.6 + struck * 1.1 - slope * 0.85 * calm - into.yz * 0.16, 1.0));
        let strand_at = q * 0.045 + vec2<f32>(cloud(q * 0.03 + 7.0), cloud(q * 0.03 + 90.0)) * 2.4;
        let strand = (1.0 - smoothstep(0.0, 0.022, abs(grain(strand_at) - 0.5))) * smoothstep(0.62, 0.8, grain(q * 0.05 + 33.0));
        let lit = 0.36 + 0.80 * saturate((dot(n, to_lamp) + 0.15) / 1.15);
        color = base * lit * (0.965 + 0.07 * cloud(q * 0.03)) * (1.0 + strand * 0.05) * (1.0 - sunk * 0.10) * (1.0 - into.x * 0.06) * robbed;
        // Light comes through the thin torn edge.
        color += base * vec3<f32>(0.10, 0.08, 0.05) * smoothstep(5.0, 0.0, -outside) * step(0.0, p.lift);
    }

    let alpha = cover + shade * (1.0 - cover);
    return vec4<f32>(shown(color) * cover / max(alpha, 1e-4), alpha);
}

// Which way, and how far, the rim of a pit throws its shadow into it.
fn cast_into(to_lamp: vec3<f32>, lift: f32) -> vec2<f32> {
    return -to_lamp.xy / max(to_lamp.z, 0.35) * max(-lift, 0.0) * 0.9;
}
