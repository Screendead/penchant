import Engine
import Kit
import SwiftUI

// Training's five colours: a part of a session, and a heart-rate zone, have one hue wherever they are drawn.

extension Look {
    var train: TrainPalette { theme.trainPalette(brightness) }

    func hue(_ phase: StepPhase) -> TrainHue {
        switch phase {
        case .warmUp: train.sun
        case .work: train.flare
        case .rest: train.tide
        case .coolDown: train.dusk
        }
    }

    func hue(zone: Int) -> TrainHue { [train.dusk, train.tide, train.leaf, train.sun, train.flare][min(max(zone, 1), 5) - 1] }
}

extension View {
    /// Words in one of training's colours.
    func type(_ style: TypeStyle, hue: Color) -> some View { modifier(HuedType(style: style, hue: hue)) }
}

private struct HuedType: ViewModifier {
    let style: TypeStyle
    let hue: Color
    @Environment(\.look) private var look

    func body(content: Content) -> some View { content.font(look.font(style)).tracking(style.tracking).foregroundStyle(hue) }
}

/// The zone, 1 to 5, of a heart rate against the most it can reach: a tenth of that each from 60 %.
func heartZone(_ bpm: Int, of most: Int) -> Int {
    let share = most > 0 ? Double(bpm) / Double(most) : 0
    return share < 0.6 ? 1 : share < 0.7 ? 2 : share < 0.8 ? 3 : share < 0.9 ? 4 : 5
}

/// A small word on a coloured ground: "Zone 3", "In range".
struct HueTag: View {
    let words: String
    let hue: TrainHue
    @Environment(\.look) private var look

    var body: some View {
        Text(words).type(TypeScale.label, hue: hue.ink.color).lineLimit(1)
            .padding(.horizontal, Space.s).padding(.vertical, Space.xxs)
            .background(hue.wash.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
    }
}

/// One stretch of a session as its strip draws it.
struct StripPart: Equatable {
    var phase: StepPhase
    var weight: Double
    /// The share of it done.
    var done = 0.0
}

/// A session as a coloured strip: warm-up, work, rest and cool-down, each as long as it takes. `running` fades what is
/// still to come.
struct StepStrip: View {
    let parts: [StripPart]
    var running = false
    var height: CGFloat = 8
    @Environment(\.look) private var look

    var body: some View {
        let total = max(parts.reduce(0) { $0 + $1.weight }, 1)
        GeometryReader { space in
            let gap: CGFloat = parts.count > 24 ? 1.5 : 3
            let room = space.size.width - gap * CGFloat(max(parts.count - 1, 0))
            HStack(spacing: gap) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    let width = max(2, room * part.weight / total)
                    let hue = look.hue(part.phase).fill.color
                    ZStack(alignment: .leading) {
                        shape.fill(running ? hue.opacity(0.28) : hue)
                        if running { shape.fill(hue).frame(width: width * min(1, part.done)) }
                    }
                    .frame(width: width)
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: look.corner(height / 2)) }
}

extension StepStrip {
    /// Neighbours in one phase of one exercise read as one stretch.
    init(plan: SessionPlan, height: CGFloat = 8) {
        var out: [StripPart] = []
        var last: String?
        for s in PlayerSteps.of(plan) {
            let key = "\(s.part).\(s.round).\(s.slot).\(s.set ?? 0).\(s.phase.rawValue)"
            if key == last { out[out.count - 1].weight += s.length } else { out.append(StripPart(phase: s.phase, weight: s.length)) }
            last = key
        }
        self.init(parts: out, height: height)
    }

    init(run: SessionRun, now: Date) {
        self.init(
            parts: run.steps.enumerated().map { i, s in
                StripPart(phase: s.phase, weight: s.length, done: run.finished || i < run.step ? 1 : i == run.step ? run.stepDone(at: now) : 0)
            }, running: true)
    }
}

/// A session's strip with what each colour is, and how much it holds: "6 exercises, 16 sets".
struct SessionStrip: View {
    let plan: SessionPlan
    @Environment(\.look) private var look

