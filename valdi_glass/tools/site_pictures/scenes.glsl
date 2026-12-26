#version 300 es
// The opening pictures of the made-up sites, one scene each, marched through distance fields.
precision highp float;
uniform vec2 uSize;
uniform int uScene;
uniform float uRise; // How far up the picture is moved, in its widths.
uniform vec2 uShift; // Within a pixel, for the average of many frames.
out vec4 outColor;

const float PI = 3.14159265;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float s = 0.0, a = 0.5; for (int i = 0; i < 5; i++) { s += a * noise(p); p = p * 2.03 + 7.1; a *= 0.5; } return s; }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }
float box(vec3 p, vec3 b, float r) { vec3 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r; }
float cyl(vec3 p, float h, float r, float e) { vec2 d = abs(vec2(length(p.xz), p.y)) - vec2(r, h) + e; return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - e; }
float torus(vec3 p, vec2 t) { return length(vec2(length(p.xz) - t.x, p.y)) - t.y; }

vec2 near(vec2 a, vec2 b) { return a.x < b.x ? a : b; }

// A vase: a radius for each height.
float vase(vec3 p, float h, float a, float b, float c) {
  float t = clamp(p.y / h, 0.0, 1.0);
  float r = mix(a, b, smoothstep(0.0, 0.45, t)); r = mix(r, c, smoothstep(0.5, 0.86, t)); r += 0.06 * smoothstep(0.9, 1.0, t);
  float d = (length(p.xz) - r) * 0.6;
  float shell = abs(d) - 0.02;
  return max(shell, max(-p.y, p.y - h)) - 0.012;
}

