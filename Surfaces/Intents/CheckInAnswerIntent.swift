import AppIntents
import Foundation
import Wire

/// One answer, 0 to 5, to the due check-in, from the Next widget's button.
struct CheckInAnswerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Answer a check-in"
    static let isDiscoverable = false

    @Parameter(title: "Check-in") var promptID: String
    @Parameter(title: "Answer") var answer: Int

    init() {}

    init(promptID: String, answer: Int32) {
        self.promptID = promptID
        self.answer = Int(answer)
    }

    func perform() async throws -> some IntentResult {
        _ = await IntentBridge.answer(promptID: promptID, Int32(clamping: answer))
        return .result()
    }
}
