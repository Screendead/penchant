import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Under the habits: the day's sessions when Training is on, or on a day with none what comes next; the day's food when
/// Food is on; and in a household, tonight's dinner.
struct TodayTiles: View {
    @Environment(JournalModel.self) private var journal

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
            .buttonStyle(.plain)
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
