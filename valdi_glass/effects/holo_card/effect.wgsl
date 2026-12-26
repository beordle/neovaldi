// The foil answers to how the card leans: with the device, and to where a finger presses it.

const TAU: f32 = 6.2831853;

// 0 to 1, the same for a whole number on every GPU.
fn grain(cell: vec2<f32>, salt: u32) -> f32 {
    let at = vec2<u32>(vec2<i32>(cell));
    var h = at.x * 0x9E3779B1u + at.y * 0x85EBCA77u + salt * 0xC2B2AE3Du;
    h = (h ^ (h >> 15u)) * 0x2C1B3C6Du;
    h = (h ^ (h >> 12u)) * 0x297A2D39u;
    return f32((h ^ (h >> 15u)) >> 8u) / 16777215.0;
}

fn rainbow(t: f32) -> vec3<f32> {
    return vec3<f32>(0.5) + 0.5 * cos(TAU * (vec3<f32>(t) + vec3<f32>(0.0, 0.33, 0.67)));
}

// Wide bands that wind across the card.
fn aurora(at: vec2<f32>, lean: vec2<f32>) -> vec3<f32> {
    let wind = 0.10 * sin(at.y * 5.0 + lean.x * 2.5) + 0.06 * sin(at.x * 9.0 - lean.y * 3.0);
    let along = dot(at, vec2<f32>(0.55, 0.8)) + wind + dot(lean, vec2<f32>(0.55, 0.4));
    let band = 0.5 + 0.5 * cos(TAU * along * 1.5);
    return rainbow(along * 1.1) * (0.25 + 0.75 * band * band);
}

// Splinters of mirror, each lying its own way and lit when the card leans towards it.
fn shatter(at: vec2<f32>, lean: vec2<f32>, pixel: f32) -> vec3<f32> {
    let p = at * 7.0;
    let cell = floor(p);
    var nearest = 9.0;
    var second = 9.0;
    var id = vec2<f32>(0.0);
    for (var y = 0; y < 3; y++) {
        for (var x = 0; x < 3; x++) {
            let c = cell + vec2<f32>(f32(x), f32(y)) - vec2<f32>(1.0);
            let d = length(c + vec2<f32>(grain(c, 1u), grain(c, 2u)) - p);
            if (d < nearest) {
                second = nearest;
                nearest = d;
                id = c;
            } else if (d < second) {
                second = d;
            }
        }
    }
    let facing = vec2<f32>(grain(id, 3u), grain(id, 4u)) * 2.0 - vec2<f32>(1.0);
    let lit = pow(0.5 + 0.5 * cos(TAU * (dot(facing, lean) * 0.9 + grain(id, 5u))), 3.0);
    let edge = 1.0 - smoothstep(0.0, 0.05 + pixel * 7.0, second - nearest);
    let across = dot(p - id, facing) * 0.16;
    return rainbow(grain(id, 6u) + dot(lean, facing) * 0.6 + across) * (0.12 + 1.1 * lit) + vec3<f32>(edge * (0.25 + 0.5 * lit));
}

// Dust and stars in three depths, that move against each other and glint one after another.
fn galaxy(at: vec2<f32>, lean: vec2<f32>, pixel: f32) -> vec3<f32> {
    var light = rainbow(length(at - vec2<f32>(0.5, 0.7)) * 1.1 - dot(lean, vec2<f32>(0.4, 0.3)))
        * (0.10 + 0.26 * pow(0.5 + 0.5 * sin(at.x * 6.0 + at.y * 4.0 + lean.x * 3.0), 2.0));
    for (var i = 0; i < 3; i++) {
        let depth = f32(i);
        let p = at * (6.0 + depth * 5.0) + lean * (0.5 - depth * 0.25);
        let cell = floor(p);
        let salt = 10u + u32(i) * 7u;
        let size = 0.10 + 0.34 * grain(cell, salt) * grain(cell, salt);
        let middle = vec2<f32>(0.5) + (vec2<f32>(grain(cell, salt + 1u), grain(cell, salt + 2u)) - vec2<f32>(0.5)) * (1.0 - 2.0 * size);
        let d = abs(p - cell - middle) / size;
        // Four points: the nearer to an axis, the further it reaches.
        let ray = max(0.0, 1.0 - sqrt(d.x) - sqrt(d.y));
        let glow = max(0.0, 1.0 - length(d));
        let glint = pow(0.5 + 0.5 * cos(TAU * (grain(cell, salt + 3u) + lean.x * 0.8 + lean.y * 0.6)), 4.0);
        light += mix(vec3<f32>(1.0), rainbow(grain(cell, salt + 4u) + lean.x * 0.5), 0.6) * (ray * 2.6 + glow * glow * 0.5) * (0.15 + 1.6 * glint);
    }
    return light;
}

