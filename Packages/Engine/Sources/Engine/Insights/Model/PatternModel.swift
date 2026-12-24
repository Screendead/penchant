import Foundation
import Store

// One model of what goes with what (docs/design/mood/stage-3.md sections 1 to 5). Every ordered pair of nodes is one
// question: with the target's own last value, the weekday and the trend held fixed, does the source's value in a
// window that ends before the target's moment go with the target? Each pair's windows give one score; the scores of
// all pairs together say how often a score that size has its sign wrong (a local false sign rate), and a pair is
// shown only under the line for that rate, over its floor, with a block bootstrap range clear of zero and a sign
// that survives leaving out any one week.
//
// Nothing here knows which pairs are plausible: every pair starts equal, and only the person's own days move one.

public struct PatternSettings: Sendable {
    /// The most of what a person is shown that may be expected to have its sign wrong.
    public var line = 0.1
    /// Whether the line is held by the shown pairs together (their chances averaged) or by each alone.
    public var sharedLine = true
    /// The least a shown difference may be, in the target's own day-to-day spread. At 0.5 the made-up people's strong
    /// links were found half as often in a year (27% against 56%) for a wrong share of 3% against 6%.
    public var floorShare = 0.25
    public var bootstrapDraws = 1000
    /// Before this many days nothing is fitted; before `findingDays` nothing fitted is a finding.
    public var fittingDays = 42
    public var findingDays = 90
    /// From this many days the longer windows open and every node's yesterday is held fixed.
    public var widerDays = 180
    /// The weight that holds the other nodes' yesterdays, in rows.
    public var ridge = 10.0
    public var holdEveryNode = true
    /// The three-day and seven-day windows of stage-3 section 2. Off: on the made-up people they cost a quarter of
    /// the medium links at a year (19% found against 23% at the same line) and a fifth of the strong ones at 180
    /// days, for every window is paid for; what they would find in links that act over days is in the hand-in.
    public var longWindows = false
    /// How far the reading of the scores leans toward "no link": as if this many pairs with none had been seen.
    public var nullWeight = 10.0
    /// The negative control: windows taken from the days after the target's, where no cause can sit.
    public var futureWindows = false
    /// The fewest rows a pair's window may rest on.
    public var minRows = 30
    /// The weekly looks running a pair must pass before it is shown; 1 shows it at once.
    public var steadyLooks = 3
    /// How many weeks back a pair may have been shown and still be held, and the chance of a wrong sign past which
    /// a shown pair goes.
    public var stayWeeks = 4
    public var leaveLine = 0.5
    /// The latest days read.
    public var maxDays = 365
    /// Draws a range for every pair, shown or not: for measuring how often ranges hold the truth.
    public var rangeForEveryPair = false
    /// Reads every node at its ranks.
    public var normalScores = true

    public init() {}

    public func with(_ change: (inout PatternSettings) -> Void) -> PatternSettings {
        var copy = self
        change(&copy)
        return copy
    }
}

/// One pair's window as fitted.
public struct PairTest: Sendable {
    public let source: PatternNode
    public let target: PatternNode
    public let lag: PatternLag
    /// The slope in the target's spread per the source's spread, its standard error and its score.
    public let slope: Double
    public let error: Double
    public let z: Double
    public let rows: Int
    /// The terms held fixed beside it.
    public let held: Int
}

/// One ordered pair after every check.
public struct PairVerdict: Sendable {
    public enum Stopped: String, Hashable, Sendable { case tooFewDays, withinNoise, tooSmall, rangeCrossesZero, oneWeekCarriesIt, notHeldYet }

