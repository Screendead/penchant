import Actions
import Kit
import SwiftUI

enum LogRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("log") { journal in LogChooser(day: journal.day) },
            RenderCase("log-neon", theme: .neon) { journal in LogChooser(day: journal.day) },
            RenderCase("log-terminal", theme: .terminal) { journal in LogChooser(day: journal.day) },
            RenderCase("log-nine", prepare: { await TodayRenders.keep(9, $0) }) { journal in LogChooser(day: journal.day) },
            RenderCase("log-habit-wine-neon", theme: .neon) { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day)
            },
            RenderCase("log-habit-wine-terminal", theme: .terminal) { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day)
            },
            RenderCase("log-habit-time-neon", theme: .neon) { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day, start: .time)
            },
            RenderCase("log-habit-time-terminal", theme: .terminal) { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day, start: .time)
            },
            RenderCase("log-habit-day") { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day, start: .day)
            },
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
            RenderCase("entry-edit") { journal in EntryEditFlow(entryID: journal.entries.last?.id ?? "") },
        ] + goingOn
    }

    /// "What was going on?", a page at a time: as it opens, read into tags with one on its way, the question, the urge.
    @MainActor private static var goingOn: [RenderCase] {
        let tags = [
            CheckedTag(path: "work/long-day", quote: "Long day at work"), CheckedTag(path: "body/hungry", quote: "skipped lunch"),
        ]
        let question = CheckedQuestion(question: "Switch off from what?", quote: "switch off")
        let steps: [(String, NotePages.Step, @MainActor () -> NoteReader)] = [
            ("", .note, { NoteReader() }),
            ("-by-hand", .tags, { NoteReader() }),
            ("-read", .tags, { NoteReader(note: NoteTagsRenders.note, tags: tags, question: question, lit: tags[1]) }),
            ("-area", .area("social"), { NoteReader() }),
            ("-question", .question, { NoteReader(note: NoteTagsRenders.note, tags: tags, question: question) }),
            ("-urge", .urge, { NoteReader() }),
        ]
        return [Theme.paper, .neon, .terminal].flatMap { theme in
            steps.map { name, step, reader in
                RenderCase("going-on\(name)" + (theme.id == "paper" ? "" : "-\(theme.id)"), theme: theme, prepare: alcoholWine) { journal in
                    WhatWasGoingOn(entryID: lastWine(journal), start: step, reader: reader(), done: {})
                }
            }
        }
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
        // The words the readings are of, or the page would read them again.
        await journal.run(EntrySetContext.self, .init(entryId: lastWine(journal), note: NoteTagsRenders.note))
        journal.dismissOffer()
        try? await Task.sleep(for: .milliseconds(200))
    }
}
