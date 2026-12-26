// The pack stands in the middle of the box and takes 1 / `room` of it each way: the rest is for what
// flies off. Lengths are in widths of the pack, from its top left corner; its height is `tall`.
// Every way of opening asks, for the point being coloured, where on the unopened pack it came from.

const TAU: f32 = 6.2831853;

struct Pack {
    tall: f32,
    pixel: f32,       // the size of one, in widths
    lean: vec2<f32>,  // how it is held against the light
};

// 0 to 1, the same for a whole number on every GPU.
fn grain(cell: vec2<f32>, salt: u32) -> f32 {
    let at = vec2<u32>(vec2<i32>(cell));
    var h = at.x * 0x9E3779B1u + at.y * 0x85EBCA77u + salt * 0xC2B2AE3Du;
    h = (h ^ (h >> 15u)) * 0x2C1B3C6Du;
    h = (h ^ (h >> 12u)) * 0x297A2D39u;
    return f32((h ^ (h >> 15u)) >> 8u) / 16777215.0;
}

fn noise(at: vec2<f32>) -> f32 {
    let cell = floor(at);
    let f = at - cell;
    let s = f * f * (3.0 - 2.0 * f);
    let above = mix(grain(cell, 0u), grain(cell + vec2<f32>(1.0, 0.0), 0u), s.x);
    let below = mix(grain(cell + vec2<f32>(0.0, 1.0), 0u), grain(cell + vec2<f32>(1.0, 1.0), 0u), s.x);
    return mix(above, below, s.y);
}