    public let best: PairTest
    /// Every window fitted for the pair.
    public let windows: [PairTest]
    /// The pair's one score across its windows.
    public let z: Double
    /// The chance the sign is wrong, given every pair's score.
    public let falseSign: Double
    /// The difference between a high day and a low day of the source, in the target's own units, and its 95%
    /// range: both read through every pair's score, so a pair picked for a large score is pulled back by as much
    /// as picking flatters it. The range reaches zero while "no link" keeps more than a fortieth of the chance.
    public let size: Double
    public let range: ClosedRange<Double>
    /// The same difference as fitted, with nothing pulled back, and its range over weeks drawn again; nil where no
    /// range was drawn.
    public let plainSize: Double
    public let plainRange: ClosedRange<Double>?
    /// The source's low and high day the size is the difference between.
    public let low: Double
    public let high: Double
    public let floor: Double
    /// The target's own day-to-day spread, in its units.
    public let targetSpread: Double
    /// Nil when it is shown.
    public let stopped: Stopped?
    public var shown: Bool { stopped == nil }

    func with(stopped: Stopped?) -> PairVerdict {
        PairVerdict(
            best: best, windows: windows, z: z, falseSign: falseSign, size: size, range: range, plainSize: plainSize, plainRange: plainRange,
            low: low, high: high, floor: floor, targetSpread: targetSpread, stopped: stopped)
    }
}

public struct PatternResult: Sendable {
    public let days: Int
    public let nodes: [PatternNode]
    public let verdicts: [PairVerdict]
    /// Milliseconds of heart rate variability to one of recovery's own spreads; nil without it.
    public var recoveryMilliseconds: Double?
    public var shown: [PairVerdict] { verdicts.filter(\.shown) }
}

public enum PatternModel {
    /// The model with its findings steadied: a pair is shown only once it has passed every check on each of
    /// `steadyLooks` weekly looks running, and once shown it stays until its sign is no longer the likelier one. The
    /// looks are the same days cut back a week at a time, so nothing is kept between runs.
    public static func run(_ input: InsightsInput, settings: PatternSettings = PatternSettings()) -> PatternResult {
        let today = look(input, settings: settings)
        guard settings.steadyLooks > 1, !settings.futureWindows, today.days >= settings.findingDays else { return today }
        func key(_ v: PairVerdict) -> String { "\(v.best.source.key)>\(v.best.target.key)" }
        // Each earlier look: which pairs passed, and with which sign.
        var passed: [[String: Bool]] = [Dictionary(today.verdicts.filter(\.shown).map { (key($0), $0.best.slope > 0) }) { a, _ in a }]
        for back in 1..<(settings.steadyLooks + settings.stayWeeks) {
            let then = look(input.earlier(days: 7 * back), settings: settings)
            passed.append(Dictionary(then.verdicts.filter(\.shown).map { (key($0), $0.best.slope > 0) }) { a, _ in a })
        }
        func entered(_ k: String, sign: Bool, at start: Int) -> Bool {
            (start..<(start + settings.steadyLooks)).allSatisfy { passed[$0][k] == sign }
        }
        let verdicts = today.verdicts.map { v -> PairVerdict in
            let k = key(v), sign = v.best.slope > 0
            if entered(k, sign: sign, at: 0) { return v }
            let wasIn = (1...settings.stayWeeks).contains { entered(k, sign: sign, at: $0) }
            if wasIn, v.falseSign <= settings.leaveLine { return v.with(stopped: nil) }
            return v.shown ? v.with(stopped: .notHeldYet) : v
        }
        return PatternResult(days: today.days, nodes: today.nodes, verdicts: verdicts, recoveryMilliseconds: today.recoveryMilliseconds)
    }

