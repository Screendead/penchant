#include <metal_stdlib>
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
