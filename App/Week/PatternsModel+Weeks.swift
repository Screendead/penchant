import Engine
import Foundation
import Store

/// Which week's card is built and which were opened.
extension PatternsModel {
    /// What this open builds: the latest finished week, once.
    func buildWeek(_ journal: JournalModel) {
        let open = WeekWindow.open(at: journal.clock(), days: journal.days, lastBuilt: lastWeekBuilt)
        if let week = open.build { lastWeekBuilt = week }
    }

    /// The week whose card waits on the strip.
    var weekWaiting: DayKey? { lastWeekBuilt.flatMap { weeksOpened.contains($0) ? nil : $0 } }

    func opened(week: DayKey) { weeksOpened.insert(week) }
}
