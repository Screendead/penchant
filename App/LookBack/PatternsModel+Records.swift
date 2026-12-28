import Engine
import Foundation
import Store

/// Marked dates and calls, through `LookBackRecords`.
extension PatternsModel {
    func loadRecords() async {
        markers = await records.markers()
        calls = await records.calls()
    }

    /// False when the write was refused or not saved; the refusal's words are already showing.
    @discardableResult
    func mark(_ marker: DateMarker) async -> Bool {
        let landed = await records.save(marker)
        markers = await records.markers()
        return landed
    }

    @discardableResult
    func unmark(_ id: String) async -> Bool {
        let landed = await records.remove(markerID: id)
        markers = await records.markers()
        return landed
    }

    func guess(_ guess: CallGuess, week: DayKey) async -> Bool {
        let held = calls.first { $0.week == week.text } ?? WeekCalls(week: week, guesses: [])
        let landed = await records.save(held.setting(guess))
        // The journal's own list takes the write in a moment later.
        calls = await records.calls()
        if landed {
            let now = (calls.first { $0.week == week.text } ?? held).setting(guess)
            calls = ([now] + calls.filter { $0.week != week.text }).sorted { $0.week > $1.week }
        }
        return landed
    }
}
