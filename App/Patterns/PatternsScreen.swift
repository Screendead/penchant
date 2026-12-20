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
                    VStack(alignment: .leading, spacing: Space.l) {
                        ForEach(found) { PatternCard(pattern: $0) }
                    }
                    .padding(.top, Space.xxl)
                }
                let described = habits.flatMap { h in report.descriptions(for: h.id).map { (h, $0) } }
                if !described.isEmpty {
                    PatternsHeading("What your journal shows")
                    VStack(alignment: .leading, spacing: Space.l) {
                        ForEach(described, id: \.1) { habit, description in
                            DescriptionCard(habit: habitID == nil ? habit.name : nil, description: description)
                        }
                    }
                    .padding(.top, Space.m)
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
        Text(words).type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader).padding(.top, Space.xxl)
    }
}

/// The dates the person marked, each with the habit's four weeks before and after, and Mark a date.
struct MarkedDates: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    var body: some View {
        let input = patterns.input(journal)
        let shown = patterns.markers.filter { habitID == nil || $0.habitID == nil || $0.habitID == habitID }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown) { marker in
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(marker.name).type(TypeScale.rowTitle)
                    Text(marker.dayKey.map { journal.dayWords($0) } ?? marker.day).type(TypeScale.body, .muted)
                    ForEach(lines(marker, input.journal), id: \.self) { Text($0).type(TypeScale.body) }
                }
                .padding(.vertical, Space.m)
            }
            LinkRow("Mark a date") { navigator.start(.markDate(habitID: habitID)) }
        }
        .padding(.top, Space.s)
    }

    /// "Wine: 1.9 a day before. 1.2 a day after."
    private func lines(_ marker: DateMarker, _ days: JournalDays) -> [String] {
        guard let day = marker.dayKey else { return [] }
        let about = journal.activeHabits.filter { h in (marker.habitID ?? habitID).map { $0 == h.id } ?? true }
        return about.compactMap { habit in
            Chapters.compare(habit.id, around: day, journal: days, today: journal.today).line.map { "\(habit.name): \($0)" }
        }
    }
}

/// One finding. The patterns owner writes its sentence from the link's kind and numbers (`PatternWords`), its
/// strength and "Why?".
struct PatternCard: View {
    let pattern: Pattern

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if pattern.isNew { Chip("New") }
            Text(pattern.id).type(TypeScale.bodyL)
            Chip("A link, not a cause")
        }
    }
}

/// What the journal shows, labelled so it is never read as a finding.
struct DescriptionCard: View {
    let habit: String?
    let description: Description

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let habit { Text(habit).type(TypeScale.rowTitle) }
            Text(description.text).type(TypeScale.bodyL)
            Text(Description.label).type(TypeScale.body, .muted)
        }
        .accessibilityElement(children: .combine)
    }
}
