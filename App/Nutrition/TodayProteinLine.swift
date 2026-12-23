import Engine
import Kit
import Store
import SwiftUI

/// The day's protein against the aim, as a tile on Today; it opens the day's food.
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
        Button { navigator.open(.foodDay(day)) } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    AppIcon(.food, size: Sizes.tabIcon).foregroundStyle(look.color(.muted))
                    Spacer(minLength: Space.xs)
                    Text("Protein").type(TypeScale.bodyS, .muted)
                }
                HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                    Text(eaten ?? "–").type(TypeScale.monoL).fontWeight(.bold)
                    Text("/ \(target)").type(TypeScale.monoM, .muted)
                }
                Spacer(minLength: 0)
                ProteinBar(share: (protein ?? 0) / Double(max(aim.low, 1)))
            }
            .todayTile()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(eaten.map { "Protein: \($0) of \(target)" } ?? "Protein: none logged, aim \(target)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("today.protein")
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
