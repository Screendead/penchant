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
    let act: () -> Void
    /// Opens how much, where a tap logs at once.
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
        HStack(spacing: 0) {
            Button(action: choice.act) {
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
                }
                .padding(.leading, Space.l)
                .padding(.trailing, choice.amount == nil ? Space.l : 0)
                .padding(.vertical, Space.s)
                .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.linkRow))
            .accessibilityAddTraits(choice.picked == true ? .isSelected : [])
            .accessibilityHint(choice.amount == nil ? "" : "Logs it now")
            if let amount = choice.amount {
                Button(action: amount) {
                    AppIcon(.back, size: Space.m).scaleEffect(x: -1).foregroundStyle(look.palette.muted.color)
                        .frame(width: Sizes.hitTarget + Space.s).frame(minHeight: ChoiceRow.height).contentShape(Rectangle())
                }
                .buttonStyle(SkinPress(.linkRow))
                .accessibilityLabel("\(choice.name), how much")
            }
        }
        .card(.tile)
    }
}

/// What something counts as: each habit's dot and name. Takes no room with none.
struct CountMarks: View {
    let habits: [String]
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let shown = habits.compactMap(journal.habit)
        if !shown.isEmpty {
            WordFlow(spacing: Space.s) {
                ForEach(shown, id: \.id) { habit in
                    HStack(spacing: Space.xxs) {
                        HabitDot(slot: journal.slot(of: habit.id), diameter: 9)
                        Text(habit.name).type(TypeScale.bodyS, .muted)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Counts as \(shown.map(\.name).joined(separator: ", "))")
        }
    }
}
