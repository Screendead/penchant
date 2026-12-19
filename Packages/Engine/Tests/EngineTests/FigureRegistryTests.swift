import Foundation
import Testing
import Engine
import Store

// fixtures/known-answers/29-figure-registry.json: the figure registry against the frozen app's Dart functions over
// two journals. Compared exactly; a mismatch is a finding, never a tolerance. The usual by now and the comparison
// band have no Dart counterpart.

private let url = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("fixtures/known-answers/29-figure-registry.json")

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
private func doubles(_ any: Any?) -> [Double]? { (any as? [NSNumber])?.map(\.doubleValue) }
private func ints(_ any: Any?) -> [Int]? { (any as? [NSNumber])?.map(\.intValue) }

private func local(_ text: String, _ zone: TimeZone) -> Date? {
    let parts = text.split(separator: "T")
    guard parts.count == 2, let day = DayKey(parsing: String(parts[0])) else { return nil }
    let hm = parts[1].split(separator: ":").compactMap { Int($0) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hm[0], minute: hm[1]))
}

private func strength(_ any: Any?) -> FigureStrength? {
    guard let s = any as? [String: Any], let unit = (s["strengthUnit"] as? String).flatMap(StrengthUnit.init) else {
        return nil
    }
    return FigureStrength(
        unit: unit, servingMl: num(s["servingMl"]), abv: num(s["abv"]), drinkGrams: num(s["drinkGrams"]),
        caffeineMg: num(s["caffeineMg"]))
}

