import Actions
import CoachPhone
import Engine
import Store
import SwiftUI

/// Talk replies as they land: each case's reply goes through `TalkReply` against the seeded journal, its actions run or
/// waiting, and the thread shows what came of it.
enum TalkRenders {
    @MainActor static var cases: [RenderCase] {
        [
            talk("talk-delete", "delete the last coffee I logged") { journal in
                let last = journal.entries.filter { journal.habit($0.viceID)?.name == "Coffee" }.max { $0.createdAt.date < $1.createdAt.date }
                return Reply(text: "", actions: [action("entry.delete", ["entryId": .string(last?.id ?? "")])])
            },
            talk("talk-rename", "call wine red wine, and set a line of 2 glasses a day") { journal in
                let wine = WireValue.string(journal.habits.first { $0.name == "Wine" }?.id ?? "")
                return Reply(
                    text: "",
                    actions: [
                        action("habit.edit", ["habitId": wine, "name": .string("Red wine")]),
                        action("habit.setLine", ["habitId": wine, "amount": .number(2), "period": .string("day")]),
                    ])
            },
            talk("talk-note", "note for today: slept badly") { journal in
                Reply(text: "", actions: [action("day.note", ["day": .string(journal.today.text), "text": .string("Slept badly")])])
            },
            talk("general-guide", "why don't I see any patterns yet?") { _ in
                Reply(
                    text: "Patterns need 14 days with a mood logged. You have 9.",
                    blocks: [
                        block("link", ["target": .object(["route": .string("settings.reminders")]), "label": .string("Mood prompts")])
                    ])
            },
            talk("general-setting", "can you ask about my mood after every entry?") { _ in
                Reply(text: "", actions: [action("setting.set", ["key": .string("moodPrompts"), "value": .string("always")])])
            },
            talk("coach-food-log", "soup and bread at 1, then a protein shake at 4", seed: .switchBuild) { journal in
                Reply(
                    text: "",
                    actions: [
                        meal("13:00", "Soup and bread", [("Tomato soup", 400, "g", 180, 4), ("Bread", 2, "serving", 190, 7)], journal),
                        meal("16:00", "Protein shake", [("Protein shake", 330, "ml", 160, 30)], journal),
                    ])
            },
            talk("coach-food-meal", "what did I have for breakfast?", seed: .switchBuild) { _ in
                Reply(text: "Porridge and a coffee, at 08:10.", blocks: [block("meal", ["meal": .string("seed-meal")])])
            },
            talk("coach-food-fix", "breakfast was two bowls, at 7", seed: .switchBuild) { _ in
                Reply(
                    text: "",
                    actions: [
                        action(
                            "meal.fix",
                            [
                                "mealId": .string("seed-meal"), "time": .string("07:00"),
                                "items": .array([item("Porridge", 2, "serving", 420, 16), item("Coffee", 1, "serving", 5, 0)]),
                            ])
                    ])
            },
            talk("coach-food-save", "save my granola: 450 kcal and 10 g protein per 100 g, 50 g a serving", seed: .switchBuild) { _ in
                Reply(
                    text: "",
                    actions: [
                        action(
                            "food.save",
                            [
                                "name": .string("Granola"), "serving": .number(50),
                                "figures": .object([
                                    "unit": .string("g"), "basis": .number(100),
                                    "nutrients": .object(["kcal": .number(450), "proteinG": .number(10)]),
                                ]),
                            ])
                    ])
            },
            talk("coach-food-plan-day", "plan dinners for the rest of the week", seed: .switchBuild) { _ in
                Reply(
                    text: "Tomorrow is a fish pie; it uses the cod in your freezer.",
                    actions: FoodCoach.wire(planned(PreviewJournal.today.adding(days: 1))).map { [ProposedAction(tool: "mealPlan.editMeal", input: $0)] } ?? [])
            },
            RenderCase("coach-food-plan-day-page", seed: .switchBuild) { _ in
                let day = PreviewJournal.today.adding(days: 1)
                return PlanDayFlow(id: MealPlanning.hold(.day(day, [planned(day)])))
            },
            talk("coach-train-week", "I can only train three days this week", seed: .switchBuild) { journal in
                Reply(
                    text: "Three days it is: Monday, Wednesday and Saturday, with the long walk on Saturday.",
                    blocks: [block("planPreview", ["weekStart": .string(journal.today.monday.text)])])
            },
            talk("coach-train-move", "move my next session on by a day", seed: .switchBuild) { journal in
                let next = journal.scheduled().first?.ref ?? ""
                let to = DayKey(parsing: String(next.prefix(10)))?.adding(days: 1).text ?? ""
                return Reply(text: "", actions: [action("session.move", ["session": .string(next), "to": .string(to)])])
            },
            talk("coach-train-progress", "how am I doing?", seed: .switchBuild) { _ in
                Reply(text: "Four weeks without a miss.", blocks: [block("progress", [:])])
            },
            talk("coach-refused", "skip Tuesday's session", seed: .switchBuild) { _ in
                Reply(text: "", actions: [action("session.skip", ["session": .string("2020-01-07/1"), "owed": .bool(false), "why": .string("Ill")])])
            },
        ]
    }

    static func action(_ tool: String, _ input: [String: WireValue]) -> ProposedAction { ProposedAction(tool: tool, input: .object(input)) }
    static func block(_ type: String, _ fields: [String: WireValue]) -> WireBlock { WireBlock(type: type, id: "b1", alt: "", fields: .object(fields)) }

    static func item(_ name: String, _ amount: Double, _ unit: String, _ kcal: Double, _ protein: Double) -> WireValue {
        .object([
            "name": .string(name), "amount": .number(amount), "unit": .string(unit),
            "nutrients": .object(["kcal": .number(kcal), "proteinG": .number(protein)]),
        ])
    }

    @MainActor static func meal(_ time: String, _ text: String, _ items: [(String, Double, String, Double, Double)], _ journal: JournalModel) -> ProposedAction {
        action(
            "meal.log",
            [
                "day": .string(journal.today.text), "time": .string(time), "text": .string(text),
                "items": .array(items.map { item($0.0, $0.1, $0.2, $0.3, $0.4) }),
            ])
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

    /// The blocks each case's reply became, made before it is drawn.
    @MainActor private static var landed: [String: [CoachBlock]] = [:]

    @MainActor static func talk(
        _ name: String, _ said: String, seed: PreviewJournal.Seed = .threeHabits, reply: @escaping @MainActor (JournalModel) -> Reply
    ) -> RenderCase {
        RenderCase(
            name, seed: seed,
            prepare: { journal in
                let context = PhoneTierContext(
                    journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
                landed[name] = await TalkReply.blocks(reply(journal), heard: said, messageID: "m", context: context)
            }
        ) { _ in
            Threaded([.person(said), ThreadLine(from: .coach, blocks: landed[name] ?? [], read: ReadLine(areas: [.habits]))]) { CoachShell() }
        }
    }
}
