import Store
import Testing

@testable import Engine

private func goal(_ n: Nutrient, _ a: FoodAnswers, planKcal: Int? = nil) -> NutrientGoal? {
    MealGuide.of(a, planKcal: planKcal).goals.first { $0.nutrient == n }
}

/// 80 kg, 180 cm, 40, male: resting 10 x 80 + 6.25 x 180 - 5 x 40 + 5 = 1,730 kcal.
private func man(_ goal: NutritionGoal) -> FoodAnswers {
    var a = FoodAnswers()
    a.goal = goal
    a.bodyKg = 80
    a.heightCm = 180
    a.ageYears = 40
    a.male = true
    return a
}

@Test func energyIsTheRestingFigureTimesActivityLessTheGoalsRate() {
    #expect(goal(.kcal, man(.keep)) == NutrientGoal(.kcal, low: 2400, high: 2700, rough: true))
    #expect(goal(.kcal, man(.gain)) == NutrientGoal(.kcal, low: 2650, high: 2950, rough: true))
    // 0.4 to 0.8 kg a week off the middle, 2,552, and never under the resting figure.
    #expect(goal(.kcal, man(.lose)) == NutrientGoal(.kcal, low: 1750, high: 2150, rough: true))
    #expect(goal(.kcal, man(.lose), planKcal: 2200) == NutrientGoal(.kcal, low: 2200, high: 2200))
}

@Test func noEnergyGoalUntilTheFormulaHasItsFigures() {
    var a = man(.keep)
    a.heightCm = nil
    #expect(goal(.kcal, a) == nil)
    var pregnant = man(.keep)
    pregnant.male = false
    pregnant.trimester = 2
    #expect(goal(.kcal, pregnant) == nil && goal(.caffeineMg, pregnant)?.high == 200)
    #expect(goal(.caffeineMg, man(.keep)) == nil)
}

@Test func aTrendLeavesOutTodayAndTheDaysWithNoFigure() {
    let today = DayKey(year: 2026, month: 12, day: 10)!
    let grams = [3: 100.0, 1: 140, 0: 20]
    let trend = FoodTrend(.proteinG, days: 5, today: today) { grams[$0.days(to: today)] }
    #expect(trend.values == [nil, 100, nil, 140, 20])
    #expect(trend.average == 120)
    #expect(trend.met(NutrientGoal(.proteinG, low: 130, high: 160)) == 1)
}
