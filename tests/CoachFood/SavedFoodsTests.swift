import Actions
import CoachPhone
import Store
import XCTest

@testable import Penchant

/// A saved food is logged at its own figures and serving, whatever read the words and whatever a model answered.
@MainActor final class SavedFoodsTests: XCTestCase {
    /// 37 mg of caffeine per 100 ml, 500 ml a can: 185 mg.
    private func open(counted: Bool = true) async throws -> (JournalModel, ConversationModel, ScriptedCoachTransport, String) {
        let transport = ScriptedCoachTransport()
        let journal = await PreviewJournal.model(.switchBuild)
        await journal.run(HabitCreate.self, .init(name: "Energy drinks", unit: "item", unitLabel: "cans", unitSingular: "can"), confirmed: true)
        await until { journal.habits.contains { $0.name == "Energy drinks" } }
        let habit = try XCTUnwrap(journal.habits.first { $0.name == "Energy drinks" }).id
        try await FoodSeed.drink(journal.runner, ctx: journal.context(via: .sheet), habitID: counted ? habit : nil)
        await until { !journal.coachState.foods.isEmpty }
        let conversation = ConversationModel(journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
        conversation.coach = CoachCenter(journal: journal, transport: transport, consent: DeviceConsentStore(uid: journal.uid, defaults: nil))
        conversation.coach?.consent.enable()
        return (journal, conversation, transport, habit)
    }

    private func until(_ done: () -> Bool) async { for _ in 0..<100 where !done() { try? await Task.sleep(for: .milliseconds(20)) } }

    private func item(_ name: String, _ amount: Double, _ unit: String, caffeine: Double? = nil, counts: String? = nil) -> WireValue {
        var o: [String: WireValue] = ["name": .string(name), "amount": .number(amount), "unit": .string(unit)]
        if let caffeine { o["nutrients"] = .object(["kcal": .number(73), "caffeineMg": .number(caffeine)]) }
        if let counts { o["counts"] = .array([.object(["habitId": .string(counts), "quantity": .number(1)])]) }
        return .object(o)
    }

    private func log(_ heard: String, _ items: [WireValue], _ journal: JournalModel, text: String = "") async -> [MealItem] {
        let settings = SettingsModel(uid: journal.uid, defaults: nil)
        let had = Set(journal.meals.map(\.id))
        let input: [String: WireValue] = ["day": .string(journal.today.text), "text": .string("Drink"), "items": .array(items)]
        let blocks = await TalkReply.blocks(
            Reply(text: text, actions: [ProposedAction(tool: "meal.log", input: .object(input))]), heard: heard, messageID: "m",
            context: PhoneTierContext(journal: journal, settings: settings, navigator: Navigator()))
        XCTAssertTrue(blocks.contains { if case .receipt(_, _?, false) = $0.kind { true } else { false } }, "logged at once, with Undo: \(blocks)")
        await until { journal.meals.contains { !had.contains($0.id) } }
        return journal.meals.first { !had.contains($0.id) }?.meal.items ?? []
    }

    func testWhateverAModelAnswersTheCanIsItsOwn() async throws {
        let (journal, _, _, habit) = try await open()
        let cases: [(String, WireValue, Double, Double)] = [
            ("log a Zorba Quill Mango", item("Zorba Quill Mango", 330, "ml", caffeine: 106), 500, 185),
            ("had a quill mango", item("Quill Mango energy drink", 1, "serving", caffeine: 80), 500, 185),
            ("a can of Zorba Quill Mango at 3", item("Energy drink", 250, "ml", caffeine: 80), 500, 185),
            ("330 ml of a Zorba Quill Mango", item("Zorba Quill Mango", 500, "ml"), 330, 122.1),
            ("half a can of zorba quill mango", item("Zorba Quill Mango", 165, "ml", caffeine: 53), 250, 92.5),
            ("two Zorba Quill Mangos", item("Zorba Quill Mango", 660, "ml", caffeine: 212), 1000, 370),
            ("same again", item("Zorba Quill Mango", 330, "ml"), 500, 185),
            ("another, but only 200ml of it", item("Zorba Quill Mango", 200, "ml"), 200, 74),
        ]
        for (heard, answered, ml, caffeine) in cases {
            let made = await log(heard, [answered], journal)
            XCTAssertEqual(made.count, 1, heard)
            XCTAssertEqual(made.first?.name, "Zorba Quill Mango", heard)
            XCTAssertEqual(made.first?.amount ?? 0, ml, accuracy: 0.01, heard)
            XCTAssertEqual(made.first?.nutrients.values[.caffeineMg] ?? 0, caffeine, accuracy: 0.05, heard)
            XCTAssertEqual(made.first?.saved, true, heard)
            XCTAssertEqual(made.first?.counts?.map(\.habit), [habit], "it counts as it is kept to: \(heard)")
            XCTAssertEqual(made.first?.counts?.first?.amount ?? 0, ml / 500, accuracy: 0.01, heard)
        }
    }

    func testAnotherFoodIsNotTakenForIt() async throws {
        let (journal, _, _, _) = try await open()
        for (heard, name) in [("a mango", "Mango"), ("a Zorba Quill Mango Zero", "Zorba Quill Mango Zero"), ("a coffee", "Coffee")] {
            let made = await log(heard, [item(name, 1, "serving", caffeine: 40)], journal)
            XCTAssertEqual(made.first?.name, name, heard)
            XCTAssertEqual(made.first?.nutrients.values[.caffeineMg], 40, heard)
        }
        let both = await log("2 eggs and a zorba quill mango", [item("Eggs", 2, "serving", caffeine: 0), item("Zorba Quill Mango", 2, "serving")], journal)
        XCTAssertEqual(both.map(\.amount), [2, 500])
    }

    func testAFigureTheCoachGaveForItGoesWithItsSentence() async throws {
        let (journal, _, _, _) = try await open()
        let settings = SettingsModel(uid: journal.uid, defaults: nil)
        let input: [String: WireValue] = ["day": .string(journal.today.text), "text": .string("Zorba"), "items": .array([item("Zorba Quill Mango", 330, "ml", caffeine: 106)])]
        let blocks = await TalkReply.blocks(
            Reply(text: "That's 106 mg of caffeine. Go easy this evening.", actions: [ProposedAction(tool: "meal.log", input: .object(input))]),
            heard: "log a Zorba Quill Mango", messageID: "m", context: PhoneTierContext(journal: journal, settings: settings, navigator: Navigator()))
        XCTAssertEqual(blocks.compactMap { if case .text(let words) = $0.kind { words } else { nil } }, ["Go easy this evening."])
    }

    /// The meal page and the phone's own reading match it the same way, and it brings what it counts as.
    func testTypedAndPickedItCountsAsWell() async throws {
        let (journal, _, _, habit) = try await open()
        let wrong = MealItemInput(name: "Zorba Quill Mango", amount: 330, unit: "ml", est: true, nutrients: ["kcal": 73, "caffeineMg": 122])
        await journal.run(MealLog.self, .init(day: journal.today.text, time: "08:00", text: "Zorba Quill Mango", items: [wrong]), confirmed: true)
        await until { journal.meals.contains { $0.meal.text == "Zorba Quill Mango" } }
        let typed = FoodMatcher(foods: journal.coachState.foods, meals: journal.meals.map(\.meal)).drafts("quill mango at 9")
        XCTAssertEqual(typed.first?.items.first?.nutrients?["caffeineMg"], 185)
        XCTAssertEqual(typed.first?.items.first?.counts?.map(\.habitId), [habit])
        XCTAssertEqual(journal.savedFoods.again(wrong).nutrients?["caffeineMg"], 185, "a wrong figure is not had again")
    }

    /// Every message, whatever its words, carries what the older app's coach was given.
    func testTheCoachIsGivenTheSavedFoodWhateverTheWords() async throws {
        let (_, conversation, transport, _) = try await open()
        await conversation.send("why am I so tired?")
        let sent = try XCTUnwrap(transport.requests.first)
        let food = try XCTUnwrap(sent.parts["foods"]?["foods"]?.array?.first)
        XCTAssertEqual(food["per100"]?["caffeineMg"]?.number, 37)
        XCTAssertEqual(food["serving"]?.number, 500)
        for part in ["meals", "habits", "entries", "plan", "standing", "person", "trainingNow", "mealGuide"] { XCTAssertNotNil(sent.parts[part], part) }
    }

    /// A tap and what the coach is told of it are one entry; "another" is another, and so is one it is told to log apart.
    func testATapToldToTheCoachCountsOnce() async throws {
        let (journal, conversation, _, habit) = try await open()
        let count = { journal.entries.filter { $0.viceID == habit }.count }
        await journal.run(EntryLog.self, .init(habitId: habit, quantity: 1, at: journal.clock().addingTimeInterval(-3600)), via: .oneTap)
        await until { count() == 1 }
        let settings = SettingsModel(uid: journal.uid, defaults: nil)
        let context = PhoneTierContext(journal: journal, settings: settings, navigator: Navigator())
        func tell(_ heard: String) async -> [CoachBlock] {
            let input: [String: WireValue] = ["day": .string(journal.today.text), "text": .string("Zorba"), "items": .array([item("Zorba Quill Mango", 1, "serving")])]
            return await TalkReply.blocks(Reply(text: "", actions: [ProposedAction(tool: "meal.log", input: .object(input))]), heard: heard, messageID: "m", context: context)
        }
        let told = await tell("had a Zorba Quill Mango")
        await until { journal.meals.contains { $0.meal.text == "Zorba Quill Mango" } }
        XCTAssertEqual(count(), 1, "counted once")
        guard case .confirm(.action(let apart))? = told.last?.kind else { return XCTFail("\(told)") }
        XCTAssertEqual(apart.button, ActionProposal.another)
        conversation.append(.coach, told)
        await conversation.confirm(told.last!)
        await until { count() == 2 }
        XCTAssertEqual(count(), 2)
        XCTAssertEqual(journal.meals.filter { $0.meal.text == "Zorba Quill Mango" }.count, 1, "the meal is logged once, with an entry of its own")
        _ = await tell("another Zorba Quill Mango")
        await until { count() == 3 }
        XCTAssertEqual(count(), 3)
        let coachs = journal.entries.first { $0.viceID == habit && $0.content.loggedVia == .coach }
        XCTAssertNotNil(coachs?.content.writtenAtMs, "a tap since is told by when each was written")
        _ = await journal.logOne(journal.habit(habit)!)
        XCTAssertNotNil(journal.offer?.coachHas, "a tap now is offered as the coach's")
    }

    private static func kept(_ name: String, brand: String?) -> CoachState.Food {
        var o = JSONObject([
            "name": .string(name), "unit": .string("g"), "source": .string("label"), "at": .int(0), "serving": .int(50), "per100": .object(JSONObject(["kcal": .int(73)])),
        ])
        if let brand { o["brand"] = .string(brand) }
        return CoachState.read(.object(JSONObject(["foods": .array([.object(o)])]))).foods[0]
    }

    /// iOS stops an app that holds its main thread for ten seconds, which a long message over a full list of foods once did.
    func testALongMessageIsReadAgainstManyFoodsAtOnce() {
        let makers = ["Zorba", "Harlow", "Pell and Co", nil], kinds = ["Mango", "Oat Bar", "Tomato Soup", "Rye Loaf", "Greek Yoghurt"]
        let foods = (0..<80).map { n in
            Self.kept("\(["Quill", "Amber", "Fenwick", "Marsh"][n / 20]) \(kinds[n % 5]) \(n)", brand: makers[n / 5 % 4])
        }
        let heard = String(repeating: "I had some toast with butter, a big glass of milk and then half an apple at 10:30, ", count: 5) + "and a Harlow Quill Oat Bar 6"
        let took = ContinuousClock().measure {
            let settled = SavedFoods(foods).settle([[MealItemInput(name: "Oat bar", amount: 1, unit: "serving")]], heard: heard)
            XCTAssertEqual(settled[0][0].name, "Quill Oat Bar 6")
        }
        print("SPEED \(heard.split(separator: " ").count) words against \(foods.count) foods: \(took)")
        XCTAssertLessThan(took, .seconds(1))
    }
}
