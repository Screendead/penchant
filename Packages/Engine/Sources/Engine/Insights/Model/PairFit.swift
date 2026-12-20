import Foundation
import Store

// One target's equation on its own days (`docs/design/mood/engine.md` 3.2; `stage-3.md` sections 2 and 3): the
// source's window beside what is held fixed, the standard error widened for neighbouring days that resemble each
// other, one score per pair across its windows.

struct WindowFit {
    let window: LagWindow
    /// Target standard deviations per source standard deviation.
    let beta: Double
    let se: Double
    let score: Double
    /// Day indices of the rows, with the source's window and the target once the held-fixed terms are taken out.
    let rows: [Int]
    let sourceLeft: [Double]
    let targetLeft: [Double]
    let source: [Double]
    let sourceSpread: Double
    let targetLeftSpread: Double
}

struct PairFit {
    let source: Int
    let target: Int
    let fits: [WindowFit]
    /// Signed, on the normal scale, from the one test across the windows.
    let score: Double
    let rowsSeen: Int
    let samePhase: Bool

    var best: WindowFit? { fits.max { abs($0.score) < abs($1.score) } }
}

struct Standardised {
    /// In the node's own standard deviations, drawn in at 3; `.nan` where the day has none.
    let values: [Double]
    /// Of the values as the person would read them.
    let spread: Double

    init(_ raw: [Double], amount: Bool) {
        let held = raw.filter(\.isFinite)
        spread = Algebra.spread(held)
        let turned = amount ? raw.map { $0.isFinite ? log(1 + max(0, $0)) : .nan } : raw
        let finite = turned.filter(\.isFinite)
        let mean = Algebra.mean(finite)
        let sd = Algebra.spread(finite)
        values = turned.map { $0.isFinite && sd > 0 ? min(3, max(-3, ($0 - mean) / sd)) : .nan }
    }
}

struct TargetFrame {
    static let fewestRows = 30
    /// Rows beyond the equation's terms.
    static let spareRows = 10
    static let widenOverDays = 7
    static let periodDays = 90
    /// The target's previous value is its last one within this many days: a session three times a week has no
    /// yesterday.
    static let previousWithinDays = 7

    let target: Int
    let y: [Double]
    let columns: Int
    let basics: Int
    /// Days by columns: the basics, then yesterday's value of every node (0, its mean, where yesterday has none);
    /// for the target, its previous value.
    let pool: [Double]
    let rows: [Int]
    let gram: [Double]
    let everyNode: Bool
    let ridge: Double
    let nodes: [Standardised]
    let habits: [Int]

    init(target: Int, nodes: [Standardised], habits: [Int], days: [DayKey], planChanges: [DayKey], everyNode: Bool) {
        let span = days.count
        let periods = max(1, span / Self.periodDays)
        let steps = planChanges.compactMap { change -> Int? in
            let i = days[0].days(to: change)
            return i > 0 && i < span ? i : nil
        }.sorted().suffix(3)
        let basics = 8 + (periods - 1) + steps.count
        let columns = basics + nodes.count
        var pool = [Double](repeating: 0, count: span * columns)
        let y = nodes[target].values
        var previous = [Double](repeating: .nan, count: span)
        var last: (day: Int, value: Double)?
        for d in 0..<span {
            if let last, d - last.day <= Self.previousWithinDays { previous[d] = last.value }
            if y[d].isFinite { last = (d, y[d]) }
        }
        for d in 0..<span {
            let at = d * columns
            pool[at] = 1
            let weekday = days[d].weekdayIndex
            if weekday > 0 { pool[at + weekday] = 1 }
            pool[at + 7] = span > 1 ? 2 * Double(d) / Double(span - 1) - 1 : 0
            let period = min(d / Self.periodDays, periods - 1)
            if period > 0 { pool[at + 7 + period] = 1 }
            for (n, step) in steps.enumerated() where d >= step { pool[at + 7 + periods + n] = 1 }
            guard d > 0 else { continue }
            for k in nodes.indices {
                let before = k == target ? previous[d] : nodes[k].values[d - 1]
                if before.isFinite { pool[at + basics + k] = before }
            }
        }
        let rows = (1..<max(1, span)).filter { y[$0].isFinite && previous[$0].isFinite }
        self.target = target
        self.y = y
        self.columns = columns
        self.basics = basics
        self.pool = pool
        self.rows = rows
        self.gram = Self.gram(pool, columns: columns, rows: rows)
        self.everyNode = everyNode
        self.nodes = nodes
        self.habits = habits
        self.ridge = everyNode ? Self.ridge(pool: pool, gram: gram, columns: columns, basics: basics, target: target, y: y, rows: rows) : 0
    }

