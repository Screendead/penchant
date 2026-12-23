import CoachPhone
import Kit
import SwiftUI

enum WorkingRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("working-routing") { journal in
                Threaded(
                    [.person("am I drinking more than last month?")],
                    working: WorkingTurn(messageID: "", startedAt: journal.clock(), stages: [.routing])
                ) { CoachShell() }
            },
            RenderCase("working-neon", seed: .longHistory, theme: .neon, time: 2.3) { journal in
                Threaded(
                    [.person("am I drinking more than last month?")],
                    working: WorkingTurn(messageID: "", startedAt: journal.clock(), stages: [.routing, .counting])
                ) { CoachShell() }
            },
            RenderCase("working-terminal", seed: .longHistory, theme: .terminal, time: 5.25) { journal in
                Threaded(
                    [.person("am I drinking more than last month?")],
                    working: WorkingTurn(messageID: "", startedAt: journal.clock(), stages: [.routing, .counting])
                ) { CoachShell() }
            },
            RenderCase("working-still-neon", seed: .longHistory, theme: .neon) { _ in LensStill() },
            RenderCase("working-counting", seed: .longHistory, time: 4) { journal in
                Threaded(
                    [.person("am I drinking more than last month?")],
                    working: WorkingTurn(
                        messageID: "", startedAt: journal.clock().addingTimeInterval(-14), stages: [.routing, .counting])
                ) { CoachShell() }
            },
            RenderCase("working-detail") { journal in
                Threaded(
                    [.person("what should I cook tonight?")],
                    working: WorkingTurn(
                        messageID: "", startedAt: journal.clock().addingTimeInterval(-9), stages: [.routing, .reading],
                        details: [nil, "Reading the buying guide"])
                ) { CoachShell() }
            },
            RenderCase("working-prose") { journal in
                Threaded(
                    [.person("I keep skipping leg day, help")],
                    working: WorkingTurn(
                        messageID: "", startedAt: journal.clock().addingTimeInterval(-6), stages: [.routing, .writing],
                        prose: "Move legs to Monday, when you")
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
            RenderCase("working-verify") { _ in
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
