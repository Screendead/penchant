import Engine
import Foundation

// The planted-link harness (ported from the Dart test/insights/truth/truth_harness.dart): any engine that turns a
// made-up person's input into findings, scored against the truth. It knows nothing of how an engine works.

public struct Finding: Hashable, Sendable, CustomStringConvertible {
    public let source: String
    public let target: String
    public let sign: Int
    /// Nil when the engine cannot say when.
    public let lag: TruthLag?
    public let directed: Bool

    public init(source: String, target: String, sign: Int, lag: TruthLag? = nil, directed: Bool = true) {
        self.source = source
        self.target = target
        self.sign = sign
        self.lag = lag
        self.directed = directed
    }

    public var pair: String { source <= target ? "\(source)~\(target)" : "\(target)~\(source)" }
    public var key: String { directed ? "\(source)>\(target)" : pair }
    public var description: String { "\(source) \(directed ? "->" : "~") \(target) (\(lag.map { "\($0)" } ?? "?"), \(sign < 0 ? "-" : "+"))" }
}

public struct TruthEngine: Sendable {
    public let name: String
    public let run: @Sendable (TruthPerson) -> [Finding]
    public let reaches: @Sendable (PlantedLink) -> Bool

    public init(name: String, run: @escaping @Sendable (TruthPerson) -> [Finding], reaches: @escaping @Sendable (PlantedLink) -> Bool = { _ in true }) {
        self.name = name
        self.run = run
        self.reaches = reaches
    }
}

/// Several engines that share one run on each person: a model read at several lines.
public struct TruthFamily: Sendable {
    public let names: [String]
    public let run: @Sendable (TruthPerson) -> [[Finding]]

    public init(names: [String], run: @escaping @Sendable (TruthPerson) -> [[Finding]]) {
        self.names = names
        self.run = run
    }
}

public enum Verdict: Sendable { case hit, reversed, mediated, falseLink }

public func verdictOf(_ f: Finding, _ planted: [PlantedLink]) -> Verdict {
    for p in planted {
        let same = p.source == f.source && p.target == f.target
        let flipped = p.source == f.target && p.target == f.source
        if same || (!f.directed && flipped) { return .hit }
    }
    for p in planted where p.source == f.target && p.target == f.source { return .reversed }
    for a in planted {
        for b in planted where a.target == b.source {
            let chain = a.source == f.source && b.target == f.target
            let back = a.source == f.target && b.target == f.source
            if chain || (!f.directed && back) { return .mediated }
        }
    }
    return .falseLink
}

/// engine.md's strength nearest to `r`, a link's mean strength as the streams read it.
public func observedBin(_ r: Double?) -> Double? {
    guard let r, r >= 0.10 else { return nil }
    return r < 0.20 ? 0.15 : r < 0.325 ? 0.25 : 0.40
}

public struct PersonScore: Sendable {
    public let person: TruthPerson
    public let observed: [Double?]
    public let findings: [Finding]
    public var verdicts: [Verdict] = []
    public var found: Set<Int> = []
    public var signRight: Set<Int> = []
    public var lagKnown: Set<Int> = []
    public var lagNear: Set<Int> = []

    public init(_ person: TruthPerson, _ raw: [Finding], observed: [Double?] = []) {
        self.person = person
        self.observed = observed
        var seen: Set<String> = []
        findings = raw.filter { seen.insert($0.key).inserted }
        for f in findings {
            let v = verdictOf(f, person.planted)
            verdicts.append(v)
            guard v == .hit else { continue }
            for (i, p) in person.planted.enumerated() {
                let same = p.source == f.source && p.target == f.target
                let flipped = p.source == f.target && p.target == f.source
                guard same || (!f.directed && flipped) else { continue }
                found.insert(i)
                if f.sign == p.sign { signRight.insert(i) }
                if let lag = f.lag {
                    lagKnown.insert(i)
                    if abs(lag.rawValue - p.lag.rawValue) <= 1 { lagNear.insert(i) }
                }
            }
        }
    }

    func count(_ v: Verdict) -> Int { verdicts.filter { $0 == v }.count }

    var directedOnPlanted: Int { zip(findings, verdicts).filter { $0.directed && ($1 == .hit || $1 == .reversed) }.count }
    var directedRight: Int { zip(findings, verdicts).filter { $0.directed && $1 == .hit }.count }
    var falseOnDriven: Int { zip(findings, verdicts).filter { $1 == .falseLink && person.drivenPairs.contains($0.pair) }.count }
}

public enum Scenario: Int, CaseIterable, Sendable { case planted, nullData, hiddenDriver }

