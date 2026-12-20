import Engine
import Kit
import Store
import SwiftUI

/// History's root: Trends for one habit. One figure, what's usual, one chart, one description, then rows.
struct TrendsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @State private var read: RangeRead?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(selection.map { TrendsWords.range($0.range) } ?? "History").type(TypeScale.label, .muted)
                Spacer()
                if let id = selection?.subject.id, selection?.subject.kind == .habit {
                    QuietButton("Share") { navigator.start(.report(habitID: id)) }
                }
            }
            .frame(minHeight: Sizes.hitTarget)
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.xs)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let selection {
                        content(selection)
                    } else {
                        Text("Nothing to chart yet").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                            .padding(.top, Space.l)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        if let selection {
                            if let id = selection.subject.id, selection.subject.kind == .habit, let habit = journal.habit(id) {
                                LinkRow(habit.name) { navigator.open(.habit(id: id)) }
                            }
                            LinkRow("Ranges and views") { navigator.open(.trendsViews) }
                        }
                        LinkRow("Journal") { navigator.open(.journal) }
                        LinkRow("Mood") { navigator.open(.moodHistory) }
                        if !journal.activeHabits.isEmpty {
                            LinkRow("Make a report") { navigator.start(.report(habitID: selection?.subject.id)) }
                        }
                    }
                    .padding(.top, Space.xxl)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.m)
            }
        }
        .task(id: selection) {
            guard let selection else { return }
            read = await journal.rangeRead(selection.spec, units: settings?.units ?? .kilograms)
        }
    }

    /// The kept selection, else the first habit.
    private var selection: TrendsSelection? {
        navigator.trends ?? journal.activeHabits.first.map { TrendsSelection(habit: $0.id) }
    }

    @ViewBuilder private func content(_ selection: TrendsSelection) -> some View {
        let coverage = read?.coverage ?? .loading
        let figures = TrendsFigures.make(
            selection, book: journal.figureBook(history: read?.history, units: settings?.units ?? .kilograms),
            locale: journal.locale)
        HabitSwitch(selection: selection)
        AdaptiveRow(spacing: Space.s) {
            Text(figures.figure).type(TypeScale.countXL)
            Text(figures.basis).type(TypeScale.bodyL, .muted)
        }
        .vouched(coverage)
        .accessibilityElement(children: .combine)
        .padding(.top, Space.xl)
        if let usual = figures.usual {
            Text(usual).type(TypeScale.bodyL).padding(.top, Space.xs)
        }
        CoverageLine(coverage: coverage, range: TrendsWords.loading(selection.range)).padding(.top, Space.s)
        TrendsChart(spec: selection.spec).frame(minHeight: 200).vouched(coverage).padding(.top, Space.xl)
        if let description = figures.description {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text("Description, not a finding").type(TypeScale.bodyS, .muted)
                Text(description).type(TypeScale.bodyL)
            }
            .padding(.top, Space.xl)
        }
    }
}

/// The habit Trends draws: the three most logged, and "More" past three.
struct HabitSwitch: View {
    let selection: TrendsSelection
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let habits = journal.activeHabits
        AdaptiveRow(spacing: Space.l) {
            ForEach(habits.prefix(3), id: \.id) { habit in
                let here = selection.subject.kind == .habit && selection.subject.id == habit.id
                Button {
                    var next = selection
                    next.subject = ChartSpec.Series(.habit, id: habit.id)
                    navigator.trends = next
                } label: {
                    Text(habit.name).type(TypeScale.displayM, here ? .text : .muted)
                        .frame(minHeight: Sizes.hitTarget)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(here ? .isSelected : [])
            }
            if habits.count > 3 {
                QuietButton("More") { navigator.open(.trendsViews) }
            }
        }
        .padding(.top, Space.s)
    }
}

/// The words Trends' pages share for a range.
enum TrendsWords {
    static func range(_ range: TrendsSelection.Range) -> String {
        switch range {
        case .days30: "Last 30 days"
        case .days90: "Last 90 days"
        case .year: "Last year"
        case .all: "All time"
        }
    }

    /// After "Loading": "the year".
    static func loading(_ range: TrendsSelection.Range) -> String {
        switch range {
        case .days30: "the last 30 days"
        case .days90: "the last 90 days"
        case .year: "the year"
        case .all: "all of it"
        }
    }
}
