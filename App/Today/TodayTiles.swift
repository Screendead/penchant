import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Under the habits: the day's sessions when Training is on, or on a day with none what comes next; the day's food when
/// Food is on; and in a household, tonight's dinner.
struct TodayTiles: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(ConversationModel.self) private var conversation: ConversationModel?

    @Environment(CoachCenter.self) private var coach: CoachCenter?

    /// The day's last session once nothing is left to do: the coach on it, or that its debrief is waiting.
    private func debrief(_ sessions: [TodaySession]) -> (line: String, logID: String)? {
        let logs = sessions.compactMap { if case .logged(let log) = $0 { log } else { nil } }
        guard let conversation, let coach, let log = logs.last, logs.count == sessions.count else { return nil }
        if let said = SessionDebrief.message(log, conversation) {
            return ConversationModel.words(of: said).map { ($0, log.id) }
        }
        guard journal.day == journal.today, SessionDebrief.said(log) else { return nil }
        switch SessionDebrief.shared.stage(log, conversation, coach, now: journal.clock()) {
        case .waiting: return ("Your coach is reading your session.", log.id)
        case .ask, .failed: return ("Your debrief is waiting.", log.id)
        case .none, .reply: return nil
        }
    }

    /// What the coach last said today.
    private var coachLine: String? {
        guard let conversation, let last = conversation.messages.last(where: { $0.from == .coach }),
            journal.days.day(containing: last.at) == journal.today
        else { return nil }
        return conversation.lastWords
    }

    var body: some View {
        let sessions = journal.chosen.contains(.training) ? TodaySession.all(journal) : []
        let food = journal.chosen.contains(.food)
        VStack(spacing: HabitTiles.gap) {
            if !sessions.isEmpty || food {
                AdaptiveRow(spacing: HabitTiles.gap) {
                    if let first = sessions.first { TodaySessionCard(session: first) }
                    if food { TodayProteinLine() }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(sessions.dropFirst().enumerated()), id: \.offset) { _, session in TodaySessionCard(session: session) }
            let debrief = debrief(sessions)
            if journal.chosen.contains(.training), let line = debrief?.line ?? (journal.day == journal.today ? coachLine : nil) {
                Button {
                    if let debrief { navigator.start(.sessionFeedback(logID: debrief.logID)) } else { navigator.openCoach() }
                } label: {
                    HStack(alignment: .top, spacing: Space.s) {
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text("Your coach").type(TypeScale.bodyS, .muted)
                            Text(line).type(TypeScale.body).lineLimit(2).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                    .todayTile()
                }
                .buttonStyle(SkinPress(.card))
                .accessibilityElement(children: .combine)
                .accessibilityHint(debrief == nil ? "Opens your coach" : "Opens your debrief")
            }
            if journal.day == journal.today, journal.partnerID != nil, let tonight = journal.tonight, !tonight.eaten { TonightTile(tonight: tonight) }
        }
    }
}

/// The household's dinner, all day: what it is, who cooks, and what to use first.
private struct TonightTile: View {
    let tonight: Tonight
    @State private var busy = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let mine = tonight.cooks.contains(journal.uid)
        AdaptiveRow(spacing: Space.s) {
            Button { navigator.open(.recipe(planID: tonight.planID, mealID: tonight.ref.id)) } label: {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(["Tonight", tonight.meal.time].compactMap { $0 }.joined(separator: ", ")).type(TypeScale.bodyS, .muted)
                    Text(tonight.meal.name).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                    Text(cook).type(TypeScale.bodyS, .muted)
                    if !tonight.useFirst.isEmpty {
                        Text("Use first: \(tonight.useFirst.prefix(3).map(\.item.name).joined(separator: ", "))").type(TypeScale.bodyS, .muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.card))
            .accessibilityHint("Shows the recipe")
            if !mine {
                NeedAnswerButton("I\u{2019}ll cook") {
                    busy = true
                    Task {
                        await journal.runPlan(MealPlanSetCook.self, .init(planID: tonight.planID, mealID: tonight.ref.id, cooks: [journal.uid]))
                        busy = false
                    }
                }
                .frame(maxWidth: 120)
                .disabled(busy)
            }
        }
        .todayTile()
    }

    private var cook: String {
        switch tonight.cooks.count {
        case 0: "Nobody has said they\u{2019}ll cook"
        case 1: tonight.cooks[0] == journal.uid ? "You\u{2019}re cooking" : "\(journal.memberName(tonight.cooks[0])) is cooking"
        default: "You\u{2019}re both cooking"
        }
    }
}

extension View {
    /// A tile on Today, filling its share of the row.
    func todayTile() -> some View {
        padding(Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .frame(minHeight: Sizes.hitTarget)
            .card(.tile)
    }
}
