import Foundation
import Store
import Testing

@testable import Actions

private func meal(_ j: MemoryJournal, _ id: String) async throws -> JSONObject? {
    try await j.record(.meals, id: id)?.opened
}

@Test func mealLogWritesWhatTheFrozenReaderReadsAndUndoes() async throws {
    let (j, run) = try await World.journal()
    let porridge = MealItemInput(name: "Porridge", amount: 1, unit: "serving", nutrients: ["kcal": 300, "proteinG": 11.5])
    let r = try await run.run(
        MealLog.self, .init(day: "2026-12-18", time: "08:00", text: " Porridge ", items: [porridge]), ctx: World.ctx())
    applied(r)
    #expect(r.words == "Logged: Porridge. 12 g protein.")
    let id = try #require(r.refs.first?.id)
    let stored = try #require(try await meal(j, id))
    let read = try #require(Meal.read(.object(stored)))
    #expect(read.text == "Porridge" && read.time == "08:00" && read.via == .food)
    #expect(read.items.first?.nutrients.values[.proteinG] == 11.5)
    #expect(read.items.first?.est == true)
    #expect(read.json == stored, "written exactly as the reader writes it back")
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    #expect(try await j.record(.meals, id: id) == nil)
}

@Test func mealLogWithNoFiguresIsWordsOnly() async throws {
    let (j, run) = try await World.journal()
    let r = try await run.run(MealLog.self, .init(day: "2026-12-17", text: "Soup"), ctx: World.ctx(via: .coach))
    applied(r)
    let wordsID = try #require(r.refs.first?.id)
    let stored = try #require(try await meal(j, wordsID))
    let read = try #require(Meal.read(.object(stored)))
    #expect(read.items.isEmpty && read.via == nil)
}

@Test func mealLogRefusals() async throws {
    let (_, run) = try await World.journal()
    func outcome(_ i: MealLog.Input) async throws -> Outcome { try await run.run(MealLog.self, i, ctx: World.ctx()).outcome }
    #expect(try await outcome(.init(day: "2026-12-19", text: "Toast")) == .refused([.future]))
    #expect(try await outcome(.init(day: "2026-12-18", time: "13:30", text: "Toast")) == .refused([.future]))
    let heavy = MealItemInput(name: "Chicken", amount: 100, unit: "g", nutrients: ["proteinG": 120])
    #expect(try await outcome(.init(day: "2026-12-18", text: "Chicken", items: [heavy])) == .refused([.amount]))
    let off = MealItemInput(name: "Toast", amount: 1, unit: "serving", nutrients: ["kcal": 900, "proteinG": 5, "carbG": 20, "fatG": 2])
    #expect(try await outcome(.init(day: "2026-12-18", text: "Toast", items: [off])) == .refused([.changed]))
}

@Test func mealFixKeepsWhatItDoesNotChangeAndRestores() async throws {
    let (j, run) = try await World.journal()
    let content = JSONObject([
        "v": .int(1), "day": .string("2026-12-17"), "time": .string("19:00"), "text": .string("Curry"),
        "items": .array([
            .object(JSONObject([
                "name": .string("Curry"), "amount": .int(1), "unit": .string("serving"), "est": .bool(true),
                "nutrients": .object(JSONObject(["kcal": .int(700), "cholineMg": .int(90)])), "later": .bool(true),
            ]))
        ]),
        "at": .int(1_797_000_000_000), "later": .string("kept"),
    ])
    try await j.apply(
        Writes.createRecord(.meals, id: "m-1", ownerID: World.person, createdAt: World.now, content: content, sealer: World.sealer),
        action: "seed")
    let r = try await run.run(MealFix.self, .init(mealId: "m-1", time: "20:00"), ctx: World.ctx(), confirmed: true)
    applied(r)
    let after = try #require(try await meal(j, "m-1"))
    #expect(after["time"] == .string("20:00"))
    #expect(after["later"] == .string("kept"))
    #expect(after["items"] == content["items"])
    #expect(Meal.read(.object(after))?.items.first?.nutrients.values[.cholineMg] == 90)
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    #expect(try await meal(j, "m-1") == content)

    let c = try await run.run(MealCountAs.self, .init(mealId: "m-1", habitId: "h-wine"), ctx: World.ctx())
    applied(c)
    let countedDoc = try #require(try await meal(j, "m-1"))
    let counted = try #require(Meal.read(.object(countedDoc)))
    let link = try #require(counted.items.first?.counts?.first)
    #expect(link.habit == "h-wine" && link.amount == 1)
    let entries = await j.entries()
    #expect(entries.contains { $0.id == link.entry })
    applied(try await run.undo(try #require(c.undo), ctx: World.ctx()))
    let after2 = await j.entries()
    #expect(!after2.contains { $0.id == link.entry })

    let d = try await run.run(MealDelete.self, .init(mealId: "m-1"), ctx: World.ctx(), confirmed: true)
    applied(d)
    #expect(try await meal(j, "m-1") == nil)
    let deleteUndo = try #require(d.undo)
    applied(try await run.undo(deleteUndo, ctx: World.ctx()))
    #expect(try await meal(j, "m-1") == content)
}

/// A meal counted as a drink writes an entry and the meal: both in one batch, so neither lands without the other.
@Test func anActionsWritesGoTogether() async throws {
    let journal = BatchingJournal(sealer: World.sealer)
    let run = ActionRunner(journal: journal, sealer: World.sealer)
    let ref = { RecordRef(.checkIns, $0) }
    let one = try Writes.createRecord(.checkIns, id: "a", ownerID: "u", createdAt: Date(), content: JSONObject(), sealer: World.sealer)
    let two = try Writes.createRecord(.checkIns, id: "b", ownerID: "u", createdAt: Date(), content: JSONObject(), sealer: World.sealer)
    try await run.write([one, two], action: "test")
    #expect(await journal.batches == [[ref("a"), ref("b")]])
    // One document twice (an answer replaced) goes as one call too, so that the store can refuse it before either lands.
    try await run.write([Writes.delete(.checkIns, id: "a"), one], action: "test")
    #expect(await journal.batches == [[ref("a"), ref("b")], [ref("a"), ref("a")]])
}

private actor BatchingJournal: Journal {
    let inner: MemoryJournal
    var batches: [[RecordRef]] = []
    init(sealer: Sealer) { inner = MemoryJournal(sealer: sealer, now: Date()) }
    func habits() async throws -> [Habit] { [] }
    func entry(id: String) async throws -> Entry? { nil }
    func hasEntries(habitID: String) async throws -> Bool { false }
    func dayNote(id: String) async throws -> DayNote? { nil }
    func record(_ c: StoreCollection, id: String) async throws -> SealedRecord? { nil }
    func apply(_ write: DocumentWrite, action: String) async throws { batches.append([RecordRef(write.collection, write.id)]) }
    func apply(_ writes: [DocumentWrite], action: String) async throws {
        batches.append(writes.map { RecordRef($0.collection, $0.id) })
    }
}
