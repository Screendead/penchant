import Engine
import Kit
import SwiftUI

/// The ring a step is done in, round its figure: it empties with the clock, or fills set by set.
struct SessionRing: View {
    enum Face: Equatable {
        /// The share of the time left, 1 to 0.
        case clock(Double)
        /// Sets done of all; the one under way is lit half.
        case sets(done: Int, of: Int)
        case plain
    }

    let face: Face
    var held = false
    @Environment(\.look) private var look

    static let width: CGFloat = 9

    private struct Part: Identifiable {
        enum Light { case track, half, full }
        let id: Int
        let from: Double
        let to: Double
        let light: Light
    }

    private var parts: [Part] {
        switch face {
        case .plain: return [Part(id: 0, from: 0, to: 1, light: .track)]
        case .clock(let left):
            let left = min(max(left, 0), 1)
            return [Part(id: 0, from: 0, to: 1, light: .track), Part(id: 1, from: 1 - left, to: 1, light: held ? .half : .full)]
        case .sets(let done, let count):
            let n = max(count, 1), gap = n == 1 ? 0 : 0.022
            return (0..<n).map { i in
                Part(
                    id: i, from: Double(i) / Double(n) + gap / 2, to: Double(i + 1) / Double(n) - gap / 2,
                    light: i < done ? .full : i == done ? .half : .track)
            }
        }
    }

    var body: some View {
        ZStack {
            ForEach(parts) { part in
                switch look.theme.id {
                case Theme.neon.id: neon(part)
                case Theme.terminal.id: terminal(part)
                default: paper(part)
                }
            }
        }
        .padding(Self.width / 2)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func paper(_ part: Part) -> some View {
        RingArc(from: part.from, to: part.to)
            .stroke(
                part.light == .track ? look.palette.line.color : look.palette.accent.color.opacity(part.light == .half ? 0.35 : 1),
                style: StrokeStyle(lineWidth: Self.width, lineCap: part.light == .track && face != .plain ? .round : .round))
    }

    @ViewBuilder private func neon(_ part: Part) -> some View {
        let arc = RingArc(from: part.from, to: part.to)
        switch part.light {
        case .track: arc.stroke(look.palette.line.color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
        case .half: NeonTube(arc, ink: .cyan, width: 2.6, power: 0.55, spread: 0.5, glow: .blurred, rounded: true)
        case .full: NeonTube(arc, ink: .pink, width: 3.4, power: 1, spread: 0.8, glow: .blurred, rounded: true)
        }
    }

    /// Blocks round the rim, each whole or absent, as a scope's read-out is.
    private func terminal(_ part: Part) -> some View {
        Canvas { context, size in
            let blocks = 72
            let radius = min(size.width, size.height) / 2 - 4
            let ink = part.light == .track ? look.palette.line.color : look.palette.accent.color.opacity(part.light == .half ? 0.45 : 1)
            for i in 0..<blocks {
                let at = (Double(i) + 0.5) / Double(blocks)
                guard at >= part.from, at < part.to else { continue }
                var block = context
                block.translateBy(x: size.width / 2, y: size.height / 2)
                block.rotate(by: .degrees(at * 360))
                block.fill(Path(CGRect(x: -2.5, y: -radius - 4, width: 5, height: part.light == .track ? 4 : 10)), with: .color(ink))
            }
        }
    }
}

/// Part of a circle from the top, clockwise; `from` and `to` in turns.
struct RingArc: Shape {
    var from: Double
    var to: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(from, to) }
        set { (from, to) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard to > from else { return path }
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
            startAngle: .degrees(from * 360 - 90), endAngle: .degrees(to * 360 - 90), clockwise: false)
        return path
    }
}

/// The whole session along the top: an exercise a segment, as wide as it takes, filled as far as it has gone.
struct SessionBar: View {
    let run: SessionRun
    let now: Date
    @Environment(\.look) private var look

    private struct Segment: Identifiable {
        let id: Int
        var weight = 0.0
        var done = 0.0
        var here = false
    }

    private var segments: [Segment] {
        var out: [Segment] = []
        var last: String?
        for (i, s) in run.steps.enumerated() {
            let key = "\(s.part).\(s.round).\(s.slot)"
            if key != last { out.append(Segment(id: out.count)) }
            last = key
            let takes = Double(s.seconds ?? 40)
            out[out.count - 1].weight += takes
            if run.finished || i < run.step { out[out.count - 1].done += takes }
            if i == run.step, !run.finished {
                out[out.count - 1].here = true
                if let left = run.remaining(at: now), s.seconds != nil, run.phase == .running {
                    out[out.count - 1].done += max(0, takes - left)
                }
            }
        }
        return out
    }

    var body: some View {
        let segments = segments
        let total = max(segments.reduce(0) { $0 + $1.weight }, 1)
        GeometryReader { space in
            let gap: CGFloat = segments.count > 24 ? 1.5 : 3
            let room = space.size.width - gap * CGFloat(segments.count - 1)
            HStack(spacing: gap) {
                ForEach(segments) { s in
                    let width = max(2, room * s.weight / total)
                    ZStack(alignment: .leading) {
                        shape.fill(look.palette.line.color)
                        shape.fill(s.here ? look.palette.accent.color : look.palette.text.color)
                            .frame(width: width * min(1, s.done / max(s.weight, 1)))
                    }
                    .frame(width: width)
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: look.corner(3)) }
}

/// The heart rate on a line, the range asked of this step marked on it.
struct HeartBand: View {
    let bpm: Int?
    let low: Int?
    let high: Int?
    let most: Int
    @Environment(\.look) private var look

    private var least: Int { most * 45 / 100 }

    var body: some View {
        GeometryReader { space in
            let knob = 18.0
            let at = { (value: Int) in
                knob / 2 + (space.size.width - knob) * Double(min(max(value, least), most) - least) / Double(max(most - least, 1))
            }
            let (from, to) = (at(low ?? least), at(high ?? most))
            ZStack(alignment: .topLeading) {
                bar(3).fill(look.palette.line.color).frame(height: 6).offset(y: 23)
                if low != nil || high != nil {
                    bar(7).fill(look.palette.accent.color.opacity(0.4)).frame(width: max(6, to - from), height: 14).offset(x: from, y: 19)
                }
                if let bpm {
                    bar(9).fill(outside ? look.palette.danger.color : look.palette.text.color)
                        .frame(width: knob, height: knob).offset(x: at(bpm) - knob / 2, y: 17)
                }
                HStack(spacing: 0) {
                    if let low { figure(low) }
                    Spacer(minLength: Space.xs).frame(maxWidth: max(0, to - from))
                    if let high { figure(high) }
                }
                .offset(x: from, y: 38)
                .fixedSize()
            }
        }
        .frame(height: 56)
        .animation(look.change(), value: bpm)
        .accessibilityElement()
        .accessibilityLabel(words)
    }

    private func bar(_ radius: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: look.corner(radius)) }
    private func figure(_ n: Int) -> some View { Text("\(n)").type(TypeScale.monoS, .muted) }

    private var outside: Bool {
        guard let bpm else { return false }
        return (low.map { bpm < $0 } ?? false) || (high.map { bpm > $0 } ?? false)
    }

    private var words: String {
        let now = bpm.map { "Heart rate \($0)" } ?? "No heart rate"
        switch (low, high) {
        case (let low?, let high?): return "\(now), aim \(low) to \(high)"
        case (nil, let high?): return "\(now), under \(high)"
        case (let low?, nil): return "\(now), over \(low)"
        default: return now
        }
    }
}
