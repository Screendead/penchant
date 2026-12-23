import Engine
import Kit
import Store
import SwiftUI

/// The day's food as a tile on Today: protein against the aim, with energy and caffeine beside it when known. It
/// opens the day's food.
struct TodayProteinLine: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        let day = journal.day
        let food = journal.foodDay(day)
        let aim = journal.mealGuide.aim
        let protein = food.totals[.proteinG]
        let target = "\(aim.rough ? "~" : "")\(aim.low) g"
        let eaten = protein.map { "\(food.estimated.contains(.proteinG) ? "~" : "")\(Int($0.rounded()))" }
        let beside = [
            food.totals[.kcal].map { "\(food.estimated.contains(.kcal) ? "~" : "")\(journal.number($0.rounded())) kcal" },
            caffeine(food).map { "\(journal.number($0.rounded())) mg caffeine" },
        ].compactMap { $0 }
        Button { navigator.open(.foodDay(day)) } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                    AppIcon(.food, size: Space.l).foregroundStyle(look.color(.muted))
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                    Text(eaten ?? "0").type(TypeScale.monoL, eaten == nil ? .muted : .text).fontWeight(.bold)
                    Text("/ \(target) protein").type(TypeScale.bodyS, .muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                ProteinBar(share: (protein ?? 0) / Double(max(aim.low, 1)))
                if !beside.isEmpty {
                    WordFlow(spacing: Space.xs) { ForEach(beside, id: \.self) { Text($0).type(TypeScale.bodyS) } }
                }
            }
            .todayTile()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ([eaten.map { "Protein: \($0) of \(target)" } ?? "Protein: none logged, aim \(target)"] + beside).joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("today.protein")
    }

    /// The day's caffeine from its meals and from the habits that have a caffeine strength; nil with neither.
    private func caffeine(_ food: FoodDay) -> Double? {
        var total = food.totals[.caffeineMg]
        for entry in journal.entries(on: journal.day) {
            guard let strength = journal.habit(entry.viceID)?.strength, strength.unit == .mg,
                let mg = FigureStrength(strength).of(HabitUse(entry: entry))
            else { continue }
            total = (total ?? 0) + mg
        }
        return total
    }
}

private struct ProteinBar: View {
    let share: Double
    @Environment(\.look) private var look

    var body: some View {
        GeometryReader { bar in
            ZStack(alignment: .leading) {
                Capsule().fill(look.palette.line.color)
                Capsule().fill(look.palette.text.color).frame(width: bar.size.width * min(max(share, 0), 1))
            }
        }
        .frame(height: Space.xs)
    }
}

/// "Protein" and "62 of 120 g" over a bar; a day with no protein figure says so rather than 0.
struct ProteinMeter: View {
    let food: FoodDay
    let aim: ProteinAim
    let action: () -> Void
    @Environment(\.look) private var look

    var body: some View {
        let protein = food.totals[.proteinG]
        Button(action: action) {
            VStack(alignment: .leading, spacing: Space.xs) {
                AdaptiveRow(spacing: Space.xs) {
                    Text("Protein").type(TypeScale.body, .muted)
                    Spacer(minLength: 0)
                    Text(figures(protein)).type(TypeScale.monoM, .text)
                }
                ProteinBar(share: (protein ?? 0) / Double(max(aim.low, 1)))
            }
            .frame(minHeight: Sizes.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Protein: \(figures(protein))")
        .accessibilityAddTraits(.isButton)
    }

    private func figures(_ protein: Double?) -> String {
        let target = "\(aim.rough ? "~" : "")\(aim.low) g"
        guard let protein else { return "Not known, aim \(target)" }
        return "\(food.estimated.contains(.proteinG) ? "~" : "")\(Int(protein.rounded())) of \(target)"
    }
}
