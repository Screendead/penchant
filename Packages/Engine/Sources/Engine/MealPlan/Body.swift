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

/// The sex the Navy formula is fitted for; any other answer, or none, has no formula.
public enum NavySex: Sendable {
    case male, female

    /// The intake's `body.sex` answer, as the frozen app stores it.
    public static func of(_ intake: CoachState.Intake) -> NavySex? {
        let answer = intake.answers.first { $0.id == FoodAnswers.Intake.sex && !$0.answer.skipped }?.answer.choices?.first
        return switch answer {
        case FoodAnswers.Intake.male: .male
        case "Female": .female
        default: nil
        }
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

    /// `weightSeries`: a Health day is dropped when a weigh-in falls on it, since Penchant writes nothing to Health
    /// and the weigh-in stands for the day; Health points sit at 12:00 local. Oldest first.
    public static func series(_ weighIns: [WeighIn], healthDays: [(day: DayKey, kg: Double)], zone: TimeZone) -> [WeightPoint] {
        let days = DayModel(timeZone: zone)
        let weighed = Set(weighIns.map { days.day(containing: Date(timeIntervalSince1970: Double($0.atMs) / 1000)) })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let health: [WeightPoint] = healthDays.compactMap { h in
            guard !weighed.contains(h.day), let kg = boundedKg(h.kg),
                let noon = calendar.date(from: DateComponents(year: h.day.year, month: h.day.month, day: h.day.day, hour: 12))
            else { return nil }
            return WeightPoint(atMs: Int64((noon.timeIntervalSince1970 * 1000).rounded()), kg: kg, fromHealth: true)
        }
        return (weighIns.map { WeightPoint(atMs: $0.atMs, kg: $0.kg) } + health).sorted { $0.atMs < $1.atMs }
    }

    /// `boundedKg`: to two places, nil outside 20 to 400.
    static func boundedKg(_ kg: Double) -> Double? {
        guard kg.isFinite else { return nil }
        let v = (kg * 100).rounded() / 100
        return v >= 20 && v <= 400 ? v : nil
    }

    /// `navyBodyFat`: Hodgdon and Beckett's tape formulas in inches, shown as "estimated"; nil without the sites
    /// `sex` needs (men waist and neck, women waist, hips and neck), or outside 2 to 60.
    public static func bodyFat(_ weighIn: WeighIn, sex: NavySex, heightCm: Double) -> Double? {
        guard let waist = weighIn.waistCm, let neck = weighIn.neckCm, heightCm > 0 else { return nil }
        let h = heightCm / 2.54
        let pct: Double
        switch sex {
        case .male:
            let girth = (waist - neck) / 2.54
            guard girth > 0 else { return nil }
            pct = 86.010 * log10Dart(girth) - 70.041 * log10Dart(h) + 36.76
        case .female:
            guard let hips = weighIn.hipsCm else { return nil }
            let girth = (waist + hips - neck) / 2.54
            guard girth > 0 else { return nil }
            pct = 163.205 * log10Dart(girth) - 97.684 * log10Dart(h) - 78.387
        }
        return pct.isFinite && pct >= 2 && pct <= 60 ? pct : nil
    }

    /// Master divides by ln 10 rather than calling log10; the last bit can differ.
    private static func log10Dart(_ x: Double) -> Double { log(x) / M_LN10 }
}

/// "When you eat" (`eating_clock.dart` on master): no target window, no fasting words. Nothing is stored or sent.
public struct EatingClock: Equatable, Sendable {
    /// A meal before 05:00 belongs to the evening before. Master's page used 04:00: a named parity difference.
    public static let dayStartsAt = 300
    public static let usualDays = 28
    public static let minDays = 10
    public static let lateFrom = 22 * 60
    public static let minWeekendDays = 6
    public static let minWeekdays = 15
    static let minutesInDay = 1440.0
    static let resamples = 1000

    /// One eating day: its meals' minutes past its midnight, from `dayStartsAt` to the next day's, by time.
    public struct Day: Equatable, Sendable {
        public var day: DayKey
        public var minutes: [Int]
        public var counted: Bool { minutes.count >= 2 }
        public var first: Int { minutes.first ?? 0 }
        public var last: Int { minutes.last ?? 0 }
        public var weekend: Bool { day.weekdayIndex >= 5 }
        var middle: Double { Double(first + last) / 2 }
    }

    /// Minutes past midnight in [0, 1440), circular medians over the latest `usualDays` counted days.
    public struct Usual: Equatable, Sendable {
        public var first: Double
        public var last: Double
        public var window: Double
        /// The first meal's circular standard deviation, in minutes.
        public var moves: Double
    }

    /// A difference and the middle 90% of its resamples.
    public struct Spread: Equatable, Sendable {
        public var value: Double
        public var low: Double
        public var high: Double
        public var clear: Bool { low > 0 || high < 0 }
    }

    /// Every day from the first logged one to today, newest first; rows are labelled by real date.
    public var days: [Day]
    /// Nil under `minDays` counted days (two meals or more, today left out).
    public var usual: Usual?
    /// Weekend middles less weekday ones; nil under `minWeekendDays` or `minWeekdays`. The interval is a seeded
    /// bootstrap, so its last digits differ from master's, whose generator cannot be reproduced.
    public var weekend: Spread?
    public var weekendDays: Int
    public var weekdays: Int
    /// Of the nights in the `usualDays` before today with a meal logged, those with a meal at or after
    /// `lateFrom` (after midnight counts, up to 05:00).
    public var lateNights: Int
    public var nights: Int

    /// Counted days, today's included.
    public var countedDays: Int { days.filter(\.counted).count }
    /// The weekend's shift in whole minutes, only when its interval leaves zero out.
    public var weekendShift: Int? { weekend.flatMap { $0.clear ? Int($0.value.rounded()) : nil } }

