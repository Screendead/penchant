import Actions
import Engine
import Kit
import Store
import SwiftUI

enum NutritionRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("food-place", seed: .switchBuild) { _ in Placed(.food) { Shell() } },
            RenderCase("food-day", seed: .switchBuild) { _ in FoodDayScreen(day: PreviewJournal.today) },
            RenderCase("food-aim-card", seed: .switchBuild) { _ in
                CoachCard { AimCard() }.padding(Space.gutter).frame(maxHeight: .infinity, alignment: .top).ground()
            },
            RenderCase("food-children", seed: .mealWeek) { _ in ChildrenScreen() },
            RenderCase("food-children-empty", seed: .switchBuild) { _ in ChildrenScreen() },
            RenderCase("food-shops-open", seed: .mealWeekAlone) { _ in ShoppingScreen(shopsOpen: true) },
            RenderCase("food-goals-rough", seed: .switchBuild) { _ in NutritionGoalsScreen() },
            RenderCase("food-day-figures", seed: .mealWeekAlone, prepare: LivedIn.food) { _ in FoodDayScreen(day: PreviewJournal.today) },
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
            + First.cases("first-food", seed: .mealWeekAlone, prepare: LivedIn.food) { _ in Placed(.food) { Shell() } }
            + First.cases("themed-food-day", seed: .mealWeekAlone, prepare: LivedIn.food) { _ in FoodDayScreen(day: PreviewJournal.today) }
            + First.cases("first-goals", seed: .mealWeekAlone, prepare: LivedIn.food) { _ in NutritionGoalsScreen() }
            + First.cases("first-food-trends", seed: .mealWeekAlone, prepare: LivedIn.food) { _ in FoodTrendsScreen(nutrient: "proteinG") }
    }
}

/// A page as Jack's phone draws it (an iPhone 13 Pro Max), in Paper, Neon and Terminal.
enum First {
    @MainActor static func cases<V: View>(
        _ name: String, seed: PreviewJournal.Seed, prepare: (@MainActor (JournalModel) async -> Void)? = nil,
        @ViewBuilder view: @escaping @MainActor (JournalModel) -> V
    ) -> [RenderCase] {
        [
            RenderCase(name, seed: seed, size: RenderCase.proMax, prepare: prepare, view: view),
            RenderCase("\(name)-neon", seed: seed, theme: .neon, size: RenderCase.proMax, time: 2.3, prepare: prepare, view: view),
            RenderCase("\(name)-terminal", seed: seed, theme: .terminal, size: RenderCase.proMax, time: 2.3, prepare: prepare, view: view),
        ]
    }
}

/// Answers about the person, for a drawn journal.
enum FoodAnswersSaving {
    @MainActor static func save(choices: [String: String], heightCm: Double?, journal: JournalModel) async {
        for (id, choice) in choices { await IntakeWrites.save(.init(id: id, choices: [choice]), in: journal) }
        if let heightCm { await IntakeWrites.save(.init(id: FoodAnswers.Intake.height, number: heightCm), in: journal) }
    }
}

/// `FoodSeed`'s weeks of made-up meals, weigh-ins and answers, so the food pages draw as they do in use.
enum LivedIn {
    @MainActor static func food(_ journal: JournalModel) async {
        await FoodSeed.seed(journal.runner, uid: PreviewJournal.uid, today: journal.today, start: journal.days.start(of:))
        for week in stride(from: 11, through: 0, by: -1) {
            let kg = 84.4 - Double(11 - week) * 0.2 + [0.4, -0.3, 0.1, 0.6, -0.2][week % 5]
            await journal.run(
                WeightLog.self,
                .init(value: (kg * 10).rounded() / 10, unit: .kilograms, at: journal.clock().addingTimeInterval(-Double(week * 5 + 1) * 86_400)))
        }
        await FoodAnswersSaving.save(
            choices: [FoodAnswers.Intake.sex: FoodAnswers.Intake.male, FoodAnswers.Intake.look: FoodAnswers.Intake.buildMuscle],
            heightCm: 181, journal: journal)
        journal.dismissOffer()
        try? await Task.sleep(for: .milliseconds(300))
    }
}
