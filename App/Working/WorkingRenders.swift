import CoachPhone
import Kit
import SwiftUI

enum WorkingRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("working-neon", seed: .longHistory, theme: .neon, time: 2.3) { _ in
                Threaded(
                    [.person("am I drinking more than last month?")],
                    working: WorkingTurn(messageID: "")
                ) { CoachShell() }
            },
            RenderCase("working-terminal", seed: .longHistory, theme: .terminal, time: 5.25) { _ in
                Threaded(
                    [.person("am I drinking more than last month?")],
                    working: WorkingTurn(messageID: "")
                ) { CoachShell() }
            },
            RenderCase("working", seed: .longHistory, time: 4) { _ in
                Threaded(
                    [.person("am I drinking more than last month?")],
                    working: WorkingTurn(messageID: "")
                ) { CoachShell() }
            },
            RenderCase("working-still-neon", seed: .longHistory, theme: .neon) { _ in LensStill() },
            RenderCase("working-prose") { _ in
                Threaded(
                    [.person("I keep skipping leg day, help")],
                    working: WorkingTurn(messageID: "", prose: "Move legs to Monday, when you")
                ) { CoachShell() }
            },
            RenderCase("working-waiting") { journal in
                Threaded([.person("why are my Thursdays so heavy?", waitingSince: journal.clock())]) { CoachShell() }
            },
            RenderCase("working-failed") { _ in
                Threaded([.person("why are my Thursdays so heavy?"), .coach(.gate(.failed(.timeout, messageID: "")))]) { CoachShell() }
            },
            RenderCase("working-failed-update") { _ in
                Threaded([.person("why are my Thursdays so heavy?"), .coach(.gate(.failed(.needsUpdate, messageID: "")))]) {
                    CoachShell()
                }
            },
            RenderCase("working-verify", prepare: { $0.account.emailVerified = false }) { _ in
                Threaded([.person("why are my Thursdays so heavy?"), .coach(.gate(.verify))]) { CoachShell() }
            },
        ]
    }
}

/// The lens under Reduce Motion.
private struct LensStill: View {
    @Environment(\.look) private var look

    var body: some View {
        LensWorking(word: "Counting") {}.padding(Space.gutter).frame(maxHeight: .infinity)
            .environment(\.look, Look(theme: look.theme, brightness: look.brightness, faces: look.faces, reduceMotion: true))
    }
}
