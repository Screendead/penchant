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

private let utc = TimeZone(identifier: "UTC")!
private let summaryToday = DayKey(year: 2026, month: 12, day: 20)!

private func log(_ name: String, daysBack: Int, hour: Int, about: [String] = [], id: String = UUID().uuidString) -> MoodPoint {
    let day = summaryToday.adding(days: -daysBack)
    let at = DayModel(timeZone: utc).start(of: day).addingTimeInterval(Double(hour) * 3600)
    return MoodPoint(id: id, day: day, at: at, pleasantness: -0.5, energy: 0.5, family: "fear", name: name, about: about)
}

@Test func theSummaryNamesTheCommonestFeelingWithItsSubjectAndTime() {
    let points = [
        log("anxious", daysBack: 0, hour: 20, about: ["work"]), log("anxious", daysBack: 3, hour: 21, about: ["work", "sleep"]),
        log("anxious", daysBack: 5, hour: 19, about: ["work"]), log("anxious", daysBack: 13, hour: 9),
        log("content", daysBack: 1, hour: 8), log("content", daysBack: 2, hour: 8),
        log("anxious", daysBack: 14, hour: 20, about: ["people"]),
    ]
    let summary = MoodSummary.make(points, today: summaryToday, dayModel: DayModel(timeZone: utc))
    #expect(summary?.sentence == "Last 2 weeks: anxious 4 times, mostly about work, mostly evenings")
}

@Test func theSummarySaysMostlyOnlyPastHalfAndNeverOfOneLog() {
    let model = DayModel(timeZone: utc)
    let even = [log("sad", daysBack: 0, hour: 9, about: ["work"]), log("sad", daysBack: 1, hour: 15, about: ["people"])]
    #expect(MoodSummary.make(even, today: summaryToday, dayModel: model)?.sentence == "Last 2 weeks: sad 2 times")
    let one = [log("calm", daysBack: 2, hour: 23, about: ["work"])]
    #expect(MoodSummary.make(one, today: summaryToday, dayModel: model)?.sentence == "Last 2 weeks: calm once")
    #expect(MoodSummary.make([log("calm", daysBack: 14, hour: 9)], today: summaryToday, dayModel: model) == nil)
}

@Test func aTieGoesToTheFeelingLoggedLast() {
    let points = [log("sad", daysBack: 4, hour: 2), log("sad", daysBack: 3, hour: 1), log("tired", daysBack: 2, hour: 23), log("tired", daysBack: 6, hour: 23)]
    let summary = MoodSummary.make(points, today: summaryToday, dayModel: DayModel(timeZone: utc))
    #expect(summary?.name == "tired" && summary?.partOfDay == "nights")
}
