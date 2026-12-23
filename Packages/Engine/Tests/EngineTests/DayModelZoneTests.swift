import Foundation
import Store
import Testing

@testable import Engine

/// The offset table against `Calendar`, in zones with a half-hour change, a change for Ramadan, a day that never was
/// and none at all; every hour through each zone's awkward years, and an odd instant every few days for a century.
@Test(arguments: [
    "Europe/London", "America/New_York", "Australia/Lord_Howe", "Africa/Casablanca", "Africa/Cairo", "Asia/Kathmandu",
    "Pacific/Apia", "America/Sao_Paulo", "UTC",
])
func aDayIsTheCalendarsOwn(_ zone: String) throws {
    let timeZone = try #require(TimeZone(identifier: zone))
    let model = DayModel(timeZone: timeZone)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    func check(_ t: Double) {
        let at = Date(timeIntervalSince1970: t)
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at)
        let day = DayKey(year: c.year!, month: c.month!, day: c.day!)!
        #expect(model.day(containing: at) == day, "\(zone) \(at)")
        #expect(model.clockMinutes(of: at) == c.hour! * 60 + c.minute!, "\(zone) \(at)")
        #expect(model.lateDay(of: at) == (c.hour! < 5 ? day.adding(days: -1) : day), "\(zone) \(at)")
    }
    for year in [1970, 2010, 2011, 2014, 2025, 2026] {
        let start = Double(DayKey(year: 1970, month: 1, day: 1)!.days(to: DayKey(year: year, month: 1, day: 1)!)) * 86_400
        for hour in 0..<8760 { check(start + Double(hour) * 3600 - 0.5) }
    }
    for n in 0..<12_000 { check(-100_000_000 + Double(n) * 291_113.37) }
}
