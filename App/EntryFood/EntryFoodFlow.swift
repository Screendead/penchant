import Actions
import Kit
import Store
import SwiftUI

/// The food an entry was: chosen from what is saved, or for one that has food, how much of it, another, what it counts as, or
/// none.
struct EntryFoodFlow: View {
    enum Step: Hashable {
        case change, pick, amount
        /// Said in words or read off a label.
        case type
        case counts(food: String)
    }

    let entryID: String
    private let changes: Bool
    @State private var step: Step
    @State private var search = ""
    @State private var amount: Double = 0
    @State private var saving = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(entryID: String) {
        self.entryID = entryID
        changes = false
        _step = State(initialValue: .pick)
    }

    init(changing entryID: String) {
        self.entryID = entryID
        changes = true
        _step = State(initialValue: .change)
    }

    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }
    private var held: EntryItem? { journal.entryItem(entryID) }
    private var back: (() -> Void)? { changes ? { step = .change } : nil }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .change: changePage
            case .pick: pickPage
            case .amount: amountPage
            case .type: MealFlow(forEntry: entryID)
            case .counts(let food):
                FoodCountsFlow(food: food, mealID: held?.mealID, tapped: journal.entry(entryID)?.viceID, back: back) { navigator.endFlow() }
            }
        }
    }

    @ViewBuilder private var changePage: some View {
        if let held {
            let item = held.item, food = item.saved ? journal.coachState.food(named: item.name) : nil
            FlowPage(
                journal.title(item), lead: journal.figures([item]), leave: leave,
                secondary: FlowAction("Take the food off", enabled: !saving, ink: .danger) { Task { await set(nil) } }
            ) {
                RowCard {
                    LinkRow("How much", value: journal.size(item)) {
                        amount = item.amount
                        step = .amount
                    }
                    LinkRow("Another food") { step = .pick }
                    if let food, !food.weightless {
                        let counts = journal.countedWords((item.counts ?? []).map { .init(habit: $0.habit, amount: $0.amount) })
                        LinkRow("What it counts as", value: counts.isEmpty ? "None of your habits" : counts) { step = .counts(food: food.name) }
                    }
                }
            }
        } else {
            FlowPage("That entry has no food now.", leave: leave, primary: FlowAction("Add food") { step = .pick })
        }
    }

    private var pickPage: some View {
        let choices = journal.savedChoices(picked: held?.item.name) { a in Task { await set(a) } }
        return FlowPage(
            changes ? "Another food" : "What was it?", back: back, leave: leave,
            secondary: changes ? nil : FlowAction("Something else") { step = .type }
        ) {
            VStack(spacing: Space.l) {
                if choices.count > 8 { KitField("Search your foods", text: $search) }
                FoodRows(choices: choices, search: search).disabled(saving)
            }
        }
        .onAppear { if choices.isEmpty, !changes { step = .type } }
    }

    @ViewBuilder private var amountPage: some View {
        if let item = held?.item {
            let weighed = item.unit == .g || item.unit == .ml
            FlowPage(
                item.name, back: back, leave: leave,
                primary: FlowAction("Save", enabled: !saving && amount > 0 && amount != item.amount) { Task { await resize() } }
            ) {
                AmountStepper(
                    value: $amount, unit: weighed || amount == 1 ? item.unit.rawValue : item.unit.rawValue + "s",
                    in: weighed ? 1...max(2000, item.amount) : 0.25...max(20, item.amount), step: weighed ? 5 : 0.25, text: { journal.number($0) })
            }
        }
    }

    private func set(_ a: FoodAmount?) async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        let receipt = await journal.run(EntryFood.self, .init(entryId: entryID, food: a?.food.name, amount: a?.amount, unit: a?.unit))
        guard receipt?.outcome == .applied else { return }
        // Asked once, the first time it goes with anything.
        if let a, !changes, FoodCounting.unasked(a.food) { step = .counts(food: a.food.name) } else { navigator.endFlow() }
    }

    private func resize() async {
        guard let held, let meal = journal.meals.first(where: { $0.id == held.mealID })?.meal, meal.items.indices.contains(held.index) else { return }
        saving = true
        defer { saving = false }
        var items = meal.items.map(MealItemInput.init)
        let by = amount / items[held.index].amount
        items[held.index].amount = amount
        items[held.index].nutrients = items[held.index].nutrients?.mapValues { Nutrients.figure($0 * by) }
        if await journal.run(MealFix.self, .init(mealId: held.mealID, items: items), confirmed: true)?.outcome == .applied { navigator.endFlow() }
    }
}
