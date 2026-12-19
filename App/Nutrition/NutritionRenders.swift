import Engine
import Kit
import Store
import SwiftUI

enum NutritionRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("food-place", seed: .switchBuild) { _ in Placed(.food) { Shell() } },
            RenderCase("food-day", seed: .switchBuild) { _ in FoodDayScreen(day: PreviewJournal.today) },
            RenderCase("food-place-figures", seed: .switchBuild) { _ in
                FoodPlaceContent(
                    food: sample, aim: guide.aim, savedFoods: 4, logMeal: {}, openDay: {}, openFoods: {}, openGoals: {})
            },
            RenderCase("food-day-figures", seed: .switchBuild) { _ in
                Page("Food", back: {}) {
                    FoodDayContent(food: sample, guide: guide, dayWords: "Today", openMeal: { _ in }, openGoals: {})
                }
            },
            RenderCase("food-goals", seed: .switchBuild) { _ in
                Page("Food", back: {}) { GoalsContent(guide: guide, answer: nil) }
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
