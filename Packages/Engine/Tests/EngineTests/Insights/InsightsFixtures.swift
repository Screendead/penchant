import Foundation
import Engine
import Store

// Shared by the insights tests: one zone, one day, one journal.

let insightsZone = DayModel(timeZone: TimeZone(identifier: "Europe/London")!)
let insightsToday = DayKey(year: 2026, month: 12, day: 20)!

func insightsWhen(_ day: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
    insightsZone.start(of: day).addingTimeInterval(Double(hour * 3600 + minute * 60))
}

/// Wine most evenings for `days` days to `insightsToday`, Fridays and Saturdays twice, tagged Stressed on Fridays.
func insightsJournal(days: Int = 120) -> JournalDays {
    var uses: [HabitUse] = []
    for n in 0..<days {
        let day = insightsToday.adding(days: -n)
        let weekend = day.weekdayIndex == 4 || day.weekdayIndex == 5
        uses.append(HabitUse(habitID: "wine", at: insightsWhen(day, 20), measure: 1, triggers: day.weekdayIndex == 4 ? ["feeling/stressed"] : []))
        if weekend { uses.append(HabitUse(habitID: "wine", at: insightsWhen(day, 21), measure: 1)) }
    }
    let created = insightsWhen(insightsToday.adding(days: -days), 9)
    return JournalDays(dayModel: insightsZone, habits: [HabitInfo(id: "wine", createdAt: created, archived: false)], uses: uses)
}

extension InsightsInput {
    func descriptions(_ habit: String) -> [Description] { descriptions().filter { $0.habitID == habit } }
}
