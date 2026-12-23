import Foundation
import Store

// What changed and when (`insights-and-models.md` section 6): steady stretches across habits, sessions and
// weigh-ins, and the dates the person marked. Chapters claim no cause, carry no p-value and sit outside every
// family. The tested falls and shifts wait for the model.
//
// A port of the frozen app's chapters (`lib/chapters/chapters_math.dart` and `chapters_data.dart` on master): whole
// Monday-to-Sunday weeks, optimal partitioning with PELT's pruning under a summed Gaussian mean-shift cost on robustly
// standardised series, then a moving-block bootstrap of the residuals and a likelihood profile for each boundary.
// Two named differences: draws come from `SplitMix64`, not `dart:math`'s `Random`, so a boundary's share matches
// Dart only within Monte Carlo error; and once the person has used "Nothing", a habit's week with no known day
// leaves the fit instead of reading as zero (section 6, clean days).

public struct Chapter: Hashable, Sendable {
    public struct Level: Hashable, Sendable {
        /// A habit's id, or "sessions" or "weight".
        public let series: String
        /// The stretch's average a day (a week for sessions; the level for weight).
        public let value: Double

        public init(series: String, value: Double) {
            self.series = series
            self.value = value
        }
    }

    /// A Monday.
    public let start: DayKey
    /// The last day of the stretch: a Sunday, for the current chapter the last whole week's.
    public let end: DayKey
    /// How far the bootstrap moves the start; nil for the first chapter.
    public let startRange: ClosedRange<DayKey>?
    /// Every series with a value in the stretch, the one that moved most from the chapter before first (for the
    /// first chapter, into the next).
    public let levels: [Level]
    /// False when fewer than half the resamples keep the start where it is: "Maybe changed".
    public let sure: Bool

    public init(start: DayKey, end: DayKey, startRange: ClosedRange<DayKey>? = nil, levels: [Level], sure: Bool = true) {
        self.start = start
        self.end = end
        self.startRange = startRange
        self.levels = levels
        self.sure = sure
    }

    /// The weeks either side of `start` the bootstrap mostly puts it in; 0 for the first chapter.
    public var giveOrTakeWeeks: Int { startRange.map { $0.lowerBound.days(to: start) / 7 } ?? 0 }
}

/// A habit before and after a marked date, as two numbers and never a verdict.
public struct MarkedComparison: Hashable, Sendable {
    public static let days = 28

    public let habitID: String
    public let day: DayKey
    /// Nil when the journal does not reach 28 days that side.
    public let before: Double?
    public let after: Double?

    /// "1.9 a day before. 1.2 a day after."
    public var line: String? {
        switch (before, after) {
        case let (b?, a?): "\(Comparison.number(b)) a day before. \(Comparison.number(a)) a day after."
        case let (b?, nil): "\(Comparison.number(b)) a day before."
        case let (nil, a?): "\(Comparison.number(a)) a day after."
        case (nil, nil): nil
        }
    }
}

public enum Chapters {
    /// Fewer whole weeks than this and there is too little to split.
    public static let floorWeeks = 16
    /// A series takes part with at least this many weeks holding a value (for a habit or sessions, a non-zero one).
    public static let seriesFloorWeeks = 8
    public static let sessions = "sessions"
    public static let weight = "weight"

    /// Steady stretches, oldest first; none under `floorWeeks` whole weeks or with no series taking part.
    public static func find(_ input: InsightsInput) -> [Chapter] {
        guard let history = WeeklyHistory(input), history.weeks >= floorWeeks, !history.series.isEmpty else { return [] }
        let found = Segmentation(history.series.map(\.weekly))
        return chapters(history, found)
    }

