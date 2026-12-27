import Engine
import Kit
import SwiftUI

/// The ring a step is done in, round its figure: it empties with the clock, or fills set by set.
struct SessionRing: View {
    enum Face: Equatable {
        /// The share of the time left, 1 to 0.
        case clock(Double)
        /// Sets done of all; the one under way is lit half, or as far as a hold has got.
        case sets(done: Int, of: Int, held: Double = 0)
        /// A warm-up's moves by their lengths, the one under way filling.
        case moves([Int], at: Int, gone: Double)
        case plain
    }

    let face: Face
    let hue: TrainHue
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
        case .moves(let lengths, let at, let gone):
            let total = Double(max(lengths.reduce(0, +), 1)), gap = lengths.count == 1 ? 0 : 0.022
            var from = 0.0, out: [Part] = []
            for (i, length) in lengths.enumerated() {
                let to = from + Double(length) / total, a = from + gap / 2, b = max(from + gap / 2, to - gap / 2)
                out.append(Part(id: i, from: a, to: b, light: i < at ? .full : .track))
                if i == at { out.append(Part(id: 100, from: a, to: a + (b - a) * min(max(gone, 0), 1), light: .full)) }
                from = to
            }
            return out
        case .sets(let done, let count, let held):
            let n = max(count, 1), gap = n == 1 ? 0 : 0.022
            let parts = (0..<n).map { i in
                Part(
                    id: i, from: Double(i) / Double(n) + gap / 2, to: Double(i + 1) / Double(n) - gap / 2,
                    light: i < done ? .full : i == done ? .half : .track)
            }
            guard held > 0, parts.indices.contains(done) else { return parts }
            let here = parts[done]
            return parts + [Part(id: 100, from: here.from, to: here.from + (here.to - here.from) * min(held, 1), light: .full)]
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
                part.light == .track ? look.palette.line.color : hue.fill.color.opacity(part.light == .half ? 0.35 : 1),
                style: StrokeStyle(lineWidth: Self.width, lineCap: .round))
    }

    @ViewBuilder private func neon(_ part: Part) -> some View {
        let arc = RingArc(from: part.from, to: part.to)
        switch part.light {
        case .track: arc.stroke(look.palette.line.color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
        case .half: NeonTube(arc, ink: .hue(hue.fill), width: 2.6, power: 0.55, spread: 0.5, glow: .blurred, rounded: true)
        case .full: NeonTube(arc, ink: .hue(hue.fill), width: 3.4, power: 1, spread: 0.8, glow: .blurred, rounded: true)
        }
    }

    /// Blocks round the rim, each whole or absent, as a scope's read-out is.
    private func terminal(_ part: Part) -> some View {
        Canvas { context, size in
            let blocks = 72
            let radius = min(size.width, size.height) / 2 - 4
            let ink = part.light == .track ? look.palette.line.color : hue.fill.color.opacity(part.light == .half ? 0.45 : 1)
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

/// A measured value on a line, with the range asked of it and the stop: the heart rate of a step, or the number that broke a
/// limit.
struct RangeBar: View {
    let value: Double?
    let low: Double?
    let high: Double?
    let least: Double
    let most: Double
    var stop: Double?
    let hue: TrainHue
    var words: (Double) -> String = { $0.formatted(.number.precision(.fractionLength(0...2))) }
    @Environment(\.look) private var look

    var body: some View {
        GeometryReader { space in
            let knob = 18.0
            let at = { (v: Double) in knob / 2 + (space.size.width - knob) * (min(max(v, least), most) - least) / max(most - least, 0.01) }
            let (from, to) = (at(low ?? least), at(high ?? most))
            ZStack(alignment: .topLeading) {
                bar(3).fill(look.palette.line.color).frame(height: 6).offset(y: 23)
                if low != nil || high != nil {
                    bar(7).fill(hue.fill.color.opacity(0.45)).frame(width: max(6, to - from), height: 14).offset(x: from, y: 19)
                }
                if let stop {
                    Rectangle().fill(look.palette.danger.color).frame(width: 2, height: 26).offset(x: at(stop) - 1, y: 13)
                    figure(stop, .danger).fixedSize().offset(x: min(at(stop) - 10, space.size.width - 26), y: -4)
                }
                if let value {
                    bar(9).fill(outside ? look.palette.danger.color : look.palette.text.color)
                        .frame(width: knob, height: knob).offset(x: at(value) - knob / 2, y: 17)
                }
                HStack(spacing: 0) {
                    if let low { figure(low, .muted) }
                    Spacer(minLength: Space.xs).frame(maxWidth: max(0, to - from))
                    if let high { figure(high, .muted) }
                }
                .offset(x: from, y: 38)
                .fixedSize()
            }
        }
        .frame(height: 56)
        .animation(look.change(), value: value)
        .accessibilityHidden(true)
    }

    private func bar(_ radius: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: look.corner(radius)) }
    private func figure(_ n: Double, _ ink: Ink) -> some View { Text(words(n)).type(TypeScale.monoS, ink).dynamicTypeSize(...DynamicTypeSize.xxxLarge) }

    private var outside: Bool {
        guard let value else { return false }
        return (low.map { value < $0 } ?? false) || (high.map { value > $0 } ?? false) || (stop.map { value > $0 } ?? false)
    }
}