// Rings engraved around three middles, of gold.
fn gold(at: vec2<f32>, lean: vec2<f32>, pixel: f32) -> vec3<f32> {
    let off = at - vec2<f32>(0.5, 0.62);
    let turn = atan2(off.y, off.x);
    let ring = length(off) * 26.0 + 0.8 * sin(turn * 8.0 + length(off) * 9.0);
    // Where the rings would be finer than the screen can show, their mean.
    let clear = 1.0 - smoothstep(0.2, 0.6, pixel * 26.0);
    let groove = mix(0.5, 0.5 + 0.5 * cos(TAU * ring), clear);
    let lit = pow(abs(cos(turn - atan2(lean.y + 0.35, lean.x + 0.25))), 6.0);
    let sheen = pow(0.5 + 0.5 * cos(TAU * (dot(at, vec2<f32>(0.6, 0.5)) + lean.x * 0.7 + lean.y * 0.5)), 4.0);
    return vec3<f32>(1.0, 0.66, 0.20) * (0.16 + groove * (0.35 * lit + 0.75 * sheen) + 0.45 * sheen * lit)
        + vec3<f32>(1.0, 0.92, 0.7) * pow(groove * sheen, 3.0) * 0.6;
}

// Fine bars ruled in lozenges, that split the light.
fn prism(at: vec2<f32>, lean: vec2<f32>, pixel: f32) -> vec3<f32> {
    let p = vec2<f32>(at.x + at.y, at.x - at.y) * 5.0;
    let tile = floor(p);
    let odd = fract((tile.x + tile.y) * 0.5) > 0.25;
    let f = fract(p);
    let across = select(f.x, f.y, odd);
    let clear = 1.0 - smoothstep(0.2, 0.6, pixel * 5.0 * 1.4 * 9.0);
    let bars = mix(0.6, 0.6 + 0.4 * cos(TAU * across * 9.0), clear);
    let way = select(vec2<f32>(0.9, 0.5), vec2<f32>(-0.6, 0.8), odd);
    let lit = pow(0.5 + 0.5 * cos(TAU * (dot(lean, way) * 0.7 + dot(tile, vec2<f32>(0.13, 0.09)))), 2.0);
    let edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
    return rainbow(across * 0.5 + dot(lean, way) + dot(at, vec2<f32>(0.4, 0.3))) * bars * (0.15 + 0.95 * lit)
        + vec3<f32>(0.35 * lit * (1.0 - smoothstep(0.0, 0.03 + pixel * 7.0, edge)));
}

fn effect(in: EffectInput, p: Params) -> vec4<f32> {
    let print = image(in.uv);
    let at = in.uv * in.size / in.size.x;
    let pixel = in.pixel.x;
    let lean = clamp(in.tilt + (in.touch.xy - vec2<f32>(0.5)) * 2.0 * in.touch.z, vec2<f32>(-1.4), vec2<f32>(1.4));

    var foil: vec3<f32>;
    switch p.finish {
        case FINISH_SHATTER: { foil = shatter(at, lean, pixel); }
        case FINISH_GALAXY: { foil = galaxy(at, lean, pixel); }
        case FINISH_GOLD: { foil = gold(at, lean, pixel); }
        case FINISH_PRISM: { foil = prism(at, lean, pixel); }
        default: { foil = aurora(at, lean); }
    }

    // The ink lets the foil through where it is light, and the foil wakes as the card leaves rest.
    let luma = dot(print.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let awake = 0.5 + 0.5 * min(length(lean) * 1.4, 1.0);
    let through = p.shine * awake * (0.24 + 0.76 * smoothstep(0.02, 0.65, luma));
    var light = print.rgb * (1.0 - 0.45 * through) + foil * through * 0.66 + print.rgb * foil * through * 1.1;

    // The lamp over it, opposite to where it is pressed down, and the shade away from it.
    let lamp = length((in.uv - vec2<f32>(0.5) + lean * 0.42) * in.size / in.size.x);
    let shown = p.shine * min(length(lean) * 1.6, 1.0);
    light = light * (1.0 - 0.45 * shown * smoothstep(0.25, 1.2, lamp))
        + (print.rgb * 0.7 + foil * 0.35 + vec3<f32>(0.07)) * shown * exp(-lamp * lamp * 4.5);

    // One bar of light from corner to corner.
    let bar = (dot(in.uv, vec2<f32>(0.62, 0.38)) - mix(-0.35, 1.35, p.sweep)) / 0.13;
    let swept = exp(-bar * bar) * smoothstep(0.0, 0.06, p.sweep) * (1.0 - smoothstep(0.94, 1.0, p.sweep));
    light += (vec3<f32>(0.35) + print.rgb * 0.6 + foil * 0.8) * swept;
    return vec4<f32>(light, print.a);
}
