import Engine
import Kit
import Store
import SwiftUI

/// The dinners flow: who is eating, one dinner a page with Keep or Another idea, the dinner time the first time,
/// then the week on one page with Add to calendar.
struct DinnersFlow: View {
    let week: DayKey
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let eaters = (journal.partnerID == nil ? 1 : 2) + journal.children.filter(\.value.eats).count
        FlowPage(
            eaters == 1 ? "Dinner for one" : "\(DinnerWords.count(eaters)) of you are eating", page: 0, of: 4,
            leave: FlowAction("Close") { navigator.endFlow() }, primary: FlowAction("Next") {}
        ) {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(journal.children.filter(\.value.eats), id: \.id) { child in
                    Text(child.value.name).type(TypeScale.rowTitle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

enum DinnerWords {
    static func count(_ n: Int) -> String { ["None", "One", "Two", "Three", "Four", "Five", "Six"][min(max(n, 0), 6)] }

    static func clock(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }
}

/// The one dinner time: asked once before the first week, and changed from Food settings or the household's page.
struct DinnerTimeFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage(
            "When is dinner?", leave: FlowAction("Close") { navigator.endFlow() }, primary: FlowAction("Save") { navigator.endFlow() }
        ) {
            Text(DinnerWords.clock(journal.dinnerMinute ?? DinnerSettings.defaultMinute)).type(TypeScale.displayXL)
        }
    }
}

/// One planned meal: its chips, each person's portion, the ingredients and the steps. A calendar block's link opens
/// it; a phone that cannot open the plan says so.
struct RecipeScreen: View {
    let planID: String
    let mealID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Week", back: { navigator.back() }) {
            if let plan = journal.mealPlan(id: planID), let found = PlannedMealRef.find(mealID, in: plan.value) {
                let extra = journal.mealExtras(planID: planID)?[mealID]
                Text(journal.longDayWords(DayKey(parsing: found.ref.day) ?? journal.today))
                    .type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.top, Space.l)
                Text(found.meal.name).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.s)
                if let tags = extra?.tags, !tags.isEmpty {
                    AdaptiveRow(spacing: Space.xs) { ForEach(tags, id: \.self) { Chip($0) } }.padding(.top, Space.m)
                }
                if let portions = extra?.portions, !portions.isEmpty {
                    Text(portions.map { "\(journal.memberName($0.who)) \(journal.number($0.grams)) g" }.joined(separator: " · "))
                        .type(TypeScale.body, .muted).padding(.top, Space.l)
                }
                VStack(alignment: .leading, spacing: Space.xs) {
                    ForEach(found.meal.ingredients, id: \.name) { i in
                        Text(i.unit == .item ? "\(journal.number(i.amount)) \(i.name)" : "\(journal.number(i.amount)) \(i.unit.rawValue) \(i.name)")
                            .type(TypeScale.bodyL)
                    }
                }
                .padding(.top, Space.xl)
                VStack(alignment: .leading, spacing: Space.s) {
                    ForEach(Array(found.meal.steps.enumerated()), id: \.offset) { n, step in
                        Text("\(n + 1). \(step)").type(TypeScale.bodyL)
                    }
                }
                .padding(.top, Space.xl)
            } else {
                Text("This recipe is not shared with you").type(TypeScale.displayL).padding(.top, Space.l)
            }
        }
    }
}
