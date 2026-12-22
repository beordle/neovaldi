import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

const out = process.argv[2];
if (!out) throw new Error('Pass an output directory.');
mkdirSync(out, { recursive: true });
const load = name => readFileSync(new URL(name, import.meta.url), 'utf8');
const write = (name, code) => writeFileSync(path.join(out, name), code);
const sky = load('sky.inc');
const glass = load('glass.inc');
const gl = code => code.replace(/\bfloat2x2\b/g, 'mat2').replace(/\bfloat([234])\b/g, 'vec$1');
const fragment = '#version 300 es\nprecision highp float;\nin vec2 uv;\nout vec4 fragment;\n';
write('fullscreen.vert', `#version 300 es
out vec2 uv;
void main() {
    vec2 xy = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
    uv = vec2(xy.x, 1.0 - xy.y);
    gl_Position = vec4(xy * 2.0 - 1.0, 0.0, 1.0);
}
`);
write('sky.frag', fragment + gl(sky) + `
uniform vec4 scene;
void main() {
    fragment = vec4(skyColor(uv * scene.xy, scene.xy, scene.z, scene.w), 1.0);
}
`);
write('glass.frag', fragment + `
uniform sampler2D skyTexture;
uniform vec2 size;
uniform vec4 panes[3];
uniform float refraction;
uniform vec4 effect;
#define TEXTURE_PARAMETER
#define TEXTURE_ARGUMENT
#define SAMPLE_SKY(p) texture(skyTexture, vec2((p).x, 1.0 - (p).y)).rgb
` + gl(glass) + `
void main() {
    fragment = vec4(composite(uv, size, panes[0], panes[1], panes[2], refraction, effect), 1.0);
}
`);
write('Skyglass.metal', `
#include <metal_stdlib>
using namespace metal;
struct Vertex { float4 position [[position]]; float2 uv; };
vertex Vertex fullscreen(uint id [[vertex_id]]) {
    float2 xy = float2(float((id << 1u) & 2u), float(id & 2u));
    return Vertex{float4(xy * 2.0 - 1.0, 0.0, 1.0), float2(xy.x, 1.0 - xy.y)};
}
` + sky + `
fragment half4 skyFragment(Vertex inData [[stage_in]], constant float4 &scene [[buffer(0)]]) {
    return half4(half3(skyColor(inData.uv * scene.xy, scene.xy, scene.z, scene.w)), 1.0h);
}
constexpr sampler skySampler(coord::normalized, address::clamp_to_edge, filter::linear);
#define lessThan(a,b) ((a) < (b))
#define greaterThan(a,b) ((a) > (b))
#define TEXTURE_PARAMETER , texture2d<float> skyTexture
#define TEXTURE_ARGUMENT , skyTexture
#define SAMPLE_SKY(p) skyTexture.sample(skySampler, p).rgb
` + glass + `
fragment half4 glassFragment(Vertex inData [[stage_in]],
                             constant float4 *state [[buffer(0)]],
                             texture2d<float> skyTexture [[texture(0)]]) {
    float3 color = composite(inData.uv, state[0].xy, state[1], state[2], state[3], state[0].z, state[4], skyTexture);
    return half4(half3(color), 1.0h);
}
`);
