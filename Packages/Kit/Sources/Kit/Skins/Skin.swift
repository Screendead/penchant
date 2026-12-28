import SwiftUI

#if canImport(UIKit) && !os(watchOS)
    import UIKit
#endif

/// The parts of the kit a skin may draw chrome for.
public enum SkinPart: String, Sendable, Hashable, CaseIterable {
    case primaryButton, secondButton, quietButton, roundButton, glyph, logButton
    case choiceRow, field, linkRow, undoBar
    /// A card that is itself a button.
    case card
    /// A choice among a few, and the one chosen: a chip on its own, or a stretch of `Segments`' track.
    case chip, chipOn, segment, segmentOn
    /// The bar under every place, and in it a place and the one shown.
    case bar, place, placeOn
}

/// One-off overlays a skin may play.
public enum SkinMoment: String, Sendable, Hashable, CaseIterable { case launch, themeChosen, entrySaved }

/// A bar's figures, each a share of its width.
public struct SkinMeter: Sendable, Hashable {
    public var share: Double
    /// A stretch to aim for, as a goal's range.
    public var window: ClosedRange<Double>?
    /// A second share, as a tick.
    public var mark: Double?
    public var ink: Color

    public init(share: Double, window: ClosedRange<Double>? = nil, mark: Double? = nil, ink: Color) {
        self.share = share
        self.window = window
        self.mark = mark
        self.ink = ink
    }
}

public enum TranscriptRole: String, Sendable, Hashable, CaseIterable { case person, coach, working, action }

/// How one kind of line in the coach's thread is set.
public struct TranscriptStyle: Sendable, Hashable {
    public enum Shape: Sendable, Hashable { case bubble, line, outline, glass }

    public var shape: Shape
    public var type: TypeStyle
    public var ink: Ink
    /// Set before each line: Terminal's prompt.
    public var prefix: String
    /// Milliseconds a character when a line is typed in; 0 shows it at once.
    public var typedMs: Int

    public init(shape: Shape = .bubble, type: TypeStyle = TypeScale.bodyL, ink: Ink = .text, prefix: String = "", typedMs: Int = 0) {
        self.shape = shape
        self.type = type
        self.ink = ink
        self.prefix = prefix
        self.typedMs = typedMs
    }
}

/// Frames a second for each moving layer; 0 draws it once.
public struct AmbientRates: Sendable, Hashable {
    public var backdrop: Double
    public var veil: Double
    public var dial: Double

    public init(backdrop: Double = 0, veil: Double = 0, dial: Double = 0) {
        self.backdrop = backdrop
        self.veil = veil
        self.dial = dial
    }

    public static let still = AmbientRates()
}

/// What stands on a ground. Over `cards` a backdrop may be as bright as it likes, since text there has a card behind
/// it; over `words` it stays dark enough to read bare text on.
public enum SkinGroundKind: String, Sendable, Hashable, CaseIterable { case words, cards }

/// A bead's place on the dial for a skin's face: its centre in the dial's own points from the middle, and its hue.
public struct SkinBead: Sendable, Hashable {
    public let center: CGPoint
    public let slot: Int

    public init(center: CGPoint, slot: Int) {
        self.center = center
        self.slot = slot
    }
}

