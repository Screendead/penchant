import Actions
import SwiftUI

enum LogRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("log") { journal in LogChooser(day: journal.day) },
            // Food in the bar: A meal on the first page.
            RenderCase("log-food", seed: .switchBuild) { journal in LogChooser(day: journal.day) },
            RenderCase("log-more", prepare: { journal in
                for name in ["Beer", "Gum", "Cigarettes", "Chocolate"] {
                    await journal.run(HabitCreate.self, .init(name: name), confirmed: true)
                }
                journal.dismissOffer()
                try? await Task.sleep(for: .milliseconds(200))
            }) { journal in LogChooser(day: journal.day, more: true) },
            RenderCase("log-habit-wine") { journal in LogHabitFlow(habitID: id("Wine", journal), day: journal.day) },
            RenderCase("log-habit-coffee") { journal in LogHabitFlow(habitID: id("Coffee", journal), day: journal.day) },
            RenderCase("log-habit-time") { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day, start: .time)
            },
            RenderCase("log-habit-yesterday", prepare: { journal in journal.day = journal.today.adding(days: -1) }) {
                journal in LogHabitFlow(habitID: id("Wine", journal), day: journal.day)
            },
            RenderCase("log-what-was-going-on", prepare: alcoholWine) { journal in
                WhatWasGoingOn(entryID: lastWine(journal), back: {}, done: {})
            },
            RenderCase("log-what-was-going-on-typed", prepare: alcoholWine) { journal in
                WhatWasGoingOn(entryID: lastWine(journal), typing: true, done: {})
            },
            RenderCase("entry-edit") { journal in EntryEditFlow(entryID: journal.entries.last?.id ?? "") },
        ]
    }

    @MainActor private static func id(_ name: String, _ journal: JournalModel) -> String {
        journal.habits.first { $0.name == name }?.id ?? ""
    }

    @MainActor private static func lastWine(_ journal: JournalModel) -> String {
        journal.entries.last { $0.viceID == id("Wine", journal) }?.id ?? ""
    }

    /// The seed's habits carry no category; Wine as alcohol shows its usual answers, as the prototype does.
    @MainActor private static func alcoholWine(_ journal: JournalModel) async {
        var input = HabitEdit.Input(habitId: id("Wine", journal))
        input.category = "alcohol"
        await journal.run(HabitEdit.self, input, confirmed: true)
        journal.dismissOffer()
        try? await Task.sleep(for: .milliseconds(200))
    }
}
