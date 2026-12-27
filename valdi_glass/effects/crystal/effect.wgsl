// A block of glass with its edges and corners cut off, and a picture in the middle of it. The ray of
// the eye is bent going in, and then followed from face to face: at each a part of it leaves, and
// the rest goes on inside. What it meets of the picture on the way, it sees. `image2` is engraved
// in the same plane, by its alpha: there is room for a line under the picture.

const FILLS: f32 = 0.74;
const DENSITY: f32 = 1.5;
// How far inside the block the picture ends: around it, there is nothing but glass.
const CLEAR: f32 = 0.062;
// The normals of the block, each for a face and the one across from it.
const FACES = array<vec3<f32>, 13>(
    vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(0.0, 0.0, 1.0),
    vec3<f32>(0.70711, 0.70711, 0.0), vec3<f32>(0.70711, -0.70711, 0.0), vec3<f32>(0.70711, 0.0, 0.70711),
    vec3<f32>(0.70711, 0.0, -0.70711), vec3<f32>(0.0, 0.70711, 0.70711), vec3<f32>(0.0, 0.70711, -0.70711),
    vec3<f32>(0.57735, 0.57735, 0.57735), vec3<f32>(0.57735, 0.57735, -0.57735),
    vec3<f32>(0.57735, -0.57735, 0.57735), vec3<f32>(0.57735, -0.57735, -0.57735));

struct Through {
    enters: f32,
    leaves: f32,
    entered: vec3<f32>, // the face it comes in by, facing out
    left: vec3<f32>,    // and the one it goes out by
};
fn through(eye: vec3<f32>, toward: vec3<f32>, half_size: vec3<f32>, bevel: f32) -> Through {
    var way = Through(-1e3, 1e3, vec3<f32>(0.0), vec3<f32>(0.0));
    for (var i = 0u; i < 13u; i++) {
        let n = FACES[i];
        let cut = select(select(bevel * 1.9, bevel, i < 9u), 0.0, i < 3u);
        let far = dot(abs(n), half_size) - cut;
        let speed = dot(n, toward);
        let middle = -dot(n, eye) / select(speed, 1e-6, abs(speed) < 1e-6);
        let half_way = far / max(abs(speed), 1e-6);
        let out = n * sign(speed);
        if (middle - half_way > way.enters) { way.enters = middle - half_way; way.entered = -out; }
        if (middle + half_way < way.leaves) { way.leaves = middle + half_way; way.left = out; }
    }
    return way;
}

// How much of the light a face throws back, for a ray that meets it at `cosine` and goes on at `on`.
fn thrown_back(cosine: f32, on: f32, into: f32) -> f32 {
    let a = (cosine - into * on) / (cosine + into * on);
    let b = (into * cosine - on) / (into * cosine + on);
    return 0.5 * (a * a + b * b);
}

