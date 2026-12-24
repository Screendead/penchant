import Actions
import Engine
import Foundation
import Store

// A drink that is food and a habit's entry is one event (`OneEvent`): one row wherever it shows, by its own name, with how
// much of it there was and what it counted as.

extension MealLog.Input {
    /// The one thing this meal is, when a habit counts it.
    var counted: (item: MealItemInput, count: MealCountInput)? {
        guard items.count == 1, let count = items[0].counts?.first else { return nil }
        return (items[0], count)
    }

    /// The same thing `quantity` times over: more of it is more food.
    func counted(_ quantity: Double) -> MealLog.Input {
        guard let (item, count) = counted, count.quantity > 0 else { return self }
        let k = quantity / count.quantity
        let times = { (v: Double) in (v * k * 100).rounded() / 100 }
        var next = self
        next.items[0].amount = times(item.amount)
        next.items[0].nutrients = item.nutrients?.mapValues(times)
        next.items[0].counts = item.counts?.map { MealCountInput(habitId: $0.habitId, quantity: times($0.quantity), tags: $0.tags, note: $0.note) }
        return next
    }

    init(_ meal: Meal) {
        self.init(day: meal.day, time: meal.time, text: meal.text, items: meal.items.map(MealItemInput.init))
    }
}

extension MealItem {
    /// Whether a habit's entry stands for it.
    var isCounted: Bool { !(counts ?? []).isEmpty }
}

extension JournalModel {
    /// What an entry was, when it is food too.
    func food(of entryID: String) -> (mealID: String, item: MealItem)? {
        for (id, meal) in meals {
            if let item = meal.items.first(where: { ($0.counts ?? []).contains { $0.entry == entryID } }) { return (id, item) }
        }
        return nil
    }

    /// "Booze, 1 drink", for each habit `items` count to.
    func countWords(_ items: [MealItemInput]) -> String? {
        let said = items.flatMap { $0.counts ?? [] }.compactMap { count in
            habit(count.habitId).map { "\($0.name), \(amountWords(count.quantity, of: $0))" }
        }
        return said.isEmpty ? nil : said.joined(separator: " · ")
    }
}
