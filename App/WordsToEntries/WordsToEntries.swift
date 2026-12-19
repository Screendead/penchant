import CoachPhone
import Foundation

// Owner 5. `log`: words the phone could not read whole, turned into entries by Claude and shown on the review
// card. One entry per amount said, notes only as quoted; nothing is saved before "Save ticked".

@MainActor struct WordsToEntries: AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<ConsentArea> { [.habits] }
}
