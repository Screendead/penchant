#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float termHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Terminal's glass over the window (keep-themes.md 4.5): 3 pt scanlines, the vignette and the sheen, still; the
// refresh band (one every 7 s, 2.4 s to fall) and the dips (about one beat in fourteen, 0.14 s), moving. `moving`
// 0 draws the still glass only. Returns premultiplied colour so it sits over the window as a plain fill.
[[ stitchable ]] half4 termGlass(float2 position, float2 size, float scale, float t, float moving) {
    float pitch = 3.0;
    float f = fmod(position.y, pitch) / pitch;
    float dark = 0.17 * smoothstep(0.58, 0.62, f);

    float2 c = position - size * 0.5;
    float d = length(c) / (0.5 * length(size));
    float vig = d < 0.55 ? 0.0 : (d < 0.8 ? mix(0.0, 0.18, (d - 0.55) / 0.25) : mix(0.18, 0.6, (d - 0.8) / 0.2));
    dark = dark + vig * (1.0 - dark);

    float3 light = float3(0.0);
    float lightA = 0.0;
    float2 sheenEnd = float2(0.6, 0.35) * size;
    float s = clamp(dot(position, sheenEnd) / dot(sheenEnd, sheenEnd), 0.0, 1.0);
    float sheen = 0.05 * (1.0 - s);
    light += float3(1.0) * sheen;
    lightA += sheen;

    if (moving > 0.5) {
        float phase = fmod(t, 7.0);
        if (phase < 2.4) {
            float lead = -0.15 + 1.3 * phase / 2.4;
            float u = (position.y / size.y - (lead - 0.18)) / 0.18;
            if (u >= 0.0 && u < 1.0) {
                float3 phosphor = float3(0.2, 1.0, 0.4);
                float3 hot = float3(0.85, 1.0, 0.89);
                if (u < 0.7) {
                    float a = 0.025 * u / 0.7;
                    light += phosphor * a; lightA += a;
                } else if (u < 0.93) {
                    float k = (u - 0.7) / 0.23;
                    float a = mix(0.025, 0.06, k);
                    light += mix(phosphor, hot, k) * a; lightA += a;
                } else if (u < 0.96) {
                    dark = dark + 0.08 * (1.0 - dark);
                }
                if (abs(u - 0.93) * 0.18 * size.y < 0.4) {
                    light += hot * 0.06; lightA += 0.06;
                }
            }
        }
        float beat = floor(t * 2.3);
        if (termHash(float2(beat, 11.0)) > 0.93 && fract(t * 2.3) / 2.3 < 0.14) {
            dark = dark + 0.045 * (1.0 - dark);
        }
    }
    lightA = clamp(lightA, 0.0, 1.0);
    return half4(half3(light), half(lightA + dark * (1.0 - lightA)));
}

// Terminal's press tear and colour guns on the real control (keep-themes.md 4.8). Bands 2 + hash x 0.3h tall are
// thrown sideways by up to 36 x amount pt, 45% of them inverted; red and blue are pulled 3 x amount pt apart and
// added back. `amount` 0 returns the control untouched. Keep throws inside the call site's maxSampleOffset.
[[ stitchable ]] half4 termTear(float2 position, SwiftUI::Layer layer, float2 size, float amount, float seed) {
    if (amount <= 0.0) { return layer.sample(position); }
    float y = 0.0;
    float dx = 0.0;
    bool invert = false;
    for (int k = 0; k < 32; k++) {
        float h = termHash(float2(float(k), seed));
        float band = 2.0 + h * 0.3 * size.y;
        if (position.y < y + band) {
            float torn = termHash(float2(float(k) + 17.0, seed));
            if (torn > 0.4) {
                dx = (termHash(float2(float(k) + 31.0, seed)) - 0.5) * 2.0 * 36.0 * amount;
                invert = termHash(float2(float(k) + 47.0, seed)) < 0.45;
            }
            break;
        }
        y += band;
    }
    float2 p = position - float2(dx, 0.0);
    half4 c = layer.sample(p);
    float gun = 3.0 * amount;
    half4 r = layer.sample(p + float2(gun, 0.0));
    half4 b = layer.sample(p - float2(gun, 0.0));
    half g = half(0.55 * amount);
    half3 rgb = c.rgb + half3(r.r, 0.0, 0.0) * g + half3(0.0, 0.0, b.b) * g;
    half a = max(c.a, max(r.a, b.a) * g);
    if (invert) { rgb = a - min(rgb, a); }
    return half4(min(rgb, a), a);
}

