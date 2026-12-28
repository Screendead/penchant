import Actions
import Kit
import Store
import SwiftUI

/// One thing to log or choose again.
struct FoodChoice: Identifiable {
    let id: String
    let name: String
    /// Other words it is found by: its brand.
    var also: String? = nil
    /// "500 ml · 235 kcal".
    let detail: String
    /// The habits it counts as.
    var counts: [String] = []
    var picked: Bool? = nil
    /// A tap opens its page.
    var opens = false
    let act: () -> Void
    /// Where a tap logs at once, a hold opens how much.
    var amount: (() -> Void)? = nil
}

extension JournalModel {
    /// Every saved food, the last had first, at the amount it was last had in.
    func savedChoices(picked: String? = nil, _ act: @escaping (FoodAmount) -> Void) -> [FoodChoice] {
        byLast(coachState.foods.reversed().map { food in
            let a = usualAmount(of: food)
            return (derived.lastHad.value[food.key]?.at, choice(a, picked: picked) { act(a) })
        })
    }

    func choice(_ a: FoodAmount, picked: String? = nil, _ act: @escaping () -> Void) -> FoodChoice {
        FoodChoice(
            id: "food-\(a.food.key)", name: a.food.name, detail: [size(a), figures(a)].filter { !$0.isEmpty }.joined(separator: " · "),
            counts: a.food.counts?.habits.map(\.habit) ?? [], picked: picked.map { CoachState.Food.key($0) == a.food.key }, act: act)
    }

    /// The last had first, what is not in the log after, each kept in its order where two are the same.
    func byLast(_ all: [(at: Int64?, choice: FoodChoice)]) -> [FoodChoice] {
        all.enumerated().sorted { a, b in
            let x = a.element.at ?? .min, y = b.element.at ?? .min
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element.choice)
    }
}

/// Foods known already, a row and a tap each. `search` narrows them by name.
struct FoodRows: View {
    let choices: [FoodChoice]
    var search = ""

    var body: some View {
        let words = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = words.isEmpty ? choices : choices.filter { "\($0.also ?? "") \($0.name)".localizedStandardContains(words) }
        if !found.isEmpty {
            LazyVStack(spacing: ChoiceRow.gap) { ForEach(found) { FoodRow(choice: $0) } }
        }
    }
}

private struct FoodRow: View {
    let choice: FoodChoice
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if let amount = choice.amount {
            TapOrHold(tap: choice.act, hold: amount) { row($0).accessibilityHint("Logs it now") }
        } else {
            row(choice.act)
        }
    }

    private func row(_ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: Space.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.name).type(TypeScale.rowTitle)
                    Text(choice.detail).type(TypeScale.bodyS, .muted)
                    CountMarks(habits: choice.counts)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Space.xs)
                if choice.picked == true { look.dot.fill(look.palette.accent.color).frame(width: 22, height: 22).accessibilityHidden(true) }
                if choice.opens { Chevron() }
                if choice.amount != nil {
                    AppIcon(.add, size: Space.l).foregroundStyle(look.palette.text.color)
                        .frame(width: Sizes.pillHeight - Space.s, height: Sizes.pillHeight - Space.s)
                        .background(look.raised(look.palette.surface), in: look.dot)
                        .overlay { if !look.skin.drawsEdge(.roundButton) { look.dot.strokeBorder(look.palette.line.color, lineWidth: 1) } }
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, Space.l)
            .padding(.trailing, choice.amount == nil ? Space.l : Space.m)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.linkRow))
        .accessibilityAddTraits(choice.picked == true ? .isSelected : [])
        .card(.tile)
    }
}

/// What something counts as: each habit's dot, how much of it where that is known, and its name in its own colour. Takes no
/// room with none.
struct CountMarks: View {
    let counts: [(habit: String, amount: Double?)]
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    init(habits: [String]) { counts = habits.map { ($0, nil) } }
    init(_ amounts: [CoachState.HabitAmount]) { counts = amounts.map { ($0.habit, $0.amount) } }

    var body: some View {
        let shown = counts.compactMap { c in journal.habit(c.habit).map { (habit: $0, words: c.amount.map { "\(journal.number($0)) " } ?? "") } }
        if !shown.isEmpty {
            WordFlow(spacing: Space.s) {
                ForEach(shown, id: \.habit.id) { habit, words in
                    let slot = journal.slot(of: habit.id)
                    HStack(spacing: Space.xxs) {
                        HabitDot(slot: slot, diameter: 9)
                        Text(words + habit.name).foregroundStyle(look.habitInk(slot: slot)).type(TypeScale.bodyS.weighing(500))
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Counts as \(shown.map { $0.words + $0.habit.name }.joined(separator: ", "))")
        }
    }
}