public struct Share: Sendable, CustomStringConvertible {
    public let hits: Int
    public let of: Int
    public init(_ hits: Int, _ of: Int) {
        self.hits = hits
        self.of = of
    }
    public var share: Double? { of == 0 ? nil : Double(hits) / Double(of) }
    public var description: String { share.map { "\(Int(($0 * 100).rounded()))%" } ?? "-" }
    public var withCount: String { "\(self) (\(hits)/\(of))" }
}

public struct TruthFigures: Sendable {
    public let engine: TruthEngine
    public let days: Int
    var recoveryBy: [Double: (Int, Int)] = [:]
    var byObserved: [Double: (Int, Int)] = [:]
    var byLink: [PlantedLink: (Int, Int)] = [:]
    public var outOfReach: Set<String> = []
    public var falseKeys: [String: Int] = [:]
    public var nullKeys: [String: Int] = [:]
    public var shown = 0, falseShown = 0, mediated = 0, reversed = 0
    public var hits = 0, signRight = 0, lagKnown = 0, lagNear = 0
    public var directedOnPlanted = 0, directedRight = 0
    public var nullPeople = 0, nullWithAny = 0, nullFindings = 0
    public var driverPeople = 0, driverShown = 0, driverFalse = 0, driverFalseOnDriven = 0

    init(engine: TruthEngine, days: Int, planted: [PersonScore], nullData: [PersonScore], hiddenDriver: [PersonScore]) {
        self.engine = engine
        self.days = days
        // Each planted link's read strength as its mean over these people: binning a person's link by its own reading
        // would bin it by the very noise an engine tests.
        var reads: [Int: [Double]] = [:]
        for s in planted { for (i, r) in s.observed.enumerated() { if let r { reads[i, default: []].append(r) } } }
        let bins = reads.mapValues { observedBin(Numbers.mean($0)) }
        for s in planted {
            for (i, p) in s.person.planted.enumerated() {
                let hit = s.found.contains(i) ? 1 : 0
                let link = byLink[p] ?? (0, 0)
                byLink[p] = (link.0 + hit, link.1 + 1)
                guard engine.reaches(p) else {
                    outOfReach.insert(p.description)
                    continue
                }
                let got = recoveryBy[p.strength] ?? (0, 0)
                recoveryBy[p.strength] = (got.0 + hit, got.1 + 1)
                if let bin = bins[i] ?? nil {
                    let o = byObserved[bin] ?? (0, 0)
                    byObserved[bin] = (o.0 + hit, o.1 + 1)
                }
            }
            shown += s.findings.count
            falseShown += s.count(.falseLink)
            for (f, v) in zip(s.findings, s.verdicts) where v == .falseLink { falseKeys[f.key, default: 0] += 1 }
            mediated += s.count(.mediated)
            reversed += s.count(.reversed)
            hits += s.found.count
            signRight += s.signRight.count
            lagKnown += s.lagKnown.count
            lagNear += s.lagNear.count
            directedOnPlanted += s.directedOnPlanted
            directedRight += s.directedRight
        }
        for s in nullData {
            nullPeople += 1
            if !s.findings.isEmpty { nullWithAny += 1 }
            nullFindings += s.findings.count
            for f in s.findings { nullKeys[f.key, default: 0] += 1 }
        }
        for s in hiddenDriver {
            driverPeople += 1
            driverShown += s.findings.count
            driverFalse += s.count(.falseLink)
            driverFalseOnDriven += s.falseOnDriven
        }
    }

    public var strengths: [Double] { recoveryBy.keys.sorted() }
    public func recovery(_ strength: Double) -> Share {
        let v = recoveryBy[strength] ?? (0, 0)
        return Share(v.0, v.1)
    }
    public func recoveryWhere(_ strength: Double, _ reach: (PlantedLink) -> Bool) -> Share {
        var hits = 0, of = 0
        for (p, v) in byLink where p.strength == strength && reach(p) {
            hits += v.0
            of += v.1
        }
        return Share(hits, of)
    }
    public func recoveryObserved(_ strength: Double) -> Share {
        let v = byObserved[strength] ?? (0, 0)
        return Share(v.0, v.1)
    }
    public var perLink: [(PlantedLink, Share)] {
        byLink.map { ($0.key, Share($0.value.0, $0.value.1)) }.sorted { $0.0.description < $1.0.description }
    }
    public var falseShare: Share { Share(falseShown, shown) }
    public var signAccuracy: Share { Share(signRight, hits) }
    public var directionAccuracy: Share { Share(directedRight, directedOnPlanted) }
    public var lagAccuracy: Share { Share(lagNear, lagKnown) }
    public var nullAny: Share { Share(nullWithAny, nullPeople) }
    public var nullPerPersonYear: Double { nullPeople == 0 ? 0 : Double(nullFindings) / Double(nullPeople) * 365 / Double(days) }
    public var driverFalseShare: Share { Share(driverFalse, driverShown) }
    public var driverFalseOnDrivenPerPerson: Double { driverPeople == 0 ? 0 : Double(driverFalseOnDriven) / Double(driverPeople) }
}

