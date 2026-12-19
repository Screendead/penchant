import SwiftUI

/// One screen as the render run draws it: a seeded journal, a held session phase and the view.
struct RenderCase {
    let name: String
    let seed: PreviewJournal.Seed
    let phase: AppModel.Phase
    let view: @MainActor (JournalModel) -> AnyView

    init<V: View>(
        _ name: String, seed: PreviewJournal.Seed = .threeHabits, phase: AppModel.Phase = .ready,
        @ViewBuilder view: @escaping @MainActor (JournalModel) -> V
    ) {
        self.name = name
        self.seed = seed
        self.phase = phase
        self.view = { AnyView(view($0)) }
    }
}

/// Every screen the render run draws. Each piece lists its own in its own `*Renders.swift`.
enum RenderCatalog {
    @MainActor static var all: [RenderCase] {
        SignInRenders.cases + FirstRunRenders.cases + DialRenders.cases + TodayRenders.cases + LogRenders.cases
            + HabitRenders.cases
    }
}