// What the ray through `uv` brings, and in w how much of it is there. Not multiplied by it.
fn seen_through(uv: vec2<f32>, in: EffectInput, p: Params) -> vec4<f32> {
    let tall = in.size.y / in.size.x;
    let half_size = vec3<f32>(FILLS * 0.5, FILLS * 0.5 * tall, p.thickness * 0.5);
    let axes = posed(vec2<f32>(p.turnX, p.turnY) + swayed(in, p.sway));
    let eye = EYE_OF_THING * axes;
    let toward = eye_through(uv, in.size) * axes;
    let first = through(eye, toward, half_size, p.bevel);
    // How far inside its outline the ray is: it is shorter in the block the nearer to the edge.
    let chord = first.leaves - first.enters;
    let aa = in.pixel.x * 1.2;
    let alpha = smoothstep(-aa, aa, chord);
    if (alpha <= 0.0) { return vec4<f32>(0.0); }
    let start = eye + toward * first.enters;

    let along = 0.5 + (start.x - start.y * 0.5) / 1.3;
    let rank = rank_at(p.rank, along);
    // What a width of the glass leaves of each colour.
    let glass = of_rank(rank.x, vec3<f32>(0.9, 0.97, 0.96), vec3<f32>(0.3, 0.29, 0.34), vec3<f32>(0.98, 0.52, 0.11), vec3<f32>(0.9, 0.88, 0.98));

    let meets = saturate(-dot(toward, first.entered));
    let on = sqrt(1.0 - (1.0 - meets * meets) / (DENSITY * DENSITY));
    let back = thrown_back(meets, on, DENSITY);
    let mirrored = axes * reflect(toward, first.entered);
    // The finest of the four has a film over it, which throws back one colour here and another there.
    let filmed = saturate(rank.x - 2.0);
    let film = film_tone(meets * 1.7 + (start.x + start.y) * 0.9 + mirrored.x * 0.3);
    var light = studio(mirrored, 0.02) * back * mix(vec3<f32>(1.25), film * 2.4, filmed) + film * filmed * 0.035;

    var at = start;
    var way = refract(toward, first.entered, 1.0 / DENSITY);
    var left = vec3<f32>(1.0 - back);
    var clear = 0.0;
    for (var i = 0u; i < 6u; i++) {
        let inside = through(at, way, half_size, p.bevel);
        let gone = max(inside.leaves, 0.0);
        let end = at + way * gone;
        // The picture is met where the ray crosses the middle.
        let crosses = -at.z / select(way.z, 1e-6, abs(way.z) < 1e-6);
        if (crosses > 1e-4 && crosses < gone) {
            let seen = at + way * crosses;
            let on_picture = abs(seen.xy) - half_size.xy + CLEAR;
            let inside_picture = 1.0 - smoothstep(-0.002, 0.002, max(on_picture.x, on_picture.y));
            let ink = image((seen.xy / (half_size.xy - CLEAR)) * 0.5 + 0.5);
            let covers = ink.a * inside_picture;
            light += left * pow(glass, vec3<f32>(crosses * 2.0)) * ink.rgb * covers * 0.98;
            left *= 1.0 - covers;
            // Ground glass, white by whatever light there is.
            let cut = image2(seen.xy / half_size.xy * 0.5 + 0.5).a * 0.85;
            light += left * cut * 0.8;
            left *= 1.0 - cut;
        }
        left *= pow(glass, vec3<f32>(gone * 2.0));
        // It leaves by the face it comes to, or as much of it as that face lets go.
        let n = -inside.left;
        let c = saturate(-dot(way, n));
        let bent = 1.0 - DENSITY * DENSITY * (1.0 - c * c);
        var kept = 1.0;
        if (bent > 0.0) {
            kept = thrown_back(c, sqrt(bent), 1.0 / DENSITY);
            // Each colour is bent by its own amount.
            let red = axes * refract(way, n, DENSITY - 0.035);
            let green = axes * refract(way, n, DENSITY);
            let blue = axes * refract(way, n, DENSITY + 0.035);
            let room = vec3<f32>(studio(red, 0.05).r, studio(green, 0.05).g, studio(select(blue, green, dot(blue, blue) < 0.5), 0.05).b);
            // Out of its back, the page itself is seen, as much as the glass lets it.
            let behind = smoothstep(0.1, 0.8, -green.z);
            light += left * (1.0 - kept) * room * mix(1.0, 0.35, behind);
            clear += dot(left, vec3<f32>(0.333)) * (1.0 - kept) * behind;
        }
        left *= kept;
        if (max(left.r, max(left.g, left.b)) < 0.02) { break; }
        way = reflect(way, n);
        at = end + n * 1e-4;
    }

    light += mix(vec3<f32>(0.9, 0.95, 1.0), film, 0.4) * rank.y * 1.2;
    let solid = 1.0 - 0.8 * saturate(clear);
    return vec4<f32>(shown(light) / solid, alpha * solid);
}

// The edges in it, seen through others, have no outline to be smoothed by. So there are four rays to a pixel.
fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    var sum = vec4<f32>(0.0);
    for (var i = 0u; i < 4u; i++) {
        let corner = vec2<f32>(f32(i & 1u), f32(i >> 1u)) - 0.5;
        let seen = seen_through(in.uv + (corner * 0.5 + vec2<f32>(-corner.y, corner.x) * 0.25) * in.pixel, in, p);
        sum += vec4<f32>(seen.rgb * seen.a, seen.a);
    }
    return vec4<f32>(sum.rgb / max(sum.a, 1e-4), sum.a * 0.25);
}