    static func chapters(_ h: WeeklyHistory, _ s: Segmentation) -> [Chapter] {
        let ends = Array(s.starts.dropFirst()) + [h.weeks]
        let means: [[Double?]] = s.starts.indices.map { c in
            h.series.map { mean($0.weekly, from: s.starts[c], to: ends[c]) }
        }
        return s.starts.indices.map { c in
            let other: Int? = c > 0 ? c - 1 : (s.starts.count > 1 ? 1 : nil)
            var moved: [(series: Int, by: Double)] = []
            for j in h.series.indices {
                guard let m = means[c][j] else { continue }
                var by = 0.0
                if let other, let o = means[other][j], s.scales[j] > 0 { by = abs((m - o) / s.scales[j]) }
                moved.append((j, by))
            }
            moved.sort { $0.by != $1.by ? $0.by > $1.by : $0.series < $1.series }
            let levels = moved.map { j, _ in
                let series = h.series[j]
                let m = means[c][j]!
                return Chapter.Level(series: series.id, value: series.id == sessions || series.id == weight ? m : m / 7)
            }
            let start = h.firstWeek.adding(days: 7 * s.starts[c])
            let end = h.firstWeek.adding(days: 7 * ends[c] - 1)
            guard c > 0 else { return Chapter(start: start, end: end, levels: levels) }
            let b = s.boundaries[c - 1]
            let range = start.adding(days: -7 * b.giveOrTake)...start.adding(days: 7 * b.giveOrTake)
            return Chapter(start: start, end: end, startRange: range, levels: levels, sure: b.sure)
        }
    }

    static func mean(_ values: [Double?], from: Int, to: Int) -> Double? {
        let present = values[from..<to].compactMap { $0 }
        return present.isEmpty ? nil : present.reduce(0, +) / Double(present.count)
    }

    /// The 28 days each side of `day`, the day itself counted as after.
    public static func compare(_ habitID: String, around day: DayKey, journal: JournalDays, today: DayKey) -> MarkedComparison {
        let span = journal.span(of: habitID)
        let n = MarkedComparison.days
        var before: Double?
        var after: Double?
        if let first = span?.lowerBound, first.days(to: day) >= n {
            before = journal.total(habitID, from: day.adding(days: -n), through: day.adding(days: -1)) / Double(n)
        }
        if span != nil, day.days(to: today) >= n - 1 {
            after = journal.total(habitID, from: day, through: day.adding(days: n - 1)) / Double(n)
        }
        return MarkedComparison(habitID: habitID, day: day, before: before, after: after)
    }
}

/// The journal as whole Monday-to-Sunday weeks: the week under way and a first week begun mid-week are left out.
struct WeeklyHistory {
    struct Series {
        /// A habit's id, `Chapters.sessions` or `Chapters.weight`.
        let id: String
        /// One value a week, oldest first: a habit's total, sessions done, the mean weigh-in; nil for a week with
        /// none (before a habit's first entry, a week with no weigh-in, a habit's week with no known day).
        let weekly: [Double?]
    }

    /// A Monday.
    let firstWeek: DayKey
    let weeks: Int
    let series: [Series]

    /// Nil when nothing at all is logged before this week.
    init?(_ input: InsightsInput) {
        let journal = input.journal
        let thisWeek = input.today.monday
        let done = input.sessions.filter { $0.state == .done }.map(\.day)
        let weighed = input.weights.map { (day: journal.dayModel.day(containing: $0.at), kg: $0.kg) }
        let starts = journal.habits.compactMap { journal.span(of: $0.id)?.lowerBound } + done + weighed.map(\.day)
        guard let first = starts.filter({ $0 < thisWeek }).min() else { return nil }
        let firstWeek = first == first.monday ? first : first.monday.adding(days: 7)
        let weeks = max(0, firstWeek.days(to: thisWeek) / 7)
        self.firstWeek = firstWeek
        self.weeks = weeks

        func week(_ day: DayKey) -> Int? {
            guard day >= firstWeek, day < thisWeek else { return nil }
            return firstWeek.days(to: day) / 7
        }

        let known = KnownDays(input)
        var series: [Series] = []
        for habit in journal.habits {
            guard let span = journal.span(of: habit.id), let from = week(max(span.lowerBound, firstWeek)),
                  span.lowerBound < thisWeek else { continue }
            var weekly = [Double?](repeating: nil, count: weeks)
            for w in from..<weeks {
                var total = 0.0
                var counted = 0
                for d in 0..<7 {
                    let day = firstWeek.adding(days: 7 * w + d)
                    guard known.contains(day, habit: habit.id) else { continue }
                    total += journal.total(habit.id, on: day)
                    counted += 1
                }
                if counted > 0 { weekly[w] = total * 7 / Double(counted) }
            }
            if weekly.filter({ ($0 ?? 0) > 0 }).count >= Chapters.seriesFloorWeeks {
                series.append(Series(id: habit.id, weekly: weekly))
            }
        }

        var sessions = [Double](repeating: 0, count: weeks)
        for day in done { if let w = week(day) { sessions[w] += 1 } }
        if sessions.filter({ $0 > 0 }).count >= Chapters.seriesFloorWeeks {
            series.append(Series(id: Chapters.sessions, weekly: sessions))
        }

        var kg = [Double](repeating: 0, count: weeks)
        var count = [Int](repeating: 0, count: weeks)
        for w in weighed { if let i = week(w.day) { kg[i] += w.kg; count[i] += 1 } }
        if count.filter({ $0 > 0 }).count >= Chapters.seriesFloorWeeks {
            series.append(Series(id: Chapters.weight, weekly: kg.indices.map { count[$0] == 0 ? nil : kg[$0] / Double(count[$0]) }))
        }
        self.series = series
    }
}