    var body: some View {
        let steps = PlayerSteps.of(plan), sets = steps.count { $0.set != nil && $0.kind != .rest && ($0.side ?? 1) == 1 }
        let phases = StepPhase.allCases.filter { p in steps.contains { $0.phase == p } }
        VStack(alignment: .leading, spacing: Space.xs) {
            if sets > 0 {
                let exercises = Set(steps.filter { $0.set != nil }.map { $0.block.variant ?? $0.block.name }).count
                Text("\(exercises) \(exercises == 1 ? "exercise" : "exercises"), \(sets) \(sets == 1 ? "set" : "sets")").type(TypeScale.label)
            }
            StepStrip(plan: plan)
            if phases.count > 1 {
                WordFlow(spacing: Space.m) { ForEach(phases, id: \.self) { PhaseKey(phase: $0, minutes: minutes($0, steps)) } }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The ends of a session say how long they are; the work is the rest.
    private func minutes(_ phase: StepPhase, _ steps: [PlayerStep]) -> Int? {
        guard phase == .warmUp || phase == .coolDown else { return nil }
        let m = Int((steps.filter { $0.phase == phase }.reduce(0) { $0 + $1.length } / 60).rounded())
        return m < 1 ? nil : m
    }
}

/// What a colour of the strip or the heart-rate chart is.
struct PhaseKey: View {
    let phase: StepPhase
    var minutes: Int? = nil
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: Space.xxs) {
            look.dot.fill(look.hue(phase).fill.color).frame(width: 10, height: 10)
            Text((phase == .rest ? "Rest" : phase.word) + (minutes.map { " \($0)" } ?? "")).type(TypeScale.bodyS, .muted)
        }
    }
}

/// One stretch of a heart-rate chart: the part of the session, with the range asked of it.
struct HeartSpan: Equatable {
    var from: Double
    var to: Double
    var phase: StepPhase
    var low: Double?
    var high: Double?
}

/// A session's heart rate as a line in its zones' colours, over what the session was doing: each part's shade, its
/// range as a band, the stop line, and last time's line behind. `flags` are the moments a limit broke.
struct HeartChart: View {
    let line: [HeartPoint]
    let most: Int
    var spans: [HeartSpan] = []
    var stop: Double?
    var end: Double
    var ghost: [HeartPoint] = []
    var flags: [Double] = []
    @Environment(\.look) private var look

    /// A longer silence than this breaks the line.
    static let gap = 60

    var body: some View {
        Canvas { ctx, size in
            let seen = (line + ghost).map { Double($0.bpm) } + spans.flatMap { [$0.low, $0.high].compactMap(\.self) }
            let least = min(seen.min() ?? 60, Double(most) * 0.5) - 5
            let top = max(seen.max() ?? 0, stop ?? 0, Double(most) * 0.8) + 5
            let x = { (s: Double) -> Double in size.width * min(1, max(0, s / max(end, 1))) }
            let y = { (b: Double) -> Double in size.height * (1 - (min(max(b, least), top) - least) / (top - least)) }
            for span in spans where span.to > span.from {
                let hue = look.hue(span.phase)
                let box = CGRect(x: x(span.from), y: 0, width: max(1, x(span.to) - x(span.from) - 1), height: size.height)
                ctx.fill(Path(box), with: .color(hue.wash.color.opacity(0.7)))
                if span.low != nil || span.high != nil {
                    let up = y(span.high ?? top), down = y(span.low ?? least)
                    ctx.fill(Path(CGRect(x: box.minX, y: up, width: box.width, height: max(2, down - up))), with: .color(hue.fill.color.opacity(0.28)))
                }
            }
            if let stop {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y(stop)))
                path.addLine(to: CGPoint(x: size.width, y: y(stop)))
                ctx.stroke(path, with: .color(look.palette.danger.color), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
            for (a, b) in zip(ghost, ghost.dropFirst()) where b.sec - a.sec <= Self.gap {
                ctx.stroke(segment(a, b, x, y), with: .color(look.palette.muted.color.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, dash: [2, 2]))
            }
            for (a, b) in zip(line, line.dropFirst()) where b.sec - a.sec <= Self.gap {
                let hue = look.hue(zone: heartZone((a.bpm + b.bpm) / 2, of: most))
                ctx.stroke(segment(a, b, x, y), with: .color(hue.ink.color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            for at in flags {
                let bpm = line.min { abs(Double($0.sec) - at) < abs(Double($1.sec) - at) }.map { Double($0.bpm) } ?? least
                let dot = CGRect(x: x(at) - 5, y: y(bpm) - 5, width: 10, height: 10)
                ctx.fill(Path(ellipseIn: dot), with: .color(look.palette.danger.color))
                ctx.stroke(Path(ellipseIn: dot), with: .color(look.palette.surface.color), lineWidth: 2)
            }
        }
        .accessibilityHidden(true)
    }

    private func segment(_ a: HeartPoint, _ b: HeartPoint, _ x: (Double) -> Double, _ y: (Double) -> Double) -> Path {
        Path { p in
            p.move(to: CGPoint(x: x(Double(a.sec)), y: y(Double(a.bpm))))
            p.addLine(to: CGPoint(x: x(Double(b.sec)), y: y(Double(b.bpm))))
        }
    }
}

/// A figure that only steps between the values it can take: less and more at its sides, held to run on.
struct SnapTile: View {
    let value: String
    let unit: String
    let less: (says: String, act: (() -> Void)?)
    let more: (says: String, act: (() -> Void)?)
    var enabled = true
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: 0) {
            step("−", less.says, less.act)
            VStack(spacing: -Space.xxs) {
                Text(value).type(TrainType.numeralL).monospacedDigit().lineLimit(1).minimumScaleFactor(0.45)
                    .contentTransition(.numericText())
                Text(unit).type(TypeScale.label, .muted)
            }
            .frame(maxWidth: .infinity)
            step("+", more.says, more.act)
        }
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity)
        .card(.tile)
        .changes(on: value)
        .haptic(.pageTurn, trigger: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(unit)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { way in
            guard enabled else { return }
            way == .increment ? more.act?() : less.act?()
        }
        .accessibilityIdentifier("train.\(unit)")
    }

    private func step(_ sign: String, _ says: String, _ act: (() -> Void)?) -> some View {
        HoldButton(act: enabled ? act : nil) {
            Text(sign).type(TypeScale.displayL).frame(width: 52, height: 64).contentShape(Rectangle())
        }
        .opacity(act == nil || !enabled ? 0.3 : 1)
    }
}

/// One step a tap; held, it runs on, faster after a while.
private struct HoldButton<Label: View>: View {
    let act: (() -> Void)?
    @ViewBuilder let label: Label
    /// The newest action: each step a held finger makes follows from the last one's.
    private final class Latest { var act: (() -> Void)? }
    @State private var latest = Latest()
    @State private var held: Task<Void, Never>?
    @State private var pressed = false

