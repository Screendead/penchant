#include <metal_stdlib>
using namespace metal;

// From the M0 shader probe (tools/probes/m0-hardware/App/Backgrounds.metal): a stand-in for the outrun night, not
// the shipping art.

static float neonHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

[[ stitchable ]] half4 neonBackdrop(float2 position, half4 color, float2 size, float scale, float t) {
    float2 uv = position / size;
    float aspect = size.x / size.y;
    float horizon = 0.56;
    float3 col;
    if (uv.y < horizon) {
        float k = uv.y / horizon;
        col = mix(float3(0.04, 0.01, 0.10), float3(0.45, 0.05, 0.35), k * k);
        float2 sc = floor(position / 6.0);
        float s = neonHash(sc);
        col += float3(0.9) * step(0.995, s) * (0.6 + 0.4 * sin(t * 3.0 + s * 40.0)) * (1.0 - k);
        float2 d = float2((uv.x - 0.5) * aspect, uv.y - 0.40);
        float r = length(d);
        float sunR = 0.22;
        if (r < sunR) {
            float h = (d.y + sunR) / (2.0 * sunR);
            float3 sun = mix(float3(1.0, 0.85, 0.30), float3(1.0, 0.15, 0.55), h);
            float stripe = (d.y > 0.0) ? step(0.5 + 0.4 * (d.y / sunR), fract(d.y * 60.0 - t * 0.6)) : 1.0;
            col = mix(col, sun, stripe);
        }
        col += float3(1.0, 0.3, 0.6) * 0.55 * exp(-r * 9.0);
    } else {
        float y = uv.y - horizon;
        float z = 0.08 / max(y, 0.001);
        float x = (uv.x - 0.5) * aspect * z * 6.0;
        float gz = abs(fract(z * 1.2 + t * 0.7) - 0.5);
        float gx = abs(fract(x) - 0.5);
        float w = 0.02 + 0.02 * z;
        float lines = max(1.0 - smoothstep(0.0, w * 2.0, 0.5 - gz), 1.0 - smoothstep(0.0, w * 2.0, 0.5 - gx));
        float fade = smoothstep(0.0, 0.25, y);
        col = float3(0.03, 0.0, 0.07) + float3(1.0, 0.18, 0.7) * lines * fade * 0.9
            + float3(0.2, 0.9, 1.0) * lines * (1.0 - fade) * 0.5;
        col += float3(1.0, 0.3, 0.7) * 0.35 * exp(-y * 30.0);
    }
    return half4(half3(col * 0.45), 1.0);
}
