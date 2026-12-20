import Engine
import Kit
import Store
import SwiftUI

/// Food › Shopping: what the week still needs, lines added by hand, a tick each.
struct ShoppingScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Week", back: { navigator.back() }) {
            let list = journal.shoppingList
            let byHand = journal.shoppingExtras?.lines ?? []
            Text("Shopping").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            if list.buy.isEmpty && byHand.isEmpty {
                Text("Nothing to buy.").type(TypeScale.bodyL, .muted).padding(.top, Space.l)
            }
            VStack(spacing: ChoiceRow.gap) {
                ForEach(list.buy) { line in ChoiceRow(line.name, selected: line.ticked) {} }
                ForEach(byHand) { line in ChoiceRow(line.name, selected: line.tickedAtMs != nil) {} }
            }
            .padding(.top, Space.xl)
            LinkRow("Add a line") {}.padding(.top, Space.xxl)
        }
    }
}

/// The week's shops as one line: how many, and their total so far. Drawn on the Week.
struct ShopsLine: View {
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let shops = journal.shops
        let currency = SpendFigures.currency(shops, fallback: journal.locale.currency?.identifier ?? "GBP")
        if let week = SpendFigures(zone: journal.timeZone).weeks(shops, today: journal.today, currency: currency, weeks: 1).last, week.shops > 0 {
            Text("Shops this week: \(week.shops), \(week.total.formatted(.currency(code: currency).locale(journal.locale))) so far")
                .type(TypeScale.body, .muted)
        }
    }
}

/// "Log a shop": one page for a total, typed or read from a receipt. `shopID` edits one.
struct ShopFlow: View {
    let shopID: String?
    @Environment(Navigator.self) private var navigator
    @State private var total = ""

    var body: some View {
        FlowPage(
            "How much was the shop?", leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Save", enabled: false) {}, secondary: FlowAction("Read a receipt") {}
        ) {
            KitField("0.00", text: $total)
        }
    }
}
