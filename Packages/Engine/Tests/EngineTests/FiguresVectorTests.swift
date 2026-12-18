import Foundation
import Testing
import Engine
import Store

// fixtures/known-answers/20-figures.json, made by the frozen Flutter app's figure functions. Every key of every case
// is compared exactly; a mismatch is a finding, never a tolerance.

private let vectorURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("fixtures/known-answers/20-figures.json")

private struct FigureCase {
    let name: String
    let raw: [String: Any]
    let model: DayModel
    let today: DayKey
    let habits: [HabitInfo]
    let uses: [HabitUse]
    let quantities: [(Int, Double?)]
}

private func local(_ text: String, _ zone: TimeZone) throws -> Date {
    // yyyy-MM-ddTHH:mm in the vector's zone.
    let parts = text.split(separator: "T")
    let day = try #require(DayKey(parsing: String(parts[0])))
    let hm = parts[1].split(separator: ":").map { Int($0)! }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return try #require(calendar.date(from: DateComponents(
        year: day.year, month: day.month, day: day.day, hour: hm[0], minute: hm[1])))
}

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

private func doubles(_ any: Any?) -> [Double]? { (any as? [NSNumber])?.map(\.doubleValue) }
private func ints(_ any: Any?) -> [Int]? { (any as? [NSNumber])?.map(\.intValue) }
private func day(_ any: Any?) -> DayKey? { (any as? String).flatMap { DayKey(parsing: $0) } }

private func loadCases() throws -> [FigureCase] {
    // Store's reader, not JSONSerialization, which misreads some doubles by an ulp.
    let top = try #require(plain(try JSON.decode(Data(contentsOf: vectorURL))) as? [String: Any])
    let zoneName = try #require((top["zone"] as? String)?.split(separator: ";").first.map(String.init))
    let zone = try #require(TimeZone(identifier: zoneName))
    let model = DayModel(timeZone: zone)
    let cases = try #require(top["cases"] as? [[String: Any]])
    return try cases.map { c in
        let rawHabits = try #require(c["habits"] as? [[String: Any]])
        let today = try #require(day(c["today"]))
        let habits = try rawHabits.map { h in
            HabitInfo(id: h["id"] as! String, createdAt: try local(h["createdAt"] as! String, zone),
                      archived: h["archived"] as! Bool)
        }
        let entries = try #require(c["entries"] as? [[String: Any]])
        let quantities = entries.map { e in ((e["quantity"] as! NSNumber).intValue, (e["amount"] as? NSNumber)?.doubleValue) }
        let uses = try entries.enumerated().map { i, e in
            HabitUse(habitID: e["habit"] as! String, at: try local(e["at"] as! String, zone),
                     measure: Measure(quantity: quantities[i].0, amount: quantities[i].1).value,
                     triggers: e["triggers"] as? [String] ?? [], caughtUp: e["caughtUp"] as? Bool ?? false)
        }
        return FigureCase(name: c["name"] as! String, raw: c, model: model, today: today,
                          habits: habits, uses: uses, quantities: quantities)
    }
}

@Test func figuresVectorsHaveFiveCases() throws {
    #expect(try loadCases().count == 5)
}

