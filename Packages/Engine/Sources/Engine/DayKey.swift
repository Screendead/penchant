import Foundation

/// A local calendar day, stored as `yyyy-MM-dd`. Arithmetic moves by calendar day on the proleptic Gregorian
/// calendar, so it needs no time zone; only `DayModel` turns a day into an instant.
public struct DayKey: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Nil unless the date exists: 2026-02-30 is refused, not rolled into March.
    public init?(year: Int, month: Int, day: Int) {
        guard (0...9999).contains(year), (1...12).contains(month),
              (1...DayKey.daysIn(month: month, year: year)).contains(day) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Accepts only what `text` writes: four, two and two ASCII digits, and a date that exists.
    public init?(parsing text: String) {
        let u = Array(text.utf8)
        guard u.count == 10, u[4] == UInt8(ascii: "-"), u[7] == UInt8(ascii: "-") else { return nil }
        func number(_ range: Range<Int>) -> Int? {
            var n = 0
            for i in range {
                guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(u[i]) else { return nil }
                n = n * 10 + Int(u[i] - UInt8(ascii: "0"))
            }
            return n
        }
        guard let y = number(0..<4), let m = number(5..<7), let d = number(8..<10) else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public var text: String {
        func pad(_ n: Int, _ width: Int) -> String {
            let s = String(n)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        }
        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
    }

    public var description: String { text }

    public func adding(days: Int) -> DayKey {
        DayKey(dayNumber: dayNumber + days)
    }

    /// Calendar days from `self` to `other`; negative when `other` is earlier.
    public func days(to other: DayKey) -> Int {
        other.dayNumber - dayNumber
    }

    public static func < (a: DayKey, b: DayKey) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    // Days since 1970-01-01 (Hinnant's days_from_civil).
    var dayNumber: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    init(dayNumber: Int) {
        let z = dayNumber + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        year = yoe + era * 400 + (m <= 2 ? 1 : 0)
        month = m
        day = d
    }

    static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }
}

/// Turns instants into days and back in one time zone. Every surface builds days through this; nothing else does
/// calendar arithmetic. The zone is injected so tests and the frozen app's vectors can pin Europe/London.
public struct DayModel: Sendable {
    /// A use before this local hour ends the evening before: a 01:00 entry belongs to the previous day.
    public static let lateNightCutoffHour = 5

    public let timeZone: TimeZone
    private let calendar: Calendar

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
        // Gregorian whatever the person's calendar setting, so the year matches what the Flutter app writes.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    /// The local calendar day holding `instant`.
    public func day(containing instant: Date) -> DayKey {
        let c = calendar.dateComponents([.year, .month, .day], from: instant)
        return DayKey(year: c.year!, month: c.month!, day: c.day!)!
    }

    /// The day whose evening `instant` belongs to: its calendar day, or the day before when it falls before
    /// `lateNightCutoffHour` local time. Stored day keys never use this; only the engine's day model reads it.
    public func lateDay(of instant: Date) -> DayKey {
        let today = day(containing: instant)
        let hour = calendar.component(.hour, from: instant)
        return hour < Self.lateNightCutoffHour ? today.adding(days: -1) : today
    }

    /// The first instant of `day` in this zone: local midnight, or the zone's first instant that day where
    /// midnight does not exist.
    public func start(of day: DayKey) -> Date {
        let midday = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))!
        return calendar.startOfDay(for: midday)
    }

    /// The zone's offset from UTC at the start of `day`, in minutes.
    public func offsetMinutes(at day: DayKey) -> Int {
        timeZone.secondsFromGMT(for: start(of: day)) / 60
    }
}
