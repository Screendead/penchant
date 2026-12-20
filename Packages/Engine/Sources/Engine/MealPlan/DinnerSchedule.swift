import Foundation
import Store

/// One person at the table: a member by uid or a child by document id.
public struct Eater: Hashable, Sendable {
    public var id: String
    public var child: Bool

    public init(id: String, child: Bool = false) {
        self.id = id
        self.child = child
    }
}

/// One day of "The week": the dish, who cooks and when, who eats and when.
public struct DinnerDay: Equatable, Sendable, Identifiable {
    public enum Conflict: Equatable, Sendable {
        /// Both adults are busy over every gap long enough for the prep.
        case noPrepTime
        /// A member is busy over dinner time and has not said whether to keep a portion.
        case out(uid: String)
    }

    public var id: String { ref.id }
    public var ref: PlannedMealRef
    /// A member's uid; nil when nobody is free.
    public var cook: String?
    public var prep: BusySpan?
    /// Each eater with their block: at dinner time, or after their busy span for a saved portion.
    public var eating: [(eater: Eater, block: BusySpan)]
    public var conflicts: [Conflict]

    public static func == (a: DinnerDay, b: DinnerDay) -> Bool {
        a.ref == b.ref && a.cook == b.cook && a.prep == b.prep && a.conflicts == b.conflicts
            && a.eating.map(\.eater) == b.eating.map(\.eater) && a.eating.map(\.block) == b.eating.map(\.block)
    }
}

/// Dinner scheduling (`food-and-household.md` section 6). New in the rebuild: master has no cook alternation, only
/// the stored `cooks` a person or the coach set.
public enum DinnerSchedule {
    public struct Input: Sendable {
        public var plan: MealPlan
        public var extras: MealExtras?
        /// Minutes after midnight.
        public var dinnerMinute: Int
        public var members: [String]
        public var children: [String]
        /// Busy spans by uid. A member with none shared (the frozen app, or the calendar switch off) is free and is
        /// never the cause of a highlighted day.
        public var busy: [String: [BusySpan]]
        public var zone: TimeZone

        public init(plan: MealPlan, extras: MealExtras?, dinnerMinute: Int, members: [String], children: [String], busy: [String: [BusySpan]], zone: TimeZone) {
            self.plan = plan
            self.extras = extras
            self.dinnerMinute = dinnerMinute
            self.members = members
            self.children = children
            self.busy = busy
            self.zone = zone
        }
    }

    /// One row per dinner. Everyone home at dinner time eats then; cooks alternate unless one is busy over the prep
    /// block, which ends at dinner time and lasts the recipe's minutes; with both busy, prep moves earlier that day
    /// into a free gap. A cook already stored on the meal is kept.
    public static func week(_ input: Input) -> [DinnerDay] { [] }

    /// The calendar blocks to store in the meal's `MealExtra` for `day`.
    public static func blocks(_ day: DinnerDay) -> [MealBlock] { [] }
}

/// Each eater's grams of a dish: an adult's from their own shared targets (one plain serving with the switch off),
/// a child's from their age. Worked out by the phone that plans and stored; another phone reads them.
public enum Portions {
    public static func grams(dishGrams: Double, servings: Double, adults: [String: MealTargets?], childMonths: [String: Int])
        -> [(who: String, grams: Double)]
    {
        []
    }
}

/// The link in a calendar event's URL field. It carries ids only, never a dish's name.
public struct RecipeLink: Equatable, Sendable {
    public static let scheme = "penchant"
    public static let host = "recipe"

    /// Nil for a personal plan (`me` in the link).
    public var householdID: String?
    public var planID: String
    public var mealID: String
    public var kind: MealBlock.Kind

    public init(householdID: String?, planID: String, mealID: String, kind: MealBlock.Kind) {
        self.householdID = householdID
        self.planID = planID
        self.mealID = mealID
        self.kind = kind
    }

    public var url: URL? {
        var c = URLComponents()
        c.scheme = Self.scheme
        c.host = Self.host
        c.path = "/" + [householdID ?? "me", planID, mealID, kind.rawValue].joined(separator: "/")
        return c.url
    }

    public init?(_ url: URL) {
        let parts = url.pathComponents.filter { $0 != "/" }
        guard url.scheme == Self.scheme, url.host == Self.host, parts.count == 4, parts.allSatisfy({ !$0.isEmpty }),
            let kind = MealBlock.Kind(rawValue: parts[3])
        else { return nil }
        self.init(householdID: parts[0] == "me" ? nil : parts[0], planID: parts[1], mealID: parts[2], kind: kind)
    }
}
