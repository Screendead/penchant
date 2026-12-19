#include <metal_stdlib>
using namespace metal;

// Scanlines every `pitch` points at up to `lines` alpha; a vignette clear out to `vigStart` of the half-diagonal,
// then darkening on a square curve to `vigAlpha` at the corners; a refresh band when `band` is 1. Returns
// premultiplied black at the alpha that darkens, or a faint light for the band, so it sits over the window as a
// plain fill. Argument order matches ThemeVeil in Themes.swift.
[[ stitchable ]] half4 themeVeil(
    float2 position, float2 size, float scale, float t, float pitch, float band, float lines, float vigStart,
    float vigAlpha) {
    float line = (1.0 - lines) + lines * smoothstep(0.0, 1.0, abs(fmod(position.y, pitch) - pitch * 0.5) / (pitch * 0.5));
    float2 uv = position / size - 0.5;
    float r = length(uv) / 0.70710678;
    float edge = clamp((r - vigStart) / max(1.0 - vigStart, 1e-3), 0.0, 1.0);
    float vig = 1.0 - vigAlpha * edge * edge;
    float dark = clamp(1.0 - line * vig, 0.0, 1.0);
    float glow = band * 0.10 * exp(-pow((position.y / size.y - fract(t * 0.12)) * 18.0, 2.0));
    return half4(half3(glow), half(dark + glow * (1.0 - dark)));
}
