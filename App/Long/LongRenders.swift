import CoachPhone
import Engine
import SwiftUI

/// The thread with M6's blocks: the look's offer, its reading, a description and a letter.
enum LongRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("look-offer") { _ in
                InThread([
                    (.person, [CoachBlock(.text("why do I drink more in winter?"))]),
                    (.coach, [CoachBlock(.pattern(.lookOffer(question: "why do I drink more in winter?", messageID: "m1")))]),
                ])
            },
            RenderCase("thread-reading-description", seed: .longHistory) { journal in
                InThread([
                    (.person, [CoachBlock(.text("when do I vape most?"))]),
                    (
                        .coach,
                        [
                            CoachBlock(
                                .pattern(
                                    .reading(
                                        headline: "Vapes cluster between 20:00 and 23:00.",
                                        body: "Of 1,204 vapes since June, 512 were logged in those three hours. Thursdays hold the most: 4 on a usual Thursday."
                                    ))),
                            CoachBlock(.pattern(.description("Vape: 41% of entries tagged \"after work\", over the last 90 days."))),
                        ]
                    ),
                    (.coach, [CoachBlock(.pattern(.letter(id: "sample")))]),
                ])
                .environment(LetterRenders.withSample(journal))
            },
        ]
    }
}

/// Seeds the conversation once, then shows the shell on Coach.
private struct InThread: View {
    let lines: [(CoachMessage.Speaker, [CoachBlock])]
    @Environment(ConversationModel.self) private var conversation
    @Environment(Navigator.self) private var navigator

    init(_ lines: [(CoachMessage.Speaker, [CoachBlock])]) { self.lines = lines }

    var body: some View {
        Shell().onAppear {
            navigator.show(.coach)
            guard conversation.messages.isEmpty else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                for (from, blocks) in lines { conversation.append(from, blocks, answeredBy: from == .coach ? .claude(.look) : .phone) }
            }
        }
    }
}
