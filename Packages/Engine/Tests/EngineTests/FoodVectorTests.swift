import Foundation
import Store
import Testing

@testable import Engine

// fixtures/known-answers/31-foods.json, made by the frozen app (README, "Session engine and foods"). The saved
// foods' parts are checked in Packages/Store's ActionsTests, where their rules live.

private let foodCases: [JSONObject] = ((try? TrainingVectors.load("31-foods")) ?? []).compactMap(\.object)

private func foodPart(_ name: String) -> [JSONObject] { foodCases.filter { $0["part"]?.string == name } }

@Test func dayTotalsMatchTheFrozenApp() throws {
    let all = foodPart("dayTotals")
    #expect(all.count == 8)
    for c in all {
        let name = c["name"]!.string!
        let day = try #require(DayKey(parsing: c["day"]!.string!))
        let meals = try c["meals"]!.array!.map { try #require(Meal.read($0), "\(name): meal") }
        let d = FoodDay.of(meals, day: day)
        let totals = JSONValue.object(JSONObject(entries: Nutrient.allCases.compactMap { n in
            d.totals[n].map { (n.rawValue, .double($0)) }
        }))
        let known = JSONValue.object(JSONObject(entries: Nutrient.allCases.compactMap { n in
            d.known[n].map { (n.rawValue, .double($0)) }
        }))
        let t = numericDifference(totals, c["totals"]!)
        #expect(t == nil, "\(name): totals\(t ?? "")")
        let k = numericDifference(known, c["known"]!)
        #expect(k == nil, "\(name): known\(k ?? "")")
    }
}

// The three lines `MealGuide` words for the switch build: in place of Train's settings, of the coach's meal plan,
// and "If you lift" for a guide shown with no training profile.
private func switchBuildLine(frozen: String?) -> Bool {
    guard let frozen else { return false }
    return frozen.contains("Train’s settings") || frozen.contains("The coach plans your meals")
        || frozen.hasPrefix("You lift:")
}

@Test func mealGuideMatchesTheFrozenApp() throws {
    let all = foodPart("guide")
    #expect(all.count == 16)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/London")!
    let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 12))!
    for c in all {
        let name = c["name"]!.string!
        let state = CoachState.read(.object(JSONObject(["v": .int(6), "intake": c["intake"]!])))
        let answers = FoodAnswers.of(
            state.intake, weighIns: [], profileKg: c["profileKg"]?.number, birthYear: c["birthYear"]?.int.map(Int.init),
            now: now, calendar: calendar)
        let g = MealGuide.of(answers, strengthDay: c["strengthDay"]!.bool!)
        #expect(g.goal.rawValue == c["goal"]!.string!, "\(name): goal")
        #expect(g.aim.floor == Int(c["proteinLowG"]!.int!), "\(name): floor")
        #expect(g.aim.low == Int(c["proteinAimLowG"]!.int!), "\(name): aim low")
        #expect(g.aim.high == Int(c["proteinAimHighG"]!.int!), "\(name): aim high")
        #expect(g.fatLow == Int(c["fatLowG"]!.int!), "\(name): fat low")
        #expect(g.fatHigh == Int(c["fatHighG"]!.int!), "\(name): fat high")
        #expect(g.caveat == c["caveat"]?.string, "\(name): caveat")
        let want = c["items"]!.array!.compactMap(\.object)
        #expect(g.items.map(\.topic.rawValue) == want.map { $0["topic"]!.string! }, "\(name): topics")
        for (got, w) in zip(g.items, want) {
            let topic = "\(name) \(got.topic.rawValue)"
            for (field, value) in [
                ("what", got.what), ("why", got.why), ("does", got.does), ("wont", got.wont),
                ("evidence", got.evidence),
            ] as [(String, String?)] {
                let expected = w[field]?.string
                if switchBuildLine(frozen: expected) { continue }
                #expect(value == expected, "\(topic): \(field)\n got \(value ?? "nil")\nwant \(expected ?? "nil")")
            }
            #expect(got.taken?.rawValue == w["taken"]?.string, "\(topic): taken")
        }
    }
}