/// The acceptance targets for a span (docs/design/mood/stage-3.md section 10). Recovery is relative: at each gated
/// strength an engine must find at least `relative` of the share the reference finds over the same links.
public struct TruthGates: Sendable {
    public let recovery: Set<Double>
    public let relative = 0.5
    public let falseShare = 0.10
    public let nullAny = 0.10
    public let direction = 0.95
    public let sign = 0.95
    public let lag = 0.80

    public init(days: Int) { recovery = days >= 180 ? [0.40, 0.25] : days >= 90 ? [0.40] : [] }

    public func failures(_ f: TruthFigures, reference: TruthFigures) -> [String] {
        var failed: [String] = []
        func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
        func atLeast(_ name: String, _ s: Share, _ line: Double) { if let v = s.share, v < line { failed.append("\(name) \(s) < \(pct(line))") } }
        func atMost(_ name: String, _ s: Share, _ line: Double) { if let v = s.share, v > line { failed.append("\(name) \(s) > \(pct(line))") } }
        for strength in recovery.sorted() {
            let s = f.recovery(strength)
            let ref = reference.recoveryWhere(strength, f.engine.reaches)
            if s.of == 0 {
                failed.append("recovery \(strength): nothing planted within reach")
            } else if ref.hits == 0 {
                failed.append("recovery \(strength): the reference finds none")
            } else if let v = s.share, v < relative * ref.share! {
                failed.append("recovery \(strength) \(s) < \(pct(relative * ref.share!)) (half of the reference's \(ref))")
            }
        }
        atMost("false share", f.falseShare, falseShare)
        atMost("null: people shown any", f.nullAny, nullAny)
        atLeast("sign", f.signAccuracy, sign)
        atLeast("direction", f.directionAccuracy, direction)
        atLeast("lag", f.lagAccuracy, lag)
        return failed
    }
}

public struct TruthRun: Sendable {
    public let figures: [(name: String, rows: [TruthFigures])]
    public let reference: String
    public let observed: [Int: [Double: [Double]]]
    public let people: Int
    public let firstSeed: UInt64

    public func rows(_ name: String) -> [TruthFigures] { figures.first { $0.name == name }?.rows ?? [] }

    public func failures(_ f: TruthFigures) -> [String] {
        TruthGates(days: f.days).failures(f, reference: rows(reference).first { $0.days == f.days }!)
    }
}

/// Runs `body` for each index on at most `threads` threads, results in order.
public func inParallel<T: Sendable>(_ count: Int, threads: Int, _ body: @escaping @Sendable (Int) -> T) -> [T] {
    let results = UnsafeMutablePointer<T?>.allocate(capacity: count)
    results.initialize(repeating: nil, count: count)
    defer {
        results.deinitialize(count: count)
        results.deallocate()
    }
    nonisolated(unsafe) let out = results
    let workers = max(1, min(threads, count))
    DispatchQueue.concurrentPerform(iterations: workers) { w in
        var i = w
        while i < count {
            out[i] = body(i)
            i += workers
        }
    }
    return (0..<count).map { results[$0]! }
}

