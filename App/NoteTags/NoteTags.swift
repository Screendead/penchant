import CoachPhone
import Kit
import SwiftUI

// Owner 7. `notes` and `tags`: built-in tags suggested for a note with a quote from it, the one follow-up
// question, older notes as a background batch, and tidying the person's own tags.

@MainActor struct NoteTags: AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<ConsentArea> { [.notes] }
}

@MainActor struct TagTidy: AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<ConsentArea> { [.notes] }
}

struct NoteQuote: View {
    let note: NoteRef
    @Environment(JournalModel.self) private var journal

    var body: some View {
        CoachCard {
            Text("\u{201C}\(note.quote)\u{201D}").type(TypeScale.bodyL)
            if let day = note.day { Text(journal.dayWords(day)).type(TypeScale.bodyS, .muted) }
        }
    }
}

/// The one follow-up question about a note. The answer is stored on the note (`followUpAnswer`).
struct FollowUpCard: View {
    let block: CoachBlock
    let followUp: FollowUp

    var body: some View {
        CoachCard {
            Text(followUp.question).type(TypeScale.rowTitle)
            if let answer = followUp.answer { Text(answer).type(TypeScale.bodyL, .muted) }
        }
    }
}
