import Foundation
import Store

/// "What's still in you": how much caffeine or alcohol is left over the 24 hours around now. Written from the
/// frozen app's arithmetic (`lib/body_load/body_load.dart`) and checked exactly against
/// `fixtures/known-answers/33-body-load.json`. Nothing here is advice and nothing leaves the device.
public enum BodyLoad {
    public enum Substance: String, CaseIterable, Sendable {
        /// Milligrams.
        case caffeine
        /// Grams.
        case alcohol

        public var unit: String { self == .caffeine ? "mg" : "g" }

        /// Half the smallest figure the readout prints: below it the amount reads as gone.
        public var clearBelow: Double { self == .caffeine ? 2.5 : 0.5 }

        func holds(_ unit: StrengthUnit) -> Bool { (unit == .mg) == (self == .caffeine) }
    }

    /// One amount taken at one time: an entry's own strength, else its habit's.
    public struct Dose: Hashable, Sendable {
        public let at: Date
        public let amount: Double
        /// A pretend dose from "What if": drawn dashed, never saved.
        public let pretend: Bool

        public init(at: Date, amount: Double, pretend: Bool = false) {
            self.at = at
            self.amount = amount
            self.pretend = pretend
        }
    }

    /// The amount left at one instant for the fast, middle and slow clearer.
    public struct Point: Hashable, Sendable {
        public let at: Date
        public let low: Double
        public let middle: Double
        public let high: Double

        public init(at: Date, low: Double, middle: Double, high: Double) {
            self.at = at
            self.low = low
            self.middle = middle
            self.high = high
        }
    }

    public struct Band: Hashable, Sendable {
        public let substance: Substance
        /// From 12 hours before `now` to 12 after, one point every `stepMinutes`.
        public let points: [Point]
        public let atBedtime: Point?
        /// Entries of this substance's habits with no strength to count, named in the sentence.
        public let uncounted: Int
        /// "At 23:00 about 60 mg of caffeine is still in you (range 40 to 90)".
        public let sentence: String

        public init(substance: Substance, points: [Point], atBedtime: Point?, uncounted: Int, sentence: String) {
            self.substance = substance
            self.points = points
            self.atBedtime = atBedtime
            self.uncounted = uncounted
            self.sentence = sentence
        }
    }

    public static let stepMinutes = 15

    /// The doses `uses` give for `substance`, from each use's own strength else its habit's; `uncounted` is how many
    /// had neither.
    public static func doses(
        _ substance: Substance, uses: [HabitUse], habits: [FigureHabit]
    ) -> (doses: [Dose], uncounted: Int) {
        var strengths: [String: FigureStrength] = [:]
        for habit in habits {
            if let s = habit.strength, substance.holds(s.unit) { strengths[habit.id] = s }
        }
        var doses: [Dose] = []
        var uncounted = 0
        for use in uses {
            guard let strength = strengths[use.habitID] else { continue }
            if let amount = dose(strength, use) {
                doses.append(Dose(at: use.at, amount: amount))
            } else if use.measure > 0 {
                uncounted += 1
            }
        }
        return (doses, uncounted)
    }

    /// Dart's `doseOf`: mg of caffeine, or grams of alcohol whatever unit the habit counts in.
    public static func dose(_ strength: FigureStrength, _ use: HabitUse) -> Double? {
        let measure = use.measure
        guard measure > 0 else { return nil }
        if strength.unit == .mg {
            guard let mg = use.caffeineMg ?? strength.caffeineMg else { return nil }
            return mg * measure
        }
        if let abv = use.abv ?? strength.abv, let ml = strength.servingMl {
            return abv * ml / 1000 * FigureStrength.gramsPerUkUnit * measure
        }
        guard let grams = strength.drinkGrams else { return nil }
        return grams * measure
    }

    /// Caffeine by the Bateman function (absorption 4 an hour; half-lives 3, 5 and 7 hours); alcohol as one pool
    /// absorbed over 40 minutes and cleared at 10, 8 and 6 g an hour.
    public static func band(
        _ substance: Substance, doses: [Dose], uncounted: Int = 0, now: Date, bedtime: Date?,
        locale: Locale = Locale(identifier: "en_GB"), timeZone: TimeZone
    ) -> Band {
        let start = now.addingTimeInterval(-12 * 3600)
        let times = stride(from: 0, through: 24 * 60, by: stepMinutes).map { start.addingTimeInterval(Double($0) * 60) }
        let curve = Curve(substance, doses: doses, through: now.addingTimeInterval(24 * 3600))
        let points = times.map { curve?.point(at: $0) ?? Point(at: $0, low: 0, middle: 0, high: 0) }
        let atBed = bedtime.flatMap { bed in curve.map { $0.point(at: bed) } }
        let sentence = Words(substance: substance, locale: locale, timeZone: timeZone).sentence(
            curve: curve, now: now, points: points, bedtime: bedtime, atBedtime: atBed, uncounted: uncounted)
        return Band(substance: substance, points: points, atBedtime: atBed, uncounted: uncounted, sentence: sentence)
    }