@Test(arguments: try! loadCases().map(\.name))
func figuresMatchTheFrozenApp(_ name: String) throws {
    let c = try #require(try loadCases().first { $0.name == name })
    let figures = Figures(dayModel: c.model)
    let journal = JournalDays(dayModel: c.model, habits: c.habits, uses: c.uses)

    // measureOf, lateDayOf and HabitUse.day.
    #expect(c.uses.map(\.measure) == doubles(c.raw["measures"]), "\(name): measures")
    #expect(c.uses.map { c.model.lateDay(of: $0.at).text } == c.raw["lateDays"] as? [String], "\(name): lateDays")
    #expect(c.uses.map { journal.day(of: $0).text } == c.raw["countedDays"] as? [String], "\(name): countedDays")

    let ranges = try #require(c.raw["ranges"] as? [[String: Any]])
    #expect(ranges.count == 6)
    for r in ranges {
        let rangeDays = (r["rangeDays"] as! NSNumber).intValue, step = (r["stepDays"] as! NSNumber).intValue
        let at = "\(name) \(rangeDays)/\(step)"
        let range = UsageRange(today: c.today, rangeDays: rangeDays, stepDays: step)
        #expect(range.start == day(r["start"]), "\(at): start")
        #expect(range.days == (r["days"] as? NSNumber)?.intValue, "\(at): days")
        #expect(range.bucketCount == (r["bucketCount"] as? NSNumber)?.intValue, "\(at): bucketCount")
        #expect(range.hourProfileStart == day(r["hourProfileStart"]), "\(at): hourProfileStart")
        let perHabit = try #require(r["habits"] as? [String: [String: Any]])
        #expect(Set(perHabit.keys) == Set(c.habits.map(\.id)), "\(at): habits")
        for (id, want) in perHabit {
            let h = "\(at) \(id)"
            let uses = journal.uses(of: id)
            let totals = figures.bucketTotals(range, uses)
            #expect(totals == doubles(want["bucketTotals"]), "\(h): bucketTotals")
            let window = UsageRange.effectiveWindow(UsageRange.defaultWindow(stepDays: step), bucketCount: totals.count)
            #expect(window == (want["window"] as? NSNumber)?.intValue, "\(h): window")
            #expect(Figures.movingAverage(totals, window: window) == doubles(want["movingAverage"]), "\(h): movingAverage")
            let stats = Figures.usageStats(range, totals)
            #expect(stats.total == (want["total"] as? NSNumber)?.doubleValue, "\(h): total")
            #expect(stats.average == (want["average"] as? NSNumber)?.doubleValue, "\(h): average")
            #expect(stats.peakIndex == (want["peakIndex"] as? NSNumber)?.intValue, "\(h): peakIndex")
            #expect(Figures.lastSevenDaysTotal(range, totals) == (want["lastSevenDaysTotal"] as? NSNumber)?.doubleValue,
                    "\(h): lastSevenDaysTotal")

            let hp = figures.hourProfile(range, uses)
            let wantHP = try #require(want["hourProfile"] as? [String: Any])
            #expect(hp.hours == doubles(wantHP["hours"]), "\(h): hourProfile.hours")
            #expect(hp.total == (wantHP["total"] as? NSNumber)?.doubleValue, "\(h): hourProfile.total")
            #expect(hp.busiestStart == (wantHP["busiestStart"] as? NSNumber)?.intValue, "\(h): busiestStart")
            #expect(hp.beforeNoonPercent == (wantHP["beforeNoonPercent"] as? NSNumber)?.intValue, "\(h): beforeNoon")

            let wh = figures.weekdayHours(range, uses)
            let wantWH = try #require(want["weekdayHours"] as? [String: Any])
            #expect(wh.cells == (wantWH["cells"] as? [[NSNumber]])?.map { $0.map(\.doubleValue) }, "\(h): cells")
            #expect(wh.days == doubles(wantWH["days"]), "\(h): weekday days")
            #expect(wh.total == (wantWH["total"] as? NSNumber)?.doubleValue, "\(h): weekday total")
            #expect(wh.busiestDay == (wantWH["busiestDay"] as? NSNumber)?.intValue, "\(h): busiestDay")

            let ts = figures.triggerShares(range, uses)
            let wantTS = try #require(want["triggerShares"] as? [String: Any])
            #expect(ts.areas == wantTS["areas"] as? [String], "\(h): areas")
            #expect(ts.tagged == ints(wantTS["tagged"]), "\(h): tagged")
            #expect(ts.shares == (wantTS["shares"] as? [[NSNumber]])?.map { $0.map(\.doubleValue) }, "\(h): shares")
            #expect(ts.overall == doubles(wantTS["overall"]), "\(h): overall")
        }
    }

    // The weekly review.
    let wr = try #require(c.raw["weeklyReview"] as? [String: Any])
    let review = WeeklyReview(today: c.today, journal: journal)
    #expect(review.start == day(wr["start"]) && review.end == day(wr["end"]), "\(name): review week")
    let wantHabits = try #require(wr["habits"] as? [[String: Any]])
    #expect(review.habits.map(\.id) == wantHabits.map { $0["id"] as! String }, "\(name): review habits")
    for (got, want) in zip(review.habits, wantHabits) {
        let h = "\(name) review \(got.id)"
        #expect(got.usual.total == (want["total"] as? NSNumber)?.doubleValue, "\(h): total")
        #expect(got.entries == (want["entries"] as? NSNumber)?.intValue, "\(h): entries")
        #expect(got.usual.weeks == doubles(want["weeks"]), "\(h): weeks")
        #expect(got.usual.value == (want["usual"] as? NSNumber)?.doubleValue, "\(h): usual")
    }
    #expect(review.hours == ints(wr["hours"]), "\(name): review hours")
    let busiest = try #require(wr["busiest3"] as? [[String: NSNumber]])
    #expect(review.busiest(3).map { [$0.hour, $0.entries] } == busiest.map { [$0["hour"]!.intValue, $0["entries"]!.intValue] },
            "\(name): busiest3")
    let triggers = try #require(wr["triggers"] as? [[String: Any]])
    #expect(review.triggers.map(\.label) == triggers.map { $0["label"] as! String }, "\(name): trigger labels")
    #expect(review.triggers.map(\.entries) == triggers.map { ($0["entries"] as! NSNumber).intValue }, "\(name): triggers")
    let tags = try #require(wr["tags"] as? [[String: Any]])
    #expect(review.tags.map(\.path) == tags.map { $0["path"] as! String }, "\(name): tag paths")
    #expect(review.tags.map(\.entries) == tags.map { ($0["entries"] as! NSNumber).intValue }, "\(name): tags")
    #expect(review.ownWords == (wr["ownWords"] as? NSNumber)?.intValue, "\(name): ownWords")
    #expect(review.days == (wr["days"] as? [String: NSNumber])?.mapValues(\.intValue), "\(name): review days")

    // DailyHabitSeries: span and the last 14 days' totals.
    let series = try #require(c.raw["dailySeries"] as? [String: [String: Any]])
    #expect(Set(series.keys) == Set(c.habits.map(\.id)), "\(name): series habits")
    for (id, want) in series {
        let h = "\(name) series \(id)"
        let span = journal.span(of: id)
        #expect(span?.lowerBound.text == want["firstUse"] as? String, "\(h): firstUse")
        #expect(span?.upperBound.text == want["lastUse"] as? String, "\(h): lastUse")
        let from = try #require(day(want["from"]))
        #expect(from == c.today.adding(days: -13), "\(h): from")
        let days = (0..<14).map { from.adding(days: $0) }
        #expect(days.map { journal.total(id, on: $0) } == doubles(want["total"]), "\(h): total")
        #expect(days.map { journal.lateDayTotal(id, on: $0) } == doubles(want["lateDayTotal"]), "\(h): lateDayTotal")
    }
}
