import CoreText
import SwiftUI

/// The text colours a screen may ask for by role.
public enum Ink: Sendable { case text, muted, accent, onAccent, danger }

/// What a view draws with: the theme, its palette for the scheme in force, the faces and whether motion is reduced.
/// `themed()` puts one in the environment; views read `@Environment(\.look)`.
public struct Look: Sendable {
    public let theme: Theme
    public let brightness: Brightness
    public let faces: FaceSet
    public let reduceMotion: Bool
    /// Dim Flashing Lights: skins drop every flash and flicker, even with motion on.
    public let dimFlashingLights: Bool

    public init(
        theme: Theme = .paper, brightness: Brightness = .light, faces: FaceSet = .redHat, reduceMotion: Bool = false,
        dimFlashingLights: Bool = false
    ) {
        self.theme = theme
        self.brightness = brightness
        self.faces = faces
        self.reduceMotion = reduceMotion
        self.dimFlashingLights = dimFlashingLights
    }

    public var palette: Palette { theme.palette(brightness) }

    public func font(_ style: TypeStyle) -> Font { .kit(style, faces: faces) }

    public func corner(_ radius: CGFloat) -> CGFloat { theme.corner(radius) }

    /// A ground that stands off the page where the theme raises its cards: light Paper's soft shadow under it.
    @MainActor public func raised(_ ground: RGBA) -> AnyShapeStyle {
        guard skin.raises(self) else { return AnyShapeStyle(ground.color) }
        return AnyShapeStyle(ground.color.shadow(.drop(color: palette.text.color.opacity(0.07), radius: 4, y: 2)))
    }

    public func color(_ ink: Ink) -> Color {
        switch ink {
        case .text: palette.text.color
        case .muted: palette.muted.color
        case .accent: palette.accent.color
        case .onAccent: palette.onAccent.color
        case .danger: palette.danger.color
        }
    }

    /// The animation for a change: `curve` over `milliseconds`, or one 150 ms fade under Reduce Motion.
    public func change(_ curve: MotionCurve = Curves.enter, milliseconds: Int = Durations.fadeThrough) -> Animation {
        curve.animation(milliseconds: milliseconds, reduceMotion: reduceMotion)
    }

    /// How something arrives or leaves: `moving` normally, a plain fade under Reduce Motion.
    public func transition(_ moving: AnyTransition) -> AnyTransition { reduceMotion ? .opacity : moving }

    /// A habit's fill by its place in creation order (archived habits counted).
    public func habitFill(slot: Int) -> Color { palette.habit(slot, from: palette.data).color }

    /// A habit's hue as text and thin marks.
    public func habitInk(slot: Int) -> Color { palette.habit(slot, from: palette.dataInk).color }
}

extension EnvironmentValues {
    @Entry public var look = Look()
}

struct Themed: ViewModifier {
    let theme: Theme
    let still: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimFlashing

    func body(content: Content) -> some View {
        let look = Look(
            theme: theme, brightness: Brightness(scheme), faces: theme.faces(), reduceMotion: reduceMotion || still,
            dimFlashingLights: dimFlashing)
        content
            .foregroundStyle(look.palette.text.color)
            .tint(look.palette.accent.color)
            .ground()
            .skinVeil()
            // Last: the ground and the veil read the look too, and outside it they draw the parent's theme.
            .environment(\.look, look)
    }
}

/// The theme's colour, type and shape with no ground: for widgets, controls and the Watch, which draw on the
/// system's own background.
struct Dressed: ViewModifier {
    let theme: Theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimFlashing

    func body(content: Content) -> some View {
        let look = Look(
            theme: theme, brightness: Brightness(scheme), faces: theme.faces(), reduceMotion: reduceMotion,
            dimFlashingLights: dimFlashing)
        content.environment(\.look, look).foregroundStyle(look.palette.text.color).tint(look.palette.accent.color)
    }
}

