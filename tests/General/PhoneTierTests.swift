import CoachPhone
import XCTest

@testable import Penchant

/// Who answers a sentence: logged here at once, answered here, or Claude. Nothing half-read is answered by the phone.
@MainActor final class PhoneTierTests: XCTestCase {
    private enum Does { case logs, card, answers, claude }

    private static let sentences: [(String, Does)] = [
        ("2 coffees", .logs), ("had a couple of coffees", .logs), ("a glass of wine", .logs), ("Had two coffees and a vape", .logs),
        ("2 glasses of wine last night", .card),
        ("What\u{2019}s next today?", .answers), ("what's next", .answers), ("what do I need to do today?", .answers),
        ("how many coffees today?", .answers), ("open settings", .answers), ("how do I add a habit?", .answers),
        ("where is the shopping list?", .answers), ("turn on check-ins", .answers), ("check in with me twice a day", .answers),
        ("use pounds", .answers), ("switch to the neon theme", .answers), ("turn off all reminders", .answers),
        ("what's still in me?", .answers), ("make a report for my GP", .answers),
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
            let journal = await PreviewJournal.model()
            let before = journal.entries.count
            let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
            let reply = await PhoneTier().answer(said, spoken: false, context: context)
            let logged = reply.blocks.contains { if case .receipt(_, _?, false) = $0.kind { true } else { false } }
            let card = reply.blocks.contains { if case .review = $0.kind { true } else { false } }
            let got: Does = reply.handOff != nil ? .claude : logged ? .logs : card ? .card : .answers
            XCTAssertEqual(got, does, said)
            if does != .answers || reply.handOff != nil { continue }
            XCTAssertFalse(reply.blocks.isEmpty, said)
            XCTAssertEqual(journal.entries.count, before, said)
        }
    }

    /// Every suggestion in an empty conversation does something: all here without Claude; with it, the question and the change go there.
    func testTheSuggestionsWork() async {
        for seed in [PreviewJournal.Seed.threeHabits, .switchBuild] {
            let journal = await PreviewJournal.model(seed)
            let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
            for said in CoachTry.words(journal, asksClaude: false) {
                let reply = await PhoneTier().answer(said, spoken: false, context: context)
                XCTAssertNil(reply.handOff, said)
                XCTAssertFalse(reply.blocks.isEmpty, said)
            }
            for asked in CoachTry.words(journal, asksClaude: true).dropFirst() {
                let reply = await PhoneTier().answer(asked, spoken: false, context: context)
                XCTAssertNotNil(reply.handOff, asked)
            }
        }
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
