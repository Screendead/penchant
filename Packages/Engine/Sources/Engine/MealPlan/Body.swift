import Foundation
import Store

/// A weight on a day: a weigh-in, or Health's body mass (drawn hollow).
public struct WeightPoint: Equatable, Sendable {
    public var atMs: Int64
    public var kg: Double
    public var fromHealth: Bool

    public init(atMs: Int64, kg: Double, fromHealth: Bool = false) {
        self.atMs = atMs
        self.kg = kg
        self.fromHealth = fromHealth
    }
}

public enum WeightTrend {
    /// `weightTrend` on master: each point pulls the trend towards it by the share a week's halving gives the
    /// minutes since the point before. `series` oldest first; one value out per point.
    public static func trend(_ series: [WeightPoint]) -> [Double] {
        let tau = 10080 / log(2.0)
        var out: [Double] = []
        for (i, p) in series.enumerated() {
            guard i > 0, let prev = out.last else {
                out.append(p.kg)
                continue
            }
            let minutes = Double(max(0, (p.atMs - series[i - 1].atMs) / 60_000))
            out.append(prev + (1 - exp(-minutes / tau)) * (p.kg - prev))
        }
        return out
    }

    /// `weightSeries`: a Health day is dropped when a weigh-in falls on it; Health points sit at 12:00 local.
    public static func series(_ weighIns: [WeighIn], healthDays: [(day: DayKey, kg: Double)], zone: TimeZone) -> [WeightPoint] {
        weighIns.sorted { $0.atMs < $1.atMs }.map { WeightPoint(atMs: $0.atMs, kg: $0.kg) }
    }

    /// `navyBodyFat`: the tape estimate, shown as "estimated"; nil without sex, height and the sites it needs, or
    /// outside 2 to 60.
    public static func bodyFat(_ weighIn: WeighIn, male: Bool, heightCm: Double) -> Double? { nil }
}

/// "When you eat" (`eating_clock.dart` on master): no target window, no fasting words. Nothing is stored or sent.
public struct EatingClock: Equatable, Sendable {
    /// A meal before 05:00 belongs to the evening before. Master's page used 04:00: a named parity difference.
    public static let dayStartsAt = 300
    public static let usualDays = 28
    public static let minDays = 10
    public static let lateFrom = 22 * 60

    public struct Usual: Equatable, Sendable {
        /// Minutes after midnight, circular medians over the counted days.
        public var first: Int
        public var last: Int
        public var windowMinutes: Int
    }

    /// Nil under `minDays` days with two meals or more.
    public var usual: Usual?
    /// The weekend's middle less the weekday's, in minutes; nil unless its 90% interval excludes zero. The interval
    /// is a bootstrap, so its last digits differ from master's, whose generator cannot be reproduced.
    public var weekendShift: Int?
    /// "You ate after 22:00 on 4 of the last 28 nights".
    public var lateNights: Int
    public var nights: Int
    /// The counted days, newest first, each with its first and last meal's minute; rows are labelled by real date.
    public var days: [(day: DayKey, first: Int, last: Int)]

    public static func == (a: EatingClock, b: EatingClock) -> Bool {
        a.usual == b.usual && a.weekendShift == b.weekendShift && a.lateNights == b.lateNights && a.nights == b.nights
            && a.days.map(\.day) == b.days.map(\.day)
    }

    public static func of(_ meals: [Meal], today: DayKey, zone: TimeZone) -> EatingClock {
        EatingClock(usual: nil, weekendShift: nil, lateNights: 0, nights: 0, days: [])
    }
}
