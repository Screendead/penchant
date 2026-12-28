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
        entryItem(entryID).map { ($0.mealID, $0.item) }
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

    var savedFoods: SavedFoods { SavedFoods(coachState.foods) }

    /// What a line read on the phone is as food: the saved food it names, else the habit's usual, else the last thing of that
    /// name its habit counted, as many times over. Nil leaves its figures to Claude: the phone never guesses one.
    func knownFood(_ line: LogLine) -> MealLog.Input? {
        guard let said = line.name, let item = savedFood(said, line.input.habitId) ?? usual(said, line.input.habitId) ?? lastFood(said, line.input.habitId)
        else { return nil }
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

    /// One of a saved food, counted once to the habit unless it says how much of it counts.
    private func savedFood(_ said: String, _ habitID: String) -> MealItemInput? {
        savedFoods.named(said).flatMap { one($0, habitID) }
    }

    private func one(_ food: CoachState.Food, _ habitID: String) -> MealItemInput? {
        let counted = food.counts.flatMap { c in c.habits.count == 1 && c.habits[0].habit == habitID && c.habits[0].amount > 0 ? c : nil }
        guard food.counts == nil || counted != nil, let size = counted?.size ?? SavedFoods.one(food) else { return nil }
        var item = SavedFoods.item(food, amount: size)
        if food.counts == nil { item.counts = [MealCountInput(habitId: habitID, quantity: 1)] }
        return item
    }

    /// The food that goes with the habit when only the habit is named ("a coffee").
    private func usual(_ said: String, _ habitID: String) -> MealItemInput? {
        guard let habit = habit(habitID), ([habit.name] + (habit.aliases ?? [])).contains(where: { FoodMatcher.same($0, said) }),
            let usual = coachState.usuals.first(where: { $0.habit == habitID })?.usual,
            let food = coachState.foods.last(where: { FoodMatcher.same($0.name, usual.food) }), let size = food.amountOf(usual.amount, usual.unit)
        else { return nil }
        var item = SavedFoods.item(food, amount: size)
        item.counts = [MealCountInput(habitId: habitID, quantity: 1)]
        return item
    }

    /// "Booze, 1 drink", for each habit `items` count to; "1 cup" under a coffee that is named after its habit.
    func countWords(_ items: [MealItemInput]) -> String? {
        let only = items.count == 1 ? items[0].name : nil
        let said = items.flatMap { $0.counts ?? [] }.compactMap { count in
            habit(count.habitId).map { habit in
                let amount = amountWords(count.quantity, of: habit)
                return only.map { FoodMatcher.same($0, habit.name) } == true ? amount : "\(habit.name), \(amount)"
            }
        }
        return said.isEmpty ? nil : said.joined(separator: " · ")
    }
}

extension JournalModel {
    /// The saved foods, with those the same reply asks to save, which the state may not show yet.
    func savedFoods(with saving: [FoodSave.Input]) -> SavedFoods {
        SavedFoods(coachState.foods + saving.compactMap { f -> CoachState.Food? in
            var food = FoodSave.food(f, at: clock())
            food?.counts = coachState.foods.last { FoodMatcher.same($0.name, f.name) }?.counts
            return food
        })
    }
}
