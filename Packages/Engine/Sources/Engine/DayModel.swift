import Foundation
import Store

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

    /// Local clock minutes since midnight of `instant`: hour × 60 + minute, so a day with a clock change still
    /// reads 01:30 as 90.
    public func clockMinutes(of instant: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: instant)
        return c.hour! * 60 + c.minute!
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
