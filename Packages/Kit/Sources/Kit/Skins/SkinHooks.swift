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
/// scan line.
public enum SkinTransition: String, Sendable, Hashable, CaseIterable { case pagePushed, pageTurned, placeSwitched }

// MARK: Cards

/// The kit's cards a skin may dress beyond `SkinPart`.
public enum SkinCard: String, Sendable, Hashable, CaseIterable { case pane, needCard }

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
}

// MARK: Call sites

/// A press as the skin dresses it: the part's chrome, and while held and for `pressSpan` after the release the
/// skin's time-driven effect over the part and its wrap of the real control. A skin with a span always draws through
/// the same timeline, paused at rest, so the label keeps its identity across a press. Under Reduce Motion the
/// chrome's change is one fade and no press effect plays.
struct SkinPressBody<Label: View>: View {
    let part: SkinPart
    let label: Label
    let pressed: Bool
    @Environment(\.look) private var look
    @Environment(\.skinPressPhase) private var fixed
    @State private var downAt: Date?
    @State private var upAt: Date?

    var body: some View {
        let skin = look.skin
        let span = skin.pressSpan(part, look: look)
        Group {
            if let fixed, !look.reduceMotion {
                dressed(skin, fixed)
            } else if span > 0, !look.reduceMotion {
                TimelineView(.animation(paused: downAt == nil)) { context in
                    dressed(skin, downAt.map { down in
                        SkinPressPhase(
                            sinceDown: context.date.timeIntervalSince(down),
                            sinceUp: upAt.map { context.date.timeIntervalSince($0) })
                    } ?? .rest)
                }
            } else {
                label.modifier(SkinChrome(part: part, pressed: pressed))
            }
        }
        .onChange(of: pressed) { _, now in
            if now {
                downAt = Date()
                upAt = nil
                AmbientClock.shared.touch()
            } else {
                upAt = Date()
            }
        }
        .task(id: upAt) {
            guard let upAt, span > 0 else { return }
            try? await Task.sleep(for: .seconds(max(0, span - Date().timeIntervalSince(upAt))))
            if !Task.isCancelled, !pressed { downAt = nil }
        }
    }

    private func dressed(_ skin: any Skin, _ phase: SkinPressPhase) -> some View {
        skin.pressWrap(part, phase: phase, look: look, content: AnyView(label.modifier(SkinChrome(part: part, pressed: pressed || phase.held))))
            .overlay {
                skin.press(part, phase: phase, look: look)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

struct SkinCardChrome: ViewModifier {
    let card: SkinCard
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let skin = look.skin
        content.overlay {
            Ambient(rate: skin.ambientRates.chrome) { t in skin.card(card, look: look, t: t) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Plays the skin's dress of `transition` when `trigger` changes, for the skin's span: its wrap of the view and its
/// layer over it. A skin with a span always wraps through the same timeline, paused at progress 1 between
/// transitions, so a page keeps its scroll and focus. Under Reduce Motion nothing plays: the screen's own 150 ms fade
/// is the change.
struct SkinTransitionPlayer<T: Equatable>: ViewModifier {
    let transition: SkinTransition
    let trigger: T
    let onAppear: Bool
    @Environment(\.look) private var look
    @State private var startedAt: Date?

    func body(content: Content) -> some View {
        let skin = look.skin
        let span = skin.transitionSpan(transition, look: look)
        Group {
            if span > 0, !look.reduceMotion {
                TimelineView(.animation(paused: startedAt == nil)) { context in
                    let progress = startedAt.map { min(1, context.date.timeIntervalSince($0) / span) } ?? 1
                    skin.transitionWrap(transition, progress: progress, look: look, content: AnyView(content))
                        .overlay { if startedAt != nil { SkinTransitionLayer(transition: transition, progress: progress) } }
                }
            } else {
                content
            }
        }
            .onChange(of: trigger) { start(span) }
            .onAppear { if onAppear { start(span) } }
            .task(id: startedAt) {
                guard let startedAt, span > 0 else { return }
                try? await Task.sleep(for: .seconds(max(0, span - Date().timeIntervalSince(startedAt))))
                if !Task.isCancelled { self.startedAt = nil }
            }
    }

    private func start(_ span: TimeInterval) {
        guard span > 0, !look.reduceMotion else { return }
        AmbientClock.shared.touch()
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

struct SkinTransitionStill: ViewModifier {
    let transition: SkinTransition
    let progress: Double
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        if look.reduceMotion {
            content
        } else {
            look.skin.transitionWrap(transition, progress: progress, look: look, content: AnyView(content))
                .overlay { SkinTransitionLayer(transition: transition, progress: progress) }
        }
    }
}

struct SkinGlow: ViewModifier {
    let glow: [SkinShadow]

    func body(content: Content) -> some View {
        if glow.isEmpty {
            content
        } else {
            let pad = glow + Array(repeating: SkinShadow(.clear, radius: 0), count: max(0, 3 - glow.count))
            content
                .shadow(color: pad[0].color, radius: pad[0].radius, x: pad[0].x, y: pad[0].y)
                .shadow(color: pad[1].color, radius: pad[1].radius, x: pad[1].x, y: pad[1].y)
                .shadow(color: pad[2].color, radius: pad[2].radius, x: pad[2].x, y: pad[2].y)
        }
    }
}

extension View {
    /// The skin's dress of a card that is not a `Pane`, such as Today's Need.
    public func skinCard(_ card: SkinCard) -> some View { modifier(SkinCardChrome(card: card)) }

    /// Plays the skin's `transition` each time `trigger` changes.
    public func skinTransition<T: Equatable>(_ transition: SkinTransition, on trigger: T) -> some View {
        modifier(SkinTransitionPlayer(transition: transition, trigger: trigger, onAppear: false))
    }

    /// Plays the skin's `transition` once, when this view appears.
    public func skinTransitionOnAppear(_ transition: SkinTransition) -> some View {
        modifier(SkinTransitionPlayer(transition: transition, trigger: 0, onAppear: true))
    }

    /// One frame of the skin's `transition` at `progress`, 0 to 1: for renders.
    public func skinTransitionFrame(_ transition: SkinTransition, progress: Double) -> some View {
        modifier(SkinTransitionStill(transition: transition, progress: progress))
    }
}

// MARK: Pane

/// The card: surface, line rim, `card` radius; with a habit's slot, its wash and no rim. Never nested.
public struct Pane<Content: View>: View {
    let slot: Int?
    let content: Content
    @Environment(\.look) private var look

    public init(slot: Int? = nil, @ViewBuilder content: () -> Content) {
        self.slot = slot
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
        content
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(slot.map { look.habitFill(slot: $0).opacity(0.14) } ?? look.palette.surface.color, in: shape)
            .overlay { if slot == nil { shape.strokeBorder(look.palette.line.color, lineWidth: 1) } }
            .skinCard(.pane)
    }
}
