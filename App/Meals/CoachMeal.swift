import Actions
import CoachPhone
import Foundation

/// A typed line with something in it this phone has no figures for, read by the coach: the meals in it with their
/// figures, and whatever else it held (a coffee that is a habit's). Nothing is saved here: the page's own Save does that.
@MainActor enum CoachMeal {
    static func read(_ line: String, coach: CoachCenter, context: PhoneTierContext) async -> Result<[ReviewItem], CoachLabel.Failure> {
        let gate = await coach.gate(needs: [.food])
        guard gate == .open, let consent = coach.consent.record else { return .failure(.gate(gate)) }
        let journal = context.journal, talk = TalkCoach(), said = "I had: \(line)"
        let input = TurnInput(
            ability: .talk, text: said, card: coach.card(hint: nil, thread: [], context: context),
            parts: await talk.parts(CoachAsk(text: said), attach: [], context: context))
        let tools = HandlerTools { call, areas, _ in await talk.tool(call, areas: areas, context: context) }
        var outcome: TurnOutcome?
        for await update in coach.client.run(input, consent: consent, tools: tools) { if case .finished(let done) = update { outcome = done } }
        guard let outcome else { return .failure(.reason(.stopped)) }
        coach.allowance.band = outcome.band
        coach.recordRead(outcome.read, at: journal.clock())
        let rows = outcome.reply.map { Self.rows($0, heard: line, journal: journal) } ?? []
        guard outcome.reason == .ok, rows.contains(where: { meal($0) != nil }) else {
            return .failure(.reason(outcome.reason == .ok ? .unclear : outcome.reason))
        }
        return .success(rows)
    }

    /// The changes the coach made of the line, as rows to save: what was eaten, and what else it records.
    static func rows(_ reply: Reply, heard: String, journal: JournalModel) -> [ReviewItem] {
        TalkReply.settled(reply.actions, heard: heard, journal: journal).actions.compactMap { action -> ReviewItem? in
            @MainActor func made<T: Decodable>(_ type: T.Type, _ kind: (T) -> ReviewItem.Kind, _ line: (T) -> String) -> ReviewItem? {
                FoodCoach.decode(type, action.input).map { FoodCoach.review(kind($0), line: line($0)) }
            }
            return switch action.tool {
            case MealLog.id.rawValue: made(MealLog.Input.self, ReviewItem.Kind.meal) { FoodCoach.mealLine($0, journal: journal) }
            case EntryLog.id.rawValue: made(EntryLog.Input.self, ReviewItem.Kind.entry) { entryLine($0, journal) }
            case MoodNew.id.rawValue: made(MoodNew.Input.self, ReviewItem.Kind.mood) { PhoneTier.moodLine($0) }
            case WeightLog.id.rawValue:
                made(WeightLog.Input.self, ReviewItem.Kind.weight) { "Weight · \(journal.number($0.value)) \($0.unit == MassUnits.pounds.rawValue ? "lb" : "kg")" }
            default: nil
            }
        }
    }

    /// "Coffee · 2 cups · 08:10".
    private static func entryLine(_ input: EntryLog.Input, _ journal: JournalModel) -> String {
        guard let habit = journal.habit(input.habitId) else { return "" }
        return [habit.name, journal.amountWords(input.quantity, of: habit), journal.timeWords(input.at ?? journal.clock())].joined(separator: " · ")
    }

    static func meal(_ row: ReviewItem) -> MealLog.Input? {
        if case .meal(let input) = row.kind { return input }
        return nil
    }

    /// What is not a meal, without the words it was read from as its note.
    static func other(_ row: ReviewItem, journal: JournalModel) -> ReviewItem? {
        guard row.ticked, meal(row) == nil else { return nil }
        guard case .entry(var input) = row.kind else { return row }
        input.note = nil
        var out = row
        out.kind = .entry(input)
        out.line = entryLine(input, journal)
        return out
    }

    /// Nil where the coach is simply not on for food: the page then says the figures are not known, and no more.
    static func words(_ failure: CoachLabel.Failure) -> String? {
        switch failure {
        case .gate(.consent), .gate(.area), .gate(.verify), .gate(.open): nil
        case .reason(.unclear): "The coach couldn't work it out."
        default: CoachLabel.words(failure)
        }
    }
}
