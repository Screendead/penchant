import Foundation
import Store

// Call it (`insights-and-models.md` section 8): a range guessed for a habit's week, scored on the day model's
// totals, the same ones the weekly card shows.

public struct CallScore: Hashable, Sendable {
    public enum Lean: String, Hashable, Sendable {
        /// The weeks came out above the guesses.
        case low
        /// The weeks came out below the guesses.
        case high
    }

    /// Weeks with a guess and a finished total.
    public let scored: Int
    /// Ranges that held the week's total.
    public let held: Int
    /// Guesses made after Wednesday: counted, and said.
    public let late: Int
    /// From 4 scored weeks, when the 95% t interval of the mean error excludes zero.
    public let lean: Lean?
    /// The mean of each week's total less its best guess; 0 with nothing scored.
    public let meanError: Double
    /// Weeks whose error went the way of `lean`; 0 without one.
    public let leaningWeeks: Int

    public init(scored: Int, held: Int, late: Int, lean: Lean?, meanError: Double = 0, leaningWeeks: Int = 0) {
        self.scored = scored
        self.held = held
        self.late = late
        self.lean = lean
        self.meanError = meanError
        self.leaningWeeks = leaningWeeks
    }
}

/// One guessed week with its finished total, real or from the practice round.
public struct ScoredCall: Hashable, Sendable {
    public let low: Int
    public let high: Int
    /// The best guess, or the range's middle where none was made.
    public let best: Double
    public let total: Double
    public let late: Bool
    /// The week's Monday; nil in the practice round.
    public let week: DayKey?

    public init(low: Int, high: Int, best: Double? = nil, total: Double, late: Bool = false, week: DayKey? = nil) {
        self.low = low
        self.high = high
        self.best = best ?? Double(low + high) / 2
        self.total = total
        self.late = late
        self.week = week
    }

    public var held: Bool { Double(low) <= total && total <= Double(high) }
    /// Positive when the week came out above the best guess.
    public var error: Double { total - best }
}

/// A guess on the range line, whole units from 0 to `top`: its two ends and the best guess between them. None passes
/// another; an end pushes the best guess along.
public struct CallRange: Hashable, Sendable {
    public enum End: Hashable, Sendable { case low, mid, high }

    public private(set) var low: Int
    public private(set) var mid: Int
    public private(set) var high: Int
    public let top: Int

    public init(low: Int, high: Int, mid: Int? = nil, top: Int) {
        self.top = max(1, top)
        let a = min(max(0, low), self.top)
        let b = min(max(0, high), self.top)
        self.low = min(a, b)
        self.high = max(a, b)
        self.mid = min(max(mid ?? (a + b + 1) / 2, self.low), self.high)
    }

    /// The whole unit nearest `fraction` of the line.
    public func value(at fraction: Double) -> Int { Int((min(max(fraction, 0), 1) * Double(top)).rounded()) }

    /// Moves one end to `n`, stopping at the other; the best guess, inside the two.
    public func moving(_ end: End, to n: Int) -> CallRange {
        let n = min(max(0, n), top)
        var next = self
        switch end {
        case .low: next.low = min(n, high)
        case .high: next.high = max(n, low)
        case .mid: next.mid = n
        }
        next.mid = min(max(next.mid, next.low), next.high)
        return next
    }

    /// Moves all three by `units`, keeping the width, stopped by either end of the line.
    public func sliding(by units: Int) -> CallRange {
        let shift = min(max(units, -low), top - high)
        var next = self
        next.low += shift
        next.mid += shift
        next.high += shift
        return next
    }

    /// Which end a press at `n` takes: the nearer one, or with both ends on one number, the side the finger moved
    /// to; nil while it stays on that number.
    public func end(for n: Int) -> End? {
        if low == high { return n < low ? .low : n > high ? .high : nil }
        return abs(n - low) <= abs(n - high) ? .low : .high
    }
}

public enum CallIt {
    public static let practiceWeeks = 8
    /// How far back `lineTop` looks, further than the first practice week's own eight.
    public static let lineWeeks = 26
    public static let leanFromWeeks = 4

    /// A guess can be made or changed any day of its week, and not after.
    public static func open(_ week: DayKey, today: DayKey) -> Bool {
        week == week.monday && today >= week && today <= week.adding(days: 6)
    }

    /// Whole units, low no higher than high.
    public static func valid(low: Int, high: Int) -> Bool { low >= 0 && high >= low }

    /// The finished weeks the practice round asks about, oldest first, their totals hidden until guessed.
    public static func practice(today: DayKey) -> [DayKey] {
        (1...practiceWeeks).reversed().map { today.monday.adding(days: -7 * $0) }
    }

    /// The top of the range line: well past the busiest of the last `lineWeeks` finished weeks, and never under 10.
    public static func lineTop(_ habitID: String, journal: JournalDays, today: DayKey) -> Int {
        let weeks = (1...lineWeeks).map { n -> Double in
            let monday = today.monday.adding(days: -7 * n)
            return journal.total(habitID, from: monday, through: monday.adding(days: 6))
        }
        return max(10, Int(((weeks.max() ?? 0) * 1.5).rounded(.up)))
    }

    public static func total(_ habitID: String, week: DayKey, journal: JournalDays) -> Double {
        journal.total(habitID, from: week, through: week.adding(days: 6))
    }

