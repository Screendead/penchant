import CoachPhone
import SwiftUI

enum NoteTagsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("notetags-follow-up") { journal in
                let note = NoteRef(day: journal.today, entryID: nil, quote: "long day, skipped lunch")
                return Threaded([
                    .claude(
                        "", blocks: [.note(note), .question(FollowUp(note: note, question: "Was that at work?", answer: nil))],
                        read: ReadLine(areas: [.notes])),
                ]) { Shell() }
            },
            RenderCase("notetags-tidy") { _ in TagTidyFlow() },
        ]
    }
}
