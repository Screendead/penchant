import Engine
import Kit
import Store
import SwiftUI

/// Today's protein against the aim, under the habit rows; it opens the day's food.
struct TodayProteinLine: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let day = journal.day
        ProteinMeter(food: journal.foodDay(day), aim: journal.mealGuide.aim) { navigator.open(.foodDay(day)) }
            .padding(.top, Space.xxl)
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
                GeometryReader { bar in
                    ZStack(alignment: .leading) {
                        Capsule().fill(look.palette.line.color)
                        Capsule()
                            .fill(look.palette.text.color)
                            .frame(width: bar.size.width * min((protein ?? 0) / Double(max(aim.low, 1)), 1))
                    }
                }
                .frame(height: 8)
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