fn turned(v: vec2<f32>, by: f32) -> vec2<f32> {
    let c = cos(by);
    let s = sin(by);
    return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

// Colours here are premultiplied, and light may be more than its alpha.
fn over(top: vec4<f32>, under: vec4<f32>) -> vec4<f32> { return top + under * (1.0 - top.a); }
fn lit(under: vec4<f32>, light: vec3<f32>) -> vec4<f32> {
    let much = clamp(max(light.r, max(light.g, light.b)), 0.0, 1.0);
    return vec4<f32>(under.rgb + light, max(under.a, much));
}

// 1 between 0 and 1, and softly less at both: how light that comes out of the pack ends beside it.
fn within(x: f32) -> f32 { return smoothstep(0.0, 0.12, x) * smoothstep(1.0, 0.88, x); }

// How much of the pack is at `a`: a sheet whose ends are cut in teeth.
fn sheet(a: vec2<f32>, pack: Pack) -> f32 {
    let teeth = 0.014 * abs(fract(a.x * 26.0) - 0.5) * 2.0;
    let inside = min(min(a.x, 1.0 - a.x), min(a.y, pack.tall - a.y) - teeth);
    return smoothstep(-0.5, 0.5, inside / pack.pixel);
}

// What the foil mirrors at `a`: x the soft light of the room, y its lamp.
fn mirrored(a: vec2<f32>, pack: Pack) -> vec2<f32> {
    let end = min(a.y, pack.tall - a.y);
    let across = (a.x - 0.5) * 2.0;
    // Full in the middle, gathered in creases towards the ends, which are pressed in ridges.
    var slope = vec2<f32>(across * across * across * 0.75, (a.y / pack.tall - 0.5) * 0.7);
    let gather = exp(-max(end - 0.085, 0.0) * 6.0);
    slope.x += 0.42 * gather * sin(a.x * 34.0 + 3.0 * sin(a.x * 13.0) + a.y * 2.0);
    slope += (vec2<f32>(noise(a * 4.3 + vec2<f32>(3.0, 1.0)), noise(a * 4.3 + vec2<f32>(9.0, 7.0))) - vec2<f32>(0.5)) * 0.5;
    if (end < 0.085) {
        slope = vec2<f32>(0.5 * sin(a.x * TAU * 38.0) * (1.0 - smoothstep(0.004, 0.012, pack.pixel)), slope.y * 0.4);
    }
    let facing = slope + pack.lean * 0.8;
    let room = 0.5 + 0.5 * cos(TAU * (facing.x * 0.62 + facing.y * 0.45 + a.x * 0.22 - a.y * 0.16));
    let lamp = facing + vec2<f32>(0.32, 0.38);
    return vec2<f32>(room * room, exp(-dot(lamp, lamp) * 9.0));
}

// The printed side.
fn front(a: vec2<f32>, pack: Pack, p: Params) -> vec4<f32> {
    let there = sheet(a, pack);
    if (there <= 0.0) { return vec4<f32>(0.0); }
    let picture = image(vec2<f32>(a.x, a.y / pack.tall));
    let plain = mix(p.color.rgb, p.color2.rgb, 0.35 * a.y / pack.tall);
    var ink = mix(plain, picture.rgb, picture.a);
    let end = min(a.y, pack.tall - a.y);
    if (end < 0.085) { ink = mix(ink, vec3<f32>(0.62, 0.65, 0.72), 0.55); }
    let m = mirrored(a, pack);
    let hues = vec3<f32>(0.5) + 0.5 * cos(TAU * (vec3<f32>(a.x * 0.8 + a.y * 0.6 + pack.lean.x * 0.7 + m.x * 0.35) + vec3<f32>(0.0, 0.33, 0.67)));
    let crease = smoothstep(0.0, 0.010, abs(end - 0.085));
    var light = ink * (0.55 + 0.75 * m.x) * mix(0.55, 1.0, crease);
    light += hues * m.x * (0.05 + 0.10 * length(pack.lean)) + vec3<f32>(m.y * 0.55);
    return vec4<f32>(light, 1.0) * there;
}

// The inside of it: bare foil.
fn inner(a: vec2<f32>, pack: Pack, p: Params) -> vec4<f32> {
    let m = mirrored(a, pack);
    return vec4<f32>(mix(vec3<f32>(0.50, 0.53, 0.60), p.color.rgb, 0.15) * (0.45 + 0.9 * m.x) + vec3<f32>(m.y * 0.6), 1.0) * sheet(a, pack);
}

// Torn along the top from the left: the strip curls up behind the finger, then flies.
fn tear(a: vec2<f32>, pack: Pack, p: Params) -> vec4<f32> {
    let tip = mix(-0.03, 1.06, clamp(p.progress / 0.65, 0.0, 1.0));
    let gone = clamp((p.progress - 0.65) / 0.35, 0.0, 1.0);
    let fade = 1.0 - smoothstep(0.55, 1.0, gone);

    let b = a - vec2<f32>(0.0, 1.7 * gone * gone);
    let cut = 0.13 + 0.012 * (noise(vec2<f32>(b.x * 31.0, 2.0)) - 0.5) + 0.008 * (noise(vec2<f32>(b.x * 90.0, 5.0)) - 0.5);
    let torn = smoothstep(-0.5, 0.5, (tip - b.x) / pack.pixel);
    let below = smoothstep(-0.5, 0.5, (b.y - cut) / pack.pixel);
    var body = front(b, pack, p) * mix(1.0, below, torn);
    let fibre = torn * below * (1.0 - smoothstep(0.004, 0.016, b.y - cut));
    body = vec4<f32>(mix(body.rgb, vec3<f32>(0.95) * body.a, fibre), body.a) * fade;

    // What shines out of the opening.
    let open = clamp((tip - b.x) * 3.0, 0.0, 1.0) * within(b.x);
    let up = cut - b.y;
    let beam = open * (exp(-abs(up) * 22.0) * 1.2 + step(0.0, up) * exp(-up * 5.0) * (0.35 + 0.5 * noise(vec2<f32>(b.x * 14.0, p.progress * 9.0)))) * fade;
    body = lit(body, p.color2.rgb * beam + vec3<f32>(0.5) * beam * beam);

    let hinge = vec2<f32>(0.6, 0.07);
    var c = turned(a - vec2<f32>(0.55, -0.95) * gone - hinge, -1.5 * gone) + hinge;
    let behind = max(min(tip, 1.0) - c.x, 0.0);
    c.y += 0.42 * behind * behind;
    let edge = 0.13 + 0.012 * (noise(vec2<f32>(c.x * 31.0, 2.0)) - 0.5) + 0.008 * (noise(vec2<f32>(c.x * 90.0, 5.0)) - 0.5);
    let off = smoothstep(-0.5, 0.5, (edge - c.y) / pack.pixel) * smoothstep(-0.5, 0.5, (tip - c.x) / pack.pixel);
    var strip = front(c, pack, p) * off * fade;
    let bent = clamp(behind * 1.4, 0.0, 1.0);
    strip = vec4<f32>(strip.rgb * (1.0 + 0.5 * bent) + vec3<f32>(0.12 * bent) * strip.a, strip.a);

    // Where it is tearing.
    let at = length(a - vec2<f32>(tip, 0.13));
    let spark = exp(-at * 26.0) * smoothstep(0.0, 0.05, p.progress) * (1.0 - gone) * step(tip, 1.05);
    return lit(over(strip, body), (p.color2.rgb + vec3<f32>(0.6)) * spark * 1.3);
}

// Cut in two along a line through `from`; the halves part along it and drop.
fn slash(a: vec2<f32>, origin: vec2<f32>, pack: Pack, p: Params) -> vec4<f32> {
    let along = vec2<f32>(cos(p.angle), sin(p.angle));
    let normal = vec2<f32>(-along.y, along.x);
    let drawn = clamp(p.progress / 0.18, 0.0, 1.0);
    let apart = clamp((p.progress - 0.16) / 0.84, 0.0, 1.0);
    let fade = 1.0 - smoothstep(0.6, 1.0, apart);
    let cooling = exp(-apart * 6.0);

    var made = vec4<f32>(0.0);
    for (var i = 0; i < 2; i++) {
        let side = f32(i) * 2.0 - 1.0;
        let moved = normal * side * (0.05 * smoothstep(0.0, 0.08, apart) + 0.55 * apart) + along * side * 0.12 * apart + vec2<f32>(0.0, 1.1 * apart * apart);
        let b = turned(a - origin - moved, -side * 0.55 * apart * apart) + origin;
        let deep = dot(b - origin, normal) * side;
        let half = smoothstep(-0.5, 0.5, deep / pack.pixel);
        var piece = front(b, pack, p) * mix(1.0, half, step(0.0001, apart)) * mix(0.5, 1.0, step(0.0001, apart));
        let hot = exp(-max(deep, 0.0) * 32.0) * step(0.0001, apart) * piece.a * (cooling + 0.12);
        piece = vec4<f32>(piece.rgb + (p.color2.rgb * 1.6 + vec3<f32>(0.5)) * hot, piece.a) * fade;
        if (apart <= 0.0001) { made += piece; } else { made = over(piece, made); }
    }

    // The blade: a streak that runs ahead and thins out.
    let l = dot(a - origin, along);
    let n = abs(dot(a - origin, normal));
    let head = mix(-1.5, 1.6, drawn);
    let taper = smoothstep(-1.5, -0.2, l) * smoothstep(1.5, 0.3, l) * smoothstep(head + 0.02, head - 0.05, l);
    let streak = taper * smoothstep(0.0, 0.02, p.progress) * cooling;
    return lit(made, vec3<f32>(1.6) * streak * exp(-n * 130.0) + p.color2.rgb * streak * (exp(-n * 24.0) * 1.1 + 0.3 * exp(-n * 7.0)));
}

// The corners of the shards: a grid whose knots are pushed about, but not out of the sheet.
const SHARDS: f32 = 4.5;
fn knot(at: vec2<f32>) -> vec2<f32> {
    return (at + (vec2<f32>(grain(at, 1u), grain(at, 2u)) - vec2<f32>(0.5)) * 0.75) / SHARDS;
}
fn past(q: vec2<f32>, origin: vec2<f32>, to: vec2<f32>) -> f32 {
    let along = to - origin;
    return (along.x * (q.y - origin.y) - along.y * (q.x - origin.x)) / length(along);
}

// Charged until it cracks around `from`, up to the middle of `progress`; after that it is shards.
fn burst(a: vec2<f32>, origin: vec2<f32>, pack: Pack, p: Params) -> vec4<f32> {
    let charge = clamp(p.progress / 0.5, 0.0, 1.0);
    let boom = clamp((p.progress - 0.5) / 0.5, 0.0, 1.0);
    let flown = 1.0 - pow(1.0 - boom, 2.6);
    let wide = 1.0 + 1.5 * flown;
    let drop = vec2<f32>(0.0, 0.7 * boom * boom);
    let fade = 1.0 - smoothstep(0.35, 1.0, boom);
    let blown = step(0.0001, boom);

    // Where it would be if everything had only spread: the shard over it is one of those about.
    let spread = origin + (a - drop - origin) / wide;
    let near = floor(spread * SHARDS);
    var made = vec4<f32>(0.0);
    for (var i = 0; i < 9; i++) {
        let cell = near + vec2<f32>(f32(i % 3), f32(i / 3)) - vec2<f32>(1.0);
        let k00 = knot(cell);
        let k11 = knot(cell + vec2<f32>(1.0));
        for (var j = 0; j < 2; j++) {
            let third = select(knot(cell + vec2<f32>(0.0, 1.0)), knot(cell + vec2<f32>(1.0, 0.0)), j == 0);
            let middle = (k00 + k11 + third) / 3.0;
            let luck = grain(cell, 5u + u32(j));
            let spin = (luck - 0.5) * 7.0 * flown;
            let q = turned(a - drop - origin - (middle - origin) * wide, -spin) + middle;
            let e0 = past(q, k00, k11);
            let e1 = past(q, k11, third);
            let e2 = past(q, third, k00);
            let way = sign(past(middle, k00, k11));
            let deep = min(min(e0 * way, e1 * way), e2 * way);
            if (deep < -pack.pixel) { continue; }
            var shard = front(q, pack, p) * mix(smoothstep(-0.02, 0.0, deep / pack.pixel), smoothstep(-0.5, 0.5, deep / pack.pixel), blown);
            // Lit through the cracks, nearest to the finger first; flying, it glitters as it turns.
            let reached = smoothstep(charge * 1.7, charge * 1.7 - 0.5, length(middle - origin) + 0.15 * luck) * smoothstep(0.0, 0.06, charge);
            let crack = exp(-max(deep, 0.0) * mix(170.0, 62.0, charge)) * reached * exp(-boom * 5.0);
            let flash = pow(0.5 + 0.5 * cos(spin * 2.0 + luck * TAU), 8.0) * flown * 1.2;
            shard = vec4<f32>(shard.rgb + shard.a * ((p.color2.rgb * 1.3 + vec3<f32>(0.35)) * crack + p.color2.rgb * 0.16 * reached * charge * (1.0 - boom) + vec3<f32>(flash)), shard.a);
            made = over(made, shard);
        }
    }
    let far = length(a - origin);
    let light = exp(-far * far * mix(16.0, 2.2, boom)) * (0.55 * charge * charge * (1.0 - blown) + 2.4 * exp(-boom * 9.0) * blown);
    return lit(made * fade, p.color2.rgb * light + vec3<f32>(0.7) * light * light * 0.5);
}

// Burned open from `from`: a ragged hole that grows, with an ember for an edge.
fn burn(a: vec2<f32>, origin: vec2<f32>, pack: Pack, p: Params) -> vec4<f32> {
    let rough = 0.6 * noise(a * 5.0) + 0.28 * noise(a * 13.0 + vec2<f32>(5.0)) + 0.12 * noise(a * 34.0);
    let reach = length(max(origin, vec2<f32>(1.0, pack.tall) - origin)) + 0.24;
    let left = length(a - origin) + 0.42 * (rough - 0.5) - mix(-0.24, reach, p.progress);
    let whole = front(a, pack, p);
    let there = smoothstep(-0.5, 0.5, left / pack.pixel);
    let out = max(left, 0.0);
    let glimmer = 0.7 + 0.6 * noise(a * 22.0 + vec2<f32>(p.progress * 60.0, -p.progress * 45.0));
    let char_ = exp(-out * 13.0);
    var made = vec4<f32>(whole.rgb * mix(1.0, 0.05, char_), whole.a) * there;
    let ember = exp(-out * 38.0) * glimmer;
    made = vec4<f32>(made.rgb + made.a * (vec3<f32>(1.0, 0.26, 0.04) * ember * 2.2 + p.color2.rgb * exp(-out * 110.0) * 1.8), made.a);
    // Tongues of flame that stand on the edge, over what has gone.
    let tongue = noise(vec2<f32>(a.x * 11.0, a.y * 5.0 + p.progress * 34.0)) * noise(vec2<f32>(a.x * 23.0 + 4.0, a.y * 9.0 + p.progress * 60.0));
    let flame = smoothstep(0.0, -0.03, left) * exp(left * mix(26.0, 7.0, clamp(tongue * 2.4, 0.0, 1.0))) * tongue * 3.2 * sheet(a, pack) * (1.0 - smoothstep(0.85, 1.0, p.progress));
    return lit(made, vec3<f32>(1.0, 0.36, 0.06) * flame + p.color2.rgb * flame * flame * 0.6);
}

// Peeled from the top right corner: the sheet rolls over a rod that runs down to the other one.
fn peel(a: vec2<f32>, pack: Pack, p: Params) -> vec4<f32> {
    let down = normalize(vec2<f32>(-0.72, 0.70));
    let corner = vec2<f32>(1.0, 0.0);
    let whole = dot(vec2<f32>(0.0, pack.tall) - corner, down);
    let rod = 0.10;
    let fold = mix(-0.001, whole + rod, p.progress);
    let s = dot(a - corner, down);
    let fade = 1.0 - smoothstep(0.86, 1.0, p.progress);

    var made = vec4<f32>(0.0);
    if (s > fold) {
        let shade = 1.0 - 0.6 * exp(-(s - fold) * 7.0) * smoothstep(0.0, 0.08, p.progress);
        let flat_ = front(a, pack, p);
        made = vec4<f32>(flat_.rgb * shade, flat_.a);
        // Folded right back, it lies on itself.
        let origin = fold - 3.14159 * rod - (s - fold);
        if (origin > 0.0) { made = over(inner(a + down * (origin - s), pack, p), made); }
    } else if (s > fold - rod) {
        let bent = asin(clamp((fold - s) / rod, 0.0, 1.0));
        let rising = front(a + down * (fold - bent * rod - s), pack, p);
        made = vec4<f32>(rising.rgb * (1.0 - 0.35 * bent) + vec3<f32>(0.5) * rising.a * exp(-(bent - 0.7) * (bent - 0.7) * 14.0), rising.a);
        let over_ = inner(a + down * (fold - (3.14159 - bent) * rod - s), pack, p) * step(0.0, fold - (3.14159 - bent) * rod);
        made = over(vec4<f32>(over_.rgb * (0.55 + 0.45 * cos(bent)), over_.a), made);
    }
    // Light from under it, along the rod.
    let open = smoothstep(0.0, 0.1, p.progress) * within(a.x) * within(a.y / pack.tall);
    let under = exp(-max(fold - rod - s, 0.0) * 9.0) * step(s, fold - rod) * open;
    return lit(made, (p.color2.rgb * 0.9 + vec3<f32>(0.25)) * under * 0.7) * fade;
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let room = max(p.room, 1.0);
    let tall = in.size.y / in.size.x;
    let place = vec2<f32>(room, room * tall);
    let shift = vec2<f32>(0.5, 0.5 * tall);
    let a = (in.uv - vec2<f32>(0.5)) * place + shift;
    let origin = (vec2<f32>(p.originX, p.originY) - vec2<f32>(0.5)) * place + shift;
    let pack = Pack(tall, max(in.pixel.x * room, 1e-4), clamp(in.tilt + (in.touch.xy - vec2<f32>(0.5)) * 2.0 * in.touch.z, vec2<f32>(-1.4), vec2<f32>(1.4)));

    var made: vec4<f32>;
    if (p.progress <= 0.0) {
        made = front(a, pack, p);
    } else {
        switch p.opening {
            case OPENING_SLASH: { made = slash(a, origin, pack, p); }
            case OPENING_BURST: { made = burst(a, origin, pack, p); }
            case OPENING_BURN: { made = burn(a, origin, pack, p); }
            case OPENING_PEEL: { made = peel(a, pack, p); }
            default: { made = tear(a, pack, p); }
        }
    }
    // Nothing is cut off by the edge of the box: it is out before it gets there.
    let edge = smoothstep(0.0, 0.05, min(min(in.uv.x, 1.0 - in.uv.x), min(in.uv.y, 1.0 - in.uv.y)));
    made *= mix(edge, 1.0, step(room, 1.05));
    return vec4<f32>(made.rgb / max(made.a, 1e-4), made.a);
}
