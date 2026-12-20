import Engine
import Foundation
import Store

/// The kept report: what the engine reads and when it runs.
extension PatternsModel {
    func input(_ journal: JournalModel) -> InsightsInput {
        let days = JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)),
            uses: journal.entries.map(HabitUse.init(entry:)))
        return InsightsInput(today: journal.today, journal: days, markers: markers, previous: report)
    }

    /// Reads the records and runs the engine off the main actor.
    func refresh(_ journal: JournalModel) async {
        await loadRecords()
        loadLetters(journal)
        let input = input(journal)
        report = await Task.detached(priority: .utility) { InsightsEngine.report(input) }.value
        buildWeek(journal)
    }
}
