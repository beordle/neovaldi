float2 edgeNormal(float2 centered, float2 corner) {
    float2 outside = max(corner, 0.0);
    if (dot(outside, outside) > 0.0) return normalize(outside) * sign(centered);
    return corner.x > corner.y ? float2(sign(centered.x), 0.0) : float2(0.0, sign(centered.y));
}

float3 frost(float2 uv, float2 stepUV TEXTURE_PARAMETER) {
    float3 color = SAMPLE_SKY(uv) * 0.24;
    color += (SAMPLE_SKY(uv + float2(stepUV.x, 0.0)) + SAMPLE_SKY(uv - float2(stepUV.x, 0.0))) * 0.12;
    color += (SAMPLE_SKY(uv + float2(0.0, stepUV.y)) + SAMPLE_SKY(uv - float2(0.0, stepUV.y))) * 0.12;
    color += (SAMPLE_SKY(uv + stepUV) + SAMPLE_SKY(uv - stepUV)) * 0.07;
    color += (SAMPLE_SKY(uv + float2(stepUV.x, -stepUV.y)) + SAMPLE_SKY(uv - float2(stepUV.x, -stepUV.y))) * 0.07;
    return color;
}

float3 glass(float3 background, float2 uv, float2 size, float4 pane,
             float4 style, float refraction TEXTURE_PARAMETER) {
    if (min(pane.z, pane.w) <= 0.0) return background;
    float2 local = uv * size - pane.xy;
    if (any(lessThan(local, float2(0.0))) || any(greaterThan(local, pane.zw))) return background;

    float2 halfSize = pane.zw * 0.5;
    float2 centered = local - halfSize;
    float radius = min(style.x, min(halfSize.x, halfSize.y));
    float2 corner = abs(centered) - (halfSize - radius);
    float depth = radius - length(max(corner, 0.0)) - min(max(corner.x, corner.y), 0.0);
    if (depth <= 0.0) return background;

    float3 tinted = mix(frost(uv, float2(style.w) / size TEXTURE_ARGUMENT),
                        float3(0.105, 0.078, 0.18), style.z);
    float3 color = tinted;
    float rimWidth = mix(7.0, 14.0, style.y);
    if (refraction > 0.5 && depth < rimWidth) {
        float falloff = clamp(1.0 - depth / rimWidth, 0.0, 1.0);
        float slope = falloff * falloff;
        float2 normal = edgeNormal(centered, corner);
        float2 bent = uv + normal * (24.0 * style.y * slope) / size;
        float3 bentColor = SAMPLE_SKY(bent);
        float3 splitColor = SAMPLE_SKY(bent + normal * (2.3 * slope) / size);
        bentColor.r = mix(bentColor.r, splitColor.r, 0.65);
        bentColor.b = mix(bentColor.b, splitColor.b, 0.18);

        float key = pow(max(dot(normal, normalize(float2(-0.63, -0.78))), 0.0), 4.0);
        float bounce = pow(max(dot(normal, normalize(float2(0.58, 0.82))), 0.0), 7.0);
        float gleam = 1.0 - smoothstep(0.3, 2.9, abs(depth - 0.85));
        float light = dot(bentColor, float3(0.2126, 0.7152, 0.0722));
        float highlight = gleam * (key + 0.60 * bounce) * (0.20 + 0.59 * light);
        float3 rim = bentColor * 0.94 + highlight * float3(1.0, 0.84, 0.79);
        color = mix(tinted, rim, falloff * mix(0.63, 0.95, style.y));
    }
    color = mix(color, float3(1.0), (1.0 - smoothstep(0.5, 1.25, depth)) * 0.16);
    return mix(background, color, smoothstep(0.0, 0.85, depth));
}

float3 lens(float3 background, float2 uv, float2 size, float4 effect TEXTURE_PARAMETER) {
    float2 fromCenter = uv * size - effect.yz;
    float radius = effect.w;
    float distance = length(fromCenter);
    if (distance >= radius || radius < 1.0) return background;
    float depth = radius - distance;
    float2 direction = fromCenter / max(distance, 0.01);
    float curvature = pow(clamp(distance / radius, 0.0, 1.0), 5.0);
    float2 bent = (effect.yz + fromCenter / 1.45 + direction * curvature * 18.0) / size;
    float3 color = SAMPLE_SKY(bent);
    color.r = mix(color.r, SAMPLE_SKY(bent + direction * curvature * 2.2 / size).r, 0.62);
    float edge = 1.0 - smoothstep(0.7, 4.8, depth);
    float bright = pow(max(0.0, dot(direction, normalize(float2(-0.72, -0.69)))), 5.0);
    color = color * float3(1.04, 0.99, 0.98) + edge * (0.13 + 0.64 * bright) * float3(1.0, 0.81, 0.72);
    return mix(background, color, smoothstep(0.0, 1.05, depth));
}

float3 ripple(float3 background, float2 uv, float2 size, float4 effect TEXTURE_PARAMETER) {
    float progress = effect.w / 1.05;
    if (progress < 0.0 || progress >= 1.0) return background;
    float2 fromCenter = uv * size - effect.yz;
    float distance = length(fromCenter);
    float radius = mix(12.0, min(size.x * 0.44, 176.0), progress);
    float signedDistance = distance - radius;
    if (abs(signedDistance) > 19.0) return background;
    float fade = 1.0 - smoothstep(0.48, 1.0, progress);
    float envelope = exp(-signedDistance * signedDistance / 82.0) * fade;
    float2 direction = fromCenter / max(distance, 0.01);
    float displacement = sin(signedDistance * 0.21) * envelope * 19.0;
    float3 color = SAMPLE_SKY(uv + direction * displacement / size);
    return mix(background, color, envelope) + envelope * float3(0.17, 0.14, 0.22);
}

float3 composite(float2 uv, float2 size, float4 pane0, float4 pane1, float4 pane2,
                 float refraction, float4 effect TEXTURE_PARAMETER) {
    float3 color = SAMPLE_SKY(uv);
    if (effect.x == 1.0) color = lens(color, uv, size, effect TEXTURE_ARGUMENT);
    if (effect.x == 2.0) color = ripple(color, uv, size, effect TEXTURE_ARGUMENT);
    float paneRefraction = effect.x == 3.0 ? step(effect.y, uv.x * size.x) : refraction;
    color = glass(color, uv, size, pane0, float4(24.0, 1.0, 0.57, 21.0), paneRefraction TEXTURE_ARGUMENT);
    color = glass(color, uv, size, pane1, float4(25.0, 0.58, 0.60, 15.0), refraction TEXTURE_ARGUMENT);
    return glass(color, uv, size, pane2, float4(29.0, 0.58, 0.64, 17.0), refraction TEXTURE_ARGUMENT);
}
