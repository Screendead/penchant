import AppIntents
import Foundation
import Wire

/// Takes back one log made from a widget, the snippet or a control, by the id minted at its tap.
struct UndoLogIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Undo a log"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Log") var requestID: String
    @Parameter(title: "Habit") var habitID: String

    init() {}

    init(_ log: LastLog) {
        requestID = log.requestId
        habitID = log.habitId
    }

    func perform() async throws -> some IntentResult {
        _ = await Self.undo(requestID, habitID: habitID)
        return .result()
    }

    /// The undo receipt's words by request id, for the snippet the system redraws after Undo. In memory only: it
    /// lives as long as the app's process, which is where these intents run.
    @MainActor static var undone: [String: String] = [:]

    @MainActor static func undo(_ requestID: String, habitID: String) async -> SurfaceOutcome {
        let request = ActionRequest(
            kind: .undo, requestId: requestID, habitId: habitID, madeAt: Date().timeIntervalSince1970, via: .widget)
        let outcome = await IntentBridge.send(request)
        if outcome.result == .done { undone[requestID] = outcome.words }
        return outcome
    }

    /// What the system undo gesture holds on to; the undo itself needs nothing from it.
    final class Target: Sendable {
        static let shared = Target()
    }
}
