import Actions
import CoachPhone
import XCTest

@testable import Penchant

/// Who answers a sentence: logged here at once, logged here once Claude has found its food, answered here, or Claude.
/// Nothing half-read is answered by the phone.
@MainActor final class PhoneTierTests: XCTestCase {
    private enum Does { case logs, food, foodCard, answers, claude }

    private static let sentences: [(String, Does)] = [
        ("2 vapes", .logs), ("2 coffees", .food), ("had a couple of coffees", .food), ("a glass of wine", .food),
        ("Had two coffees and a vape", .food), ("2 glasses of wine last night", .foodCard),
        ("What\u{2019}s next today?", .answers), ("what's next", .answers), ("what do I need to do today?", .answers),
        ("how many coffees today?", .answers), ("open settings", .answers), ("how do I add a habit?", .answers),
        ("where is the shopping list?", .answers), ("turn on check-ins", .answers), ("check in with me twice a day", .answers),
        ("use pounds", .answers), ("switch to the neon theme", .answers), ("turn off all reminders", .answers),
        ("what's still in me?", .answers), ("make a report for my GP", .answers),
        ("Thanks!", .answers), ("craving a vape", .claude), ("nothing today", .claude), ("alright", .claude),
        ("cheeky glass of wine", .claude), ("average coffees a day", .claude), ("I had 3 coffees yesterday not 2", .claude),
        ("had a couple of beers and a kebab last night, feeling rough", .claude),
        ("had a coffee before my check-in", .claude), ("2 coffees and turn off check-ins", .claude),
        ("how do I lose weight?", .claude), ("what should I eat today?", .claude), ("what's my weight doing?", .claude),
        ("can I skip a session?", .claude), ("rename wine to red wine", .claude), ("delete the last 2 coffees", .claude),
        ("am I drinking more than last month?", .claude), ("move tomorrow's session to Friday", .claude),
        ("I want to start training again, 3 days a week with dumbbells", .claude), ("report a problem with my knee", .claude),
        ("I stopped using my phone in the bathroom so no more coffee today", .claude), ("why do I feel off today", .claude),
    ]

    func testEachSentenceGoesWhereItShould() async {
        for (said, does) in Self.sentences {
            // Nothing tapped today: what is said of a tap within two hours counts once.
            let journal = await PreviewJournal.model(.emptyDay)
            let before = journal.entries.count
            let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
            let reply = await PhoneTier().answer(said, spoken: false, context: context)
            let whole = reply.handOff?.whole != nil
            if whole { XCTAssertEqual(journal.entries.count, before, "\(said) waits for its food") }
            // What the phone does by itself, which is all there is with no Claude.
            let blocks = await reply.byPhone()
            let logged = blocks.contains { if case .receipt(_, _?, false) = $0.kind { true } else { false } }
            let card = blocks.contains { if case .review = $0.kind { true } else { false } }
            let got: Does = whole ? (logged ? .food : card ? .foodCard : .claude) : reply.handOff != nil ? .claude : logged ? .logs : .answers
            XCTAssertEqual(got, does, said)
            if does != .answers || reply.handOff != nil { continue }
            XCTAssertFalse(reply.blocks.isEmpty, said)
            XCTAssertEqual(journal.entries.count, before, said)
        }
    }

    /// What a habit is or may come to is nothing to save, even while Claude cannot be asked.
    func testAFactAboutAHabitIsNoEntry() async {
        let journal = await PreviewJournal.model()
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        for said in ["My coffee is 95 mg of caffeine a cup", "my limit is 4 coffees", "wine is 13% and a glass is 175 ml", "coffee costs 3.50"] {
            let reply = await PhoneTier().answer(said, spoken: false, context: context)
            XCTAssertNotNil(reply.handOff, said)
            XCTAssertNil(reply.handOff?.hint, said)
            XCTAssertTrue(reply.blocks.isEmpty, said)
        }
        let had = await PhoneTier().answer("had 2 coffees, the second was awful", spoken: false, context: context)
        XCTAssertFalse(had.blocks.isEmpty)
    }

