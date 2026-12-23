import CoachPhone
import SwiftUI

enum ConsentRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("consent-card") { _ in
                Threaded([.person("why are my Thursdays so heavy?"), .coach(.consent)]) { CoachShell() }
            },
            RenderCase("consent-page") { _ in ConsentFlow() },
            RenderCase("consent-areas") { _ in ConsentFlow(choosing: true) },
            RenderCase("consent-areas-open") { _ in ConsentFlow(choosing: true, open: .calendar) },
            RenderCase("consent-area-gate") { _ in
                Threaded([.person("what do my notes say about Fridays?"), .coach(.gate(.area([.notes], messageID: "")))]) { CoachShell() }
            },
            RenderCase("consent-resent", time: 2) { _ in EnabledAfterAsking("why are my Thursdays so heavy?") { CoachShell() } },
            RenderCase("consent-what-leaves") { _ in Consented { WhatLeavesScreen() } },
            RenderCase("consent-what-leaves-off") { _ in WhatLeavesScreen() },
            RenderCase("consent-what-leaves-kept", size: CGSize(width: 390, height: 1100), time: 1) { _ in HealthOffRefused { Consented { WhatLeavesScreen() } } },
            RenderCase("consent-footer-open") { _ in
                Threaded([
                    .person("why are my Thursdays so heavy?"),
                    .claude(
                        "Thursdays average 5 coffees against 3 on other days, mostly after 14:00.",
                        read: ReadLine(
                            areas: [.habits, .mood],
                            counts: [ReadCount(.habits, "42 days of habit totals"), ReadCount(.mood, "14 days of mood")])),
                ]) { FooterOpened { CoachShell() } }
            },
        ]
    }
}

/// Asks with no consent, so the consent card answers, then gives it the way the flow's Enable does.
private struct EnabledAfterAsking<Content: View>: View {
    let words: String
    let content: Content
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach

    init(_ words: String, @ViewBuilder content: () -> Content) {
        self.words = words
        self.content = content()
    }

    var body: some View {
        content.task {
            guard conversation.messages.isEmpty else { return }
            await conversation.send(words)
            guard let asked = conversation.askedForConsent else { return }
            coach.consent.enable()
            await conversation.askClaude(asked, trigger: .retry)
        }
    }
}

/// Health unticked while the older app's switches cannot be reached.
private struct HealthOffRefused<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(CoachCenter.self) private var coach

    var body: some View {
        content.task {
            coach.consent.frozen = RefusingFrozenSwitches()
            coach.consent.set(.health, false)
        }
    }
}

/// The footer drawn open, as after a tap.
private struct FooterOpened<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { content.environment(\.readFooterOpen, true) }
}

extension EnvironmentValues {
    /// Renders only: draws every reply footer open.
    @Entry var readFooterOpen = false
}
