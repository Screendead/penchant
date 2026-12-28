import CoachPhone
import Engine
import Foundation
import Store

/// What the coach is sent of food, in the frozen coach's shapes (`lib/train/coach/food_request.dart`), each under
/// the Food tick: the client drops a part whose area is not ticked.
@MainActor enum FoodParts {
    static let mealDays = 7
    static let maxMeals = 60
    static let maxFoods = 80
    static let maxText = 300
    static let maxName = 60
    static let maxBrand = 40
    /// The frozen request's per-item nutrients beyond energy and protein, sent only when above 0.
    static let extraNutrients: [Nutrient] = [.caffeineMg, .alcoholG, .creatineG]
    /// What a label prints, for the days before today and a saved food's figures.
    static let onLabel: [Nutrient] = [.kcal, .fatG, .satFatG, .carbG, .sugarG, .fibreG, .proteinG, .saltG]

    /// The last seven days' meals, oldest first by day and time, the newest sixty. A tap with no items is settled
    /// and never shown, as in the frozen app.
    static func recent(_ journal: JournalModel) -> [(id: String, meal: Meal)] {
        let first = journal.today.adding(days: -(mealDays - 1)).text
        let today = journal.today.text
        let shown = journal.meals.filter { entry in
            let m = entry.meal
            return m.day >= first && m.day <= today && !(m.via == .tap && m.items.isEmpty) && !keptBack(m, journal)
        }
        let sorted = shown.enumerated().sorted { a, b in
            let x = "\(a.element.meal.day) \(a.element.meal.time ?? "~")"
            let y = "\(b.element.meal.day) \(b.element.meal.time ?? "~")"
            if x != y { return x < y }
            return a.element.meal.atMs != b.element.meal.atMs
                ? a.element.meal.atMs < b.element.meal.atMs : a.offset < b.offset
        }.map(\.element)
        return Array(sorted.suffix(maxMeals))
    }

    /// They did not tell it to the coach, and it counts as a habit whose taps they keep to themselves (`keptBack`).
    static func keptBack(_ m: Meal, _ journal: JournalModel) -> Bool {
        let kept = journal.coachState.unshared
        return m.via != nil && !kept.isEmpty && m.items.contains { ($0.counts ?? []).contains { kept.contains($0.habit) } }
    }

    /// A day's totals over what the coach is shown, and whether that leaves something out. Its caffeine and alcohol are the
    /// Food page's: with a drink logged as a habit alone, by the habit's strength.
    private static func shownDay(_ day: DayKey, keep: [Nutrient], _ journal: JournalModel) -> WireValue {
        let kept = journal.coachState.unshared
        let all = journal.meals.map(\.meal).filter { $0.day == day.text }, shown = all.filter { !keptBack($0, journal) }
        let food = shown.count < all.count ? FoodDay.of(shown, day: day) : journal.foodDay(day)
        let logged = journal.entries(on: day), shared = logged.filter { !kept.contains($0.viceID) }
        guard case .object(var o) = dayFigures(food, keep: keep), case .object(var totals)? = o["totals"] else { return .object([:]) }
        var partial = shown.count < all.count
        for n in [Nutrient.caffeineMg, .alcoholG] where keep.contains(n) {
            let v = journal.withHabits(n, food: food.totals[n], entries: shared)
            if journal.withHabits(n, food: food.totals[n], entries: logged) != v { partial = true }
            if let v { totals[n.rawValue] = number(n == .alcoholG ? v * FigureStrength.gramsPerUkUnit : v) }
        }
        o["totals"] = .object(totals)
        if partial { o["leavesSomethingOut"] = .bool(true) }
        return .object(o)
    }

    /// `{today, days, meals}`: totals from `FoodDay`, the one sum; a nutrient nobody gave is left out.
    static func meals(_ journal: JournalModel) -> AttachedPart? {
        let shown = recent(journal)
        guard !shown.isEmpty else { return nil }
        let today = journal.today
        var days: [WireValue] = []
        for back in stride(from: mealDays - 1, through: 1, by: -1) {
            let day = today.adding(days: -back)
            guard shown.contains(where: { $0.meal.day == day.text }) else { continue }
            days.append(shownDay(day, keep: ofFood, journal))
        }
        let value = WireValue.object([
            "today": shownDay(today, keep: Nutrient.allCases, journal),
            "days": .array(days),
            "meals": .array(shown.map { meal($0.id, $0.meal) }),
        ])
        let count = shown.count == 1 ? "1 meal" : "\(shown.count) meals"
        return AttachedPart(.food, value, count: "\(count) from the last \(mealDays) days")
    }

    /// Today at a glance: the totals so far, the aim and how many meals.
    static func today(_ journal: JournalModel) -> AttachedPart? {
        let day = journal.foodDay(journal.today)
        guard case .object(var o) = shownDay(journal.today, keep: ofFood, journal) else { return nil }
        o["meals"] = .number(Double(day.meals.count))
        if let aim = aim(journal) { o["aim"] = aim.value }
        return AttachedPart(.food, .object(o), count: "today's food")
    }

