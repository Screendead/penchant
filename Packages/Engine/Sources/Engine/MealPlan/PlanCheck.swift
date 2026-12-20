import Foundation
import Store

/// Why a plan may not be saved. `code` is master's (`plan_check.dart`, `functions/coach_talk.js`), pinned by
/// `functions/coach_talk_fixture.json`'s train7 to train9 plan cases; the buying-level and budget codes are cut with
/// their feature.
public struct MealPlanRefusal: Equatable, Sendable {
    public var code: String
    public var hint: String?
    /// The child a child's code is about, by document id.
    public var child: String?

    public init(code: String, hint: String? = nil, child: String? = nil) {
        self.code = code
        self.hint = hint
        self.child = child
    }
}

/// What the checks need beyond the plan.
public struct PlanCheckInput: Sendable {
    public var now: Date
    public var zone: TimeZone
    /// The planner's uid: "you" in master's household checks.
    public var person = ""
    /// The planner's own targets; in a household each member's, by uid, from their shared summary.
    public var targets: [String: MealTargets] = [:]
    public var avoidAnswered = false
    public var household: ShelfHome?
    public var children: [(id: String, child: Dependent)] = []
    /// By uid: a dairy-free adult's meals refuse milk words.
    public var milkFree: Set<String> = []
    public var extras: MealExtras?
    public var ladder: LadderGate = .closed
    /// The build's ladder charts. Nil only where the frozen contract alone is checked (the coach fixture's cases);
    /// with a table, a meal a milk-allergic child eats needs a milk form the child's step allows (11a rule 4).
    public var ladderTable: LadderTable?
    /// A meal chosen by hand on this day: the day is held to the safety checks only, never to the day's targets,
    /// and no other day of the stored week is checked again.
    public var byHand: String?

    public init(now: Date, zone: TimeZone) {
        self.now = now
        self.zone = zone
    }

    public init(now: Date, zone: TimeZone, person: String) {
        self.init(now: now, zone: zone)
        self.person = person
    }

    var partner: String {
        guard case .household(_, let members) = household else { return "" }
        return members.first { $0 != person } ?? ""
    }
}

/// The device's half of the plan checks; the server runs the same over the same fixture and is never relaxed to
/// these alone. The first failing check wins, in master's order. Runs before every save of a plan, by the coach or
/// by hand, and says nothing unless one fails. No milk-ladder step acts while `ladder-charts.json` holds no checked
/// chart, so a milk-allergic child's meals are held to `ChildFood`'s words alone, as on master.
public enum PlanCheck {
    /// The meals a child eats from the plan on a day held to its targets, snacks apart.
    public static let childMealsADay = 3

