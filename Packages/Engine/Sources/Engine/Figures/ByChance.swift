import Foundation
import Store

/// Whether a pattern across a habit's days is stronger than chance often makes. The days swap places within each
/// seven, so a slow rise or fall is no pattern, and count by the square root of their totals, so one heavy day does not
/// carry one.
///
/// Measured over 91 made-up days: a habit with no pattern got a weekday 16 to 74% of the time and a comparison 58 to
/// 67% of the time on the size of the difference alone, and 1 to 4% of the time here.
struct ByChance {
    static let rounds = 400
    /// The share of shuffles that may match what was seen before it is taken for chance.
    static let limit = 0.02

    private let days: [DayKey]
    private let roots: [Double]
    /// Each run of days that swap places, by index.
    private let sevens: [Range<Int>]

    /// `days` in order, holding only those known either way.
    init(_ days: [DayKey], total: (DayKey) -> Double) {
        self.days = days
        roots = days.map { total($0).squareRoot() }
        var sevens: [Range<Int>] = []
        for i in days.indices {
            if let last = sevens.last, days[last.lowerBound].days(to: days[i]) < 7 {
                sevens[sevens.count - 1] = last.lowerBound..<(i + 1)
            } else {
                sevens.append(i..<(i + 1))
            }
        }
        self.sevens = sevens
    }

    private func shuffle(_ values: inout [Double], _ random: inout SplitMix64) {
        for seven in sevens {
            var i = seven.upperBound - 1
            while i > seven.lowerBound {
                values.swapAt(i, Int.random(in: seven.lowerBound...i, using: &random))
                i -= 1
            }
        }
    }

    /// Whether the habit follows the days `mark` picks, either way.
    func follows(_ mark: (DayKey) -> Bool) -> Bool {
        let marked = days.indices.filter { mark(days[$0]) }
        guard !marked.isEmpty, marked.count < days.count else { return false }
        let even = roots.reduce(0, +) * Double(marked.count) / Double(days.count)
        func gap(_ values: [Double]) -> Double { abs(marked.reduce(0) { $0 + values[$1] } - even) }
        let seen = gap(roots) - 1e-9
        var values = roots, random = SplitMix64(seed: 1), matched = 0
        for _ in 0..<Self.rounds {
            shuffle(&values, &random)
            guard gap(values) >= seen else { continue }
            matched += 1
            if Double(matched) > Self.limit * Double(Self.rounds) { return false }
        }
        return true
    }

    /// The one, two or three weekdays that hold more than chance gives them, Monday 0; nil when none do.
    var weekdays: [Int]? {
        let at = days.map(\.weekdayIndex)
        func sums(_ values: [Double]) -> [Double] {
            var out = [Double](repeating: 0, count: 7)
            for i in values.indices { out[at[i]] += values[i] }
            return out
        }
        /// What the most-used one, two and three weekdays hold.
        func tops(_ sums: [Double]) -> [Double] {
            let s = sums.sorted(by: >)
            return [s[0], s[0] + s[1], s[0] + s[1] + s[2]]
        }
        let seenSums = sums(roots), seen = tops(seenSums)
        var values = roots, random = SplitMix64(seed: 1)
        var matched = [0, 0, 0], total = [0.0, 0, 0], squares = [0.0, 0, 0]
        for _ in 0..<Self.rounds {
            shuffle(&values, &random)
            let t = tops(sums(values))
            for k in 0..<3 {
                if t[k] >= seen[k] - 1e-9 { matched[k] += 1 }
                total[k] += t[k]
                squares[k] += t[k] * t[k]
            }
        }
        let n = Double(Self.rounds)
        /// How far past chance each count of weekdays stands, for those past it. Three tries share the limit.
        let far = (0..<3).map { k -> Double in
            guard Double(matched[k]) <= Self.limit / 2 * n else { return 0 }
            let mean = total[k] / n
            return (seen[k] - mean) / max((squares[k] / n - mean * mean).squareRoot(), 1e-9)
        }
        guard let k = far.indices.max(by: { far[$0] < far[$1] }), far[k] > 0 else { return nil }
        return Array(seenSums.indices.sorted { seenSums[$0] != seenSums[$1] ? seenSums[$0] > seenSums[$1] : $0 < $1 }.prefix(k + 1)).sorted()
    }
}