    /// The week's list: what the plan still needs and what was added by hand.
    static func shopping(_ journal: JournalModel) -> AttachedPart? {
        let list = journal.shoppingList
        let lines = (list.buy + list.check).map { line -> WireValue in
            var o: [String: WireValue] = [
                "id": .string(line.id), "name": .string(line.name), "by": .string(line.byHand ? "hand" : "plan"),
                "ticked": .bool(line.ticked),
            ]
            if let need = line.need, let unit = line.measure?.kitchen {
                o["amount"] = number(need)
                o["unit"] = .string(unit.rawValue)
            }
            return .object(o)
        }
        guard !lines.isEmpty else { return nil }
        return AttachedPart(.food, .array(lines), count: lines.count == 1 ? "1 shopping line" : "\(lines.count) shopping lines")
    }

    static func dayFigures(_ day: FoodDay, keep: [Nutrient]) -> WireValue {
        var totals: [String: WireValue] = [:]
        for n in keep { if let v = day.totals[n] { totals[n.rawValue] = number(v) } }
        var o: [String: WireValue] = ["date": .string(day.day.text), "totals": .object(totals)]
        let estimated = keep.filter { day.estimated.contains($0) && day.totals[$0] != nil }
        if !estimated.isEmpty { o["estimated"] = .array(estimated.map { .string($0.rawValue) }) }
        return .object(o)
    }

    /// One meal by its id, which a reply's `meal.fix`, `meal.delete` and `meal` block name.
    static func meal(_ id: String, _ m: Meal) -> WireValue {
        var o: [String: WireValue] = [
            "id": .string(id), "day": .string(m.day), "text": .string(String(m.text.prefix(maxText))),
            "items": .array(
                m.items.map { item in
                    var i: [String: WireValue] = [
                        "name": .string(String(item.name.prefix(maxName))), "amount": number(item.amount),
                        "unit": .string(item.unit.rawValue), "est": .bool(item.est),
                    ]
                    if let v = item.nutrients.values[.kcal] { i["kcal"] = number(v) }
                    if let v = item.nutrients.values[.proteinG] { i["proteinG"] = number(v) }
                    for n in extraNutrients {
                        if let v = item.nutrients.values[n], v > 0 { i[n.rawValue] = number(v) }
                    }
                    if m.via != nil { i["tap"] = .bool(true) }
                    if item.isCounted {
                        i["counts"] = .array((item.counts ?? []).map {
                            .object(["habitId": .string($0.habit), "quantity": number($0.amount), "entryId": .string($0.entry)])
                        })
                    }
                    return .object(i)
                }),
        ]
        if let time = m.time { o["time"] = .string(time) }
        return .object(o)
    }

    /// A saved food's own figures, as a label prints them, with what a drink or a supplement is logged for.
    static let ofFood = onLabel + extraNutrients

    /// `{foods}`: the eighty most recently saved, newest first, each with what one of it counts as.
    static func foods(_ journal: JournalModel) -> AttachedPart? {
        let saved = Array(journal.coachState.foods.reversed().prefix(maxFoods))
        guard !saved.isEmpty else { return nil }
        let list = saved.map { f -> WireValue in
            var per100: [String: WireValue] = [:]
            for n in ofFood { if let v = f.per100.values[n], onLabel.contains(n) || v > 0 { per100[n.rawValue] = .number((v * 100).rounded() / 100) } }
            var o: [String: WireValue] = [
                "name": .string(String(f.name.prefix(maxName))), "unit": .string(f.unit.rawValue),
                "per100": .object(per100), "source": .string(f.source.rawValue),
            ]
            if let brand = f.brand { o["brand"] = .string(String(brand.prefix(maxBrand))) }
            if let v = f.serving { o["serving"] = number(v) }
            if let v = f.pack { o["pack"] = number(v) }
            if let c = f.counts, !c.habits.isEmpty {
                o["counts"] = .object(["size": number(c.size), "habits": .array(c.habits.map { .object(["habitId": .string($0.habit), "quantity": number($0.amount)]) })])
            }
            return .object(o)
        }
        let count = saved.count == 1 ? "1 saved food" : "\(saved.count) saved foods"
        return AttachedPart(.food, .object(["foods": .array(list)]), count: count)
    }

    /// `{proteinG: {low, high}, rough}`; nil until the guide has an aim.
    static func aim(_ journal: JournalModel) -> AttachedPart? {
        let answers = FoodAnswers.of(journal.appState.intake, weighIns: journal.weighIns.map(\.weighIn))
        guard let aim = ProteinAim.of(answers) else { return nil }
        let value = WireValue.object([
            "proteinG": .object(["low": .number(Double(aim.low)), "high": .number(Double(aim.high))]),
            "rough": .bool(aim.rough),
        ])
        return AttachedPart(.food, value, count: "your protein aim")
    }

