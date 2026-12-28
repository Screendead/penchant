import Engine
import Kit
import Store
import SwiftUI

/// Call it's guess: one number line from zero to `range.top`, two handles for the low and high ends and the best
/// guess as a dot between them; the band drags all three. Whole units, a light tick at each, last week's total as a quiet mark. No buttons.
struct RangeLine: View {
    @Binding var range: CallRange
    /// Last week's total, drawn as a quiet mark; nil draws none.
    let mark: Double?
    /// "8 glasses": a count in the habit's unit, for VoiceOver.
    let words: (Int) -> String
    /// What a render draws as held: the numbers above the handles show as they do mid-drag.
    var shownHeld: Held?

    enum Held: Hashable { case end(CallRange.End), band }

    @State private var drag: Drag?
    @Environment(\.look) private var look

    private struct Drag {
        var held: Held?
        let startX: CGFloat
        let startRange: CallRange
    }

    private static let handle: CGFloat = Sizes.hitTarget
    /// Drawn smaller than its 44-point reach so two handles a few units apart still show the band between them.
    private static let knob: CGFloat = 26
    private static let dot: CGFloat = 16
    private static let inset: CGFloat = handle / 2
    private static let trackY: CGFloat = 46
    private static let height: CGFloat = 96

    private var held: Held? { drag?.held ?? shownHeld }