    /// One look at the days as they stand.
    public static func look(_ input: InsightsInput, settings: PatternSettings = PatternSettings()) -> PatternResult {
        let built = NodeDays.build(input, maxDays: settings.maxDays)
        let days = built.days
        guard days >= settings.fittingDays, built.nodes.count >= 2 else {
            return PatternResult(days: days, nodes: built.nodes.map(\.node), verdicts: [])
        }
        let nodes = built.nodes
        let count = nodes.count
        // Each node in its own spread, so every slope is in spreads.
        var spread = [Double](repeating: 1, count: count)
        var center = [Double](repeating: 0, count: count)
        var z = [[Double]](repeating: [], count: count)
        for (k, node) in nodes.enumerated() {
            let seen = node.values.filter { !$0.isNaN }
            center[k] = Numbers.mean(seen)
            spread[k] = Numbers.sd(seen)
            z[k] = settings.normalScores ? normalScores(node.values) : node.values.map { ($0 - center[k]) / spread[k] }
        }
        let weekday0 = built.first.weekdayIndex
        let wider = days >= settings.widerDays
        let lags: [PatternLag] = wider && settings.longWindows ? [.sameDay, .dayBefore, .threeDays, .week] : [.sameDay, .dayBefore]

        func window(_ source: Int, _ lag: PatternLag, _ t: Int) -> Double {
            let v = z[source]
            func meanOf(_ range: ClosedRange<Int>, least: Int) -> Double {
                var s = 0.0, n = 0
                for u in range where u >= 0 && u < days && !v[u].isNaN {
                    s += v[u]
                    n += 1
                }
                return n >= least ? s / Double(n) : .nan
            }
            if settings.futureWindows {
                switch lag {
                case .sameDay: return t + 1 < days ? v[t + 1] : .nan
                case .dayBefore: return t + 2 < days ? v[t + 2] : .nan
                case .threeDays: return meanOf((t + 1)...(t + 3), least: 2)
                case .week: return meanOf((t + 1)...(t + 7), least: 4)
                }
            }
            switch lag {
            case .sameDay: return v[t]
            case .dayBefore: return t >= 1 ? v[t - 1] : .nan
            case .threeDays: return meanOf((t - 3)...(t - 1), least: 2)
            case .week: return meanOf((t - 7)...(t - 1), least: 4)
            }
        }

        struct Target {
            let node: Int
            var rows: [Int] = []
            var previous: [Double] = []
        }
        struct Design {
            var x: [Double]
            var y: [Double]
            var used: [Int]
            let columns: Int
            let base: Int
            let held: Int
        }
        // The rows of one pair's window: the basics, from `widerDays` yesterday's value of every other node, then
        // the window itself, last.
        func design(_ target: Target, _ i: Int, _ lag: PatternLag) -> Design? {
            let j = target.node
            let held = wider && settings.holdEveryNode ? (0..<count).filter { $0 != i && $0 != j } : []
            var used: [Int] = [], windows: [Double] = [], own: [Double] = []
            var present = [Int](repeating: 0, count: 7)
            for (r, t) in target.rows.enumerated() {
                let w = window(i, lag, t)
                if w.isNaN { continue }
                used.append(t)
                windows.append(w)
                own.append(target.previous[r])
                present[(weekday0 + t) % 7] += 1
            }
            guard used.count >= settings.minRows else { return nil }
            // A weekday this window never falls on has no level to hold.
            let reference = present.indices.max { present[$0] < present[$1] }!
            let dummies = (0..<7).filter { $0 != reference && present[$0] >= 2 }
            let base = 3 + dummies.count
            let p = base + held.count + 1
            var x: [Double] = [], y: [Double] = []
            x.reserveCapacity(used.count * p)
            for (r, t) in used.enumerated() {
                x.append(1)
                x.append(Double(t) / Double(days) - 0.5)
                x.append(own[r])
                let weekday = (weekday0 + t) % 7
                for d in dummies { x.append(weekday == d ? 1 : 0) }
                for k in held {
                    let v = z[k][t - 1]
                    x.append(v.isNaN ? 0 : v)
                }
                x.append(windows[r])
                y.append(z[j][t])
            }
            guard y.count >= settings.minRows, y.count - p >= 20 else { return nil }
            return Design(x: x, y: y, used: used, columns: p, base: base, held: held.count)
        }
        // Ridge on the held yesterdays: as many made-up rows of zero as the weight says.
        func ridged(_ rows: [Double], _ y: [Double], columns: Int, base: Int, held: Int) -> ([Double], [Double]) {
            guard held > 0 else { return (rows, y) }
            var rows = rows
            let root = settings.ridge.squareRoot()
            for h in 0..<held {
                var row = [Double](repeating: 0, count: columns)
                row[base + h] = root
                rows += row
            }
            return (rows, y + [Double](repeating: 0, count: held))
        }

        struct Fitted {
            var test: PairTest
            var target: Int
            var source: Int
        }
        var targets: [Target] = []
        var perPair: [[Fitted]] = []

        for j in 0..<count where nodes[j].node != .urge {
            // The target's rows: a day it has a value and a value of its own within the three days before.
            var target = Target(node: j)
            for t in 1..<days where !z[j][t].isNaN {
                var back = t - 1
                while back >= max(0, t - 3), z[j][back].isNaN { back -= 1 }
                guard back >= max(0, t - 3) else { continue }
                target.rows.append(t)
                target.previous.append(z[j][back])
            }
            guard target.rows.count >= settings.minRows else { continue }
            targets.append(target)
            for i in 0..<count where i != j {
                guard !sameSubstance(nodes[i].node, nodes[j].node, input) else { continue }
                var fits: [Fitted] = []
                for lag in lags {
                    if lag == .sameDay, !settings.futureWindows, nodes[i].phase >= nodes[j].phase { continue }
                    guard let d = design(target, i, lag) else { continue }
                    let n = d.y.count, p = d.columns
                    let (x, y) = ridged(d.x, d.y, columns: p, base: d.base, held: d.held)
                    guard let fit = LeastSquares(rows: x, columns: p, y: y) else { continue }
                    let slope = fit.coefficients[p - 1]
                    // The made-up rows carry no days of their own.
                    let df = Double(n - d.base - 1) - Double(d.held) * Double(n) / (Double(n) + settings.ridge)
                    guard df >= 15 else { continue }
                    let error = fit.lastStandardError * (Double(fit.degreesOfFreedom) / df).squareRoot()
                    guard error > 0, error.isFinite else { continue }
                    let test = PairTest(
                        source: nodes[i].node, target: nodes[j].node, lag: lag, slope: slope, error: error,
                        z: Numbers.zOfT(slope / error, df), rows: n, held: n - Int(df.rounded()))
                    fits.append(Fitted(test: test, target: targets.count - 1, source: i))
                }
                if !fits.isEmpty { perPair.append(fits) }
            }
        }
        // What is left of the source's window and of the target once everything held is taken out of both.
        func leftovers(_ f: Fitted) -> (own: [Double], left: [Double], days: [Int])? {
            guard let d = design(targets[f.target], f.source, f.test.lag) else { return nil }
            let n = d.y.count, p = d.columns
            var others: [Double] = [], xs: [Double] = []
            others.reserveCapacity(n * (p - 1))
            for r in 0..<n {
                others += d.x[(r * p)..<(r * p + p - 1)]
                xs.append(d.x[r * p + p - 1])
            }
            let (ox, oy) = ridged(others, xs, columns: p - 1, base: d.base, held: d.held)
            let (tx, ty) = ridged(others, d.y, columns: p - 1, base: d.base, held: d.held)
            guard let a = LeastSquares(rows: ox, columns: p - 1, y: oy), let b = LeastSquares(rows: tx, columns: p - 1, y: ty) else { return nil }
            return (a.residuals(rows: others, y: xs), b.residuals(rows: others, y: d.y), d.used)
        }

        // One score a pair: its strongest window, paid for by the number of windows it had. Counting overlapping
        // windows as fewer (Nyholt's count) was tried and left the scores of people with no link too wide (spread
        // 1.07 against 0.96 this way), so every window is paid for in full.
        let pairScores: [(z: Double, best: Fitted, all: [PairTest])] = perPair.map { fits in
            let best = fits.max { abs($0.test.z) < abs($1.test.z) }!
            let p = 2 * Numbers.normalUpper(abs(best.test.z))
            let paid = 1 - pow(1 - p, Double(fits.count))
            let score = Numbers.normalQuantileUpper(max(paid, 1e-300) / 2)
            return (best.test.z < 0 ? -score : score, best, fits.map(\.test))
        }
        let shrink = Shrinkage(scores: pairScores.map(\.z), nullWeight: settings.nullWeight)
        let nodeIndex = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($1.node, $0) })

        // What is shown is the largest set of pairs, surest first, whose chances of a wrong sign average at most
        // the line: of what one person is shown, about that share is expected wrong. A pair far under the line
        // makes room for one a little over it; with no sure pair, a pair must be under the line alone.
        let chances = pairScores.map { shrink.falseSign($0.z) }
        var within = [Bool](repeating: false, count: chances.count)
        var sum = 0.0
        for (rank, n) in chances.indices.sorted(by: { chances[$0] < chances[$1] }).enumerated() {
            sum += chances[n]
            guard sum / Double(rank + 1) <= settings.line, settings.sharedLine || chances[n] <= settings.line else { break }
            within[n] = true
        }

        var verdicts: [PairVerdict] = []
        for (n, pair) in pairScores.enumerated() {
            let test = pair.best.test
            let i = nodeIndex[test.source]!, j = nodeIndex[test.target]!
            let falseSign = chances[n]
            let ends = contrast(nodes[i])
            let scale = spread[j] / spread[i] * (ends.high - ends.low)
            let floor = settings.floorShare * spread[j]
            // The fitted slope pulled back, and its range, in scores and then in the target's units.
            let read = shrink.posterior(test.z)
            let unit = test.z == 0 ? 0 : test.slope / test.z * scale
            let size = read.mean * unit
            let range = min(read.low * unit, read.high * unit)...max(read.low * unit, read.high * unit)
            var stopped: PairVerdict.Stopped?
            var plainRange: ClosedRange<Double>?
            if days < settings.findingDays {
                stopped = .tooFewDays
            } else if !within[n] {
                stopped = .withinNoise
            }
            if stopped == nil || settings.rangeForEveryPair {
                let parts = leftovers(pair.best) ?? ([], [], [])
                let drawn = blockRange(own: parts.own, left: parts.left, days: parts.days, draws: settings.bootstrapDraws, seed: stableSeed(test))
                // The drawn weeks know nothing of the terms held fixed, which cost rows: the range is widened by
                // what they cost, and never narrower than the fit's own.
                let widen = (Double(test.rows) / Double(max(1, test.rows - test.held))).squareRoot()
                let t = Numbers.studentQuantile(0.975, Double(max(1, test.rows - test.held)))
                let low = min(test.slope - (test.slope - drawn.low) * widen, test.slope - t * test.error)
                let high = max(test.slope + (drawn.high - test.slope) * widen, test.slope + t * test.error)
                plainRange = min(low * scale, high * scale)...max(low * scale, high * scale)
                if stopped == nil {
                    if abs(size) < floor {
                        stopped = .tooSmall
                    } else if low <= 0 && high >= 0 {
                        stopped = .rangeCrossesZero
                    } else if !drawn.everyWeekAgrees {
                        stopped = .oneWeekCarriesIt
                    }
                }
            }
            verdicts.append(PairVerdict(
                best: test, windows: pair.all, z: pair.z, falseSign: falseSign, size: size, range: range, plainSize: test.slope * scale,
                plainRange: plainRange, low: ends.low, high: ends.high, floor: floor, targetSpread: spread[j], stopped: stopped))
        }
        return PatternResult(days: days, nodes: nodes.map(\.node), verdicts: verdicts, recoveryMilliseconds: built.recoveryMilliseconds)
    }

    /// Each value as the standard normal's value at its rank, ties sharing the middle of theirs: a count, a yes or
    /// no and a long-tailed measure are all read on one scale, and no single day can carry a slope.
    static func normalScores(_ values: [Double]) -> [Double] {
        let order = values.indices.filter { !values[$0].isNaN }.sorted { values[$0] < values[$1] }
        var out = [Double](repeating: .nan, count: values.count)
        let n = Double(order.count)
        var a = 0
        while a < order.count {
            var b = a
            while b + 1 < order.count, values[order[b + 1]] == values[order[a]] { b += 1 }
            let rank = (Double(a + b) / 2 + 0.5) / n
            let score = -Numbers.normalQuantileUpper(rank)
            for k in a...b { out[order[k]] = score }
            a = b + 1
        }
        let seen = out.filter { !$0.isNaN }
        let m = Numbers.mean(seen), s = Numbers.sd(seen)
        return out.map { ($0 - m) / s }
    }

    /// The same pair draws the same weeks on every run.
    static func stableSeed(_ test: PairTest) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for b in "\(test.source.key)>\(test.target.key)@\(test.lag.rawValue)".utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01B3 }
        return h
    }

    /// A habit set against the same substance logged with meals is one thing counted twice, never a pair.
    static func sameSubstance(_ a: PatternNode, _ b: PatternNode, _ input: InsightsInput) -> Bool {
        func habit(_ n: PatternNode) -> String? { if case .habit(let id) = n { id } else { nil } }
        for (x, y) in [(a, b), (b, a)] {
            guard let id = habit(x) else { continue }
            if y == .alcohol, input.alcoholHabits.contains(id) { return true }
            if y == .caffeine, input.caffeineHabits.contains(id) { return true }
        }
        return false
    }

    /// The low and high day of a source a size is the difference between: for a habit or a substance used on some
    /// days and not others, a day without and the usual day with; else the middles of its lower and upper thirds.
    static func contrast(_ node: NodeSeries) -> (low: Double, high: Double) {
        let seen = node.values.filter { !$0.isNaN }.sorted()
        let zeros = seen.filter { $0 == 0 }.count
        if node.countsFromZero, zeros * 5 >= seen.count, zeros < seen.count {
            return (0, Numbers.mean(seen.filter { $0 > 0 }))
        }
        let third = max(1, seen.count / 3)
        return (Numbers.mean(Array(seen.prefix(third))), Numbers.mean(Array(seen.suffix(third))))
    }

    /// The slope's 95% range over calendar weeks drawn again with replacement, and whether its sign holds with any
    /// one week left out. The draws depend only on `seed`, so the same days give the same range.
    static func blockRange(own: [Double], left: [Double], days: [Int], draws: Int, seed: UInt64) -> (low: Double, high: Double, everyWeekAgrees: Bool) {
        var blocks: [Int: (xy: Double, xx: Double)] = [:]
        for r in 0..<own.count {
            let b = days[r] / 7
            let v = blocks[b] ?? (0, 0)
            blocks[b] = (v.xy + own[r] * left[r], v.xx + own[r] * own[r])
        }
        let parts = blocks.keys.sorted().map { blocks[$0]! }
        let xy = parts.reduce(0) { $0 + $1.xy }, xx = parts.reduce(0) { $0 + $1.xx }
        guard parts.count >= 4, xx > 0 else { return (-.infinity, .infinity, false) }
        let sign = xy >= 0
        let agrees = parts.allSatisfy { (xy - $0.xy >= 0) == sign }
        var state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x1234_5678_9ABC_DEF1
        func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var v = state
            v = (v ^ (v >> 30)) &* 0xBF58_476D_1CE4_E5B9
            v = (v ^ (v >> 27)) &* 0x94D0_49BB_1331_11EB
            return v ^ (v >> 31)
        }
        var slopes: [Double] = []
        slopes.reserveCapacity(draws)
        let m = UInt64(parts.count)
        for _ in 0..<draws {
            var sxy = 0.0, sxx = 0.0
            for _ in 0..<parts.count {
                let part = parts[Int(next() % m)]
                sxy += part.xy
                sxx += part.xx
            }
            if sxx > 0 { slopes.append(sxy / sxx) }
        }
        slopes.sort()
        guard slopes.count >= 40 else { return (-.infinity, .infinity, false) }
        return (slopes[Int(Double(slopes.count) * 0.025)], slopes[min(slopes.count - 1, Int(Double(slopes.count) * 0.975))], agrees)
    }
}

