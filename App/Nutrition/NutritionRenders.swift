import Engine
import Kit
import Store
import SwiftUI

enum NutritionRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("food-place", seed: .switchBuild) { _ in Placed(.food) { Shell() } },
            RenderCase("food-day", seed: .switchBuild) { _ in FoodDayScreen(day: PreviewJournal.today) },
            RenderCase("food-place-figures", seed: .switchBuild) { _ in placeFigures },
            RenderCase("food-place-figures-terminal", seed: .switchBuild, theme: .terminal, time: 2.3) { _ in placeFigures },
            RenderCase("food-place-figures-neon", seed: .switchBuild, theme: .neon, time: 2.3) { _ in placeFigures },
            RenderCase("food-place-tonight", seed: .switchBuild) { _ in
                FoodPlaceContent(
                    food: sample, aim: guide.aim, savedFoods: 4, now: 17 * 60 + 20, dinnerAt: 19 * 60, logMeal: {}, openDay: {},
                    openFoods: {}, openGoals: {}, more: FoodPlaceRows(tonight: "Salmon traybake", open: { _ in }),
                    dinner: FoodTonight(name: "Salmon traybake", had: {}))
            },
            RenderCase("food-place-rough", seed: .switchBuild) { _ in
                FoodPlaceContent(
                    food: FoodDay(day: PreviewJournal.today, meals: []), aim: MealGuide.of(FoodAnswers()).aim, savedFoods: 0,
                    now: 9 * 60, logMeal: {}, openDay: {}, openFoods: {}, openGoals: {}, addWeight: {})
            },
            RenderCase("food-day-figures", seed: .switchBuild) { _ in
                Page("Food", back: {}) {
                    FoodDayContent(food: sample, guide: guide, dayWords: "Today", openMeal: { _ in }, openGoals: {})
                }
            },
            RenderCase("food-goals", seed: .switchBuild) { _ in goals },
            RenderCase("food-goals-terminal", seed: .switchBuild, theme: .terminal, time: 2.3) { _ in goals },
            RenderCase("food-goals-neon", seed: .switchBuild, theme: .neon, time: 2.3) { _ in goals },
            RenderCase("food-goals-why", seed: .switchBuild) { _ in
                Page("Food", back: {}) { GoalsContent(guide: guide, food: sample, mealsADay: 3, answer: {}, why: true) }
            },
            RenderCase("food-aim-card", seed: .switchBuild) { _ in
                CoachCard { AimCard() }.padding(Space.gutter).frame(maxHeight: .infinity, alignment: .top).ground()
            },
            RenderCase("food-children", seed: .mealWeek) { _ in ChildrenScreen() },
            RenderCase("food-children-empty", seed: .switchBuild) { _ in ChildrenScreen() },
            RenderCase("food-shops-open", seed: .mealWeekAlone) { _ in ShoppingScreen(shopsOpen: true) },
            RenderCase("food-goals-rough", seed: .switchBuild) { _ in
                Page("Food", back: {}) {
                    GoalsContent(
                        guide: MealGuide.of(FoodAnswers()), food: FoodDay(day: PreviewJournal.today, meals: []), mealsADay: nil,
                        addWeight: {}, answer: {})
                }
            },
            RenderCase("food-dial-rim", seed: .switchBuild) { journal in
                DayDial(
                    beads: journal.beads(on: journal.day), diameter: 320, now: 13 * 60,
                    marks: [
                        RimMark(id: "m1", minute: 8 * 60 + 10, label: "Porridge, 08:10"),
                        RimMark(id: "m2", minute: 12 * 60 + 40, label: "Wrap, 12:40"),
                        RimMark(id: "s1", minute: 7 * 60, minutes: 40, done: true, label: "Session, done"),
                        RimMark(id: "s2", minute: 18 * 60, minutes: 30, done: false, label: "Session, to do"),
                    ]
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ground()
            },
        ]
    }

    @MainActor static var placeFigures: some View {
        FoodPlaceContent(
            food: sample, aim: guide.aim, savedFoods: 4, now: 14 * 60 + 5, logMeal: {}, openDay: {}, openFoods: {}, openGoals: {},
            more: FoodPlaceRows(tonight: nil, open: { _ in }))
    }

    @MainActor static var goals: some View {
        Page("Food", back: {}) { GoalsContent(guide: guide, food: sample, mealsADay: 3, answer: {}) }
    }

    @MainActor static var guide: MealGuide {
        var a = FoodAnswers()
        a.goal = .loseSlowly
        a.bodyKg = 72
        a.mealsADay = 3
        return MealGuide.of(a)
    }

    /// Two meals in the frozen app's stored shape: one from a label, one the coach estimated.
    @MainActor static var sample: FoodDay {
        let day = PreviewJournal.today
        func item(_ name: String, est: Bool, _ n: KeyValuePairs<String, JSONValue>) -> JSONValue {
            .object(JSONObject([
                "name": .string(name), "amount": .int(1), "unit": .string("serving"), "est": .bool(est),
                "nutrients": .object(JSONObject(n)),
            ]))
        }
        let meals = [
            JSONObject([
                "v": .int(1), "day": .string(day.text), "time": .string("08:10"), "text": .string("Porridge and a coffee"),
                "at": .int(1), "items": .array([
                    item("Porridge", est: false, ["kcal": .int(310), "proteinG": .double(11.5), "carbG": .int(52), "fatG": .double(6.2), "fibreG": .double(7.1)]),
                ]),
            ]),
            JSONObject([
                "v": .int(1), "day": .string(day.text), "time": .string("12:40"), "text": .string("Chicken salad wrap"),
                "at": .int(2), "items": .array([
                    item("Wrap", est: true, ["kcal": .int(520), "proteinG": .int(34), "fatG": .int(18)]),
                ]),
            ]),
        ].compactMap { Meal.read(.object($0)) }
        return FoodDay.of(meals, day: day)
    }
}
