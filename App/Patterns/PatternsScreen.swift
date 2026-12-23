import Engine
import Kit
import Store
import SwiftUI

/// History › Patterns: what the journal shows, then what changed and when. With `habitID` it is that habit's alone, as its page links it.
struct PatternsScreen: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    private var habits: [Habit] { journal.activeHabits.filter { habitID == nil || $0.id == habitID } }

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text(habitID.flatMap { journal.habit($0)?.name } ?? "Patterns")
                .type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let report = patterns.report {
                let described = habits.flatMap { h in report.descriptions(for: h.id).map { (h, $0) } }
                if !described.isEmpty {
                    PatternsHeading("What your journal shows")
                    VStack(alignment: .leading, spacing: Space.xl) {
                        ForEach(Array(described.enumerated()), id: \.element.1) { i, pair in
                            // The habit's name heads its first description only.
                            let first = i == 0 || described[i - 1].0.id != pair.0.id
                            DescriptionCard(habit: habitID == nil && first ? pair.0.name : nil, description: pair.1)
                        }
                    }
                    .padding(.top, Space.xs)
                }
            }
            PatternsHeading("What changed and when")
            MarkedDates(habitID: habitID)
        }
        .task { await patterns.refresh(journal) }
    }
}

struct PatternsHeading: View {
    let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        GroupLabel(words).padding(.top, RowGroup<EmptyView>.gap)
    }
}

/// One thing the journal shows.
struct DescriptionCard: View {
    let habit: String?
    let description: Description
    @State private var why = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            VStack(alignment: .leading, spacing: Space.xs) {
                if let habit { Text(habit).type(TypeScale.rowTitle) }
                Text(description.text).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            WhyButton(open: $why)
            if why { Text(Description.why).type(TypeScale.body).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// "Why?" and "Hide", flush with the text above it.
struct WhyButton: View {
    @Binding var open: Bool

    var body: some View {
        Button { open.toggle() } label: {
            Text(open ? "Hide" : "Why?").underline().type(TypeScale.body, .muted)
                .frame(minHeight: Sizes.hitTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