    var body: some View {
        GeometryReader { box in
            let width = box.size.width
            ZStack(alignment: .topLeading) {
                ticks(width: width)
                track(width: width)
                if let mark { markLine(at: x(mark, width), width: width) }
                handleView(.low, width: width)
                handleView(.high, width: width)
                if range.high > range.low { handleView(.mid, width: width) }
                if held != nil { figures(width: width) }
            }
            .frame(width: width, height: Self.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(dragGesture(width: width))
        }
        .frame(height: Self.height)
        .haptic(.pageTurn, trigger: range)
        .accessibilityElement(children: .contain)
    }

    // MARK: Geometry

    private func span(_ width: CGFloat) -> CGFloat { max(1, width - 2 * Self.inset) }

    private func x(_ n: Double, _ width: CGFloat) -> CGFloat {
        let share = CGFloat(min(max(n, 0), Double(range.top)) / Double(range.top))
        return Self.inset + share * span(width)
    }

    private func x(_ n: Int, _ width: CGFloat) -> CGFloat { x(Double(n), width) }

    private func value(atX px: CGFloat, _ width: CGFloat) -> Int {
        range.value(at: Double((px - Self.inset) / span(width)))
    }

    /// The step between numbered ticks: about four along the line, on 1, 2 or 5 times a power of ten.
    private var labelStep: Int {
        let rough = Double(range.top) / 4
        let power = pow(10, (log10(max(rough, 1))).rounded(.down))
        let step = [1.0, 2, 5, 10].map { $0 * power }.first { $0 >= rough } ?? 10 * power
        return max(1, Int(step))
    }

    // MARK: Drawing

    private func track(width: CGFloat) -> some View {
        let lowX = x(range.low, width)
        let highX = x(range.high, width)
        return ZStack(alignment: .topLeading) {
            Capsule().fill(look.palette.line.color)
                .frame(width: span(width), height: 4)
                .offset(x: Self.inset, y: Self.trackY - 2)
            Capsule().fill(look.palette.text.color)
                .frame(width: max(6, highX - lowX), height: 6)
                .offset(x: lowX - (highX == lowX ? 3 : 0), y: Self.trackY - 3)
        }
        .accessibilityHidden(true)
    }

    /// A light tick at each unit while they stand at least 5 points apart, and the numbered ones.
    private func ticks(width: CGFloat) -> some View {
        let every = span(width) / CGFloat(range.top) >= 5
        let step = labelStep
        return ZStack(alignment: .topLeading) {
            ForEach(0...range.top, id: \.self) { n in
                let numbered = n % step == 0
                if every || numbered {
                    Rectangle().fill(look.palette.line.color)
                        .frame(width: 1.5, height: numbered ? 8 : 5)
                        .offset(x: x(n, width) - 0.75, y: Self.trackY + 8)
                }
                if numbered {
                    Text("\(n)")
                        .type(TypeScale.label, .muted)
                        .monospacedDigit()
                        .fixedSize()
                        .frame(width: 60)
                        .offset(x: x(n, width) - 30, y: Self.trackY + 20)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }

    private func markLine(at px: CGFloat, width: CGFloat) -> some View {
        Capsule().fill(look.palette.muted.color)
            .frame(width: 2.5, height: 36)
            .offset(x: px - 1.25, y: Self.trackY - 18)
            .accessibilityHidden(true)
    }

    private func handleView(_ end: CallRange.End, width: CGFloat) -> some View {
        let n = end == .low ? range.low : end == .mid ? range.mid : range.high
        let best = end == .mid
        let fill = best ? look.palette.accent.color : look.palette.bg.color
        let ink = look.palette.text.color
        let shape = look.dot
        let left: CGFloat = x(n, width) - Self.inset
        return shape.fill(fill)
            .overlay(shape.stroke(ink, lineWidth: 3).padding(1.5).opacity(best ? 0 : 1))
            .frame(width: best ? Self.dot : Self.knob, height: best ? Self.dot : Self.knob)
            .frame(width: Self.handle, height: Self.handle)
            .offset(x: left, y: Self.trackY - Self.inset)
            .accessibilityElement()
            .accessibilityLabel(end == .low ? "At least" : best ? "Best guess" : "At most")
            .accessibilityValue(words(n))
            .accessibilityAdjustableAction { direction in
                let step: Int = direction == .increment ? 1 : direction == .decrement ? -1 : 0
                range = range.moving(end, to: n + step)
            }
    }

    /// The numbers over the handles while they move; one figure when the two would touch.
    private func figures(width: CGFloat) -> some View {
        let lowX = x(range.low, width)
        let highX = x(range.high, width)
        let together = highX - lowX < 40
        return ZStack(alignment: .topLeading) {
            if together {
                figure(range.low == range.high ? "\(range.low)" : "\(range.low) to \(range.high)", at: (lowX + highX) / 2, width: width)
            } else {
                figure("\(range.low)", at: lowX, width: width)
                figure("\(range.high)", at: highX, width: width)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }

    private func figure(_ words: String, at px: CGFloat, width: CGFloat) -> some View {
        let box: CGFloat = 90
        let left = min(max(px - box / 2, 0), width - box)
        return Text(words)
            .type(TypeScale.label)
            .monospacedDigit()
            .fixedSize()
            .frame(width: box)
            .offset(x: left, y: 0)
    }

    // MARK: Dragging

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { change in
                let px = change.location.x
                var current = drag ?? begin(at: change.startLocation.x, width: width)
                let n = value(atX: px, width)
                if current.held == nil, let end = current.startRange.end(for: n) { current.held = .end(end) }
                switch current.held {
                case .band:
                    let units = Int(((px - current.startX) / span(width) * CGFloat(range.top)).rounded())
                    range = current.startRange.sliding(by: units)
                case .end(let end):
                    range = range.moving(end, to: n)
                case nil:
                    break
                }
                drag = current
            }
            .onEnded { _ in drag = nil }
    }

    /// A press on the dot holds the best guess and elsewhere between the handles the band; on or near a handle, that handle; elsewhere on the line, the nearer end jumps
    /// there. With both ends on one number the end is chosen by the way the finger first moves.
    private func begin(at px: CGFloat, width: CGFloat) -> Drag {
        let lowX = x(range.low, width)
        let highX = x(range.high, width), midX = x(range.mid, width)
        let reach = Self.handle / 2
        let held: Held?
        if range.low == range.high {
            held = nil
        } else if abs(px - midX) <= reach, abs(px - midX) < min(abs(px - lowX), abs(px - highX)) {
            held = .end(.mid)
        } else if px > lowX + Self.knob / 2 && px < highX - Self.knob / 2 {
            held = .band
        } else if abs(px - lowX) <= reach || abs(px - highX) <= reach {
            held = .end(abs(px - lowX) <= abs(px - highX) ? .low : .high)
        } else {
            held = range.end(for: value(atX: px, width)).map(Held.end)
        }
        return Drag(held: held, startX: px, startRange: range)
    }
}

/// The guess as it reads, "8 to 10" over "glasses, best guess 9", and the line under it.
struct GuessField: View {
    @Binding var range: CallRange
    let mark: Double?
    let subject: CallSubject
    var shownHeld: RangeLine.Held?
    @Environment(JournalModel.self) private var journal

    var body: some View {
        VStack(spacing: Space.l) {
            VStack(spacing: Space.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    figure(range.low)
                    if range.high != range.low {
                        Text("to").type(TypeScale.displayM, .muted)
                        figure(range.high)
                    }
                }
                .minimumScaleFactor(0.5)
                Text(subject.unit(Double(range.high)) + (range.high > range.low ? ", best guess \(range.mid)" : ""))
                    .type(TypeScale.bodyL, .muted).monospacedDigit()
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            RangeLine(range: $range, mark: mark, words: { subject.amount(Double($0), journal) }, shownHeld: shownHeld)
        }
    }

    private func figure(_ n: Int) -> some View {
        Text("\(n)").type(TypeScale.stepperFigure).monospacedDigit().contentTransition(.numericText())
    }
}
