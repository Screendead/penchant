import Kit
import SwiftUI
import Wire

enum IntentRenders {
    @MainActor static var cases: [RenderCase] {
        let request = ActionRequest(
            kind: .log, requestId: "AAAAAAAAAAAAAAAAAAAA", habitId: "wine", madeAt: SurfacePreview.now.timeIntervalSince1970,
            via: .siri)
        return [
            RenderCase("intent-log-snippet", size: CGSize(width: 364, height: 120)) { _ in
                LogSnippet(
                    outcome: SurfaceOutcome(result: .done, words: "Logged 1 glass of wine.", request: request), theme: .paper)
            }
        ]
    }
}
