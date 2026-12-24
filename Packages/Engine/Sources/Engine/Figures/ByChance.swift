import Foundation
import Store

/// How often chance makes a pattern across a habit's days as strong as the one seen. The days swap places within each
/// seven, so a slow rise or fall is no pattern, and count by the square root of their totals, so one heavy day does not
/// carry one.
///
/// On the size of the difference alone, a made-up habit with no pattern in 91 days got a weekday 16 to 74% of the time
/// and a comparison 58 to 67% of the time.
struct ByChance {
    private static let rounds = 2000
    /// Matches enough to answer early: chance does it often.
    private static let enough = 20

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

    private static func share(_ matched: Int, after rounds: Int) -> Double {
        matched >= enough ? Double(matched) / Double(rounds) : Double(matched + 1) / Double(rounds + 1)
    }

    /// Of the habit following the days `mark` picks, either way.
    func follows(_ mark: (DayKey) -> Bool) -> Double {
        let marked = days.indices.filter { mark(days[$0]) }
        guard !marked.isEmpty, marked.count < days.count else { return 1 }
        let even = roots.reduce(0, +) * Double(marked.count) / Double(days.count)
        func gap(_ values: [Double]) -> Double { abs(marked.reduce(0) { $0 + values[$1] } - even) }
        let seen = gap(roots) - 1e-9
        var values = roots, random = SplitMix64(seed: 1), matched = 0
        for round in 1...Self.rounds {
            shuffle(&values, &random)
            if gap(values) >= seen { matched += 1 }
            if matched == Self.enough { return Self.share(matched, after: round) }
        }
        return Self.share(matched, after: Self.rounds)
    }

    /// The one, two or three weekdays that stand furthest past chance, Monday 0, and how often chance does as much.
    var weekdays: (days: [Int], chance: Double) {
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
        var matched = [0, 0, 0], total = [0.0, 0, 0], squares = [0.0, 0, 0], round = 0
        while round < Self.rounds, matched.min()! < Self.enough {
            round += 1
            shuffle(&values, &random)
            let t = tops(sums(values))
            for k in 0..<3 {
                if t[k] >= seen[k] - 1e-9 { matched[k] += 1 }
                total[k] += t[k]
                squares[k] += t[k] * t[k]
            }
        }
        let n = Double(round)
        let far = (0..<3).map { k -> Double in
            let mean = total[k] / n
            return (seen[k] - mean) / max((squares[k] / n - mean * mean).squareRoot(), 1e-9)
        }
        let k = far.indices.max { far[$0] < far[$1] }!
        let most = seenSums.indices.sorted { seenSums[$0] != seenSums[$1] ? seenSums[$0] > seenSums[$1] : $0 < $1 }
        // Three tries, one, two and three weekdays, so three chances.
        return (most.prefix(k + 1).sorted(), min(1, 3 * Self.share(matched[k], after: round)))
    }

    /// Of what is kept, the share that may still be chance.
    static let budget = 0.1

    /// The highest chance at which to keep one of `chances`, everything looked at, so that no more than `budget` of
    /// those kept are chance (Benjamini and Hochberg's rule); negative keeps none.
    static func cut(_ chances: [Double]) -> Double {
        let n = Double(chances.count)
        return chances.sorted().enumerated().last { $0.element <= budget * Double($0.offset + 1) / n }?.element ?? -1
    }
}