struct Typed: ViewModifier {
    let style: TypeStyle
    let ink: Ink
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.font(look.font(style)).tracking(style.tracking).foregroundStyle(look.color(ink))
            .modifier(SkinGlow(glow: Self.headings.contains(style) ? look.skin.headingGlow(style, look: look) : []))
    }

    static let headings: Set<TypeStyle> = [TypeScale.displayXL, TypeScale.displayL, TypeScale.displayM]
}

struct ButtonWords: ViewModifier {
    let ink: Ink
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.type(TypeScale.label, ink).textCase(look.faces.upperCaseLabels ? .uppercase : nil)
    }
}

struct Changes<V: Equatable>: ViewModifier {
    let value: V
    let curve: MotionCurve
    let milliseconds: Int
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.animation(look.change(curve, milliseconds: milliseconds), value: value)
    }
}

struct Felt<T: Equatable>: ViewModifier {
    let haptic: Haptic
    let trigger: T
    @State private var echo = 0

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(haptic.feedback, trigger: trigger)
            .sensoryFeedback(haptic.feedback, trigger: echo)
            .onChange(of: trigger) {
                guard haptic.count > 1 else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(haptic.gap))
                    echo += 1
                }
            }
    }
}

extension View {
    /// Draws this view and everything in it in `theme`, light or dark as the system says. `still` reduces motion where
    /// the system does not.
    public func themed(_ theme: Theme = .paper, still: Bool = false) -> some View { modifier(Themed(theme: theme, still: still)) }

    /// Sets `theme`'s colour, type and shape on this view without drawing a ground behind it.
    public func dressed(_ theme: Theme = .paper) -> some View { modifier(Dressed(theme: theme)) }

    /// Sets text in a step of the type scale, in one of the ink roles.
    public func type(_ style: TypeStyle, _ ink: Ink = .text) -> some View { modifier(Typed(style: style, ink: ink)) }

    /// Words on a button or a chip: `label`, in capitals where the theme writes them so.
    public func buttonWords(_ ink: Ink = .text) -> some View { modifier(ButtonWords(ink: ink)) }

    /// Animates a change of `value` with the theme's motion, or the 150 ms fade under Reduce Motion.
    public func changes<V: Equatable>(
        on value: V, _ curve: MotionCurve = Curves.enter, milliseconds: Int = Durations.fadeThrough
    ) -> some View {
        modifier(Changes(value: value, curve: curve, milliseconds: milliseconds))
    }

    /// Plays `haptic` each time `trigger` changes.
    public func haptic<T: Equatable>(_ haptic: Haptic, trigger: T) -> some View {
        modifier(Felt(haptic: haptic, trigger: trigger))
    }
}

extension Palette {
    /// Past five the hues come round again, half-way to the text's colour, so a sixth habit is never the first's double;
    /// past ten, half-way to the muted one's.
    func habit(_ slot: Int, from tones: [RGBA]) -> RGBA {
        let tone = tones[HabitMark.hue(slot: slot)]
        return switch (max(slot, 0) / 5) % 3 {
        case 1: tone.mixed(text)
        case 2: tone.mixed(muted)
        default: tone
        }
    }
}

public enum HabitMark: Sendable {
    /// The first five habits are filled beads, the next five rings and the next dotted rings, in the same five hues.
    case filled, ring, dotted

    public init(slot: Int) { self = [.filled, .ring, .dotted][max(slot, 0) / 5 % 3] }

    /// The hue index for a habit's place in creation order.
    public static func hue(slot: Int) -> Int { ((slot % 5) + 5) % 5 }
}

public enum Fonts {
    /// Registers every `.ttf` and `.otf` in `bundle` for this process. Call once at launch, before the first view.
    public static func register(in bundle: Bundle) {
        for kind in ["ttf", "otf"] {
            for url in bundle.urls(forResourcesWithExtension: kind, subdirectory: nil) ?? [] {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}