    /// The figure the strip's bedtime line reads (`ModelOutputs.bodyLoadAtBedtime`).
    public static func atBedtime(_ substance: Substance, doses: [Dose], bedtime: Date) -> Point? {
        Curve(substance, doses: doses, through: bedtime)?.point(at: bedtime)
    }

    /// The first minute after `after` at which the middle clearer is clear, if that is within a day of it.
    public static func clearAfter(_ substance: Substance, doses: [Dose], after: Date) -> Date? {
        Curve(substance, doses: doses, through: after.addingTimeInterval(24 * 3600))?.clearAfter(after)
    }

    /// The next `minute` after midnight that is later than `now`: tonight's, else tomorrow's.
    public static func nextBedtime(after now: Date, minute: Int, timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let day = calendar.dateComponents([.year, .month, .day], from: now)
        func at(_ offset: Int) -> Date {
            calendar.date(
                from: DateComponents(
                    year: day.year, month: day.month, day: (day.day ?? 1) + offset, hour: minute / 60,
                    minute: minute % 60))!
        }
        let tonight = at(0)
        return tonight > now ? tonight : at(1)
    }

    /// The readout's rounding: the nearest 10 mg, or 5 below 50; whole grams, at least 1.
    public static func amount(_ substance: Substance, _ value: Double, locale: Locale = Locale(identifier: "en_GB"))
        -> String
    {
        "\(number(substance, value, locale: locale)) \(substance.unit)"
    }

    static func number(_ substance: Substance, _ value: Double, locale: Locale) -> String {
        let n: Int
        switch substance {
        case .caffeine: n = value < 50 ? Int((value / 5).rounded()) * 5 : Int((value / 10).rounded()) * 10
        case .alcohol: n = max(1, Int(value.rounded()))
        }
        return n.formatted(.number.locale(locale))
    }
}

// MARK: - The curves

private let ln2 = 0.6931471805599453
private let caffeineAbsorbPerHour = 4.0
private let alcoholAbsorbMinutes = 40

/// Dart's `Duration.inSeconds` and `inMinutes`: whole units of a microsecond difference, truncated toward zero.
private func micros(_ t: Date, _ since: Date) -> Int { Int((t.timeIntervalSince(since) * 1_000_000).rounded()) }
private func seconds(_ t: Date, _ since: Date) -> Int { micros(t, since) / 1_000_000 }
private func minutes(_ t: Date, _ since: Date) -> Int { micros(t, since) / 60_000_000 }

private func caffeineLeft(_ mg: Double, _ hours: Double, _ halfLife: Double) -> Double {
    if hours <= 0 { return 0 }
    let ka = caffeineAbsorbPerHour
    let ke = ln2 / halfLife
    return mg * ka / (ka - ke) * (exp(-ke * hours) - exp(-ka * hours))
}

/// One substance's load a minute apiece from its earliest dose, for each clearer. Before that minute nothing is in
/// the body; a page and the strip share this grid, so both give the same figure for one instant.
private struct Curve {
    let substance: BodyLoad.Substance
    let doses: [BodyLoad.Dose]
    let from: Date
    let fast: [Double]
    let middle: [Double]
    let slow: [Double]

    init?(_ substance: BodyLoad.Substance, doses: [BodyLoad.Dose], through end: Date) {
        guard let from = doses.map(\.at).min() else { return nil }
        self.substance = substance
        self.doses = doses
        self.from = from
        let count = max(1, minutes(end, from) + 1)
        let rates: (Double, Double, Double) = substance == .caffeine ? (3, 5, 7) : (10, 8, 6)
        func run(_ rate: Double) -> [Double] {
            substance == .caffeine
                ? Self.caffeine(doses, rate, from, count) : Self.alcohol(doses, rate, from, count)
        }
        fast = run(rates.0)
        middle = run(rates.1)
        slow = run(rates.2)
    }

    static func caffeine(_ doses: [BodyLoad.Dose], _ halfLife: Double, _ from: Date, _ count: Int) -> [Double] {
        (0..<count).map { i in
            let t = from.addingTimeInterval(Double(i) * 60)
            return doses.reduce(0.0) { sum, d in sum + caffeineLeft(d.amount, Double(seconds(t, d.at)) / 3600, halfLife) }
        }
    }

