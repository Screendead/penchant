import Actions
import Kit
import Store
import SwiftUI

/// One saved food: where its figures are from, all of them per 100 and per serving, what it counts as, and the ways to correct
/// or delete it.
struct SavedFoodScreen: View {
    let name: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var deleting = false

    var body: some View {
        Page("Saved foods", back: { navigator.back() }) {
            if let food = journal.coachState.food(named: name) {
                content(food)
            } else {
                Text("That food isn't saved any more.").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
            }
        }
    }

    @ViewBuilder private func content(_ food: CoachState.Food) -> some View {
        Text(food.name).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
        Text(about(food)).type(TypeScale.body, .muted).padding(.top, Space.xs)
        let first = food.weightless ? "Serving" : "100 \(food.unit.rawValue)"
        let serving = food.weightless ? nil : food.serving.map { "\(journal.number($0)) \(food.unit.rawValue)" }
        let served = food.weightless ? nil : food.nutrientsFor(1, .serving)
        let known = NutrientNames.order.filter { food.per100.values[$0] != nil }
        if !known.isEmpty {
            RowCard {
                FigureLine(name: "", first: first, second: serving, heading: true)
                ForEach(known, id: \.self) { n in
                    FigureLine(
                        name: NutrientNames.name(n), first: figure(n, food.per100.values[n] ?? 0, food), second: served.map { figure(n, $0.values[n] ?? 0, food) })
                }
            }
            .padding(.top, Space.l)
        }
        if let batch = food.batch, !batch.items.isEmpty {
            RowGroup("What went in") {
                ForEach(Array(batch.items.enumerated()), id: \.offset) { _, item in
                    FigureLine(name: item.name, first: "\(journal.number(item.amount)) \(item.unit.rawValue)", second: nil)
                }
            }
        }
        RowCard {
            // Counts and figures are in g, which a batch kept by its portions has none of.
            if !food.weightless {
                CountsRow(food: food) { navigator.start(.foodCounts(food: food.name)) }
                LinkRow("Correct the figures") { navigator.start(.foodEdit(id: food.name)) }
            }
            LinkRow("Delete this food", ink: .danger, chevron: false) { deleting = true }
        }
        .padding(.top, Space.xl)
        .asks("Delete \(food.name)?", isPresented: $deleting, AskAnswer("Delete", danger: true) { delete(food) })
    }

    /// "Brand · From the label, 3 Dec 2026 · Pack 500 ml".
    private func about(_ food: CoachState.Food) -> String {
        let day = journal.days.day(containing: Date(timeIntervalSince1970: Double(food.atMs) / 1000))
        let from = food.batch != nil ? "A batch you cooked" : food.source == .estimate ? "An estimate" : "From the label"
        let made = food.batch.map { b in
            [b.madeG.map { "Made \(journal.number($0)) g" }, b.servings.map { "\($0) serving\($0 == 1 ? "" : "s")" }].compactMap(\.self).joined(separator: ", ")
        }
        return [food.brand, "\(from), \(journal.dayWords(day))", made, food.batch == nil ? food.pack.map { "Pack \(journal.number($0)) \(food.unit.rawValue)" } : nil]
            .compactMap(\.self).joined(separator: " · ")
    }

    private func figure(_ n: Nutrient, _ v: Double, _ food: CoachState.Food) -> String {
        "\(food.source == .estimate ? "~" : "")\(journal.number(v < 10 ? (v * 100).rounded() / 100 : (v * 10).rounded() / 10)) \(NutrientNames.unit(n))"
    }

    private func delete(_ food: CoachState.Food) {
        Task { if await journal.run(FoodDelete.self, .init(food: food.name), confirmed: true)?.outcome == .applied { navigator.back() } }
    }
}

/// "What it counts as", then "500 ml is" over each habit's mark, and which it is the usual for.
private struct CountsRow: View {
    let food: CoachState.Food
    let action: () -> Void
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let usual = journal.coachState.usuals.filter { CoachState.Food.key($0.usual.food) == food.key }.compactMap { journal.habit($0.habit)?.name }
        Button(action: action) {
            HStack(spacing: Space.s) {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("What it counts as").type(TypeScale.cardRow)
                    if let counts = food.counts, !counts.habits.isEmpty {
                        Text("\(journal.number(counts.size)) \(food.unit.rawValue) is").type(TypeScale.bodyS, .muted)
                        CountMarks(counts.habits)
                    } else {
                        Text(food.counts == nil ? "Not asked yet" : "None of your habits").type(TypeScale.bodyS, .muted)
                    }
                    if !usual.isEmpty { Text("Your usual for \(usual.joined(separator: ", "))").type(TypeScale.bodyS, .muted) }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Chevron()
            }
            .padding(.vertical, Space.m)
        }
        .rowPress()
        .rowRule()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A nutrient, per 100 and per serving.
private struct FigureLine: View {
    let name: String
    let first: String
    let second: String?
    var heading = false

    var body: some View {
        AdaptiveRow(spacing: Space.s) {
            Text(name).type(TypeScale.body).frame(maxWidth: .infinity, alignment: .leading).layoutPriority(1)
            Text(first).type(heading ? TypeScale.bodyS : TypeScale.monoM, heading ? .muted : .text).frame(minWidth: 84, alignment: .trailing)
            if let second { Text(second).type(heading ? TypeScale.bodyS : TypeScale.monoM, heading ? .muted : .text).frame(minWidth: 84, alignment: .trailing) }
        }
        .padding(.vertical, Space.s)
        .accessibilityElement(children: .combine)
    }
}
