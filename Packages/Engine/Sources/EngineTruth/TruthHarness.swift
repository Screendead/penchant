import Foundation
import Engine
import Store

// The planted-link harness (`docs/design/mood/stage-3.md` sections 10 and 11): any engine that turns an input into
// links, scored against made-up people whose truth is known. It knows nothing of how an engine works, so the model,
// an engine that shows every plain correlation and one that shows nothing are measured the same way.

public struct TruthFinding: Hashable, Sendable {
    public let source: LinkNode
    public let target: LinkNode
    /// Nil when the engine cannot say when.
    public let lag: TruthLag?
    public let sign: Int
    public let directed: Bool

    public init(source: LinkNode, target: LinkNode, lag: TruthLag?, sign: Int, directed: Bool = true) {
        self.source = source
        self.target = target
        self.lag = lag
        self.sign = sign
        self.directed = directed
    }

    public var pair: String { Truth.pair(source, target) }
    var key: String { directed ? "\(Truth.name(source))>\(Truth.name(target))" : pair }
}

public struct TruthEngine: Sendable {
    public let name: String
    public let run: @Sendable (InsightsInput) -> [TruthFinding]
    /// For a reading of the model: its links from the one fit a person gets, so several readings cost one fit.
    let read: (@Sendable (ModelRun) -> [TruthFinding])?

    public init(name: String, run: @escaping @Sendable (InsightsInput) -> [TruthFinding]) {
        self.name = name
        self.run = run
        self.read = nil
    }

    init(reading name: String, read: @escaping @Sendable (ModelRun) -> [TruthFinding]) {
        self.name = name
        self.run = { read(LinkModel.fit($0)) }
        self.read = read
    }

    /// The model as a reader would be shown it: consistent links only.
    public static let model = TruthEngine(reading: "The model") { run in
        findings(run) { $0.grade == .consistent }
    }

    /// The model with its floor lifted, to read what the floor costs. Never a gate.
    public static let modelWithoutFloor = TruthEngine.model(floor: false, line: LinkModel.falseSignLine)

    /// The model read at another false sign line (at most `LinkModel.earlyLine`), with or without its floor: what
    /// a calibration of the line would have to choose between. Never a gate.
    public static func model(floor: Bool, line: Double) -> TruthEngine {
        let name = "The model, line \(line)" + (floor ? "" : ", floor lifted")
        return TruthEngine(reading: name) { run in
            guard run.days >= LinkModel.showsFromDays else { return [] }
            return findings(run) { link in
                let allowed: Set<LinkCheck> = floor ? [.falseSignRate] : [.falseSignRate, .floor]
                return link.falseSignRate <= min(line, LinkModel.earlyLine) && Set(link.failed).isSubset(of: allowed)
            }
        }
    }

    public static let nothing = TruthEngine(name: "Shows nothing") { _ in [] }

    /// Every pair of nodes whose plain correlation, the same day or a day apart, has p under 0.05: nothing held
    /// fixed, no false-discovery step. The reference recovery is judged against.
    public static let everything = TruthEngine(name: "Every correlation") { input in
        let table = ModelTable(input)
        let nodes = table.nodes.sorted { Truth.name($0) < Truth.name($1) }
        var out: [TruthFinding] = []
        for (i, a) in nodes.enumerated() {
            for (j, b) in nodes.enumerated() where i != j {
                if i < j, let r = correlation(table.values[a]!, table.values[b]!, lag: 0) {
                    out.append(TruthFinding(source: a, target: b, lag: .sameDay, sign: r < 0 ? -1 : 1, directed: false))
                }
                if let r = correlation(table.values[a]!, table.values[b]!, lag: 1) {
                    out.append(TruthFinding(source: a, target: b, lag: .previousDay, sign: r < 0 ? -1 : 1))
                }
            }
        }
        return out
    }

    static func findings(_ run: ModelRun, where shown: (Link) -> Bool) -> [TruthFinding] {
        run.links.filter(shown).map { link in
            let lag: TruthLag?
            switch link.lag {
            case .sameDay: lag = .sameDay
            case .previousDay: lag = .previousDay
            case .threeDays: lag = .threeDays
            case .week: lag = .week
            default: lag = nil
            }
            return TruthFinding(source: link.source, target: link.target, lag: lag, sign: link.effect < 0 ? -1 : 1, directed: link.directed)
        }
    }

