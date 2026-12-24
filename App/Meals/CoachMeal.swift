import Actions
import CoachPhone
import Foundation

/// A typed line with something in it this phone has no figures for, read by the coach: the meals in it with their
/// figures, and whatever else it held (a coffee that is a habit's). The conversation's own request for a sentence to log.
@MainActor enum CoachMeal {
    static func read(_ line: String, coach: CoachCenter, context: PhoneTierContext) async -> Result<[ReviewItem], CoachLabel.Failure> {
        let gate = await coach.gate(needs: [.food])
        guard gate == .open, let consent = coach.consent.record else { return .failure(.gate(gate)) }
        let words = WordsToEntries()
        let ask = CoachAsk(text: line)
        let input = TurnInput(
            ability: .log, text: line, card: coach.card(hint: nil, thread: [], context: context),
            parts: await words.parts(ask, attach: [], context: context))
        var outcome: TurnOutcome?
        for await update in coach.client.run(input, consent: consent) { if case .finished(let done) = update { outcome = done } }
        guard let outcome else { return .failure(.reason(.stopped)) }
        coach.allowance.band = outcome.band
        coach.recordRead(outcome.read, at: context.journal.clock())
        let rows = outcome.reply.map { WordsToEntries.review(WordsToEntries.proposals($0), text: line, journal: context.journal) } ?? []
        guard outcome.reason == .ok, rows.contains(where: { meal($0) != nil }) else {
            return .failure(.reason(outcome.reason == .ok ? .unclear : outcome.reason))
        }
        return .success(rows)
    }

    static func meal(_ row: ReviewItem) -> MealLog.Input? {
        if case .meal(let input) = row.kind { return input }
        return nil
    }

    /// What is not a meal, without the words it was read from as its note.
    static func other(_ row: ReviewItem, journal: JournalModel) -> ReviewItem? {
        guard row.ticked, meal(row) == nil else { return nil }
        guard case .entry(var input) = row.kind, let habit = journal.habit(input.habitId) else { return row }
        input.note = nil
        var out = row
        out.kind = .entry(input)
        out.line = WordsToEntries.entryLine(input, habit, far: false, journal)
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
