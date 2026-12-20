import Foundation
import Testing
import Engine
@testable import EngineTruth
import Store

// The Swift made-up people against the Dart ones they were written from (`fixtures/truth/README.md`). The two draw
// from different generators, so no journal matches seed for seed: each case's summary figures, averaged over a hundred
// people, must agree within four standard errors of the difference, and spread across people alike. Every figure has
// a twin in `tools/truth-crosscheck/truth_summaries_test.dart`; change both together.

private let fixtureURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
    .appendingPathComponent("fixtures/truth/dart-summaries.json")

private let standardErrors = 4.0
private let spreadRatio = 0.5...2.0

private struct DartSummaries {
    let people: Int
    let days: Int
    let constants: [String: Any]
    let cases: [String: [String: [String: Double]]]

    init() throws {
        let top = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: fixtureURL)) as? [String: Any])
        people = try #require(top["people"] as? Int)
        days = try #require(top["days"] as? Int)
        constants = try #require(top["constants"] as? [String: Any])
        cases = try #require(top["cases"] as? [String: [String: [String: Double]]])
    }
}

private func node(_ id: String) -> LinkNode? {
    if id.hasPrefix("habit:") { return .habit(String(id.dropFirst(6))) }
    let nodes: [String: LinkNode] = [
        "mood.valence": .moodPleasantness, "mood.energy": .moodEnergy, "sleep.amount": .sleepAmount,
        "recovery": .recovery, "movement": .movement, "training": .training, "eating.energy": .eatingEnergy,
        "caffeine": .caffeine, "alcohol": .alcohol, "weight": .weightTrend, "urge": .urge,
    ]
    return nodes[id]
}

private func spec(_ name: String, days: Int) -> TruthSpec? {
    switch name {
    case "noLinks": return TruthSpec(days: days)
    case "wide": return TruthSpec(days: days, links: Truth.wide)
    case "ci": return TruthSpec(days: days, links: Truth.ci)
    case "wideWithDriver": return TruthSpec(days: days, links: Truth.wide, hiddenDriver: true)
    case "missedWhenLowNoHealth":
        var s = TruthSpec(days: days)
        s.missWhenLow = 0.5
        s.hasHealth = false
        return s
    default: return nil
    }
}

@Test func theGeneratorsShareTheirTables() throws {
    let dart = try DartSummaries()
    let c = dart.constants
    let nodes = try #require(c["nodes"] as? [String]).map { try #require(node($0), "\($0)") }
    #expect(nodes == Truth.nodes)
    for (id, phase) in try #require(c["phases"] as? [String: Int]) {
        #expect(Truth.phase(try #require(node(id))) == phase, "\(id)")
    }
    var carry: [LinkNode: Double] = [:]
    for (id, v) in try #require(c["carry"] as? [String: Double]) { carry[try #require(node(id))] = v }
    #expect(carry == Truth.carry)
    var driven: [LinkNode: Double] = [:]
    for (id, v) in try #require(c["driven"] as? [String: Int]) { driven[try #require(node(id))] = Double(v) }
    #expect(driven == Truth.driven)
    for (key, swift) in [("ci", Truth.ci), ("wide", Truth.wide)] {
        let links = try #require(c[key] as? [[Any]]).map { row -> PlantedLink in
            let lag = try #require(TruthLag.allCases.first { "\($0)" == row[2] as? String })
            return PlantedLink(
                try #require(node(row[0] as! String)), try #require(node(row[1] as! String)), lag,
                try #require(row[3] as? Double), sign: try #require(row[4] as? Int))
        }
        #expect(links == swift, "\(key)")
    }
}

