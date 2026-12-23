import CoachPhone
import Kit
import SwiftUI

// Owner 1. The consent as a flow: Jack's page, then "Choose what". The same pages serve first run when it asks.

struct ConsentFlow: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(ConversationModel.self) private var conversation
    @Environment(Navigator.self) private var navigator
    @State private var choosing: Bool
    @State private var areas: Set<CoachArea>?
    @State private var open: CoachArea?

    /// `choosing`: opens on the areas page, with `open` expanded; for renders.
    init(choosing: Bool = false, open: CoachArea? = nil) {
        _choosing = State(initialValue: choosing)
        _open = State(initialValue: open)
    }

    var body: some View {
        FlowSteps(choosing) { choosing in
            if choosing {
                let picked = areas ?? coach.consent.record?.areas ?? Set(ConsentWords.asked)
                FlowPage(
                    "Choose what", page: 1, of: 2, back: { self.choosing = false }, leave: FlowAction("Close") { navigator.endFlow() },
                    primary: FlowAction("Save", enabled: !picked.isEmpty) { finish(picked) }
                ) {
                    VStack(spacing: 0) {
                        ForEach(ConsentWords.asked, id: \.self) { area in
                            SwitchRow(
                                ConsentWords.row(area), value: open == area ? ConsentWords.example(area) : nil,
                                on: Binding(
                                    get: { picked.contains(area) },
                                    set: { on in
                                        var next = picked
                                        if on { next.insert(area) } else { next.remove(area) }
                                        areas = next
                                    })
                            )
                            .contentShape(Rectangle())
                            .onTapGesture { open = open == area ? nil : area }
                            .accessibilityHint(ConsentWords.example(area))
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
                    primary: FlowAction("Enable") { finish(Set(ConsentWords.asked)) },
                    secondary: FlowAction("Choose what") { self.choosing = true })
            }
        }
    }

    /// Stores the consent, closes the flow, and sends again the message whose reply asked for it.
    private func finish(_ areas: Set<CoachArea>) {
        let asked = coach.consent.given ? nil : conversation.askedForConsent
        coach.consent.save(areas)
        navigator.endFlow()
        guard let asked else { return }
        Task { await conversation.askClaude(asked, trigger: .retry) }
    }
}

extension ConversationModel {
    /// The person's message answered by a consent card, while that card is still the newest message. Once the
    /// person has said anything else, a consent given later sends nothing on its own.
    var askedForConsent: String? {
        guard let last = messages.last, last.from == .coach, let asked = last.answers,
            last.blocks.contains(where: { $0.kind == .consent })
        else { return nil }
        return asked
    }
}
