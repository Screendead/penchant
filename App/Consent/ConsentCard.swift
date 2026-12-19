import CoachPhone
import Kit
import SwiftUI

// Owner 1. The consent in the thread: the card where a request first needs Claude, and the card for one missing area.

/// The consent card. Jack's sentence is the page's; the card only opens it.
struct ConsentCard: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(Navigator.self) private var navigator

    var body: some View {
        CoachCard {
            Text("Let your coach read your journal?").type(TypeScale.rowTitle)
            AdaptiveRow(spacing: Space.l) {
                Pill("See what's sent", filled: true) { navigator.start(.consent) }
                QuietButton("Not now") { coach.consent.notNow() }
            }
        }
    }
}

/// "That needs your notes." Allow ticks the area on the stored consent and sends the message again.
struct AreaGateCard: View {
    let areas: Set<ConsentArea>
    let messageID: String
    @Environment(CoachCenter.self) private var coach
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        CoachCard {
            Text("That needs your \(ConsentWords.list(areas)).").type(TypeScale.rowTitle)
            AdaptiveRow(spacing: Space.l) {
                Pill("Allow \(ConsentWords.list(areas))", filled: true) {
                    coach.consent.allow(areas)
                    Task { await conversation.askClaude(messageID, trigger: .retry) }
                }
                QuietButton("Not now") {}
            }
        }
    }
}

/// The areas' words, in one place for the card, the flow, the Privacy page and the footer's list.
enum ConsentWords {
    static func name(_ area: ConsentArea) -> String { area.rawValue }

    /// The areas page's row: "Habits and urges: names, amounts, times".
    static func row(_ area: ConsentArea) -> String {
        switch area {
        case .habits: "Habits and urges: names, amounts, times"
        case .food: "Food: meals, kitchen, plan"
        case .training: "Training: plan, sessions, weights"
        case .mood: "Mood: check-ins and words"
        case .notes: "Notes: what you wrote, on entries and days"
        case .health: "Health: daily summaries (sleep, steps, heart rate, workouts)"
        case .calendar: "Calendar: busy times only, never titles"
        case .findings: "Findings: what Patterns has found"
        }
    }

    static func list(_ areas: Set<ConsentArea>) -> String {
        ConsentArea.allCases.filter(areas.contains).map(name).formatted(.list(type: .and))
    }
}
