import Foundation
import Synchronization

/// One mood colour in one palette.
public struct MoodHue: Sendable, Hashable {
    /// Dots and marks: 3:1 on bg, surface and surface2.
    public let fill: RGBA
    /// As text: 4.5:1 on bg, surface, surface2 and `wash`.
    public let ink: RGBA
    /// A ground the palette's text reads on at 4.5:1.
    public let wash: RGBA
}

extension Palette {
    /// The seven mood families' colours and the calendar's pleasantness scale for this palette.
    public var mood: MoodPalette { MoodPalette.of(self) }
}

/// The seven families' colours and the calendar's pleasantness scale, worked out from a palette by moving only
/// lightness (and chroma, where sRGB cannot hold it) until the floors are met, as the frozen app's
/// `lib/design/mood_palette.dart` does, so a new theme needs nothing here. They keep well away from the habit hues,
/// which mean habits only.
public struct MoodPalette: Sendable, Hashable {
    static let fillFloor = 3.0
    static let textFloor = 4.5

    private let families: [String: MoodHue]
    private let steps: [MoodHue]
    private let quiet: MoodHue

    /// A family's colours; an unknown family takes the palette's quiet colours.
    public func family(_ id: String) -> MoodHue { families[id] ?? quiet }

    /// One of the five steps, 0 (very unpleasant) to 4 (very pleasant).
    public func scale(_ step: Int) -> MoodHue { steps[step] }

    /// The step of the five for a mean pleasantness, -1 to 1.
    public static func step(_ pleasantness: Double) -> Int {
        switch pleasantness {
        case ..<(-0.5): 0
        case ..<(-0.15): 1
        case ...0.15: 2
        case ...0.5: 3
        default: 4
        }
    }

    /// Hue in degrees and chroma, in OKLCH, from the frozen app.
    private static let familyHues: [String: (hue: Double, chroma: Double)] = [
        "surprise": (182, 0.062), "joy": (104, 0.121), "love": (350, 0.078), "flat": (83, 0.023),
        "sadness": (252, 0.037), "fear": (126, 0.072), "anger": (30, 0.062),
    ]

    /// Very unpleasant to very pleasant: sadness's hue, flat's, joy's.
    private static let scaleSteps: [(hue: Double, chroma: Double)] = [
        (252, 0.075), (252, 0.04), (83, 0.015), (104, 0.07), (104, 0.11),
    ]

    private static let cache = Mutex<[Palette: MoodPalette]>([:])

    static func of(_ palette: Palette) -> MoodPalette {
        if let hit = cache.withLock({ $0[palette] }) { return hit }
        let made = MoodPalette(
            families: familyHues.mapValues { derive($0.hue, $0.chroma, palette) },
            steps: scaleSteps.map { derive($0.hue, $0.chroma, palette) },
            quiet: MoodHue(fill: palette.muted, ink: palette.muted, wash: palette.surface2))
        cache.withLock { $0[palette] = made }
        return made
    }

    // MARK: Derivation

    private static func derive(_ hue: Double, _ chroma: Double, _ p: Palette) -> MoodHue {
        let bg = over(p.bg, RGBA(0x000000FF))
        let grounds = [bg, over(p.surface, bg), over(p.surface2, bg)]
        let text = over(p.text, grounds[1])
        let light = luminance(bg) > 0.18
        let step = light ? -0.005 : 0.005

        func walk(from: Double, chroma: Double, _ ok: (RGBA) -> Bool) -> RGBA {
            var c = oklch(from, chroma, hue)
            var l = from
            while l >= 0, l <= 1 {
                c = oklch(l, chroma, hue)
                if ok(c) { return c }
                l += step
            }
            return c
        }
        func clears(_ c: RGBA, _ on: [RGBA], _ floor: Double) -> Bool { on.allSatisfy { contrast(c, $0) >= floor } }

        var washL = light ? 0.93 : 0.30
        var wash = oklch(washL, chroma * 0.5, hue)
        for _ in 0..<200 where contrast(text, wash) < textFloor {
            washL += light ? 0.005 : -0.005
            wash = oklch(washL, chroma * 0.5, hue)
        }
        let fill = walk(from: light ? 0.75 : 0.55, chroma: chroma * 1.4) { clears($0, grounds, fillFloor) }
        let ink = walk(from: oklab(fill).l, chroma: chroma * 1.4) { clears($0, grounds + [wash], textFloor) }
        return MoodHue(fill: fill, ink: ink, wash: wash)
    }

    static func contrast(_ a: RGBA, _ b: RGBA) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func luminance(_ c: RGBA) -> Double {
        0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    private static func linear(_ byte: UInt8) -> Double {
        let c = Double(byte) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func gamma(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }

    private static func over(_ c: RGBA, _ ground: RGBA) -> RGBA {
        if c.isOpaque { return c }
        let a = c.alpha
        func mix(_ x: UInt8, _ y: UInt8) -> UInt32 { UInt32((Double(x) * a + Double(y) * (1 - a)).rounded()) }
        return RGBA(mix(c.r, ground.r) << 24 | mix(c.g, ground.g) << 16 | mix(c.b, ground.b) << 8 | 0xFF)
    }

    // OKLab (Björn Ottosson, 2020), sRGB with a D65 white.

    private static func oklab(_ c: RGBA) -> (l: Double, a: Double, b: Double) {
        let r = linear(c.r), g = linear(c.g), b = linear(c.b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (
            0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }

    private static func linearRGB(_ l: Double, _ c: Double, _ hue: Double) -> [Double]? {
        let a = c * cos(hue * .pi / 180), b = c * sin(hue * .pi / 180)
        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let lc = l_ * l_ * l_, mc = m_ * m_ * m_, sc = s_ * s_ * s_
        let rgb = [
            4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc,
            -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc,
            -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc,
        ]
        return rgb.allSatisfy { $0 >= -1e-4 && $0 <= 1 + 1e-4 } ? rgb : nil
    }

    /// The colour at that lightness and hue, chroma lowered until sRGB holds it.
    private static func oklch(_ l: Double, _ c: Double, _ hue: Double) -> RGBA {
        let lightness = min(max(l, 0), 1)
        var chroma = c
        var rgb = linearRGB(lightness, 0, hue)!
        while chroma > 0 {
            if let held = linearRGB(lightness, chroma, hue) {
                rgb = held
                break
            }
            chroma -= 0.002
        }
        func byte(_ v: Double) -> UInt32 { UInt32(min(max((gamma(min(max(v, 0), 1)) * 255).rounded(), 0), 255)) }
        return RGBA(byte(rgb[0]) << 24 | byte(rgb[1]) << 16 | byte(rgb[2]) << 8 | 0xFF)
    }
}
