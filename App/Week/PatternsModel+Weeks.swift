import Engine
import Foundation
import Store

/// Which week's card is built, which were opened and which were skipped, kept in the sealed device file `weeks`.
extension PatternsModel {
    /// What this open builds: the latest finished week, once, however many launches come between.
    func buildWeek(_ journal: JournalModel) {
        var state = weekState(journal)
        let changed = state.open(at: journal.clock(), days: journal.days)
        if changed || state.lastBuilt != lastWeekBuilt || state.opened != weeksOpened || state.skipped != weeksSkipped {
            keep(state, journal)
        }
    }

    /// The week whose card waits on the strip.
    var weekWaiting: DayKey? { lastWeekBuilt.flatMap { weeksOpened.contains($0) ? nil : $0 } }

    func opened(week: DayKey, _ journal: JournalModel) {
        guard !weeksOpened.contains(week) else { return }
        var state = weekState(journal)
        state.opened.insert(week)
        keep(state, journal)
    }

    /// The week finished with no open before the next one did, so it has no grade.
    func skipped(week: DayKey) -> Bool { weeksSkipped.contains(week) }

    private static let weeksFile = "weeks"

    /// The file's state, else what this model holds: renders, and a source that keeps no files.
    private func weekState(_ journal: JournalModel) -> WeekState {
        journal.deviceFile(Self.weeksFile)?.read(WeekState.self)
            ?? WeekState(lastBuilt: lastWeekBuilt, opened: weeksOpened, skipped: weeksSkipped)
    }

    private func keep(_ state: WeekState, _ journal: JournalModel) {
        if let file = journal.deviceFile(Self.weeksFile) { file.write(state) }
        lastWeekBuilt = state.lastBuilt
        weeksOpened = state.opened
        weeksSkipped = state.skipped
    }
}
