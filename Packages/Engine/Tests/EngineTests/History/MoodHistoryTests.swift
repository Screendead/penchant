import Foundation
import Testing
import Engine
import Store

// The calendar colours a day by its mean and never paints a day with no log as neutral. The summary sentence's
// owner checks `MoodSummary.make` here.

@Test func aMonthHoldsEachDayToTodayWithItsMeanOrNone() {
    let today = DayKey(year: 2026, month: 12, day: 3)!
    let first = DayKey(year: 2026, month: 12, day: 1)!
    func point(_ id: String, _ day: DayKey, _ p: Double) -> MoodPoint {
        MoodPoint(id: id, day: day, at: Date(timeIntervalSince1970: 0), pleasantness: p, energy: 0, family: "fear", name: "anxious")
    }
    let days = MoodCalendar.month(holding: today, [point("a", first, -0.5), point("b", first, 0.1)], today: today)
    #expect(days.map(\.day.day) == [1, 2, 3])
    #expect(days[0].pleasantness == -0.2 && days[0].logs == 2)
    #expect(days[1].pleasantness == nil && days[1].logs == 0)
}
