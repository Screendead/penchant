import Foundation
import Testing
import Engine
import Store

// fixtures/known-answers/33-body-load.json: doses, the three clearers' curves, the bedtime figure, the clear time
// and the readout's rounding against the frozen app's `lib/body_load/`. Compared exactly; a mismatch is a finding,
// never a tolerance.

private let url = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("fixtures/known-answers/33-body-load.json")

private let zone = TimeZone(identifier: "Europe/London")!

private func plain(_ v: JSONValue) -> Any {
    switch v {
    case .null: NSNull()
    case .bool(let b): b
    case .int(let i): NSNumber(value: i)
    case .double(let d): NSNumber(value: d)
    case .string(let s): s
    case .array(let a): a.map(plain)
    case .object(let o): Dictionary(uniqueKeysWithValues: o.map { ($0.key, plain($0.value)) })
    }
}

private func num(_ any: Any?) -> Double? { (any as? NSNumber)?.doubleValue }

private func local(_ any: Any?) -> Date? {
    guard let text = any as? String else { return nil }
    let parts = text.split(separator: "T")
    guard parts.count == 2, let day = DayKey(parsing: String(parts[0])) else { return nil }
    let hm = parts[1].split(separator: ":").compactMap { Int($0) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hm[0], minute: hm[1]))
}

private func top() throws -> [String: Any] {
    try #require(plain(try JSON.decode(Data(contentsOf: url))) as? [String: Any])
}

private func check(_ p: BodyLoad.Point?, _ want: Any?, _ where_: String) {
    guard let want = want as? [String: Any] else {
        #expect(p == nil, "\(where_): expected none")
        return
    }
    guard let p else {
        Issue.record("\(where_): expected a point")
        return
    }
    #expect(p.at == local(want["at"]), "\(where_) at")
    #expect(p.low == num(want["low"]), "\(where_) low \(p.low)")
    #expect(p.middle == num(want["middle"]), "\(where_) middle \(p.middle)")
    #expect(p.high == num(want["high"]), "\(where_) high \(p.high)")
}

@Test func theBodyLoadMatchesDart() throws {
    let cases = try #require(try top()["cases"] as? [[String: Any]])
    #expect(cases.count == 6)
    for c in cases {
        let name = c["name"] as? String ?? "?"
        let now = try #require(local(c["now"]))
        let bedMinute = try #require(c["bedMinute"] as? Int)
        let habits = try #require(c["habits"] as? [[String: Any]]).map { h in
            let s = h["strength"] as? [String: Any] ?? [:]
            return FigureHabit(
                info: HabitInfo(id: h["id"] as? String ?? "", createdAt: now, archived: false), name: "", category: "",
                unitLabel: "",
                strength: FigureStrength(
                    unit: StrengthUnit(rawValue: s["unit"] as? String ?? "")!, servingMl: num(s["servingMl"]),
                    abv: num(s["abv"]), drinkGrams: num(s["drinkGrams"]), caffeineMg: num(s["caffeineMg"])))
        }
        let uses = try #require(c["entries"] as? [[String: Any]]).map { e in
            HabitUse(
                habitID: e["habit"] as? String ?? "", at: local(e["at"])!,
                measure: Measure(quantity: e["quantity"] as? Int ?? 0, amount: num(e["amount"])).value,
                abv: num(e["abv"]), caffeineMg: num(e["caffeineMg"]))
        }
        let pretend = try #require(c["pretend"] as? [[String: Any]])
        let bed = BodyLoad.nextBedtime(after: now, minute: bedMinute, timeZone: zone)
        for substance in BodyLoad.Substance.allCases {
            let want = try #require(c[substance.rawValue] as? [String: Any])
            let at = "\(name) \(substance)"
            let read = BodyLoad.doses(substance, uses: uses, habits: habits)
            let wantDoses = try #require(want["doses"] as? [[String: Any]])
            #expect(read.doses.map(\.at) == wantDoses.map { local($0["at"]) }, "\(at) dose times")
            #expect(read.doses.map(\.amount) == wantDoses.map { num($0["amount"]) }, "\(at) dose amounts")
            #expect(read.uncounted == want["uncounted"] as? Int, "\(at) uncounted")
            #expect(bed == local(want["bedtime"]), "\(at) bedtime")

            let doses = read.doses + pretend.filter { $0["substance"] as? String == substance.rawValue }.map {
                BodyLoad.Dose(at: local($0["at"])!, amount: num($0["amount"])!, pretend: true)
            }
            let band = BodyLoad.band(
                substance, doses: doses, uncounted: read.uncounted, now: now, bedtime: bed, timeZone: zone)
            let points = try #require(want["points"] as? [Any])
            #expect(band.points.count == points.count, "\(at) point count")
            for (i, (p, w)) in zip(band.points, points).enumerated() { check(p, w, "\(at) point \(i)") }
            check(band.atBedtime, want["atBedtime"], "\(at) at bedtime")
            check(BodyLoad.atBedtime(substance, doses: doses, bedtime: bed), want["atBedtime"], "\(at) strip's figure")
            #expect(BodyLoad.clearAfter(substance, doses: doses, after: now) == local(want["clearAfter"]), "\(at) clear")
        }
    }
}

@Test func theReadoutRoundsAsDartDoes() throws {
    let amounts = try #require(try top()["amounts"] as? [[String: Any]])
    #expect(amounts.count == 36)
    for a in amounts {
        let substance = try #require(BodyLoad.Substance(rawValue: a["substance"] as? String ?? ""))
        let value = try #require(num(a["value"]))
        #expect(BodyLoad.amount(substance, value) == a["text"] as? String, "\(substance) \(value)")
    }
}