    /// The correlation of `a` a `lag` days back with `b`, when its p is under 0.05.
    static func correlation(_ a: [Double], _ b: [Double], lag: Int) -> Double? {
        var xs: [Double] = []
        var ys: [Double] = []
        for d in lag..<max(lag, b.count) where b[d].isFinite && a[d - lag].isFinite {
            xs.append(a[d - lag])
            ys.append(b[d])
        }
        guard xs.count >= 10, let r = TruthHarness.correlation(xs, ys), abs(r) < 1 else { return nil }
        let df = Double(xs.count - 2)
        let t = r * (df / (1 - r * r)).squareRoot()
        return Algebra.twoSidedP(z: Algebra.score(t: t, df: df)) < 0.05 ? r : nil
    }
}

public enum TruthVerdict: Sendable {
    /// On a planted link: the same pair, the right way round or undirected.
    case hit
    /// On a planted pair, the wrong way round.
    case reversed
    /// Joins two planted links end to end.
    case mediated
    /// On no planted pair.
    case falseLink
}

public enum TruthScenario: Int, Sendable, CaseIterable {
    /// The planted links, no hidden driver.
    case planted
    /// No link anywhere, every other structure kept.
    case nullData
    /// The planted links and a hidden driver.
    case hiddenDriver
}

public struct TruthShare: Hashable, Sendable, CustomStringConvertible {
    public let hits: Int
    public let of: Int

    public var share: Double? { of == 0 ? nil : Double(hits) / Double(of) }
    public var description: String { share.map { "\(Int(($0 * 100).rounded()))% (\(hits)/\(of))" } ?? "-" }
}

/// What one engine made of one person.
struct PersonScore {
    var findings: [TruthFinding] = []
    var verdicts: [TruthVerdict] = []
    var found: Set<Int> = []
    var signRight: Set<Int> = []
    var lagKnown: Set<Int> = []
    var lagNear: Set<Int> = []
    var falseOnDriven = 0

