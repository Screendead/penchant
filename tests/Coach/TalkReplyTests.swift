import Actions
import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

@MainActor final class TalkReplyTests: XCTestCase {
    private func open(_ seed: PreviewJournal.Seed = .threeHabits) async -> (JournalModel, ConversationModel, PhoneTierContext) {
        let journal = await PreviewJournal.model(seed)
        let settings = SettingsModel(uid: journal.uid, defaults: nil), navigator = Navigator()
        let conversation = ConversationModel(journal: journal, settings: settings, navigator: navigator)
        return (journal, conversation, PhoneTierContext(journal: journal, settings: settings, navigator: navigator))
    }

    private func action(_ tool: String, _ input: [String: WireValue]) -> ProposedAction { ProposedAction(tool: tool, input: .object(input)) }

    private func until(_ done: () -> Bool) async { for _ in 0..<60 where !done() { try? await Task.sleep(for: .milliseconds(50)) } }

    /// Proposes `action`, checks its card says `words` and changes nothing, then taps it.
    private func tap(_ action: ProposedAction, _ words: String, _ conversation: ConversationModel, _ context: PhoneTierContext) async throws {
        let blocks = await TalkReply.blocks(Reply(text: "", actions: [action]), heard: "", messageID: "m", context: context)
        guard case .confirm(let proposal)? = blocks.first?.kind, blocks.count == 1 else { return XCTFail("\(blocks)") }
        XCTAssertTrue(proposal.line.contains(words), proposal.line)
        conversation.append(.coach, blocks)
        await conversation.confirm(blocks[0])
        let kinds = conversation.messages.last?.blocks.map(\.kind) ?? []
        guard case .receipt(_, _, false)? = kinds.first else { return XCTFail("\(kinds)") }
    }

    func testDeletingAnEntryWaitsForItsCard() async throws {
        let (journal, conversation, context) = await open()
        let last = try XCTUnwrap(journal.entries.max { $0.createdAt.date < $1.createdAt.date })
        let habit = try XCTUnwrap(journal.habit(last.viceID))
        let delete = action("entry.delete", ["entryId": .string(last.id)])
        let line = "Delete \(habit.name), \(journal.amountWords(journal.amount(of: last), of: habit)), "
        _ = await TalkReply.blocks(Reply(text: "", actions: [delete]), heard: "", messageID: "m", context: context)
        XCTAssertTrue(journal.entries.contains { $0.id == last.id })
        try await tap(delete, line, conversation, context)
        await until { !journal.entries.contains { $0.id == last.id } }
        XCTAssertFalse(journal.entries.contains { $0.id == last.id })
    }

    func testAMixedSentenceKeepsItsMealAndMoodBesideTheEntry() async throws {
        let (journal, _, _) = await open(.switchBuild)
        let yesterday = journal.today.adding(days: -1).text
        let wine = try XCTUnwrap(journal.habits.firstIndex { $0.name == "Wine" }) + 1
        let kebab = WireValue.object([
            "name": .string("Kebab"), "amount": .number(1), "unit": .string("serving"), "nutrients": .object(["kcal": .number(700)]),
        ])
        let rows = WordsToEntries.review(
            [
                action("entry.log", ["habit": .number(Double(wine)), "amount": .number(2), "date": .string(yesterday), "time": .string("21:00")]),
                action("meal.log", ["day": .string(yesterday), "text": .string("Kebab"), "items": .array([kebab])]),
                action("mood.log", ["family": .string("fear"), "word": .string("anxious"), "strength": .number(4)]),
            ], text: "a couple of glasses and a kebab last night, feeling anxious", journal: journal)
        XCTAssertEqual(rows.filter(\.ticked).count, 3, "\(rows.map(\.line))")
        XCTAssertEqual(rows.count, 3)
        guard case .mood(let mood)? = rows.last?.kind else { return XCTFail("\(rows)") }
        XCTAssertEqual(mood.strength, 4)
    }

    func testRenamingAHabit() async throws {
        let (journal, conversation, context) = await open()
        let wine = try XCTUnwrap(journal.habits.first { $0.name == "Wine" })
        try await tap(
            action("habit.edit", ["habitId": .string(wine.id), "name": .string("Alcohol")]), "Rename Wine to Alcohol?", conversation, context)
        await until { journal.habit(wine.id)?.name == "Alcohol" }
        XCTAssertEqual(journal.habit(wine.id)?.name, "Alcohol")
    }

