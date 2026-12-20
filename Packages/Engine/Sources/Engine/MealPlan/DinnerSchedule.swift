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
    /// A meal's prep minutes when neither the extras nor the recipe give any.
    public static let defaultPrepMinutes = 30
    /// How long an eating block lasts.
    public static let eatMinutes = 30
    /// Prep moved earlier never starts before this, minutes after midnight.
    public static let earliestPrepMinute = 12 * 60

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
    public static func week(_ input: Input) -> [DinnerDay] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = input.zone
        // Sorted, so both phones alternate the same way whoever plans.
        let members = Array(Set(input.members)).sorted()
        guard let monday = date(input.plan.weekStart, calendar) else { return [] }
        var out: [DinnerDay] = []
        for day in input.plan.days {
            guard let midnight = date(day.day, calendar),
                let dinner = calendar.date(bySettingHour: input.dinnerMinute / 60, minute: input.dinnerMinute % 60, second: 0, of: midnight)
            else { continue }
            let offset = calendar.dateComponents([.day], from: monday, to: midnight).day ?? 0
            for meal in day.meals where meal.slot == .dinner && !meal.childOnly {
                let ref = PlannedMealRef(week: input.plan.weekStart, day: day.day, slot: .dinner, name: meal.name)
                let extra = input.extras?[ref.id]
                out.append(
                    schedule(
                        ref: ref, meal: meal, extra: extra, offset: offset, dinner: dinner, midnight: midnight, calendar: calendar,
                        members: members, input: input))
            }
        }
        return out
    }

    private static func schedule(
        ref: PlannedMealRef, meal: PlannedMeal, extra: MealExtra?, offset: Int, dinner: Date, midnight: Date, calendar: Calendar,
        members: [String], input: Input
    ) -> DinnerDay {
        let dinnerMs = ms(dinner)
        let busy = input.busy.mapValues { $0.filter { $0.startMs < $0.endMs } }
        func spans(_ uid: String) -> [BusySpan] { busy[uid] ?? [] }
        func free(_ uid: String, _ span: BusySpan) -> Bool { !spans(uid).contains { $0.overlaps(span) } }
        let out = members.filter { uid in spans(uid).contains { $0.startMs <= dinnerMs && dinnerMs < $0.endMs } }
        let home = members.filter { !out.contains($0) }
        var conflicts: [DinnerDay.Conflict] = []

        var cook: String?
        var prep: BusySpan?
        if meal.leftover == nil {
            let minutes = extra?.prepMinutes ?? meal.minutes.map(Int.init) ?? defaultPrepMinutes
            let length = Int64(minutes) * 60_000
            let stored = meal.cooks.sorted().first { home.contains($0) }
            let turn = members.isEmpty ? nil : members[((offset % members.count) + members.count) % members.count]
            let first = stored ?? turn
            let order = (first.map { [$0] } ?? []) + home.filter { $0 != first && stored == nil }
            let candidates = order.filter { home.contains($0) }
            let atDinner = BusySpan(startMs: dinnerMs - length, endMs: dinnerMs)
            let noon = ms(midnight) + Int64(earliestPrepMinute) * 60_000
            if let c = candidates.first(where: { free($0, atDinner) }) {
                cook = c
                prep = atDinner
            } else {
                for c in candidates {
                    if let gap = latestGap(length: length, before: dinnerMs, from: noon, busy: spans(c)) {
                        cook = c
                        prep = gap
                        break
                    }
                }
            }
            if cook == nil { conflicts.append(.noPrepTime) }
        }

        let saved = extra?.saved ?? []
        let answered = Set(saved).union(extra.map { e in e.eaters.isEmpty ? [] : members.filter { !e.eaters.contains($0) } } ?? [])
        let eatBlock = BusySpan(startMs: dinnerMs, endMs: dinnerMs + Int64(eatMinutes) * 60_000)
        var eating: [(eater: Eater, block: BusySpan)] = home.map { (Eater(id: $0), eatBlock) }
        eating += input.children.map { (Eater(id: $0, child: true), eatBlock) }
        for uid in out {
            if saved.contains(uid) {
                let after = firstFree(from: dinnerMs, busy: spans(uid))
                eating.append((Eater(id: uid), BusySpan(startMs: after, endMs: after + Int64(eatMinutes) * 60_000)))
            } else if !answered.contains(uid) {
                conflicts.append(.out(uid: uid))
            }
        }
        return DinnerDay(ref: ref, cook: cook, prep: prep, eating: eating, conflicts: conflicts)
    }

    /// The latest span of `length` ending by `before`, starting no earlier than `from`, that meets no busy span.
    static func latestGap(length: Int64, before: Int64, from: Int64, busy: [BusySpan]) -> BusySpan? {
        var starts = [before - length]
        for b in busy {
            starts.append(b.startMs - length)
            if b.endMs + length <= before { starts.append(b.endMs) }
        }
        return starts.filter { $0 >= from && $0 + length <= before }.sorted(by: >)
            .map { BusySpan(startMs: $0, endMs: $0 + length) }
            .first { span in !busy.contains { $0.overlaps(span) } }
    }

    /// The first moment from `start` on that no busy span covers, following spans that touch or overlap.
    static func firstFree(from start: Int64, busy: [BusySpan]) -> Int64 {
        var t = start
        var moved = true
        while moved {
            moved = false
            for b in busy where b.startMs <= t && t < b.endMs {
                t = b.endMs
                moved = true
            }
        }
        return t
    }

    /// The calendar blocks to store in the meal's `MealExtra` for `day`.
    public static func blocks(_ day: DinnerDay) -> [MealBlock] {
        var out: [MealBlock] = []
        if let cook = day.cook, let prep = day.prep { out.append(MealBlock(kind: .prep, who: cook, startMs: prep.startMs, endMs: prep.endMs)) }
        out += day.eating.map { MealBlock(kind: .eat, who: $0.eater.id, startMs: $0.block.startMs, endMs: $0.block.endMs) }
        return Array(out.prefix(16))
    }

    /// `HH:mm` of `ms` in `zone`, as `MealExtra.prepStart` stores it.
    public static func clock(_ ms: Int64, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: Double(ms) / 1000))
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }

    static func date(_ text: String, _ calendar: Calendar) -> Date? {
        let p = text.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}

