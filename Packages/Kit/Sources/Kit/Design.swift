import CoreGraphics
import CoreText
import SwiftUI

/// An sRGB colour as the tokens write it, kept as bytes so contrast is computed on the values a screen shows.
public struct RGBA: Sendable, Hashable, CustomStringConvertible {
    public let r: UInt8, g: UInt8, b: UInt8, a: UInt8

    /// `0xRRGGBBAA`.
    public init(_ hex: UInt32) {
        r = UInt8(hex >> 24 & 0xFF)
        g = UInt8(hex >> 16 & 0xFF)
        b = UInt8(hex >> 8 & 0xFF)
        a = UInt8(hex & 0xFF)
    }

    public var alpha: Double { Double(a) / 255 }

    /// Half this and half `other`.
    func mixed(_ other: RGBA) -> RGBA {
        func half(_ x: UInt8, _ y: UInt8) -> UInt32 { (UInt32(x) + UInt32(y)) / 2 }
        return RGBA(half(r, other.r) << 24 | half(g, other.g) << 16 | half(b, other.b) << 8 | UInt32(a))
    }

    public var isOpaque: Bool { a == 0xFF }

    public var color: Color {
        Color(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: alpha)
    }

    public var description: String {
        String(format: isOpaque ? "#%02X%02X%02X" : "#%02X%02X%02X%02X", r, g, b, a)
    }
}

public enum Brightness: String, Sendable, CaseIterable {
    case light, dark

    public init(_ scheme: ColorScheme) { self = scheme == .dark ? .dark : .light }
}

/// The colour roles. Chrome reads these and never a habit, Train or mood hue.
public struct Palette: Sendable, Hashable {
    public let bg, surface, surface2, text, muted, line, outline, accent, onAccent, danger, dangerContainer: RGBA
    /// Habit hues by slot: fill, ink (text and thin marks), rim (light's bead edge), glow (dark's bead halo).
    public let data, dataInk, dataRim, dataGlow: [RGBA]
    public let spoke, clear, clearInk, scrim, wedgeInk: RGBA

    /// The palette under the design system's token names (`data1`, `data3Ink`, ...), as contrast-pairs.json writes them.
    public var byName: [String: RGBA] {
        var m: [String: RGBA] = [
            "bg": bg, "surface": surface, "surface2": surface2, "text": text, "muted": muted, "line": line,
            "outline": outline, "accent": accent, "onAccent": onAccent, "danger": danger,
            "dangerContainer": dangerContainer, "spoke": spoke, "clear": clear, "clearInk": clearInk,
            "scrim": scrim, "wedgeInk": wedgeInk,
        ]
        for i in 0..<5 {
            m["data\(i + 1)"] = data[i]
            m["data\(i + 1)Ink"] = dataInk[i]
            m["data\(i + 1)Rim"] = dataRim[i]
            m["data\(i + 1)Glow"] = dataGlow[i]
        }
        return m
    }

    /// Every colour that is not a habit hue.
    public var roles: [String: RGBA] { byName.filter { !$0.key.hasPrefix("data") } }
}

public struct TrainHue: Sendable, Hashable {
    /// Fills shapes and draws marks.
    public let fill: RGBA
    /// The hue as text.
    public let ink: RGBA
    /// A soft ground in the hue; draw on it in ink.
    public let wash: RGBA
}

/// Train's five hues, cool to hot: zones 1 to 5.
public struct TrainPalette: Sendable, Hashable {
    public let dusk, tide, leaf, sun, flare: TrainHue
    public let onFill: RGBA

    public var hues: [(name: String, hue: TrainHue)] {
        [("dusk", dusk), ("tide", tide), ("leaf", leaf), ("sun", sun), ("flare", flare)]
    }
}

public enum FaceRole: String, Sendable { case display, text, mono }

/// One step of the type scale. `grows` is false for the dial's labels, which sit in fixed geometry.
public struct TypeStyle: Sendable, Hashable {
    public let face: FaceRole
    public let weight: Int
    public let size: CGFloat
    public let line: CGFloat
    public let tracking: CGFloat
    public let relativeTo: Font.TextStyle
    public let grows: Bool
}

extension TypeStyle {
    /// The same step at `factor` of its size and line, for a row of words that must shrink together.
    public func scaled(_ factor: CGFloat) -> TypeStyle {
        TypeStyle(
            face: face, weight: weight, size: size * factor, line: line * factor, tracking: tracking * factor,
            relativeTo: relativeTo, grows: grows)
    }

    /// The same step in another weight.
    public func weighing(_ weight: Int) -> TypeStyle {
        TypeStyle(face: face, weight: weight, size: size, line: line, tracking: tracking, relativeTo: relativeTo, grows: grows)
    }
}

/// The faces a theme sets text in. Terminal sets every role in one monospace face.
public struct FaceSet: Sendable, Hashable {
    public let display: String
    public let text: String
    public let mono: String
    /// Size multiplier, so a line holds the same characters whichever face is present.
    public let scale: CGFloat
    public let upperCaseLabels: Bool

    public func name(_ role: FaceRole) -> String {
        switch role {
        case .display: display
        case .text: text
        case .mono: mono
        }
    }

