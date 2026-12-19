import Foundation
import Store
import Testing

@testable import Engine

// No known-answer vector covers the day's totals or the meal guide; these cases are worked by hand from master's
// `NutrientTotals.of` and `nutritionFor`.

private func meal(_ day: String, time: String?, at: Int64, items: [(Double?, Double?, Double?, Bool)]) -> Meal {
    var o = JSONObject([
        "v": .int(1), "day": .string(day), "text": .string("x"), "at": .int(at),
        "items": .array(items.enumerated().map { i, item in
            var n = JSONObject()
            if let k = item.0 { n["kcal"] = .double(k) }
            if let p = item.1 { n["proteinG"] = .double(p) }
            if let f = item.2 { n["fatG"] = .double(f) }
            return .object(JSONObject([
                "name": .string("item \(i)"), "amount": .int(1), "unit": .string("serving"), "est": .bool(item.3),
                "nutrients": .object(n),
            ]))
        }),
    ])
    if let time { o["time"] = .string(time) }
    return Meal.read(.object(o))!
}

private func state(_ answers: [String: JSONValue]) -> CoachState {
    CoachState.read(.object(JSONObject([
        "v": .int(6), "rev": .int(1),
        "intake": .object(JSONObject([
            "answers": .object(JSONObject(entries: answers.sorted { $0.key < $1.key }.map { k, v in
                var a = JSONObject(["at": .int(1_765_000_000_000)])
                switch v {
                case .array: a["choices"] = v
                default: a["number"] = v
                }
                return (k, .object(a))
            })),
        ])),
    ])))
}

@Test func foodDaySumsOnlyItsDayAndLeavesTheUnknownOut() {
    let day = DayKey(year: 2026, month: 12, day: 19)!
    let meals = [
        meal("2026-12-19", time: nil, at: 3, items: [(nil, nil, 10, true)]),
        meal("2026-12-19", time: "08:10", at: 2, items: [(400, 0.1, nil, false), (nil, 0.2, nil, false)]),
        meal("2026-12-18", time: "20:00", at: 1, items: [(900, 50, 40, false)]),
    ]
    let d = FoodDay.of(meals, day: day)
    #expect(d.meals.map(\.time) == ["08:10", nil])
    #expect(d.totals[.kcal] == 400)
    #expect(d.totals[.proteinG] == 0.3)
    #expect(d.totals[.fatG] == 10)
    #expect(d.totals[.carbG] == nil)
    #expect(d.estimated == [.fatG])
    #expect(d.known[.kcal] == 0.33)
    #expect(d.known[.proteinG] == 0.67)
}

@Test func proteinAimWithoutAWeightIsRoughOnTheStandIn() {
    let g = MealGuide.of(FoodAnswers.of(CoachState.Intake(), weighIns: []))
    #expect(g.aim == ProteinAim(low: 80, high: 105, rough: true, floor: 78))
    #expect(g.protein.why?.hasPrefix("1.2–1.6 g per kg for health × 65 kg (a stand-in") == true)
}

@Test func losingFatWithLiftingUsesTheMuscleRange() {
    let a = FoodAnswers.of(state(["goals.look": .array([.string("Lose fat")])]).intake, weighIns: [], profileKg: 80)
    #expect(a.goal == .lose)
    let g = MealGuide.of(a)
    #expect(g.aim == ProteinAim(low: 150, high: 170, rough: false, floor: 128))
    #expect(g.protein.what == "Protein: at least 128 g a day, aiming for 150–170 g.")
}

@Test func breastfeedingAddsTheMilkAndRaisesTheFloor() {
    let s = state([
        "body.pregnancy": .array([.string("I had a baby in the last year")]),
        "body.feeding": .array([.string("Yes, only breast milk")]),
        "body.weight": .int(62), "diet.meals": .int(3),
    ])
    let g = MealGuide.of(FoodAnswers.of(s.intake, weighIns: []))
    #expect(g.aim == ProteinAim(low: 95, high: 120, rough: false, floor: 81))
    #expect(g.items[1].what == "Over 3 meals, about 30–40 g in each.")
}

@Test func theLatestWeighInOutranksTheAnswer() {
    let s = state(["body.weight": .int(90), "body.sex": .array([.string("Male")]),
                   "body.pregnancy": .array([.string("Pregnant: third trimester")])])
    let w = [WeighIn.read(JSONObject(["at": .int(1), "kg": .int(70)]))!, WeighIn.read(JSONObject(["at": .int(2), "kg": .int(72)]))!]
    let a = FoodAnswers.of(s.intake, weighIns: w)
    #expect(a.bodyKg == 72)
    #expect(a.trimester == nil)
}
