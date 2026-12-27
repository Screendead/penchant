import SwiftUI

#if canImport(Charts)
    import Charts
#endif

// MARK: Press

/// Where a press stands: how long since the part went down, and since it came up (nil while held). A skin draws its
/// press effects from this alone, so a contact sheet can fix any frame with `\.skinPressPhase`.
public struct SkinPressPhase: Sendable, Hashable {
    public var sinceDown: TimeInterval
    public var sinceUp: TimeInterval?

    public init(sinceDown: TimeInterval, sinceUp: TimeInterval? = nil) {
        self.sinceDown = sinceDown
        self.sinceUp = sinceUp
    }

    public var held: Bool { sinceUp == nil }

    /// No press: long past.
    public static let rest = SkinPressPhase(sinceDown: .infinity, sinceUp: .infinity)
}

extension EnvironmentValues {
    /// Fixes every skinned part's press at one phase: for renders.
    @Entry public var skinPressPhase: SkinPressPhase? = nil
}

// MARK: Transitions

/// A page or place changing, for skins that dress it: Terminal's typed-in page and torn frame, Neon's VHS swipe and
/// scan line. `pagePopped` plays on the page a Back reveals, `pageTurnedBack` on a flow stepping to an earlier page.
public enum SkinTransition: String, Sendable, Hashable, CaseIterable {
    case pagePushed, pagePopped, pageTurned, pageTurnedBack, placeSwitched
}

/// Which way the last move went: `.forward` when a page was pushed or a flow opened, `.back` when one closed.
public enum NavDirection: String, Sendable, Hashable { case forward, back }

extension EnvironmentValues {
    @Entry public var navDirection: NavDirection = .forward
}

/// The glyphs Kit's own controls draw; the app supplies each theme's drawing through `\.kitGlyph`.
public enum KitGlyph: String, Sendable, Hashable { case back, log }

extension EnvironmentValues {
    /// A glyph at `size` points square, in the foreground style. Nil: Kit's plain mark.
    @Entry public var kitGlyph: (@MainActor @Sendable (KitGlyph, CGFloat) -> AnyView)? = nil
}

// MARK: Cards

/// The kit's cards a skin may dress beyond `SkinPart`: a pane across the page, a small tile, Today's Need.
public enum SkinCard: String, Sendable, Hashable, CaseIterable {
    case pane, tile, needCard

    public var radius: CGFloat { self == .tile ? Radius.tile : Radius.card }
}

// MARK: Glow

/// One copy of a heading drawn behind it: Terminal's red and blue offsets and blurred self.
public struct SkinShadow: Sendable, Hashable {
    public var color: Color
    public var radius: CGFloat
    public var x: CGFloat
    public var y: CGFloat

    public init(_ color: Color, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) {
        self.color = color
        self.radius = radius
        self.x = x
        self.y = y
    }
}

// MARK: Charts

/// How a theme styles Swift Charts.
public struct ChartLook: Sendable, Hashable {
    public enum Join: Sendable, Hashable { case curved, straight, stepped }
    public enum Point: Sendable, Hashable { case none, circle, square }

    public var join: Join
    public var point: Point
    public var pointSize: CGFloat
    public var lineWidth: CGFloat
    public var line: Color
    public var grid: Color
    /// Empty draws the grid solid; Terminal's is `[1, 3]`.
    public var gridDash: [CGFloat]
    public var axis: TypeStyle
    public var axisInk: Color
    public var barCorner: CGFloat
    public var glow: [SkinShadow]

    public init(
        join: Join = .curved, point: Point = .circle, pointSize: CGFloat = 6, lineWidth: CGFloat = 2, line: Color,
        grid: Color, gridDash: [CGFloat] = [], axis: TypeStyle = TypeScale.bodyS, axisInk: Color, barCorner: CGFloat = 4,
        glow: [SkinShadow] = []
    ) {
        self.join = join
        self.point = point
        self.pointSize = pointSize
        self.lineWidth = lineWidth
        self.line = line
        self.grid = grid
        self.gridDash = gridDash
        self.axis = axis
        self.axisInk = axisInk
        self.barCorner = barCorner
        self.glow = glow
    }

