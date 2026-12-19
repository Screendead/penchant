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
            return m.day >= first && m.day <= today && !(m.via == .tap && m.items.isEmpty)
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

    /// `{today, days, meals}`: totals from `FoodDay`, the one sum; a nutrient nobody gave is left out.
    static func meals(_ journal: JournalModel) -> AttachedPart? {
        let shown = recent(journal)
        guard !shown.isEmpty else { return nil }
        let today = journal.today
        var days: [WireValue] = []
        for back in stride(from: mealDays - 1, through: 1, by: -1) {
            let day = today.adding(days: -back)
            guard shown.contains(where: { $0.meal.day == day.text }) else { continue }
            days.append(dayFigures(journal.foodDay(day), keep: onLabel))
        }
        let value = WireValue.object([
            "today": dayFigures(journal.foodDay(today), keep: Nutrient.allCases),
            "days": .array(days),
            "meals": .array(shown.map { meal($0.id, $0.meal) }),
        ])
        let count = shown.count == 1 ? "1 meal" : "\(shown.count) meals"
        return AttachedPart(.food, value, count: "\(count) from the last \(mealDays) days")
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
                    return .object(i)
                }),
        ]
        if let time = m.time { o["time"] = .string(time) }
        return .object(o)
    }

    /// `{foods}`: the eighty most recently saved, newest first.
    static func foods(_ journal: JournalModel) -> AttachedPart? {
        let saved = Array(journal.coachState.foods.reversed().prefix(maxFoods))
        guard !saved.isEmpty else { return nil }
        let list = saved.map { f -> WireValue in
            var per100: [String: WireValue] = [:]
            for n in onLabel { if let v = f.per100.values[n] { per100[n.rawValue] = number(v) } }
            var o: [String: WireValue] = [
                "name": .string(String(f.name.prefix(maxName))), "unit": .string(f.unit.rawValue),
                "per100": .object(per100), "source": .string(f.source.rawValue),
            ]
            if let brand = f.brand { o["brand"] = .string(String(brand.prefix(maxBrand))) }
            if let v = f.serving { o["serving"] = number(v) }
            if let v = f.pack { o["pack"] = number(v) }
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

    /// Whole numbers stay whole; anything else to one decimal place.
    static func number(_ v: Double) -> WireValue {
        .number(v == v.rounded() ? v : (v * 10).rounded() / 10)
    }
}