vec2 map(vec3 p) {
  vec2 r = vec2(1e5, 0.0);
  if (uScene == 0) { // Arches, steps and a ball.
    r = vec2(p.y, 1.0);
    r = near(r, vec2(p.z * -1.0 + 2.4, 1.0));
    vec3 q = p - vec3(0.35, 1.05, 0.9);
    float outer = max(box(q, vec3(0.85, 1.5, 0.32), 0.03), -1e5);
    float arch = min(max(length(vec2(q.x, q.y - 0.55)) - 0.55, abs(q.z) - 0.5), box(q - vec3(0, -0.6, 0), vec3(0.55, 1.15, 0.5), 0.0));
    r = near(r, vec2(max(outer, -arch), 2.0));
    for (int i = 0; i < 3; i++) { float f = float(i); r = near(r, vec2(box(p - vec3(-0.85, 0.14 + f * 0.27, 0.55 + f * 0.3), vec3(0.62, 0.14 + f * 0.0, 0.5), 0.02), 3.0)); }
    r = near(r, vec2(length(p - vec3(0.33, 0.45, 0.35)) - 0.45, 4.0));
    r = near(r, vec2(length(p - vec3(-0.95, 1.12, 1.05)) - 0.29, 5.0));
  } else if (uScene == 1) { // A speaker: rings around a dark dome.
    r = vec2(p.y + 1.35, 1.0);
    vec3 q = p; q.yz = rot(1.25) * q.yz; q.xy = rot(0.0) * q.xy;
    r = near(r, vec2(torus(q, vec2(1.02, 0.2)), 2.0));
    r = near(r, vec2(torus(q - vec3(0, -0.06, 0), vec2(0.76, 0.028)), 3.0));
    float cone = max(abs(q.y + 0.16 - 0.14 * length(q.xz)) - 0.03, length(q.xz) - 0.9);
    r = near(r, vec2(cone, 4.0));
    r = near(r, vec2(length(q - vec3(0, -0.1, 0)) - 0.3, 2.0));
  } else if (uScene == 2) { // A bottle of scent on a stone.
    r = vec2(p.y + 0.02 * sin(p.x * 5.0 + 2.0 * sin(p.z * 3.0)), 1.0);
    r = near(r, vec2(cyl(p - vec3(0, 0.16, 0), 0.16, 1.02, 0.05), 2.0));
    vec3 q = p - vec3(0, 1.0, 0); q.xz = rot(0.42) * q.xz;
    r = near(r, vec2(box(q, vec3(0.5, 0.64, 0.24), 0.12), 3.0));
    r = near(r, vec2(cyl(q - vec3(0, 0.72, 0), 0.08, 0.14, 0.02), 5.0));
    r = near(r, vec2(cyl(q - vec3(0, 0.98, 0), 0.2, 0.22, 0.03), 4.0));
    r = near(r, vec2(length(p - vec3(0.86, 0.47, -0.42)) - 0.17, 4.0));
  } else if (uScene == 3) { // A flower.
    vec3 q = p; q.yz = rot(-0.95) * q.yz; q.xz = rot(0.3) * q.xz;
    float d = 1e5;
    for (int ring = 0; ring < 4; ring++) {
      float f = float(ring); float n = 9.0 - f; float a = atan(q.z, q.x) + f * 0.37;
      float s = 2.0 * PI / n; a = mod(a + s * 0.5, s) - s * 0.5;
      float l = length(q.xz); vec3 u = vec3(cos(a) * l, q.y, sin(a) * l);
      float reach = 0.88 - f * 0.2; u -= vec3(reach * 0.75, 0.1 + f * 0.13, 0);
      u.xy = rot(0.3 + f * 0.27) * u.xy; u.y -= 0.5 * u.x * u.x + 0.35 * u.z * u.z;
      float e = (length(u / vec3(0.56 - f * 0.08, 0.045, 0.34 - f * 0.05)) - 1.0) * 0.045;
      r = near(r, vec2(e, 1.0 + f * 0.2));
    }
    r = near(r, vec2(length(q - vec3(0, 0.44, 0)) - 0.15 + 0.012 * sin(q.x * 90.0) * sin(q.z * 90.0) * sin(q.y * 90.0), 4.0));
    r.x *= 0.55;
  } else if (uScene == 4) { // A planet and its ring.
    r = vec2(length(p) - 1.05, 1.0);
    vec3 q = p; q.xy = rot(0.42) * q.xy; q.yz = rot(-0.28) * q.yz; float l = length(q.xz);
    r = near(r, vec2(max(abs(q.y) - 0.004, max(1.32 - l, l - 2.05)), 2.0));
    r = near(r, vec2(length(p - vec3(-1.0, 1.35, -0.6)) - 0.13, 3.0));
  } else if (uScene == 6) { // Liquid metal.
    float d = 1e5;
    for (int i = 0; i < 7; i++) { float f = float(i); vec3 c = vec3(sin(f * 2.4) * 0.72, cos(f * 1.7) * 0.78, sin(f * 3.1) * 0.4); d = smin(d, length(p - c) - (0.36 + 0.14 * sin(f * 5.0)), 0.55); }
    r = vec2(d * 0.8, 1.0);
  } else if (uScene == 7) { // A can among limes.
    r = vec2(p.y, 1.0);
    vec3 q = p - vec3(0, 0.98, 0); q.xy = rot(-0.1) * q.xy;
    r = near(r, vec2(cyl(q, 0.88, 0.45, 0.1), 2.0));
    r = near(r, vec2(torus(q - vec3(0, 0.87, 0), vec2(0.36, 0.028)), 4.0));
    for (int i = 0; i < 6; i++) { float f = float(i); float a = f * 1.13 + 0.5; float s = 0.27 + 0.07 * sin(f * 7.0); r = near(r, vec2(length((p - vec3(cos(a) * 0.98, s, sin(a) * 0.72 - 0.1)) * vec3(1, 1.05, 1)) - s, 3.0)); }
  } else if (uScene == 8) { // Vases.
    r = vec2(p.y, 1.0);
    r = near(r, vec2(vase(p - vec3(-0.62, 0, 0.35), 1.75, 0.25, 0.46, 0.15), 2.0));
    r = near(r, vec2(vase(p - vec3(0.5, 0, 0.1), 1.05, 0.28, 0.6, 0.27), 3.0));
    r = near(r, vec2(vase(p - vec3(-0.16, 0, -0.62), 0.58, 0.16, 0.31, 0.2), 4.0));
  }
  return r;
}

