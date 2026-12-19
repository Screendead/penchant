#include <metal_stdlib>
using namespace metal;

// Scanlines every `pitch` points, a vignette, and a refresh band when `band` is 1. Returns premultiplied black at
// the alpha that darkens, or a faint light for the band, so it sits over the window as a plain fill.
[[ stitchable ]] half4 themeVeil(float2 position, half4 color, float2 size, float scale, float t, float pitch, float band) {
    float line = 0.82 + 0.18 * smoothstep(0.0, 1.0, abs(fmod(position.y, pitch) - pitch * 0.5) / (pitch * 0.5));
    float2 uv = position / size - 0.5;
    float vig = 1.0 - 0.9 * dot(uv, uv);
    float dark = clamp(1.0 - line * vig, 0.0, 1.0);
    float glow = band * 0.10 * exp(-pow((position.y / size.y - fract(t * 0.12)) * 18.0, 2.0));
    return half4(half3(glow), half(dark + glow * (1.0 - dark)));
}
