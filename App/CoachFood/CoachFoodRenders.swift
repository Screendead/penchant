import Actions
import CoachPhone
import Store
import SwiftUI

/// The food variant's replies as the conversation draws them, from the switch seed (one breakfast today).
enum CoachFoodRenders {
    static let read = ReadLine(areas: [.food], counts: [ReadCount(.food, "1 meal from the last 7 days")])

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("coach-food-log", seed: .switchBuild) { journal in
                FoodReplied(
                    "soup and bread at 1, then a protein shake at 4",
                    Reply(text: ""),
                    done: [
                        .review(
                            FoodCoach.review(
                                .meal(lunch), line: FoodCoach.mealLine(lunch, journal: journal))),
                        .review(
                            FoodCoach.review(
                                .meal(shake), line: FoodCoach.mealLine(shake, journal: journal))),
                    ]
                ) { CoachShell() }
            },
            RenderCase("coach-food-meal", seed: .switchBuild) { _ in
                FoodReplied(
                    "what did I have for breakfast?",
                    Reply(
                        text: "Porridge and a coffee, at 08:10.",
                        blocks: [
                            WireBlock(type: "meal", id: "b1", alt: "Your breakfast", fields: .object(["meal": .string("seed-meal")]))
                        ]),
                    done: []
                ) { CoachShell() }
            },
            RenderCase("coach-food-fix", seed: .switchBuild) { _ in
                FoodReplied(
                    "breakfast was at 7, not 8",
                    Reply(text: ""),
                    done: [.confirm(mealID: "seed-meal", label: "Change it")]
                ) { CoachShell() }
            },
            RenderCase("coach-food-plan-day", seed: .switchBuild) { journal in
                let day = PreviewJournal.today.adding(days: 1)
                let id = MealPlanning.hold(.day(day, [planned(day)]))
                return FoodReplied(
                    "plan dinners for the rest of the week",
                    Reply(text: "Tomorrow is a fish pie; it uses the cod in your freezer."),
                    done: [.planDay(id: id, day: day, slots: ["dinner"])]
                ) { CoachShell() }
            },
            RenderCase("coach-food-plan-day-page", seed: .switchBuild) { _ in
                let day = PreviewJournal.today.adding(days: 1)
                return PlanDayFlow(id: MealPlanning.hold(.day(day, [planned(day)])))
            },
            RenderCase("coach-food-refused", seed: .switchBuild) { _ in
                FoodReplied(
                    "save oat milk as a food",
                    Reply(text: ""),
                    done: [.refused("That isn't something Penchant can do.")]
                ) { CoachShell() }
            },
        ]
    }

    static func planned(_ day: DayKey) -> MealPlanEditMeal.Input {
        MealPlanEditMeal.Input(
            day: day.text, slot: "dinner",
            dish: .init(
                name: "Fish pie", servings: 2, per: ["kcal": 560, "proteinG": 38, "carbG": 48, "fatG": 21, "fibreG": 6], minutes: 40,
                ingredients: [
                    .init(name: "Cod", amount: 300, unit: "g"), .init(name: "Potatoes", amount: 600, unit: "g"),
                    .init(name: "Peas", amount: 150, unit: "g"), .init(name: "Milk", amount: 200, unit: "ml"),
                ],
                steps: ["Boil and mash the potatoes with the milk.", "Lay the cod and peas in a dish.", "Top with the mash and bake for 25 minutes."]))
    }

    static let lunch = MealLog.Input(
        day: PreviewJournal.today.text, time: "13:00", text: "Soup and bread",
        items: [
            MealItemInput(name: "Tomato soup", amount: 400, unit: "g", nutrients: ["kcal": 180, "proteinG": 4]),
            MealItemInput(name: "Bread", amount: 2, unit: "serving", nutrients: ["kcal": 190, "proteinG": 7]),
        ])
    static let shake = MealLog.Input(
        day: PreviewJournal.today.text, time: "16:00", text: "Protein shake",
        items: [MealItemInput(name: "Protein shake", amount: 330, unit: "ml", nutrients: ["kcal": 160, "proteinG": 30])])
}

private struct FoodReplied<Content: View>: View {
    let words: String
    let reply: Reply
    let done: [FoodCoach.ProposedOutcome]
    let content: Content
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings

    init(_ words: String, _ reply: Reply, done: [FoodCoach.ProposedOutcome], @ViewBuilder content: () -> Content) {
        self.words = words
        self.reply = reply
        self.done = done
        self.content = content()
    }

    var body: some View {
        content.onAppear {
            guard conversation.messages.isEmpty else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                coach.consent.enable()
                let asked = conversation.append(.person, [CoachBlock(.text(words))])
                let blocks = FoodCoach.blocks(
                    reply, done: done, heard: words, messageID: asked, journal: journal, settings: settings)
                conversation.append(
                    .coach, blocks, answeredBy: .claude(.talk), read: CoachFoodRenders.read, answers: asked)
            }
        }
    }
}
