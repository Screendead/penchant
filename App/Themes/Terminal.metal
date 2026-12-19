#include <metal_stdlib>
using namespace metal;

// From the M0 shader probe (tools/probes/m0-hardware/App/Backgrounds.metal): a stand-in for the glyph rain, not
// the shipping art.

static float termHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

[[ stitchable ]] half4 terminalBackdrop(float2 position, half4 color, float2 size, float scale, float t) {
    float2 cell = float2(9.0, 15.0);
    float2 c = floor(position / cell);
    float2 inCell = fract(position / cell);
    float rows = size.y / cell.y;

    float speed = 4.0 + 10.0 * termHash(float2(c.x, 7.0));
    float head = fract(t * speed / rows + termHash(float2(c.x, 3.0))) * (rows + 14.0);
    float behind = head - c.y;
    float trail = (behind >= 0.0 && behind < 14.0) ? pow(1.0 - behind / 14.0, 1.6) : 0.0;

    float2 g = floor(inCell * float2(7.0, 9.0)) - 1.0;
    float on = 0.0;
    if (g.x >= 0.0 && g.x < 5.0 && g.y >= 0.0 && g.y < 7.0) {
        on = step(0.45, termHash(c * 17.0 + g + floor(t * 6.0 + termHash(c) * 6.0)));
    }
    float3 phosphor = float3(0.20, 1.0, 0.40);
    float3 col = float3(0.01, 0.035, 0.015);
    col += phosphor * on * trail * 0.18;
    return half4(half3(col), 1.0);
}
