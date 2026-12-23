import Engine
import Foundation

// The engines the harness is proved on: one that shows every plain correlation at p under 0.05 the same day or a day
// apart (nothing held fixed, no false-discovery step), the reference recovery is measured against, and one that
// shows nothing.

public let nothingEngine = TruthEngine(name: "Shows nothing") { _ in [] }

public let everythingEngine = TruthEngine(name: "Every correlation") { person in
    let table = observedDays(person.input, days: person.days)
    let nodes = table.keys.sorted()
    var out: [Finding] = []
    func correlate(_ a: [Int: Double], _ b: [Int: Double], _ lag: Int) -> (r: Double, p: Double)? {
        var xs: [Double] = [], ys: [Double] = []
        for (day, y) in b {
            guard let x = a[day - lag] else { continue }
            xs.append(x)
            ys.append(y)
        }
        guard xs.count >= 10 else { return nil }
        let r = Numbers.correlation(xs, ys)
        guard !r.isNaN, abs(r) < 1 else { return nil }
        let df = Double(xs.count - 2)
        return (r, Numbers.studentTwoSided(r * (df / (1 - r * r)).squareRoot(), df))
    }
    for i in 0..<nodes.count {
        for j in 0..<nodes.count where i != j {
            if i < j, let same = correlate(table[nodes[i]]!, table[nodes[j]]!, 0), same.p < 0.05 {
                out.append(Finding(source: nodes[i], target: nodes[j], sign: same.r < 0 ? -1 : 1, lag: .sameDay, directed: false))
            }
            if let next = correlate(table[nodes[i]]!, table[nodes[j]]!, 1), next.p < 0.05 {
                out.append(Finding(source: nodes[i], target: nodes[j], sign: next.r < 0 ? -1 : 1, lag: .previousDay))
            }
        }
    }
    return out
}
