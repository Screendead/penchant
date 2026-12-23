import Engine
import Foundation

// The statistics model as the harness sees it: each shown pair as a finding in the generator's node names.

public func truthNode(_ node: PatternNode) -> String {
    switch node {
    case .sleep: TruthNode.sleep
    case .pleasantness: TruthNode.valence
    case .energy: TruthNode.energy
    case .eating: TruthNode.eating
    default: node.key
    }
}

public func truthLag(_ lag: PatternLag) -> TruthLag {
    switch lag {
    case .sameDay: .sameDay
    case .dayBefore: .previousDay
    case .threeDays: .threeDays
    case .week: .week
    }
}

public func finding(_ v: PairVerdict) -> Finding {
    Finding(source: truthNode(v.best.source), target: truthNode(v.best.target), sign: v.best.slope < 0 ? -1 : 1, lag: truthLag(v.best.lag))
}

public func modelEngine(name: String = "The model", _ settings: PatternSettings = PatternSettings()) -> TruthEngine {
    TruthEngine(name: name) { person in PatternModel.run(person.input, settings: settings).shown.map(finding) }
}

/// Benjamini-Hochberg over one person's pair scores at rate `q`: the largest score rank k with p(k) <= k q / m.
func keptAt(_ q: Double, _ verdicts: [PairVerdict]) -> [PairVerdict] {
    let sorted = verdicts.sorted { abs($0.z) > abs($1.z) }
    var kept = 0
    for (k, v) in sorted.enumerated() where 2 * Numbers.normalUpper(abs(v.z)) <= Double(k + 1) * q / Double(sorted.count) { kept = k + 1 }
    return Array(sorted.prefix(kept))
}

/// The model's scores read at several lines at once, with no floor and no range check: what is findable at all.
public func sweepFamily(_ settings: PatternSettings, scores: [Double], rates: [Double], steps: [Double]) -> TruthFamily {
    let bare = settings.with {
        $0.line = 0
        $0.findingDays = 0
    }
    return TruthFamily(names: scores.map { "score \($0)" } + rates.map { "rate \($0)" } + steps.map { "step \($0)" }) { person in
        let verdicts = PatternModel.look(person.input, settings: bare).verdicts
        return scores.map { c in verdicts.filter { abs($0.z) >= c }.map(finding) }
            + rates.map { l in verdicts.filter { $0.falseSign <= l }.map(finding) }
            + steps.map { q in keptAt(q, verdicts).map(finding) }
    }
}

/// The whole model read at several lines and floors from one run a person.
public func gridFamily(_ settings: PatternSettings, lines: [Double], floors: [Double]) -> TruthFamily {
    let open = settings.with {
        $0.line = 1
        $0.floorShare = 0
    }
    let cells = lines.flatMap { l in floors.map { (l, $0) } }
    return TruthFamily(names: cells.map { "line \($0.0) floor \($0.1)" } + cells.map { "shared \($0.0) floor \($0.1)" }) { person in
        let all = PatternModel.look(person.input, settings: open).verdicts
        let verdicts = all.filter(\.shown)
        let alone = cells.map { l, f in verdicts.filter { $0.falseSign <= l && abs($0.size) >= f * $0.targetSpread }.map(finding) }
        let shared: [[Finding]] = cells.map { l, f in
            var sum = 0.0, cut = 0.0
            for (rank, v) in all.sorted(by: { $0.falseSign < $1.falseSign }).enumerated() {
                sum += v.falseSign
                guard sum / Double(rank + 1) <= l else { break }
                cut = v.falseSign
            }
            return verdicts.filter { $0.falseSign <= cut && abs($0.size) >= f * $0.targetSpread }.map(finding)
        }
        return alone + shared
    }
}

/// One line an engine and span: what the gates read.
public func gateLines(_ run: TruthRun) -> String {
    var out = ""
    for (name, rows) in run.figures {
        for f in rows {
            let ref = run.rows(run.reference).first { $0.days == f.days }!
            func need(_ s: Double) -> String { "\(f.recovery(s)) (needs \(Int((50 * (ref.recovery(s).share ?? 0)).rounded()))%)" }
            out += "\(name.padding(toLength: 18, withPad: " ", startingAt: 0)) \(f.days)d  0.40 \(need(0.40))  0.25 \(need(0.25))  0.15 \(f.recovery(0.15))  false \(f.falseShare.withCount)  no-link any \(f.nullAny)  sign \(f.signAccuracy)  direction \(f.directionAccuracy)  lag \(f.lagAccuracy)  driver false \(f.driverFalseShare)\n"
        }
    }
    return out
}