/// What a theme draws beyond its tokens. Every hook returns the same picture for the same input, keeps nothing
/// between frames, and returns nil to draw nothing. What moves is a hook of its own, apart from what stands still
/// beside it, so a frame of one never redraws the other. Skins draw with `Canvas`, gradients and shapes here; a skin
/// that needs a Metal shader lives in the app target, since `ShaderLibrary` is missing on watchOS.
@MainActor public protocol Skin: Sendable {
    /// Over a part, in the part's own bounds; it may draw past them. Never hit-testable.
    func chrome(_ part: SkinPart, pressed: Bool, look: Look) -> AnyView?
    /// What moves on a part at rest, over its chrome: Terminal's cursor, the glint on Neon's Log button.
    func chromeMotion(_ part: SkinPart, look: Look, t: TimeInterval) -> AnyView?
    /// Frames a second for `chromeMotion`; 0 has none.
    func chromeRate(_ part: SkinPart) -> Double
    /// Whether `chrome` draws the part's edge, so Kit leaves its own line off.
    func drawsEdge(_ part: SkinPart) -> Bool
    /// Behind every place and flow.
    func backdrop(look: Look, t: TimeInterval, under: SkinGroundKind) -> AnyView?
    /// Over the window; never hit-testable.
    func veil(look: Look, t: TimeInterval) -> AnyView?
    /// Over the dial's face, in a square of `diameter`: what stands still.
    func dialRest(look: Look, diameter: CGFloat) -> AnyView?
    /// Over `dialRest`, under the beads: what moves.
    func dialFace(look: Look, t: TimeInterval, diameter: CGFloat, beads: [SkinBead]) -> AnyView?
    var ambientRates: AmbientRates { get }
    /// Seconds a moment plays; 0 has none.
    func momentSpan(_ moment: SkinMoment) -> TimeInterval
    /// `anchors` are the places on screen a moment may draw between, as Neon's laser from the Log button to the ring.
    /// `leaving` is the window as the theme before drew it, for `themeChosen`.
    func moment(_ moment: SkinMoment, look: Look, progress: Double, anchors: SkinAnchors, leaving: Image?) -> AnyView?
    func transcript(_ role: TranscriptRole) -> TranscriptStyle
    /// Whether the coach's thread is a terminal session: a time and a prompt before what is typed, plain lines for what
    /// comes back, and what acts in brackets.
    var session: Bool { get }
    /// The edge of a line of the thread that has one, in its bounds; nil: a plain hairline.
    func transcriptEdge(_ role: TranscriptRole, look: Look) -> AnyView?
    /// A section's heading in the theme's own words and inks; nil: small muted words. `closes` is false where the text
    /// is too large for a rule after the words.
    func heading(_ words: String, closes: Bool) -> Text?
    /// A place in the bar written out instead of drawn as an icon over its name.
    func placeWords(_ name: String, index: Int, on: Bool) -> String?
    /// A bar filled to a share of its width, in the theme's own drawing; nil: a plain rounded bar.
    func meter(_ meter: SkinMeter, look: Look) -> AnyView?
    /// Whether cards and round buttons stand off the page on a soft shadow.
    func raises(_ look: Look) -> Bool

    /// Seconds a press effect plays after the release (it plays while held too); 0 has none. Under Reduce Motion no
    /// press effect plays.
    func pressSpan(_ part: SkinPart, look: Look) -> TimeInterval
    /// Over a pressed part, in its bounds, held and for `pressSpan` after: Terminal's particles and pane scan, Neon's
    /// bloom pulse, streak and sparks. Under Dim Flashing Lights (`look.dimFlashingLights`) nothing in it flashes.
    func press(_ part: SkinPart, phase: SkinPressPhase, look: Look) -> AnyView?
    /// Whether the part itself is redrawn through a press by `pressWrap`.
    func wrapsPress(_ part: SkinPart) -> Bool
    /// The real control through every press and at rest: Terminal's tear and colour guns. Return the same view type
    /// for every phase, or the label is rebuilt mid-press. A part holding a text field is not wrapped: a `layerEffect`
    /// blanks it.
    func pressWrap(_ part: SkinPart, phase: SkinPressPhase, look: Look, content: AnyView) -> AnyView
    /// Felt as the finger goes down.
    func pressHaptic(_ part: SkinPart) -> Haptic?
    /// Copies drawn behind a heading's text (the display steps).
    func headingGlow(_ style: TypeStyle, look: Look) -> [SkinShadow]
    /// Drawn behind small words that stand on the backdrop itself, so they read over its brightest part.
    func skyGlow(look: Look) -> [SkinShadow]
    func chartLook(look: Look) -> ChartLook
    /// Over a card, in its bounds. Still: a dozen are on screen at once.
    func card(_ card: SkinCard, look: Look) -> AnyView?
    /// `card` for one so tall that a picture its size would be more than the phone can hold: plain strokes.
    func tallCard(_ card: SkinCard, look: Look) -> AnyView?
    /// Whether `card` draws the card's edge, so Kit leaves its own line off.
    var drawsCardEdge: Bool { get }
    /// Seconds a transition plays; 0 has none.
    func transitionSpan(_ transition: SkinTransition, look: Look) -> TimeInterval
    /// Over the changing page or place at `progress`, 0 to 1, while it plays. Never a wrap of the page: a page that
    /// changes its place in the tree loses its scroll and focus. `leaving` is the window before the change, at its own
    /// size from the top left; nil for a flow's page, which slides away by itself.
    func transition(_ transition: SkinTransition, look: Look, progress: Double, leaving: Image?) -> AnyView?
    /// The words' and ground's colours on the bar after a change.
    func notice(_ look: Look) -> (ground: RGBA, ink: RGBA)
    /// Seconds a part takes to come on when it first appears; 0 is there at once.
    func arrivalSpan(_ part: SkinPart) -> TimeInterval
    /// How lit an arriving part is, 0 to 1.
    func arrival(_ part: SkinPart, progress: Double) -> Double
    /// Seconds a card's edge takes to draw itself when it first appears.
    var cardArrivalSpan: TimeInterval { get }
    /// In place of `card` while the edge draws itself.
    func cardArriving(_ card: SkinCard, look: Look, progress: Double) -> AnyView?
}

