import CoachPhone
import Kit
import SwiftUI

// Owner 1. The consent in the thread: the card where a request first needs Claude, and the card for one missing area.

/// The consent card. Jack's sentence is the page's; the card only opens it. Once the consent is given, here or
/// anywhere else, the card is not shown (`ConversationModel.shown`).
struct ConsentCard: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(Navigator.self) private var navigator
    @State private var declined = false

    var body: some View {
        CoachCard {
            if declined {
                Text("Your coach can't read your journal.").type(TypeScale.body, .muted)
                Pill("Turn on", filled: false) { navigator.start(.consent) }
            } else {
                Text("Let your coach read your journal?").type(TypeScale.rowTitle)
                AdaptiveRow(spacing: Space.l) {
                    Pill("Turn on", filled: true) { navigator.start(.consent) }
                    QuietButton("Not now") {
                        coach.consent.notNow()
                        declined = true
                    }
                }
            }
        }
    }
}

/// "That needs your notes." Allow ticks the area on the stored consent and sends the message again. Once every
/// area is ticked the buttons go, so a second tap cannot send a second turn.
struct AreaGateCard: View {
    let areas: Set<CoachArea>
    let messageID: String
    @Environment(CoachCenter.self) private var coach
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @Environment(\.health) private var health
    @State private var declined = false

    private var missing: Set<CoachArea> { areas.filter { !coach.consent.ticked($0) } }

    var body: some View {
        CoachCard {
            if missing.isEmpty {
                Text("Allowed your \(ConsentWords.list(areas)).").type(TypeScale.body, .muted)
            } else if declined {
                Text("That needs your \(ConsentWords.list(missing)).").type(TypeScale.body, .muted)
            } else {
                Text("That needs your \(ConsentWords.list(missing)).").type(TypeScale.rowTitle)
                AdaptiveRow(spacing: Space.l) {
                    Pill("Allow \(ConsentWords.list(missing))", filled: true) {
                        let asked = missing
                        coach.consent.allow(missing)
                        Task {
                            await SharedReads.ask(asked, journal, health)
                            await conversation.askClaude(messageID, trigger: .retry)
                        }
                    }
                    QuietButton("Not now") { declined = true }
                }
            }
        }
    }
}

/// The areas' words, in one place for the card, the flow, the Privacy page and the footer's list.
enum ConsentWords {
    /// What the pages ask about. Nothing the app sends is under Findings any more; a record that ticks it keeps it.
    static let asked = CoachArea.allCases.filter { $0 != .findings }

    static func name(_ area: CoachArea) -> String { area.rawValue }

    /// The areas page's row: "Habits and urges: names, amounts, times".
    static func row(_ area: CoachArea) -> String {
        switch area {
        case .habits: "Habits and urges: names, amounts, times"
        case .food: "Food: meals, kitchen, plan"
        case .training: "Training: plan, sessions, weights, what your coach has noted"
        case .mood: "Mood: check-ins and words"
        case .notes: "Notes: what you wrote, on entries and days"
        case .health: "Health: daily summaries (sleep, steps, heart rate, workouts)"
        case .calendar: "Calendar: busy times only, never titles"
        case .findings: "Findings: what Patterns has found"
        }
    }

    /// One more sentence and an example of what is sent, under a row once it is opened.
    static func example(_ area: CoachArea) -> String {
        switch area {
        case .habits: "Each entry and urge with its time. \"Coffee, 3 cups, 08:10\""
        case .food: "Meals, what is in the kitchen, the week's plan. \"Lunch: chicken wrap, 540 kcal\""
        case .training: "The plan, each session's sets, and what you told your coach to remember. \"Squat 3×5 at 80 kg, felt easy\""
        case .mood: "Each check-in's words and time. \"Low, tired at 21:00\""
        case .notes: "Notes as you wrote them. \"Long day, skipped lunch\""
        case .health: "One summary a day and how long each workout was, never single readings. \"Slept 6 h 40, 8,200 steps\""
        case .calendar: "When you are busy, never who or what. Adds the meal blocks you choose. \"Busy 09:00 to 12:30\""
        case .findings: "What Patterns found. \"Coffee is higher after under 7 h of sleep\""
        }
    }

    static func list(_ areas: Set<CoachArea>) -> String {
        CoachArea.allCases.filter(areas.contains).map(name).formatted(.list(type: .and))
    }
}
