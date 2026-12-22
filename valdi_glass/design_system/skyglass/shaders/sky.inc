float hash21(float2 point) {
    float3 value = fract(point.xyx * 0.1031);
    value += dot(value, value.yzx + 33.33);
    return fract((value.x + value.y) * value.z);
}

float noise(float2 point) {
    float2 cell = floor(point);
    float2 weight = fract(point);
    weight = weight * weight * (3.0 - 2.0 * weight);
    float upper = mix(hash21(cell), hash21(cell + float2(1, 0)), weight.x);
    float lower = mix(hash21(cell + float2(0, 1)), hash21(cell + float2(1, 1)), weight.x);
    return mix(upper, lower, weight.y);
}

float fractalNoise(float2 point) {
    const float2x2 turn = float2x2(float2(0.86, 0.51), float2(-0.51, 0.86));
    float sum = 0.0;
    float strength = 0.52;
    for (int octave = 0; octave < 5; octave++) {
        sum += strength * noise(point);
        point = turn * point * 2.03 + 11.7;
        strength *= 0.48;
    }
    return sum;
}

float3 palette(float3 daylight, float3 dusk, float3 night, float phase) {
    if (phase <= 1.0) {
        return mix(daylight, dusk, phase);
    }
    return mix(dusk, night, phase - 1.0);
}

float stars(float2 position, float density, float cutoff) {
    float2 grid = position * density;
    float2 cell = floor(grid);
    float seed = hash21(cell);
    float2 center = 0.22 + 0.56 * float2(hash21(cell + 3.1), hash21(cell + 19.4));
    float distance = length(fract(grid) - center);
    return smoothstep(cutoff, 1.0, seed) * (1.0 - smoothstep(0.025, 0.107, distance));
}

float cloudOpacity(float2 position, float amount, float displacement) {
    float2 wind = float2(displacement, 0.026 * displacement);
    float2 point = position - wind;
    float2 warp = float2(noise(point * 0.86 + 24.1), noise(point * 0.61 - 8.2));
    float mainShape = fractalNoise(point + 0.91 * warp);
    return smoothstep(amount - 0.045, amount + 0.15, mainShape);
}

float3 skyColor(float2 position, float2 size, float phase, float displacement) {
    float2 uv = position / max(size, float2(1));
    float aspect = size.x / max(size.y, 1.0);
    float2 sky = float2(uv.x * aspect, uv.y);

    float3 zenith = palette(float3(0.079, 0.235, 0.499), float3(0.071, 0.103, 0.253), float3(0.025, 0.034, 0.114), phase);
    float3 middle = palette(float3(0.35, 0.58, 0.80), float3(0.31, 0.30, 0.52), float3(0.077, 0.112, 0.245), phase);
    float3 horizon = palette(float3(0.79, 0.87, 0.91), float3(0.98, 0.57, 0.44), float3(0.22, 0.22, 0.41), phase);
    float3 ground = palette(float3(0.29, 0.42, 0.55), float3(0.126, 0.098, 0.211), float3(0.038, 0.045, 0.106), phase);

    float3 color = mix(zenith, middle, smoothstep(0.0, 0.59, uv.y));
    color = mix(color, horizon, smoothstep(0.22, 0.655, uv.y) * (1.0 - 0.30 * uv.x));
    color = mix(color, ground, smoothstep(0.615, 0.985, uv.y));

    float dusk = 1.0 - abs(phase - 1.0);
    float night = clamp(phase - 1.0, 0.0, 1.0);
    float2 glowDelta = sky - float2(aspect * 0.14, 0.602);
    float glow = exp(-dot(glowDelta * float2(2.4, 6.5), glowDelta * float2(2.4, 6.5)));
    color += float3(0.24, 0.12, 0.045) * glow * dusk;

    float stellarLight = stars(sky, 82.0, 0.946) + 0.42 * stars(sky + 9.7, 158.0, 0.91);
    color += float3(0.80, 0.86, 1.0) * stellarLight * (0.15 * dusk + 0.72 * night)
        * (1.0 - smoothstep(0.33, 0.61, uv.y));

    float2 moonPosition = sky - float2(aspect * 0.768, 0.176);
    float outerMoon = 1.0 - smoothstep(0.0131, 0.0142, length(moonPosition));
    float innerMoon = 1.0 - smoothstep(0.0116, 0.0127, length(moonPosition - float2(0.0056, -0.0045)));
    float moon = outerMoon * (1.0 - innerMoon);
    float halo = exp(-63.0 * length(moonPosition));
    color += float3(0.39, 0.33, 0.26) * halo * (0.12 * dusk + 0.21 * night);
    color = mix(color, float3(1.0, 0.91, 0.76), moon * (0.80 * dusk + 0.89 * night));

    float curve = 0.36 + 0.105 * sin(uv.x * 2.5 - 0.6);
    float upperBand = exp(-pow(abs((uv.y - curve) / 0.176), 2.0));
    float lowerBand = exp(-pow(abs((uv.y - 0.60) / 0.154), 2.0));
    float amount = 0.56 + 0.04 * night - 0.05 * dusk;
    float upper = cloudOpacity(float2(uv.x * 4.2, uv.y * 11.6) + float2(14.1, 1.3), amount, displacement * 0.7);
    float lower = cloudOpacity(float2(uv.x * 5.0, uv.y * 15.1) + float2(2.9, 24.4), amount, displacement * 1.3);
    float cloud = smoothstep(0.015, 0.85, max(upper * upperBand, lower * lowerBand) * 1.25);

    float lighting = pow(clamp(1.0 - cloud, 0.0, 1.0), 1.5) * smoothstep(0.33, 0.67, uv.y);
    float3 cloudShadow = palette(float3(0.51, 0.63, 0.79), float3(0.22, 0.192, 0.342), float3(0.083, 0.099, 0.205), phase);
    float3 cloudLight = palette(float3(0.93, 0.96, 1.00), float3(0.91, 0.54, 0.58), float3(0.29, 0.32, 0.50), phase);
    color = mix(color, mix(cloudShadow, cloudLight, lighting), cloud * (0.89 - 0.32 * night));

    float vignette = smoothstep(0.05, 0.79, length((uv - 0.5) * float2(0.75, 1.0)));
    float grain = (hash21(position) - 0.5) * 0.012;
    color = color * (1.0 - 0.19 * vignette) + grain;

    return clamp(color, 0.0, 1.0);
}
