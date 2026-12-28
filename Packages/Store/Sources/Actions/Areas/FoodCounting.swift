import Foundation
import Store

/// What a food counts as before anyone is asked, and what it is asked about once (`docs/fitness/one-event.md` on `master`;
/// `lib/one_event/asking.dart`).
public enum FoodCounting {
    /// The habits one food may count as.
    public static let most = 4
    /// One of something holding this much is offered as a habit of that kind.
    static let caffeineMg = 20.0, alcoholG = 1.0

    /// How much of `food` is one, before the person says.
    public static func usualSize(_ food: CoachState.Food) -> Double {
        food.serving ?? (food.batch == nil ? food.pack : nil) ?? 100
    }

    /// Whether what one of it is is still to be asked. A batch with no weight has no size to count by.
    public static func unasked(_ food: CoachState.Food) -> Bool { food.counts == nil && !food.weightless }

    /// The habits that `one`, one of something, holds enough for.
    static func likely(_ one: Nutrients, _ habits: [Habit]) -> [Habit] {
        habits.filter { h in
            guard !h.archived, !h.locked else { return false }
            return switch h.category {
            case .caffeine: (one.values[.caffeineMg] ?? 0) >= caffeineMg
            case .alcohol: (one.values[.alcoholG] ?? 0) >= alcoholG
            default: false
            }
        }
    }

    public struct Fit: Equatable, Sendable {
        /// In the order found: the habit tapped first.
        public var habits: [String]
        /// The habit it may start as the usual of: the one tapped, else the one its name settled.
        public var lead: String?
        /// Two of one kind that the name does not tell apart.
        public var open: [String]

        public static let none = Fit(habits: [], lead: nil, open: [])
    }

    /// The habits something called `name` holding `one` fits: `tapped`, which led to it, then one of each kind `one` holds
    /// enough for. Where the name says nothing of two of a kind neither fits, or one drink would count twice.
    public static func fitting(_ name: String, _ one: Nutrients, _ habits: [Habit], tapped: String? = nil) -> Fit {
        var fit = Fit(habits: tapped.map { [$0] } ?? [], lead: nil, open: [])
        var byName: [String] = []
        let settled = Set(habits.filter { $0.id == tapped }.map(\.category))
        let found = likely(one, habits).filter { !settled.contains($0.category) }
        let said = words(name)
        var kinds: [HabitCategory] = []
        for h in found where !kinds.contains(h.category) { kinds.append(h.category) }
        for kind in kinds {
            let of = found.filter { $0.category == kind }
            let named = of.filter { !words($0.name).isDisjoint(with: said) }
            if named.count == 1 {
                fit.habits.append(named[0].id)
                byName.append(named[0].id)
            } else if of.count == 1 {
                fit.habits.append(of[0].id)
            } else {
                fit.open += of.map(\.id)
            }
        }
        fit.lead = tapped ?? (byName.count == 1 ? byName[0] : nil)
        return fit
    }

    /// What `food` is offered as when it is first asked about.
    public static func ticked(_ food: CoachState.Food, _ habits: [Habit], tapped: String? = nil) -> Fit {
        fitting(food.name, food.per100.scaled(usualSize(food) / 100), habits, tapped: tapped)
    }

    private static func words(_ s: String) -> Set<String> {
        Set(s.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.filter { $0.count > 2 }
            .map { $0.hasSuffix("s") ? String($0.dropLast()) : String($0) })
    }

    /// What an item counts as by what one of it holds: so many servings or packs, and one when it is weighed, for a 330 ml
    /// can is still one can. Nil while that is not known: a kind still open, or nothing it holds fits a habit.
    public static func byContent(_ name: String, amount: Double, unit: AmountUnit, _ nutrients: Nutrients, _ habits: [Habit])
        -> [CoachState.HabitAmount]?
    {
        let ones = unit == .g || unit == .ml ? 1 : ItemCount.kept(amount)
        let fit = fitting(name, nutrients.scaled(1 / ones), habits)
        guard fit.open.isEmpty, !fit.habits.isEmpty else { return nil }
        return fit.habits.prefix(most).map { CoachState.HabitAmount(habit: $0, amount: ones) }
    }

    /// What `amount` of `food` in its own unit counts as by its own word, among the habits still there; nil when never asked.
    public static func bySaying(_ food: CoachState.Food, _ amount: Double, _ habits: [Habit]) -> [CoachState.HabitAmount]? {
        guard let counts = food.counts else { return nil }
        let live = Set(habits.filter { !$0.archived }.map(\.id))
        return counts.habits.filter { live.contains($0.habit) }.map {
            CoachState.HabitAmount(habit: $0.habit, amount: ItemCount.kept($0.amount * amount / counts.size))
        }
    }

    /// `amount` of `food` as something eaten; nil when the food has no such size, or it is more than an item may be.
    public static func eaten(_ food: CoachState.Food, _ amount: Double, _ unit: AmountUnit) -> MealItem? {
        guard amount > 0, amount <= 5000, let of = food.amountOf(amount, unit), of <= 5000 else { return nil }
        return MealItem(
            name: food.name, saved: true, amount: amount, unit: unit, est: food.source == .estimate, nutrients: food.per100.scaled(of / 100))
    }
}

extension CoachState {
    /// food.dart `foodNamed`.
    public func food(named name: String) -> Food? { FoodRules.named(name, in: foods) }

    /// What goes with one of `habit` when nobody says. A usual whose food is gone is none, until the food is back.
    public func usual(of habit: String) -> (usual: Usual, food: Food)? {
        guard let usual = usuals.first(where: { $0.habit == habit })?.usual, let food = food(named: usual.food) else { return nil }
        return (usual, food)
    }
}
