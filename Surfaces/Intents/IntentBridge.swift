import Foundation
import Wire

/// What a surface gets back from the app: whether it was done, and words short enough for a snippet.
struct SurfaceOutcome: Equatable, Sendable {
    enum Result: Equatable, Sendable {
        case done
        /// An amount far above usual: ask, then send again confirmed.
        case needsConfirm
        case refused
        /// The journal is not open yet; a log waits in the handoff file.
        case waiting
    }

    var result: Result
    var words: String
    var request: ActionRequest?
}

/// Where every intent sends its request. This folder compiles into the app and the widget extension; the app sets
/// the handlers at launch, and a `LiveActivityIntent` performs in the app's process, so they are set whenever an
/// intent runs. The extension never sets them: a request made there waits in the handoff file.
@MainActor enum IntentBridge {
    static var perform: (@MainActor (ActionRequest, _ confirmed: Bool) async -> SurfaceOutcome)?
    static var answerCheckIn: (@MainActor (_ promptID: String, _ answer: Int32, _ at: Date) async -> SurfaceOutcome)?

    /// The running session's Done, Next, Pause and Go on, from the Lock Screen.
    static var session: (@MainActor (SessionControl) async -> Void)?

    static func send(_ request: ActionRequest, confirmed: Bool = false) async -> SurfaceOutcome {
        if let perform { return await perform(request, confirmed) }
        SurfaceFiles.appGroup.appendHandoff(request)
        return SurfaceOutcome(result: .waiting, words: "Open Penchant to save it.", request: request)
    }

    /// Never queued: a check-in answer is sealed by the app or not written.
    static func answer(promptID: String, _ answer: Int32, at: Date = Date()) async -> SurfaceOutcome {
        guard let answerCheckIn else {
            return SurfaceOutcome(result: .refused, words: "Open Penchant to answer.", request: nil)
        }
        return await answerCheckIn(promptID, answer, at)
    }
}
