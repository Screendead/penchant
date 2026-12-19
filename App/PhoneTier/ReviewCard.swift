import Actions
import Kit
import SwiftUI

/// The editable card of what was read when a phrase was not read whole: a row per `ReviewItem` to tick or change,
/// then "Save ticked". A word taken for an unknown habit offers the person's habits; `pick` gives the rows again with
/// that word read as the one picked. `save` gets the rows as left.
struct ReviewCard: View {
    let heard: String
    let items: [ReviewItem]
    let pick: (([ReviewItem], String, String) -> [ReviewItem])?
    let save: ([ReviewItem]) -> Void

    @State private var rows: [ReviewItem]
    @State private var saved = false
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
                    VStack(alignment: .leading, spacing: Space.xs) {
                        ChoiceRow(row.line, selected: row.ticked) { row.ticked.toggle() }
                        if row.ticked, case .entry(let input) = row.kind {
                            AmountStepper(
                                value: Binding(
                                    get: { input.quantity },
                                    set: { q in
                                        var next = input
                                        next.quantity = q
                                        row.kind = .entry(next)
                                    }),
                                unit: "", in: 0.5...99, step: input.quantity < 1 ? 0.5 : 1)
                        }
                    }
                }
            }
            PrimaryButton(saved ? "Saved" : "Save ticked", enabled: !saved && rows.contains(where: \.ticked)) {
                saved = true
                save(rows)
            }
        }
        .padding(Space.l)
        .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.card)))
        .overlay(RoundedRectangle(cornerRadius: look.corner(Radius.card)).strokeBorder(look.palette.line.color, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(heard)
    }
}
