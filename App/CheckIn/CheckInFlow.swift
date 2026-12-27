import Actions
import Kit
import SwiftUI

/// The one check-in: the 0 to 5 urge scale (`CheckInAnswer`), then the mood pages (`MoodNew`, via `checkIn`).
/// After its window: "This check-in has closed." `done` is set inside the Needs walk-through.
struct CheckInFlow: View {
    let promptID: String
    let done: (() -> Void)?
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.notifier) private var notifier
    @Environment(\.walkThroughStep) private var step
    @Environment(\.dynamicTypeSize) private var size
    @State private var chosen: Int?
    @State private var answered = false

    init(promptID: String, done: (() -> Void)? = nil, answered: Bool = false) {
        self.promptID = promptID
        self.done = done
        _answered = State(initialValue: answered)
    }

    var body: some View {
        FlowSteps(answered) { answered in
            if answered {
                MoodPages(
                    via: .checkIn, leave: leave, page: step?.page ?? 1, of: step?.pages ?? 2, done: finish)
            } else if let moment, journal.clock() <= closes(moment) {
                urge(moment)
            } else {
                closed
            }
        }
        .changes(on: chosen)
        .task { answerFromLockScreen() }
    }

    /// When the prompt fired, while this phone still holds it.
    private var moment: Date? { journal.checkInFacts?.moments.first { $0.id == promptID && !$0.withdrawn }?.at }

    private func closes(_ moment: Date) -> Date { moment.addingTimeInterval(CheckInSchedule.counts) }

    private var leave: FlowAction { WalkThroughStep.leave(step, done: finish) }

    private func finish() {
        if let done { done() } else { navigator.endFlow() }
    }

    /// The notification's own 0 to 5 buttons open the app here; the answer they carry is saved as if tapped.
    private func answerFromLockScreen() {
        guard chosen == nil, let tap = navigator.lastTap, tap.id == promptID, let n = tap.answer, (0...5).contains(n),
            let moment, journal.clock() <= closes(moment)
        else { return }
        answer(n, moment)
    }

    // MARK: Pages

    private func urge(_ moment: Date) -> some View {
        FlowPage(
            "Any urge right now?", eyebrow: "Check-in", page: step?.page ?? 0, of: step?.pages ?? 2, back: step?.back,
            leave: leave
        ) {
            VStack(alignment: .leading, spacing: Space.s) {
                UrgeScale(chosen: chosen) { answer($0, moment) }.disabled(chosen != nil)
                Group {
                    if size.isAccessibilitySize {
                        Text("0 is none, 5 the strongest.")
                    } else {
                        HStack {
                            Text("none")
                            Spacer()
                            Text("strongest")
                        }
                    }
                }
                .type(TypeScale.body, .muted)
                .accessibilityHidden(true)
            }
        }
    }

    private var closed: some View {
        FlowPage(
            "This check-in has closed.", eyebrow: "Check-in", page: step?.page ?? 0, of: step?.pages ?? 1,
            back: step?.back, leave: leave, primary: FlowAction("Done") { finish() })
    }

    private func answer(_ n: Int, _ moment: Date) {
        chosen = n
        Task {
            if await Self.save(n, promptID: promptID, at: moment, journal: journal, notifier: notifier) {
                answered = true
            } else {
                chosen = nil
            }
        }
    }

    /// Saves the urge and drops the prompt's notification. False when nothing was saved.
    static func save(_ n: Int, promptID: String, at moment: Date, journal: JournalModel, notifier: any Notifying) async -> Bool {
        let receipt = await journal.run(
            CheckInAnswer.self,
            .init(
                promptId: promptID, promptedAt: moment, closesAt: moment.addingTimeInterval(CheckInSchedule.counts),
                urge: Int64(n)))
        guard receipt?.outcome == .applied else { return false }
        await notifier.cancel(ids: [promptID])
        return true
    }
}

/// 0 to 5, a tap each, the ground deepening with the urge.
struct UrgeScale: View {
    let chosen: Int?
    let answer: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if size.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(spacing: Space.s) { ForEach(0..<3) { circle($0) } }
                HStack(spacing: Space.s) { ForEach(3..<6) { circle($0) } }
            }
        } else {
            HStack(spacing: 0) {
                ForEach(0..<6) { n in
                    if n > 0 { Spacer(minLength: Space.xxs) }
                    circle(n)
                }
            }
        }
    }

    private func circle(_ n: Int) -> some View {
        NumberCircle(number: n, depth: Double(n) / 5, on: chosen == n) { answer(n) }
            .accessibilityLabel(n == 0 ? "No urge" : n == 5 ? "5, the strongest" : "\(n) of 5")
    }
}

/// A number out of a few, a tap each, the ground deepening as they rise.
struct NumberScale: View {
    let range: ClosedRange<Int>
    let chosen: Int?
    let answer: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let across = size.isAccessibilitySize ? 3 : range.count <= 6 ? range.count : range.count > 10 ? 6 : 5
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: across), spacing: Space.m) {
            ForEach(range, id: \.self) { n in
                NumberCircle(number: n, depth: Double(n - range.lowerBound) / Double(max(range.count - 1, 1)), on: chosen == n) { answer(n) }
                    .accessibilityLabel("\(n) of \(range.upperBound)")
            }
        }
    }
}

/// One answer on a scale: a digit in an outlined circle that fills when chosen, its ground deeper the higher it is.
private struct NumberCircle: View {
    let number: Int
    let depth: Double
    let on: Bool
    let action: () -> Void
    @Environment(\.look) private var look
    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 44

    /// Three to a row must fit the narrowest phone at the largest text size.
    private var side: CGFloat { min(max(diameter, Sizes.hitTarget), 84) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            Text("\(number)")
                .type(TypeScale.monoM, on ? .onAccent : .text)
                .minimumScaleFactor(0.5)
                .frame(width: side, height: side)
                .background(look.palette.accent.color.opacity(on ? 1 : depth * 0.25), in: shape)
                .overlay(shape.strokeBorder(on ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5))
                .contentShape(shape)
        }
        .buttonStyle(SkinPress(.linkRow))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