/// Adaptive shrinkage over every pair's score (Stephens 2017): the scores are read as a true size plus noise of
/// spread one, the sizes as none at all or a normal of one of a few widths, the mix fitted to the scores themselves.
/// It gives each score the chance that its sign is wrong.
struct Shrinkage {
    static let widths: [Double] = [0, 1, 1.5, 2, 3, 4, 6, 8, 12]
    let weights: [Double]

    init(scores: [Double], nullWeight: Double) {
        let k = Self.widths.count
        var w = [Double](repeating: 1 / Double(k), count: k)
        guard !scores.isEmpty else {
            weights = w
            return
        }
        let density: [[Double]] = scores.map { z in Self.widths.map { Numbers.normalDensity(z, sd: (1 + $0 * $0).squareRoot()) } }
        for _ in 0..<200 {
            var sum = [Double](repeating: 0, count: k)
            for d in density {
                var total = 0.0
                for c in 0..<k { total += w[c] * d[c] }
                guard total > 0 else { continue }
                for c in 0..<k { sum[c] += w[c] * d[c] / total }
            }
            sum[0] += nullWeight
            let all = sum.reduce(0, +)
            var moved = 0.0
            for c in 0..<k {
                let next = sum[c] / all
                moved = max(moved, abs(next - w[c]))
                w[c] = next
            }
            if moved < 1e-7 { break }
        }
        weights = w
    }

