import Actions
import Engine
import Store
import SwiftUI

enum DinnersRenders {
    /// The partner is out over dinner on Tuesday and Wednesday; on Thursday you are busy over the prep.
    @MainActor static func prepareWeek(_ journal: JournalModel, keepWednesday: Bool) async {
        let monday = PreviewJournal.today.monday
        func at(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Int64 {
            Int64(journal.days.start(of: monday.adding(days: offset)).addingTimeInterval(Double(hour * 3600 + minute * 60)).timeIntervalSince1970 * 1000)
        }
        var partner = journal.context(via: .sheet)
        partner.person = MealWeekSeed.partner
        let spans = [BusySpan(startMs: at(1, 18), endMs: at(1, 20, 15)), BusySpan(startMs: at(2, 17, 30), endMs: at(2, 20, 30))]
        _ = try? await journal.runner.run(EveningSpansShare.self, .init(spans: spans), ctx: partner, confirmed: true)
        guard keepWednesday, let plan = journal.mealPlan(weekOf: monday) else { return }
        let ref = PlannedMealRef(week: plan.value.weekStart, day: monday.adding(days: 2).text, slot: .dinner, name: MealWeekSeed.dinners[2])
        let meal = DinnersSave.Meal(
            mealId: ref.id, cook: PreviewJournal.uid, prepStart: nil, prepMinutes: nil, eaters: [PreviewJournal.uid, MealWeekSeed.child],
            saved: [MealWeekSeed.partner], blocks: [])
        _ = try? await journal.runner.run(DinnersSave.self, .init(planId: plan.id, meals: [meal]), ctx: journal.context(via: .sheet), confirmed: true)
    }

    @MainActor static func ownBusy() -> MemoryDinnerCalendar {
        let thursday = PreviewJournal.today.monday.adding(days: 3)
        let start = DayModel(timeZone: PreviewJournal.timeZone).start(of: thursday)
        func ms(_ h: Double) -> Int64 { Int64(start.addingTimeInterval(h * 3600).timeIntervalSince1970 * 1000) }
        return MemoryDinnerCalendar(busy: [BusySpan(startMs: ms(18), endMs: ms(18.75))])
    }

    @MainActor static var cases: [RenderCase] {
        let today = PreviewJournal.today
        return [
            RenderCase("dinners-eating", seed: .mealWeek) { _ in DinnersFlow(week: today.monday) },
            RenderCase("dinners-dinner", seed: .mealWeek) { _ in DinnersFlow(week: today.monday, start: .dinner(min(today.weekdayIndex, 6))) },
            RenderCase("dinners-time-first", seed: .mealWeekAlone) { _ in DinnersFlow(week: today.monday, start: .time) },
            RenderCase("dinners-week", seed: .mealWeek, prepare: { await prepareWeek($0, keepWednesday: false) }) { _ in
                DinnersFlow(week: today.monday, start: .week).environment(\.dinnerCalendar, ownBusy())
            },
            RenderCase("dinners-week-saved", seed: .mealWeek, prepare: { await prepareWeek($0, keepWednesday: true) }) { _ in
                DinnersFlow(week: today.monday, start: .week).environment(\.dinnerCalendar, ownBusy())
            },
            RenderCase("dinners-week-alone", seed: .mealWeekAlone) { _ in
                DinnersFlow(week: today.monday, start: .week).environment(\.dinnerCalendar, ownBusy())
            },
            RenderCase("dinner-time", seed: .mealWeek) { _ in DinnerTimeFlow() },
            RenderCase("recipe", seed: .mealWeek) { _ in
                let ref = PlannedMealRef(week: today.monday.text, day: today.text, slot: .dinner, name: MealWeekSeed.dinners[today.weekdayIndex])
                RecipeScreen(planID: today.monday.text, mealID: ref.id)
            },
            RenderCase("recipe-not-shared", seed: .switchBuild) { _ in RecipeScreen(planID: "x", mealID: "y") },
        ]
    }
}
