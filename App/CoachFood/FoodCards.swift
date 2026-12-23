import Actions
import Engine
import Kit
import Store
import SwiftUI

/// A logged meal in the conversation: what it came to, and where it leaves the day's protein.
struct MealCard: View {
    let mealID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        if let meal = journal.meals.first(where: { $0.id == mealID })?.meal, let day = DayKey(parsing: meal.day) {
            let when = [day == journal.today ? nil : journal.dayWords(day), meal.time].compactMap { $0 }.joined(separator: ", ")
            Button {
                navigator.start(.mealEdit(id: mealID))
            } label: {
                VStack(alignment: .leading, spacing: Space.m) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        if !when.isEmpty { Text(when).type(TrainType.eyebrow, .muted).textCase(.uppercase) }
                        Text(meal.text).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                    }
                    MealFigures(kcal: total(meal, .kcal), protein: total(meal, .proteinG))
                    ProteinRangeBar(day: ProteinDay(food: journal.foodDay(day), aim: journal.mealGuide.aim))
                }
                .padding(Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the meal")
        }
    }

    private func total(_ meal: Meal, _ n: Nutrient) -> Double? {
        let given = meal.items.compactMap { $0.nutrients.values[n] }
        return given.isEmpty ? nil : given.reduce(0, +)
    }
}

/// "355 kcal   18 g protein", large.
struct MealFigures: View {
    let kcal: Double?
    let protein: Double?
    @Environment(JournalModel.self) private var journal

    var body: some View {
        AdaptiveRow(spacing: Space.xl) {
            if let kcal { figure(kcal, "kcal") }
            if let protein { figure(protein, "g protein") }
            if kcal == nil && protein == nil { Text("Figures not known").type(TypeScale.body, .muted) }
        }
    }

    private func figure(_ value: Double, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            Text(journal.number(value.rounded())).type(TypeScale.displayL)
            Text(unit).type(TypeScale.body, .muted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A planned dinner in the conversation: the dish, what it takes and gives, and Keep or another idea.
struct PlanDayCard: View {
    let id: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(ConversationModel.self) private var conversation
    @State private var busy = false
    @State private var refused: String?

    var body: some View {
        if case .day(let day, let inputs)? = MealPlanning.waiting[id] {
            VStack(alignment: .leading, spacing: Space.l) {
                ForEach(Array(inputs.enumerated()), id: \.offset) { _, input in
                    let dish = input.dish
                    Button {
                        navigator.start(.planDay(id: id))
                    } label: {
                        VStack(alignment: .leading, spacing: Space.s) {
                            Text("\(input.slot == "dinner" ? "" : input.slot + ", ")\(journal.longDayWords(day))").type(TrainType.eyebrow, .muted)
                                .textCase(.uppercase)
                            Text(dish.name).type(TypeScale.displayM).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: Space.s) {
                                Chip("\(dish.minutes) min")
                                Chip(dish.servings == 1 ? "Serves 1" : "Serves \(dish.servings)")
                            }
                            MealFigures(kcal: dish.per["kcal"], protein: dish.per["proteinG"])
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the recipe")
                }
                if let refused { Text(refused).type(TypeScale.body, .danger) }
                AdaptiveRow(spacing: Space.l) {
                    Pill("Keep", filled: true) {
                        busy = true
                        Task {
                            refused = await conversation.keepPlanDay(id)
                            busy = false
                        }
                    }
                    QuietButton("Another idea") { conversation.anotherPlanDay(id) }
                }
                .disabled(busy)
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(.pane)
        }
    }
}
