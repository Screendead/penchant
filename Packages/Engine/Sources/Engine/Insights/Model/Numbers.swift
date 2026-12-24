import Foundation

// The arithmetic the model stands on: least squares by Cholesky, Student's t and the normal's tails.

public enum Numbers {
    /// P(|T| >= |t|) for Student's t.
    public static func studentTwoSided(_ t: Double, _ df: Double) -> Double {
        guard t.isFinite else { return 0 }
        return incompleteBeta(df / 2, 0.5, df / (df + t * t))
    }

    /// P(Z > x) for a standard normal.
    public static func normalUpper(_ x: Double) -> Double { 0.5 * erfc(x / 2.0.squareRoot()) }

    public static func normalDensity(_ x: Double, sd: Double = 1) -> Double {
        exp(-0.5 * (x / sd) * (x / sd)) / (sd * 2.5066282746310002)
    }

    /// The z with P(Z > z) = p (Acklam's rational approximation, relative error about 1e-9).
    public static func normalQuantileUpper(_ p: Double) -> Double {
        guard p > 0 else { return 40 }
        guard p < 1 else { return -40 }
        let a = [-3.969683028665376e+01, 2.209460984245205e+02, -2.759285104469687e+02, 1.383577518672690e+02, -3.066479806614716e+01, 2.506628277459239e+00]
        let b = [-5.447609879822406e+01, 1.615858368580409e+02, -1.556989798598866e+02, 6.680131188771972e+01, -1.328068155288572e+01]
        let c = [-7.784894002430293e-03, -3.223964580411365e-01, -2.400758277161838e+00, -2.549732539343734e+00, 4.374664141464968e+00, 2.938163982698783e+00]
        let d = [7.784695709041462e-03, 3.224671290700398e-01, 2.445134137142996e+00, 3.754408661907416e+00]
        let q = 1 - p
        func tail(_ p: Double) -> Double {
            let s = (-2 * log(p)).squareRoot()
            return (((((c[0] * s + c[1]) * s + c[2]) * s + c[3]) * s + c[4]) * s + c[5]) / ((((d[0] * s + d[1]) * s + d[2]) * s + d[3]) * s + 1)
        }
        if p < 0.02425 { return -tail(p) }
        if q < 0.02425 { return tail(q) }
        let u = q - 0.5
        let r = u * u
        return (((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) * u
            / (((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1)
    }

    /// The t with P(T <= t) = q, by bisection on the tail.
    public static func studentQuantile(_ q: Double, _ df: Double) -> Double {
        var lo = 0.0, hi = 50.0
        let tail = 2 * (1 - q)
        for _ in 0..<60 {
            let mid = (lo + hi) / 2
            if studentTwoSided(mid, df) > tail { lo = mid } else { hi = mid }
        }
        return hi
    }

    /// A t statistic as the z with the same two-sided tail, keeping its sign.
    public static func zOfT(_ t: Double, _ df: Double) -> Double {
        let p = studentTwoSided(t, df)
        let z = normalQuantileUpper(p / 2)
        return t < 0 ? -z : z
    }

    // Regularised incomplete beta I_x(a, b) by Lentz's continued fraction.
    static func incompleteBeta(_ a: Double, _ b: Double, _ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        let gammas: Double = lgamma(a + b) - lgamma(a) - lgamma(b)
        let powers: Double = a * log(x) + b * log(1 - x)
        let front = exp(gammas + powers)
        if x < (a + 1) / (a + b + 2) { return front * betaFraction(a, b, x) / a }
        return 1 - front * betaFraction(b, a, 1 - x) / b
    }

    private static func betaFraction(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let tiny = 1e-300
        var c = 1.0
        var d = 1 - (a + b) * x / (a + 1)
        if abs(d) < tiny { d = tiny }
        d = 1 / d
        var h = d
        for m in 1...300 {
            let m = Double(m)
            var num = m * (b - m) * x / ((a + 2 * m - 1) * (a + 2 * m))
            d = 1 + num * d
            if abs(d) < tiny { d = tiny }
            c = 1 + num / c
            if abs(c) < tiny { c = tiny }
            d = 1 / d
            h *= d * c
            num = -(a + m) * (a + b + m) * x / ((a + 2 * m) * (a + 2 * m + 1))
            d = 1 + num * d
            if abs(d) < tiny { d = tiny }
            c = 1 + num / c
            if abs(c) < tiny { c = tiny }
            d = 1 / d
            let delta = d * c
            h *= delta
            if abs(delta - 1) < 1e-14 { break }
        }
        return h
    }

    /// The least-squares coefficients of `y` on a row-major table; nil when its columns are not independent.
    public static func leastSquares(rows: [Double], columns: Int, y: [Double]) -> [Double]? {
        LeastSquares(rows: rows, columns: columns, y: y)?.coefficients
    }

    public static func mean(_ v: [Double]) -> Double { v.isEmpty ? .nan : v.reduce(0, +) / Double(v.count) }

    public static func sd(_ v: [Double]) -> Double {
        guard v.count > 1 else { return 0 }
        let m = mean(v)
        return (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1)).squareRoot()
    }

    public static func correlation(_ x: [Double], _ y: [Double]) -> Double {
        let mx = mean(x), my = mean(y)
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for i in 0..<x.count {
            sxy += (x[i] - mx) * (y[i] - my)
            sxx += (x[i] - mx) * (x[i] - mx)
            syy += (y[i] - my) * (y[i] - my)
        }
        return sxy / (sxx * syy).squareRoot()
    }
}

/// Least squares of `y` on the columns of a row-major table, by Cholesky on the normal equations.
struct LeastSquares {
    let columns: Int
    let coefficients: [Double]
    /// The lower Cholesky factor of X'X, row-major.
    private let factor: [Double]
    let residualVariance: Double
    let degreesOfFreedom: Int

    /// Nil when the columns are not independent or too few rows remain.
    init?(rows x: [Double], columns p: Int, y: [Double]) {
        let n = y.count
        guard n > p + 1 else { return nil }
        var gram = [Double](repeating: 0, count: p * p)
        var xty = [Double](repeating: 0, count: p)
        x.withUnsafeBufferPointer { x in
            for r in 0..<n {
                let row = r * p
                for i in 0..<p {
                    let xi = x[row + i]
                    if xi == 0 { continue }
                    xty[i] += xi * y[r]
                    for j in 0...i { gram[i * p + j] += xi * x[row + j] }
                }
            }
        }
        // Cholesky in place, lower triangle.
        for i in 0..<p {
            for j in 0...i {
                var s = gram[i * p + j]
                for k in 0..<j { s -= gram[i * p + k] * gram[j * p + k] }
                if i == j {
                    guard s > 1e-10 * max(1, gram[i * p + i]) else { return nil }
                    gram[i * p + i] = s.squareRoot()
                } else {
                    gram[i * p + j] = s / gram[j * p + j]
                }
            }
        }
        var b = xty
        for i in 0..<p {
            var s = b[i]
            for k in 0..<i { s -= gram[i * p + k] * b[k] }
            b[i] = s / gram[i * p + i]
        }
        for i in stride(from: p - 1, through: 0, by: -1) {
            var s = b[i]
            for k in (i + 1)..<p { s -= gram[k * p + i] * b[k] }
            b[i] = s / gram[i * p + i]
        }
        var rss = 0.0
        x.withUnsafeBufferPointer { x in
            for r in 0..<n {
                var fit = 0.0
                for i in 0..<p { fit += x[r * p + i] * b[i] }
                rss += (y[r] - fit) * (y[r] - fit)
            }
        }
        columns = p
        coefficients = b
        factor = gram
        degreesOfFreedom = n - p
        residualVariance = rss / Double(n - p)
    }

    /// The last column's standard error: with it last, its diagonal of the inverse is one over its pivot squared.
    var lastStandardError: Double { (residualVariance).squareRoot() / factor[columns * columns - 1] }

    func residuals(rows x: [Double], y: [Double]) -> [Double] {
        (0..<y.count).map { r in
            var fit = 0.0
            for i in 0..<columns { fit += x[r * columns + i] * coefficients[i] }
            return y[r] - fit
        }
    }
}