extension Skin {
    public func chrome(_ part: SkinPart, pressed: Bool, look: Look) -> AnyView? { nil }
    public func chromeMotion(_ part: SkinPart, look: Look, t: TimeInterval) -> AnyView? { nil }
    public func chromeRate(_ part: SkinPart) -> Double { 0 }
    public func drawsEdge(_ part: SkinPart) -> Bool { false }
    public func backdrop(look: Look, t: TimeInterval, under: SkinGroundKind) -> AnyView? { nil }
    public func veil(look: Look, t: TimeInterval) -> AnyView? { nil }
    public func dialRest(look: Look, diameter: CGFloat) -> AnyView? { nil }
    public func dialFace(look: Look, t: TimeInterval, diameter: CGFloat, beads: [SkinBead]) -> AnyView? { nil }
    public func transcript(_ role: TranscriptRole) -> TranscriptStyle {
        switch role {
        case .person: TranscriptStyle(shape: .bubble)
        case .coach: TranscriptStyle(shape: .line)
        case .working: TranscriptStyle(shape: .line, ink: .muted)
        case .action: TranscriptStyle(shape: .outline, type: TypeScale.label)
        }
    }
    public var session: Bool { false }
    public func transcriptEdge(_ role: TranscriptRole, look: Look) -> AnyView? { nil }
    public func heading(_ words: String, closes: Bool) -> Text? { nil }
    public func placeWords(_ name: String, index: Int, on: Bool) -> String? { nil }
    public func meter(_ meter: SkinMeter, look: Look) -> AnyView? { nil }
    public func raises(_ look: Look) -> Bool { false }
    public var ambientRates: AmbientRates { .still }
    public func momentSpan(_ moment: SkinMoment) -> TimeInterval { 0 }
    public func moment(_ moment: SkinMoment, look: Look, progress: Double, anchors: SkinAnchors, leaving: Image?) -> AnyView? { nil }
    public func pressSpan(_ part: SkinPart, look: Look) -> TimeInterval { 0 }
    public func press(_ part: SkinPart, phase: SkinPressPhase, look: Look) -> AnyView? { nil }
    public func wrapsPress(_ part: SkinPart) -> Bool { false }
    public func pressWrap(_ part: SkinPart, phase: SkinPressPhase, look: Look, content: AnyView) -> AnyView { content }
    public func pressHaptic(_ part: SkinPart) -> Haptic? { nil }
    public func headingGlow(_ style: TypeStyle, look: Look) -> [SkinShadow] { [] }
    public func skyGlow(look: Look) -> [SkinShadow] { [] }
    public func chartLook(look: Look) -> ChartLook { .standard(look) }
    public func card(_ card: SkinCard, look: Look) -> AnyView? { nil }
    public func tallCard(_ card: SkinCard, look: Look) -> AnyView? { self.card(card, look: look) }
    public var drawsCardEdge: Bool { false }
    public func transitionSpan(_ transition: SkinTransition, look: Look) -> TimeInterval { 0 }
    public func transition(_ transition: SkinTransition, look: Look, progress: Double, leaving: Image?) -> AnyView? { nil }
    public func notice(_ look: Look) -> (ground: RGBA, ink: RGBA) { (look.palette.text, look.palette.bg) }
    public func arrivalSpan(_ part: SkinPart) -> TimeInterval { 0 }
    public func arrival(_ part: SkinPart, progress: Double) -> Double { 1 }
    public var cardArrivalSpan: TimeInterval { 0 }
    public func cardArriving(_ card: SkinCard, look: Look, progress: Double) -> AnyView? { nil }
}

