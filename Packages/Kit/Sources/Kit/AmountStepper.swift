import SwiftUI

#if os(iOS)
    import UIKit
#endif

/// An amount, large, over a ruled line with one handle to drag: right is more. The handle moves over the ticks near
/// where it started and the line runs under it further out, so one drag is fine and then quick; letting go at speed
/// runs on. A tap on the line goes there, a tap on the figure types it.
public struct AmountStepper: View {
    @Binding var value: Double
    let unit: String
    let range: ClosedRange<Double>
    let step: Double
    let whole: Bool
    let compact: Bool
    let text: (Double) -> String
    @State private var line = AmountLine()
    @State private var typed: String?
    @FocusState private var typing: Bool
    @Environment(\.look) private var look

    /// `text` words the figure ("2", "1.5") in the person's number format. `whole` keeps a typed figure to whole
    /// numbers, for sets and items; otherwise any figure in `range` can be typed, on a step or not.
    /// `compact` is for one of several in a card.
    public init(
        value: Binding<Double>, unit: String, in range: ClosedRange<Double> = 1...99, step: Double = 1, whole: Bool = false,
        compact: Bool = false,
        text: @escaping (Double) -> String = { $0.formatted(.number.precision(.fractionLength(0...3))) }
    ) {
        _value = value
        self.unit = unit
        self.range = range
        self.step = step
        self.whole = whole
        self.compact = compact
        self.text = text
    }

    private var style: TypeStyle { compact ? TypeScale.monoL : TypeScale.stepperFigure }
    private var scale: AmountScale { AmountScale(range: range, step: step) }

    public var body: some View {
        VStack(spacing: compact ? Space.xs : Space.l) {
            VStack(spacing: Space.xxs) {
                figure
                if !unit.isEmpty { Text(unit).type(TypeScale.bodyL, .muted).lineLimit(1).minimumScaleFactor(0.6).accessibilityHidden(true) }
            }
            AmountRule(line: line, resting: scale.position(value), scale: scale, text: text)
                .modifier(LineTouch(line: line, scale: scale, touched: { typing = false }, position: { scale.position(value) }, write: write))
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .haptic(.pageTurn, trigger: value)
        .onDisappear { line.stop() }
    }

    private func write(_ next: Double) { if next != value { value = next } }

    @ViewBuilder private var figure: some View {
        if typed != nil {
            TextField("", text: Binding(get: { typed ?? "" }, set: { take($0) }), prompt: Text(text(value)))
                .textFieldStyle(.plain)
                .font(look.font(style))
                .tracking(style.tracking)
                .multilineTextAlignment(.center)
                .focused($typing)
                #if os(iOS)
                    .keyboardType(whole ? .numberPad : .decimalPad)
                #endif
                .onAppear { typing = true }
                .onChange(of: typing) { _, on in if !on { typed = nil } }
        } else {
            Text(text(value))
                .type(style)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                // Rolling digits smear at the speed of a drag.
                .contentTransition(line.moving ? .identity : .numericText())
                .animation(line.moving ? nil : look.change(milliseconds: Durations.tallyRoll), value: value)
                .contentShape(Rectangle())
                .onTapGesture { type() }
                .accessibilityLabel(unit.isEmpty ? "Amount" : unit)
                .accessibilityValue(text(value))
                .accessibilityAdjustableAction { direction in
                    let now = scale.position(value)
                    if direction == .increment { write(scale.value(at: scale.next(from: now, up: true))) }
                    if direction == .decrement { write(scale.value(at: scale.next(from: now, up: false))) }
                }
                .accessibilityAction { type() }
        }
    }

    private func type() {
        line.stop()
        typed = ""
    }

    /// Written as it is typed, so the page's button already says the figure under the keyboard.
    private func take(_ next: String) {
        typed = next
        guard let n = Self.number(next) else { return }
        write(min(max(whole ? n.rounded() : n, range.lowerBound), range.upperBound))
    }

    /// Either decimal mark: the pad shows the phone's, which need not be the journal's.
    static func number(_ words: String) -> Double? { Double(words.replacingOccurrences(of: ",", with: ".")) }
}

/// Positions on the line, counted in steps from zero.
struct AmountScale: Equatable {
    let step: Double
    let low: Double
    let high: Double

