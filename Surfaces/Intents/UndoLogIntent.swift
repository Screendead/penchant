import AppIntents
import Foundation
import Wire

/// Takes back one log made from a widget, the snippet or a control, by the id minted at its tap.
struct UndoLogIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Undo a log"
    static let isDiscoverable = false

    @Parameter(title: "Log") var requestID: String
    @Parameter(title: "Habit") var habitID: String

    init() {}

    init(_ log: LastLog) {
        requestID = log.requestId
        habitID = log.habitId
    }

    func perform() async throws -> some IntentResult {
        let request = ActionRequest(
            kind: .undo, requestId: requestID, habitId: habitID, madeAt: Date().timeIntervalSince1970, via: .widget)
        _ = await IntentBridge.send(request)
        return .result()
    }
}