    /// From the tokens alone: Paper's, and the start of any other.
    public static func standard(_ look: Look) -> ChartLook {
        ChartLook(
            line: look.palette.accent.color, grid: look.palette.line.color, axisInk: look.palette.muted.color,
            barCorner: look.corner(4))
    }

    /// Terminal's, from `themes-and-design.md` section 7: straight runs, square points, a dashed `[1, 3]` grid.
    public static func terminal(_ look: Look) -> ChartLook {
        ChartLook(
            join: .straight, point: .square, lineWidth: 1.5, line: look.palette.accent.color,
            grid: look.palette.line.color, gridDash: [1, 3], axis: TypeScale.monoS, axisInk: look.palette.muted.color,
            barCorner: 0)
    }

    public var gridStroke: StrokeStyle { StrokeStyle(lineWidth: 1, dash: gridDash) }
}

#if canImport(Charts)
    extension ChartLook {
        public var interpolation: InterpolationMethod {
            switch join {
            case .curved: .monotone
            case .straight: .linear
            case .stepped: .stepCenter
            }
        }

        public var symbol: BasicChartSymbolShape {
            switch point {
            case .none, .circle: .circle
            case .square: .square
            }
        }
    }
#endif

extension Look {
    @MainActor public var chartLook: ChartLook { skin.chartLook(look: self) }
}

// MARK: Anchors

/// Places a moment may draw between: the Log button and the dial's ring for the Entry saved laser.
public enum SkinAnchorRole: String, Sendable, Hashable, CaseIterable { case logButton, dialRing }

/// Where the anchored views stand in the moment's own space; a role not on screen is absent.
public struct SkinAnchors: Sendable, Hashable {
    public var frames: [SkinAnchorRole: CGRect]

    public init(_ frames: [SkinAnchorRole: CGRect] = [:]) { self.frames = frames }

    public subscript(_ role: SkinAnchorRole) -> CGRect? { frames[role] }
}

struct SkinAnchorKey: PreferenceKey {
    static let defaultValue: [SkinAnchorRole: Anchor<CGRect>] = [:]

    static func reduce(value: inout [SkinAnchorRole: Anchor<CGRect>], nextValue: () -> [SkinAnchorRole: Anchor<CGRect>]) {
        value.merge(nextValue()) { first, _ in first }
    }
}

extension View {
    /// Marks this view as `role` for moments drawn over an ancestor.
    public func skinAnchor(_ role: SkinAnchorRole) -> some View {
        anchorPreference(key: SkinAnchorKey.self, value: .bounds) { [role: $0] }
    }

    /// False for a view kept out of sight: a moment never plays where its parts are.
    public func skinAnchors(live: Bool) -> some View {
        transformPreference(SkinAnchorKey.self) { if !live { $0 = [:] } }
    }
}

// MARK: Call sites

/// A press as the skin dresses it: the part's chrome, and, while held and for `pressSpan` after the release, the
/// skin's time-driven effect over it. Nothing keeps time between presses. Under Reduce Motion the chrome's change is
/// one fade and no press effect plays. A part the skin draws nothing for dims while held, so every tap answers the
/// finger at once.
struct SkinPressBody<Label: View>: View {
    static var dimmed: Double { 0.55 }

    let part: SkinPart
    let label: Label
    let pressed: Bool
    @Environment(\.look) private var look
    @Environment(\.skinPressPhase) private var fixed
    @State private var downAt: Date?
    @State private var upAt: Date?
    @State private var presses = 0
    /// The phase the wrapped control is drawn at: moved on by the effect's own clock while it plays.
    @State private var played = SkinPressPhase.rest

