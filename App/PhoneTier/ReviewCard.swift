import Actions
import Kit
import SwiftUI

/// The editable card of what was read when a phrase was not read whole: a row per `ReviewItem` to tick or change,
/// then "Save ticked". `save` gets the rows as left.
struct ReviewCard: View {
    let heard: String
    let items: [ReviewItem]
    let save: ([ReviewItem]) -> Void

    @State private var rows: [ReviewItem]
    @State private var saved = false
    @Environment(\.look) private var look

    init(heard: String, items: [ReviewItem], save: @escaping ([ReviewItem]) -> Void) {
        self.heard = heard
        self.items = items
        self.save = save
        _rows = State(initialValue: items)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach($rows) { $row in
                if case .unread = row.kind {
                    Text(row.line).type(TypeScale.bodyS, .muted).fixedSize(horizontal: false, vertical: true)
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
