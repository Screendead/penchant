import Engine
import Kit
import Store
import SwiftUI

/// Food › Kitchen: what to use first, then each place's items; each opens its form.
struct KitchenScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Food", back: { navigator.back() }) {
            let kitchen = journal.kitchen
            Text("Kitchen").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            if kitchen.isEmpty {
                Text("Nothing in it yet.").type(TypeScale.bodyL, .muted).padding(.top, Space.l)
            }
            ForEach([KitchenPlace.fridge, .freezer, .cupboard], id: \.self) { place in
                let items = kitchen.filter { $0.item.place == place }
                if !items.isEmpty {
                    Text(KitchenWords.place(place)).type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.top, Space.xl)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(items) { entry in
                            LinkRow(entry.item.name, value: KitchenWords.amount(entry.item, journal)) {
                                navigator.start(.kitchenItem(id: entry.id))
                            }
                        }
                    }
                }
            }
            LinkRow("Add an item") { navigator.start(.kitchenItem(id: nil)) }.padding(.top, Space.xxl)
        }
    }
}

enum KitchenWords {
    static func place(_ place: KitchenPlace) -> String {
        switch place {
        case .fridge: "Fridge"
        case .freezer: "Freezer"
        case .cupboard: "Cupboard"
        }
    }

    /// "200 g", "2", or nothing for an item with no amount.
    @MainActor static func amount(_ item: KitchenItem, _ journal: JournalModel) -> String? {
        guard let amount = item.amount, let unit = item.unit else { return nil }
        return unit == .item ? journal.number(amount) : "\(journal.number(amount)) \(unit.rawValue)"
    }
}

/// A kitchen item by hand: its name, where it is, how much, a use-by. `itemID` nil adds one.
struct KitchenItemFlow: View {
    let itemID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var name = ""

    var body: some View {
        FlowPage(
            itemID == nil ? "What is it?" : "Change it", page: 0, of: 3,
            leave: FlowAction("Close") { navigator.endFlow() }, primary: FlowAction("Next", enabled: false) {}
        ) {
            KitField("Oat milk", text: $name)
        }
        .onAppear { name = journal.kitchen.first { $0.id == itemID }?.item.name ?? "" }
    }
}