    init(range: ClosedRange<Double>, step: Double) {
        self.step = step
        low = range.lowerBound / step
        high = range.upperBound / step
    }

    func position(_ value: Double) -> Double { value / step }
    /// Rounded past the step's own digits: 824 steps of 0.1 is 82.4, not 82.4000000001.
    func value(at position: Double) -> Double { (position * step * 10_000).rounded() / 10_000 }
    func clamped(_ position: Double) -> Double { min(max(position, low), high) }
    /// The stop nearest `position`: a whole step, or an end that is not on one.
    func stop(near position: Double) -> Double { clamped(position.rounded()) }

    func next(from position: Double, up: Bool) -> Double {
        clamped(up ? (position + 1e-6).rounded(.down) + 1 : (position - 1e-6).rounded(.up) - 1)
    }

    /// Points a step. Set by how many there are, never squeezed to fit them all.
    var pitch: CGFloat {
        switch high - low {
        case ...12: 44
        case ...130: 30
        default: 11
        }
    }

    /// How far out the line starts to run.
    static let ease: CGFloat = 90

    /// Steps gone by a handle dragged `x` points from the middle: one tick a tick at first, then more.
    func travel(_ x: CGFloat) -> Double { Double(Self.ease / pitch * sinh(x / Self.ease)) }
    func reach(_ steps: Double) -> CGFloat { Self.ease * asinh(CGFloat(steps) * pitch / Self.ease) }
    func gain(_ x: CGFloat) -> CGFloat { min(cosh(x / Self.ease), 3) / pitch }
}

/// The line while it moves: under the finger, running on after it, or gliding back to the middle. At rest it holds
/// nothing and draws no frames.
@MainActor @Observable final class AmountLine {
    /// Where the handle is on the line, in steps; nil at rest, where the value says.
    private(set) var position: Double?
    /// The handle's distance from the middle.
    private(set) var reach: CGFloat = 0
    private(set) var held = false

    var moving: Bool { position != nil }

    @ObservationIgnored private var base = 0.0
    @ObservationIgnored private var from: CGFloat = 0
    @ObservationIgnored private var ticker: LineTicker?

    func stop() {
        ticker?.stop()
        ticker = nil
        held = false
        position = nil
        reach = 0
    }

    func begin(at start: Double, scale: AmountScale) {
        ticker?.stop()
        ticker = nil
        let now = position ?? start
        position = now
        from = reach
        base = now - scale.travel(reach)
        held = true
    }

    /// The handle stops with the line's end and gives a little past it.
    func drag(_ dx: CGFloat, scale: AmountScale) -> Double {
        let x = from + dx
        let low = scale.reach(scale.low - base), high = scale.reach(scale.high - base)
        let inside = min(max(x, low), high)
        let over = x - inside
        reach = inside + (over < 0 ? -1 : 1) * 16 * (1 - exp(-abs(over) / 50))
        let now = scale.clamped(base + scale.travel(inside))
        position = now
        return scale.stop(near: now)
    }

    /// Runs on from `velocity`, points a second, to a stop.
    func release(_ velocity: CGFloat, scale: AmountScale, reduceMotion: Bool, step: @escaping (Double) -> Void) {
        held = false
        guard let now = position else { return }
        let quick = max(0, abs(velocity) - 250) * (velocity < 0 ? -1 : 1)
        let speed = Double(quick * scale.gain(reach))
        run(from: now, to: scale.stop(near: now + speed * 0.3), speed: speed, reduceMotion: reduceMotion, scale: scale, step: step)
    }

