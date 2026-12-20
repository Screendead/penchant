import Foundation

// The link model's arithmetic (`docs/design/mood/engine.md` 3.3: no linear-algebra package, a Cholesky solve).
// Matrices are row-major and square.

package enum Algebra {
    /// Replaces symmetric `a` (n by n) with its lower Cholesky factor. False when `a` is not positive definite.
    static func factor(_ a: inout [Double], n: Int) -> Bool {
        a.withUnsafeMutableBufferPointer { m in
            for j in 0..<n {
                var d = m[j * n + j]
                for k in 0..<j { d -= m[j * n + k] * m[j * n + k] }
                guard d > 1e-10 else { return false }
                let root = d.squareRoot()
                m[j * n + j] = root
                for i in (j + 1)..<max(j + 1, n) {
                    var s = m[i * n + j]
                    for k in 0..<j { s -= m[i * n + k] * m[j * n + k] }
                    m[i * n + j] = s / root
                }
            }
            return true
        }
    }

    /// Solves `L Lᵀ x = b` in place for the factor `l` from `factor`.
    static func solve(_ l: [Double], n: Int, _ b: inout [Double]) {
        l.withUnsafeBufferPointer { m in
            b.withUnsafeMutableBufferPointer { x in
                for i in 0..<n {
                    var s = x[i]
                    for k in 0..<i { s -= m[i * n + k] * x[k] }
                    x[i] = s / m[i * n + i]
                }
                for i in stride(from: n - 1, through: 0, by: -1) {
                    var s = x[i]
                    for k in (i + 1)..<max(i + 1, n) { s -= m[k * n + i] * x[k] }
                    x[i] = s / m[i * n + i]
                }
            }
        }
    }

    static func normalCDF(_ x: Double) -> Double { 0.5 * erfc(-x / 2.0.squareRoot()) }

    static func normalDensity(_ x: Double, variance: Double) -> Double {
        exp(-x * x / (2 * variance)) / (2 * Double.pi * variance).squareRoot()
    }

    /// Acklam's rational approximation, relative error under 1.2e-9.
    static func normalQuantile(_ p: Double) -> Double {
        guard p > 0 else { return -Double.infinity }
        guard p < 1 else { return Double.infinity }
        let a = [-39.69683028665376, 220.9460984245205, -275.9285104469687, 138.3577518672690, -30.66479806614716, 2.506628277459239]
        let b = [-54.47609879822406, 161.5858368580409, -155.6989798598866, 66.80131188771972, -13.28068155288572]
        let c = [-0.007784894002430293, -0.3223964580411365, -2.400758277161838, -2.549732539343734, 4.374664141464968, 2.938163982698783]
        let d = [0.007784695709041462, 0.3224671290700398, 2.445134137142996, 3.754408661907416]
        if p < 0.02425 || p > 1 - 0.02425 {
            let q = (-2 * log(min(p, 1 - p))).squareRoot()
            let top = ((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]
            let bottom = (((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1
            return p < 0.5 ? top / bottom : -top / bottom
        }
        let q = p - 0.5
        let r = q * q
        let top = (((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) * q
        let bottom = ((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1
        return top / bottom
    }

    /// A t statistic as the normal score with the same tail (Wallace 1959), so every pair sits on one scale.
    package static func score(t: Double, df: Double) -> Double {
        guard df > 0, t.isFinite else { return 0 }
        let z = (df * log(1 + t * t / df)).squareRoot() * (8 * df + 1) / (8 * df + 3)
        return t < 0 ? -z : z
    }

    package static func twoSidedP(z: Double) -> Double { 2 * normalCDF(-abs(z)) }

    package static func mean(_ v: [Double]) -> Double { v.isEmpty ? 0 : v.reduce(0, +) / Double(v.count) }

    package static func spread(_ v: [Double]) -> Double {
        guard v.count > 1 else { return 0 }
        let m = mean(v)
        let ss = v.reduce(0) { $0 + ($1 - m) * ($1 - m) }
        return (ss / Double(v.count - 1)).squareRoot()
    }
}

extension SplitMix64 {
    /// In [0, 1). Every draw is built on `next()` alone, so a seed gives the same run on any toolchain.
    package mutating func unit() -> Double { Double(next() >> 11) * 0x1p-53 }

    package mutating func below(_ n: Int) -> Int { min(n - 1, Int(unit() * Double(n))) }

    package mutating func normal() -> Double {
        let a = unit()
        let b = unit()
        return (-2 * log(1 - a)).squareRoot() * cos(2 * Double.pi * b)
    }

    package mutating func poisson(_ rate: Double) -> Int {
        let limit = exp(-rate)
        var product = unit()
        var n = 0
        while product > limit {
            n += 1
            product *= unit()
        }
        return n
    }
}
