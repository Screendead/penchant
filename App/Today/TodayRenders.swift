import Actions
import Kit
import Store
import SwiftUI

enum TodayRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("today") { _ in RootView() },
            RenderCase("today-neon", theme: .neon) { _ in RootView() },
            RenderCase("today-terminal", theme: .terminal) { _ in RootView() },
            RenderCase("today-empty", seed: .emptyDay) { _ in RootView() },
            RenderCase("today-logged", prepare: { journal in
                if let coffee = journal.activeHabits.first { await journal.logOne(coffee) }
            }) { _ in RootView() },
            RenderCase("today-logged-neon", theme: .neon, prepare: { journal in
                if let coffee = journal.activeHabits.first { await journal.logOne(coffee) }
            }) { _ in RootView() },
            RenderCase("today-earlier", prepare: { journal in
                journal.day = journal.today.adding(days: -1)
            }) { _ in RootView() },
            // A mood on the rim.
            RenderCase("today-full", seed: .fullDay) { _ in RootView() },
            RenderCase("today-months") { _ in TodayScreen(picking: true) },
            RenderCase("today-months-terminal", theme: .terminal) { _ in TodayScreen(picking: true) },
            RenderCase("today-no-habits", seed: .firstRun) { _ in RootView() },
            RenderCase("today-one-habit", prepare: { await keep(1, $0) }) { _ in RootView() },
            RenderCase("today-needs", seed: .needsDue) { _ in RootView() },
            RenderCase("today-six", prepare: { await keep(6, $0) }) { _ in RootView() },
            RenderCase("today-six-needs", seed: .needsDue, prepare: { await keep(6, $0) }) { _ in RootView() },
            RenderCase("today-six-needs-neon", seed: .needsDue, theme: .neon, prepare: { await keep(6, $0) }) { _ in RootView() },
            RenderCase("today-six-needs-terminal", seed: .needsDue, theme: .terminal, prepare: { await keep(6, $0) }) { _ in
                RootView()
            },
            RenderCase("today-six-needs-promax", seed: .needsDue, size: RenderCase.proMax, prepare: { await keep(6, $0) }) { _ in
                RootView()
            },
            RenderCase("today-six-areas-promax", seed: .switchBuild, size: RenderCase.proMax, prepare: { await keep(6, $0) }) { _ in
                RootView()
            },
            RenderCase("today-nine", prepare: { await keep(9, $0) }) { _ in RootView() },
            RenderCase("today-areas", seed: .switchBuild) { _ in RootView() },
            RenderCase("today-areas-neon", seed: .switchBuild, theme: .neon) { _ in RootView() },
            RenderCase("today-areas-terminal", seed: .switchBuild, theme: .terminal) { _ in RootView() },
            RenderCase("today-areas-end", seed: .switchBuild) { _ in RootView().environment(\.todayScrolledToEnd, true) },
        ]
    }

    /// Leaves `count` habits on the journal, some logged today, a long name among them.
    @MainActor static func keep(_ count: Int, _ journal: JournalModel) async {
        for habit in journal.activeHabits.dropFirst(count) {
            await journal.run(HabitArchive.self, HabitRef(habitId: habit.id), confirmed: true)
        }
        let more = [
            ("Doomscrolling", "minute"), ("Cigarettes after dinner", "item"), ("Energy drinks", "drink"), ("Beer", "drink"),
            ("Chocolate", "item"), ("Late nights", "time"),
        ]
        for (name, unit) in more.prefix(max(0, count - 3)) {
            await journal.run(HabitCreate.self, .init(name: name, unit: unit), confirmed: true)
        }
        try? await Task.sleep(for: .milliseconds(200))
        for (name, amount) in [("Doomscrolling", 45.0), ("Energy drinks", 1.5)] {
            guard let id = journal.habits.first(where: { $0.name == name })?.id else { continue }
            await journal.run(
                EntryLog.self, .init(habitId: id, quantity: amount, at: journal.clock().addingTimeInterval(-amount * 180)), confirmed: true)
        }
        try? await Task.sleep(for: .milliseconds(200))
        journal.dismissOffer()
    }
}