    func testFixingAMealAndSavingAFood() async throws {
        let (journal, conversation, context) = await open(.switchBuild)
        let item = WireValue.object([
            "name": .string("Porridge"), "amount": .number(2), "unit": .string("serving"),
            "nutrients": .object(["kcal": .number(420), "proteinG": .number(16)]),
        ])
        try await tap(
            action("meal.fix", ["mealId": .string("seed-meal"), "items": .array([item])]), "420\u{00A0}kcal, 16 g\u{00A0}protein", conversation, context)
        await until { journal.meals.first { $0.id == "seed-meal" }?.meal.items.count == 1 }
        XCTAssertEqual(journal.meals.first { $0.id == "seed-meal" }?.meal.items.first?.amount, 2)

        let figures = WireValue.object([
            "unit": .string("g"), "basis": .number(100), "nutrients": .object(["kcal": .number(450), "proteinG": .number(10)]),
        ])
        try await tap(
            action("food.save", ["name": .string("Granola"), "figures": figures]), "Save Granola?\n450\u{00A0}kcal, 10 g\u{00A0}protein per 100 g",
            conversation, context)
        await until { journal.coachState.foods.contains { $0.name == "Granola" } }
        XCTAssertTrue(journal.coachState.foods.contains { $0.name == "Granola" })
    }

    /// What applies at once lands in the reply's order with Undo; a record that is gone is refused in words.
    func testChangesThatNeedNoTapLandWithUndo() async throws {
        let (journal, _, context) = await open()
        let reply = Reply(
            text: "Noted.",
            actions: [
                action("day.note", ["day": .string(journal.today.text), "text": .string("Slept badly")]),
                action("entry.delete", ["entryId": .string("nope")]),
            ])
        let kinds = await TalkReply.blocks(reply, heard: "", messageID: "m", context: context).map(\.kind)
        XCTAssertEqual(kinds.count, 2, "words written before the refusal are dropped")
        guard case .receipt(_, _?, false)? = kinds.first, case .receipt(_, nil, true)? = kinds.last else { return XCTFail("\(kinds)") }
        await until { journal.dayNote(on: journal.today)?.text == "Slept badly" }
        XCTAssertEqual(journal.dayNote(on: journal.today)?.text, "Slept badly")
    }

    /// Praise is the message: what the same reply changed comes under it.
    func testPraiseLeadsWhatChanged() async throws {
        let (journal, _, context) = await open(.switchBuild)
        let reply = Reply(
            text: "",
            actions: [
                action("day.note", ["day": .string(journal.today.text), "text": .string("Slept badly")]),
                action("coach.commend", ["title": .string("Rain run"), "text": .string("6 km when staying in was easier.")]),
            ])
        let blocks = await TalkReply.blocks(reply, heard: "", messageID: "m", context: context)
        XCTAssertEqual(blocks.map { $0.did?.tool }, ["coach.commend", "day.note"], "\(blocks.map(\.kind))")
    }

    /// "Dumbbells only, Mondays and Fridays", then a session with them: the second is checked against what the first wrote.
    func testAKitChangeCountsForTheNextAction() async throws {
        let (journal, _, context) = await open(.switchBuild)
        XCTAssertEqual(journal.trainingProfile?.equipment, [])
        let reply = Reply(
            text: "",
            actions: [
                action("training.setProfile", ["equipment": .array([.string("dumbbells")])]),
                action("session.add", ["day": .string(journal.today.adding(days: 1).text), "activity": .string("goblet-squat-db")]),
            ])
        let kinds = await TalkReply.blocks(reply, heard: "", messageID: "m", context: context).map(\.kind)
        XCTAssertEqual(kinds.filter { if case .receipt(_, _, false) = $0 { true } else { false } }.count, 2, "\(kinds)")
    }

    /// "Redo next week and put the first one on today": the week written numbers its sessions afresh, and the coach names
    /// the one to move as it was shown it.
    func testASessionOfAWeekWrittenInTheSameReplyIsStillFound() async throws {
        let (journal, _, context) = await open(.switchBuild)
        let monday = journal.today.monday.adding(days: 7)
        let first = try XCTUnwrap(journal.scheduled(count: 14).first { ($0.ref ?? "") >= monday.text })
        let ref = try XCTUnwrap(first.ref)
        let spec = WordsToEntries.wire(.object(try XCTUnwrap(snapshotOf(first.plan)).spec.json))
        let reply = Reply(
            text: "",
            actions: [
                action(
                    "plan.setWeek",
                    [
                        "weekStart": .string(monday.text), "why": .string("Dumbbells first."),
                        "sessions": .array([.object(["day": .string(String(ref.prefix(10))), "session": spec])]),
                    ]),
                action("session.doToday", ["session": .string(ref)]),
            ])
        _ = await TalkReply.apply(action("coach.setRunsPlan", ["on": .bool(true)]), journal: journal, confirmed: true)
        await until { journal.coachState.runsPlan }
        let kinds = await TalkReply.blocks(reply, heard: "", messageID: "m", context: context).map(\.kind)
        XCTAssertEqual(kinds.filter { if case .receipt(_, _, false) = $0 { true } else { false } }.count, 2, "\(kinds)")
        XCTAssertTrue(journal.scheduled(count: 1).contains { $0.plan.title == first.plan.title })
    }

