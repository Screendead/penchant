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

/// The model's scores read at several lines at once, with no floor and no range check: what is findable at all.
public func sweepFamily(_ settings: PatternSettings, scores: [Double], rates: [Double]) -> TruthFamily {
    let bare = settings.with {
        $0.line = 0
        $0.findingDays = 0
    }
    return TruthFamily(names: scores.map { "score \($0)" } + rates.map { "rate \($0)" }) { person in
        let verdicts = PatternModel.run(person.input, settings: bare).verdicts
        return scores.map { c in verdicts.filter { abs($0.z) >= c }.map(finding) }
            + rates.map { l in verdicts.filter { $0.falseSign <= l }.map(finding) }
    }
}

/// Every pair's window scores over people with no link: how the scores stand against the standard normal they claim.
public func nullScores(people: Int, firstSeed: UInt64, days: Int, settings: PatternSettings, threads: Int = 2, second: Bool = false) -> String {
    let bare = settings.with { $0.line = 0 }
    let all: [[(String, Double)]] = inParallel(people, threads: threads) { p in
        let person = second ? secondPerson(seed: firstSeed + UInt64(p), days: days)
            : truthPerson(seed: firstSeed + UInt64(p), salt: UInt64(Scenario.nullData.rawValue * 1000 + days), TruthSpec(days: days))
        return PatternModel.run(person.input, settings: bare).verdicts.map { ("\($0.best.source.key)>\($0.best.target.key)", $0.z) }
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
