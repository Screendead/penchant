import Engine
import Kit
import Store
import SwiftUI

/// Something from training or the coach that waits on the person, beyond what the card at the top asks.
struct WaitingItem: Identifiable, Hashable {
    enum Opens: Hashable { case plan, coach, questions }

    let id: String
    let title: String
    let detail: String?
    let opens: Opens
}

extension JournalModel {
    /// Most pressing first: a promise due by tomorrow, a session owed, the coach's own questions, a week with no plan.
    var waitingItems: [WaitingItem] { derived.waiting.value }

    func makeWaiting() -> [WaitingItem] {
        var out: [WaitingItem] = []
        if chosen.contains(.training) {
            for said in commitmentsSaid where said.status == .open && said.by <= today.adding(days: 1) {
                out.append(WaitingItem(id: "said-\(said.id)", title: said.what, detail: said.stands, opens: .coach))
            }
            for entry in coachState.ledger where derived.ledgerStatus.value[entry.ref] == .owed {
                let day = DayKey(parsing: entry.ref.day).map(nearDayWords) ?? ""
                out.append(WaitingItem(id: "owed-\(entry.ref)", title: "Owed: \(entry.snapshot?.spec.title ?? "a session")", detail: "From \(day)", opens: .plan))
            }
            if coachState.runsPlan, !scheduled(count: 7).contains(where: { $0.plan.kind != .snack }) {
                out.append(WaitingItem(id: "week", title: "Your week isn\u{2019}t planned", detail: nil, opens: .coach))
            }
        }
        if !openQuestions.isEmpty {
            out.append(
                WaitingItem(
                    id: "questions", title: openQuestions.count == 1 ? openQuestions[0].text : "\(openQuestions.count) questions from your coach",
                    detail: openQuestions.count == 1 ? "From your coach" : nil, opens: .questions))
        }
        return out
    }
}

/// Those on Today, a row each, under the day's tiles.
struct WaitingRows: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let items = journal.waitingItems
        if !items.isEmpty {
            VStack(spacing: HabitTiles.gap) {
                ForEach(items.prefix(4)) { item in
                    Button { open(item.opens) } label: {
                        HStack(spacing: Space.s) {
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text(item.title).type(TypeScale.rowTitle).multilineTextAlignment(.leading).lineLimit(2)
                                if let detail = item.detail { Text(detail).type(TypeScale.bodyS, .muted) }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").type(TypeScale.bodyS, .muted).accessibilityHidden(true)
                        }
                        .padding(.horizontal, Space.m)
                        .padding(.vertical, Space.s)
                        .frame(minHeight: Sizes.hitTarget)
                        .card(.tile)
                    }
                    .buttonStyle(SkinPress(.card))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func open(_ opens: WaitingItem.Opens) {
        switch opens {
        case .plan: navigator.show(.training)
        case .coach: navigator.openCoach()
        case .questions: navigator.start(.coachQuestions)
        }
    }
}
