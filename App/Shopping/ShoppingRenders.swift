import Actions
import Engine
import Kit
import SwiftUI

enum ShoppingRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("shopping", seed: .mealWeek) { _ in ShoppingScreen() },
            RenderCase("shopping-empty", seed: .switchBuild) { _ in ShoppingScreen() },
            RenderCase("shopping-ticked", seed: .mealWeekAlone, prepare: tickOne) { _ in ShoppingScreen() },
            RenderCase("shopping-shops", seed: .mealWeekAlone) { _ in ShopsOnAPage() },
            RenderCase("shopping-shops-household", seed: .mealWeek) { _ in ShopsOnAPage() },
            RenderCase("shop-edit-household", seed: .mealWeek) { _ in ShopFlow(shopID: "preview-shop-0") },
            RenderCase("shop-log", seed: .mealWeekAlone) { _ in ShopFlow(shopID: nil) },
            RenderCase("shop-edit", seed: .mealWeekAlone) { _ in ShopFlow(shopID: "preview-shop-0") },
            RenderCase("shop-receipt-one", seed: .mealWeekAlone) { _ in
                ShopFlow(shopID: nil, total: "38.62", reading: ReceiptReading(choices: [38.62], proposed: 38.62))
            },
            RenderCase("shop-receipt-two", seed: .mealWeekAlone) { _ in
                ShopFlow(shopID: nil, start: .pick, reading: ReceiptReading(choices: [38.62, 41.12]))
            },
        ]
    }

    /// The first line to buy, ticked, and the Undo bar put away.
    @MainActor private static func tickOne(_ journal: JournalModel) async {
        let plan = journal.mealPlan(weekOf: journal.today)
        guard let line = journal.shoppingList.buy.first(where: { !$0.byHand }) else { return }
        await journal.run(
            ShoppingTick.self,
            .init(line: line.id, planId: plan?.id, name: line.name, amount: line.tickAmount, unit: line.tickAmount == nil ? nil : line.measure?.kitchen?.rawValue))
        journal.dismissOffer()
    }
}

/// The week's shops opened, as the Week draws them, on a page of their own for the render.
private struct ShopsOnAPage: View {
    @Environment(\.look) private var look

    var body: some View {
        ShopsLine(open: true)
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.xxxl)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(look.palette.bg.color)
    }
}
