import Engine
import Kit
import SwiftUI

enum TrendsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("history-trends", seed: .longHistory) { _ in Placed(.history) { Shell() } },
            RenderCase("history-trends-terminal", seed: .longHistory, theme: .terminal, time: 2.3) { _ in
                Placed(.history) { Shell() }
            },
            RenderCase("history-trends-neon", seed: .longHistory, theme: .neon, time: 2.3) { _ in
                Placed(.history) { Shell() }
            },
            RenderCase("history-trends-empty", seed: .firstRun) { _ in Placed(.history) { Shell() } },
            RenderCase("history-views", seed: .longHistory) { _ in TrendsViewsScreen() },
            RenderCase("history-compare", seed: .longHistory) { _ in TrendsCompareScreen() },
            RenderCase("history-when", seed: .longHistory) { _ in TrendsWhenScreen() },
            RenderCase("history-triggers", seed: .longHistory) { _ in TrendsTriggersScreen() },
            RenderCase("history-day", seed: .longHistory) { journal in
                HistoryDayScreen(day: journal.today.adding(days: -1), habitID: nil)
            },
        ]
    }
}