/// Paper: tokens only.
public struct PaperSkin: Skin {
    public init() {}

    public func raises(_ look: Look) -> Bool { look.brightness == .light }

    public func transitionSpan(_ transition: SkinTransition, look: Look) -> TimeInterval {
        transition == .placeSwitched ? Double(Durations.placeSwitch) / 1000 : 0
    }

    /// The old place goes in the first third, then the new one comes up out of the page.
    public func transition(_ transition: SkinTransition, look: Look, progress: Double, leaving: Image?) -> AnyView? {
        guard let leaving else { return nil }
        return AnyView(
            Canvas { context, size in
                context.opacity = progress < Self.handover ? 1 : 1 - (progress - Self.handover) / (1 - Self.handover)
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(look.palette.bg.color))
                context.opacity = max(0, 1 - progress / Self.handover)
                context.draw(leaving, at: .zero, anchor: .topLeading)
            })
    }

    static let handover = 0.35
}

/// The skin for each theme id. Terminal's and Neon's are registered by whichever target can draw them: the app
/// registers the full ones at launch, widgets and the Watch keep the still ones here.
@MainActor public enum Skins {
    private static var table: [String: any Skin] = [
        Theme.terminal.id: TerminalStill(), Theme.neon.id: NeonStill(),
    ]

    public static func register(_ skin: any Skin, for theme: Theme) { table[theme.id] = skin }

    public static func skin(for theme: Theme) -> any Skin { table[theme.id] ?? PaperSkin() }
}

extension Look {
    @MainActor public var skin: any Skin { Skins.skin(for: theme) }
}

// MARK: The ambient clock

/// When the moving layers last had a reason to move. One for the process: every layer reads the same rest state.
///
/// Layers observe only `stillness`, `covered` and the power conditions, which change at the few moments a rate can
/// change; a touch while everything already moves changes nothing they read, so it redraws nothing.
@MainActor @Observable public final class AmbientClock {
    public static let shared = AmbientClock()

    /// How long since the last touch, in the steps where a rate can change: 3 s, 10 s and 30 s.
    public enum Stillness: Int, Sendable, CaseIterable {
        case touched, settling, idle, asleep

        public init(idle: TimeInterval) {
            self = idle < 3 ? .touched : idle < 10 ? .settling : idle < 30 ? .idle : .asleep
        }

        /// The idle time at this step's start: every rate is the same through a step.
        public var idle: TimeInterval { [0, 3, 10, 30][rawValue] }
    }

    public private(set) var stillness = Stillness.touched
    @ObservationIgnored public private(set) var lastTouch = Date()
    private var isCovered = false
    private var conditions = 0
    @ObservationIgnored private var stepper: Task<Void, Never>?
    @ObservationIgnored private var watchers: [NSObjectProtocol] = []

    /// A flow, menu or dialog covers the place.
    public var covered: Bool {
        get { isCovered }
        set { if newValue != isCovered { isCovered = newValue } }
    }

