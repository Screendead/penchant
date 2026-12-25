#include <metal_stdlib>
using namespace metal;

// The outrun night (keep-themes.md 5.5) in one pass, grown from the M0 probe's shader: sky, haze, the striped sun,
// two wire mountain ranges, the floor's converging grid with its rows rolling one a 1.6 s, the horizon glint and
// twinkling stars. Positions are in points.
//
// Bare text can sit over this, so the fills and glows are held to relative luminance 0.05 and the points and line
// cores to 0.11 (NeonGround in Kit's NeonStill.swift holds the same two numbers and the contrast they keep). `sun` is
// the sun's own ceiling: 0.05 too under bare words, higher where every word stands on a card, 1 at launch.
// Colours here are sRGB-encoded, as SwiftUI composites a fill.

constant float kCeiling = 0.05;
constant float kHairlineCeiling = 0.11;

static float3 hex3(uint h) { return float3((h >> 16) & 0xFF, (h >> 8) & 0xFF, h & 0xFF) / 255.0; }

static float3 toLinear(float3 c) { return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045); }
static float3 toSRGB(float3 c) { return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308); }

// Scales `c` in linear light, keeping its hue, until its luminance is at most `ceiling`.
static float3 hold(float3 c, float ceiling) {
    float3 l = toLinear(clamp(c, 0.0, 1.0));
    float y = dot(l, float3(0.2126, 0.7152, 0.0722));
    return y > ceiling ? toSRGB(l * (ceiling / y)) : c;
}

static float neonHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// A ridge of `peaks` peaks across `w`, `height` tall at its highest, valleys at the middle so the sun shows.
static float ridge(float x, float w, float peaks, float height, float seed) {
    float u = x / w * peaks;
    float i = floor(u);
    float f = fract(u);
    float a = 0.35 + 0.65 * neonHash(float2(i, seed));
    float b = 0.35 + 0.65 * neonHash(float2(i + 1.0, seed));
    float tri = 1.0 - abs(2.0 * f - 1.0);
    float valley = smoothstep(0.0, 0.3, abs(x / w - 0.5));
    return height * mix(a, b, f) * tri * (0.25 + 0.75 * valley);
}

static float3 over(float3 under, float3 ink, float alpha) { return mix(under, ink, clamp(alpha, 0.0, 1.0)); }