    /// The true size behind a score of `z`, in scores: its mean and its 95% range, "no link" counted in.
    func posterior(_ z: Double) -> (mean: Double, low: Double, high: Double) {
        var parts: [(weight: Double, mean: Double, sd: Double)] = []
        var total = 0.0
        for (c, width) in Self.widths.enumerated() {
            let v = 1 + width * width
            let d = weights[c] * Numbers.normalDensity(z, sd: v.squareRoot())
            total += d
            parts.append((d, z * width * width / v, (width * width / v).squareRoot()))
        }
        guard total > 0 else { return (0, 0, 0) }
        var mean = 0.0
        for p in parts { mean += p.weight / total * p.mean }
        func below(_ x: Double) -> Double {
            var sum = 0.0
            for p in parts { sum += p.weight / total * (p.sd == 0 ? (x >= 0 ? 1 : 0) : 1 - Numbers.normalUpper((x - p.mean) / p.sd)) }
            return sum
        }
        func quantile(_ q: Double) -> Double {
            var lo = -abs(z) - 12, hi = abs(z) + 12
            for _ in 0..<60 {
                let mid = (lo + hi) / 2
                if below(mid) >= q { hi = mid } else { lo = mid }
            }
            return abs(hi) < 1e-9 ? 0 : hi
        }
        return (mean, quantile(0.025), quantile(0.975))
    }

    /// The chance a pair scoring `z` has no link or one of the other sign.
    func falseSign(_ z: Double) -> Double {
        var total = 0.0, wrong = 0.0
        for (c, width) in Self.widths.enumerated() {
            let v = 1 + width * width
            let d = weights[c] * Numbers.normalDensity(z, sd: v.squareRoot())
            total += d
            if width == 0 {
                wrong += d
            } else {
                // Given this width the true size is normal about z·w²/(1+w²) with variance w²/(1+w²).
                let mean = abs(z) * width * width / v, sd = (width * width / v).squareRoot()
                wrong += d * Numbers.normalUpper(mean / sd)
            }
        }
        return total > 0 ? wrong / total : 1
    }
}