/// One block a phone keeps in its own calendar: what the event says and when, and the link that finds it again.
public struct CalendarBlock: Equatable, Sendable {
    public var link: RecipeLink
    public var title: String
    public var startMs: Int64
    public var endMs: Int64

    public init(link: RecipeLink, title: String, startMs: Int64, endMs: Int64) {
        self.link = link
        self.title = title
        self.startMs = startMs
        self.endMs = endMs
    }
}

/// What to do in a calendar so it holds exactly the wanted blocks of one plan: each found event whose link matches
/// a wanted block is moved or updated in place, a found event of the plan that nothing wants is deleted, and only a
/// wanted block with no event is added. Events of other plans, and events without a recipe link, are never touched.
public enum CalendarSync {
    public struct Found: Equatable, Sendable {
        public var eventID: String
        public var block: CalendarBlock

        public init(eventID: String, block: CalendarBlock) {
            self.eventID = eventID
            self.block = block
        }
    }

    public enum Step: Equatable, Sendable {
        case add(CalendarBlock)
        case update(eventID: String, CalendarBlock)
        case delete(eventID: String)
    }

    public static func steps(want: [CalendarBlock], found: [Found], planID: String) -> [Step] {
        var steps: [Step] = []
        var used = Set<String>()
        let mine = found.filter { $0.block.link.planID == planID }
        for block in want {
            if let hit = mine.first(where: { $0.block.link == block.link && !used.contains($0.eventID) }) {
                used.insert(hit.eventID)
                if hit.block != block { steps.append(.update(eventID: hit.eventID, block)) }
            } else {
                steps.append(.add(block))
            }
        }
        for f in mine where !used.contains(f.eventID) { steps.append(.delete(eventID: f.eventID)) }
        return steps
    }
}

/// Each eater's grams of a dish: an adult's from their own shared targets (one plain serving with the switch off),
/// a child's from their age. Worked out by the phone that plans and stored; another phone reads them.
public enum Portions {
    /// The protein one plain serving is taken to carry; an adult's serving scales by their own aim against it.
    public static let servingProteinG = 35.0
    static let adultScale = 0.75...1.5

    public static func grams(dishGrams: Double, servings: Double, adults: [String: MealTargets?], childMonths: [String: Int])
        -> [(who: String, grams: Double)]
    {
        guard dishGrams > 0, servings > 0, dishGrams.isFinite, servings.isFinite else { return [] }
        let serving = dishGrams / servings
        var out: [(who: String, grams: Double)] = []
        for uid in adults.keys.sorted() {
            var scale = 1.0
            if let t = adults[uid] ?? nil {
                let perMeal = Double(t.proteinAimLowG + t.proteinAimHighG) / 2 / Double(t.meals ?? 3)
                scale = min(max(perMeal / servingProteinG, adultScale.lowerBound), adultScale.upperBound)
            }
            out.append((uid, rounded(serving * scale)))
        }
        for id in childMonths.keys.sorted() { out.append((id, rounded(serving * childShare(months: childMonths[id] ?? 0)))) }
        return out
    }

    /// A child's share of a plain adult serving by age.
    static func childShare(months: Int) -> Double {
        switch months {
        case ..<12: 0.25
        case ..<48: 0.4
        case ..<108: 0.5
        case ..<168: 0.75
        default: 1
        }
    }

    static func rounded(_ g: Double) -> Double { max(5, (g / 5).rounded() * 5) }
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