/// Section 6's clean days: once the person has used "Nothing", an empty, unmarked day counts as zero only while they
/// were logging (an entry or a clean mark within 3 days either side); otherwise it is unknown. A journal with no clean
/// marks reads every day as known, as the frozen app does.
struct KnownDays {
    static let reach = 3

    private let marks: [DayKey: Set<String>?]
    private let logging: Set<DayKey>?

    init(_ input: InsightsInput) {
        marks = input.cleanDays
        guard !input.cleanDays.isEmpty else {
            logging = nil
            return
        }
        let journal = input.journal
        logging = Set(journal.uses.map { journal.dayModel.day(of: $0, counting: journal.counting) }).union(input.cleanDays.keys)
    }

    func contains(_ day: DayKey, habit: String) -> Bool {
        guard let logging else { return true }
        if let mark = marks[day], mark?.contains(habit) ?? true { return true }
        return (-Self.reach...Self.reach).contains { logging.contains(day.adding(days: $0)) }
    }
}

/// Weekly series split into chapters where their means shift together, with each boundary's certainty.
/// Deterministic for a given input.
struct Segmentation {
    static let minChapterWeeks = 4
    static let maxChapters = 12
    /// The penalty per boundary is this times series count times log(weeks), set so flat, noisy journals come out as
    /// one chapter.
    static let penaltyWeight = 1.5
    static let boundaryResamples = 200
    static let bootstrapBlockWeeks = 4
    /// A resample agrees with a boundary when it has one this close.
    static let agreeWeeks = 2
    /// A boundary held by fewer resamples than this is a "maybe".
    static let sureShare = 0.5

    struct Boundary: Hashable {
        /// The first week of the chapter it opens.
        let week: Int
        /// The share of resamples with a boundary within `agreeWeeks`, capped by the profile's weight there.
        let share: Double
        /// Weeks either side the resamples' nearest boundaries mostly fall in.
        let giveOrTake: Int

        var sure: Bool { share >= Segmentation.sureShare }
    }

    /// Each chapter's first week, oldest first; the first is always 0.
    let starts: [Int]
    /// One per chapter after the first.
    let boundaries: [Boundary]
    /// Per series, the robust centre and scale it was standardised by; a scale of 0 means it took no part.
    let centres: [Double]
    let scales: [Double]

    init(_ series: [[Double?]], seed: UInt64 = 34) {
        let n = series.first?.count ?? 0
        var centres: [Double] = []
        var scales: [Double] = []
        var z: [[Double?]] = []
        for s in series {
            let (centre, scale) = Self.robustScale(s)
            centres.append(centre)
            scales.append(scale)
            if scale > 0 { z.append(s.map { v in v.map { ($0 - centre) / scale } }) }
        }
        self.centres = centres
        self.scales = scales
        guard n >= 2 * Self.minChapterWeeks, !z.isEmpty else {
            starts = [0]
            boundaries = []
            return
        }
        var penalty = Self.penaltyWeight * Double(z.count) * log(Double(n))
        var starts = Self.partition(z, penalty: penalty)
        while starts.count > Self.maxChapters {
            penalty *= 1.25
            starts = Self.partition(z, penalty: penalty)
        }
        self.starts = starts
        boundaries = Self.certainty(z, starts: starts, penalty: penalty, seed: seed)
    }

