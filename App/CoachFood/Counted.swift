import Actions
import CoachPhone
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

    /// Whether the habit counts something eaten or drunk: its kind says so, its name does where it has none, or the food
    /// log has something it counted.
    func isEaten(_ habitID: String) -> Bool {
        guard let habit = habit(habitID) else { return false }
        switch habit.category == .other ? BackupRestore.guessCategory(habit.name) : habit.category {
        case .alcohol, .caffeine, .food: return true
        default: return meals.contains { $0.meal.items.contains { ($0.counts ?? []).contains { $0.habit == habitID } } }
        }
    }

    /// What a line read on the phone is as food: the last thing of that name its habit counted, or the saved food that
    /// counts to it, as many times over. Nil leaves its figures to Claude: the phone never guesses one.
    func knownFood(_ line: LogLine) -> MealLog.Input? {
        guard let said = line.name, let item = lastFood(said, line.input.habitId) ?? savedFood(said, line.input.habitId) else { return nil }
        let meal = MealLog.Input(
            day: line.day.text, time: timeWords(line.input.at ?? clock()), text: item.name, items: [item]
        ).counted(line.input.quantity)
        // Past what one item may hold, the count is still right alone.
        guard meal.items[0].amount <= 5000, (meal.items[0].nutrients?[Nutrient.kcal.rawValue] ?? 0) <= 8000 else { return nil }
        return meal
    }

    private func lastFood(_ said: String, _ habitID: String) -> MealItemInput? {
        meals.reversed().lazy.flatMap(\.meal.items).first { item in
            guard let counts = item.counts, counts.count == 1, counts[0].habit == habitID, counts[0].amount > 0 else { return false }
            return !item.nutrients.values.isEmpty && FoodMatcher.same(item.name, said)
        }.map { MealItemInput($0) }
    }

    private func savedFood(_ said: String, _ habitID: String) -> MealItemInput? {
        guard let food = coachState.foods.first(where: { FoodMatcher.same($0.name, said) }), !food.weightless,
            let counts = food.counts, counts.habits.count == 1, counts.habits[0].habit == habitID, counts.habits[0].amount > 0
        else { return nil }
        let figures = food.per100.scaled(counts.size / 100).values
        return MealItemInput(
            name: food.name, amount: counts.size, unit: food.unit.rawValue, est: food.source == .estimate,
            nutrients: Dictionary(uniqueKeysWithValues: figures.map { ($0.key.rawValue, $0.value) }), food: true,
            counts: [MealCountInput(habitId: habitID, quantity: counts.habits[0].amount)])
    }

    /// "Booze, 1 drink", for each habit `items` count to.
    func countWords(_ items: [MealItemInput]) -> String? {
        let said = items.flatMap { $0.counts ?? [] }.compactMap { count in
            habit(count.habitId).map { "\($0.name), \(amountWords(count.quantity, of: $0))" }
        }
        return said.isEmpty ? nil : said.joined(separator: " · ")
    }
}

extension JournalModel {
    /// Items the coach named by a saved food, with that food's figures for the amount: it is told to give none. `saving` are
    /// the foods the same reply asks to save, which are not kept until their tap.
    func filled(_ items: [MealItemInput], saving: [FoodSave.Input]) -> [MealItemInput] {
        items.map { item in
            guard item.nutrients?.isEmpty != false else { return item }
            func times(_ unit: String, _ serving: Double?, _ pack: Double?) -> Double? {
                switch item.unit {
                case unit: item.amount
                case "serving": serving.map { $0 * item.amount }
                case "pack": pack.map { $0 * item.amount }
                default: nil
                }
            }
            var next = item
            if let f = saving.first(where: { FoodMatcher.same($0.name, item.name) }), f.figures.basis > 0,
                let amount = times(f.figures.unit, f.serving, f.pack)
            {
                next.nutrients = f.figures.nutrients.mapValues { Nutrients.figure($0 * amount / f.figures.basis) }
                (next.name, next.est) = (f.name, f.source == "estimate")
            } else if let f = coachState.foods.last(where: { FoodMatcher.same($0.name, item.name) }), !f.weightless,
                let amount = times(f.unit.rawValue, f.serving, f.pack)
            {
                next.nutrients = Dictionary(uniqueKeysWithValues: f.per100.scaled(amount / 100).values.map { ($0.key.rawValue, $0.value) })
                (next.name, next.est) = (f.name, f.source == .estimate)
            } else {
                return item
            }
            next.food = true
            return next
        }
    }
}
