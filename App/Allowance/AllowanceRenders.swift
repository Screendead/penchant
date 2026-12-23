import CoachPhone
import SwiftUI

enum AllowanceRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("allowance-low") { _ in
                Threaded([.person("how many coffees this week?"), .claude("9.", read: ReadLine(areas: [.habits]))], band: AllowanceBand(.low)) {
                    CoachShell()
                }
            },
            RenderCase("allowance-spent") { journal in
                SpentThread(returns: journal.clock().addingTimeInterval(4 * 3600)) { CoachShell() }
            },
            RenderCase("allowance-spent-untimed") { _ in SpentThread(returns: nil) { CoachShell() } },
            RenderCase("allowance-kept") { journal in
                SpentThread(returns: journal.clock().addingTimeInterval(4 * 3600), kept: true) { CoachShell() }
            },
            RenderCase("allowance-settings") { _ in Consented { PrivacySettingsScreen() } },
            RenderCase("allowance-settings-spent") { journal in
                Consented { PrivacySettingsScreen() }
                    .modifier(Band(band: AllowanceBand(.spent, returnsAt: journal.clock().addingTimeInterval(4 * 3600))))
            },
            RenderCase("allowance-settings-two-thirds") { _ in
                Consented { PrivacySettingsScreen() }.modifier(Band(band: AllowanceBand(.plenty, share: "twoThirds")))
            },
            RenderCase("allowance-settings-a-third") { _ in
                Consented { PrivacySettingsScreen() }.modifier(Band(band: AllowanceBand(.plenty, share: "oneThird")))
            },
        ]
    }
}

/// A spent card answering a real message, so Keep and Discard act on it.
private struct SpentThread<Content: View>: View {
    let returns: Date?
    var kept = false
    @ViewBuilder let content: Content
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal

    var body: some View {
        Consented { content }
            .onAppear {
                guard conversation.messages.isEmpty else { return }
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) {
                    coach.allowance.band = AllowanceBand(.spent, returnsAt: returns)
                    let asked = conversation.append(.person, [CoachBlock(.text("why are my Thursdays so heavy?"))])
                    conversation.append(.coach, [CoachBlock(.gate(.spent(returns: returns, messageID: asked)))], answers: asked)
                    if kept { conversation.keep(asked, until: Allowance.back(returns, now: journal.clock())) }
                }
            }
    }
}

private struct Band: ViewModifier {
    let band: AllowanceBand
    @Environment(CoachCenter.self) private var coach

    func body(content: Content) -> some View {
        content.onAppear { coach.allowance.band = band }
    }
}
