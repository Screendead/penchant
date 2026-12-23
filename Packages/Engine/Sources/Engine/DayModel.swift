import Foundation
import Store
import Synchronization

/// Turns instants into days and back in one time zone. Every surface builds days through this; nothing else does
/// calendar arithmetic. The zone is injected so tests and the frozen app's vectors can pin Europe/London.
public struct DayModel: Sendable {
    /// A use before this local hour ends the evening before: a 01:00 entry belongs to the previous day.
    public static let lateNightCutoffHour = 5

    public let timeZone: TimeZone
    private let calendar: Calendar
    private let clock: ZoneClock

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
        clock = ZoneClock.of(timeZone)
        // Gregorian whatever the person's calendar setting, so the year matches what the Flutter app writes.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    private static let epoch = DayKey(year: 1970, month: 1, day: 1)!

    /// The local calendar day holding `instant`.
    public func day(containing instant: Date) -> DayKey {
        guard let local = clock.local(instant) else {
            let c = calendar.dateComponents([.year, .month, .day], from: instant)
            return DayKey(year: c.year!, month: c.month!, day: c.day!)!
        }
        return Self.epoch.adding(days: local.day)
    }

    /// The day whose evening `instant` belongs to: its calendar day, or the day before when it falls before
    /// `lateNightCutoffHour` local time. Stored day keys never use this; only the engine's day model reads it.
    public func lateDay(of instant: Date) -> DayKey {
        guard let local = clock.local(instant) else {
            let hour = calendar.component(.hour, from: instant)
            return day(containing: instant).adding(days: hour < Self.lateNightCutoffHour ? -1 : 0)
        }
        return Self.epoch.adding(days: local.day - (local.second < Self.lateNightCutoffHour * 3600 ? 1 : 0))
    }

    /// Local clock minutes since midnight of `instant`: hour × 60 + minute, so a day with a clock change still
    /// reads 01:30 as 90.
    public func clockMinutes(of instant: Date) -> Int {
        guard let local = clock.local(instant) else {
            let c = calendar.dateComponents([.hour, .minute], from: instant)
            return c.hour! * 60 + c.minute!
        }
        return local.second / 60
    }

    /// The first instant of `day` in this zone: local midnight, or the zone's first instant that day where
    /// midnight does not exist.
    public func start(of day: DayKey) -> Date {
        let midday = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))!
        return calendar.startOfDay(for: midday)
    }
}

/// A zone's offset from UTC, looked up by the week. `Calendar` takes over a microsecond to place one instant, and a
/// figure over years of entries places each of them several times.
private struct ZoneClock: Sendable {
    /// Weeks from the epoch to 2070; anything outside is left to the calendar.
    private static let weeks = 5218
    private static let week = 604_800

    private let zone: TimeZone
    /// The offset at the start of each week, and one more.
    private let offsets: [Int32]

    private static let made = Mutex<[TimeZone: ZoneClock]>([:])

    static func of(_ zone: TimeZone) -> ZoneClock {
        if let had = made.withLock({ $0[zone] }) { return had }
        let new = ZoneClock(zone)
        made.withLock { $0[zone] = new }
        return new
    }

    private init(_ zone: TimeZone) {
        self.zone = zone
        offsets = (0...Self.weeks).map {
            Int32(zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double($0 * Self.week))))
        }
    }

    /// Days since 1970-01-01 and seconds since midnight, both as the clock on the wall reads.
    func local(_ instant: Date) -> (day: Int, second: Int)? {
        let seconds = instant.timeIntervalSince1970.rounded(.down)
        guard seconds >= 0, seconds < Double(Self.weeks * Self.week) else { return nil }
        let at = Int(seconds), week = at / Self.week
        // The clocks change inside a week whose ends differ: that week asks the zone itself.
        let offset = offsets[week] == offsets[week + 1] ? Int(offsets[week]) : zone.secondsFromGMT(for: instant)
        let wall = at + offset
        let day = wall >= 0 ? wall / 86_400 : (wall - 86_399) / 86_400
        return (day, wall - day * 86_400)
    }
}