vec3 normalAt(vec3 p) {
  vec2 e = vec2(0.0008, -0.0008);
  return normalize(e.xyy * map(p + e.xyy).x + e.yyx * map(p + e.yyx).x + e.yxy * map(p + e.yxy).x + e.xxx * map(p + e.xxx).x);
}
float shadow(vec3 p, vec3 l, float k) {
  float s = 1.0, t = 0.02;
  for (int i = 0; i < 60; i++) { float d = map(p + l * t).x; s = min(s, k * d / t); t += clamp(d, 0.012, 0.18); if (s < 0.003 || t > 6.0) break; }
  s = clamp(s, 0.0, 1.0); return s * s * (3.0 - 2.0 * s);
}
float hidden(vec3 p, vec3 n) { float o = 0.0, s = 1.0; for (int i = 1; i < 6; i++) { float h = 0.055 * float(i); o += (h - map(p + n * h).x) * s; s *= 0.72; } return clamp(1.0 - 1.9 * o, 0.0, 1.0); }

vec3 sky(vec3 d) {
  float up = d.y * 0.5 + 0.5;
  if (uScene == 0) return mix(vec3(0.95, 0.72, 0.56), vec3(1.0, 0.9, 0.8), up);
  if (uScene == 1) return mix(vec3(0.02, 0.02, 0.028), vec3(0.07, 0.065, 0.08), up);
  if (uScene == 2) return mix(vec3(0.48, 0.24, 0.13), vec3(0.98, 0.76, 0.52), smoothstep(0.1, 0.9, up));
  if (uScene == 3) return mix(vec3(0.52, 0.06, 0.2), vec3(0.98, 0.55, 0.62), smoothstep(0.2, 0.8, up));
  if (uScene == 4) return vec3(0.012, 0.014, 0.04);
  if (uScene == 6) return mix(vec3(0.78, 0.8, 0.9), vec3(0.97, 0.96, 0.98), up);
  if (uScene == 7) return mix(vec3(0.55, 0.75, 0.16), vec3(0.88, 0.95, 0.5), up);
  return mix(vec3(0.72, 0.78, 0.86), vec3(0.94, 0.95, 0.97), up);
}
// The studio: what is seen in anything that shines.
vec3 studio(vec3 d) {
  vec3 c = sky(d) * 0.7;
  float left = smoothstep(0.32, 0.2, abs(d.x + 0.72)) * smoothstep(0.75, 0.55, abs(d.y - 0.25));
  float top = smoothstep(0.75, 0.9, d.y);
  float right = smoothstep(0.1, 0.05, abs(d.x - 0.86)) * smoothstep(0.8, 0.6, abs(d.y));
  if (uScene == 1) return c + vec3(1.0, 0.85, 0.7) * left * 1.3 + vec3(1.0, 0.36, 0.1) * right * 2.2 + top * 0.35;
  if (uScene == 4) return c;
  if (uScene == 6) {
    vec3 bands = 0.5 + 0.5 * cos(6.0 * d.y + 3.0 * d.x + vec3(0.0, 1.6, 3.2));
    return mix(vec3(0.05, 0.05, 0.12), vec3(1.0), smoothstep(-0.25, 0.55, sin(d.y * 5.5 + d.x * 3.0))) * 0.75 + bands * vec3(0.35, 0.18, 0.5) + left * 0.8;
  }
  return c + (left * 1.5 + top * 1.1 + right);
}