    public static let redHat = FaceSet(
        display: Faces.display, text: Faces.text, mono: Faces.mono, scale: 1, upperCaseLabels: false)

    /// Terminal's faces: one face in every role, sized so a line holds what a `terminalScaleCell` cell would. Its
    /// weights are drawn by `tools/embolden-3270.py`.
    public static let terminal = FaceSet(
        display: Faces.terminal, text: Faces.terminal, mono: Faces.terminal,
        scale: Faces.terminalScaleCell / Faces.terminalCell, upperCaseLabels: true)
}

public enum FontProbe {
    /// Whether a face of this family is registered; CoreText substitutes another family when it is not.
    public static func isAvailable(_ family: String) -> Bool {
        let font = CTFontCreateWithName(family as CFString, 12, nil)
        return CTFontCopyFamilyName(font) as String == family
    }
}

extension MotionCurve {
    /// How far a change is at `progress` of its time, for drawing something in step with it.
    public func value(at progress: Double) -> Double {
        guard case let .cubic(x1, y1, x2, y2) = self else { return progress }
        return UnitCurve.bezier(startControlPoint: UnitPoint(x: x1, y: y1), endControlPoint: UnitPoint(x: x2, y: y2)).value(at: progress)
    }
}

extension Font {
    /// `style` in `faces`, growing with Dynamic Type from its text style unless it sits in fixed geometry.
    public static func kit(_ style: TypeStyle, faces: FaceSet = .redHat) -> Font {
        let family = faces.name(style.face)
        let size = style.size * faces.scale
        func font(_ name: String) -> Font {
            style.grows ? .custom(name, size: size, relativeTo: style.relativeTo) : .custom(name, fixedSize: size)
        }
        if let cut = Cuts.named[family]?[style.weight] { return font(cut).monospacedDigit() }
        return font(family).weight(Font.Weight(css: style.weight)).monospacedDigit()
    }
}

/// Each bundled family's cuts by the name CoreText knows them under. Asked for by weight, a family gives the nearest cut
/// by the system's own scale, which takes black for Red Hat's extra bold.
private enum Cuts {
    /// Made at the first use, after `Fonts.register`; empty for a family that is not registered.
    static let named: [String: [Int: String]] = {
        let words = [300: "_Light", 400: "", 500: "_Medium", 600: "_SemiBold", 700: "_Bold", 800: "_ExtraBold", 900: "_Black"]
        // On a dark ground 3270's own regular is too faint for reading.
        var all = [Faces.terminal: words.mapValues { _ in "3270-Medium" }]
        all[Faces.terminal]?.merge([500: "SemiBold", 600: "Bold", 700: "Bold", 800: "Black", 900: "Black"].mapValues { "3270-" + $0 }) { $1 }
        for family in [Faces.display, Faces.text, Faces.mono] {
            all[family] = words.mapValues { family.filter { $0 != " " } + "-Regular" + $0 }
        }
        return all.mapValues { cuts in
            cuts.filter { CTFontCopyPostScriptName(CTFontCreateWithName($0.value as CFString, 12, nil)) as String == $0.value }
        }
    }()
}

extension Font.Weight {
    init(css: Int) {
        self =
            switch css {
            case ..<150: .ultraLight
            case ..<250: .thin
            case ..<350: .light
            case ..<450: .regular
            case ..<550: .medium
            case ..<650: .semibold
            case ..<750: .bold
            case ..<850: .heavy
            default: .black
            }
    }
}

public struct Theme: Sendable, Identifiable {
    /// Never renamed: a device stores it.
    public let id: String
    public let name: String
    public let palettes: [Brightness: Palette]
    public let train: [Brightness: TrainPalette]
    /// Square themes draw every corner at 0.
    public let square: Bool
    public let terminalFace: Bool

    public var brightnesses: [Brightness] { Brightness.allCases.filter { palettes[$0] != nil } }

    /// The palette for `brightness`, or the theme's only one when it offers a single brightness.
    public func palette(_ brightness: Brightness) -> Palette {
        palettes[brightness] ?? palettes[brightnesses[0]]!
    }

    public func trainPalette(_ brightness: Brightness) -> TrainPalette {
        train[brightness] ?? train[brightnesses[0]]!
    }

    public func corner(_ radius: CGFloat) -> CGFloat { square ? 0 : radius }

    public func faces() -> FaceSet { terminalFace ? .terminal : .redHat }

    public static let all: [Theme] = [.paper, .terminal, .neon]

    /// A stored id this build does not know opens in Paper.
    public static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? .paper }
}

public enum MotionCurve: Sendable, Hashable {
    case cubic(Double, Double, Double, Double)
    case spring(mass: Double, stiffness: Double, damping: Double)

    /// Under Reduce Motion nothing travels, sweeps or springs: every change is one short fade.
    public func animation(milliseconds: Int, reduceMotion: Bool) -> Animation {
        if reduceMotion { return .easeInOut(duration: Double(Durations.reducedFade) / 1000) }
        switch self {
        case let .cubic(x1, y1, x2, y2):
            return .timingCurve(x1, y1, x2, y2, duration: Double(milliseconds) / 1000)
        case let .spring(mass, stiffness, damping):
            return .interpolatingSpring(mass: mass, stiffness: stiffness, damping: damping)
        }
    }
}
