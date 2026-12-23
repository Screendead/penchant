import Actions
import CoachPhone
import Engine
import Kit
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
            dinner("coach-food-plan-day"), dinner("coach-food-plan-day-neon", .neon), dinner("coach-food-plan-day-terminal", .terminal),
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
            setUp("coach-train-setup"), setUp("coach-train-setup-neon", .neon), setUp("coach-train-setup-terminal", .terminal),
            talk("coach-train-block", "I want to run a 10k in March", seed: .switchBuild) { journal in
                let start = journal.today.monday.adding(days: 7)
                func phase(_ weeks: Double, _ name: String) -> WireValue {
                    .object(["weeks": .number(weeks), "name": .string(name), "focus": .string(name)])
                }
                return Reply(
                    text: "",
                    actions: [
                        action(
                            "plan.setBlock",
                            [
                                "start": .string(start.text), "weeks": .number(10), "goal": .string("10k in under 55 minutes"), "why": .string("A race in March."),
                                "phases": .array([phase(4, "Easy miles"), phase(4, "Threshold"), phase(2, "Sharpen")]),
                                "retests": .array([.object(["day": .string(start.adding(days: 33).text), "title": .string("5 km time trial"), "measure": .string("minutes")])]),
                            ])
                    ])
            },
            talk("coach-food-logged", "eggs on toast this morning", seed: .switchBuild) { _ in
                Reply(text: "", blocks: [block("meal", ["meal": .string("seed-meal")])])
            },
            RenderCase("coach-photo") { _ in
                VStack {
                    Spacer()
                    if let photo = samplePhoto { AttachedPhoto(photo: photo) {} send: {} }
                }
            },
            talk("coach-train-progress", "how am I doing?", seed: .switchBuild) { _ in
                Reply(text: "Four weeks without a miss.", blocks: [block("progress", [:])])
            },
        ] + round.flatMap(looks) + [
            talk("reply-home", "spent forty at the shop, and Sam's gone off peas", seed: .mealWeek) { journal in
                let meals = journal.mealPlans.first.map { plan in
                    PlannedMealRef.all(in: plan.value).map(\.ref).filter { $0.day == journal.today.text }.map { WireValue.string($0.id) }
                }
                return Reply(
                    text: "",
                    actions: [
                        action("spend.log", ["total": .number(40)]),
                        action("child.draft", ["childId": .string("c1"), "dislikes": .string("Peas")]),
                        action("child.offMeals", ["childId": .string("c1"), "planId": .string(journal.mealPlans.first?.id ?? ""), "meals": .array(meals ?? [])]),
                        action("child.remove", ["childId": .string("c1")]),
                        action("spend.delete", ["id": .string(journal.shops.last?.id ?? "")]),
                    ])
            },
            RenderCase("reply-week-failed", seed: .switchBuild) { _ in
                Threaded([ThreadLine(from: .coach, blocks: PlanTurn.failure(.busy), read: nil)]) { CoachShell() }
            },
            card("reply-week-card-knee", knee), card("reply-week-card-move") { journal in
                let next = journal.scheduled().first { journal.days.day(containing: $0.at) > journal.today }?.ref ?? ""
                let to = DayKey(parsing: String(next.prefix(10)))?.adding(days: 1).text ?? ""
                return Reply(text: "", actions: [action("session.move", ["session": .string(next), "to": .string(to)])])
            },
            RenderCase("reply-try", seed: .switchBuild) { _ in Consented { CoachShell() } },
            RenderCase("reply-sent", seed: .switchBuild) { _ in Arriving(reply: nil) },
            RenderCase("reply-short", seed: .switchBuild) { _ in Arriving(reply: [CoachBlock(.text("Yes. Two, both on Friday."))]) },
            RenderCase("reply-long", seed: .switchBuild) { _ in
                Arriving(reply: [CoachBlock(.text(Array(repeating: "Squats load the knee most at the bottom, so they go first.", count: 24).joined(separator: " ")))])
            },
            talk("coach-refused", "skip Tuesday's session", seed: .switchBuild) { _ in
                Reply(text: "", actions: [action("session.skip", ["session": .string("2020-01-07/1"), "owed": .bool(false), "why": .string("Ill")])])
            },
        ]
    }

    /// Recorded replies, played back: each in the three themes at an iPhone 18 Pro's width and a 13 Pro Max's.
    @MainActor private static var round: [(name: String, said: String, reply: @MainActor (JournalModel) -> Reply)] {
        [
            ("knee", "my knee hurts on squats", knee),
            ("beers", "couple of beers and a kebab last night, feeling flat", { _ in Reply(text: "") }),
            ("photo", "I had 60 g of this", { journal in
                Reply(text: "", actions: [meal("08:30", "Mühlental Vollkorn-Flakes", [("Mühlental Vollkorn-Flakes", 60, "g", 221, 6)], journal)])
            }),
            ("week", "make this week harder and add Sunday", { journal in
                Reply(text: "Squats go up to 20 kg because you had two left on Monday. Everything stops one or two short.", actions: [week(journal)])
            }),
            ("dinner", "plan dinner for tomorrow", { _ in
                Reply(
                    text: "Tomorrow is a fish pie; it uses the cod in your freezer.",
                    actions: FoodCoach.wire(planned(PreviewJournal.today.adding(days: 1))).map { [ProposedAction(tool: "mealPlan.editMeal", input: $0)] } ?? [])
            }),
            ("today", "I'll do my next session now instead", { journal in
                let next = journal.scheduled().first { journal.days.day(containing: $0.at) > journal.today }?.ref ?? ""
                return Reply(text: "", actions: [action("session.doToday", ["session": .string(next)])])
            }),
        ]
    }

    @MainActor private static func looks(_ one: (name: String, said: String, reply: @MainActor (JournalModel) -> Reply)) -> [RenderCase] {
        let themes: [(String, Theme?)] = [("", nil), ("-neon", .neon), ("-terminal", .terminal)]
        let widths: [(String, CGSize?)] = [("", nil), ("-428", RenderCase.proMax)]
        let prepare: @MainActor (JournalModel) async -> Void = { journal in
            if one.name != "week" { await ProgressRenders.seed(journal) }
            let kit = action("training.setProfile", ["equipment": .array([.string("dumbbells")])])
            _ = await TalkReply.apply(kit, journal: journal)
        }
        let save: @MainActor (JournalModel) async -> [CoachBlock] = { await PhoneTier.save(beers($0), spoken: false, journal: $0) }
        var out: [RenderCase] = []
        for (suffix, theme) in themes {
            for (wide, size) in widths {
                out.append(
                    talk(
                        "reply-\(one.name)\(suffix)\(wide)", one.said, seed: .switchBuild, theme: theme, size: size, prepare: prepare,
                        after: one.name == "beers" ? save : nil, reply: one.reply))
            }
        }
        return out
    }

    /// The last block of a reply alone: a week card whole.
    @MainActor private static func card(_ name: String, _ reply: @escaping @MainActor (JournalModel) -> Reply) -> RenderCase {
        RenderCase(
            name, seed: .switchBuild,
            prepare: { journal in
                await ProgressRenders.seed(journal)
                _ = await TalkReply.apply(action("training.setProfile", ["equipment": .array([.string("dumbbells")])]), journal: journal)
                let context = PhoneTierContext(
                    journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
                landed[name] = await TalkReply.blocks(reply(journal), heard: "", messageID: "m", context: context)
            }
        ) { _ in
            ScrollView {
                if let last = landed[name]?.last { BlockView(block: last) }
            }
            .contentMargins(Space.gutter, for: .scrollContent)
            .ground()
        }
    }

    /// Two swaps in one session and one in the next, this week and the one after.
    @MainActor static func knee(_ journal: JournalModel) -> Reply {
        let away = [("goblet-squat", "romanian-deadlift-db"), ("split-squat", "hip-thrust-db"), ("reverse-lunge", "one-leg-deadlift")]
        var swaps: [ProposedAction] = []
        for s in journal.scheduled(count: 14) {
            guard let ref = s.ref, let spec = snapshotOf(s.plan)?.spec else { continue }
            for x in spec.steps {
                guard let to = away.first(where: { x.variant.hasPrefix($0.0) })?.1 else { continue }
                swaps.append(action("session.swapExercise", ["session": .string(ref), "from": .string(x.variant), "to": .string(to)]))
            }
        }
        return Reply(
            text: "Squats, split squats and lunges are out of the coming sessions until the knee settles.",
            actions: swaps + [action("intake.answer", ["id": .string("health.injuries"), "text": .string("Knee hurts on squats")])])
    }

    @MainActor private static func beers(_ journal: JournalModel) -> [ReviewItem] {
        let wine = journal.habits.first { $0.name == "Wine" } ?? journal.habits[0]
        let kebab = MealLog.Input(
            day: journal.today.adding(days: -1).text, time: "22:30", text: "Kebab",
            items: [MealItemInput(name: "Kebab", amount: 1, unit: "serving", nutrients: ["kcal": 900, "proteinG": 40])])
        let entry = EntryLog.Input(habitId: wine.id, quantity: 2, at: journal.time(22 * 60, on: journal.today.adding(days: -1)))
        let mood = MoodNew.Input(family: "sadness", word: "down")
        return [
            FoodCoach.review(.entry(entry), line: "\(wine.name) · \(journal.amountWords(2, of: wine)) · 22:00"),
            FoodCoach.review(.meal(kebab), line: FoodCoach.mealLine(kebab, journal: journal)),
            FoodCoach.review(.mood(mood), line: PhoneTier.moodLine(mood)),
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

    @MainActor private static func setUp(_ name: String, _ theme: Theme? = nil) -> RenderCase {
        talk(name, "start me training again, three days a week with dumbbells", seed: .switchBuild, theme: theme) { journal in
            Reply(
                text: "Squats go up to 20 kg because you had two left on Monday. Everything stops one or two short.",
                actions: [action("training.setProfile", ["equipment": .array([.string("dumbbells")])]), week(journal)])
        }
    }

    @MainActor private static func dinner(_ name: String, _ theme: Theme? = nil) -> RenderCase {
        talk(name, "plan dinners for the rest of the week", seed: .switchBuild, theme: theme) { _ in
            Reply(
                text: "Tomorrow is a fish pie; it uses the cod in your freezer.",
                actions: FoodCoach.wire(planned(PreviewJournal.today.adding(days: 1))).map { [ProposedAction(tool: "mealPlan.editMeal", input: $0)] } ?? [])
        }
    }

    /// This week's plan with its last session made heavier and one more strength day.
    @MainActor static func week(_ journal: JournalModel) -> ProposedAction {
        func step(_ id: String, _ sets: Double, _ reps: String, _ kg: Double?) -> WireValue {
            var o: [String: WireValue] = ["variant": .string(id), "sets": .number(sets), "reps": .string(reps), "restSec": .number(90)]
            if let kg { o["kg"] = .number(kg) }
            return .object(o)
        }
        let strength = WireValue.object([
            "kind": .string("strength"), "title": .string("Strength A"),
            "warmup": .array([.object(["variant": .string("warm-up"), "seconds": .number(300)])]),
            "groups": .array(
                [step("goblet-squat-db", 4, "10-12", 20), step("one-arm-row", 3, "8-12", 16), step("push-up", 3, "AMRAP", nil), step("hollow-hold", 3, "20-40 s", nil)]
                    .map { .object(["steps": .array([$0])]) }),
        ])
        let start = journal.today.monday
        var sessions = journal.scheduled(count: 7).compactMap { s -> WireValue? in
            let day = journal.days.day(containing: s.at)
            guard day < start.adding(days: 7), let snapshot = snapshotOf(s.plan) else { return nil }
            return .object(["day": .string(day.text), "session": WordsToEntries.wire(.object(snapshot.spec.json))])
        }
        sessions.append(.object(["day": .string(start.adding(days: 6).text), "session": strength]))
        return action("plan.setWeek", ["weekStart": .string(start.text), "why": .string("Harder."), "sessions": .array(sessions)])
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

    /// A made-up label, drawn.
    @MainActor static var samplePhoto: CoachPhoto? {
        let size = CGSize(width: 600, height: 800)
        let image = UIGraphicsImageRenderer(size: size).image { c in
            UIColor.systemOrange.setFill()
            c.fill(CGRect(origin: .zero, size: size))
            ("GRANOLA" as NSString).draw(at: CGPoint(x: 60, y: 80), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 90), .foregroundColor: UIColor.white])
            for i in 0..<8 { UIColor.white.setFill(); c.fill(CGRect(x: 60, y: 260 + i * 60, width: 480 - i * 20, height: 28)) }
        }
        return image.pngData().flatMap(CoachPhoto.init)
    }

    /// The blocks each case's reply became, made before it is drawn.
    @MainActor private static var landed: [String: [CoachBlock]] = [:]

    @MainActor static func talk(
        _ name: String, _ said: String, seed: PreviewJournal.Seed = .threeHabits, theme: Theme? = nil, size: CGSize? = nil,
        prepare: (@MainActor (JournalModel) async -> Void)? = nil, after: (@MainActor (JournalModel) async -> [CoachBlock])? = nil, reply: @escaping @MainActor (JournalModel) -> Reply
    ) -> RenderCase {
        RenderCase(
            name, seed: seed, theme: theme, size: size,
            prepare: { journal in
                await prepare?(journal)
                if let after {
                    landed[name] = await after(journal)
                    return
                }
                let context = PhoneTierContext(
                    journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
                landed[name] = await TalkReply.blocks(reply(journal), heard: said, messageID: "m", context: context)
            }
        ) { _ in
            Threaded([.person(said), ThreadLine(from: .coach, blocks: landed[name] ?? [], read: ReadLine(areas: [.habits]))]) { CoachShell() }
        }
    }
}

/// A long thread open on screen, then a message sent into it and, with `reply`, its answer: where the thread stands after.
struct Arriving: View {
    let reply: [CoachBlock]?
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        Threaded((1...8).flatMap { n in [ThreadLine.person("Question \(n)?"), .coach(.text("Answer \(n), which takes a line or two to read through before the next one."))] }) {
            CoachShell()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(40))
            let id = conversation.append(.person, [CoachBlock(.text("Did I train last week, and what should I do about my knee when I squat?"))])
            conversation.hold(WorkingTurn(messageID: id))
            guard let reply else { return }
            try? await Task.sleep(for: .milliseconds(40))
            conversation.hold(nil)
            conversation.append(.coach, reply, answers: id)
        }
    }
}
