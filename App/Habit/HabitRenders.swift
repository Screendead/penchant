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
        ] + strengths
    }

    @MainActor private static var strengths: [RenderCase] {
        [
            RenderCase("strength-coffee") { journal in strength("Coffee", journal) },
            RenderCase("strength-coffee-neon", theme: .neon) { journal in strength("Coffee", journal) },
            RenderCase("strength-coffee-terminal", theme: .terminal) { journal in strength("Coffee", journal) },
            RenderCase("strength-wine") { journal in strength("Wine", journal) },
            RenderCase("strength-wine-set", prepare: rioja) { journal in strength("Wine", journal) },
            RenderCase("strength-wine-set-neon", theme: .neon, prepare: rioja) { journal in strength("Wine", journal) },
            RenderCase("strength-wine-set-terminal", theme: .terminal, prepare: rioja) { journal in strength("Wine", journal) },
            // As the older app left it, in standard drinks and a size not in the row.
            RenderCase(
                "strength-standard",
                prepare: {
                    await set(StrengthInput(unit: "standardDrink", servingMl: 200, abv: 12.5, drinkGrams: 14), on: "Wine", $0)
                }
            ) { journal in strength("Wine", journal) },
            RenderCase("strength-ask") { journal in strength("Vape", journal) },
            RenderCase("strength-ask-neon", theme: .neon) { journal in strength("Vape", journal) },
            RenderCase("strength-ask-terminal", theme: .terminal) { journal in strength("Vape", journal) },
            RenderCase("strength-size") { journal in
                StrengthFlow(
                    target: .habitStrength(habitID: id("Wine", journal)), name: "Wine", one: "glass", set: nil, step: .size,
                    back: {}, done: { _ in })
            },
            RenderCase("strength-new") { _ in
                StrengthFlow(target: .habitStrength(habitID: nil), name: "Drinks", one: "drink", set: nil, back: {}, done: { _ in })
            },
            RenderCase("strength-entry", prepare: rioja) { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day, start: .strength)
            },
            RenderCase("strength-entry-own", prepare: rioja) { journal in
                LogHabitFlow(
                    habitID: id("Wine", journal), day: journal.day, start: .strength,
                    read: LabelResult(fields: LabelFields(abv: 14.5, name: "Barolo")))
            },
            RenderCase("strength-entry-coffee", seed: .longHistory) { journal in
                LogHabitFlow(habitID: id("Coffee", journal), day: journal.day, start: .strength)
            },
            RenderCase("strength-entry-row", prepare: rioja) { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day)
            },
        ]
    }

    @MainActor private static func strength(_ name: String, _ journal: JournalModel) -> some View {
        HabitEditFlow(habitID: id(name, journal), step: .strength)
    }

    @MainActor private static func rioja(_ journal: JournalModel) async {
        await set(StrengthInput(unit: "ukUnit", servingMl: 175, abv: 13.5), on: "Wine", journal)
    }

    @MainActor private static func set(_ strength: StrengthInput, on name: String, _ journal: JournalModel) async {
        var input = HabitEdit.Input(habitId: id(name, journal))
        input.strength = .set(strength)
        await journal.run(HabitEdit.self, input, confirmed: true)
        journal.dismissOffer()
        for _ in 0..<100 where journal.habits.first(where: { $0.name == name })?.strength == nil {
            try? await Task.sleep(for: .milliseconds(10))
        }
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
