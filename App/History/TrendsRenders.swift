import Engine
import Kit
import Store
import SwiftUI

enum TrendsRenders {
    @MainActor static var cases: [RenderCase] {
        let wine = { (journal: JournalModel) in TrendsSelection(habit: id("Wine", journal)) }
        let year = { (journal: JournalModel) in
            TrendsSelection(subject: ChartSpec.Series(.habit, id: id("Wine", journal)), range: .year)
        }
        return [
            RenderCase("history-trends", seed: .longHistory) { journal in
                Choosing(wine(journal)) { Placed(.history) { Shell() } }
            },
            RenderCase("history-trends-terminal", seed: .longHistory, theme: .terminal, time: 2.3) { journal in
                Choosing(wine(journal)) { Placed(.history) { Shell() } }
            },
            RenderCase("history-trends-neon", seed: .longHistory, theme: .neon, time: 2.3) { journal in
                Choosing(wine(journal)) { Placed(.history) { Shell() } }
            },
            RenderCase("history-trends-empty", seed: .firstRun) { _ in Placed(.history) { Shell() } },
            RenderCase("history-trends-year", seed: .longHistory) { journal in
                Choosing(year(journal)) { Placed(.history) { Shell() } }
            },
            RenderCase("history-trends-year-terminal", seed: .longHistory, theme: .terminal, time: 2.3) { journal in
                Choosing(year(journal)) { Placed(.history) { Shell() } }
            },
            RenderCase("history-trends-year-neon", seed: .longHistory, theme: .neon, time: 2.3) { journal in
                Choosing(year(journal)) { Placed(.history) { Shell() } }
            },
            RenderCase("history-trends-units", seed: .longHistory) { journal in
                var selection = wine(journal)
                selection.range = .days90
                selection.subject.measure = .units
                return Choosing(selection) { Placed(.history) { Shell() } }
            },
            RenderCase("history-trends-controls", seed: .longHistory) { journal in
                Controls(selection: year(journal))
            },
            RenderCase("history-trends-controls-terminal", seed: .longHistory, theme: .terminal, time: 2.3) { journal in
                Controls(selection: year(journal))
            },
            RenderCase("history-trends-loading", seed: .longHistory) { journal in
                Loading(selection: year(journal))
            },
            RenderCase("history-compare", seed: .longHistory) { journal in
                var selection = wine(journal)
                selection.compared = [id("Coffee", journal)]
                selection.mood = true
                return Choosing(selection) { TrendsCompareScreen() }
            },
            RenderCase("history-when", seed: .longHistory) { journal in Choosing(wine(journal)) { TrendsWhenScreen() } },
            RenderCase("history-triggers", seed: .longHistory) { journal in
                Choosing(wine(journal)) { TrendsTriggersScreen() }
            },
            RenderCase("history-day", seed: .longHistory) { journal in
                HistoryDayScreen(day: lastSaturday(journal), habitID: id("Wine", journal))
            },
        ]
    }

    @MainActor private static func id(_ name: String, _ journal: JournalModel) -> String {
        journal.habits.first { $0.name == name }?.id ?? ""
    }

    /// The seed's Saturday wine runs past midnight, so its evening holds an entry after 00:00.
    @MainActor private static func lastSaturday(_ journal: JournalModel) -> DayKey {
        var day = journal.today.adding(days: -1)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = journal.timeZone
        while calendar.component(.weekday, from: journal.days.start(of: day)) != 7 { day = day.adding(days: -1) }
        return day
    }
}

/// Draws `content` with Trends showing `selection`.
private struct Choosing<Content: View>: View {
    let selection: TrendsSelection
    let content: Content
    @Environment(Navigator.self) private var navigator

    init(_ selection: TrendsSelection, @ViewBuilder content: () -> Content) {
        self.selection = selection
        self.content = content()
    }

    var body: some View {
        content.onAppear { navigator.trends = selection }
    }
}

/// Trends' body with its range still loading: the live window greyed under the coverage line.
private struct Loading: View {
    let selection: TrendsSelection
    @Environment(JournalModel.self) private var journal

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TrendsBody(
                    data: TrendsData(
                        selection: selection, coverage: .loading, book: nil, window: journal.figureBook(),
                        windowFrom: journal.today.adding(days: -JournalModel.windowDays), health: []))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.m)
        }
        .ground()
    }
}

/// The chart's controls alone, so the largest text sizes show all of them.
private struct Controls: View {
    let selection: TrendsSelection

    var body: some View {
        ScrollView {
            TrendsControls(selection: selection)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.m)
        }
        .ground()
    }
}