    func run(
        from start: Double, to target: Double, speed: Double = 0, reduceMotion: Bool, scale: AmountScale,
        step: @escaping (Double) -> Void
    ) {
        ticker?.stop()
        #if os(iOS)
            guard !reduceMotion else {
                step(target)
                return stop()
            }
            position = start
            let span = target - start
            let far = reach
            // Leaves the finger at the finger's speed; a tap, or a run cut short by the line's end, has its own.
            let tau = speed * span > 0 ? min(max(span / speed, 0.05), 0.4) : 0.09
            ticker = LineTicker { [weak self] t in
                guard let self else { return false }
                let left = span * exp(-t / tau)
                reach = far * exp(-t / 0.1)
                if abs(left) * scale.pitch < 0.4, abs(reach) < 0.4 {
                    step(target)
                    stop()
                    return false
                }
                position = target - left
                step(scale.stop(near: target - left))
                return true
            }
        #else
            step(target)
            stop()
        #endif
    }
}

#if os(iOS)
    /// Calls back each frame with the seconds since it started, until told to stop.
    @MainActor private final class LineTicker: NSObject {
        private var link: CADisplayLink?
        private var began: CFTimeInterval?
        private let frame: (TimeInterval) -> Bool

        init(_ frame: @escaping (TimeInterval) -> Bool) {
            self.frame = frame
            super.init()
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        func stop() {
            link?.invalidate()
            link = nil
        }

        @objc private func tick(_ link: CADisplayLink) {
            let start = began ?? link.timestamp
            began = start
            if !frame(link.targetTimestamp - start) { stop() }
        }
    }
#else
    @MainActor private final class LineTicker {
        func stop() {}
    }
#endif

/// Drags and taps on the line. A drag is taken only once it runs sideways, so a page still scrolls from here.
private struct LineTouch: ViewModifier {
    let line: AmountLine
    let scale: AmountScale
    let touched: () -> Void
    let position: () -> Double
    let write: (Double) -> Void
    @State private var width: CGFloat = 0
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onTapGesture { at in
                touched()
                let now = line.position ?? position()
                let target = scale.stop(near: now + Double((at.x - width / 2 - line.reach) / scale.pitch))
                line.run(from: now, to: target, reduceMotion: look.reduceMotion, scale: scale, step: go)
            }
            #if os(iOS)
                .gesture(
                    SidewaysDrag(
                        began: {
                            touched()
                            line.begin(at: position(), scale: scale)
                        }, moved: { go(line.drag($0, scale: scale)) },
                        ended: { line.release($0, scale: scale, reduceMotion: look.reduceMotion, step: go) }))
            #elseif os(macOS)
                .gesture(
                    DragGesture()
                        .onChanged {
                            if !line.held { line.begin(at: position(), scale: scale) }
                            go(line.drag($0.translation.width, scale: scale))
                        }
                        .onEnded { line.release($0.velocity.width, scale: scale, reduceMotion: true, step: go) })
            #endif
    }

    private func go(_ stop: Double) { write(scale.value(at: stop)) }
}

#if os(iOS)
    /// A pan that starts only sideways and leaves up and down to the page.
    struct SidewaysDrag: UIGestureRecognizerRepresentable {
        let began: () -> Void
        let moved: (CGFloat) -> Void
        let ended: (CGFloat) -> Void

        final class Coordinator: NSObject, UIGestureRecognizerDelegate {
            func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
                guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
                let go = pan.translation(in: pan.view)
                return abs(go.x) > abs(go.y)
            }
        }

        func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

        func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
            let pan = UIPanGestureRecognizer()
            pan.maximumNumberOfTouches = 1
            pan.delegate = context.coordinator
            return pan
        }

        func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
            switch pan.state {
            case .began:
                // From here, so the handle does not jump by the distance it took to tell a drag from a tap.
                pan.setTranslation(.zero, in: pan.view)
                began()
            case .changed: moved(pan.translation(in: pan.view).x)
            case .ended: ended(pan.velocity(in: pan.view).x)
            case .cancelled, .failed: ended(0)
            default: break
            }
        }
    }
#endif

