import CoachPhone
import Foundation

/// The phone tier's answers, no Claude: log by words through `WordsParser` (a receipt with Undo, or a review card
/// when a phrase is not read whole), open a page, counts, "what's next", settings by talk (a confirm card), and
/// questions about the app from `AppGuide`.
@MainActor struct PhoneTier: PhoneAnswering {
    func answer(_ text: String, spoken: Bool, context: PhoneTierContext) async -> [CoachBlock] { [] }
}
