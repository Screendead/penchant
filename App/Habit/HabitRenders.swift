import SwiftUI

enum HabitRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("habit") { journal in
                Route.habit(id: journal.habits.first { $0.name == "Wine" }?.id ?? "").page
            },
            RenderCase("habit-new") { _ in FlowRoute.habitNew.page },
            RenderCase("habit-edit") { journal in FlowRoute.habitEdit(id: journal.habits.first?.id ?? "").page },
            RenderCase("habit-line") { journal in FlowRoute.habitLine(id: journal.habits.first?.id ?? "").page },
        ]
    }
}