// The character ROM as bits, 5 across and 7 down, 32 low then 3 high: 0-9, A-F, then the katakana. The same glyphs as
// TermROM in TerminalSkin.swift, which the press and the transitions draw with paths.
constant uint2 kROM[38] = {
    {0xA33AE62E, 3}, {0x884210C4, 3}, {0xC444422E, 7}, {0xA304111F, 3},
    {0x11F4A988, 2}, {0xA3083C3F, 3}, {0xA317844C, 3}, {0x8422221F, 0},
    {0xA317462E, 3}, {0x910F462E, 1}, {0x631FC62E, 4}, {0xE317C62F, 3},
    {0xA210862E, 3}, {0xE318C62F, 3}, {0xC217843F, 7}, {0x4217843F, 0},
    {0x4442221F, 0}, {0x10953110, 2}, {0x888847E4, 0}, {0xC842109F, 7},
    {0x12A623E8, 2}, {0x63294BE2, 2}, {0x084F93E4, 1}, {0xC888465E, 0},
    {0x888427C2, 0}, {0xE108421F, 7}, {0x88842BEA, 0}, {0xC8884E03, 0},
    {0x22A2221F, 0}, {0x04254BE2, 7}, {0xC8884A31, 0}, {0x4444565E, 0},
    {0x884F90E8, 0}, {0xC88856B5, 0}, {0x44427C0E, 0}, {0x42928C21, 0},
    {0x44427C84, 0}, {0x3E0001C0, 0},
};

// Glyph rain (keep-themes.md 4.4): columns at random depths, each a drop that steps a whole cell at a time and rests
// off screen between drops, over a faint glow at the middle. Opaque: it is the ground.
[[ stitchable ]] half4 termRain(float2 position, float2 size, float t, float opacity) {
    float3 col = float3(0.0078, 0.0275, 0.0157);
    float3 phosphor = float3(0.2, 1.0, 0.4);
    float g = length(position - float2(0.5, 0.38) * size) / (0.7 * max(size.x, size.y));
    col = mix(col, phosphor, g < 0.5 ? mix(0.075, 0.02, g / 0.5) : mix(0.02, 0.0, min(1.0, (g - 0.5) / 0.5)));

    float columns = clamp(round(size.x / 30.0), 3.0, 64.0);
    float spread = size.x / columns;
    float c = floor(position.x / spread);
    float depth = termHash(float2(c, 1.0));
    float cell = 9.0 + 6.0 * depth;
    float pitch = 1.5 * cell;
    float dot = cell / 9.0;
    float x = round((c + 0.5 + (termHash(float2(c, 2.0)) - 0.5) * 0.6) * spread) - 2.5 * dot;
    float2 at = float2((position.x - x) / dot, fmod(position.y, pitch) / dot);
    if (at.x < 0.0 || at.x >= 5.0 || at.y >= 7.0) { return half4(half3(col), 1.0); }

    float row = floor(position.y / pitch);
    float rows = floor(size.y / pitch) + 1.0;
    float trail = 5.0 + floor(termHash(float2(c, 3.0)) * 10.0);
    float speed = 2.5 + 6.0 * depth * (0.6 + 0.6 * termHash(float2(c, 4.0)));
    float cycle = rows + trail + 12.0 + floor(termHash(float2(c, 5.0)) * 30.0);
    float k = floor(fmod(t * speed + termHash(float2(c, 6.0)) * cycle, cycle)) - row;
    if (k < 0.0 || k > trail) { return half4(half3(col), 1.0); }

    float turn = floor(t * (1.5 + 3.0 * termHash(float2(c * 1.31 + row, 7.0))));
    float pick = termHash(float2(c * 9.77 + row * 0.31, fmod(turn, 511.0)));
    uint glyph = pick < 0.62 ? 16u + min(21u, uint(pick / 0.62 * 22.0)) : min(15u, uint((pick - 0.62) / 0.38 * 16.0));
    uint bit = uint(at.y) * 5u + uint(at.x);
    uint lit = bit < 32u ? (kROM[glyph].x >> bit) & 1u : (kROM[glyph].y >> (bit - 32u)) & 1u;
    float2 inside = fract(at);
    if (lit == 0u || any(inside < 0.1) || any(inside > 0.9)) { return half4(half3(col), 1.0); }
    float peak = (0.12 + 0.2 * depth) * opacity;
    float alpha = k == 0.0 ? min(1.0, peak * 2.2) : peak * pow(1.0 - k / (trail + 1.0), 1.4);
    col = mix(col, k == 0.0 ? float3(0.49, 1.0, 0.612) : phosphor, alpha);
    return half4(half3(col), 1.0);
}
