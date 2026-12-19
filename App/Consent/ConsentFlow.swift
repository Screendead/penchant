import CoachPhone
import Kit
import SwiftUI

// Owner 1. The consent as a flow: Jack's page, then "Choose what". The same pages serve first run when it asks.

struct ConsentFlow: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(Navigator.self) private var navigator
    @State private var choosing = false
    @State private var areas = Set(ConsentArea.allCases)

    /// `choosing`: opens on the areas page, for renders.
    init(choosing: Bool = false) { _choosing = State(initialValue: choosing) }

    var body: some View {
        if choosing {
            FlowPage(
                "Choose what", page: 1, of: 2, back: { choosing = false }, leave: FlowAction("Close") { navigator.endFlow() },
                primary: FlowAction("Save") {
                    coach.consent.save(areas)
                    navigator.endFlow()
                }
            ) {
                VStack(spacing: 0) {
                    ForEach(ConsentArea.allCases, id: \.self) { area in
                        SwitchRow(
                            ConsentWords.row(area),
                            on: Binding(
                                get: { areas.contains(area) },
                                set: { on in if on { areas.insert(area) } else { areas.remove(area) } }))
                    }
                }
            }
        } else {
            FlowPage(
                "Let your coach read your journal?",
                lead:
                    "Enabling lets your coach get to know you better. Your data is retained for 30 days by Anthropic before deletion, subject to their terms.",
                page: 0, of: 2,
                leave: FlowAction("Not now") {
                    coach.consent.notNow()
                    navigator.endFlow()
                },
                primary: FlowAction("Enable") {
                    coach.consent.enable()
                    navigator.endFlow()
                },
                secondary: FlowAction("Choose what") { choosing = true })
        }
    }
}