    init(_ person: TruthPerson, _ raw: [TruthFinding]) {
        var seen: Set<String> = []
        for f in raw where seen.insert(f.key).inserted {
            findings.append(f)
            let verdict = TruthHarness.verdict(f, person.planted)
            verdicts.append(verdict)
            if verdict == .falseLink && person.drivenPairs.contains(f.pair) { falseOnDriven += 1 }
            guard verdict == .hit else { continue }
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

    func count(_ v: TruthVerdict) -> Int { verdicts.filter { $0 == v }.count }
}

/// One engine over one span of days.
public struct TruthFigures: Sendable {
    public let engine: String
    public let days: Int
    public private(set) var recovery: [Double: TruthShare] = [:]
    public private(set) var falseShare = TruthShare(hits: 0, of: 0)
    public private(set) var signRight = TruthShare(hits: 0, of: 0)
    public private(set) var directionRight = TruthShare(hits: 0, of: 0)
    public private(set) var lagRight = TruthShare(hits: 0, of: 0)
    /// With no link anywhere: people shown anything.
    public private(set) var nullAny = TruthShare(hits: 0, of: 0)
    public private(set) var nullPerPersonYear = 0.0
    public private(set) var driverFalseShare = TruthShare(hits: 0, of: 0)
    public private(set) var driverFalseOnDrivenPerPerson = 0.0
    /// The pairs most often shown falsely, with links planted and with none.
    public private(set) var falsePairs: [String: Int] = [:]

    init(engine: String, days: Int, people: [TruthScenario: [TruthPerson]], scores: [TruthScenario: [PersonScore]]) {
        self.engine = engine
        self.days = days
        var found: [Double: (Int, Int)] = [:]
        var shown = 0, falseShown = 0, hits = 0, signs = 0, lagKnown = 0, lagNear = 0, directed = 0, directedRight = 0
        for (person, s) in zip(people[.planted] ?? [], scores[.planted] ?? []) {
            for (i, p) in person.planted.enumerated() {
                let held = found[p.strength] ?? (0, 0)
                found[p.strength] = (held.0 + (s.found.contains(i) ? 1 : 0), held.1 + 1)
            }
            shown += s.findings.count
            falseShown += s.count(.falseLink)
            hits += s.found.count
            signs += s.signRight.count
            lagKnown += s.lagKnown.count
            lagNear += s.lagNear.count
            for (f, v) in zip(s.findings, s.verdicts) {
                if v == .falseLink { falsePairs[f.key, default: 0] += 1 }
                guard f.directed, v == .hit || v == .reversed else { continue }
                directed += 1
                if v == .hit { directedRight += 1 }
            }
        }
        recovery = found.mapValues { TruthShare(hits: $0.0, of: $0.1) }
        falseShare = TruthShare(hits: falseShown, of: shown)
        signRight = TruthShare(hits: signs, of: hits)
        directionRight = TruthShare(hits: directedRight, of: directed)
        lagRight = TruthShare(hits: lagNear, of: lagKnown)
        let none = scores[.nullData] ?? []
        nullAny = TruthShare(hits: none.filter { !$0.findings.isEmpty }.count, of: none.count)
        let nullFindings = none.reduce(0) { $0 + $1.findings.count }
        nullPerPersonYear = none.isEmpty ? 0 : Double(nullFindings) / Double(none.count) * 365 / Double(days)
        for s in none { for f in s.findings { falsePairs[f.key, default: 0] += 1 } }
        let driven = scores[.hiddenDriver] ?? []
        driverFalseShare = TruthShare(hits: driven.reduce(0) { $0 + $1.count(.falseLink) }, of: driven.reduce(0) { $0 + $1.findings.count })
        driverFalseOnDrivenPerPerson = driven.isEmpty ? 0 : Double(driven.reduce(0) { $0 + $1.falseOnDriven }) / Double(driven.count)
    }

    /// The gates of `stage-3.md` section 10 this row misses. Recovery is relative: at each gated strength, at
    /// least half the share `reference` finds over the same people.
    public func failures(reference: TruthFigures) -> [String] {
        var failed: [String] = []
        let gated: [Double] = days >= 180 ? [0.40, 0.25] : (days >= 90 ? [0.40] : [])
        for strength in gated {
            guard let own = recovery[strength], let share = own.share else {
                failed.append("recovery \(strength): nothing planted")
                continue
            }
            guard let line = reference.recovery[strength]?.share, line > 0 else {
                failed.append("recovery \(strength): the reference finds none")
                continue
            }
            if share < TruthHarness.relativeRecovery * line {
                failed.append("recovery \(strength) \(own) under half the reference's \(reference.recovery[strength]!)")
            }
        }
        func atMost(_ name: String, _ s: TruthShare, _ line: Double) {
            if let v = s.share, v > line { failed.append("\(name) \(s) over \(line)") }
        }
        func atLeast(_ name: String, _ s: TruthShare, _ line: Double) {
            if let v = s.share, v < line { failed.append("\(name) \(s) under \(line)") }
        }
        atMost("false share", falseShare, TruthHarness.falseShareLine)
        atMost("no link: people shown any", nullAny, TruthHarness.nullAnyLine)
        atLeast("sign", signRight, 0.95)
        atLeast("direction", directionRight, 0.95)
        atLeast("lag", lagRight, 0.80)
        return failed
    }
}

public struct TruthRun: Sendable {
    /// By engine name, one row per span of days.
    public let figures: [String: [TruthFigures]]
    public let engines: [String]
    public let reference: String
    public let people: Int
    /// By span, each planted strength as the rendered streams read it, on average.
    public let observed: [Int: [Double: Double]]

    public func row(_ engine: String, days: Int) -> TruthFigures? { figures[engine]?.first { $0.days == days } }

    public func failures(_ engine: String, days: Int) -> [String] {
        guard let own = row(engine, days: days), let ref = row(reference, days: days) else { return ["no such row"] }
        return own.failures(reference: ref)
    }

    public var table: String {
        var strengths: Set<Double> = []
        for rows in figures.values { for f in rows { strengths.formUnion(f.recovery.keys) } }
        let order = strengths.sorted()
        var lines = ["| Engine | Days | " + order.map { "Found at \($0)" }.joined(separator: " | ")
            + " | False share | Sign right | Direction right | Lag right or next | No link: people shown any | Per person-year | Driver: false share | Driver: false on driven pairs per person |"]
        for name in engines {
            for f in figures[name] ?? [] {
                let found = order.map { f.recovery[$0]?.description ?? "-" }.joined(separator: " | ")
                let perYear = String(format: "%.2f", f.nullPerPersonYear)
                let onDriven = String(format: "%.2f", f.driverFalseOnDrivenPerPerson)
                lines.append("| \(name) | \(f.days) | \(found) | \(f.falseShare) | \(f.signRight) | \(f.directionRight) | \(f.lagRight) | \(f.nullAny) | \(perYear) | \(f.driverFalseShare) | \(onDriven) |")
                let top = f.falsePairs.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3)
                if !top.isEmpty { lines.append("  most often false: " + top.map { "\($0.key) \($0.value)" }.joined(separator: ", ")) }
            }
        }
        for days in observed.keys.sorted() {
            let read = observed[days]!.sorted { $0.key < $1.key }.map { "\($0.key) reads \(String(format: "%.2f", $0.value))" }
            lines.append("At \(days) days: " + read.joined(separator: ", "))
        }
        return lines.joined(separator: "\n")
    }
}

/// What a run with no link anywhere showed, for the null simulations.
public struct NullFigures: Sendable {
    public let people: Int
    /// Pair scores, and those whose two-sided p is under 0.05.
    public let scores: Int
    public let underFive: Int
    public let shownAny: Int
    public let shown: Int
    public let seconds: Double

