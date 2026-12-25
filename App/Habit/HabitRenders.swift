import Actions
import Store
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
            RenderCase("habit-health", prepare: { await health($0) }) { journal in HabitEditFlow(habitID: id("Coffee", journal)) },
            RenderCase("habit-health-neon", theme: .neon, prepare: { await health($0) }) { journal in
                HabitEditFlow(habitID: id("Coffee", journal))
            },
            RenderCase("habit-health-terminal", theme: .terminal, prepare: { await health($0) }) { journal in
                HabitEditFlow(habitID: id("Coffee", journal))
            },
            RenderCase("habit-health-refused", prepare: { await health($0, .refused) }) { journal in
                HabitEditFlow(habitID: id("Coffee", journal), refused: true)
            },
            RenderCase("habit-health-refused-terminal", theme: .terminal, prepare: { await health($0, .refused) }) { journal in
                HabitEditFlow(habitID: id("Coffee", journal), refused: true)
            },
            RenderCase("habit-health-takeout", prepare: { await health($0) }) { journal in
                HabitEditFlow(habitID: id("Coffee", journal), step: .takeOut)
            },
            RenderCase("habit-health-takeout-neon", theme: .neon, prepare: { await health($0) }) { journal in
                HabitEditFlow(habitID: id("Coffee", journal), step: .takeOut)
            },
            RenderCase("habit-health-takeout-terminal", theme: .terminal, prepare: { await health($0) }) { journal in
                HabitEditFlow(habitID: id("Coffee", journal), step: .takeOut)
            },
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

    /// Coffee with a strength, switched to write to a Health that answers `answer`.
    @MainActor private static func health(_ journal: JournalModel, _ answer: HealthWritePermission = .allowed) async {
        let coffee = id("Coffee", journal)
        var input = HabitEdit.Input(habitId: coffee)
        input.strength = .set(StrengthInput(unit: "mg", caffeineMg: 95))
        await journal.run(HabitEdit.self, input, confirmed: true)
        journal.dismissOffer()
        let health = HabitHealth(journal: journal, writer: PreviewHealthWriter(answer), defaults: nil)
        journal.habitHealth = health
        for _ in 0..<100 where journal.habit(coffee)?.strength == nil { try? await Task.sleep(for: .milliseconds(10)) }
        if answer == .allowed, let habit = journal.habit(coffee) { _ = await health.turnOn(habit) }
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
