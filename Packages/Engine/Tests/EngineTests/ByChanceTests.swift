import Foundation
import Testing
@testable import Engine
import Store

// A card that chance would draw is not drawn, and a real pattern still is.

private let days = (0..<91).map { insightsToday.adding(days: $0 - 90) }

/// A made-up person who logs on a share of days, then several at a time, `more` times as often on the days picked.
private func person(_ seed: UInt64, more: Double = 1, on picked: (DayKey) -> Bool = { _ in false }) -> [DayKey: Double] {
    var random = SplitMix64(seed: seed)
    var out: [DayKey: Double] = [:]
    for day in days where Double.random(in: 0..<1, using: &random) < 0.35 * (picked(day) ? more : 1) {
        var n = 1.0
        while Double.random(in: 0..<1, using: &random) < 0.65 { n += 1 }
        out[day] = n
    }
    return out
}

private func chance(_ a: [DayKey: Double]) -> ByChance { ByChance(days, total: { a[$0] ?? 0 }) }

@Test func chanceIsAsOftenAsItSays() {
    let alone = (UInt64(1)...150).map { chance(person($0)).weekdays.chance }
    let beside = (UInt64(1)...150).map { seed in chance(person(seed)).follows { [o = person(seed + 1000)] in o[$0] != nil } }
    for seen in [alone, beside] {
        #expect(seen.filter { $0 <= 0.05 }.count <= 15)
        #expect(seen.filter { $0 <= 0.01 }.count <= 5)
    }
}

@Test func fridaysAndSaturdaysAreBothNamed() {
    let found = (UInt64(1)...60).map { chance(person($0, more: 2.6, on: { [4, 5].contains($0.weekdayIndex) })).weekdays }.filter { $0.chance <= 0.02 }
    #expect(found.count >= 36)
    #expect(found.filter { $0.days == [4, 5] }.count * 2 >= found.count)
}

/// Both rising through the quarter is no pattern: days swap places only within a week.
@Test func twoHabitsThatOnlyRoseTogetherAreNoPattern() {
    let seen = (UInt64(1)...150).map { seed -> Double in
        var random = SplitMix64(seed: seed)
        func rising() -> [DayKey: Double] {
            Dictionary(uniqueKeysWithValues: days.indices.map {
                (days[$0], Double.random(in: 0..<1, using: &random) < 0.1 + 0.8 * Double($0) / 90 ? 1 : 0)
            })
        }
        let a = rising(), b = rising()
        return chance(a).follows { b[$0] == 1 }
    }
    #expect(seen.filter { $0 <= 0.05 }.count <= 15)
}

/// Five habits, four words and four foods, none to do with another; with `linked`, the second habit follows the first.
private func journal(_ seed: UInt64, linked: Bool = false) -> InsightsInput {
    let ids = ["a", "b", "c", "d", "e"]
    let first = person(seed * 100)
    var uses: [HabitUse] = []
    for (k, id) in ids.enumerated() {
        let made = k == 0 ? first : person(seed * 100 + UInt64(k), more: linked && k == 1 ? 2.8 : 1, on: { first[$0] != nil })
        for (day, n) in made { uses += (0..<Int(n)).map { _ in HabitUse(habitID: id, at: insightsWhen(day, 20), measure: 1) } }
    }
    let words = (10..<14).flatMap { k in person(seed * 100 + UInt64(k)).keys.map { MoodMoment(at: insightsWhen($0, 21), words: ["w\(k)"]) } }
    let foods = (20..<24).flatMap { k in person(seed * 100 + UInt64(k)).keys.map { MealMoment(at: insightsWhen($0, 19), kinds: ["f\(k)"]) } }
    return InsightsInput(
        today: insightsToday,
        journal: JournalDays(
            dayModel: insightsZone,
            habits: ids.map { HabitInfo(id: $0, createdAt: insightsWhen(days[0], 7), archived: false) }, uses: uses),
        moods: words, meals: foods, habitNames: Dictionary(uniqueKeysWithValues: ids.map { ($0, $0) }))
}

private func claims(_ input: InsightsInput) -> [Description] {
    input.descriptions().filter { d in
        switch d.kind {
        case .hours, .triggerShare: false
        default: true
        }
    }
}

@Test func aJournalWithNothingInItSeldomShowsAPattern() {
    #expect((UInt64(1)...40).filter { !claims(journal($0)).isEmpty }.count <= 8)
}

@Test func aRealLinkIsShownAmongEverythingElse() {
    let made = (UInt64(1)...20).map { claims(journal($0, linked: true)) }
    #expect(made.filter { $0.contains { $0.habitID == "b" && $0.kind == .withHabit("a") } }.count >= 12)
}
