import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// What a reply asked, with what has been answered; the rest is answered a page each.
struct QuestionsCard: View {
    let texts: [String]
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal

    static func draws(_ block: CoachBlock) -> Bool {
        if case .receipt(_, _, false) = block.kind { block.did?.tool == CoachAskQuestion.id.rawValue } else { false }
    }

    var body: some View {
        let intake = journal.appState.intake, open = journal.openQuestions
        CoachCard {
            Text(texts.count == 1 ? "A question for you" : "\(texts.count) questions for you").type(TypeScale.label, .muted)
            VStack(alignment: .leading, spacing: Space.m) {
                ForEach(Array(texts.enumerated()), id: \.offset) { _, text in
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(text).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
                        if let q = intake.coachQuestions.last(where: { $0.text == text }), let given = intake.answers.first(where: { $0.id == q.id }) {
                            Text(IntakeItem(q).words(given.answer) ?? "Skipped").type(TypeScale.body, .muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if open.contains(where: { texts.contains($0.text) }) {
                Pill("Answer", filled: true) { conversation.open(.flow(.coachQuestions)) }
            }
        }
    }
}

/// The coach's grade for a week, its praise and what it would have them buy, each drawn from the receipt of the action that
/// kept it. Taken back, it is a receipt again.
struct BookCard: View {
    let block: CoachBlock
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @Environment(\.openURL) private var openURL
    @State private var busy = false

    static func draws(_ block: CoachBlock) -> Bool {
        guard case .receipt(let words, _, false) = block.kind, !words.hasPrefix(ChangeRow.undone) else { return false }
        return [CoachGradeWeek.id, CoachCommend.id, CoachSuggestPurchase.id].contains { $0.rawValue == block.did?.tool }
    }

    var body: some View {
        switch block.did?.tool {
        case CoachGradeWeek.id.rawValue: if let i = read(CoachGradeWeek.Input.self) { grade(i) }
        case CoachCommend.id.rawValue: if let i = read(CoachCommend.Input.self) { praise(i) }
        case CoachSuggestPurchase.id.rawValue: if let i = read(CoachSuggestPurchase.Input.self) { purchase(i) }
        default: EmptyView()
        }
    }

    private func read<T: Decodable>(_ type: T.Type) -> T? { block.did.flatMap { FoodCoach.decode(type, $0.input) } }

    private func grade(_ i: CoachGradeWeek.Input) -> some View {
        CoachCard {
            HStack(alignment: .center, spacing: Space.l) {
                Text(i.grade).type(TypeScale.displayXL)
                Text(DayKey(parsing: i.week).map { "Week of \(journal.dayWords($0))" } ?? "").type(TypeScale.label, .muted)
            }
            .accessibilityElement(children: .combine)
            Text(i.text).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
            undo("grade")
        }
    }

    private func praise(_ i: CoachCommend.Input) -> some View {
        CoachCard {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Commended").type(TypeScale.label, .muted)
                Text(i.title).type(TypeScale.displayM).fixedSize(horizontal: false, vertical: true)
            }
            Text(i.text).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func purchase(_ i: CoachSuggestPurchase.Input) -> some View {
        let kept = journal.coachState.purchases.last { $0.suggestion.item == i.item }
        let page = i.url.flatMap(URL.init(string:))
        return CoachCard {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("To buy").type(TypeScale.label, .muted)
                Text(i.item).type(TypeScale.displayM).fixedSize(horizontal: false, vertical: true)
                Text([cost(i), page?.host()?.replacingOccurrences(of: "www.", with: "")].compactMap(\.self).joined(separator: " · "))
                    .type(TypeScale.body, .muted)
            }
            Text(i.why).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
            switch kept?.status {
            case .bought: Text("Bought").type(TypeScale.body, .muted)
            case .declined: Text("Not buying").type(TypeScale.body, .muted)
            default:
                AdaptiveRow(spacing: Space.l) {
                    if let page { Pill("See it", filled: false) { openURL(page) } }
                    if let kept {
                        QuietButton("Bought it") { answer(kept.id, true, i.item) }
                        QuietButton("No") { answer(kept.id, false, i.item) }
                    }
                }
                .disabled(busy)
            }
        }
    }

    private func cost(_ i: CoachSuggestPurchase.Input) -> String {
        func money(_ x: Double) -> String {
            x.formatted(.currency(code: i.currency).locale(journal.locale).precision(.fractionLength(x == x.rounded() ? 0 : 2)))
        }
        return i.price.map(money) ?? (i.costLow == i.costHigh ? money(Double(i.costLow)) : "\(money(Double(i.costLow))) to \(money(Double(i.costHigh)))")
    }

    /// Bought, the coach is told, so what it adds goes into their kit and their plan.
    private func answer(_ id: String, _ bought: Bool, _ item: String) {
        busy = true
        Task {
            await journal.run(PurchaseMark.self, .init(purchaseId: id, bought: bought), via: .coach)
            // The coach is sent what the listener holds, and must read this as answered.
            for _ in 0..<20 where journal.coachState.purchases.contains(where: { $0.id == id && $0.status == .open }) {
                try? await Task.sleep(for: .milliseconds(50))
            }
            busy = false
            if bought { await conversation.send("I bought it: \(item)") }
        }
    }

    @ViewBuilder private func undo(_ what: String) -> some View {
        if conversation.canTakeBack(block) {
            QuietButton("Undo") {
                busy = true
                Task {
                    await conversation.takeBack([block])
                    busy = false
                }
            }
            .disabled(busy)
            .accessibilityLabel("Undo the \(what)")
        }
    }
}
