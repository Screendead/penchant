import Actions
import Kit
import SwiftUI

/// The one check-in: the 0 to 5 urge scale (`CheckInAnswer`), then the mood field (`MoodNew`, via `checkIn`).
/// After its window: "This check-in has closed." `done` is set inside the Needs walk-through.
struct CheckInFlow: View {
    let promptID: String
    var done: (() -> Void)?
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.notifier) private var notifier
    @Environment(\.dynamicTypeSize) private var size
    @State private var chosen: Int?

    var body: some View {
        Group {
            if let moment, journal.clock() <= closes(moment) { urge(moment) } else { closed }
        }
        .changes(on: chosen)
    }

    /// When the prompt fired, while this phone still holds it.
    private var moment: Date? { journal.checkInFacts?.moments.first { $0.id == promptID && !$0.withdrawn }?.at }

    private func closes(_ moment: Date) -> Date { moment.addingTimeInterval(CheckInSchedule.counts) }

    private var leave: FlowAction {
        done == nil ? FlowAction("Close") { navigator.endFlow() } : FlowAction("Not now") { done?() }
    }

    private func finish() {
        if let done { done() } else { navigator.endFlow() }
    }

    // MARK: Pages

    private func urge(_ moment: Date) -> some View {
        let left = max(1, Int(closes(moment).timeIntervalSince(journal.clock()) / 60))
        return FlowPage(
            "Any urge right now?",
            lead: "Check-in, \(journal.timeWords(moment)). Counts for \(left) more \(left == 1 ? "minute" : "minutes").",
            leave: leave
        ) {
            VStack(alignment: .leading, spacing: Space.s) {
                scale(moment)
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
        FlowPage("This check-in has closed.", leave: leave, primary: FlowAction("Done") { finish() })
    }

    @ViewBuilder private func scale(_ moment: Date) -> some View {
        if size.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(spacing: Space.s) { ForEach(0..<3) { circle($0, moment) } }
                HStack(spacing: Space.s) { ForEach(3..<6) { circle($0, moment) } }
            }
        } else {
            HStack(spacing: 0) {
                ForEach(0..<6) { n in
                    if n > 0 { Spacer(minLength: Space.xs) }
                    circle(n, moment)
                }
            }
        }
    }

    private func circle(_ n: Int, _ moment: Date) -> some View {
        UrgeCircle(number: n, on: chosen == n) { answer(n, moment) }
            .disabled(chosen != nil)
            .accessibilityLabel(n == 0 ? "No urge" : n == 5 ? "5, the strongest" : "\(n) of 5")
    }

    private func answer(_ n: Int, _ moment: Date) {
        chosen = n
        Task {
            let receipt = await journal.run(
                CheckInAnswer.self,
                .init(promptId: promptID, promptedAt: moment, closesAt: closes(moment), urge: Int64(n)))
            guard receipt?.outcome == .applied else {
                chosen = nil
                return
            }
            await notifier.cancel(ids: [promptID])
            finish()
        }
    }
}

/// One answer on the 0 to 5 scale: a digit in an outlined circle that fills when chosen.
private struct UrgeCircle: View {
    let number: Int
    let on: Bool
    let action: () -> Void
    @Environment(\.look) private var look
    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 44

    /// Three to a row must fit the narrowest phone at the largest text size.
    private var side: CGFloat { min(max(diameter, Sizes.hitTarget), 84) }

    var body: some View {
        Button(action: action) {
            Text("\(number)")
                .type(TypeScale.monoM, on ? .onAccent : .text)
                .minimumScaleFactor(0.5)
                .frame(width: side, height: side)
                .background(on ? look.palette.accent.color : look.palette.surface.color, in: Circle())
                .overlay(Circle().strokeBorder(on ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