struct Surface { vec3 color; float shine; float gloss; };
Surface surfaceAt(float m, vec3 p, vec3 n) {
  Surface s = Surface(vec3(0.8), 0.04, 30.0);
  if (uScene == 0) {
    if (m < 1.5) s.color = vec3(0.93, 0.66, 0.5); else if (m < 2.5) s.color = vec3(0.83, 0.36, 0.22); else if (m < 3.5) s.color = vec3(0.96, 0.84, 0.72);
    else if (m < 4.5) { s.color = vec3(0.09, 0.28, 0.31); s.shine = 0.25; } else { s.color = vec3(0.98, 0.72, 0.2); s.shine = 0.2; }
  } else if (uScene == 1) {
    if (m < 1.5) { s.color = vec3(0.012); s.shine = 0.32; } else if (m < 2.5) { s.color = vec3(0.018); s.shine = 0.55; } else if (m < 3.5) s.color = vec3(12.0, 3.4, 0.7);
    else { s.color = vec3(0.03) * (0.6 + 0.4 * sin(length(p) * 130.0)); s.shine = 0.12; }
  } else if (uScene == 2) {
    if (m < 1.5) { s.color = vec3(0.6, 0.31, 0.18); s.shine = 0.3; } else if (m < 2.5) { s.color = mix(vec3(0.86, 0.72, 0.6), vec3(0.6, 0.42, 0.32), smoothstep(0.45, 0.62, fbm(p.xz * 3.0 + p.y * 2.0))); s.shine = 0.06; }
    else if (m < 3.5) { s.color = mix(vec3(1.0, 0.5, 0.12), vec3(0.72, 0.18, 0.03), smoothstep(0.6, 1.5, p.y)); s.shine = 0.42; }
    else if (m < 4.5) { s.color = vec3(0.08, 0.04, 0.03); s.shine = 0.4; } else { s.color = vec3(0.95, 0.72, 0.38); s.shine = 0.7; }
  } else if (uScene == 3) {
    if (m < 3.0) { s.color = mix(vec3(1.0, 0.2, 0.4), vec3(1.0, 0.78, 0.8), clamp(length(p) * 1.0 - 0.15, 0.0, 1.0)); s.shine = 0.03; } else { s.color = vec3(1.0, 0.75, 0.18); s.shine = 0.08; }
  } else if (uScene == 4) {
    if (m < 1.5) { vec3 q = p; q.xy = rot(0.42) * q.xy; float b = q.y * 4.0 + 0.7 * fbm(q.xz * 2.0 + q.y * 3.0); s.color = mix(vec3(0.9, 0.5, 0.3), vec3(0.35, 0.2, 0.62), 0.5 + 0.5 * sin(b * 2.1)); s.color = mix(s.color, vec3(1.0, 0.86, 0.7), smoothstep(0.55, 0.75, fbm(vec2(b, q.x * 1.3)))); s.shine = 0.0; }
    else if (m < 2.5) { float l = length(p); s.color = mix(vec3(0.75, 0.6, 0.95), vec3(1.0, 0.82, 0.62), fract(l * 1.2)) * (0.35 + 0.65 * noise(vec2(l * 46.0, 0.5))); s.shine = 0.0; } else s.color = vec3(0.8, 0.78, 0.86);
  } else if (uScene == 6) { s.color = vec3(0.0); s.shine = 1.0; }
  else if (uScene == 7) {
    if (m < 1.5) { s.color = vec3(0.66, 0.83, 0.2); s.shine = 0.12; }
    else if (m < 2.5) { vec3 q = p; q.xy = rot(-0.1) * (q.xy - vec2(0, 0.98)); float w = q.y + 0.16 * sin(atan(q.x, -q.z) * 2.0 + 0.6); s.color = w > 0.12 ? vec3(0.97, 0.97, 0.92) : w > -0.05 ? vec3(1.0, 0.8, 0.12) : vec3(0.04, 0.36, 0.2); s.shine = 0.32; }
    else if (m < 3.5) { s.color = mix(vec3(0.35, 0.62, 0.05), vec3(0.72, 0.86, 0.14), noise(p.xy * 5.0)); s.shine = 0.12; } else { s.color = vec3(0.8); s.shine = 0.8; }
  } else {
    if (m < 1.5) { s.color = vec3(0.82, 0.86, 0.91); s.shine = 0.08; } else if (m < 2.5) { s.color = vec3(0.02, 0.1, 0.52); s.shine = 0.24; }
    else if (m < 3.5) { s.color = vec3(0.95, 0.94, 0.9); float a = atan(p.z - 0.1, p.x - 0.5); if (abs(sin(a * 7.0 + p.y * 9.0)) < 0.24 && p.y > 0.12 && p.y < 0.85) s.color = vec3(0.04, 0.16, 0.6); s.shine = 0.16; } else { s.color = vec3(0.42, 0.62, 0.92); s.shine = 0.22; }
  }
  return s;
}

