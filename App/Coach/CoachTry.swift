import Engine
import Kit
import Store

/// The three things an empty conversation offers, from this person's own journal: something to log, a question a chart
/// answers, and something to change.
@MainActor enum CoachTry {
    static func words(_ journal: JournalModel, asksClaude: Bool) -> [String] {
        guard let habit = usual(journal) else { return ["What's next today?", "How do I add a habit?"] }
        let name = habit.name.lowercased()
        let log = "Had \(journal.amountWords(1, of: habit)) of \(name)"
        guard asksClaude else { return [log, "How much \(name) today?", "What's next today?"] }
        return [log, "Am I having more \(name) than last month?", change(journal)]
    }

    /// The habit logged most in what the phone holds.
    private static func usual(_ journal: JournalModel) -> Habit? {
        let counts = Dictionary(journal.entries.map { ($0.viceID, 1) }, uniquingKeysWith: +)
        let open = journal.activeHabits.filter { !$0.locked }
        return open.max { (counts[$0.id] ?? 0) < (counts[$1.id] ?? 0) }
    }

    private static func change(_ journal: JournalModel) -> String {
        let lift = journal.scheduled().lazy.compactMap { snapshotOf($0.plan)?.spec.steps.first { $0.sets != nil && $0.variant != "warm-up" } }.first
        return lift.map { "Swap the \(StepWords.name($0).lowercased()) for something else" } ?? "What should I eat tonight?"
    }
}