    public static func refusal(_ plan: MealPlan, _ input: PlanCheckInput) -> MealPlanRefusal? {
        let shared = input.household?.shared == true
        let you = input.person
        let partner = input.partner
        if !shared && isShared(plan) {
            return no("no_household", "they share no kitchen: give no portions, cook or partnerKcal")
        }
        let today = day(input.now, input.zone)
        let monday = today.adding(days: -weekdayOffset(today))
        guard let start = DayKey(parsing: plan.weekStart), start == monday || start == monday.adding(days: 7) else {
            return no("week_start", "weekStart is \(monday) or \(monday.adding(days: 7))")
        }
        var seen = Set<DayKey>()
        for d in plan.days {
            guard let key = DayKey(parsing: d.day) else { return no("day", nil) }
            let offset = start.days(to: key)
            if offset < 0 || offset > 6 { return no("day", "\(key) is not in the week of \(start)") }
            if key < today && (input.byHand == nil || input.byHand == d.day) { return no("past", "\(key) has passed") }
            if !seen.insert(key).inserted { return no("same_day", "\(key) is given twice") }
        }
        if shared {
            for d in plan.days {
                if d.kcal != nil { return no("day_kcal", "\(d.day): a shared plan's days take no kcal of their own") }
                for m in d.meals where m.portions.isEmpty && !m.childOnly {
                    return no("portions", "\(m.name) on \(d.day) needs portions")
                }
            }
        }

        func servings(_ m: PlannedMeal) -> Double {
            let adults = shared ? portion(m, you) + portion(m, partner) : (m.childOnly ? 0 : 1)
            return adults + m.children.reduce(0) { $0 + $1.servings }
        }
        struct Key: Hashable {
            let day: String
            let name: String
        }
        var cooked: [Key: PlannedMeal] = [:]
        var order: [Key] = []
        for d in plan.days {
            for m in d.meals where m.leftover == nil {
                let k = Key(day: d.day, name: sameName(m.name))
                if cooked[k] == nil { order.append(k) }
                cooked[k] = m
            }
        }
        var eaten: [Key: Double] = [:]
        for k in order { eaten[k] = servings(cooked[k]!) }
        func makes(_ k: Key) -> Double { Double(cooked[k]?.servings ?? 0) }
        for d in plan.days {
            for m in d.meals {
                guard let from = m.leftover else { continue }
                let k = Key(day: from, name: sameName(m.name))
                guard cooked[k] != nil, from <= d.day else {
                    return no("leftover", "\(m.name) on \(d.day) is eaten from \(from), which cooks no meal of that name")
                }
                eaten[k, default: 0] += servings(m)
                if eaten[k]! > makes(k) + 1e-9 {
                    return no("leftover", "\(m.name) from \(from) makes \(Int64(makes(k))) servings")
                }
            }
        }
        for k in order where eaten[k]! > makes(k) + 1e-9 {
            return no("leftover", "\(cooked[k]!.name) makes \(Int64(makes(k))) servings")
        }

        for d in plan.days {
            for m in d.meals {
                if let per = m.per, !holdsTogether(per) {
                    return no("energy", "\(m.name): the macros add up to \(n(fromMacros(per))) kcal a serving, not \(n(per.kcal))")
                }
            }
        }

        if input.avoidAnswered && plan.avoid.isEmpty {
            return no("avoid_list", "they name foods they avoid: give them as avoid terms")
        }
        for d in plan.days {
            for m in d.meals {
                for name in [m.name] + m.ingredients.map(\.name) {
                    for term in plan.avoid where holdsTerm(name, term) {
                        return no("avoid", "\(name) on \(d.day) holds \"\(term)\"")
                    }
                }
            }
        }

        if let r = childRefusal(plan, shared: shared, input: input, today: today) { return r }
        if let r = ladderRefusal(plan, input) { return r }
        if input.byHand != nil { return nil }

        if shared {
            let people: [(uid: String, code: String, targets: MealTargets?, kcal: Int64?)] = [
                (you, "", input.targets[you], plan.kcal),
                (partner, "partner_", input.targets[partner], plan.kcals.first { $0.uid == partner }?.kcal),
            ]
            for d in plan.days where d.offTarget == nil {
                for p in people {
                    let theirs = d.meals.filter { portion($0, p.uid) > 0 }.count
                    if let meals = p.targets?.meals, theirs != Int(meals) {
                        return no("\(p.code)meals", "\(d.day) gives \(theirs) meals against \(meals) a day")
                    }
                    let total = personTotal(plan, d, p.uid)
                    if let kcal = p.kcal, abs(total.kcal - Double(kcal)) > Double(kcal) * 0.1 {
                        return no("\(p.code)kcal", "\(d.day) comes to \(n(total.kcal)) kcal against \(kcal)")
                    }
                    guard let t = p.targets else { continue }
                    if let r = macros(total, t, code: p.code, day: d.day) { return r }
                }
            }
        } else if plan.days.contains(where: { $0.offTarget == nil }) {
            // Master always holds the planner's targets; a day with none to be held to is not saved.
            guard let t = input.targets[you] else { return no("targets", "the person's meal targets are not known") }
            for d in plan.days where d.offTarget == nil {
                let theirs = d.meals.filter { !$0.childOnly }.count
                if let meals = t.meals, theirs != Int(meals) {
                    return no("meals", "\(d.day) has \(theirs) meals and they eat \(meals) a day")
                }
                let total = dayTotal(plan, d)
                let target = Double(d.kcal ?? plan.kcal)
                if abs(total.kcal - target) > target * 0.1 {
                    return no("kcal", "\(d.day) comes to \(n(total.kcal)) kcal against \(Int64(target))")
                }
                if let r = macros(total, t, code: "", day: d.day) { return r }
            }
        }
        return nil
    }

