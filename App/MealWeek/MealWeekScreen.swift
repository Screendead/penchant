import Engine
import Kit
import Store
import SwiftUI

/// Food › Week: this week's plan, a day a row, with Shopping and the week's shops under it.
struct MealWeekScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Food", back: { navigator.back() }) {
            let today = journal.today
            let plan = journal.mealPlan(weekOf: today)
            Text("This week").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<7, id: \.self) { offset in
                    let day = today.monday.adding(days: offset)
                    let dinner = plan?.value.days.first { $0.day == day.text }?.meals.first { $0.slot == .dinner }
                    LinkRow(
                        dinner?.name ?? "Nothing planned", lead: MealWeekWords.weekdays[offset],
                        value: dinner?.made != nil ? "Had" : nil, ink: dinner == nil ? .muted : .text
                    ) {
                        if let plan, let dinner {
                            let ref = PlannedMealRef(week: plan.value.weekStart, day: day.text, slot: .dinner, name: dinner.name)
                            navigator.open(.recipe(planID: plan.id, mealID: ref.id))
                        } else {
                            navigator.start(.planSlot(day: day, slot: MealSlot.dinner.rawValue))
                        }
                    }
                }
            }
            .padding(.top, Space.xl)
            VStack(alignment: .leading, spacing: 0) {
                LinkRow("Shopping") { navigator.open(.shopping) }
                if plan != nil { LinkRow("Who cooks and when") { navigator.start(.dinners(week: today.monday)) } }
            }
            .padding(.top, Space.xxl)
            ShopsLine().padding(.top, Space.l)
        }
    }
}

enum MealWeekNeeds {
    /// `.tonight` joins once its page logs the meal and takes the kitchen.
    static let built: Set<NeedKind> = []
}

enum MealWeekWords {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
}

/// What to have in one slot, by hand: dishes you've had, saved foods, or a name.
struct PlanSlotFlow: View {
    let day: DayKey
    let slot: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage("What's for dinner?", eyebrow: journal.longDayWords(day), leave: FlowAction("Close") { navigator.endFlow() }) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("Dishes you've had") {}
                ChoiceRow("Saved foods") {}
                ChoiceRow("Type a name") {}
            }
        }
    }
}

/// The Tonight Need's page: the dish, "I had this", "Had something else".
struct TonightPage: View {
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.walkThroughStep) private var step

    var body: some View {
        FlowPage(
            journal.tonight?.meal.name ?? "Nothing planned", eyebrow: "Tonight", page: step?.page ?? 0, of: step?.pages ?? 1,
            back: step?.back, leave: WalkThroughStep.leave(step, done: done), secondary: step?.more
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("I had this") {}
                ChoiceRow("Had something else", quiet: true) {}
            }
        }
    }
}