    static func gram(_ pool: [Double], columns: Int, rows: [Int]) -> [Double] {
        var g = [Double](repeating: 0, count: columns * columns)
        pool.withUnsafeBufferPointer { p in
            g.withUnsafeMutableBufferPointer { out in
                for d in rows {
                    let at = d * columns
                    for a in 0..<columns {
                        let va = p[at + a]
                        if va == 0 { continue }
                        for b in 0...a { out[a * columns + b] += va * p[at + b] }
                    }
                }
                for a in 0..<columns { for b in 0..<a { out[b * columns + a] = out[a * columns + b] } }
            }
        }
        return g
    }

    /// The weight that shrinks yesterday's value of the other nodes, by empirical Bayes: the noise over the
    /// spread their own coefficients show beyond their errors. Nothing to show for them means shrink hard.
    static func ridge(pool: [Double], gram: [Double], columns: Int, basics: Int, target: Int, y: [Double], rows: [Int]) -> Double {
        let n = Double(rows.count)
        guard rows.count > columns + spareRows else { return n }
        var a = gram
        for c in 0..<columns { a[c * columns + c] += 1e-6 * n }
        guard Algebra.factor(&a, n: columns) else { return n }
        var zy = [Double](repeating: 0, count: columns)
        for d in rows { for c in 0..<columns { zy[c] += pool[d * columns + c] * y[d] } }
        var b = zy
        Algebra.solve(a, n: columns, &b)
        var rss = 0.0
        for d in rows {
            var fitted = 0.0
            for c in 0..<columns { fitted += pool[d * columns + c] * b[c] }
            rss += (y[d] - fitted) * (y[d] - fitted)
        }
        let noise = rss / (n - Double(columns))
        var shown = 0.0
        var count = 0.0
        for k in basics..<columns where k != basics + target {
            var unit = [Double](repeating: 0, count: columns)
            unit[k] = 1
            Algebra.solve(a, n: columns, &unit)
            shown += b[k] * b[k] - noise * unit[k]
            count += 1
        }
        guard count > 0, shown / count > noise / n else { return n }
        return noise / (shown / count)
    }

    static func window(_ s: [Double], _ w: LagWindow, at d: Int) -> Double {
        func mean(back: Int) -> Double {
            var sum = 0.0
            var count = 0.0
            for k in 1...back where d - k >= 0 && s[d - k].isFinite {
                sum += s[d - k]
                count += 1
            }
            return count == 0 ? .nan : sum / count
        }
        switch w {
        case .sameDay: return s[d]
        case .previousDay: return d >= 1 ? s[d - 1] : .nan
        case .threeDays: return mean(back: 3)
        case .week: return mean(back: 7)
        case .twoHours, .eightHours: return .nan
        }
    }

    /// What is held fixed beside `source`'s window. The source's own yesterday is held only for the same-day
    /// window: for the others it is the window, or inside it.
    func held(source: Int, window: LagWindow) -> [Int] {
        var out = Array(0..<basics)
        for k in nodes.indices {
            if k == source && window != .sameDay { continue }
            if everyNode || k == target || k == source || habits.contains(k) { out.append(basics + k) }
        }
        return out
    }

