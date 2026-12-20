import Actions
import SwiftUI

enum HabitRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("habit-wine") { journal in HabitScreen(habitID: id("Wine", journal)) },
            RenderCase("habit-coffee") { journal in HabitScreen(habitID: id("Coffee", journal)) },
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
            RenderCase("habit-history", seed: .longHistory) { journal in HabitScreen(habitID: id("Wine", journal)) },
            RenderCase("habit-entries", seed: .longHistory) { journal in HabitEntriesScreen(habitID: id("Wine", journal)) },
            RenderCase("habit-new") { _ in HabitEditFlow(habitID: nil) },
            RenderCase("habit-new-unit") { _ in HabitEditFlow(habitID: nil, page: 1) },
            RenderCase("habit-edit") { journal in HabitEditFlow(habitID: id("Wine", journal)) },
            RenderCase("habit-edit-unit") { journal in HabitEditFlow(habitID: id("Wine", journal), page: 1) },
            RenderCase("habit-line") { journal in HabitLineFlow(habitID: id("Wine", journal)) },
            RenderCase("habit-line-amount") { journal in HabitLineFlow(habitID: id("Wine", journal), page: 1) },
        ]
    }

    @MainActor private static func id(_ name: String, _ journal: JournalModel) -> String {
        journal.habits.first { $0.name == name }?.id ?? ""
    }
}
