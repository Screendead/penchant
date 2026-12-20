import Actions
import Foundation
import Store

/// Marked dates and calls in Firestore (`dateMarkers`, `calls`), read whole through the journal and written only by
/// `marker.add`, `marker.remove` and `callIt.guess`. The pages that call these offer their own Undo, so a write that
/// lands shows nothing here; one the checks refuse is run once more through `JournalModel.run`, which shows its words.
@MainActor final class JournalLookBackRecords: LookBackRecords {
    private weak var journal: JournalModel?

    init(journal: JournalModel) { self.journal = journal }

    func markers() async -> [DateMarker] {
        guard let journal else { return [] }
        return await journal.allRecords(.dateMarkers).compactMap(\.dateMarker).sorted { ($0.day, $0.id) > ($1.day, $1.id) }
    }

    func calls() async -> [WeekCalls] {
        guard let journal else { return [] }
        return await journal.allRecords(.calls).compactMap(\.weekCalls).sorted { $0.week > $1.week }
    }

    func save(_ marker: DateMarker) async {
        await quietly(MarkerAdd.self, .init(day: marker.day, name: marker.name, habitId: marker.habitID), id: marker.id)
    }

    func remove(markerID: String) async {
        await quietly(MarkerRemove.self, .init(markerId: markerID))
    }

    /// Each guess that differs from the week as stored, one action apiece.
    func save(_ week: WeekCalls) async {
        let held = await calls().first { $0.week == week.week }?.guesses ?? []
        for guess in week.guesses where !held.contains(guess) {
            let input = CallItGuess.Input(week: week.week, habitId: guess.habitID, low: Int64(guess.low), high: Int64(guess.high))
            await quietly(CallItGuess.self, input)
        }
    }

    private func quietly<A: Action>(_ action: A.Type, _ input: A.Input, id: String? = nil) async {
        guard let journal else { return }
        var ctx = journal.context(via: .sheet)
        if let id { ctx.newID = { id } }
        guard let receipt = try? await journal.runner.run(action, input, ctx: ctx, confirmed: true) else {
            await journal.run(action, input, id: id)
            return
        }
        switch receipt.outcome {
        case .applied: journal.refreshWhole(receipt.refs)
        case .refused: await journal.run(action, input, id: id)
        case .needsConfirm: break
        }
    }
}
