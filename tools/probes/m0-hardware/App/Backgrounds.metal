#include <metal_stdlib>
using namespace metal;

// Full-screen backgrounds in the spirit of today's Terminal and Neon themes
// (keep-themes.md 4.4-4.5 and 5.5-5.6). They stand in for the cost of a
// moving backdrop; they are not the shipping art.

struct Uniforms {
    float2 size;   // drawable, pixels
    float scale;   // pixels per point
    float t;       // seconds
};

struct VOut { float4 pos [[position]]; };

vertex VOut fullscreen(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    VOut o;
    o.pos = float4(p * 2.0 - 1.0, 0, 1);
    return o;
}

static float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float veil(float2 px, float2 size, float scale, float t, float pitchPt, float bandOn) {
    float y = px.y / scale;
    float line = 0.82 + 0.18 * smoothstep(0.0, 1.0, abs(fmod(y, pitchPt) - pitchPt * 0.5) / (pitchPt * 0.5));
    float2 uv = px / size - 0.5;
    float vig = 1.0 - 0.9 * dot(uv, uv);
    float band = bandOn * 0.10 * exp(-pow((px.y / size.y - fract(t * 0.12)) * 18.0, 2.0));
    return line * vig + band;
}

fragment float4 terminalBG(VOut in [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    float2 pt = in.pos.xy / u.scale;
    float2 cell = float2(9.0, 15.0);                  // glyph cell, points
    float2 c = floor(pt / cell);
    float2 inCell = fract(pt / cell);
    float rows = u.size.y / u.scale / cell.y;

    float speed = 4.0 + 10.0 * hash(float2(c.x, 7.0));
    float head = fract(u.t * speed / rows + hash(float2(c.x, 3.0))) * (rows + 14.0);
    float behind = head - c.y;
    float trail = (behind >= 0.0 && behind < 14.0) ? pow(1.0 - behind / 14.0, 1.6) : 0.0;

    // A 5x7 dot glyph that rewrites itself a few times a second.
    float2 g = floor(inCell * float2(7.0, 9.0)) - 1.0;
    float on = 0.0;
    if (g.x >= 0.0 && g.x < 5.0 && g.y >= 0.0 && g.y < 7.0) {
        on = step(0.45, hash(c * 17.0 + g + floor(u.t * 6.0 + hash(c) * 6.0)));
    }
    float3 phosphor = float3(0.20, 1.0, 0.40);
    float3 col = float3(0.01, 0.035, 0.015);
    col += phosphor * on * trail * 0.55;
    col += float3(0.8, 1.0, 0.85) * on * step(behind, 0.5) * step(-0.5, behind) * 0.6;
    col *= veil(in.pos.xy, u.size, u.scale, u.t, 3.0, 1.0);
    return float4(col, 1);
}

fragment float4 neonBG(VOut in [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    float2 uv = in.pos.xy / u.size;                   // 0 at top
    float aspect = u.size.x / u.size.y;
    float horizon = 0.56;
    float3 col;
    if (uv.y < horizon) {
        float k = uv.y / horizon;
        col = mix(float3(0.04, 0.01, 0.10), float3(0.45, 0.05, 0.35), k * k);
        // Stars.
        float2 sc = floor(in.pos.xy / (6.0 * u.scale));
        float s = hash(sc);
        col += float3(0.9) * step(0.995, s) * (0.6 + 0.4 * sin(u.t * 3.0 + s * 40.0)) * (1.0 - k);
        // Sun with stripes cut through its lower half.
        float2 d = float2((uv.x - 0.5) * aspect, uv.y - 0.40);
        float r = length(d);
        float sunR = 0.22;
        if (r < sunR) {
            float h = (d.y + sunR) / (2.0 * sunR);
            float3 sun = mix(float3(1.0, 0.85, 0.30), float3(1.0, 0.15, 0.55), h);
            float stripe = (d.y > 0.0) ? step(0.5 + 0.4 * (d.y / sunR), fract(d.y * 60.0 - u.t * 0.6)) : 1.0;
            col = mix(col, sun, stripe);
        }
        col += float3(1.0, 0.3, 0.6) * 0.55 * exp(-r * 9.0);
    } else {
        // Rolling perspective grid.
        float y = uv.y - horizon;
        float z = 0.08 / max(y, 0.001);
        float x = (uv.x - 0.5) * aspect * z * 6.0;
        float gz = abs(fract(z * 1.2 + u.t * 0.7) - 0.5);
        float gx = abs(fract(x) - 0.5);
        float w = 0.02 + 0.02 * z;
        float lines = max(1.0 - smoothstep(0.0, w * 2.0, 0.5 - gz), 1.0 - smoothstep(0.0, w * 2.0, 0.5 - gx));
        float fade = smoothstep(0.0, 0.25, y);
        col = float3(0.03, 0.0, 0.07) + float3(1.0, 0.18, 0.7) * lines * fade * 0.9
            + float3(0.2, 0.9, 1.0) * lines * (1.0 - fade) * 0.5;
        col += float3(1.0, 0.3, 0.7) * 0.35 * exp(-y * 30.0);
    }
    col *= veil(in.pos.xy, u.size, u.scale, u.t, 3.0, 0.0);
    return float4(col, 1);
}