    var body: some View {
        let skin = look.skin
        let span = look.reduceMotion ? 0 : skin.pressSpan(part, look: look)
        let still = span > 0 ? fixed : nil
        let dressed = label.modifier(SkinChrome(part: part, pressed: pressed || still?.held == true))
        Group {
            if span > 0, skin.wrapsPress(part) {
                skin.pressWrap(part, phase: still ?? played, look: look, content: AnyView(dressed))
            } else {
                dressed.opacity(pressed && span == 0 && skin.chrome(part, pressed: true, look: look) == nil ? Self.dimmed : 1)
            }
        }
        .scaleEffect(gives && pressed && !look.reduceMotion ? 0.965 : 1)
        .animation(look.reduceMotion ? nil : .easeOut(duration: pressed ? 0.08 : 0.22), value: pressed)
        .overlay {
            if let still {
                layer(skin, still)
            } else if span > 0, let downAt {
                TimelineView(.animation) { context in
                    let phase = SkinPressPhase(
                        sinceDown: context.date.timeIntervalSince(downAt),
                        sinceUp: upAt.map { context.date.timeIntervalSince($0) })
                    layer(skin, phase)
                        .onChange(of: phase, initial: true) { if skin.wrapsPress(part) { played = phase } }
                }
            }
        }
        .modifier(PressFelt(haptic: skin.pressHaptic(part), presses: presses))
        .onChange(of: pressed) { _, now in
            PressProbe.changed?(now)
            if now {
                downAt = Date()
                upAt = nil
                presses += 1
                AmbientClock.shared.touch()
            } else {
                upAt = Date()
            }
        }
        .task(id: upAt) {
            guard let upAt else { return }
            try? await Task.sleep(for: .seconds(max(0, span - Date().timeIntervalSince(upAt))))
            guard !Task.isCancelled, !pressed else { return }
            downAt = nil
            played = .rest
        }
    }

    /// Buttons give under the finger; rows as wide as the page do not.
    private var gives: Bool {
        switch part {
        case .primaryButton, .secondButton, .roundButton, .logButton: true
        default: false
        }
    }