    var body: some View {
        latest.act = act
        return label
            .opacity(pressed ? 0.5 : 1)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard held == nil else { return }
                        pressed = true
                        held = Task {
                            latest.act?()
                            try? await Task.sleep(for: .milliseconds(420))
                            for i in 0... {
                                guard !Task.isCancelled else { return }
                                latest.act?()
                                try? await Task.sleep(for: .milliseconds(i < 10 ? 130 : 60))
                            }
                        }
                    }
                    .onEnded { _ in
                        held?.cancel()
                        held = nil
                        pressed = false
                    })
            .onDisappear { held?.cancel() }
    }
}

/// A set's reps and load side by side. The load moves only through `loads`, and below the lightest is none.
struct SetTiles: View {
    @Binding var reps: Int?
    @Binding var kg: Double?
    @Binding var seconds: Int?
    /// Nil for an exercise with no load.
    let loads: [Double]?
    let pounds: Bool
    var enabled = true

    var body: some View {
        AdaptiveRow(spacing: Space.s) {
            if let s = seconds {
                SnapTile(
                    value: "\(s)", unit: "seconds", less: ("Shorter", s > 1 ? { seconds = s - 1 } : nil),
                    more: ("Longer", s < 3600 ? { seconds = s + 1 } : nil), enabled: enabled)
            } else {
                let n = reps ?? 0
                SnapTile(
                    value: "\(n)", unit: n == 1 ? "rep" : "reps", less: ("Fewer reps", n > 0 ? { reps = n - 1 } : nil),
                    more: ("More reps", n < 100 ? { reps = n + 1 } : nil), enabled: enabled)
            }
            if let loads {
                let words = { SessionWords.loadNumber($0, pounds: pounds) }
                let at = kg.flatMap { k in loads.firstIndex { words($0) == words(k) } }
                SnapTile(
                    value: kg.map(words) ?? "0", unit: pounds ? "lb" : "kg",
                    less: ("Lighter", kg == nil ? nil : { kg = at.flatMap { $0 > 0 ? loads[$0 - 1] : nil } }),
                    more: ("Heavier", (at ?? -1) + 1 < loads.count ? { kg = loads[(at ?? -1) + 1] } : nil), enabled: enabled)
            }
        }
    }
}
