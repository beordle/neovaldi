// A stone in a brilliant cut, its table toward the eye. The ray of the eye goes in, is thrown back
// from facet to facet, since they are cut so that it hardly gets out at the back, and shows the room
// where it leaves at last.

// Half its width.
const GIRDLE: f32 = 0.4;
const DENSITY: f32 = 2.1;

// The facets, by how steep their ring is and how far from the middle: the normal, and in w how far out it is.
fn facet(i: u32) -> vec4<f32> {
    if (i == 48u) { return vec4<f32>(0.0, 0.0, 1.0, 0.34); }
    let ring = i / 8u;
    // Rise of the normal toward the eye, distance, and whether the ring is half a step round.
    // Stars, crown, upper girdle, girdle, and two below.
    let of_ring = array<vec3<f32>, 6>(
        vec3<f32>(0.91, 0.468, 0.5), vec3<f32>(0.795, 0.66, 0.0), vec3<f32>(0.68, 0.768, 0.5),
        vec3<f32>(0.0, 1.0, 0.25), vec3<f32>(-0.735, 0.648, 0.0), vec3<f32>(-0.7, 0.705, 0.5));
    let r = of_ring[ring];
    let turn = (f32(i % 8u) + r.z) * 0.7853982;
    let flat = sqrt(1.0 - r.x * r.x);
    return vec4<f32>(cos(turn) * flat, sin(turn) * flat, r.x, r.y);
}

// What the ray through `uv` brings, and in w how much of it is there.
fn seen_in(uv: vec2<f32>, in: EffectInput, p: Params) -> vec4<f32> {
    let axes = posed(vec2<f32>(p.turnX, p.turnY) + swayed(in, p.sway));
    let eye = EYE_OF_THING * axes / GIRDLE;
    let toward = eye_through(uv, in.size) * axes;

    var enters = -1e3;
    var leaves = 1e3;
    var entered = vec3<f32>(0.0);
    for (var i = 0u; i < 49u; i++) {
        let f = facet(i);
        let speed = dot(f.xyz, toward);
        let t = (f.w - dot(f.xyz, eye)) / select(speed, 1e-6, abs(speed) < 1e-6);
        if (speed < 0.0) {
            if (t > enters) { enters = t; entered = f.xyz; }
        } else {
            leaves = min(leaves, t);
        }
    }
    let aa = in.pixel.x / GIRDLE * 1.2;
    let alpha = smoothstep(-aa, aa, leaves - enters);
    if (alpha <= 0.0) { return vec4<f32>(0.0); }
    let start = eye + toward * enters;

    let along = 0.5 + (start.x - start.y * 0.5) / 3.2;
    let rank = rank_at(p.rank, along);
    let filmed = saturate(rank.x - 2.0);
    let stone = of_rank(rank.x, vec3<f32>(0.97, 0.98, 1.0), vec3<f32>(0.1, 0.34, 0.93), vec3<f32>(1.0, 0.72, 0.16), vec3<f32>(0.98, 0.86, 0.95));

    let meets = saturate(-dot(toward, entered));
    let f0 = pow((DENSITY - 1.0) / (DENSITY + 1.0), 2.0);
    let back = f0 + (1.0 - f0) * pow(1.0 - meets, 5.0);
    let mirrored = axes * reflect(toward, entered);
    var light = studio(mirrored, 0.02) * back * 0.9;

    var at = start;
    var way = refract(toward, entered, 1.0 / DENSITY);
    var left = vec3<f32>(1.0 - back);
    let apart = 0.03 + 0.14 * p.fire;
    for (var bounce = 0u; bounce < 6u; bounce++) {
        var gone = 1e3;
        var out = vec3<f32>(0.0, 0.0, -1.0);
        for (var i = 0u; i < 49u; i++) {
            let f = facet(i);
            let speed = dot(f.xyz, way);
            if (speed > 1e-4) {
                let t = (f.w - dot(f.xyz, at)) / speed;
                if (t < gone) { gone = t; out = f.xyz; }
            }
        }
        gone = max(gone, 0.0);
        left *= pow(stone, vec3<f32>(gone * 0.85));
        let c = saturate(dot(way, out));
        let bent = 1.0 - DENSITY * DENSITY * (1.0 - c * c);
        if (bent > 0.0) {
            let goes = 1.0 - (f0 + (1.0 - f0) * pow(1.0 - sqrt(bent), 5.0));
            // Red is bent less than green, and blue more: that is its fire.
            let g = refract(way, -out, DENSITY);
            let r = refract(way, -out, DENSITY - apart);
            let b = refract(way, -out, DENSITY + apart);
            let room = vec3<f32>(studio(axes * r, 0.03).r, studio(axes * g, 0.03).g, studio(axes * select(b, g, dot(b, b) < 0.5), 0.03).b);
            // The room below is dark, but a stone lies on something light.
            let floor = vec3<f32>(0.1, 0.11, 0.13) * (0.5 + 0.5 * sin(at.x * 7.0 + at.y * 5.0));
            let tone = mix(vec3<f32>(1.0), 0.25 + 1.5 * film_tone(dot(way, vec3<f32>(0.9, 0.7, 0.5)) + f32(bounce) * 0.21), filmed);
            light += left * goes * (room * 1.35 + floor) * tone;
            left *= 1.0 - goes;
        }
        if (max(left.r, max(left.g, left.b)) < 0.03) { break; }
        at += way * gone;
        way = reflect(way, -out);
    }
    light += left * vec3<f32>(0.12) * mix(vec3<f32>(1.0), film_tone(way.x + way.y), filmed);
    light += vec3<f32>(1.0, 0.97, 0.9) * rank.y * 1.2;
    return vec4<f32>(shown(light), alpha);
}

// Two rays to a pixel: the edges in it are many, and have no outline to be smoothed by.
fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let off = in.pixel * vec2<f32>(0.25, 0.25);
    let a = seen_in(in.uv - off, in, p);
    let b = seen_in(in.uv + off, in, p);
    return vec4<f32>((a.rgb * a.a + b.rgb * b.a) / max(a.a + b.a, 1e-4), (a.a + b.a) * 0.5);
}