float march(vec3 o, vec3 d, float far) { float t = 0.01; for (int i = 0; i < 180; i++) { float h = map(o + d * t).x; if (h < 0.0006 * t + 0.0002) return t; t += h * 0.85; if (t > far) break; } return -1.0; }
vec3 shade(vec3 p, vec3 d, bool mirrored) {
  vec3 n = normalAt(p);
  Surface s = surfaceAt(map(p).y, p, n);
  if (s.color.r > 2.0) return s.color * 0.32;
  vec3 l = normalize(uScene == 4 ? vec3(-0.75, 0.35, -0.55) : uScene == 1 ? vec3(-0.6, 0.7, -0.6) : vec3(-0.62, 0.85, -0.62));
  float lit = max(dot(n, l), 0.0) * shadow(p + n * 0.004, l, uScene == 0 ? 11.0 : 7.0);
  float o = hidden(p, n);
  float ambient = uScene == 4 ? 0.012 : 0.42;
  vec3 c = s.color * (lit * vec3(1.0, 0.94, 0.86) * (uScene == 4 ? 1.7 : 1.15) + ambient * o * sky(n));
  // Light comes through a petal, and from one onto the next.
  if (uScene == 3) c += s.color * (0.34 + 0.3 * o) + s.color * 0.22 * pow(1.0 - abs(dot(n, d)), 1.5) + s.color * 0.12 * max(dot(-n, l), 0.0);
  if (uScene == 1) c += vec3(1.0, 0.33, 0.08) * 0.05 / (0.06 + pow(abs(length(p.xy) - 0.74), 2.0) * 9.0) * (p.y > -1.3 ? 0.35 : 0.2);
  float edge = pow(1.0 - max(dot(n, -d), 0.0), 5.0);
  if (s.shine > 0.0) {
    vec3 r = reflect(d, n); vec3 seen = studio(r);
    if (!mirrored && uScene != 6) { float t = march(p + n * 0.01, r, 6.0); if (t > 0.0) { vec3 q = p + n * 0.01 + r * t; Surface other = surfaceAt(map(q).y, q, n); vec3 on = normalAt(q); seen = other.color.r > 2.0 ? other.color * 0.32 : other.color * (0.35 + 0.8 * max(dot(on, l), 0.0)); } }
    c = mix(c, seen, clamp(s.shine + (1.0 - s.shine) * edge, 0.0, 1.0) * mix(0.55, 1.0, o));
  }
  if (uScene == 2 && map(p).y > 2.5 && map(p).y < 3.5) c += vec3(1.0, 0.42, 0.1) * 0.35 * smoothstep(0.4, 1.3, p.y) * (0.5 + 0.5 * n.x);
  return c;
}

float dunes(vec2 p) { float r = 0.0; r += 0.5 * (1.0 - abs(sin(p.x * 0.55 + 0.9 * noise(p * 0.35)))); r += 0.26 * (1.0 - abs(sin(p.x * 1.1 + p.y * 0.6 + noise(p * 0.7) * 1.6))); return r + 0.12 * fbm(p * 0.8); }
vec3 desert(vec2 uv) {
  vec3 o = vec3(0, 1.45, 0), d = normalize(vec3(uv.x, uv.y - 0.02, 1.35));
  vec3 l = normalize(vec3(0.55, 0.16, 0.8));
  vec3 c = mix(vec3(1.0, 0.55, 0.3), vec3(0.18, 0.2, 0.46), smoothstep(-0.02, 0.62, d.y));
  c = mix(c, vec3(0.98, 0.36, 0.32), exp(-abs(d.y - 0.06) * 14.0) * 0.55);
  float sun = length(uv - vec2(0.24, 0.17)); c += vec3(1.0, 0.62, 0.3) * exp(-sun * 4.5) * 0.55; c = mix(c, vec3(1.0, 0.93, 0.78), smoothstep(0.152, 0.146, sun));
  float t = 0.5; bool hit = false;
  for (int i = 0; i < 220; i++) { vec3 p = o + d * t; float h = p.y - dunes(p.xz); if (h < 0.002 * t) { hit = true; break; } t += h * 0.45; if (t > 42.0) break; }
  if (hit) {
    vec3 p = o + d * t; vec2 e = vec2(0.012 + 0.002 * t, 0); vec3 n = normalize(vec3(dunes(p.xz - e.xy) - dunes(p.xz + e.xy), 2.0 * e.x, dunes(p.xz - e.yx) - dunes(p.xz + e.yx)));
    float s = 1.0, q = 0.08; for (int i = 0; i < 40; i++) { vec3 w = p + l * q; s = min(s, 9.0 * (w.y - dunes(w.xz)) / q); q += 0.14; }
    float lit = max(dot(n, l), 0.0) * clamp(s, 0.0, 1.0);
    vec3 sand = vec3(0.92, 0.5, 0.28) * (0.94 + 0.06 * sin(p.z * 60.0 + 9.0 * noise(p.xz * 3.0)) * exp(-t * 0.2));
    c = mix(sand * (lit * vec3(1.9, 1.35, 0.95) + vec3(0.2, 0.15, 0.34)), c, smoothstep(9.0, 40.0, t));
  }
  return c;
}

