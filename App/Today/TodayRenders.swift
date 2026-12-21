import Store
import SwiftUI

enum TodayRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("today") { _ in RootView() },
            RenderCase("today-empty", seed: .emptyDay) { _ in RootView() },
            RenderCase("today-logged", prepare: { journal in
                if let coffee = journal.activeHabits.first { await journal.logOne(coffee) }
            }) { _ in RootView() },
            RenderCase("today-earlier", prepare: { journal in
                journal.day = journal.today.adding(days: -1)
            }) { _ in RootView() },
            RenderCase("today-no-habits", seed: .firstRun) { _ in RootView() },
            RenderCase("today-needs", seed: .needsDue) { _ in RootView() },
            RenderCase("today-areas", seed: .switchBuild) { _ in RootView() },
            RenderCase("today-areas-end", seed: .switchBuild) { _ in RootView().environment(\.todayScrolledToEnd, true) },
            RenderCase("today-end") { _ in RootView().environment(\.todayScrolledToEnd, true) },
        ]
    }
}