    static func macros(_ total: Totals, _ t: MealTargets, code: String, day: String) -> MealPlanRefusal? {
        if total.proteinG < Double(proteinMin(t)) || total.proteinG > Double(proteinMax(t)) {
            return no("\(code)protein", "\(day) has \(n(total.proteinG)) g of protein; it needs \(proteinMin(t)) to \(proteinMax(t))")
        }
        if total.fatG < Double(fatMin(t)) || total.fatG > Double(fatMax(t)) {
            return no("\(code)fat", "\(day) has \(n(total.fatG)) g of fat; it needs \(fatMin(t)) to \(fatMax(t))")
        }
        return nil
    }

    /// The children's and the milk-free adults' checks, after the avoid terms. A leftover is checked by its
    /// source's ingredients.
    static func childRefusal(_ plan: MealPlan, shared: Bool, input: PlanCheckInput, today: DayKey) -> MealPlanRefusal? {
        let kids = Dictionary(input.children.map { ($0.id, $0.child) }, uniquingKeysWith: { a, _ in a })
        let partner = input.partner
        for d in plan.days {
            for m in d.meals {
                for (ref, _) in m.children {
                    guard let kid = kids[ref] else { return no("no_child", "\(ref) is not one of the children they cook for") }
                    if !kid.eats { return no("child_meals", "\(ref) does not eat from the plan") }
                }
                let names = [m.name] + (cookedOf(plan, m)?.ingredients.map(\.name) ?? [])
                for (ref, _) in m.children {
                    for name in names {
                        if let r = ChildFood.refusal(name, child: kids[ref]!, today: today) {
                            return MealPlanRefusal(code: r.code, hint: "\(name) on \(d.day) holds \"\(r.word ?? "")\", and \(ref) eats it", child: ref)
                        }
                    }
                }
                let adults: [(code: String, eats: Bool, free: Bool)] = [
                    ("", shared ? portion(m, input.person) > 0 : !m.childOnly, input.milkFree.contains(input.person)),
                    ("partner_", shared && portion(m, partner) > 0, input.milkFree.contains(partner)),
                ]
                for a in adults where a.eats && a.free {
                    for name in names {
                        if let word = ChildFood.milkWord(in: name) {
                            return no("\(a.code)milk_free", "\(name) on \(d.day) holds \"\(word)\"")
                        }
                    }
                }
            }
        }
        for (ref, kid) in input.children where kid.eats && input.byHand == nil {
            for d in plan.days where d.offTarget == nil {
                let theirs = d.meals.filter { m in (m.children.first { $0.id == ref }?.servings ?? 0) > 0 }
                let meals = theirs.filter { $0.slot != .snack }.count
                if meals < childMealsADay {
                    return no("child_meals", "\(d.day) gives \(ref) \(meals) meals; at least \(childMealsADay)")
                }
                if let want = kid.snacks, theirs.count - meals != Int(want) {
                    return no("child_snacks", "\(d.day) gives \(ref) \(theirs.count - meals) snacks and they have \(want)")
                }
            }
        }
        return nil
    }