    public var shareUnderFive: Double { scores == 0 ? 0 : Double(underFive) / Double(scores) }
    public var shareShownAny: Double { people == 0 ? 0 : Double(shownAny) / Double(people) }
}

public enum TruthHarness {
    public static let relativeRecovery = 0.5
    public static let falseShareLine = 0.10
    public static let nullAnyLine = 0.10
    /// The fewest people a scenario and span a gate may rest on.
    public static let gatePeople = 200

    static func verdict(_ f: TruthFinding, _ planted: [PlantedLink]) -> TruthVerdict {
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

    static func correlation(_ x: [Double], _ y: [Double]) -> Double? {
        let mx = Algebra.mean(x)
        let my = Algebra.mean(y)
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for i in x.indices {
            sxy += (x[i] - mx) * (y[i] - my)
            sxx += (x[i] - mx) * (x[i] - mx)
            syy += (y[i] - my) * (y[i] - my)
        }
        guard sxx > 0, syy > 0 else { return nil }
        return sxy / (sxx * syy).squareRoot()
    }

    /// How strong `link` reads in the rendered streams: the partial correlation of the source's window with the
    /// target's day, both with the target's day before held fixed. Nil under 20 days holding all three.
    public static func observedStrength(_ table: ModelTable, _ link: PlantedLink) -> Double? {
        guard let source = table.values[link.source], let target = table.values[link.target] else { return nil }
        let back: [Int]
        switch link.lag {
        case .sameDay: back = [0]
        case .previousDay: back = [1]
        case .threeDays: back = [1, 2, 3]
        case .week: back = Array(1...7)
        }
        var y: [Double] = [], x: [Double] = [], held: [Double] = []
        for d in 1..<max(1, target.count) where target[d].isFinite && target[d - 1].isFinite {
            let got = back.compactMap { d - $0 >= 0 && source[d - $0].isFinite ? source[d - $0] : nil }
            guard !got.isEmpty else { continue }
            y.append(target[d])
            x.append(Algebra.mean(got))
            held.append(target[d - 1])
        }
        guard y.count >= 20 else { return nil }
        func left(_ v: [Double]) -> [Double]? {
            guard let r = correlation(held, v) else { return nil }
            let slope = r * Algebra.spread(v) / Algebra.spread(held)
            let mh = Algebra.mean(held)
            let mv = Algebra.mean(v)
            return v.indices.map { v[$0] - mv - slope * (held[$0] - mh) }
        }
        guard let ry = left(y), let rx = left(x), let r = correlation(rx, ry) else { return nil }
        return r * Double(link.sign)
    }

    /// Work shared over the cores, each result kept at its own index.
    static func over<T: Sendable>(_ count: Int, _ work: @Sendable (Int) -> T) -> [T] {
        let box = Box<T>(count)
        DispatchQueue.concurrentPerform(iterations: count) { i in box.set(i, work(i)) }
        return box.values.map { $0! }
    }

    private final class Box<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var values: [T?]

        init(_ count: Int) { values = [T?](repeating: nil, count: count) }

        func set(_ i: Int, _ value: T) {
            lock.lock()
            values[i] = value
            lock.unlock()
        }
    }