    init() {
        let center = NotificationCenter.default
        var names = [ProcessInfo.thermalStateDidChangeNotification]
        #if !os(macOS)
            names.append(.NSProcessInfoPowerStateDidChange)
        #endif
        watchers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { AmbientClock.shared.conditions &+= 1 }
            }
        }
        step()
    }

    /// A touch, a press, a place change or a page arriving.
    public func touch() {
        lastTouch = Date()
        if stillness != .touched { stillness = .touched }
        if stepper == nil { step() }
    }

    /// Moves `stillness` on at each step's edge until it is asleep; a touch on the way restarts the count.
    private func step() {
        stepper = Task { [weak self] in
            while let clock = self {
                let idle = Date().timeIntervalSince(clock.lastTouch)
                let now = Stillness(idle: idle)
                if now != clock.stillness { clock.stillness = now }
                guard now != .asleep else { break }
                let edge = Stillness(rawValue: now.rawValue + 1)!.idle
                try? await Task.sleep(for: .seconds(edge - idle + 0.01))
            }
            self?.stepper = nil
        }
    }

    /// Frames a second for a layer whose own rate is `base` now; 0 holds the frame.
    public func rate(_ base: Double) -> Double {
        _ = conditions
        return Self.rate(
            base, idle: stillness.idle, covered: isCovered, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            thermal: ProcessInfo.processInfo.thermalState)
    }

    /// `themes-and-design.md` section 8: 8 fps after 10 s idle, still after 30 s; low power or a warm phone at most
    /// 10 fps and still after 3 s; a hot phone, nothing.
    public nonisolated static func rate(
        _ base: Double, idle: TimeInterval, covered: Bool, lowPower: Bool, thermal: ProcessInfo.ThermalState
    ) -> Double {
        guard base > 0, !covered, thermal != .serious, thermal != .critical else { return 0 }
        if lowPower || thermal == .fair { return idle >= 3 ? 0 : min(base, 10) }
        if idle >= 30 { return 0 }
        return idle >= 10 ? min(base, 8) : base
    }
}

extension EnvironmentValues {
    /// A fixed time for every moving layer: renders and contact sheets set it, so a frame can be drawn alone.
    @Entry public var ambientTime: TimeInterval? = nil
    /// Tells apart parts of one kind that move by chance: each place in the bar.
    @Entry public var skinSeed = 0
}

/// Draws `content` at the ambient time: once under Reduce Motion or a fixed `ambientTime`, else at `rate` frames a
/// second while the clock says to move.
public struct Ambient<Content: View>: View {
    let rate: Double
    let content: (TimeInterval) -> Content
    @Environment(\.look) private var look
    @Environment(\.ambientTime) private var fixed
    @Environment(\.scenePhase) private var phase

    public init(rate: Double, @ViewBuilder content: @escaping (TimeInterval) -> Content) {
        self.rate = rate
        self.content = content
    }

    public var body: some View {
        if let fixed {
            content(fixed)
        } else if look.reduceMotion || rate <= 0 {
            content(0)
        } else {
            let now = AmbientClock.shared.rate(rate)
            TimelineView(.animation(minimumInterval: 1 / max(now, 1), paused: now <= 0 || phase != .active)) { context in
                content(context.date.timeIntervalSinceReferenceDate)
            }
        }
    }
}

// MARK: Arrival

/// Draws `content` through `span` seconds from its first appearance, then once more at 1 and never again.
struct Arrival<Content: View>: View {
    let span: TimeInterval
    @ViewBuilder let content: (Double) -> Content
    @Environment(\.look) private var look
    @Environment(\.ambientTime) private var fixed
    @State private var from: Date?
    @State private var done = false

    var body: some View {
        if span <= 0 || done || look.reduceMotion || fixed != nil {
            content(1)
        } else {
            TimelineView(.animation) { context in
                content(from.map { min(1, max(0, context.date.timeIntervalSince($0) / span)) } ?? 0)
            }
            .task {
                from = Date()
                try? await Task.sleep(for: .seconds(span))
                done = true
            }
        }
    }
}

// MARK: Call sites