    /// `ladderAllows` over every meal a milk-allergic child eats, a leftover by its source: the meal's form is its
    /// `MealExtra.milkForm`, and a meal with none is never offered to that child.
    static func ladderRefusal(_ plan: MealPlan, _ input: PlanCheckInput) -> MealPlanRefusal? {
        guard let table = input.ladderTable else { return nil }
        let kids = Dictionary(input.children.map { ($0.id, $0.child) }, uniquingKeysWith: { a, _ in a })
        for d in plan.days where input.byHand == nil || input.byHand == d.day {
            for m in d.meals {
                let source = cookedOf(plan, m) ?? m
                let sourceDay = m.leftover ?? d.day
                let id = PlannedMealRef(week: plan.weekStart, day: sourceDay, slot: source.slot, name: source.name).id
                let food = LadderFood(milkForm: input.extras?[id]?.milkForm)
                for (ref, _) in m.children {
                    guard let kid = kids[ref], !MilkLadder.ladderAllows(kid, food, table: table, gate: input.ladder) else { continue }
                    return MealPlanRefusal(code: "ladder_disallowed", hint: "\(m.name) on \(d.day) is not on \(ref)'s step", child: ref)
                }
            }
        }
        return nil
    }

    /// Words for the person, for every code a save by hand or the coach can meet.
    public static func words(_ refusal: MealPlanRefusal, childName: (String) -> String? = { _ in nil }) -> String? {
        switch refusal.code {
        case "no_household": "That plan is for a household, and you're not in one."
        case "week_start", "day": "A plan covers this week or next."
        case "past": "That day has passed."
        case "same_day": "That day is in the plan twice."
        case "day_kcal", "portions": "Each meal in a shared plan needs everyone's servings."
        case "leftover": "There aren't enough servings for those leftovers."
        case "energy": "That dish's energy doesn't match its protein, carbs and fat."
        case "avoid_list", "avoid": "That holds something you avoid."
        case "no_child": "That names a child who isn't in your household."
        case "child_meals": "A child who eats with you needs three meals a day on the plan."
        case "child_snacks": "That doesn't match your child's snacks a day."
        case "child_allergen": "That holds something your child is allergic to."
        case "ladder_disallowed": "Not on \(refusal.child.flatMap(childName) ?? "your child")'s step yet."
        case "child_food": "That holds something your child is too young for."
        case "child_unverified": "Check that's dairy-free before your child has it."
        case "milk_free": "That has milk in it, and you're off dairy."
        case "partner_milk_free": "That has milk in it, and your partner is off dairy."
        case "meals", "partner_meals": "That changes how many meals a day are planned."
        case "kcal", "partner_kcal": "That day would be too far off the energy aim."
        case "protein", "partner_protein": "That day would be off the protein aim."
        case "fat", "partner_fat": "That day would be off the fat aim."
        case "targets": "Your food aims aren't set yet. Set them in Food settings."
        default: nil
        }
    }

    // MARK: Master's arithmetic (`meal_plan.dart`, `plan_check.dart`)

    static func no(_ code: String, _ hint: String?) -> MealPlanRefusal { MealPlanRefusal(code: code, hint: hint) }

    static func isShared(_ plan: MealPlan) -> Bool {
        !plan.kcals.isEmpty || plan.days.contains { $0.meals.contains { !$0.cooks.isEmpty || !$0.portions.isEmpty } }
    }

    static func portion(_ m: PlannedMeal, _ uid: String) -> Double { m.portions.first { $0.uid == uid }?.servings ?? 0 }

    static func day(_ now: Date, _ zone: TimeZone) -> DayKey {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        return DayKey(year: c.year!, month: c.month!, day: c.day!)!
    }

    /// Days since Monday.
    static func weekdayOffset(_ d: DayKey) -> Int {
        let n = DayKey(year: 2024, month: 1, day: 1)!.days(to: d)  // a Monday
        return ((n % 7) + 7) % 7
    }

    /// The cooked meal `m` is, or is eaten from.
    public static func cookedOf(_ plan: MealPlan, _ m: PlannedMeal) -> PlannedMeal? {
        guard let from = m.leftover else { return m }
        return plan.days.first { $0.day == from }?.meals.first { $0.leftover == nil && sameName($0.name) == sameName(m.name) }
    }