    /// The knee's swaps share sessions and weeks, and the store takes a plan change back only while it is its week's last.
    /// Taking back the first row leaves the others made; taking back the rest leaves the plan as it was.
    func testARowOfSwapsIsTakenBackWhateverCameAfterIt() async throws {
        let (journal, conversation, context) = await open(.switchBuild)
        await ProgressRenders.seed(journal)
        _ = await TalkReply.apply(action("training.setProfile", ["equipment": .array([.string("dumbbells")])]), journal: journal)
        let lifts = { () -> [String] in
            journal.scheduled(count: 14).map { s in "\(s.ref ?? "") \(s.plan.groups.flatMap(\.blocks).map(\.name))" }
        }
        let before = lifts()
        let blocks = await TalkReply.blocks(TalkRenders.knee(journal), heard: "", messageID: "m", context: context)
        conversation.append(.coach, blocks)
        let rows = { ChangeRow.rows(conversation.messages.last!.blocks).filter { ChangeRow.inPlan($0.blocks[0]) } }
        XCTAssertGreaterThan(rows().count, 1)
        XCTAssertGreaterThan(rows()[0].blocks.count, 1)
        XCTAssertNotEqual(lifts(), before)

        let made = lifts()
        await conversation.takeBack(rows()[0].blocks)
        await until { lifts() != made }
        XCTAssertEqual(rows().map(\.isUndone), [true] + Array(repeating: false, count: rows().count - 1))
        XCTAssertTrue(rows().dropFirst().flatMap(\.blocks).allSatisfy(conversation.canUndo))
        XCTAssertNotEqual(lifts(), before)

        for at in rows().indices.dropFirst() { await conversation.takeBack(rows()[at].blocks) }
        await until { lifts() == before }
        XCTAssertEqual(lifts(), before)
    }

    /// Every part a talk turn attaches or looks up is under one area, and none leaves with its area unticked.
    func testNoPartLeavesOutsideATickedArea() async throws {
        let (journal, _, context) = await open(.switchBuild)
        let ask = CoachAsk(text: "delete the last meal, and change my plan and that mood")
        let parts = await TalkCoach().parts(ask, attach: Array(TalkParts.areas.keys), context: context)
        XCTAssertTrue(Set(parts.keys).isSuperset(of: ["habits", "entries", "foodToday", "meals", "trainingNow", "plan"]))
        for (name, part) in parts {
            XCTAssertEqual(part.area, TalkParts.areas[name], name)
            XCTAssertNil(part.sendable(under: Set(CoachArea.allCases).subtracting([part.area])), name)
        }
        for (name, area) in TalkParts.areas {
            let call = ToolCall(id: "1", tool: "look_up", input: .object(["part": .string(name)]))
            let refused = await TalkCoach().tool(call, areas: Set(CoachArea.allCases).subtracting([area]), context: context)
            XCTAssertEqual(refused.refused, "area", name)
            XCTAssertEqual(refused.output, .null, name)
            let read = await TalkCoach().tool(call, areas: Set(CoachArea.allCases), context: context)
            XCTAssertNil(read.refused, name)
            XCTAssertEqual(read.areas, [area], name)
        }
        _ = journal
    }

    /// A reply never lands blank, and a link this build cannot open is not shown.
    func testAnEmptyReplyIsAFailureCard() async {
        let (_, _, context) = await open()
        let empty = await TalkReply.blocks(Reply(text: " "), heard: "", messageID: "m", context: context)
        XCTAssertEqual(empty.map(\.kind), [.gate(.failed(.other, messageID: "m"))])
        let link = WireBlock(type: "link", id: "t", alt: "", fields: .object(["target": .object(["route": .string("trends")])]))
        let unknown = await TalkReply.blocks(Reply(text: "Look.", blocks: [link]), heard: "", messageID: "m", context: context)
        XCTAssertEqual(unknown.map(\.kind), [.text("Look.")])
    }
}