    /// A question the coach can't be reached for leaves nothing to log, and a year or a date is no amount.
    func testAQuestionIsNeverSomethingToLog() async {
        let journal = await PreviewJournal.model()
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        func offered(_ said: String) async -> [CoachBlock] { await PhoneTier().answer(said, spoken: false, context: context).byPhone() }
        for said in [
            "list how many coffees I had in each month of 2026", "list my coffees in 2026", "show me coffees for March",
            "so how many vapes was that in 2025", "tell me which day I had 3 coffees", "coffees by month, which month was the worst",
        ] {
            let blocks = await offered(said)
            XCTAssertFalse(blocks.contains { if case .review = $0.kind { true } else if case .receipt = $0.kind { true } else { false } }, said)
        }
        for said in ["coffee in 2026", "coffee 3 December", "vape since 9"] {
            for block in await offered(said) {
                guard case .review(_, let items) = block.kind else { continue }
                for item in items { if case .entry(let e) = item.kind { XCTAssertLessThan(e.quantity, 3, said) } }
            }
        }
    }

    /// "So far" says the day's total, not that many more.
    func testSoFarIsTheDaysTotal() async throws {
        let journal = await PreviewJournal.model()
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        let vape = try XCTUnwrap(journal.habits.first { $0.name == "Vape" }).id
        let before = journal.count(of: vape, on: journal.today)
        _ = await PhoneTier().answer("\(Int(before) + 1) vapes so far today", spoken: false, context: context)
        XCTAssertEqual(journal.count(of: vape, on: journal.today), before + 1)
        let again = await PhoneTier().answer("\(Int(before) + 1) vapes today so far", spoken: false, context: context)
        XCTAssertEqual(journal.count(of: vape, on: journal.today), before + 1)
        XCTAssertNil(again.handOff)
        XCTAssertFalse(again.blocks.isEmpty)
    }

    /// Every suggestion in an empty conversation does something: all here without Claude; with it, the question and the change go there.
    func testTheSuggestionsWork() async {
        for seed in [PreviewJournal.Seed.threeHabits, .switchBuild] {
            let journal = await PreviewJournal.model(seed)
            let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
            for said in CoachTry.words(journal, asksClaude: false) {
                let reply = await PhoneTier().answer(said, spoken: false, context: context)
                XCTAssertTrue(reply.handOff == nil || reply.handOff?.whole != nil, said)
                let blocks = await reply.byPhone()
                XCTAssertFalse(blocks.isEmpty, said)
            }
            for asked in CoachTry.words(journal, asksClaude: true).dropFirst() {
                let reply = await PhoneTier().answer(asked, spoken: false, context: context)
                XCTAssertNotNil(reply.handOff, asked)
            }
        }
    }

    /// Had again, a drink is what it was last time, as many times over, with nobody asked.
    func testADrinkHadBeforeIsLoggedAtOnceWithItsFood() async throws {
        let journal = await PreviewJournal.model()
        let wine = try XCTUnwrap(journal.habits.first { $0.name == "Wine" })
        let glass = MealItemInput(
            name: "Wine", amount: 175, unit: "ml", nutrients: ["kcal": 140, "alcoholG": 18],
            counts: [MealCountInput(habitId: wine.id, quantity: 1, note: "with Sam")])
        _ = await journal.run(MealLog.self, MealLog.Input(day: journal.today.text, time: "08:00", text: "Wine", items: [glass]), via: .coach)
        for _ in 0..<100 where journal.meals.last?.meal.text != "Wine" { try await Task.sleep(for: .milliseconds(20)) }

        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        let reply = await PhoneTier().answer("3 glasses of wine", spoken: false, context: context)
        XCTAssertNil(reply.handOff)
        guard case .meal(let again)? = reply.blocks.lazy.compactMap({ block -> ReviewItem.Kind? in
            block.did.flatMap { FoodCoach.decode(MealLog.Input.self, $0.input) }.map { .meal($0) }
        }).first else { return XCTFail("\(reply.blocks)") }
        XCTAssertEqual(again.items.map(\.amount), [525])
        XCTAssertEqual(again.items[0].nutrients?["kcal"], 420)
        XCTAssertEqual(again.items[0].counts, [MealCountInput(habitId: wine.id, quantity: 3)])
        XCTAssertEqual(again.time, journal.timeWords(journal.clock()))
    }

    /// With no Claude to ask, what the phone did read is still there to tick; words that change something are not
    /// offered as new entries.
    func testWhatWasReadIsKeptForWhenClaudeCannotBeAsked() async {
        let journal = await PreviewJournal.model()
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        let half = await PhoneTier().answer("had 2 coffees and a kebab", spoken: false, context: context)
        XCTAssertTrue(half.blocks.contains { if case .review = $0.kind { true } else { false } })
        let change = await PhoneTier().answer("delete the last 2 coffees", spoken: false, context: context)
        XCTAssertTrue(change.blocks.isEmpty)
        XCTAssertNil(change.handOff?.hint)
    }
}
