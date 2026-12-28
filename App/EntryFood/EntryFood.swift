import Actions
import Engine
import Foundation
import Kit
import Store
import SwiftUI

// What an entry was, as food, and what its habit usually goes with (`docs/fitness/one-event.md` on `master`).

/// The item that names an entry.
struct EntryItem {
    let mealID: String
    let index: Int
    let item: MealItem
}

/// A step the Undo bar offers on what was just logged.
enum OfferStep: Equatable {
    case wentOn(entry: String)
    /// What went with the entry is only a guess.
    case changeFood(entry: String)
    case addFood(entry: String)
    /// A food never asked about.
    case countsAs(food: String, meal: String)
    case changeMeal(String)
}

/// An amount of a saved food, to log or to keep as a usual.
struct FoodAmount {
    let food: CoachState.Food
    let amount: Double
    let unit: AmountUnit

    var item: MealItem? { FoodCounting.eaten(food, amount, unit) }
}

extension CoachState.Food {
    /// What `food` is named by where names are looked up.
    var key: String { Self.key(name) }
    static func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
}

/// When a food was last had, and how much of it.
struct LastHad {
    var at: Int64
    var amount: Double
    var unit: AmountUnit
}

extension JournalModel {
    func entryItem(_ entryID: String) -> EntryItem? { derived.entryFood.value[entryID] }

    /// How much of `food` to offer: what was last had of it, else its serving, its pack or 100. A batch's pack is the whole pot.
    func usualAmount(of food: CoachState.Food) -> FoodAmount {
        if let last = derived.lastHad.value[food.key], food.amountOf(last.amount, last.unit) != nil {
            return FoodAmount(food: food, amount: last.amount, unit: last.unit)
        }
        if food.serving != nil { return FoodAmount(food: food, amount: 1, unit: .serving) }
        if food.pack != nil, food.batch == nil { return FoodAmount(food: food, amount: 1, unit: .pack) }
        return FoodAmount(food: food, amount: 100, unit: food.unit == .g ? .g : .ml)
    }

    /// The food that goes with the habit, at the amount that goes with one of it.
    func usual(of habitID: String) -> FoodAmount? {
        coachState.usual(of: habitID).map { FoodAmount(food: $0.food, amount: $0.usual.amount, unit: $0.usual.unit) }
    }

    /// "500 ml", a serving or a pack given as what it holds.
    func size(_ a: FoodAmount) -> String { size(a.amount, a.unit, of: a.food) }

    func size(_ item: MealItem) -> String { size(item.amount, item.unit, of: item.saved ? coachState.food(named: item.name) : nil) }

    private func size(_ amount: Double, _ unit: AmountUnit, of food: CoachState.Food?) -> String {
        let tenth = { (v: Double) in self.number((v * 10).rounded() / 10) }
        if let food, !food.weightless, let held = food.amountOf(amount, unit) { return "\(tenth(held)) \(food.unit.rawValue)" }
        let plural = (unit == .serving || unit == .pack) && amount != 1 ? "s" : ""
        return "\(tenth(amount)) \(unit.rawValue)\(plural)"
    }

    /// "Zing, 500 ml".
    func title(_ a: FoodAmount) -> String { "\(a.food.name), \(size(a))" }
    func title(_ item: MealItem) -> String {
        let size = size(item)
        return size == "1 serving" ? item.name : "\(item.name), \(size)"
    }

    /// "235 kcal · 160 mg caffeine"; empty when nothing is known of it.
    func figures(_ a: FoodAmount) -> String { a.item.map { figures([$0]) } ?? "" }
    func figures(_ items: [MealItem]) -> String {
        guard items.contains(where: { !$0.nutrients.values.isEmpty }) else { return "" }
        return MealWords.figures(items.map(MealItemInput.init), journal: self)
    }

    /// "1 can of Energy drinks, 1 Crisps": what something counts as, by habit.
    func countedWords(_ counts: [CoachState.HabitAmount]) -> String {
        counts.compactMap { c in habit(c.habit).map { amountPhrase(number(c.amount), unit: unitWord(c.amount, of: $0), name: $0.name) } }
            .joined(separator: ", ")
    }

    /// `item` counted as its food says, or as it did then, or as what it holds while nobody was asked.
    func counted(_ item: MealItemInput) -> MealItemInput {
        var out = item
        guard let unit = AmountUnit(rawValue: item.unit) else { return item }
        if item.food == true, let food = coachState.food(named: item.name), let of = food.amountOf(item.amount, unit),
            let said = FoodCounting.bySaying(food, of, habits)
        {
            out.counts = said.map { MealCountInput(habitId: $0.habit, quantity: $0.amount) }
        } else if let then = item.counts {
            out.counts = then.filter { habit($0.habitId)?.archived == false }
        } else {
            let figures = Nutrients(values: Dictionary(uniqueKeysWithValues: (item.nutrients ?? [:]).compactMap { k, v in Nutrient(rawValue: k).map { ($0, v) } }))
            out.counts = FoodCounting.byContent(item.name, amount: item.amount, unit: unit, figures, habits)?.map {
                MealCountInput(habitId: $0.habit, quantity: $0.amount)
            }
        }
        return out
    }

    // MARK: The bar

