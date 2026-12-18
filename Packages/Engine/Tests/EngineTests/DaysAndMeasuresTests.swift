import Foundation
import Testing
import Engine
import Store

// The vectors come from the frozen Flutter app (fixtures/known-answers/README.md). Every case must be checked: a
// case this test cannot classify fails rather than being skipped.

private let vectorURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("fixtures/known-answers/11-days-and-measures.json")

private struct Vectors {
    let zone: String
    let cases: [[String: Any]]
    let raw: String

    init() throws {
        let data = try Data(contentsOf: vectorURL)
        raw = String(decoding: data, as: UTF8.self)
        let top = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        zone = try #require(top["zone"] as? String)
        cases = try #require(top["cases"] as? [[String: Any]])
    }

    /// The number token as written for `key` in the case `name`. Foundation's JSON types do not keep `1` and `1.0`
    /// apart, and the vectors pin that difference, so the text is read directly.
    func token(_ key: String, in name: String) throws -> String {
        let start = try #require(raw.range(of: "\"name\": \"\(name)\""))
        let rest = raw[start.upperBound...]
        let end = rest.range(of: "\"name\":")?.lowerBound ?? rest.endIndex
        let body = rest[..<end]
        let keyRange = try #require(body.range(of: "\"\(key)\": "))
        return String(body[keyRange.upperBound...].prefix { $0 != "," && $0 != "\n" })
    }
}

private func isWholeToken(_ token: String) -> Bool {
    !token.isEmpty && token.drop(while: { $0 == "-" }).allSatisfy(\.isNumber)
}

private func measure(token: String) throws -> Measure {
    if isWholeToken(token) { return .whole(try #require(Int(token))) }
    return .fine(try #require(Double(token)))
}

private func optionalAmount(_ token: String) throws -> Double? {
    if token == "null" { return nil }
    let parsed: Double? = Double(token)
    return try #require(parsed)
}

private func checkDay(_ model: DayModel, _ day: DayKey, _ c: [String: Any], _ name: String) throws {
    #expect(day.text == c["dayKey"] as? String, "\(name): day key")
    let epochMs = try #require((c["epochMs"] as? NSNumber)?.int64Value)
    #expect(Int64((model.start(of: day).timeIntervalSince1970 * 1000).rounded()) == epochMs, "\(name): epochMs")
    #expect(model.offsetMinutes(at: day) == (c["offsetMinutes"] as? Int), "\(name): offset")
}

@Test func everyDaysAndMeasuresVectorHolds() throws {
    let vectors = try Vectors()
    let model = DayModel(timeZone: try #require(TimeZone(identifier: vectors.zone)))
    #expect(vectors.cases.count == 35)
    for c in vectors.cases {
        let name = try #require(c["name"] as? String)
        if let from = c["from"] as? String, let to = c["to"] as? String {
            let a = try #require(DayKey(parsing: from)), b = try #require(DayKey(parsing: to))
            #expect(a.days(to: b) == c["days"] as? Int, "\(name)")
            #expect(b.days(to: a) == -(c["days"] as! Int), "\(name): reversed")
        } else if let from = c["from"] as? String {
            let days = try #require(c["days"] as? Int)
            try checkDay(model, try #require(DayKey(parsing: from)).adding(days: days), c, name)
        } else if let utcMs = (c["utcMs"] as? NSNumber)?.int64Value {
            let instant = Date(timeIntervalSince1970: Double(utcMs) / 1000)
            try checkDay(model, model.day(containing: instant), c, name)
        } else if let input = c["input"] as? String {
            let parsed = DayKey(parsing: input)
            if let expected = c["parsed"] as? [String: Any] {
                try checkDay(model, try #require(parsed, "\(name)"), expected, name)
            } else {
                #expect(parsed == nil, "\(name): must be refused")
            }
        } else if c["measure"] != nil {
            let quantity = try #require(c["quantity"] as? Int)
            let amountToken = try vectors.token("amount", in: name)
            let amount = try optionalAmount(amountToken)
            let expected = try measure(token: vectors.token("measure", in: name))
            #expect(Measure(quantity: quantity, amount: amount) == expected, "\(name)")
        } else if c["value"] != nil {
            let value = try measure(token: vectors.token("value", in: name))
            let amountToken = try vectors.token("amount", in: name)
            let expected = StoredMeasure(
                quantity: try #require(c["quantity"] as? Int),
                amount: try optionalAmount(amountToken))
            #expect(value.stored() == expected, "\(name)")
        } else if let text = c["text"] as? String {
            let bound: TextBound = switch name.prefix(while: { $0 != "-" }) {
            case "name": .habitName
            case "unit": .unitLabel
            case "note": .note
            case "trigger": .trigger
            default: throw UnknownCase(name: name)
            }
            #expect(text.utf16.count == c["utf16Length"] as? Int, "\(name): length")
            #expect(bound.accepts(text) == c["accepted"] as? Bool, "\(name)")
        } else {
            throw UnknownCase(name: name)
        }
    }
}

private struct UnknownCase: Error { let name: String }

// The late-night rule has no vector; these pin Dart's lateDayOf (lib/insights/daily_series.dart).
@Test func lateNightBelongsToTheEveningBefore() throws {
    let model = DayModel(timeZone: try #require(TimeZone(identifier: "Europe/London")))
    func at(_ day: String, _ hour: Int, _ minute: Int = 0) throws -> Date {
        model.start(of: try #require(DayKey(parsing: day))).addingTimeInterval(Double(hour * 3600 + minute * 60))
    }
    #expect(model.lateDay(of: try at("2026-06-10", 4, 59)).text == "2026-06-09")
    #expect(model.lateDay(of: try at("2026-06-10", 5)).text == "2026-06-10")
    #expect(model.lateDay(of: try at("2026-06-10", 23, 59)).text == "2026-06-10")
    #expect(model.lateDay(of: try at("2027-01-01", 0, 30)).text == "2026-12-31")
    // 29 March 2026 is 23 hours long: 04:30 local is 03:30 after midnight.
    #expect(model.lateDay(of: try at("2026-03-29", 3, 30)).text == "2026-03-28")
    #expect(model.lateDay(of: try at("2026-03-29", 4)).text == "2026-03-29")
    // 25 October 2026 is 25 hours long: 04:30 local is 05:30 after midnight.
    #expect(model.lateDay(of: try at("2026-10-25", 5, 30)).text == "2026-10-24")
    #expect(model.lateDay(of: try at("2026-10-25", 6)).text == "2026-10-25")
}

@Test func dayKeysRoundTripAcrossCenturies() throws {
    var day = try #require(DayKey(parsing: "1899-12-25"))
    for _ in 0..<(366 * 3) {
        let next = day.adding(days: 1)
        #expect(day.days(to: next) == 1)
        #expect(DayKey(parsing: next.text) == next)
        day = next
    }
    #expect(DayKey(parsing: "1900-02-29") == nil)
    #expect(DayKey(parsing: "2000-02-29") != nil)
    #expect(DayKey(parsing: "２０２６-03-29") == nil)
}