    /// Every engine over the same made-up people: for each span, `people` with the links planted, as many with no
    /// link, and as many with the links and a hidden driver.
    public static func run(
        engines: [TruthEngine], reference: TruthEngine = .everything, days: [Int], people: Int,
        links: [PlantedLink] = Truth.ci, seed: UInt64 = 3000
    ) -> TruthRun {
        let all = engines.contains { $0.name == reference.name } ? engines : engines + [reference]
        var figures: [String: [TruthFigures]] = [:]
        var observed: [Int: [Double: Double]] = [:]
        for span in days {
            var persons: [TruthScenario: [TruthPerson]] = [:]
            var scores: [String: [TruthScenario: [PersonScore]]] = [:]
            for scenario in TruthScenario.allCases {
                let spec = TruthSpec(days: span, links: scenario == .nullData ? [] : links, hiddenDriver: scenario == .hiddenDriver)
                let base = seed + 100_000 * UInt64(scenario.rawValue) + UInt64(span) * 1000
                let made = over(people) { p -> (TruthPerson, [PersonScore], [Double?]) in
                    let person = Truth.person(seed: base + UInt64(p), spec)
                    let reads: [Double?]
                    if scenario == .planted {
                        let table = ModelTable(person.input)
                        reads = person.planted.map { observedStrength(table, $0) }
                    } else {
                        reads = []
                    }
                    let fitted = all.contains { $0.read != nil } ? LinkModel.fit(person.input) : nil
                    let scored = all.map { engine in
                        PersonScore(person, engine.read.map { $0(fitted!) } ?? engine.run(person.input))
                    }
                    return (person, scored, reads)
                }
                persons[scenario] = made.map(\.0)
                for (e, engine) in all.enumerated() { scores[engine.name, default: [:]][scenario] = made.map { $0.1[e] } }
                if scenario == .planted {
                    var sums: [Double: (Double, Double)] = [:]
                    for (person, _, reads) in made {
                        for (i, r) in reads.enumerated() {
                            guard let r else { continue }
                            let held = sums[person.planted[i].strength] ?? (0, 0)
                            sums[person.planted[i].strength] = (held.0 + r, held.1 + 1)
                        }
                    }
                    observed[span] = sums.mapValues { $0.0 / $0.1 }
                }
            }
            for engine in all {
                figures[engine.name, default: []].append(
                    TruthFigures(engine: engine.name, days: span, people: persons, scores: scores[engine.name] ?? [:]))
            }
        }
        return TruthRun(figures: figures, engines: all.map(\.name), reference: reference.name, people: people, observed: observed)
    }

    /// The model over made-up people with no link anywhere: how often a pair's score falls under 0.05, and how
    /// many people are shown anything.
    public static func nullRun(people: Int, spec: TruthSpec, seed: UInt64 = 7000, selfLoggedMoods: Bool = false) -> NullFigures {
        precondition(spec.links.isEmpty, "a null run plants nothing")
        let started = ContinuousClock.now
        let made = over(people) { p -> (Int, Int, Int) in
            let person = Truth.person(seed: seed + UInt64(p), spec)
            let run = LinkModel.fit(person.input, selfLoggedMoods: selfLoggedMoods)
            let judged = run.links.filter { !$0.failed.contains(.days) }
            let under = judged.filter { Algebra.twoSidedP(z: $0.score) < 0.05 }.count
            return (judged.count, under, run.links.filter { $0.grade == .consistent }.count)
        }
        let spent = ContinuousClock.now - started
        let seconds = Double(spent.components.seconds) + Double(spent.components.attoseconds) * 1e-18
        return NullFigures(
            people: people, scores: made.reduce(0) { $0 + $1.0 }, underFive: made.reduce(0) { $0 + $1.1 },
            shownAny: made.filter { $0.2 > 0 }.count, shown: made.reduce(0) { $0 + $1.2 }, seconds: seconds)
    }
}