@Test func theFigureRegistryMatchesDart() throws {
    let top = try #require(plain(try JSON.decode(Data(contentsOf: url))) as? [String: Any])
    let zone = try #require(TimeZone(identifier: String((top["zone"] as? String ?? "").prefix { $0 != ";" })))
    let model = DayModel(timeZone: zone)
    let cases = try #require(top["cases"] as? [[String: Any]])
    #expect(cases.count == 2)
    for c in cases {
        let name = c["name"] as? String ?? "?"
        let today = try #require((c["today"] as? String).flatMap(DayKey.init(parsing:)))
        let habits = try #require(c["habits"] as? [[String: Any]]).map { h in
            FigureHabit(
                info: HabitInfo(
                    id: h["id"] as? String ?? "", createdAt: local(h["createdAt"] as? String ?? "", zone) ?? .distantPast,
                    archived: false),
                name: h["id"] as? String ?? "", category: h["category"] as? String ?? "",
                costPerUnit: num(h["costPerUnit"]), currency: h["currency"] as? String, unitLabel: "",
                strength: strength(h["strength"]))
        }
        let entries = try #require(c["entries"] as? [[String: Any]])
        let measures = try #require(doubles(c["measures"]))
        let uses = entries.enumerated().map { i, e in
            HabitUse(
                habitID: e["habit"] as? String ?? "", at: local(e["at"] as? String ?? "", zone) ?? .distantPast,
                measure: measures[i], triggers: e["triggers"] as? [String] ?? [], abv: num(e["abv"]),
                caffeineMg: num(e["caffeineMg"]))
        }
        let book = FigureBook(
            days: JournalDays(dayModel: model, habits: habits.map(\.info), uses: uses), habits: habits, today: today)
        let figures = book.figures

        for r in try #require(c["ranges"] as? [[String: Any]]) {
            let days = (r["rangeDays"] as? NSNumber)?.intValue ?? 0
            let step = (r["stepDays"] as? NSNumber)?.intValue ?? 1
            let range = UsageRange(today: today, rangeDays: days, stepDays: step)
            let at = "\(name) \(days)d/\(step)"
            #expect(range.start == (r["start"] as? String).flatMap(DayKey.init(parsing:)), "\(at) start")
            #expect(range.bucketCount == (r["bucketCount"] as? NSNumber)?.intValue, "\(at) buckets")
            for (id, any) in (r["habits"] as? [String: Any]) ?? [:] {
                let g = any as? [String: Any] ?? [:]
                let here = "\(at) \(id)"
                let series = ChartSpec.Series(.habit, id: id)
                let mine = book.uses(series)
                let totals = figures.bucketTotals(range, mine)
                let stats = Figures.usageStats(range, totals)
                #expect(totals == doubles(g["bucketTotals"]), "\(here) bucketTotals")
                #expect(stats.total == num(g["rangeTotal"]), "\(here) rangeTotal")
                #expect(stats.average == num(g["average"]), "\(here) average")
                #expect(stats.peakIndex == (g["peakIndex"] as? NSNumber)?.intValue, "\(here) peakIndex")
                #expect(Figures.lastSevenDaysTotal(range, totals) == num(g["lastSevenDaysTotal"]), "\(here) last 7")
                if step == 1 {
                    #expect(book.value(.rangeTotal, series, rangeDays: days, at: .now) == .amount(stats.total),
                            "\(here) value rangeTotal")
                }

                let habit = habits.first { $0.id == id }
                if let u = g["units"] as? [String: Any], let s = habit?.strength {
                    let units = figures.bucketUnits(range, mine, s)
                    #expect(units.totals == doubles(u["bucketTotals"]), "\(here) units")
                    #expect(units.without == (u["without"] as? NSNumber)?.intValue, "\(here) units without")
                    #expect(Figures.lastSevenDaysTotal(range, units.totals) == num(u["lastSevenDaysTotal"]),
                            "\(here) units last 7")
                    let unitSeries = ChartSpec.Series(.habit, id: id, measure: .units)
                    #expect(figures.bucketTotals(range, book.uses(unitSeries)) == units.totals, "\(here) units measure")
                } else {
                    #expect(habit?.strength == nil, "\(here) units missing")
                }

                if let sp = g["spend"] as? [String: Any] {
                    #expect(book.spend(range, series) == num(sp["range"]), "\(here) spend")
                } else {
                    #expect(habit?.costPerUnit == nil, "\(here) spend missing")
                }

                if let h = g["hourProfile"] as? [String: Any] {
                    let p = figures.hourProfile(range, mine)
                    #expect(p.hours == doubles(h["hours"]), "\(here) hours")
                    #expect(p.total == num(h["total"]), "\(here) hours total")
                    #expect(p.busiestStart == (h["busiestStart"] as? NSNumber)?.intValue, "\(here) busiestStart")
                    #expect(p.beforeNoonPercent == (h["beforeNoonPercent"] as? NSNumber)?.intValue, "\(here) noon")
                }
                if let w = g["weekdayGrid"] as? [String: Any] {
                    let grid = figures.weekdayHours(range, mine)
                    #expect(grid.cells == (w["cells"] as? [Any])?.compactMap(doubles), "\(here) cells")
                    #expect(grid.days == doubles(w["days"]), "\(here) days")
                    #expect(grid.total == num(w["total"]), "\(here) grid total")
                    #expect(grid.busiestDay == (w["busiestDay"] as? NSNumber)?.intValue, "\(here) busiestDay")
                }
                if let t = g["triggerShares"] as? [String: Any] {
                    let shares = figures.triggerShares(range, mine)
                    #expect(shares.areas == t["areas"] as? [String], "\(here) areas")
                    #expect(shares.tagged == ints(t["tagged"]), "\(here) tagged")
                    #expect(shares.shares == (t["shares"] as? [Any])?.compactMap(doubles), "\(here) shares")
                    #expect(shares.overall == doubles(t["overall"]), "\(here) overall")
                }
            }
            // Keyed by category: Dart orders by its category enum, the registry by first habit made.
            let groups = Dictionary(
                uniqueKeysWithValues: book.groupTotals(range, measure: .count).map { ($0.category, $0.total) })
            for (category, any) in (r["groups"] as? [String: Any]) ?? [:] {
                let g = any as? [String: Any] ?? [:]
                let sum = figures.bucketTotals(range, book.uses(ChartSpec.Series(.category, id: category)))
                #expect(sum == doubles(g["bucketTotals"]), "\(at) group \(category)")
                #expect(groups[category] == num(g["rangeTotal"]), "\(at) group \(category) total")
            }
        }

        let cmp = try #require(c["comparison"] as? [String: Any])
        let start = try #require((cmp["start"] as? String).flatMap(DayKey.init(parsing:)))
        for any in cmp["habits"] as? [Any] ?? [] {
            let h = any as? [String: Any] ?? [:]
            let id = h["id"] as? String ?? ""
            let usual = book.days.usual(id, weekOf: start)
            #expect(usual.total == num(h["total"]), "\(name) comparison \(id) total")
            #expect(usual.weeks == doubles(h["weeks"]), "\(name) comparison \(id) weeks")
            #expect(usual.value == num(h["usual"]), "\(name) comparison \(id) usual")
        }
    }
}