    func fit(source: Int, window: LagWindow) -> WindowFit? {
        let s = nodes[source].values
        let span = y.count
        var x = [Double](repeating: .nan, count: span)
        var kept: [Int] = []
        var dropped: [Int] = []
        for d in rows {
            let v = Self.window(s, window, at: d)
            x[d] = v
            if v.isFinite { kept.append(d) } else { dropped.append(d) }
        }
        let cols = held(source: source, window: window)
        let p = cols.count
        let n = kept.count
        guard n >= Self.fewestRows, n - p - 1 >= Self.spareRows else { return nil }
        let full: [Double]
        if dropped.count * 2 < n {
            var g = gram
            pool.withUnsafeBufferPointer { z in
                g.withUnsafeMutableBufferPointer { out in
                    for d in dropped {
                        let at = d * columns
                        for a in 0..<columns {
                            let va = z[at + a]
                            if va == 0 { continue }
                            for b in 0..<columns { out[a * columns + b] -= va * z[at + b] }
                        }
                    }
                }
            }
            full = g
        } else {
            full = Self.gram(pool, columns: columns, rows: kept)
        }
        var a = [Double](repeating: 0, count: p * p)
        for i in 0..<p {
            for j in 0..<p { a[i * p + j] = full[cols[i] * columns + cols[j]] }
            a[i * p + i] += 1e-6 * Double(n)
            if everyNode && cols[i] >= basics && cols[i] != basics + target { a[i * p + i] += ridge }
        }
        guard Algebra.factor(&a, n: p) else { return nil }
        var zx = [Double](repeating: 0, count: p)
        var zy = [Double](repeating: 0, count: p)
        pool.withUnsafeBufferPointer { z in
            cols.withUnsafeBufferPointer { c in
                zx.withUnsafeMutableBufferPointer { sx in
                    zy.withUnsafeMutableBufferPointer { sy in
                        for d in kept {
                            let at = d * columns
                            let xd = x[d]
                            let yd = y[d]
                            for i in 0..<p {
                                let v = z[at + c[i]]
                                if v == 0 { continue }
                                sx[i] += v * xd
                                sy[i] += v * yd
                            }
                        }
                    }
                }
            }
        }
        Algebra.solve(a, n: p, &zx)
        Algebra.solve(a, n: p, &zy)
        var left = [Double](repeating: 0, count: n)
        var targetLeft = [Double](repeating: 0, count: n)
        var source = [Double](repeating: 0, count: n)
        var top = 0.0
        var bottom = 0.0
        var leftSquares = 0.0
        pool.withUnsafeBufferPointer { z in
            cols.withUnsafeBufferPointer { c in
                zx.withUnsafeBufferPointer { bx in
                    zy.withUnsafeBufferPointer { by in
                        for (i, d) in kept.enumerated() {
                            let at = d * columns
                            var fx = 0.0
                            var fy = 0.0
                            for k in 0..<p {
                                let v = z[at + c[k]]
                                if v == 0 { continue }
                                fx += v * bx[k]
                                fy += v * by[k]
                            }
                            let l = x[d] - fx
                            let t = y[d] - fy
                            left[i] = l
                            targetLeft[i] = t
                            source[i] = x[d]
                            top += l * t
                            bottom += l * x[d]
                            leftSquares += l * l
                        }
                    }
                }
            }
        }
        guard bottom > 1e-9 * Double(n) else { return nil }
        let beta = top / bottom
        var byDay = [Double](repeating: 0, count: span)
        var errors = 0.0
        for (i, d) in kept.enumerated() {
            let e = targetLeft[i] - beta * left[i]
            errors += e * e
            byDay[d] = left[i] * e
        }
        let df = Double(n - p - 1)
        let plain = errors / df * leftSquares
        var widened = 0.0
        for d in 0..<span { widened += byDay[d] * byDay[d] }
        for lag in 1...Self.widenOverDays {
            var cross = 0.0
            for d in lag..<max(lag, span) { cross += byDay[d] * byDay[d - lag] }
            widened += 2 * (1 - Double(lag) / Double(Self.widenOverDays + 1)) * cross
        }
        let se = max(plain, widened).squareRoot() / bottom
        guard se > 0, se.isFinite else { return nil }
        return WindowFit(
            window: window, beta: beta, se: se, score: Algebra.score(t: beta / se, df: df), rows: kept, sourceLeft: left,
            targetLeft: targetLeft, source: source, sourceSpread: Algebra.spread(source),
            targetLeftSpread: Algebra.spread(targetLeft))
    }

    /// One test across the pair's windows: the strongest window's tail, paid for once per window tried.
    func pair(source: Int, windows: [LagWindow], samePhase: Bool) -> PairFit {
        var seen = 0
        let fits = windows.compactMap { w -> WindowFit? in
            let f = fit(source: source, window: w)
            seen = max(seen, f?.rows.count ?? 0)
            return f
        }
        var score = 0.0
        if let best = fits.max(by: { abs($0.score) < abs($1.score) }) {
            let single = Algebra.twoSidedP(z: best.score)
            let tried = Double(fits.count)
            let across = single < 1e-8 ? single * tried : 1 - pow(1 - single, tried)
            let size = across >= 1 ? 0 : (across > 0 ? -Algebra.normalQuantile(across / 2) : abs(best.score))
            score = best.score < 0 ? -size : size
        }
        return PairFit(source: source, target: target, fits: fits, score: score, rowsSeen: seen, samePhase: samePhase)
    }
}