    /// One pool: absorption fills it and the liver takes a fixed rate from it, so two drinks clear no faster than one.
    static func alcohol(_ doses: [BodyLoad.Dose], _ gramsPerHour: Double, _ from: Date, _ count: Int) -> [Double] {
        let first = min(doses.map(\.at).min() ?? from, from)
        let lead = minutes(from, first)
        let perMinute = gramsPerHour / 60
        var body = 0.0
        var out: [Double] = []
        out.reserveCapacity(count)
        for i in 0..<(lead + count) {
            let t = first.addingTimeInterval(Double(i) * 60)
            for d in doses {
                let since = Int((Double(seconds(t, d.at)) / 60).rounded(.down))
                if since >= 0, since < alcoholAbsorbMinutes { body += d.amount / Double(alcoholAbsorbMinutes) }
            }
            body = max(0, body - perMinute)
            if i >= lead { out.append(body) }
        }
        return out
    }

    private func index(_ t: Date) -> Int { min(max(minutes(t, from), 0), middle.count - 1) }

    /// What is still to be absorbed at `t`.
    func pending(_ t: Date) -> Double {
        doses.reduce(0.0) { sum, d in
            let hours = Double(seconds(t, d.at)) / 3600
            if hours < 0 { return sum }
            switch substance {
            case .caffeine: return sum + d.amount * exp(-caffeineAbsorbPerHour * hours)
            case .alcohol:
                // The series absorbs a drink's first minute at once.
                return sum + d.amount * max(0, 1 - Double(Int((hours * 60).rounded(.down)) + 1) / Double(alcoholAbsorbMinutes))
            }
        }
    }

    /// Alcohol still to clear counts the drink not yet absorbed; caffeine "in you" is what has reached the body.
    func point(at t: Date) -> BodyLoad.Point {
        if t < from { return BodyLoad.Point(at: t, low: 0, middle: 0, high: 0) }
        let i = index(t)
        let extra = substance == .alcohol ? pending(t) : 0
        return BodyLoad.Point(at: t, low: fast[i] + extra, middle: middle[i] + extra, high: slow[i] + extra)
    }

    func clearAfter(_ after: Date) -> Date? {
        if after < from { return nil }
        let gone = substance.clearBelow
        for i in index(after)..<middle.count {
            let t = from.addingTimeInterval(Double(i) * 60)
            if middle[i] < gone, pending(t) < gone { return t }
        }
        return nil
    }
}

// MARK: - The sentence

private struct Words {
    let substance: BodyLoad.Substance
    let locale: Locale
    let timeZone: TimeZone

    private var name: String { substance == .caffeine ? "caffeine" : "alcohol" }

    private func time(_ t: Date) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = timeZone
        f.setLocalizedDateFormatFromTemplate("jmm")
        return f.string(from: t)
    }

    /// To the nearest 10 minutes, as the frozen readout gave a clear time.
    private func roundedTo10(_ t: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.minute, .second, .nanosecond], from: t)
        let over = (parts.minute ?? 0) % 10
        let floor = t.addingTimeInterval(
            -Double(over * 60 + (parts.second ?? 0)) - Double(parts.nanosecond ?? 0) / 1_000_000_000)
        return over >= 5 ? floor.addingTimeInterval(600) : floor
    }

    private func range(_ p: BodyLoad.Point) -> String {
        let low = BodyLoad.number(substance, p.low, locale: locale)
        let high = BodyLoad.number(substance, p.high, locale: locale)
        return low == high ? "" : " (range \(low) to \(high))"
    }

    func sentence(
        curve: Curve?, now: Date, points: [BodyLoad.Point], bedtime: Date?, atBedtime: BodyLoad.Point?,
        uncounted: Int
    ) -> String {
        let gone = substance.clearBelow
        let main: String
        let atNow = curve?.point(at: now)
        if let bedtime, let p = atBedtime, p.middle >= gone {
            main = "At \(time(bedtime)) about \(BodyLoad.amount(substance, p.middle, locale: locale)) of \(name) is still in you\(range(p))."
        } else if let p = atNow, p.middle >= gone {
            let amount = "About \(BodyLoad.amount(substance, p.middle, locale: locale)) of \(name) is in you now"
            if let clear = curve?.clearAfter(now) {
                main = "\(amount), clear by about \(time(roundedTo10(clear)))."
            } else {
                main = "\(amount)\(range(p))."
            }
        } else if let peak = points.filter({ $0.at > now }).max(by: { $0.middle < $1.middle }), peak.middle >= gone {
            let amount = "Up to about \(BodyLoad.amount(substance, peak.middle, locale: locale)) of \(name) at \(time(peak.at))"
            if let clear = curve?.clearAfter(peak.at) {
                main = "\(amount), clear by about \(time(roundedTo10(clear)))."
            } else {
                main = "\(amount)."
            }
        } else {
            main = "No \(name) is still in you."
        }
        guard uncounted > 0 else { return main }
        let entries = uncounted == 1 ? "1 entry has" : "\(uncounted.formatted(.number.locale(locale))) entries have"
        return "\(main) \(entries) no strength and \(uncounted == 1 ? "isn't" : "aren't") counted."
    }
}
