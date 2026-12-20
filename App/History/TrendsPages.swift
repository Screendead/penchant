import Engine
import Kit
import Store
import SwiftUI

/// History › Ranges and views: how far back, then rows to the other views of the same selection.
struct TrendsViewsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("Ranges and views").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let selection = navigator.trends ?? journal.activeHabits.first.map({ TrendsSelection(habit: $0.id) }) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(TrendsSelection.Range.allCases, id: \.self) { range in
                        ChoiceRow(TrendsWords.range(range), selected: selection.range == range) {
                            var next = selection
                            next.range = range
                            navigator.trends = next
                        }
                    }
                }
                .padding(.top, Space.xxl)
                VStack(spacing: 0) {
                    LinkRow("Compare") { navigator.open(.trendsCompare) }
                    LinkRow("When it happens") { navigator.open(.trendsWhen) }
                    LinkRow("What set it off") { navigator.open(.trendsTriggers) }
                }
                .padding(.top, Space.xxl)
            }
        }
    }
}

/// History › Compare: up to three other habits, mood and weight on Trends' chart.
struct TrendsCompareScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("Compare").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let selection = navigator.trends ?? journal.activeHabits.first.map({ TrendsSelection(habit: $0.id) }) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(journal.activeHabits.filter { $0.id != selection.subject.id }, id: \.id) { habit in
                        let on = selection.compared.contains(habit.id)
                        ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id), selected: on) {
                            var next = selection
                            if on {
                                next.compared.removeAll { $0 == habit.id }
                            } else if next.compared.count < TrendsSelection.maxCompared {
                                next.compared.append(habit.id)
                            }
                            navigator.trends = next
                        }
                    }
                    ChoiceRow("Mood", selected: selection.mood) {
                        var next = selection
                        next.mood.toggle()
                        if next.mood { next.weight = false }
                        navigator.trends = next
                    }
                    ChoiceRow("Weight", selected: selection.weight) {
                        var next = selection
                        next.weight.toggle()
                        if next.weight { next.mood = false }
                        navigator.trends = next
                    }
                }
                .padding(.top, Space.xxl)
            }
        }
    }
}

/// History › When it happens: the hours of the day and the days of the week, on the clock, over Trends' range.
struct TrendsWhenScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("When it happens").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let selection = navigator.trends ?? journal.activeHabits.first.map({ TrendsSelection(habit: $0.id) }) {
                ForEach([ChartSpec.View.hours, .weekdays], id: \.self) { view in
                    Text(view == .hours ? "Hours of the day" : "Days of the week").type(TypeScale.label, .muted)
                        .padding(.top, Space.xxl)
                    TrendsChart(spec: ChartSpec(series: [selection.subject], rangeDays: selection.range.days, view: view))
                        .frame(minHeight: 180)
                        .padding(.top, Space.s)
                }
            }
        }
    }
}

/// History › What set it off: tagged entries by area over Trends' range, counted in entries.
struct TrendsTriggersScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("What set it off").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let selection = navigator.trends ?? journal.activeHabits.first.map({ TrendsSelection(habit: $0.id) }) {
                let breakdown = TriggerBreakdown.make(selection, book: journal.figureBook())
                if breakdown.areas.isEmpty {
                    Text("No tagged entries in \(TrendsWords.loading(selection.range)).").type(TypeScale.bodyL, .muted)
                        .padding(.top, Space.xl)
                } else {
                    Text("Of \(breakdown.tagged) tagged entries").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
                    VStack(spacing: 0) {
                        ForEach(breakdown.areas, id: \.self) { area in
                            LinkRow(area.label, value: "\(area.entries)", chevron: false) {}
                        }
                    }
                    .padding(.top, Space.l)
                }
            }
        }
    }
}

/// One day opened from a chart: what was logged, read-only, with "Open on Today".
struct HistoryDayScreen: View {
    let day: DayKey
    let habitID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text(journal.dayWords(day)).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            let entries = journal.entries(on: day, habitID: habitID)
            VStack(spacing: 0) {
                ForEach(entries, id: \.id) { entry in
                    if let habit = journal.habit(entry.viceID) {
                        LinkRow(
                            journal.amountWords(journal.amount(of: entry), of: habit),
                            lead: journal.timeWords(entry.createdAt.date), chevron: false
                        ) {}
                    }
                }
                LinkRow("Open on Today") {
                    journal.day = day
                    navigator.show(.today)
                }
            }
            .padding(.top, Space.xxl)
        }
    }
}