// `rise` 0 to 1 brings the sun up from behind the mountains, `lit` 0 to 1 the rest of the scene out of black. `star` is
// a shooting star's start, its angle and how far along it is; none under 0.
[[ stitchable ]] half4 neonBackdrop(
    float2 position, float2 size, float scale, float t, float sun, float rise, float lit, float4 star) {
    float w = size.x, h = size.y;
    float x = position.x, y = position.y;
    float hy = 0.86 * h;
    float fh = h - hy;
    float3 col;
    float3 glow = float3(0.0);
    float3 light = float3(0.0);
    float sunlit = 0.0;
    float bright = smoothstep(0.05, 0.3, sun);
    float3 sunCol = float3(0.0);

    if (y < hy) {
        float k = y / hy;
        col = k < 0.55 ? mix(hex3(0x040109), hex3(0x120729), k / 0.55) : mix(hex3(0x120729), hex3(0x3B0C55), (k - 0.55) / 0.45);
        float hz = (y - (hy - 0.22 * h)) / (0.22 * h);
        if (hz > 0.0) {
            float a = hz < 0.7 ? 0.16 * hz / 0.7 : mix(0.16, 0.38, (hz - 0.7) / 0.3);
            col = over(col, hex3(0xFF3FA4), a);
        }

        float r = clamp(min(w * 0.32, 0.2 * h), 60.0, 230.0);
        float2 sc = float2(w * 0.5, hy - 0.3 * r + (1.0 - rise) * 1.5 * r);
        float2 d = position - sc;
        float dist = length(d);
        float g = dist / (2.1 * r);
        if (g < 1.0) {
            float3 gc = g < 0.62 ? mix(hex3(0xFF9A3C), hex3(0xFF2B8A), smoothstep(0.42, 0.62, g)) : hex3(0xFF2B8A);
            float ga = g < 0.42 ? 0.32 * 0.55 : (g < 0.62 ? mix(0.32, 0.14, (g - 0.42) / 0.2) * 0.55 : mix(0.14 * 0.55, 0.0, (g - 0.62) / 0.38));
            col = over(col, gc, ga);
        }
        if (dist < r) {
            float s = clamp((d.y + r) / (1.6 * r), 0.0, 1.0);
            float3 body = s < 0.5 ? mix(hex3(0xFFE65C), hex3(0xFF9A3C), smoothstep(0.05, 0.5, s)) : mix(hex3(0xFF9A3C), hex3(0xFF2B8A), (s - 0.5) / 0.5);
            // Held under the ceiling, yellow turns olive and orange brown; pink keeps its colour, so a dim sun is a pink one.
            body = mix(body, hex3(0xFF2B8A), 0.85 * (1.0 - bright));
            body = mix(body, hex3(0xFF8A3C), bright * (1.0 - smoothstep(0.4, 0.9, sun)) * (1.0 - s) * 0.75);
            float cut = 0.0;
            float pos = -0.42 * r, gap = 0.012 * r, stripe = 0.13 * r;
            for (int i = 0; i < 14 && pos < r; i++) {
                if (d.y >= pos && d.y < pos + gap) { cut = 1.0; }
                pos += gap + stripe;
                gap *= 1.45;
                stripe *= 0.86;
            }
            float edge = smoothstep(r, r - 1.0, dist);
            sunlit = edge * (1.0 - cut);
            sunCol = body;
        }

        float farH = min(0.13 * h, 0.13 * w);
        float farTop = hy - ridge(x, w, max(3.0, w / 120.0), farH, 1.0);
        float nearTop = hy - ridge(x + 37.0, w, max(2.0, w / 190.0), 0.55 * farH, 7.0);
        if (y > farTop) { col = hex3(0x0C0520); sunlit = 0.0; }
        float farLine = abs(y - farTop);
        glow += hex3(0x7B4DFF) * 0.5 * 0.25 * smoothstep(2.0, 0.0, farLine);
        light += hex3(0x7B4DFF) * 0.5 * smoothstep(0.55, 0.0, farLine);
        if (y > nearTop) { col = hex3(0x07020F); glow = float3(0.0); light = float3(0.0); }
        float nearLine = abs(y - nearTop);
        glow += hex3(0x19E6FF) * 0.75 * 0.25 * smoothstep(2.0, 0.0, nearLine);
        light += hex3(0x19E6FF) * 0.75 * smoothstep(0.55, 0.0, nearLine);

        if (y < farTop && sunlit < 0.5) {
            float cell = 26.0;
            float2 id = floor(position / cell);
            float n = neonHash(id + 3.1);
            // A whole star or none: clear of its cell's edge, where the next cell would cut it off, and shown or not by
            // its own height, not by each pixel's.
            float2 at = id * cell + mix(2.0, cell - 2.0, float2(neonHash(id + 7.7), neonHash(id + 1.3)));
            if (n < 0.55 * (1.0 - at.y / hy)) {
                float grp = floor(neonHash(id + 5.9) * 3.0);
                float tw = 0.6 + 0.4 * sin(t * (0.9 + 0.55 * grp) + 2.1 * grp);
                float pr = 0.5 * (1.2 + 0.6 * grp);
                float sd = length(position - at);
                light += hex3(0xFFF2FF) * tw * smoothstep(pr + 0.6, pr - 0.2, sd);
            }
            if (star.w >= 0.0) {
                float2 along = float2(cos(star.z), -sin(star.z));
                float2 from = position - star.xy;
                float gone = 0.45 * w * star.w;
                float d = dot(from, along);
                float off = abs(dot(from, float2(-along.y, along.x)));
                float tail = (gone - d) / 84.0;
                if (d > 0.0 && tail > 0.0 && tail < 1.0) {
                    light += float3(0.5, 0.27, 0.58) * sin(3.14159 * star.w) * (1.0 - tail) * smoothstep(1.2, 0.3, off);
                }
            }
        }
    } else {
        float fy = y - hy;
        float u = fy / fh;
        col = u < 0.35 ? mix(hex3(0x2A0838), hex3(0x07020E), u / 0.35) : hex3(0x07020E);
        float depth = max(fy, 0.5) / fh;

        float spacing = max(36.0, w / 10.0);
        float xb = (x - w * 0.5) / depth;
        float lineD = abs(fract(xb / spacing + 0.5) - 0.5) * spacing * depth;
        float ramp = smoothstep(0.0, 0.5, u);
        float coreA = u < 0.5 ? 0.55 * u / 0.5 : 0.55 + 0.45 * (u - 0.5) / 0.5;
        float3 gridCore = mix(hex3(0xFF2BD6), float3(1.0), 0.25 * smoothstep(0.5, 1.0, u));
        glow += hex3(0xFF2BD6) * (0.08 + 0.12 * ramp) * smoothstep(2.0, 0.0, lineD);
        light += gridCore * coreA * smoothstep(0.6, 0.0, lineD);

        float phase = fract(t / 1.6);
        float dRow = fh * 0.62 / max(fy, 0.001);
        float kRow = (dRow - 0.62) / 0.42 + phase;
        float kn = round(kRow);
        float dn = 0.62 + (kn - phase) * 0.42;
        if (dn > 0.05) {
            float rowY = hy + fh * 0.62 / dn;
            float gapPts = fh * 0.62 * 0.42 / (dn * dn);
            float fade = smoothstep(2.5, 9.0, gapPts);
            float near = clamp(u, 0.0, 1.0);
            float rd = abs(y - rowY);
            float3 rowCore = mix(hex3(0xFF2BD6), float3(1.0), 0.25 * near);
            glow += hex3(0xFF2BD6) * 0.2 * fade * smoothstep((2.0 + 5.0 * near) * 0.5, 0.0, rd);
            light += rowCore * 0.9 * fade * smoothstep((0.6 + 1.1 * near) * 0.5 + 0.3, 0.0, rd);
        }
    }

    float hd = abs(y - hy);
    glow += hex3(0xFF2BD6) * 0.55 * smoothstep(8.0, 0.0, hd) * 0.5;
    light += hex3(0xFFB0E6) * smoothstep(0.8, 0.0, hd);

    // The haze round a bright sun may be brighter with it, but never as bright.
    col = hold(col + glow, max(kCeiling, 0.4 * sun * bright));
    col = mix(col, hold(sunCol, sun), sunlit);
    col = hold(col + light, max(kHairlineCeiling, sun * sunlit + 0.35 * bright));
    return half4(half3(col * lit), 1.0);
}
