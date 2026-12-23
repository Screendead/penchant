import Foundation
import Testing
@testable import Engine
import Store

// A card that chance would draw is not drawn, and a real pattern still is.

private let today = DayKey(year: 2026, month: 12, day: 23)!
private let days = (0..<91).map { today.adding(days: $0 - 90) }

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

private func share(_ holds: (UInt64) -> Bool) -> Double { Double((1...200).filter { holds(UInt64($0)) }.count) / 200 }

@Test func aHabitWithNoWeekdayIsSeldomGivenOne() {
    #expect(share { ByChance(days, total: { [p = person($0)] in p[$0] ?? 0 }).weekdays != nil } <= 0.06)
}

@Test func aHabitOnFridaysAndSaturdaysIsGivenBoth() {
    let found = (1...200).compactMap { seed in
        ByChance(days, total: { [p = person(UInt64(seed), more: 2.6, on: { [4, 5].contains($0.weekdayIndex) })] in p[$0] ?? 0 }).weekdays
    }
    #expect(found.count >= 120)
    #expect(found.filter { $0 == [4, 5] }.count * 2 >= found.count)
}

@Test func twoThingsThatDoNotGoTogetherAreSeldomSetSideBySide() {
    #expect(share { seed in
        let other = person(seed + 1000)
        return ByChance(days, total: { [p = person(seed)] in p[$0] ?? 0 }).follows { other[$0] != nil }
    } <= 0.06)
}

@Test func twoThingsThatGoTogetherAre() {
    #expect(share { seed in
        let other = person(seed + 1000)
        return ByChance(days, total: { [p = person(seed, more: 2.4, on: { other[$0] != nil })] in p[$0] ?? 0 }).follows { other[$0] != nil }
    } >= 0.6)
}

/// Both rising through the quarter is no pattern: days swap places only within a week.
@Test func twoHabitsThatOnlyRoseTogetherAreNot() {
    #expect(share { seed in
        var random = SplitMix64(seed: seed)
        func rising() -> [DayKey: Double] {
            Dictionary(uniqueKeysWithValues: days.indices.map {
                (days[$0], Double.random(in: 0..<1, using: &random) < 0.1 + 0.8 * Double($0) / 90 ? 1 : 0)
            })
        }
        let a = rising(), b = rising()
        return ByChance(days, total: { a[$0] ?? 0 }).follows { b[$0] == 1 }
    } <= 0.06)
}
