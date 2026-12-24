import Foundation
import Store

/// A span against the habit's usual, in two numbers (`insights-and-models.md` 4b). No Dart oracle: the bands, the
/// 14-day history floor and the words are the plan's rules, pinned by this package's own tests.
public struct Comparison: Hashable, Sendable {
    public enum Band: Hashable, Sendable {
        case aboutUsual, bitAbove, bitBelow, wellAbove, wellBelow

        /// Nil about the usual.
        public var above: Bool? {
            switch self {
            case .aboutUsual: nil
            case .bitAbove, .wellAbove: true
            case .bitBelow, .wellBelow: false
            }
        }
    }

    /// The fewest days of history before the span for a usual to be shown.
    public static let minimumHistoryDays = 14

    /// The span's average a day.
    public let perDay: Double
    /// The usual a day: the four weeks before the span, as `JournalDays.usual(_:before:)` counts them. Nil when the
    /// history is too short, and then there is no band.
    public let usualPerDay: Double?
    public let band: Band?

    public init(perDay: Double, usualPerDay: Double?, band: Band?) {
        self.perDay = perDay
        self.usualPerDay = usualPerDay
        self.band = band
    }

    /// "1.8 a day. Usually 1.4.", or the span's number alone without a usual.
    public var line: String {
        guard let usualPerDay else { return "\(Self.number(perDay)) a day." }
        return "\(Self.number(perDay)) a day. Usually \(Self.number(usualPerDay))."
    }

    /// The short answer to "am I doing more than usual?", followed by the line.
    public var answer: String {
        let short: String? = switch band {
        case .aboutUsual: "About the same."
        case .bitAbove: "Yes, a bit."
        case .bitBelow: "No, a bit less."
        case .wellAbove: "Yes, quite a lot more."
        case .wellBelow: "No, a lot less."
        case nil: nil
        }
        return short.map { "\($0) \(line)" } ?? line
    }

    /// Within 15%, or within a small count, is about usual; 15% to 50% away a bit; more than 50% well. The small count
    /// is one a week for a habit that is rare in both, where half a one a day could hide it tripling, and grows to half a
    /// one a day by 2 a day.
    public static func band(perDay: Double, usual: Double) -> Band {
        let gap = abs(perDay - usual)
        let slack = min(0.5, max(1.0 / 7, max(perDay, usual) / 4))
        // A little over, so one a week more is one whatever the division left.
        if gap <= slack + 1e-9 || gap <= 0.15 * usual { return .aboutUsual }
        let above = perDay > usual
        if usual > 0, gap <= 0.5 * usual { return above ? .bitAbove : .bitBelow }
        return above ? .wellAbove : .wellBelow
    }

    /// One decimal place, without a trailing ".0".
    public static func number(_ x: Double) -> String {
        let tenths = (x * 10).rounded()
        return tenths.truncatingRemainder(dividingBy: 10) == 0
            ? String(Int(tenths / 10)) : String(format: "%.1f", tenths / 10)
    }
}

extension JournalDays {
    /// The habit's day: its creation day, or its first use if earlier.
    func startDay(of habit: String) -> DayKey? {
        let created = habits.first { $0.id == habit }.map { dayModel.day(containing: $0.createdAt) }
        switch (created, span(of: habit)?.lowerBound) {
        case let (c?, f?): return min(c, f)
        case let (c, f): return c ?? f
        }
    }

    /// The span's average a day against the usual of the four weeks before it.
    public func plainComparison(_ habit: String, span: ClosedRange<DayKey>) -> Comparison {
        let days = span.lowerBound.days(to: span.upperBound) + 1
        let perDay = total(habit, from: span.lowerBound, through: span.upperBound) / Double(days)
        guard let start = startDay(of: habit), start.days(to: span.lowerBound) >= Comparison.minimumHistoryDays,
              let weekly = usual(habit, before: span.lowerBound).value
        else { return Comparison(perDay: perDay, usualPerDay: nil, band: nil) }
        let usualPerDay = weekly / 7
        return Comparison(perDay: perDay, usualPerDay: usualPerDay,
                          band: Comparison.band(perDay: perDay, usual: usualPerDay))
    }
}
