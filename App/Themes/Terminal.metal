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