/// Every pair's window scores over people with no link: how the scores stand against the standard normal they claim.
public func nullScores(people: Int, firstSeed: UInt64, days: Int, settings: PatternSettings, threads: Int = 2, second: Bool = false) -> String {
    let bare = settings.with { $0.line = 0 }
    let all: [[(String, Double)]] = inParallel(people, threads: threads) { p in
        let person = second ? secondPerson(seed: firstSeed + UInt64(p), days: days)
            : truthPerson(seed: firstSeed + UInt64(p), salt: UInt64(Scenario.nullData.rawValue * 1000 + days), TruthSpec(days: days))
        return PatternModel.look(person.input, settings: bare).verdicts.map { ("\($0.best.source.key)>\($0.best.target.key)", $0.z) }
    }
    let scores = all.flatMap { $0.map(\.1) }
    func share(_ c: Double) -> Double { Double(scores.filter { abs($0) > c }.count) / Double(scores.count) }
    var out = "\(days) days, \(people) people with no link, \(scores.count) pair scores: mean \(String(format: "%.3f", Numbers.mean(scores))), spread \(String(format: "%.3f", Numbers.sd(scores)))"
    for c in [1.96, 2.58, 3.0, 3.5] {
        out += String(format: "; over %.2f: %.4f (normal %.4f)", c, share(c), 2 * Numbers.normalUpper(c))
    }
    var by: [String: [Double]] = [:]
    for (k, z) in all.flatMap({ $0 }) { by[k, default: []].append(z) }
    let worst = by.mapValues { v in Numbers.mean(v.map { $0 * $0 }) }.sorted { $0.value > $1.value }.prefix(8)
    out += "\n  widest pairs (mean square, 1 expected): " + worst.map { "\($0.key) \(String(format: "%.2f", $0.value))" }.joined(separator: ", ")
    let anyOver = all.filter { $0.contains { abs($0.1) > 3.5 } }.count
    out += "\n  people with any pair over 3.5: \(anyOver)/\(people)"
    return out
}

/// Each planted link's mean score in the model, signed so that right is positive, beside the plain correlation's
/// at the planted lag: where the model sees more or less than the reference.
public func plantedScores(people: Int, firstSeed: UInt64, days: Int, links: [PlantedLink], settings: PatternSettings, threads: Int = 2) -> String {
    let bare = settings.with {
        $0.line = 0
        $0.findingDays = 0
    }
    let all: [[(Double?, Double?, Bool)]] = inParallel(people, threads: threads) { p in
        let person = truthPerson(seed: firstSeed + UInt64(p), salt: UInt64(Scenario.planted.rawValue * 1000 + days), TruthSpec(days: days, links: links))
        let verdicts = PatternModel.look(person.input, settings: bare).verdicts
        let table = observedDays(person.input, days: days)
        return links.map { l in
            let v = verdicts.first { truthNode($0.best.source) == l.source && truthNode($0.best.target) == l.target }
            var plain: Double?
            if let a = table[l.source], let b = table[l.target] {
                var xs: [Double] = [], ys: [Double] = []
                for (day, y) in b { if let x = a[day - (l.lag == .sameDay ? 0 : 1)] { xs.append(x); ys.append(y) } }
                if xs.count >= 10 {
                    let r = Numbers.correlation(xs, ys)
                    plain = Numbers.zOfT(r * (Double(xs.count - 2) / (1 - r * r)).squareRoot(), Double(xs.count - 2)) * Double(l.sign)
                }
            }
            return (v.map { $0.z * Double(l.sign) }, plain, v.map { truthLag($0.best.lag) == l.lag } ?? false)
        }
    }
    var out = "\(days) days, \(people) people: planted link, the model's mean score, the plain correlation's, lag right\n"
    for (i, l) in links.enumerated() {
        let model = all.compactMap { $0[i].0 }, plain = all.compactMap { $0[i].1 }
        out += "  \(l): \(String(format: "%.2f", Numbers.mean(model))) (\(model.count)) vs \(String(format: "%.2f", Numbers.mean(plain))); lag right \(all.filter { $0[i].2 }.count)/\(people)\n"
    }
    return out
}
