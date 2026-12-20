import Engine
import Store
import SwiftUI

/// The children's pages. Those that show a chart's foods use `testTable`, a made-up checked chart, since the shipped
/// chart does not act until a person has checked it.
enum ChildrenRenders {
    static let testTable = LadderTable(charts: [
        LadderChart(
            id: "test-chart", version: 1, source: "Test chart, for these pictures only", checked: true,
            steps: (1...6).map { n in
                LadderChart.Step(
                    name: "Step \(n)", forms: (0..<n).map { String(UnicodeScalar(UInt8(97 + $0))) },
                    examples: (0..<n).map { "Test food \(String(UnicodeScalar(UInt8(65 + $0))))" })
            })
    ])

    /// The seed's child, confirmed on the test chart by a dietitian.
    @MainActor static func confirm(_ journal: JournalModel) async {
        guard var view = journal.foodShelves, var kids = view.docs[.dependents],
            let i = kids.firstIndex(where: { $0.id == MealWeekSeed.child })
        else { return }
        kids[i].body["ladder"] = .object(
            LadderStep(
                step: 2, at: "2026-11-02", by: .dietitian, chart: LadderChartRef(id: "test-chart", version: 1),
                confirmedAt: "2026-12-01"
            ).json)
        view.docs[.dependents] = kids
        journal.foodShelves = view
    }

    /// What lowering the seed's child to step 1 takes off this week's plan.
    @MainActor static func swaps(_ journal: JournalModel) -> [PlannedMealRef] {
        guard let plan = journal.mealPlan(weekOf: journal.today) else { return [] }
        return MilkLadder.needsSwap(
            plan.value, extras: journal.mealExtras(planID: plan.id), childID: MealWeekSeed.child, step: 1,
            chart: testTable.charts.first)
    }

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("children", seed: .mealWeek) { _ in ChildrenScreen() },
            RenderCase("child", seed: .mealWeekAlone) { _ in ChildScreen(childID: MealWeekSeed.child).environment(\.ladderTable, testTable) },
            RenderCase("child-acting", seed: .mealWeekAlone, prepare: confirm) { _ in
                ChildScreen(childID: MealWeekSeed.child).environment(\.ladderTable, testTable)
            },
            RenderCase("child-both-phones", seed: .mealWeek, prepare: confirm) { _ in
                ChildScreen(childID: MealWeekSeed.child).environment(\.ladderTable, testTable)
            },
            RenderCase("child-edit", seed: .mealWeek) { _ in ChildEditFlow(childID: nil) },
            RenderCase("child-edit-allergies", seed: .mealWeek) { _ in
                ChildEditFlow(childID: MealWeekSeed.child, step: .allergies)
            },
            RenderCase("ladder-step", seed: .mealWeekAlone, prepare: confirm) { _ in
                LadderStepFlow(childID: MealWeekSeed.child).environment(\.ladderTable, testTable)
            },
            RenderCase("ladder-raise", seed: .mealWeekAlone, prepare: confirm) { _ in
                LadderStepFlow(childID: MealWeekSeed.child, stage: .confirm(step: 4)).environment(\.ladderTable, testTable)
            },
            RenderCase("ladder-lowered", seed: .mealWeek) { journal in
                LadderStepFlow(childID: MealWeekSeed.child, stage: .lowered(swaps: swaps(journal), reached: true))
                    .environment(\.ladderTable, testTable)
            },
            RenderCase("need-ladder-confirm", seed: .mealWeek) { _ in
                LadderConfirmPage(childID: MealWeekSeed.child, done: {}).environment(\.ladderTable, testTable)
            },
        ]
    }
}