    /// A sum of servings' figures.
    struct Totals {
        var kcal = 0.0, proteinG = 0.0, fatG = 0.0

        func adding(_ f: MealFigures?, times k: Double = 1) -> Totals {
            guard let f else { return self }
            return Totals(kcal: kcal + f.kcal * k, proteinG: proteinG + f.proteinG * k, fatG: fatG + f.fatG * k)
        }
    }

    static func dayTotal(_ plan: MealPlan, _ d: PlanDay) -> Totals {
        d.meals.filter { !$0.childOnly }.reduce(Totals()) { $0.adding(cookedOf(plan, $1)?.per) }
    }

    static func personTotal(_ plan: MealPlan, _ d: PlanDay, _ uid: String) -> Totals {
        d.meals.reduce(Totals()) { $0.adding(cookedOf(plan, $1)?.per, times: portion($1, uid)) }
    }

    static func fromMacros(_ f: MealFigures) -> Double { 4 * f.proteinG + 4 * f.carbG + 9 * f.fatG + 2 * f.fibreG }

    static func holdsTogether(_ f: MealFigures) -> Bool {
        let diff = abs(f.kcal - fromMacros(f))
        return diff <= 30 || diff <= 0.25 * fromMacros(f)
    }

    static func round(_ v: Double) -> Int64 { Int64(v.rounded()) }
    static func n(_ v: Double) -> String { String(round(v)) }
    static func proteinMin(_ t: MealTargets) -> Int64 { max(round(Double(t.proteinAimLowG) * 0.9), t.proteinLowG) }
    static func proteinMax(_ t: MealTargets) -> Int64 { round(Double(t.proteinAimHighG) * 1.15) }
    static func fatMin(_ t: MealTargets) -> Int64 { round(Double(t.fatLowG) * 0.9) }
    static func fatMax(_ t: MealTargets) -> Int64 { round(Double(t.fatHighG) * 1.2) }

    /// `avoidSays`: whether a diet.avoid answer says anything.
    public static func avoidSays(_ answer: String?) -> Bool {
        guard let a = answer?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
        let bare = a.hasSuffix(".") || a.hasSuffix("!") ? String(a.dropLast()) : a
        return !["", "no", "none", "nothing", "n/a"].contains(bare)
    }

    /// `holdsTerm`: `name` holds `term` as a whole word, or a plural of it, with Dart's ASCII `\b`.
    public static func holdsTerm(_ name: String, _ term: String) -> Bool {
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var forms = [t]
        if t.hasSuffix("s") { forms.append(String(t.dropLast())) }
        if t.hasSuffix("es") { forms.append(String(t.dropLast(2))) }
        let hay = Array(name.lowercased().unicodeScalars)
        func wordAt(_ i: Int) -> Bool { i >= 0 && i < hay.count && isWord(hay[i]) }
        func at(_ i: Int, _ s: [Unicode.Scalar]) -> Bool { i + s.count <= hay.count && Array(hay[i..<(i + s.count)]) == s }
        for f in forms where f.unicodeScalars.count >= 3 {
            let needle = Array(f.unicodeScalars)
            guard hay.count >= needle.count else { continue }
            for i in 0...(hay.count - needle.count) where at(i, needle) {
                if wordAt(i - 1) == isWord(needle[0]) { continue }
                let end = i + needle.count
                for suffix in [["e", "s"], ["s"], []] as [[Unicode.Scalar]] where at(end, suffix) {
                    let last = suffix.last ?? needle[needle.count - 1]
                    if wordAt(end + suffix.count) != isWord(last) { return true }
                }
            }
        }
        return false
    }

    private static func isWord(_ s: Unicode.Scalar) -> Bool {
        let v = s.value
        return (v >= 0x30 && v <= 0x39) || (v >= 0x41 && v <= 0x5A) || (v >= 0x61 && v <= 0x7A) || v == 0x5F
    }
}