/// The line as drawn: ticks a step apart, figures where they fit, ink from the least to the handle.
private struct AmountRule: View {
    let line: AmountLine
    let resting: Double
    let scale: AmountScale
    let text: (Double) -> String
    @Environment(\.look) private var look

    private static let height: CGFloat = 76
    private static let trackY: CGFloat = 22
    private static let knob: CGFloat = 30

    var body: some View {
        GeometryReader { box in
            let width = box.size.width
            let position = line.position ?? resting
            let most = max(0, width / 2 - Self.knob / 2)
            let at = width / 2 + min(max(line.reach, -most), most)
            ZStack(alignment: .topLeading) {
                Canvas { context, size in draw(context, size, position: position, at: at) }
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                                .init(color: .black, location: 0.86), .init(color: .clear, location: 1),
                            ], startPoint: .leading, endPoint: .trailing)
                    }
                LineHandle(diameter: Self.knob, held: line.held)
                    .offset(x: at - Self.knob / 2, y: Self.trackY - Self.knob / 2)
            }
        }
        .frame(height: Self.height)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize, position: Double, at: CGFloat) {
        let pitch = scale.pitch
        func x(_ n: Double) -> CGFloat { at + CGFloat(n - position) * pitch }
        let ends = (max(-10, x(scale.low)), min(size.width + 10, x(scale.high)))
        func track(_ from: CGFloat, _ to: CGFloat, _ height: CGFloat) -> Path {
            Path(
                roundedRect: CGRect(x: from, y: Self.trackY - height / 2, width: max(0, to - from), height: height),
                cornerRadius: look.corner(height / 2))
        }
        context.fill(track(ends.0, ends.1, 4), with: .color(look.palette.line.color))
        context.fill(track(ends.0, at, 6), with: .color(look.palette.text.color))

        func label(_ n: Double) -> GraphicsContext.ResolvedText {
            context.resolve(
                Text(text(scale.value(at: n))).font(look.font(TypeScale.label)).foregroundStyle(look.palette.muted.color))
        }
        let widest = max(label(scale.low).measure(in: size).width, label(scale.high.rounded(.down)).measure(in: size).width) + 8
        let every = Self.labelled(step: scale.step, pitch: pitch, room: widest)
        let first = Int(max(scale.low, position - Double(at / pitch) - 1).rounded(.up))
        let last = Int(min(scale.high, position + Double((size.width - at) / pitch) + 1).rounded(.down))
        guard first <= last else { return }
        for n in first...last {
            let numbered = n % every == 0
            let px = x(Double(n))
            context.fill(
                Path(CGRect(x: px - 0.75, y: Self.trackY + 14, width: 1.5, height: numbered ? 10 : 6)),
                with: .color(numbered ? look.palette.outline.color : look.palette.line.color))
            if numbered { context.draw(label(Double(n)), at: CGPoint(x: px, y: Self.trackY + 40), anchor: .center) }
        }
    }

    /// Numbered ticks fall on round figures, close as the figures' width allows.
    static func labelled(step: Double, pitch: CGFloat, room: CGFloat) -> Int {
        let round = [1, 2, 4, 5, 10, 20, 50, 100, 200, 500].filter { n in
            guard n > 1 else { return true }
            let value = step * Double(n)
            let power = pow(10, log10(value).rounded(.down))
            return [1, 2, 5].contains { abs(value / power - $0) < 1e-6 }
        }
        return round.first { CGFloat($0) * pitch >= room } ?? 4
    }
}

/// The ring a finger holds, on the amount's line and the time's dial.
struct LineHandle: View {
    let diameter: CGFloat
    let held: Bool
    @Environment(\.look) private var look

    var body: some View {
        let shape = RoundOrSquare(square: look.theme.square)
        shape.fill(look.palette.bg.color)
            .overlay(shape.strokeBorder(look.palette.text.color, lineWidth: 3))
            .frame(width: diameter, height: diameter)
            .scaleEffect(held && !look.reduceMotion ? 1.2 : 1)
            .changes(on: held, Curves.enter, milliseconds: 160)
            .allowsHitTesting(false)
    }
}
