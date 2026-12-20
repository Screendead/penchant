import Foundation
import Testing

@testable import Engine
import Store

// fixtures/known-answers/34-eating-clock.json against master's `eating_clock.dart`. No meal there falls from 04:00
// to 04:59, where the rebuild's 05:00 and master's 04:00 differ. The weekend interval is a bootstrap the rebuild
// cannot replay, so its value and counts are exact and the interval is checked by its properties.

private let url = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("fixtures/known-answers/34-eating-clock.json")

private let zone = TimeZone(identifier: "Europe/London")!

private func cases(_ part: String) throws -> [JSONObject] {
    guard case .object(let top) = try JSON.decode(Data(contentsOf: url)), case .array(let all)? = top["cases"] else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return all.compactMap { $0.object }.filter { $0["part"]?.string == part }
}

private func numbers(_ v: JSONValue?) -> [Double] { v?.array?.compactMap(\.number) ?? [] }

private func meal(day: String, time: String?, atMs: Int64, via: String? = nil, items: Bool = false) -> Meal {
    var o = JSONObject(["v": .int(1), "day": .string(day), "text": .string("meal"), "at": .int(atMs)])
    if let time { o["time"] = .string(time) }
    if let via { o["via"] = .string(via) }
    o["items"] = .array(
        items ? [.object(JSONObject(["name": .string("toast"), "amount": .int(1), "unit": .string("serving")]))] : [])
    return Meal.read(.object(o))!
}

@Suite struct EatingClockTests {
    @Test func theCircularStatisticsMatchDart() throws {
        let all = try cases("circular")
        #expect(all.count == 7)
        for c in all {
            let xs = numbers(c["minutes"])
            #expect(EatingClock.circularMean(xs) == c["mean"]?.number, "mean \(xs)")
            #expect(EatingClock.circularSd(xs) == c["sd"]?.number, "sd \(xs)")
            if let median = c["median"]?.number { #expect(EatingClock.circularMedian(xs) == median, "median \(xs)") }
        }
        for c in try cases("wrap") {
            #expect(EatingClock.wrapMinutes(c["minutes"]!.number!) == c["wrapped"]?.number)
        }
    }

    @Test func eachClockMatchesDart() throws {
        let all = try cases("clock")
        #expect(all.count == 7)
        for c in all {
            let name = c["name"]!.string!
            let meals = c["meals"]!.array!.compactMap(\.object).map { m in
                meal(day: m["day"]!.string!, time: m["time"]?.string, atMs: Int64(m["atMs"]!.number!), via: m["via"]?.string)
            }
            let today = DayKey(parsing: c["today"]!.string!)!
            let clock = EatingClock.of(meals, today: today, zone: zone)
            let days = c["days"]!.array!.compactMap(\.object)
            #expect(clock.days.map(\.day.text) == days.map { $0["day"]!.string! }, "\(name) days")
            #expect(clock.days.map { $0.minutes.map(Double.init) } == days.map { numbers($0["minutes"]) }, "\(name) minutes")
            #expect(clock.countedDays == Int(c["countedDays"]!.number!), "\(name) counted")
            #expect(clock.weekendDays == Int(c["weekendDays"]!.number!), "\(name) weekend days")
            #expect(clock.weekdays == Int(c["weekdays"]!.number!), "\(name) weekdays")
            if case .object(let u)? = c["usual"] {
                let usual = try #require(clock.usual, "\(name) usual")
                #expect(usual.first == u["first"]?.number, "\(name) first \(usual.first)")
                #expect(usual.last == u["last"]?.number, "\(name) last \(usual.last)")
                #expect(usual.window == u["window"]?.number, "\(name) window")
                #expect(usual.moves == u["moves"]?.number, "\(name) moves \(usual.moves)")
            } else {
                #expect(clock.usual == nil, "\(name) usual")
            }
            if case .object(let w)? = c["weekend"] {
                let spread = try #require(clock.weekend, "\(name) weekend")
                #expect(spread.value == w["value"]?.number, "\(name) weekend value")
                #expect(spread.low <= spread.high)
                // Master's interval, and the rebuild's, sit round the value.
                #expect(abs(spread.low - w["low"]!.number!) < 15 && abs(spread.high - w["high"]!.number!) < 15, "\(name)")
            } else {
                #expect(clock.weekend == nil, "\(name) weekend")
            }
        }
    }

    @Test func aClearWeekendShowsAndAnEvenOneDoesNot() throws {
        let all = Dictionary(uniqueKeysWithValues: try cases("clock").map { ($0["name"]!.string!, $0) })
        func clock(_ name: String) -> EatingClock {
            let c = all[name]!
            let meals = c["meals"]!.array!.compactMap(\.object).map { m in
                meal(day: m["day"]!.string!, time: m["time"]?.string, atMs: Int64(m["atMs"]!.number!), via: m["via"]?.string)
            }
            return EatingClock.of(meals, today: DayKey(parsing: c["today"]!.string!)!, zone: zone)
        }
        #expect(clock("five-weeks-weekends-later").weekendShift == 97)
        #expect(clock("five-weeks-weekends-the-same").weekendShift == nil)
        // The same meals give the same line on every open.
        #expect(clock("late-nights-gaps-and-one-meal-days") == clock("late-nights-gaps-and-one-meal-days"))
    }

    @Test func aMealBeforeFiveBelongsToTheEveningBefore() {
        let clock = EatingClock.of(
            [meal(day: "2026-01-11", time: "04:30", atMs: 0), meal(day: "2026-01-10", time: "19:00", atMs: 0)],
            today: DayKey(parsing: "2026-01-12")!, zone: zone)
        #expect(clock.days.first { $0.day.text == "2026-01-10" }?.minutes == [19 * 60, 28 * 60 + 30])
        #expect(clock.days.first { $0.day.text == "2026-01-11" }?.minutes == [])
    }

    @Test func lateNightsCountTheLoggedNightsOfTheLastFourWeeks() {
        var meals: [Meal] = []
        let today = DayKey(parsing: "2026-02-10")!
        for ago in 1...40 where ago % 5 != 0 {
            let day = today.adding(days: -ago).text
            meals.append(meal(day: day, time: "08:00", atMs: 0))
            meals.append(meal(day: day, time: ago % 4 == 0 ? "22:00" : "21:59", atMs: 0))
        }
        // After midnight, in the evening before's window.
        meals.append(meal(day: today.adding(days: -1).text, time: "01:10", atMs: 0))
        // Today's and a settled tap's meals never count.
        meals.append(meal(day: today.text, time: "23:00", atMs: 0))
        meals.append(meal(day: today.adding(days: -5).text, time: "23:30", atMs: 0, via: "tap"))
        let clock = EatingClock.of(meals, today: today, zone: zone)
        #expect(clock.nights == 28 - 5)
        // Days 4, 8, …, 28 ago at 22:00, minus 20 (a gap), plus the night of day 2 ago.
        #expect(clock.lateNights == 6 + 1)
    }

    @Test func aTapWithFoodCounts() {
        let clock = EatingClock.of(
            [meal(day: "2026-01-10", time: "23:30", atMs: 0, via: "tap", items: true)],
            today: DayKey(parsing: "2026-01-12")!, zone: zone)
        #expect(clock.days.last?.minutes == [23 * 60 + 30])
    }
}
