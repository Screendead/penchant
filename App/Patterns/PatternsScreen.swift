import Engine
import Kit
import Store
import SwiftUI

/// History › Patterns: findings first, once the model has passed its gates; then what the journal shows, labelled;
/// then what changed and when. With `habitID` it is that habit's alone, as its page links it.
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
                let found = report.patterns.filter { p in habitID == nil || p.habitIDs.contains(habitID!) }
                if !found.isEmpty {
                    VStack(alignment: .leading, spacing: Space.xl) {
                        ForEach(found) { PatternCard(pattern: $0) }
                    }
                    .padding(.top, Space.xxl)
                }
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
                    .padding(.top, Space.m)
                }
            }
            PatternsHeading("What changed and when")
            MarkedDates(habitID: habitID)
            if let report = patterns.report {
                let unclear = habits.compactMap { report.notClear[$0.id] }
                if !unclear.isEmpty {
                    PatternsHeading("Not clear yet")
                    VStack(alignment: .leading, spacing: Space.l) {
                        ForEach(unclear, id: \.self) { NotClearCard(refusal: $0) }
                    }
                    .padding(.top, Space.m)
                }
                let wanted = Array(Set(report.unavailable.filter { $0.reason == .notConnected }.map(\.source)))
                    .sorted { $0.rawValue < $1.rawValue }
                ForEach(wanted, id: \.self) { SourceCard(source: $0).padding(.top, Space.xxl) }
            }
        }
        .task { await patterns.refresh(journal) }
    }
}

struct PatternsHeading: View {
    let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words).type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader).padding(.top, Space.xxl)
    }
}

/// One finding: its sentence and size from `PatternWords`, the chip that says it is a link, and "Why?".
struct PatternCard: View {
    let pattern: Pattern
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @State private var why = false
    /// New when it first showed: the chip stays while the card does, though it is seen.
    @State private var wasNew: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if wasNew ?? pattern.isNew { Chip("New") }
            Text(PatternWords.sentence(pattern.link) { journal.habit($0)?.name ?? "" }).type(TypeScale.bodyL)
                .fixedSize(horizontal: false, vertical: true)
            Text(PatternWords.strength(pattern.link)).type(TypeScale.body, .muted)
            HStack(spacing: Space.m) {
                Chip(PatternWords.chip)
                WhyButton(open: $why)
            }
            if why { Text(PatternWords.why(pattern.link)).type(TypeScale.body).fixedSize(horizontal: false, vertical: true) }
        }
        .onAppear {
            if wasNew == nil { wasNew = pattern.isNew }
            patterns.shown(pattern, journal)
        }
    }
}

/// What the journal shows, labelled so it is never read as a finding.
struct DescriptionCard: View {
    let habit: String?
    let description: Description
    @State private var why = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            VStack(alignment: .leading, spacing: Space.xs) {
                if let habit { Text(habit).type(TypeScale.rowTitle) }
                Text(description.text).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
                Text(Description.label).type(TypeScale.body, .muted)
            }
            .accessibilityElement(children: .combine)
            WhyButton(open: $why)
            if why { Text(Description.why).type(TypeScale.body).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// A habit with nothing shown: the pair nearest to being shown and what would help. Its words wait on Jack
/// (owners file, call 2); no report carries one until `InsightsEngine.showsNotClear`.
struct NotClearCard: View {
    let refusal: NotClear
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(PatternWords.notClear(refusal) { journal.habit($0)?.name ?? "" }).type(TypeScale.bodyL)
                .fixedSize(horizontal: false, vertical: true)
            if refusal.wants == .calendar {
                QuietButton("Connect", ink: .text) { navigator.start(.connectCalendar) }
            }
        }
    }
}

/// A source the model's comparisons wait for, asked where it is needed.
struct SourceCard: View {
    let source: InsightSource
    @Environment(Navigator.self) private var navigator
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Some patterns need \(PatternWords.sourceName(source)).").type(TypeScale.bodyL)
                .fixedSize(horizontal: false, vertical: true)
            if source == .calendar {
                if patterns.calendarAccess == .allowed {
                    Text("Connected").type(TypeScale.body, .muted)
                } else {
                    QuietButton("Connect", ink: .text) { navigator.start(.connectCalendar) }
                }
            }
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