struct SkinChrome: ViewModifier {
    let part: SkinPart
    let pressed: Bool
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let skin = look.skin
        let rate = skin.chromeRate(part)
        // Every part but these two has a ground of its own.
        content.transformEnvironment(\.onSky) { if part != .quietButton && part != .glyph { $0 = false } }.overlay {
            ZStack {
                Arrival(span: skin.arrivalSpan(part)) { k in
                    skin.chrome(part, pressed: pressed, look: look).opacity(k < 1 ? skin.arrival(part, progress: k) : 1)
                }
                if rate > 0 { Ambient(rate: rate) { t in skin.chromeMotion(part, look: look, t: t) } }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .animation(look.reduceMotion ? look.change() : nil, value: pressed)
        }
        // The dress is drawn past the part's edge: a screen reader's box would take it in and overlap the next control.
        .contentShape(.accessibility, Rectangle())
    }
}

/// A button style that tells the skin when its part is held down.
public struct SkinPress: ButtonStyle {
    let part: SkinPart

    public init(_ part: SkinPart) { self.part = part }

    public func makeBody(configuration: Configuration) -> some View {
        SkinPressBody(part: part, label: configuration.label, pressed: configuration.isPressed)
    }
}

/// The ground a window, a place or a page stands on: the theme's `bg`, then the skin's backdrop over it. A page that
/// covers another paints its own, the same picture at the same time, so nothing shows through.
struct SkinGround: ViewModifier {
    let under: SkinGroundKind
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let skin = look.skin
        content.environment(\.onSky, under == .cards).background {
            ZStack {
                look.palette.bg.color
                Ambient(rate: skin.ambientRates.backdrop) { t in skin.backdrop(look: look, t: t, under: under) }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
    }
}

struct SkinVeil: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let skin = look.skin
        content.overlay {
            Ambient(rate: skin.ambientRates.veil) { t in skin.veil(look: look, t: t) }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        #if canImport(UIKit) && !os(watchOS)
            .background(TouchFeed().accessibilityHidden(true))
        #endif
    }
}

#if canImport(UIKit) && !os(watchOS)
    /// Tells the ambient clock of every touch in its window, a scroll or a read as much as a press.
    private struct TouchFeed: UIViewRepresentable {
        func makeUIView(context: Context) -> Hook { Hook() }
        func updateUIView(_ view: Hook, context: Context) {}

        final class Hook: UIView {
            override func didMoveToWindow() {
                super.didMoveToWindow()
                guard let window, !(window.gestureRecognizers ?? []).contains(where: { $0 is Watcher }) else { return }
                window.addGestureRecognizer(Watcher())
            }
        }

        /// Never recognises and delays nothing: it only sees touches go down and lift.
        final class Watcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
            init() {
                super.init(target: nil, action: nil)
                cancelsTouchesInView = false
                delaysTouchesBegan = false
                delaysTouchesEnded = false
                delegate = self
            }

            override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { AmbientClock.shared.touch() }

            override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
                AmbientClock.shared.touch()
                state = .failed
            }

            override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
                AmbientClock.shared.touch()
                state = .failed
            }

            override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
            override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

            func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
                true
            }
        }
    }
#endif

extension View {
    /// The skin's chrome over a part that is not a button.
    public func skinned(_ part: SkinPart) -> some View { modifier(SkinChrome(part: part, pressed: false)) }

    /// The theme's ground behind this view: `bg` and the skin's backdrop. Every place and page uses this, never
    /// `palette.bg` itself. A page with bare words where the backdrop is brightest says `words`.
    public func ground(under kind: SkinGroundKind = .cards) -> some View { modifier(SkinGround(under: kind)) }

    /// The skin's veil over this view: once per window.
    public func skinVeil() -> some View { modifier(SkinVeil()) }

    /// Plays the skin's overlay for `moment` at `progress`, 0 to 1.
    public func skinMoment(_ moment: SkinMoment?, progress: Double, leaving: Image? = nil) -> some View {
        modifier(SkinMomentOverlay(moment: moment, progress: progress, leaving: leaving))
    }
}

struct SkinMomentOverlay: ViewModifier {
    let moment: SkinMoment?
    let progress: Double
    let leaving: Image?
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(SkinAnchorKey.self) { anchors in
            if let moment, !look.reduceMotion {
                GeometryReader { geo in
                    let frames = SkinAnchors(anchors.mapValues { geo[$0] })
                    look.skin.moment(moment, look: look, progress: progress, anchors: frames, leaving: leaving)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(.opacity)
            }
        }
    }
}