@Test func theGeneratorsDrawAlike() throws {
    let dart = try DartSummaries()
    #expect(dart.cases.count == 5)
    for (name, figures) in dart.cases.sorted(by: { $0.key < $1.key }) {
        let s = try #require(spec(name, days: dart.days), "\(name)")
        let people = (1...dart.people).map { figuresOf(Truth.person(seed: UInt64($0), s)) }
        let swift = summary(people)
        #expect(Set(swift.keys) == Set(figures.keys), "\(name): \(Set(swift.keys).symmetricDifference(figures.keys))")
        for (key, d) in figures {
            guard let w = swift[key], let dm = d["mean"], let dsd = d["sd"], let dn = d["n"] else { continue }
            let error = (dsd * dsd / dn + w.sd * w.sd / Double(w.n)).squareRoot()
            #expect(
                abs(w.mean - dm) <= standardErrors * error + 1e-9,
                "\(name) \(key): Swift \(w.mean), Dart \(dm), \(String(format: "%.1f", abs(w.mean - dm) / error)) errors")
            // A snack is one a day at most, so its variance is share × (1 − share): flat near a half, where its spread
            // across people says nothing the share's does not.
            if dsd > 1e-9 && key != "snack.var" {
                #expect(spreadRatio.contains(w.sd / dsd), "\(name) \(key): spread Swift \(w.sd), Dart \(dsd)")
            }
        }
    }
}

private func summary(_ people: [[String: Double]]) -> [String: (mean: Double, sd: Double, n: Int)] {
    var out: [String: (mean: Double, sd: Double, n: Int)] = [:]
    for key in Set(people.flatMap(\.keys)) {
        let v = people.compactMap { $0[key] }
        let m = mean(v)!
        out[key] = (m, (variance(v)! * Double(v.count) / Double(max(1, v.count - 1))).squareRoot(), v.count)
    }
    return out
}

private func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

private func variance(_ v: [Double]) -> Double? {
    guard let m = mean(v) else { return nil }
    return v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count)
}

/// Pearson's r of `a` `lag` days back with `b`, over days where both exist.
private func corr(_ a: [Double?], _ b: [Double?], _ lag: Int) -> Double? {
    var xs: [Double] = []
    var ys: [Double] = []
    for d in lag..<max(lag, b.count) {
        guard let x = a[d - lag], let y = b[d] else { continue }
        xs.append(x)
        ys.append(y)
    }
    guard xs.count >= 10 else { return nil }
    let mx = mean(xs)!
    let my = mean(ys)!
    var sxy = 0.0, sxx = 0.0, syy = 0.0
    for i in xs.indices {
        sxy += (xs[i] - mx) * (ys[i] - my)
        sxx += (xs[i] - mx) * (xs[i] - mx)
        syy += (ys[i] - my) * (ys[i] - my)
    }
    guard sxx > 0, syy > 0 else { return nil }
    return sxy / (sxx * syy).squareRoot()
}