    /// The median, and a noise scale from week-to-week differences so that a shift in level does not widen the scale
    /// it is measured against: the differences' root mean square over 2, any beyond five MADs clipped. Falls back to
    /// the values' own standard deviation when the differences are all zero.
    static func robustScale(_ s: [Double?]) -> (centre: Double, scale: Double) {
        let present = s.compactMap { $0 }
        guard present.count >= 2 else { return (present.first ?? 0, 0) }
        let centre = median(present)
        var diffs: [Double] = []
        for i in s.indices.dropFirst() { if let a = s[i], let b = s[i - 1] { diffs.append(a - b) } }
        var scale = 0.0
        if diffs.count >= 2 {
            let m = median(diffs)
            let mad = 1.4826 * median(diffs.map { abs($0 - m) })
            let clip = mad > 0 ? 5 * mad : .infinity
            let ss = diffs.reduce(0.0) { sum, d in
                let c = abs(d) > clip ? clip : d
                return sum + c * c
            }
            scale = (ss / Double(diffs.count) / 2).squareRoot()
        }
        if scale == 0 {
            let mean = present.reduce(0, +) / Double(present.count)
            let ss = present.reduce(0.0) { $0 + ($1 - mean) * ($1 - mean) }
            scale = (ss / Double(present.count - 1)).squareRoot()
        }
        return (centre, scale)
    }

    static func median(_ xs: [Double]) -> Double {
        let s = xs.sorted()
        let m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }

    /// Prefix sums per series over present weeks, for segment costs in time linear in the series count.
    struct Prefix {
        let n: Int
        private var count: [[Int]] = []
        private var sum: [[Double]] = []
        private var squares: [[Double]] = []

        init(_ z: [[Double?]]) {
            n = z.first?.count ?? 0
            for s in z {
                var c = [Int](repeating: 0, count: n + 1)
                var s1 = [Double](repeating: 0, count: n + 1)
                var s2 = [Double](repeating: 0, count: n + 1)
                for t in 0..<n {
                    let v = s[t]
                    c[t + 1] = c[t] + (v == nil ? 0 : 1)
                    s1[t + 1] = s1[t] + (v ?? 0)
                    s2[t + 1] = s2[t] + (v.map { $0 * $0 } ?? 0)
                }
                count.append(c)
                sum.append(s1)
                squares.append(s2)
            }
        }

        /// The residual sum of squares of weeks a..<b about each series' own mean.
        func cost(_ a: Int, _ b: Int) -> Double {
            var total = 0.0
            for j in count.indices {
                let c = count[j][b] - count[j][a]
                if c == 0 { continue }
                let s1 = sum[j][b] - sum[j][a]
                total += squares[j][b] - squares[j][a] - s1 * s1 / Double(c)
            }
            return total
        }

        func mean(_ j: Int, _ a: Int, _ b: Int) -> Double {
            let c = count[j][b] - count[j][a]
            return c == 0 ? 0 : (sum[j][b] - sum[j][a]) / Double(c)
        }
    }

    /// Optimal partitioning with PELT's pruning, which stays exact because a split never raises this cost.
    static func partition(_ z: [[Double?]], penalty: Double) -> [Int] {
        let p = Prefix(z)
        let n = p.n
        var best = [Double](repeating: .infinity, count: n + 1)
        var from = [Int](repeating: 0, count: n + 1)
        best[0] = -penalty
        var live = [0]
        if n >= minChapterWeeks {
            for t in minChapterWeeks...n {
                var low = Double.infinity
                var arg = 0
                for s in live where t - s >= minChapterWeeks {
                    let v = best[s] + p.cost(s, t) + penalty
                    if v < low {
                        low = v
                        arg = s
                    }
                }
                best[t] = low
                from[t] = arg
                live = live.filter { s in t - s < minChapterWeeks || best[s] + p.cost(s, t) <= low }
                if low.isFinite { live.append(t) }
            }
        }
        var starts: [Int] = []
        var t = n
        while t > 0 {
            t = from[t]
            starts.append(t)
        }
        return starts.reversed()
    }