extension TalkReplyTests {
    /// A setting is made when asked for and its row takes it back; only what sends more off the phone waits for a tap.
    func testASettingAskedForIsMadeAndCanBeTakenBack() async throws {
        let journal = await PreviewJournal.model()
        let settings = SettingsModel(uid: journal.uid, defaults: nil), navigator = Navigator()
        let conversation = ConversationModel(journal: journal, settings: settings, navigator: navigator)
        let context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
        let neon = await PhoneTier().answer("switch to the neon theme", spoken: false, context: context).blocks
        XCTAssertEqual(settings.name(.theme), "neon")
        conversation.append(.coach, neon)
        XCTAssertTrue(conversation.canTakeBack(neon[0]))
        await conversation.takeBack(neon)
        XCTAssertEqual(settings.name(.theme), "paper")
        _ = await PhoneTier().answer("Terminal", spoken: false, context: context)
        XCTAssertEqual(settings.name(.theme), "terminal", "its name alone is enough")

        settings.set(.crashReports, .on(false))
        let asked = await PhoneTier().answer("turn on crash reports", spoken: false, context: context).blocks
        XCTAssertFalse(settings.isOn(.crashReports))
        guard case .confirm? = asked.first?.kind else { return XCTFail("\(asked)") }
        conversation.append(.coach, asked)
        await conversation.confirm(asked[0])
        XCTAssertTrue(settings.isOn(.crashReports))
    }

    /// "had a coffee at 9 after the gym": the note is what the entry does not already say, in the person's words.
    func testANoteIsCutToWhatItAdds() async throws {
        let journal = await PreviewJournal.model()
        let coffee = try XCTUnwrap(journal.habits.first { $0.name == "Coffee" })
        for (said, kept) in [
            ("a coffee at 9", nil), ("two cups of coffee", nil), ("last night", nil), ("after the gym", "after the gym"),
            ("coffee with Sam", "with Sam"), ("cup of decaf at 10 last night", "decaf"), ("a coffee at 9 after the gym", "after the gym"),
        ] {
            XCTAssertEqual(WordsToEntries.note(said, beyond: coffee, journal), kept, said)
        }
    }

    /// "a coffee at 10 last night and two slices of pizza": the pizza was then too, and the card says so.
    func testAMealSaidInTheSameBreathTakesTheSameTime() async throws {
        let journal = await PreviewJournal.model()
        let coffee = try XCTUnwrap(WordsToEntries.numbered(journal).first { journal.habit($0.habit.id)?.name == "Coffee" })
        let yesterday = journal.today.adding(days: -1)
        let said = "coffee at 10 last night and two slices of pizza"
        let rows = WordsToEntries.review(
            [
                ProposedAction(tool: "entry.log", input: .object([
                    "habit": .number(Double(coffee.number)), "amount": .number(1), "date": .string(yesterday.text), "time": .string("22:00"),
                    "note": .string(""), "tags": .array([]),
                ])),
                ProposedAction(tool: "meal.log", input: .object([
                    "day": .string(yesterday.text), "text": .string("two slices of pizza"), "items": .array([]),
                ])),
            ], text: said, journal: journal)
        XCTAssertEqual(rows.map { journal.words($0).title }, ["Coffee, 1 cup", "Two slices of pizza"])
        XCTAssertEqual(rows.map { journal.words($0).when }, Array(repeating: "22:00, \(journal.dayWords(yesterday))", count: 2))
    }
}

extension TalkReplyTests {
    /// What the food desk changes on the shelves: made at once under the coach's names, and taken back from its row.
    func testAShopAndAChildsDislikesAreMadeAndTakenBack() async throws {
        let journal = await PreviewJournal.model(.mealWeek)
        let settings = SettingsModel(uid: journal.uid, defaults: nil), navigator = Navigator()
        let conversation = ConversationModel(journal: journal, settings: settings, navigator: navigator)
        let context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
        func settle(_ done: () -> Bool) async { for _ in 0..<60 where !done() { try? await Task.sleep(for: .milliseconds(50)) } }
        let shops = journal.shops.count, dislikes = journal.children[0].value.dislikes
        let reply = Reply(
            text: "",
            actions: [
                ProposedAction(tool: "spend.log", input: .object(["total": .number(40)])),
                ProposedAction(tool: "child.draft", input: .object(["childId": .string("c1"), "dislikes": .string("Peas")])),
            ])
        conversation.append(.coach, await TalkReply.blocks(reply, heard: "", messageID: "m", context: context))
        await settle { journal.shops.count == shops + 1 && journal.children[0].value.dislikes == "Peas" }
        XCTAssertEqual(journal.shops.count, shops + 1)
        XCTAssertTrue(journal.shops.contains { $0.entry.total == 40 })
        XCTAssertEqual(journal.children[0].value.dislikes, "Peas")
        let rows = ChangeRow.rows(conversation.messages[0].blocks)
        XCTAssertEqual(rows.count, 2)
        for row in rows { await conversation.takeBack(row.blocks) }
        await settle { journal.shops.count == shops && journal.children[0].value.dislikes == dislikes }
        XCTAssertEqual(journal.shops.count, shops)
        XCTAssertEqual(journal.children[0].value.dislikes, dislikes)
    }
}
