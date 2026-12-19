import Foundation
import Store
import Testing

@testable import Engine

private func answers(_ goal: NutritionGoal, kg: Double? = 80, _ change: (inout FoodAnswers) -> Void = { _ in }) -> FoodAnswers {
    var a = FoodAnswers()
    a.goal = goal
    a.bodyKg = kg
    change(&a)
    return a
}

private func item(_ g: MealGuide, _ topic: GuideItem.Topic) -> GuideItem? { g.items.first { $0.topic == topic } }

@Test func theWeeklyPaceIsWorkedFromTheWeightAndRoundedAsTheFrozenAppDoes() {
    #expect(item(MealGuide.of(answers(.lose)), .weight)?.what == "Weigh yourself weekly under the same conditions: aim to lose 0.40–0.80 kg a week.")
    #expect(item(MealGuide.of(answers(.loseSlowly)), .weight)?.what.hasSuffix("aim to lose 0.40–0.56 kg a week.") == true)
    // 0.25 % of 50 kg is 0.125: Dart's toStringAsFixed rounds the tie up, where %.2f would give 0.12.
    let gain = MealGuide.of(answers(.gain, kg: 50))
    #expect(item(gain, .weight)?.what.hasSuffix("aim to gain 0.13–0.25 kg a week.") == true)
    #expect(item(gain, .energy)?.what == "Let fat (25–75 g) and carbohydrate make the day about a tenth more than you burn.")
    #expect(MealGuide.fixed2(1.005) == "1.00" && MealGuide.fixed2(0.375) == "0.38" && MealGuide.fixed2(0.56) == "0.56")
}

@Test func breastfeedingAddsEnergyByFeedingAndAge() {
    func energy(_ feeding: Feeding, weeks: Int?) -> String? {
        item(MealGuide.of(answers(.keep, kg: 62) { $0.hadBaby = true; $0.feeding = feeding; $0.babyWeeks = weeks }), .energy)?.what
    }
    #expect(energy(.only, weeks: 10) == "Eat about what you burn plus about 500 kcal for your milk, with fat at 31–93 g and carbohydrate for the rest.")
    #expect(energy(.only, weeks: 30)?.contains("plus about 400 kcal") == true)
    #expect(energy(.partly, weeks: 10)?.contains("plus about 250 kcal") == true)
    #expect(energy(.only, weeks: nil)?.contains("plus about 500 kcal") == true, "an unknown age counts as the first six months")
    let g = MealGuide.of(answers(.keep, kg: 62) { $0.hadBaby = true; $0.feeding = .only })
    #expect(item(g, .breastfeeding) != nil && item(g, .caffeine) != nil && item(g, .creatine) == nil)
}

@Test func losingWhileBreastfeedingWaitsSixWeeksThenCapsTheDeficit() {
    let soon = MealGuide.of(answers(.lose, kg: 70) { $0.hadBaby = true; $0.feeding = .only; $0.babyWeeks = 4 })
    #expect(item(soon, .energy)?.what.hasPrefix("Eat what you burn plus about 500 kcal for your milk for now") == true)
    #expect(item(soon, .weight)?.what.hasSuffix("holding steady is the aim until about 6 weeks after the birth.") == true)
    let later = MealGuide.of(answers(.lose, kg: 70) { $0.hadBaby = true; $0.feeding = .only; $0.babyWeeks = 10 })
    #expect(item(later, .energy)?.what == "Eat up to 500 kcal a day under what you burn plus about 500 kcal for your milk, with fat at 35 g or more.")
    #expect(item(later, .weight)?.what.hasSuffix("lose at most 0.5 kg a week.") == true)
}

@Test func aBabyWithNoFeedingAnswerAsksAndLeavesCreatineOut() {
    let g = MealGuide.of(answers(.keep) { $0.hadBaby = true })
    #expect(item(g, .feedingAsk) != nil && item(g, .creatine) == nil && item(g, .caffeine) == nil)
    let pregnant = MealGuide.of(answers(.keep) { $0.trimester = 2 })
    #expect(item(pregnant, .energy)?.what == "Eat to your appetite: no deficit while you are pregnant.")
    #expect(item(pregnant, .weight) == nil && item(pregnant, .creatine) == nil && item(pregnant, .caffeine) != nil)
    #expect(item(MealGuide.of(answers(.keep)), .creatine)?.taken == .creatineG)
}

@Test func aStrengthDayAddsProteinAfterLiftingFromTheWeight() {
    #expect(item(MealGuide.of(answers(.gain)), .afterLifting) == nil)
    let g = MealGuide.of(answers(.gain) { $0.way = "Vegan" }, strengthDay: true)
    #expect(item(g, .afterLifting)?.what.hasPrefix("If you like, 32–44 g of protein, such as soya or pea, within 2 hours") == true)
    #expect(item(g, .b12)?.taken == .b12Ug)
    #expect(item(g, .sources)?.what.hasPrefix("Use two or more sources, such as tofu, tempeh") == true)
}

@Test func withoutAWeightTheLastItemAsksForIt() {
    let g = MealGuide.of(answers(.gain, kg: nil) { $0.mealsADay = 1 })
    #expect(g.items.last?.topic == .weightAsk)
    #expect(g.caveat != nil)
    #expect(MealGuide.of(answers(.keep) { $0.mealsADay = 1 }).caveat == nil)
}

@Test func everyTextFitsTheCoachRequest() {
    var seen = Set<GuideItem.Topic>()
    for goal in NutritionGoal.allCases {
        for kg in [nil, 48.0, 80, 130] {
            for way in [nil, "Vegan", "Vegetarian", "Pescatarian"] {
                for feeding in [nil, Feeding.only, .partly, .no] {
                    for trimester in [nil, 3] {
                        let a = answers(goal, kg: kg) {
                            $0.way = way
                            $0.trimester = trimester
                            $0.hadBaby = trimester == nil
                            $0.feeding = trimester == nil ? feeding : nil
                            $0.dairyFree = $0.feeds
                            $0.babyWeeks = 3
                            $0.heightCm = 165
                            $0.mealsADay = 1
                        }
                        for item in MealGuide.of(a, strengthDay: true).items {
                            seen.insert(item.topic)
                            for text in [item.what, item.why, item.does, item.wont, item.evidence].compactMap({ $0 }) {
                                #expect(text.count <= 300, "\(item.topic): \(text)")
                            }
                        }
                    }
                }
            }
        }
    }
    #expect(seen.count == 13)
}
