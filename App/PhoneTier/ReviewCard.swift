import Actions
import Kit
import SwiftUI

/// The editable card of what was read when a phrase was not read whole: a row per `ReviewItem` to tick or change,
/// then Save. A word taken for an unknown habit offers the person's habits; `pick` gives the rows again with
/// that word read as the one picked. `save` gets the rows as left.
struct ReviewCard: View {
    let heard: String
    let items: [ReviewItem]
    let pick: (([ReviewItem], String, String) -> [ReviewItem])?
    let save: ([ReviewItem]) -> Void

    @State private var rows: [ReviewItem]
    @State private var saved = false
    @State private var changing = false
    @Environment(\.look) private var look
    @Environment(JournalModel.self) private var journal

    init(
        heard: String, items: [ReviewItem], pick: (([ReviewItem], String, String) -> [ReviewItem])? = nil,
        save: @escaping ([ReviewItem]) -> Void
    ) {
        self.heard = heard
        self.items = items
        self.pick = pick
        self.save = save
        _rows = State(initialValue: items)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach($rows) { $row in
                if case .unread(_, let word) = row.kind {
                    Text(row.line).type(TypeScale.bodyS, .muted).fixedSize(horizontal: false, vertical: true)
                    if let word, let pick, !saved {
                        Text("Which habit is “\(word)”?").type(TypeScale.rowTitle).padding(.top, Space.xs)
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(journal.activeHabits.filter { !$0.locked }, id: \.id) { habit in
                                ChoiceRow(habit.name, habitSlot: journal.slot(of: habit.id), quiet: true) {
                                    rows = pick(rows, word, habit.id)
                                }
                                .accessibilityLabel("“\(word)” is \(habit.name)")
                            }
                        }
                    }
                } else {
                    let said = journal.words(row)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        ChoiceRow(said.title, detail: said.detail, selected: row.ticked) { row.ticked.toggle() }
                        if row.ticked, changing || row.asksHowMany, case .entry(let input) = row.kind {
                            AmountStepper(
                                value: Binding(
                                    get: { input.quantity },
                                    set: { q in
                                        var next = input
                                        next.quantity = q
                                        row.kind = .entry(next)
                                    }),
                                unit: "", in: 0.5...99, step: 0.5, compact: true)
                        }
                    }
                }
            }
            PrimaryButton(saved ? "Saved" : saveWords, enabled: !saved && rows.contains(where: \.ticked)) {
                saved = true
                save(rows)
            }
            if !saved, !changing, rows.contains(where: { $0.ticked && !$0.asksHowMany && $0.isEntry }) {
                QuietButton("Change an amount") { changing = true }.frame(maxWidth: .infinity)
            }
        }
        .changes(on: changing)
        .padding(Space.l)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(heard)
    }

    private var saveWords: String {
        let all = rows.filter(\.savable).count, ticked = rows.filter(\.ticked).count
        return switch (ticked, all) {
        case (_, 1): "Save"
        case (2, 2): "Save both"
        case (all, _): "Save all \(all)"
        default: "Save \(ticked)"
        }
    }
}

extension ReviewItem {
    fileprivate var isEntry: Bool { if case .entry = kind { true } else { false } }
}