    static func certainty(_ z: [[Double?]], starts: [Int], penalty: Double, seed: UInt64) -> [Boundary] {
        guard starts.count >= 2 else { return [] }
        let p = Prefix(z)
        let n = p.n
        let k = z.count
        let ends = Array(starts.dropFirst()) + [n]
        var fitted = [[Double?]](repeating: [Double?](repeating: nil, count: n), count: k)
        var residual = fitted
        for c in starts.indices {
            for j in 0..<k {
                let m = p.mean(j, starts[c], ends[c])
                for t in starts[c]..<ends[c] {
                    guard let v = z[j][t] else { continue }
                    fitted[j][t] = m
                    residual[j][t] = v - m
                }
            }
        }

        var rng = SplitMix64(seed: seed)
        var found: [[Int]] = []
        for _ in 0..<boundaryResamples {
            var source: [Int] = []
            while source.count < n {
                let at = draw(n - bootstrapBlockWeeks + 1, &rng)
                for i in 0..<bootstrapBlockWeeks where source.count < n { source.append(at + i) }
            }
            let drawn: [[Double?]] = (0..<k).map { j in
                (0..<n).map { t in fitted[j][t].map { $0 + (residual[j][source[t]] ?? 0) } }
            }
            found.append(Array(partition(drawn, penalty: penalty).dropFirst()))
        }

        return (1..<starts.count).map { b in
            let week = starts[b]
            // Each resample's nearest boundary, looked for no further than halfway to this one's neighbours, so it is
            // not another boundary's.
            let reach = max(agreeWeeks, min(week - starts[b - 1], ends[b] - week) / 2)
            var agree = 0
            var offsets: [Int] = []
            for f in found {
                let nearest = f.map { abs($0 - week) }.filter { $0 <= reach }.min()
                guard let nearest else { continue }
                offsets.append(nearest)
                if nearest <= agreeWeeks { agree += 1 }
            }
            offsets.sort()
            let spread = offsets.isEmpty ? reach : offsets[min(offsets.count - 1, Int(Double(offsets.count) * 0.8))]
            let profile = profile(p, from: starts[b - 1], week: week, to: ends[b])
            // A boundary no resample keeps is as unsure as its reach.
            let kept = offsets.count < boundaryResamples / 4 ? reach : spread
            return Boundary(
                week: week, share: min(Double(agree) / Double(boundaryResamples), profile.near),
                giveOrTake: max(1, max(profile.spread, kept)))
        }
    }

    /// An integer in 0..<bound from the engine's one generator.
    static func draw(_ bound: Int, _ rng: inout SplitMix64) -> Int {
        Int(rng.next().multipliedFullWidth(by: UInt64(bound)).high)
    }

    /// Where the boundary at `week` could sit between its neighbours' starts, holding them fixed: each place weighted
    /// by its likelihood, exp(-cost/2) on unit-variance values. The residual bootstrap alone keeps the fitted shift
    /// where it was found, so it is sure of a place the data hardly prefers; this is not. The weight within
    /// `agreeWeeks` of `week`, and the weeks either side holding 80% of it.
    static func profile(_ p: Prefix, from: Int, week: Int, to: Int) -> (near: Double, spread: Int) {
        let low = from + minChapterWeeks
        let high = to - minChapterWeeks
        guard high - low >= 1 else { return (1, 0) }
        let places = Array(low...high)
        let cost = places.map { p.cost(from, $0) + p.cost($0, to) }
        let least = cost.min()!
        let weight = cost.map { exp(-($0 - least) / 2) }
        let total = weight.reduce(0, +)
        var near = 0.0
        for i in places.indices where abs(places[i] - week) <= agreeWeeks { near += weight[i] }
        var spread = 0
        while true {
            var held = 0.0
            for i in places.indices where abs(places[i] - week) <= spread { held += weight[i] }
            if held >= 0.8 * total || spread > to - from { break }
            spread += 1
        }
        return (near / total, spread)
    }
}

/// The engine's one random generator: a seed gives the same run on any toolchain.
public struct SplitMix64: RandomNumberGenerator, Hashable, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