    /// Today is left out of every figure: its window has not closed.
    public static func of(_ meals: [Meal], today: DayKey, zone: TimeZone) -> EatingClock {
        var byDay: [DayKey: [Int]] = [:]
        let model = DayModel(timeZone: zone)
        for meal in meals where !(meal.via == .tap && meal.items.isEmpty) {
            guard let c = clock(meal, model), c.day <= today else { continue }
            byDay[c.day, default: []].append(c.minute)
        }
        var days: [Day] = []
        if let earliest = byDay.keys.min() {
            for ago in 0...max(0, earliest.days(to: today)) {
                let day = today.adding(days: -ago)
                days.append(Day(day: day, minutes: (byDay[day] ?? []).sorted()))
            }
        }
        let counted = days.filter { $0.counted && $0.day != today }
        let ends = counted.filter(\.weekend)
        let weekdays = counted.filter { !$0.weekend }
        let enough = counted.count >= minDays
        var random = SplitMix(seed: 34)
        let weekend =
            enough && ends.count >= minWeekendDays && weekdays.count >= minWeekdays
            ? compare(ends, weekdays, middle, &random) : nil
        let recent = days.filter { $0.day < today && $0.day >= today.adding(days: -usualDays) && !$0.minutes.isEmpty }
        return EatingClock(
            days: days, usual: enough ? usualOf(Array(counted.prefix(usualDays))) : nil, weekend: weekend,
            weekendDays: ends.count, weekdays: weekdays.count, lateNights: recent.filter { $0.last >= lateFrom }.count,
            nights: recent.count)
    }

    /// `mealClock`: the meal's eating day and minutes past its midnight. A meal with no time written is placed by
    /// when it was logged.
    static func clock(_ meal: Meal, _ model: DayModel) -> (day: DayKey, minute: Int)? {
        let day: DayKey
        let minute: Int
        if let time = meal.time {
            guard let d = DayKey(parsing: meal.day), let h = Int(time.prefix(2)), let m = Int(time.suffix(2)) else { return nil }
            day = d
            minute = h * 60 + m
        } else {
            let at = Date(timeIntervalSince1970: Double(meal.atMs) / 1000)
            day = model.day(containing: at)
            minute = model.clockMinutes(of: at)
        }
        return minute < dayStartsAt ? (day.adding(days: -1), minute + 1440) : (day, minute)
    }

    static func usualOf(_ days: [Day]) -> Usual {
        let firsts = days.map { Double($0.first) }
        return Usual(
            first: circularMedian(firsts), last: circularMedian(days.map { Double($0.last) }),
            window: median(days.map { Double($0.last - $0.first) }), moves: circularSd(firsts))
    }

    static func middle(_ days: [Day]) -> Double { circularMean(days.map(\.middle)) ?? 0 }

    /// `f` of `a` less `f` of `b`, with the middle 90% of the same difference over days resampled within each
    /// group, unwrapped round the observed difference.
    static func compare(_ a: [Day], _ b: [Day], _ f: ([Day]) -> Double, _ random: inout SplitMix) -> Spread {
        func diff(_ x: [Day], _ y: [Day]) -> Double { wrapMinutes(f(x) - f(y)) }
        func resample(_ days: [Day]) -> [Day] { days.indices.map { _ in days[random.below(days.count)] } }
        let value = diff(a, b)
        let draws = (0..<resamples).map { _ in value + wrapMinutes(diff(resample(a), resample(b)) - value) }.sorted()
        return Spread(
            value: value, low: draws[Int((0.05 * Double(resamples)).rounded(.down))],
            high: draws[Int((0.95 * Double(resamples)).rounded(.up)) - 1])
    }

    /// Dart's `%`: never negative for a positive divisor.
    static func mod(_ a: Double, _ m: Double) -> Double {
        let r = a.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }

    /// `m` wrapped into (-720, 720].
    static func wrapMinutes(_ m: Double) -> Double {
        let r = mod(m, minutesInDay)
        return r > minutesInDay / 2 ? r - minutesInDay : r
    }

    private static func resultant(_ minutes: [Double]) -> (sin: Double, cos: Double) {
        var s = 0.0, c = 0.0
        for m in minutes {
            let angle = m / minutesInDay * 2 * Double.pi
            s += Foundation.sin(angle)
            c += Foundation.cos(angle)
        }
        let n = Double(minutes.count)
        return (s / n, c / n)
    }

    /// The circular mean of times of day, in [0, 1440); nil when they cancel out.
    static func circularMean(_ minutes: [Double]) -> Double? {
        let r = resultant(minutes)
        guard (r.sin * r.sin + r.cos * r.cos).squareRoot() >= 1e-9 else { return nil }
        return mod(atan2(r.sin, r.cos) / (2 * Double.pi) * minutesInDay, minutesInDay)
    }

    /// The circular standard deviation of times of day, in minutes.
    static func circularSd(_ minutes: [Double]) -> Double {
        let r = resultant(minutes)
        let length = min(max((r.sin * r.sin + r.cos * r.cos).squareRoot(), 1e-12), 1.0)
        return (-2 * log(length)).squareRoot() / (2 * Double.pi) * minutesInDay
    }

    static func median(_ xs: [Double]) -> Double {
        let s = xs.sorted()
        let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }

    /// The median of times of day measured round their circular mean, in [0, 1440).
    static func circularMedian(_ minutes: [Double]) -> Double {
        let centre = circularMean(minutes) ?? minutes[0]
        return mod(centre + median(minutes.map { wrapMinutes($0 - centre) }), minutesInDay)
    }
}

/// A fixed-seed generator, so the weekend line reads the same on every open of the same meals.
struct SplitMix {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}