void main() {
  vec2 uv = (gl_FragCoord.xy + uShift - 0.5 * uSize) / uSize.x;
  uv.y -= uRise;
  vec3 c;
  if (uScene == 5) c = desert(uv + vec2(0, 0.18));
  else {
    vec3 at = vec3(0, 0.95, 0), eye = vec3(0.3, 1.75, -5.4); float zoom = 1.75; vec2 off = vec2(0, 0.2);
    if (uScene == 0) { at = vec3(-0.12, 1.0, 0.7); eye = vec3(-1.6, 2.1, -4.6); zoom = 1.75; off.y = 0.11; }
    if (uScene == 1) { at = vec3(0); eye = vec3(0.0, 0.5, -5.2); zoom = 1.72; off.y = 0.17; }
    if (uScene == 2) { at = vec3(0, 0.8, 0); eye = vec3(0.4, 1.4, -5.4); zoom = 1.95; }
    if (uScene == 3) { at = vec3(0); eye = vec3(0, 0.3, -4.8); zoom = 1.95; off.y = 0.12; }
    if (uScene == 4) { at = vec3(0); eye = vec3(0, 0.2, -6.4); zoom = 1.9; off.y = 0.1; }
    if (uScene == 6) { at = vec3(0); eye = vec3(0, 0.0, -5.0); zoom = 1.7; off.y = 0.12; }
    if (uScene == 7) { at = vec3(0, 0.85, 0); eye = vec3(0.2, 1.7, -5.4); zoom = 1.75; off.y = 0.13; }
    if (uScene == 8) { at = vec3(-0.05, 0.75, 0); eye = vec3(0.4, 1.6, -5.4); zoom = 1.8; off.y = 0.13; }
    vec3 f = normalize(at - eye), x = normalize(cross(vec3(0, 1, 0), f)), y = cross(f, x);
    vec3 d = normalize(x * (uv.x + off.x) + y * (uv.y + off.y) + f * zoom);
    c = sky(vec3(uv.x, uv.y * 1.3 + 0.1, 0.0));
    if (uScene == 4) { vec2 g = floor(gl_FragCoord.xy / 3.0); float s = hash(g); if (s > 0.994) c += vec3(0.9, 0.9, 1.0) * fract(s * 733.0); c += vec3(0.3, 0.12, 0.45) * pow(fbm(uv * 3.0 + 4.0), 3.0) * 1.4; }
    if (uScene == 1) c += vec3(0.9, 0.3, 0.1) * 0.09 * exp(-length(uv + off) * 3.0);
    float t = march(eye, d, 16.0);
    if (t > 0.0) { vec3 p = eye + d * t; vec3 s = shade(p, d, false); float fade = (uScene == 4 || uScene == 6 || uScene == 3) ? 0.0 : smoothstep(6.5, 13.0, t); c = mix(s, c, fade); }
    if (uScene == 4) { float g = length(uv + off); c += vec3(0.45, 0.3, 0.9) * exp(-abs(g - 0.31) * 26.0) * 0.2 * smoothstep(0.3, -0.4, uv.x); }
  }
  c = c / (1.0 + max(max(c.r, max(c.g, c.b)) - 1.0, 0.0) * 0.8);
  c = pow(max(c, 0.0), vec3(uScene == 3 || uScene == 0 ? 0.88 : 0.8));
  outColor = vec4(c, 1.0);
}
