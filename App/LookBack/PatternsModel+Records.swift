import Engine
import Foundation
import Store

/// Marked dates and calls, through `LookBackRecords`.
extension PatternsModel {
    func loadRecords() async {
        markers = await records.markers()
        calls = await records.calls()
    }

    func mark(_ marker: DateMarker) async {
        await records.save(marker)
        markers = await records.markers()
    }

    func unmark(_ id: String) async {
        await records.remove(markerID: id)
        markers = await records.markers()
    }

    func guess(_ guess: CallGuess, week: DayKey) async {
        let held = calls.first { $0.week == week.text } ?? WeekCalls(week: week, guesses: [])
        await records.save(held.setting(guess))
        calls = await records.calls()
    }
}