    /// "Your usual: 235 kcal, 160 mg caffeine. Also 1 Crisps."
    func usualWords(_ input: EntryLog.Input, _ receipt: ActionReceipt) -> String? {
        guard receipt.refs.contains(where: { $0.collection == .meals }), let goes = coachState.usual(of: input.habitId),
            let item = FoodCounting.eaten(goes.food, Nutrients.figure(goes.usual.amount * input.quantity), goes.usual.unit)
        else { return nil }
        let figures = figures([item]).replacing(" · ", with: ", ")
        let also = (goes.food.amountOf(item.amount, item.unit).flatMap { FoodCounting.bySaying(goes.food, $0, habits) } ?? [])
            .filter { $0.habit != input.habitId }
        return (figures.isEmpty ? "Your usual." : "Your usual: \(figures).") + (also.isEmpty ? "" : " Also \(countedWords(also)).")
    }

    /// What the bar offers on what `input` logged.
    func offerSteps(_ input: Any, _ receipt: ActionReceipt) -> [OfferStep] {
        if let input = input as? EntryLog.Input, let id = receipt.refs.first(where: { $0.collection == .activities })?.id {
            // What went with it is a guess, so changing that comes first; with nothing to go with it, the question does.
            if receipt.refs.contains(where: { $0.collection == .meals }) { return [.changeFood(entry: id), .wentOn(entry: id)] }
            return [.wentOn(entry: id)] + (chosen.contains(.food) && isEaten(input.habitId) ? [.addFood(entry: id)] : [])
        }
        if let input = input as? MealLog.Input, let id = receipt.refs.first(where: { $0.collection == .meals })?.id {
            if input.items.count == 1, input.items[0].food == true, let food = coachState.food(named: input.items[0].name), FoodCounting.unasked(food) {
                return [.countsAs(food: food.name, meal: id)]
            }
            return [.changeMeal(id)]
        }
        return []
    }

    // MARK: What the actions read

    /// Nil until the coach state is heard: a tap is then finished when it is.
    var eventSource: EventSource? {
        guard let stored = records[.coachState], stored.first?.locked != true else { return nil }
        let naming = derived.entryFood.value.mapValues(\.mealID), all = derived.everyMeal.value, held = Set(all.map(\.id))
        let places = derived.index.value.places, entries = entries, heard = records[.meals] != nil
        let since = Int64((clock().timeIntervalSince1970 - TapFinish.within) * 1000)
        let had = derived.lastHad.value.mapValues(\.at)
        var source = EventSource(
            state: coachState,
            meals: { id in
                if let meal = naming[id] { return held.contains(id) ? [meal, id] : [meal] }
                if held.contains(id) { return [id] }
                return heard && places[id] != nil ? [] : nil
            },
            entries: { from, to in entries.filter { $0.createdAt.date >= from && $0.createdAt.date <= to } },
            logged: { food in
                all.filter { $0.meal.atMs >= since && $0.meal.items.contains { $0.saved && CoachState.Food.key($0.name) == CoachState.Food.key(food) } }.map(\.id)
            })
        source.had = { had[CoachState.Food.key($0)] }
        return source
    }

    // MARK: Taps made outside the app

    /// Gives the taps made since the usual was set, in the last week, what they usually go with, and takes back a guess whose
    /// entry was deleted where nothing knew of it. On open and on each return; nothing before the journal has been heard.
    func finishTaps() {
        guard loaded, habitsConfirmed, records[.meals] != nil, records[.coachState]?.first?.locked == false else { return }
        guard finishing == nil else { return finishAgain = true }
        finishing = Task { [weak self] in
            repeat {
                self?.finishAgain = false
                await self?.finishOnce()
            } while self?.finishAgain == true
            self?.finishing = nil
        }
    }

    private func finishOnce() async {
        let now = clock(), from = now.addingTimeInterval(-TapFinish.within)
        func due(_ entries: [Entry], _ meals: [(id: String, meal: Meal, made: Date)]) -> (taps: [Entry], lost: [String]) {
            let all = meals.map { (id: $0.id, meal: $0.meal) }, recent = meals.filter { $0.made > from }.map { (id: $0.id, meal: $0.meal) }
            return (TapFinish.unfinished(entries, all, coachState, now: now), TapFinish.strays(recent, entries))
        }
        func read(_ records: [SealedRecord]) -> [(id: String, meal: Meal, made: Date)] {
            records.compactMap { r in r.opened.flatMap { Meal.read(.object($0)) }.map { (r.id, $0, r.createdAt.date) } }
        }
        var (taps, lost) = due(entries, read(records[.meals] ?? []))
        guard !taps.isEmpty || !lost.isEmpty else { return }
        // This phone's word is enough only for what it is itself still sending: elsewhere the tap may have been finished,
        // changed or undone since.
        if !lost.isEmpty || taps.contains(where: { !pending.contains($0.id) }) {
            // A meal may have been logged a while before the entry it names.
            if let theirs = await lately(entriesFrom: from, mealsFrom: from.addingTimeInterval(-86400)) {
                (taps, lost) = due(theirs.entries, read(theirs.meals))
                var gone: [String] = []
                for id in lost where await isGone(id) { gone.append(id) }
                lost = gone
            } else {
                taps = taps.filter { pending.contains($0.id) }
                lost = []
            }
        }
        guard !taps.isEmpty || !lost.isEmpty else { return }
        let input = TapFinish.Input(taps: taps.map(\.id), lost: lost)
        guard let receipt = try? await runner.run(TapFinish.self, input, ctx: context(via: .sheet)), receipt.outcome == .applied else { return }
        refreshWhole(receipt.refs)
    }
}