    private func layer(_ skin: any Skin, _ phase: SkinPressPhase) -> some View {
        skin.press(part, phase: phase, look: look).allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct PressFelt: ViewModifier {
    let haptic: Haptic?
    let presses: Int

    func body(content: Content) -> some View {
        if let haptic { content.haptic(haptic, trigger: presses) } else { content }
    }
}

struct SkinCardChrome: ViewModifier {
    let card: SkinCard
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.overlay { look.skin.card(card, look: look).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

/// Plays the skin's layer over a transition for the skin's span, and nothing between. Under Reduce Motion nothing
/// plays: the screen's own 150 ms fade is the change.
///
/// When `trigger` changes it plays `back` if `wentBack(old, new)`, else `forward`. With `onAppear`, the first
/// appearance plays `forward` and every later one `back`: a pushed page appears again only when a pop reveals it,
/// and an edge swipe shows it before the path shrinks, so the path's direction cannot tell the two apart in time.
struct SkinTransitionPlayer<T: Equatable>: ViewModifier {
    let forward: SkinTransition
    let back: SkinTransition
    let trigger: T
    let wentBack: (T, T) -> Bool
    let onAppear: Bool
    @Environment(\.look) private var look
    @Environment(\.navDirection) private var direction
    /// Set in a render, which would catch a page mid-change.
    @Environment(\.ambientTime) private var fixed
    @State private var playing: SkinTransition?
    @State private var startedAt: Date?
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if let startedAt, let playing {
                    let span = look.skin.transitionSpan(playing, look: look)
                    TimelineView(.animation) { context in
                        SkinTransitionLayer(
                            transition: playing, progress: min(1, max(0, context.date.timeIntervalSince(startedAt)) / max(span, 0.01)))
                    }
                }
            }
            .onChange(of: trigger) { old, new in start(wentBack(old, new) ? back : forward) }
            .onAppear {
                guard onAppear else { return }
                if appeared {
                    start(back)
                } else {
                    appeared = true
                    if direction == .forward { start(forward) }
                }
            }
            .task(id: startedAt) {
                guard let startedAt, let playing else { return }
                let span = look.skin.transitionSpan(playing, look: look)
                try? await Task.sleep(for: .seconds(max(0, span - Date().timeIntervalSince(startedAt))))
                if !Task.isCancelled { self.startedAt = nil }
            }
    }

    private func start(_ transition: SkinTransition) {
        guard look.skin.transitionSpan(transition, look: look) > 0, !look.reduceMotion, fixed == nil else { return }
        AmbientClock.shared.touch()
        playing = transition
        startedAt = Date()
    }
}

struct SkinTransitionLayer: View {
    let transition: SkinTransition
    let progress: Double
    @Environment(\.look) private var look

    var body: some View {
        if !look.reduceMotion {
            look.skin.transition(transition, look: look, progress: progress)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// A heading's glow, drawn into one picture with its letters: left as shadows they are worked out again on every
/// frame of whatever moves behind them.
struct SkinGlow: ViewModifier {
    let glow: [SkinShadow]

    func body(content: Content) -> some View {
        if glow.isEmpty {
            content
        } else {
            let reach = glow.map { 2 * $0.radius + max(abs($0.x), abs($0.y)) }.max() ?? 0
            let pad = glow + Array(repeating: SkinShadow(.clear, radius: 0), count: max(0, 3 - glow.count))
            content
                .shadow(color: pad[0].color, radius: pad[0].radius, x: pad[0].x, y: pad[0].y)
                .shadow(color: pad[1].color, radius: pad[1].radius, x: pad[1].x, y: pad[1].y)
                .shadow(color: pad[2].color, radius: pad[2].radius, x: pad[2].x, y: pad[2].y)
                .padding(reach)
                .drawingGroup()
                .padding(-reach)
        }
    }
}

extension View {
    /// Plays the skin's `transition` each time `trigger` changes.
    public func skinTransition<T: Equatable>(_ transition: SkinTransition, on trigger: T) -> some View {
        modifier(
            SkinTransitionPlayer(
                forward: transition, back: transition, trigger: trigger, wentBack: { _, _ in false }, onAppear: false))
    }

    /// Plays `transition` each time `trigger` rises and `back` each time it falls: a flow's page number.
    public func skinTransition<T: Comparable>(_ transition: SkinTransition, back: SkinTransition, on trigger: T) -> some View {
        modifier(
            SkinTransitionPlayer(
                forward: transition, back: back, trigger: trigger, wentBack: { old, new in new < old }, onAppear: false))
    }

    /// Plays `transition` when this view first appears after a move forward, and `back` each time it appears again:
    /// a pushed page, and the same page when a Back reveals it.
    public func skinTransitionOnAppear(_ transition: SkinTransition, back: SkinTransition) -> some View {
        modifier(
            SkinTransitionPlayer(forward: transition, back: back, trigger: 0, wentBack: { _, _ in false }, onAppear: true))
    }

    /// One frame of the skin's `transition` at `progress`, 0 to 1: for renders.
    public func skinTransitionFrame(_ transition: SkinTransition, progress: Double) -> some View {
        overlay { SkinTransitionLayer(transition: transition, progress: progress) }
    }
}

// MARK: Card

/// The theme's card behind a view: surface, rim and corner, then the skin's dress. With a habit's slot, the habit's
/// wash and no rim. Never nested.
struct CardGround: ViewModifier {
    let card: SkinCard
    let slot: Int?
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(card.radius))
        content
            .background {
                // A skin's backdrop is a picture: a wash over it alone would let it through the words.
                if slot == nil || look.skin.drawsCardEdge { shape.fill(look.raised(look.palette.surface)) }
                if let slot { shape.fill(look.habitFill(slot: slot).opacity(0.14)) }
            }
            .overlay {
                if slot == nil, !look.skin.drawsCardEdge { shape.strokeBorder(look.palette.line.color, lineWidth: 1) }
            }
            .modifier(SkinCardChrome(card: card))
            .contentShape(shape)
    }
}

extension View {
    /// Sets this view on the theme's card. Every card in the app is drawn by this; the view brings its own padding.
    public func card(_ card: SkinCard = .pane, slot: Int? = nil) -> some View { modifier(CardGround(card: card, slot: slot)) }
}

/// A card across the page with the kit's padding.
public struct Pane<Content: View>: View {
    let slot: Int?
    let content: Content

    public init(slot: Int? = nil, @ViewBuilder content: () -> Content) {
        self.slot = slot
        self.content = content()
    }

    public var body: some View {
        content
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(.pane, slot: slot)
    }
}
