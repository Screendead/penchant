import Foundation

// Adaptive shrinkage over the pair-level scores (Stephens 2017; `docs/design/mood/engine.md` 3.2): a prior on a
// pair's true score of a point at nothing and normals of several widths, its weights fitted to this person's
// scores, gives each pair the chance the model has its sign wrong.

enum Shrinkage {
    static let widths: [Double] = [1, 2, 3, 4, 6, 9]
    /// Stephens' penalty towards nothing: the fit must earn every link.
    static let nullWeight = 10.0

    static func falseSignRates(_ scores: [Double]) -> [Double] {
        guard !scores.isEmpty else { return [] }
        let variances = [1.0] + widths.map { 1 + $0 * $0 }
        let k = variances.count
        let like = scores.map { z in variances.map { Algebra.normalDensity(z, variance: $0) } }
        var weights = [Double](repeating: 1 / Double(k), count: k)
        for _ in 0..<500 {
            var held = [Double](repeating: 0, count: k)
            for row in like {
                var total = 0.0
                for c in 0..<k { total += weights[c] * row[c] }
                guard total > 0 else { continue }
                for c in 0..<k { held[c] += weights[c] * row[c] / total }
            }
            held[0] += nullWeight - 1
            let all = held.reduce(0, +)
            let next = held.map { $0 / all }
            let moved = zip(next, weights).map { abs($0 - $1) }.max() ?? 0
            weights = next
            if moved < 1e-9 { break }
        }
        return scores.indices.map { i in
            let z = scores[i]
            var total = 0.0
            for c in 0..<k { total += weights[c] * like[i][c] }
            guard total > 0 else { return 1 }
            var above = 0.0
            var below = 0.0
            for c in 1..<k {
                let part = weights[c] * like[i][c] / total
                let shrink = widths[c - 1] * widths[c - 1] / variances[c]
                let up = Algebra.normalCDF(z * shrink / shrink.squareRoot())
                above += part * up
                below += part * (1 - up)
            }
            return 1 - max(above, below)
        }
    }
}