private func figuresOf(_ p: TruthPerson) -> [String: Double] {
    let days = p.days
    let input = p.input
    let zone = input.journal.dayModel
    func index(_ at: Date) -> Int { Truth.start.days(to: zone.day(containing: at)) }
    func index(_ day: DayKey) -> Int { Truth.start.days(to: day) }
    func dailyMean(_ values: [(Int, Double)]) -> [Double?] {
        var sum = [Double](repeating: 0, count: days)
        var n = [Int](repeating: 0, count: days)
        for (d, v) in values {
            sum[d] += v
            n[d] += 1
        }
        return (0..<days).map { n[$0] == 0 ? nil : sum[$0] / Double(n[$0]) }
    }
    var f: [String: Double] = [:]
    func put(_ key: String, _ v: Double?) { if let v, v.isFinite { f[key] = v } }

    var counts: [String: [Double]] = [:]
    for h in ["wine", "coffee", "snack"] { counts[h] = [Double](repeating: 0, count: days) }
    for u in input.journal.uses {
        let d = index(u.at)
        if d < days { counts[u.habitID]![d] += u.measure }
    }
    for (h, c) in counts {
        put("\(h).mean", mean(c))
        put("\(h).var", variance(c))
        put("\(h).share", Double(c.filter { $0 > 0 }.count) / Double(days))
        put("\(h).lag1", corr(c, c, 1))
    }

    let drawn = input.moods.filter { $0.source == .drawn }
    put("moods.drawn", Double(drawn.count) / Double(days))
    put("moods.self", Double(input.moods.count - drawn.count) / Double(days))
    put("moods.pleasantness", mean(input.moods.map(\.pleasantness)))
    put("moods.energy", mean(input.moods.map(\.energy)))
    let pleasant = dailyMean(drawn.map { (index($0.at), $0.pleasantness) })
    let energy = dailyMean(drawn.map { (index($0.at), $0.energy) })

    let checkIns = input.prompts.filter(\.answered)
    put("checkIns.perDay", Double(checkIns.count) / Double(days))
    put("checkIns.urge", mean(checkIns.map { Double($0.urge!) }))
    let urge = dailyMean(checkIns.map { (index($0.at), Double($0.urge!)) })

    put("urges.perDay", Double(input.urges.count) / Double(days))
    put("urges.strength", mean(input.urges.map { Double($0.strength) }))
    put("urges.hadOne", input.urges.isEmpty ? nil : Double(input.urges.filter { $0.outcome == .hadOne }.count) / Double(input.urges.count))

    var kcal = [Double?](repeating: nil, count: days)
    var caffeine = [Double?](repeating: nil, count: days)
    var alcohol = [Bool](repeating: false, count: days)
    for m in input.meals {
        let d = index(m.at)
        kcal[d] = (kcal[d] ?? 0) + (m.kcal ?? 0)
        caffeine[d] = (caffeine[d] ?? 0) + (m.caffeineMg ?? 0)
        if m.alcoholG != nil { alcohol[d] = true }
    }
    let mealDays = kcal.compactMap { $0 }
    put("meals.share", Double(mealDays.count) / Double(days))
    put("meals.kcal", mean(mealDays))
    put("meals.kcalVar", variance(mealDays))
    put("meals.caffeine", mean(caffeine.compactMap { $0 }))
    put("meals.alcoholShare", mealDays.isEmpty ? nil : Double((0..<days).filter { kcal[$0] != nil && alcohol[$0] }.count) / Double(mealDays.count))

    let kg = input.weights.map(\.kg)
    put("weights.share", Double(kg.count) / Double(days))
    put("weights.kg", mean(kg))
    put("weights.kgVar", variance(kg))

    func health(_ m: HealthMeasure) -> [Double?] {
        var v = [Double?](repeating: nil, count: days)
        for h in input.health ?? [] { v[index(h.day)] = h.values[m] }
        return v
    }
    let sleep = health(.sleepAsleep)
    let steps = health(.stepCount)
    let sleepDays = sleep.compactMap { $0 }
    if !sleepDays.isEmpty {
        put("health.share", Double(sleepDays.count) / Double(days))
        put("health.sleep", mean(sleepDays))
        put("health.sleepVar", variance(sleepDays))
        put("health.hrv", mean(health(.hrv).compactMap { $0 }))
        put("health.restingHeartRate", mean(health(.restingHeartRate).compactMap { $0 }))
        put("health.steps", mean(steps.compactMap { $0 }))
    }

    put("sessions.perDay", Double(input.sessions.count) / Double(days))
    put("sessions.done", input.sessions.isEmpty ? nil : Double(input.sessions.filter { $0.state == .done }.count) / Double(input.sessions.count))
    put("sessions.effort", mean(input.sessions.compactMap(\.effort)))

    let wine = counts["wine"]!
    put("link.winePleasantnessNextDay", corr(wine, pleasant, 1))
    put("link.wineKcalNextDay", corr(wine, kcal, 1))
    put("link.coffeeEnergySameDay", corr(counts["coffee"]!, energy, 0))
    put("link.urgeSnackNextDay", corr(urge, counts["snack"]!, 1))
    if !sleepDays.isEmpty {
        put("link.sleepEnergySameDay", corr(sleep, energy, 0))
        put("link.wineSleepSameDay", corr(wine, sleep, 0))
        put("link.stepsPleasantnessNextDay", corr(steps, pleasant, 1))
    }
    return f
}