/// Draws `people` persons per scenario for each span, seeds `firstSeed` up, and runs every engine on each. The seed
/// names the person; the scenario and span are a salt, so no span or scenario shares a draw.
public func runHarness(
    engines: [TruthEngine], reference: TruthEngine, days: [Int], people: Int, firstSeed: UInt64, links: [PlantedLink] = TruthLinks.wide,
    threads: Int = 2, families: [TruthFamily] = [], spec: @escaping @Sendable (TruthSpec) -> TruthSpec = { $0 },
    linksFor: (@Sendable (UInt64) -> [PlantedLink])? = nil
) -> TruthRun {
    let single = engines + (engines.contains { $0.name == reference.name } ? [] : [reference])
    let all = single + families.flatMap { f in f.names.map { TruthEngine(name: $0) { _ in [] } } }
    var out: [String: [TruthFigures]] = [:]
    var observed: [Int: [Double: [Double]]] = [:]
    for span in days {
        var scores: [String: [Scenario: [PersonScore]]] = [:]
        var read: [Double: [Double]] = [:]
        for scenario in Scenario.allCases {
            let results: [([PersonScore], [Double?], [PlantedLink])] = inParallel(people, threads: threads) { p in
                let seed = firstSeed + UInt64(p)
                var s = TruthSpec(days: span, links: scenario == .nullData ? [] : (linksFor?(seed) ?? links), hiddenDriver: scenario == .hiddenDriver)
                s = spec(s)
                let person = truthPerson(seed: seed, salt: UInt64(scenario.rawValue * 1000 + span), s)
                let table = observedDays(person.input, days: span)
                let strengths = person.planted.map { observedStrength($0, table: table) }
                let found = single.map { $0.run(person) } + families.flatMap { $0.run(person) }
                return (found.map { PersonScore(person, $0, observed: strengths) }, strengths, person.planted)
            }
            for (personScores, strengths, planted) in results {
                for (e, s) in zip(all, personScores) { scores[e.name, default: [:]][scenario, default: []].append(s) }
                if scenario == .planted {
                    for (i, r) in strengths.enumerated() { if let r { read[planted[i].strength, default: []].append(r) } }
                }
            }
        }
        observed[span] = read
        for e in all {
            out[e.name, default: []].append(TruthFigures(
                engine: e, days: span, planted: scores[e.name]![.planted]!, nullData: scores[e.name]![.nullData]!,
                hiddenDriver: scores[e.name]![.hiddenDriver]!))
        }
    }
    return TruthRun(figures: all.map { ($0.name, out[$0.name]!) }, reference: reference.name, observed: observed, people: people, firstSeed: firstSeed)
}

/// The second generator: people with no link, and the share of them each engine shows anything.
public func secondGeneratorRun(engines: [TruthEngine], people: Int, firstSeed: UInt64, days: Int = 180, threads: Int = 2) -> [(String, Share, Double)] {
    let results: [[Int]] = inParallel(people, threads: threads) { p in
        let person = secondPerson(seed: firstSeed + UInt64(p), days: days)
        return engines.map { $0.run(person).count }
    }
    return engines.enumerated().map { i, e in
        (e.name, Share(results.filter { $0[i] > 0 }.count, people), Double(results.reduce(0) { $0 + $1[i] }) / Double(people))
    }
}

func top(_ keys: [String: Int], _ n: Int = 3) -> String {
    keys.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(n).map { "\($0.key) \($0.value)" }.joined(separator: ", ")
}

public func truthTable(_ run: TruthRun) -> String {
    var planted: Set<Double> = [0.15, 0.25, 0.40]
    for (_, rows) in run.figures { for f in rows { planted.formUnion(f.strengths) } }
    let strengths = planted.sorted()
    var b = "| Engine | Days | \(strengths.map { "Found at \($0)" }.joined(separator: " | ")) | Read as 0.15 | 0.25 | 0.40 | False share | Sign right | Direction right | Lag right or next | No link: people shown any | Per person-year | Driver: false share | Driver: false on driven pairs per person |\n"
    b += "|" + String(repeating: " --- |", count: strengths.count + 13) + "\n"
    var notes: [String] = []
    for (name, rows) in run.figures {
        for f in rows {
            b += "| \(name) | \(f.days) | \(strengths.map { "\(f.recovery($0))" }.joined(separator: " | ")) | \(f.recoveryObserved(0.15)) | \(f.recoveryObserved(0.25)) | \(f.recoveryObserved(0.40)) | \(f.falseShare) | \(f.signAccuracy) | \(f.directionAccuracy) | \(f.lagAccuracy) | \(f.nullAny) | \(String(format: "%.2f", f.nullPerPersonYear)) | \(f.driverFalseShare) | \(String(format: "%.2f", f.driverFalseOnDrivenPerPerson)) |\n"
            let failed = run.failures(f)
            notes.append("\(name), \(f.days) days: \(failed.isEmpty ? "meets every gate" : "misses \(failed.joined(separator: "; "))")"
                + "; shown \(f.shown), false \(f.falseShown), reversed \(f.reversed), mediated \(f.mediated)"
                + (f.falseKeys.isEmpty ? "" : "; most often false: \(top(f.falseKeys))")
                + (f.nullKeys.isEmpty ? "" : "; with no link: \(top(f.nullKeys))"))
        }
    }
    b += "\n\(run.people) people per scenario and span, seeds from \(run.firstSeed). Recovery is gated at half of what \(run.reference) finds over the same links.\n"
    for span in run.observed.keys.sorted() {
        let read = run.observed[span]!
        b += "- Planted strength as the rendered streams read it, \(span) days: "
            + read.keys.sorted().map { "\($0) reads \(String(format: "%.2f", Numbers.mean(read[$0]!)))" }.joined(separator: ", ") + "\n"
    }
    for n in notes { b += "- \(n)\n" }
    return b
}
