import Actions
import SwiftUI

enum HabitRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("habit-wine") { journal in HabitScreen(habitID: id("Wine", journal)) },
            RenderCase("habit-coffee") { journal in HabitScreen(habitID: id("Coffee", journal)) },
            RenderCase("habit-wine-neon", theme: .neon) { journal in HabitScreen(habitID: id("Wine", journal)) },
            RenderCase("habit-wine-terminal", theme: .terminal) { journal in HabitScreen(habitID: id("Wine", journal)) },
            RenderCase("habit-vape") { journal in HabitScreen(habitID: id("Vape", journal)) },
            RenderCase(
                "habit-lined",
                prepare: { journal in
                    await journal.run(
                        HabitSetLine.self, .init(habitId: id("Coffee", journal), amount: 3, period: "day"),
                        confirmed: true)
                    journal.dismissOffer()
                }
            ) { journal in HabitScreen(habitID: id("Coffee", journal)) },
            RenderCase("habit-history", seed: .longHistory, prepare: urges) { journal in HabitScreen(habitID: id("Wine", journal)) },
            RenderCase("habit-entries", seed: .longHistory) { journal in HabitEntriesScreen(habitID: id("Wine", journal)) },
            RenderCase("habit-entry-old", seed: .longHistory, prepare: findOldEntry) { _ in EntryEditFlow(entryID: oldEntryID) },
            RenderCase("habit-new") { _ in HabitEditFlow(habitID: nil) },
            RenderCase("habit-new-unit") { _ in HabitEditFlow(habitID: nil, step: .unit) },
            RenderCase("habit-edit") { journal in HabitEditFlow(habitID: id("Wine", journal)) },
            RenderCase("habit-edit-unit") { journal in HabitEditFlow(habitID: id("Wine", journal), step: .unit) },
            RenderCase("habit-line") { journal in HabitLineFlow(habitID: id("Wine", journal)) },
            RenderCase("habit-line-amount") { journal in HabitLineFlow(habitID: id("Wine", journal), page: 1) },
        ]
    }

    /// Three Wine urges today, two of them passed.
    @MainActor private static func urges(_ journal: JournalModel) async {
        let wine = id("Wine", journal)
        var ids: [String] = []
        for level in [4, 3, 2] as [Int64] {
            let receipt = await journal.run(UrgeLog.self, .init(habitId: wine, level: level), confirmed: true)
            if let ref = receipt?.refs.first { ids.append(ref.id) }
        }
        for urge in ids.prefix(2) {
            await journal.run(UrgeResolve.self, .init(urgeId: urge, outcome: .passed), confirmed: true)
        }
        journal.dismissOffer()
    }

    @MainActor private static var oldEntryID = ""

    /// The oldest Wine entry, from before the live window.
    @MainActor private static func findOldEntry(_ journal: JournalModel) async {
        let page = await journal.habitEntries(habitID: id("Wine", journal), through: nil, limit: 1000)
        oldEntryID = page.rows.last?.id ?? ""
    }

    @MainActor private static func id(_ name: String, _ journal: JournalModel) -> String {
        journal.habits.first { $0.name == name }?.id ?? ""
    }
}
