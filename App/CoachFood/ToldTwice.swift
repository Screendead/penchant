import Actions
import CoachPhone
import Foundation
import Store

/// The same thing told twice (`docs/fitness/one-event.md`, `event_desk.dart` and `finishing.dart` on `master`): a tap and what
/// the coach is told within two hours of it are one entry, and either way round the person can say it was another.
extension JournalModel {
    static let matchWithin: TimeInterval = 2 * 3600

    static func isAnother(_ heard: String) -> Bool {
        heard.range(of: #"\b(?:another|one more|a (?:second|third|fourth)|(?:one|two|three|\d+) more|make (?:it|that) (?:two|three|four|five|\d+)|same again|again|so far)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private func isTap(_ e: Entry) -> Bool { e.content.loggedVia != .coach && e.content.loggedVia != .food }

    /// The entries `quantity` of a habit at `at` already is, nearest first, each with what it then counts: as many as make it
    /// up, or the nearest alone. Empty when it is new. One with food of its own is another thing, unless that is only the guess of
    /// what its habit usually goes with; an entry that came with a tap's food goes with that tap.
    func already(_ habitID: String, _ quantity: Double, at: Date, tapsOnly: Bool, but taken: Set<String> = []) -> [(entry: Entry, quantity: Double)] {
        func apart(_ e: Entry) -> TimeInterval { abs(e.createdAt.date.timeIntervalSince(at)) }
        let near = entries.filter { e in
            guard e.viceID == habitID, !e.locked, !taken.contains(e.id), !tapsOnly || isTap(e), apart(e) <= Self.matchWithin else { return false }
            return entryItem(e.id).map { $0.item.guess && $0.mealID == e.id } ?? true
        }.sorted { apart($0) < apart($1) }
        guard let first = near.first else { return [] }
        var out: [(entry: Entry, quantity: Double)] = [], left = quantity
        for e in near where left >= 0.01 {
            let n = amount(of: e)
            if n > left + 0.005 { continue }
            out.append((e, n))
            left -= n
        }
        if out.isEmpty { return [(first, quantity)] }
        if left >= 0.01 { out[0].quantity = ((out[0].quantity + left) * 100).rounded() / 100 }
        return out
    }

    /// `meal` with each thing it counts joined to the entry it already is, and the times those were logged at.
    func joined(_ meal: MealLog.Input, but taken: inout Set<String>) -> (meal: MealLog.Input, at: [Date]) {
        guard let when = moment(meal) else { return (meal, []) }
        var out = meal, times: [Date] = []
        for i in out.items.indices {
            out.items[i].counts = out.items[i].counts?.flatMap { c -> [MealCountInput] in
                let there = c.entry == nil ? already(c.habitId, c.quantity, at: when, tapsOnly: false, but: taken) : []
                taken.formUnion(there.map(\.entry.id))
                times += there.map(\.entry.createdAt.date)
                return there.isEmpty ? [c] : there.map { MealCountInput(habitId: c.habitId, quantity: $0.quantity, entry: $0.entry.id) }
            }
        }
        return (out, times)
    }

    /// When a meal was, when it says: a day with no time is not one, unless it is today, which is now.
    private func moment(_ meal: MealLog.Input) -> Date? {
        guard let day = DayKey(parsing: meal.day) else { return nil }
        guard let minutes = meal.time.flatMap(FoodMatcher.minutes) else { return day == today ? clock() : nil }
        return min(days.instant(day, minute: minutes), clock())
    }

    /// When the coach logged one of this habit within two hours of the tap `id` at `at`, that no other tap has answered since.
    func coachHas(_ habitID: String, at: Date, tap id: String?) -> Date? {
        let near = entries.filter { $0.id != id && $0.viceID == habitID && abs($0.createdAt.date.timeIntervalSince(at)) <= 2 * Self.matchWithin }
        func written(_ e: Entry) -> Date { e.content.writtenAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } ?? e.createdAt.date }
        return near.filter { c in
            c.content.loggedVia == .coach && abs(c.createdAt.date.timeIntervalSince(at)) <= Self.matchWithin
                && !near.contains { isTap($0) && abs($0.createdAt.date.timeIntervalSince(c.createdAt.date)) <= Self.matchWithin && written($0) > written(c) }
        }.min { abs($0.createdAt.date.timeIntervalSince(at)) < abs($1.createdAt.date.timeIntervalSince(at)) }?.createdAt.date
    }

    /// Under a change that was already logged by hand: that it counts once, and the way to say it was another.
    func countedOnce(_ at: [Date], _ action: ProposedAction?, instead of: String?) -> [CoachBlock] {
        guard let action, let first = at.min() else { return [] }
        return [
            CoachBlock(.confirm(.action(ActionProposal(
                action: action, line: "Counted once. You logged it at \(timeWords(first)).", button: ActionProposal.another, instead: of))))
        ]
    }
}
