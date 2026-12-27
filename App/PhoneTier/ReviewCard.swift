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
                        if row.ticked, changing || row.asksHowMany { CountStepper(row: $row) }
                        if row.ticked, changing { EntryChanges(row: $row) }
                    }
                }
            }
            PrimaryButton(saved ? "Saved" : saveWords, enabled: !saved && rows.contains(where: \.ticked)) {
                saved = true
                save(rows)
            }
            if !saved, !changing, rows.contains(where: { $0.ticked && $0.quantity != nil }) {
                QuietButton("Change something") { changing = true }.frame(maxWidth: .infinity)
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

/// Which habit an entry's row is, and when it was.
private struct EntryChanges: View {
    @Binding var row: ReviewItem
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        if case .entry(let input) = row.kind {
            AdaptiveRow(spacing: Space.s) {
                Menu {
                    ForEach(journal.activeHabits.filter { !$0.locked }, id: \.id) { habit in
                        Button(habit.name) { set { $0.habitId = habit.id } }
                    }
                } label: {
                    HStack(spacing: Space.xs) {
                        HabitDot(slot: journal.slot(of: input.habitId))
                        Text(journal.habit(input.habitId)?.name ?? "").type(TypeScale.label)
                        Image(systemName: "chevron.up.chevron.down").type(TypeScale.bodyS, .muted)
                    }
                    .frame(minHeight: Sizes.hitTarget)
                }
                .accessibilityLabel("Habit, \(journal.habit(input.habitId)?.name ?? "")")
                Spacer(minLength: 0)
                DatePicker(
                    "When", selection: Binding(get: { input.at ?? journal.clock() }, set: { at in set { $0.at = at } }),
                    in: ...journal.clock(), displayedComponents: [.date, .hourAndMinute]
                )
                .labelsHidden()
                .tint(look.palette.accent.color)
                .environment(\.timeZone, journal.timeZone)
            }
        }
    }

    private func set(_ change: (inout EntryLog.Input) -> Void) {
        guard case .entry(var input) = row.kind else { return }
        change(&input)
        row.kind = .entry(input)
        // What was learned belonged to the habit it was read as.
        row.learn = nil
    }
}

/// How many of the habit a row counts; nothing for a row no habit counts.
struct CountStepper: View {
    @Binding var row: ReviewItem

    var body: some View {
        if row.quantity != nil {
            AmountStepper(
                value: Binding(get: { row.quantity ?? 1 }, set: { row.quantity = $0 }), unit: "", in: 0.5...99, step: 0.5, compact: true)
        }
    }
}

extension ReviewItem {
    /// How many of its habit the row counts; more of a drink is more food.
    var quantity: Double? {
        get {
            switch kind {
            case .entry(let input): input.quantity
            case .meal(let input): input.counted?.count.quantity
            default: nil
            }
        }
        set {
            guard let newValue else { return }
            switch kind {
            case .entry(var input):
                input.quantity = newValue
                kind = .entry(input)
            case .meal(let input): kind = .meal(input.counted(newValue))
            default: break
            }
        }
    }
}
