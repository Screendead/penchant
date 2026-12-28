import CoachPhone
import Foundation

/// A message as the coach reads it back: its words, and what became of each change in it (the older app's `applied`, `refused`
/// and "Undid" lines).
extension CoachBlock {
    var said: String? {
        switch kind {
        case .text(let words), .stat(let words): words
        case .replies(let options): "Offered: \(options.joined(separator: " / "))"
        default: nil
        }
    }

    @MainActor func outcome(_ journal: JournalModel) -> String? {
        let line: String? =
            switch kind {
            case .receipt(let words, _, true): "Refused, so it did not happen: \(words)"
            case .receipt(let words, _, false):
                words.hasPrefix(ChangeRow.undone) ? "They undid it: \(words.dropFirst(ChangeRow.undone.count))" : "Made: \(words)"
            case .confirm(let proposal): "Waiting for their tap, not made: \(proposal.line)"
            case .review(_, let items): "Waiting for their tap, not made: \(items.map(\.line).joined(separator: "; "))"
            case .link(let label, .flow(.planDay), _): "Waiting for them to keep it: \(label)"
            default: nil
            }
        return line.map { String($0.replacing("\n", with: " ").prefix(240)) }
    }

    /// The tick a change in it falls under.
    var area: CoachArea? {
        guard let family = did?.tool.prefix(while: { $0 != "." }) else { return nil }
        return switch family {
        case "meal", "food", "mealPlan", "kitchen", "shopping", "dinner", "spend", "child": .food
        case "mood": .mood
        case "weight": .health
        case "day", "note": .notes
        case "entry", "habit", "urge", "checkIn", "marker", "callIt": .habits
        case "setting", "reminders": nil
        default: .training
        }
    }
}
