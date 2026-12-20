import Engine
import Kit
import Store
import SwiftUI

enum TrendsRenders {
    @MainActor static var cases: [RenderCase] {
        let wine = { (journal: JournalModel) in TrendsSelection(habit: id("Wine", journal)) }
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
            RenderCase("history-views", seed: .longHistory) { journal in Choosing(wine(journal)) { TrendsViewsScreen() } },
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