    /// Where the handles start for `week`: the median of the 8 weeks before it and their middle half, in whole units.
    public static func start(_ habitID: String, week: DayKey, journal: JournalDays) -> (low: Int, mid: Int, high: Int) {
        let weeks = (1...practiceWeeks).map { n -> Double in
            total(habitID, week: week.monday.adding(days: -7 * n), journal: journal)
        }
        let sorted = weeks.sorted()
        let low = Int(quantile(sorted, 0.25).rounded(.down))
        let high = Int(quantile(sorted, 0.75).rounded(.up))
        let mid = Int(quantile(sorted, 0.5).rounded())
        return (min(low, mid), mid, max(mid, high))
    }

    /// The handles' start on a line to `top`: `start`, or a quarter to a half of the line when the 8 weeks before
    /// `week` hold nothing.
    public static func startRange(_ habitID: String, week: DayKey, journal: JournalDays, top: Int) -> CallRange {
        let start = start(habitID, week: week, journal: journal)
        if start.high == 0 { return CallRange(low: top / 4, high: top / 2, top: top) }
        return CallRange(low: start.low, high: start.high, mid: start.mid, top: top)
    }

    /// Every finished week with a guess for the habit, oldest first; a week with none is skipped, never a miss.
    public static func scored(_ habitID: String, calls: [WeekCalls], journal: JournalDays, today: DayKey) -> [ScoredCall] {
        calls.compactMap { week -> ScoredCall? in
            guard let monday = DayKey(parsing: week.week), monday.adding(days: 6) < today,
                  let guess = week.guesses.first(where: { $0.habitID == habitID })
            else { return nil }
            let late = DayKey(parsing: guess.madeOn).map { monday.days(to: $0) > 2 } ?? false
            let total = total(habitID, week: monday, journal: journal)
            return ScoredCall(low: guess.low, high: guess.high, best: guess.best, total: total, late: late, week: monday)
        }
        .sorted { $0.week! < $1.week! }
    }

    public static func score(_ habitID: String, calls: [WeekCalls], journal: JournalDays, today: DayKey) -> CallScore {
        score(scored(habitID, calls: calls, journal: journal, today: today))
    }

    /// The share held, the late count, and from `leanFromWeeks` a lean when the 95% t interval of the mean error
    /// excludes zero (master's `scoreCalls`).
    public static func score(_ weeks: [ScoredCall]) -> CallScore {
        let n = weeks.count
        guard n > 0 else { return CallScore(scored: 0, held: 0, late: 0, lean: nil) }
        let held = weeks.filter(\.held).count
        let late = weeks.filter(\.late).count
        let errors = weeks.map(\.error)
        let mean = errors.reduce(0, +) / Double(n)
        var lean: CallScore.Lean?
        if n >= leanFromWeeks {
            let squares: Double = errors.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
            let variance = squares / Double(n - 1)
            let half = tQuantile975(n - 1) * (variance / Double(n)).squareRoot()
            if mean - half > 0 { lean = .low } else if mean + half < 0 { lean = .high }
        }
        let sign: Double = lean == .low ? 1 : -1
        let leaning = lean == nil ? 0 : errors.filter { $0 * sign > 0 }.count
        return CallScore(scored: n, held: held, late: late, lean: lean, meanError: mean, leaningWeeks: leaning)
    }

    /// The 0.975 quantile of Student's t with `df` degrees of freedom, by bisection as master does it.
    public static func tQuantile975(_ df: Int) -> Double {
        var lo = 0.0
        var hi = 700.0
        for _ in 0..<80 {
            let t = (lo + hi) / 2
            if studentTCdf(t, Double(df)) < 0.975 { lo = t } else { hi = t }
        }
        return (lo + hi) / 2
    }
}

/// R's type 7 quantile of sorted, non-empty `values`.
private func quantile(_ sorted: [Double], _ q: Double) -> Double {
    let h = Double(sorted.count - 1) * q
    let lo = Int(h.rounded(.down))
    let hi = min(lo + 1, sorted.count - 1)
    return sorted[lo] + (h - Double(lo)) * (sorted[hi] - sorted[lo])
}

private func studentTCdf(_ t: Double, _ df: Double) -> Double {
    let tail = 0.5 * regularizedIncompleteBeta(df / 2, 0.5, df / (df + t * t))
    return t >= 0 ? 1 - tail : tail
}

private func regularizedIncompleteBeta(_ a: Double, _ b: Double, _ x: Double) -> Double {
    if x <= 0 { return 0 }
    if x >= 1 { return 1 }
    let logFront: Double = lgamma(a + b) - lgamma(a) - lgamma(b) + a * log(x) + b * log(1 - x)
    let front = exp(logFront)
    if x < (a + 1) / (a + b + 2) { return front * betaContinuedFraction(a, b, x) / a }
    return 1 - front * betaContinuedFraction(b, a, 1 - x) / b
}

/// Numerical Recipes' betacf, by the modified Lentz method.
private func betaContinuedFraction(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let tiny = 1e-300
    let qab = a + b
    let qap = a + 1
    let qam = a - 1
    var c = 1.0
    var d = 1 - qab * x / qap
    if abs(d) < tiny { d = tiny }
    d = 1 / d
    var h = d
    for step in 1...300 {
        let m = Double(step)
        let m2 = 2 * m
        var aa: Double = m * (b - m) * x / ((qam + m2) * (a + m2))
        d = 1 + aa * d
        if abs(d) < tiny { d = tiny }
        c = 1 + aa / c
        if abs(c) < tiny { c = tiny }
        d = 1 / d
        h *= d * c
        aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
        d = 1 + aa * d
        if abs(d) < tiny { d = tiny }
        c = 1 + aa / c
        if abs(c) < tiny { c = tiny }
        d = 1 / d
        let del = d * c
        h *= del
        if abs(del - 1) < 1e-14 { break }
    }
    return h
}
