#include <metal_stdlib>
using namespace metal;

// Scanlines every `pitch` points at up to `lines` alpha, and a vignette clear out to `vigStart` of the half-diagonal,
// then darkening on a square curve to `vigAlpha` at the corners. Returns premultiplied black at the alpha that
// darkens, so it sits over the window as a plain fill. Argument order matches ThemeVeil in Themes.swift.
[[ stitchable ]] half4 themeVeil(float2 position, float2 size, float pitch, float lines, float vigStart, float vigAlpha) {
    float line = (1.0 - lines) + lines * smoothstep(0.0, 1.0, abs(fmod(position.y, pitch) - pitch * 0.5) / (pitch * 0.5));
    float2 uv = position / size - 0.5;
    float r = length(uv) / 0.70710678;
    float edge = clamp((r - vigStart) / max(1.0 - vigStart, 1e-3), 0.0, 1.0);
    float vig = 1.0 - vigAlpha * edge * edge;
    return half4(half3(0.0), half(clamp(1.0 - line * vig, 0.0, 1.0)));
}