    static let maxKitchen = 200
    static let maxShops = 10
    static let maxChildren = 4

    /// `{items, plans, shops}`: the kitchen by id; this week's and next week's planned meals with the ids `mealPlan.had`,
    /// `mealPlan.setCook`, `child.offMeals` and a replacing `mealPlan.editMeal` name; and what the latest shops cost.
    /// Nil when all are empty.
    static func kitchen(_ journal: JournalModel) -> AttachedPart? {
        let items = journal.kitchen.prefix(maxKitchen).map { entry -> WireValue in
            let item = entry.item
            var o: [String: WireValue] = [
                "id": .string(entry.id), "name": .string(item.name), "place": .string(item.place.rawValue),
            ]
            if let amount = item.amount, let unit = item.unit {
                o["amount"] = number(amount)
                o["unit"] = .string(unit.rawValue)
            }
            if item.opened { o["opened"] = .bool(true) }
            if let useBy = item.useBy { o["useBy"] = .string(useBy) }
            return .object(o)
        }
        let aliases = CoachAliases(journal)
        let monday = journal.today.monday
        let plans = [monday, monday.adding(days: 7)].compactMap { journal.mealPlan(weekOf: $0) }.map { plan -> WireValue in
            let meals = plan.value.days.flatMap { day in
                day.meals.map { meal -> WireValue in
                    let ref = PlannedMealRef(week: plan.value.weekStart, day: day.day, slot: meal.slot, name: meal.name)
                    var o: [String: WireValue] = [
                        "day": .string(day.day), "slot": .string(meal.slot.rawValue), "name": .string(meal.name),
                        "mealID": .string(ref.id),
                    ]
                    if meal.made != nil { o["had"] = .bool(true) }
                    if meal.leftover != nil { o["leftover"] = .bool(true) }
                    let kids = meal.children.compactMap { aliases.alias($0.id) }
                    if !kids.isEmpty { o["children"] = .array(kids.map(WireValue.string)) }
                    return .object(o)
                }
            }
            return .object(["planID": .string(plan.id), "weekStart": .string(plan.value.weekStart), "meals": .array(meals)])
        }
        let shops = journal.shops.prefix(maxShops).map { s -> WireValue in
            .object([
                "id": .string(s.id), "at": TalkParts.local(Date(timeIntervalSince1970: Double(s.entry.atMs) / 1000), journal),
                "total": .number(s.entry.total), "currency": .string(s.entry.currency),
            ])
        }
        guard !items.isEmpty || !plans.isEmpty || !shops.isEmpty else { return nil }
        let count = items.count == 1 ? "1 kitchen item" : "\(items.count) kitchen items"
        return AttachedPart(.food, .object(["items": .array(items), "plans": .array(plans), "shops": .array(shops)]),
            count: plans.isEmpty ? count : "\(count) and the plan")
    }

    /// `{members, children}`: who eats, by the names in `CoachAliases`: members as `you` and `partner`, a child as
    /// `c<n>` with age in months, their name only when their page lets the coach see it; their allergies by name, so
    /// no plan offers one.
    static func household(_ journal: JournalModel) -> AttachedPart? {
        let aliases = CoachAliases(journal)
        let kids = journal.children.prefix(maxChildren)
        guard aliases.partnerID != nil || !kids.isEmpty else { return nil }
        let members: [WireValue] =
            aliases.partnerID == nil
            ? []
            : [
                .object(["id": .string(CoachAliases.you), "name": .string("You")]),
                .object(["id": .string(CoachAliases.partner), "name": .string("Partner")]),
            ]
        let children = kids.compactMap { child -> WireValue? in
            guard let alias = aliases.alias(child.id) else { return nil }
            let c = child.value
            var o: [String: WireValue] = [
                "id": .string(alias), "ageMonths": .number(Double(journal.ageMonths(c.born))),
                "eats": .bool(c.eats), "allergies": .array(c.allergies.map { .string($0.name) }),
            ]
            if c.nameToCoach { o["name"] = .string(c.name) }
            if let texture = c.texture { o["texture"] = .string(texture.rawValue) }
            if let dislikes = c.dislikes { o["dislikes"] = .string(dislikes) }
            return .object(o)
        }
        let count = children.count == 1 ? "1 child" : "\(children.count) children"
        return AttachedPart(
            .food, .object(["members": .array(members), "children": .array(children)]),
            count: members.isEmpty ? count : "the household and \(count)")
    }

    /// Whole numbers stay whole; anything else to one decimal place.
    static func number(_ v: Double) -> WireValue {
        .number(v == v.rounded() ? v : (v * 10).rounded() / 10)
    }
}
