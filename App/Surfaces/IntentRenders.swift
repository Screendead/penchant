import Kit
import SwiftUI
import Wire

/// The Siri card in each of its states, at the width Siri gives it.
enum IntentRenders {
    @MainActor static var cases: [RenderCase] {
        let request = ActionRequest(
            kind: .log, requestId: "AAAAAAAAAAAAAAAAAAAA", habitId: "wine", madeAt: SurfacePreview.now.timeIntervalSince1970,
            via: .siri)
        let size = CGSize(width: 364, height: 120)
        return [
            RenderCase("intent-log-snippet", size: size) { _ in
                LogSnippet(outcome: SurfaceOutcome(result: .done, words: "Logged 1 glass of wine.", request: request), theme: .paper)
            },
            RenderCase("intent-log-snippet-undone", size: size) { _ in
                LogSnippet(outcome: SurfaceOutcome(result: .done, words: "Took back 1 glass of wine.", request: nil), theme: .paper)
            },
            RenderCase("intent-log-snippet-confirm", size: CGSize(width: 364, height: 220)) { _ in
                LogSnippet(
                    outcome: SurfaceOutcome(result: .needsConfirm, words: "12 glasses of wine is far more than usual.", request: nil),
                    theme: .paper)
            },
            RenderCase("intent-log-snippet-waiting", size: size) { _ in
                LogSnippet(outcome: SurfaceOutcome(result: .waiting, words: "Open Penchant to save it.", request: request), theme: .paper)
            },
            RenderCase("intent-log-snippet-terminal", theme: .terminal, size: size) { _ in
                LogSnippet(outcome: SurfaceOutcome(result: .done, words: "Logged 1 glass of wine.", request: request), theme: .terminal)
            },
        ]
    }
}
