import Actions
import Kit
import Store
import SwiftUI

enum KitchenRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("kitchen", seed: .mealWeek) { _ in KitchenScreen() },
            RenderCase("kitchen-use-first", seed: .mealWeekAlone, prepare: dropThePlan) { _ in KitchenScreen() },
            RenderCase("kitchen-empty", seed: .switchBuild) { _ in KitchenScreen() },
            RenderCase("kitchen-item", seed: .mealWeek) { _ in KitchenItemFlow(itemID: "preview-item-1") },
            RenderCase("kitchen-add-name", seed: .mealWeek) { _ in
                KitchenItemFlow(itemID: nil, draft: ("Greek yoghurt", nil, nil, ""))
            },
            RenderCase("kitchen-add-place", seed: .mealWeek) { _ in
                KitchenItemFlow(itemID: nil, start: .place, draft: ("Greek yoghurt", .fridge, nil, ""))
            },
            RenderCase("kitchen-add-amount", seed: .mealWeek) { _ in
                KitchenItemFlow(itemID: nil, start: .amount, draft: ("Greek yoghurt", .fridge, .g, "500"))
            },
            RenderCase("kitchen-item-use", seed: .mealWeek) { _ in KitchenItemFlow(itemID: "preview-item-2", start: .use) },
            RenderCase("kitchen-household-offline", seed: .mealWeek, prepare: offline) { _ in
                ZStack(alignment: .bottom) {
                    KitchenItemFlow(itemID: nil, start: .amount, draft: ("Greek yoghurt", .fridge, .g, "500"))
                    UndoSlot().padding(.bottom, Space.xxxl * 3)
                }
            },
        ]
    }

    /// No plan this week, so use-first heads the page.
    @MainActor static func dropThePlan(_ journal: JournalModel) async {
        guard let shelves = try? await journal.runner.journal.foodShelves() as? MemoryFoodShelves else { return }
        let plans = await shelves.read(.mealPlans)
        try? await shelves.apply(plans.map { .delete(.mealPlans, id: $0.id, basedOn: $0.rev) }, action: "preview")
        try? await Task.sleep(for: .milliseconds(100))
    }

    /// The household's shelves out of reach: adding is refused and the bar says why.
    @MainActor static func offline(_ journal: JournalModel) async {
        guard let shelves = try? await journal.runner.journal.foodShelves() as? MemoryFoodShelves else { return }
        await shelves.setReached(false)
        let item = KitchenRules.ItemInput(name: "Greek yoghurt", place: .fridge, amount: 500, unit: .g)
        await journal.run(KitchenAdd.self, .init(items: [item]))
    }
}
