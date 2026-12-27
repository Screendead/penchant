import Foundation
import Store
import Testing

@testable import Actions

/// `MemoryJournal` with the coach state seam: the state kept as its plaintext and `rev`, and a write taken only
/// while `rev` is the one it was based on. `beatOnce` writes `beat` first, as another device would.
actor FoodJournal: Journal {
    let inner: MemoryJournal
    var copy: CoachStateCopy?
    var beat: Data?
    var writes = 0

    init(state: String?) {
        inner = MemoryJournal(sealer: World.sealer, now: World.now.addingTimeInterval(-86400))
        copy = state.map { CoachStateCopy(plaintext: Data($0.utf8), rev: 3) }
    }

    func beatOnce(_ state: String) { beat = Data(state.utf8) }

    func habits() async throws -> [Habit] { try await inner.habits() }
    func entry(id: String) async throws -> Entry? { try await inner.entry(id: id) }
    func hasEntries(habitID: String) async throws -> Bool { try await inner.hasEntries(habitID: habitID) }
    func dayNote(id: String) async throws -> DayNote? { try await inner.dayNote(id: id) }
    func record(_ c: StoreCollection, id: String) async throws -> SealedRecord? { try await inner.record(c, id: id) }
    func apply(_ w: DocumentWrite, action: String) async throws { try await inner.apply(w, action: action) }

    func coachState() async throws -> CoachStateCopy? { copy }

    func applyCoachState(_ w: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        if let beat {
            self.beat = nil
            copy = CoachStateCopy(plaintext: try CoachState.rewrite(beat), rev: (copy?.rev ?? 0) + 1)
        }
        guard copy?.rev == rev else { throw CoachStateWriteError.stale }
        #expect(CollectionTable.violations(w).isEmpty)
        guard case .value(.bytes(let sealed))? = w["sealed"], case .value(.int(let next))? = w["rev"] else {
            throw MemoryJournal.Rejected()
        }
        #expect(w.op == (rev == nil ? .create : .update))
        #expect(next == (rev ?? 0) + 1)
        let plaintext = try World.sealer.openFile(sealed, context: SealContext.document("coachState", w.id))
        copy = CoachStateCopy(plaintext: plaintext, rev: next)
        writes += 1
    }
}

private let skyr = """
    {"name":"Skyr","brand":"Arla","unit":"g","per100":{"kcal":63,"proteinG":11,"vitDUg":1.2},"serving":150,\
    "source":"label","at":1793655600000,"photo":"f3","counts":{"size":150,"habits":[{"habit":"h-wine","amount":1}]}}
    """
private let state = """
    {"v":6,"rev":3,"runsPlan":true,"foods":[\(skyr),{"name":"Rice","unit":"g","per100":{"kcal":130},\
    "source":"estimate","at":1793655600000}],"usuals":{"h-wine":{"food":"Rice","amount":1,"unit":"serving",\
    "at":1793655600000}},"intake":{"answers":{"kit.gymKit":{"at":1793655600000,"choices":["Rope"]}}}}
    """

private func run<A: Action>(_ a: A.Type, _ i: A.Input, _ j: FoodJournal) async throws -> ActionReceipt {
    try await ActionRunner(journal: j, sealer: World.sealer).run(a, i, ctx: World.ctx(), confirmed: true)
}

private func meal(_ j: FoodJournal) async throws -> StoredDocument? {
    let content = JSONObject([
        "v": .int(1), "day": .string("2026-12-18"), "text": .string("Skyr"), "at": .int(1_796_000_000_000),
        "items": .array([
            .object(
                JSONObject([
                    "name": .string("Skyr"), "food": .bool(true), "amount": .int(150), "unit": .string("g"),
                    "est": .bool(false), "nutrients": .object(JSONObject(["kcal": .int(95), "proteinG": .double(16.5)])),
                ]))
        ]),
    ])
    if await j.inner.stored(.meals, "m-1") == nil {
        try await j.apply(
            try Writes.createRecord(.meals, id: "m-1", ownerID: World.person, createdAt: World.now, content: content, sealer: World.sealer),
            action: "seed")
    }
    return await j.inner.stored(.meals, "m-1")
}

@Test func savingTheFirstFoodCreatesTheStateAtRevOne() async throws {
    let j = FoodJournal(state: nil)
    let figures = FoodFigures(unit: "ml", basis: 250, nutrients: ["kcal": 115, "proteinG": 2.5])
    let r = try await run(FoodSave.self, .init(name: " Oat milk ", figures: figures, serving: 250), j)
    #expect(r.outcome == .applied)
    let copy = try #require(await j.copy)
    #expect(copy.rev == 1)
    let food = try #require(copy.state.foods.first)
    #expect(food.name == "Oat milk" && food.unit == .ml && food.serving == 250 && food.source == .label)
    #expect(food.per100.values == [.kcal: 46, .proteinG: 1])
    #expect(CoachState.decode(try CoachState.rewrite(copy.plaintext)).foods == copy.state.foods, "a frozen rewrite keeps it")
}

@Test func editKeepsWhatItDoesNotNameAndNoMealChanges() async throws {
    let j = FoodJournal(state: state)
    let before = try await meal(j)
    var input = FoodEdit.Input(food: "skyr")
    input.name = "Skyr, plain"
    input.figures = FoodFigures(unit: "g", basis: 100, nutrients: ["kcal": 64, "proteinG": 11])
    #expect(try await run(FoodEdit.self, input, j).outcome == .applied)
    let s = try #require(await j.copy).state
    let food = try #require(s.foods.last)
    #expect(food.name == "Skyr, plain" && food.brand == "Arla" && food.photo == "f3" && food.serving == 150)
    #expect(food.counts?.habits.first?.habit == "h-wine")
    #expect(food.per100.values == [.kcal: 64, .proteinG: 11])
    #expect(s.foods.map(\.name) == ["Rice", "Skyr, plain"], "the edited food is the most recently used")
    #expect(s.runsPlan && s.intake.answers.count == 1 && s.rev == 4)
    #expect(try await meal(j)?["sealed"] == before?["sealed"])
}

@Test func whatAFoodCountsAsIsSetByItsServing() async throws {
    let j = FoodJournal(state: state)
    var input = FoodEdit.Input(food: "Skyr")
    input.counts = [.init(habitId: "h-nobody", quantity: 1)]
    #expect(try await run(FoodEdit.self, input, j).outcome == .refused([.gone]))
    input.counts = []
    #expect(try await run(FoodEdit.self, input, j).outcome == .applied)
    #expect(try #require(await j.copy).state.foods.last?.counts?.habits == [])
}

@Test func renamingCarriesTheUsualAndRefusesATakenName() async throws {
    let j = FoodJournal(state: state)
    var taken = FoodEdit.Input(food: "Rice")
    taken.name = "SKYR"
    #expect(try await run(FoodEdit.self, taken, j).outcome == .refused([.sameName]))
    var input = FoodEdit.Input(food: "Rice")
    input.name = "Basmati"
    #expect(try await run(FoodEdit.self, input, j).outcome == .applied)
    #expect(try #require(await j.copy).state.usuals.first?.usual.food == "Basmati")
}

@Test func deletingLeavesMealsAndRefusesAUsual() async throws {
    let j = FoodJournal(state: state)
    let before = try await meal(j)
    #expect(try await run(FoodDelete.self, .init(food: "Rice"), j).outcome == .refused([.inUse]))
    #expect(try await run(FoodDelete.self, .init(food: "Skyr"), j).outcome == .applied)
    #expect(try #require(await j.copy).state.foods.map(\.name) == ["Rice"])
    #expect(try await meal(j)?["sealed"] == before?["sealed"])
    #expect(try await run(FoodDelete.self, .init(food: "Skyr"), j).outcome == .refused([.gone]))
}

@Test func anotherDevicesWriteIsReadAndTheChangeAppliedAgain() async throws {
    let j = FoodJournal(state: state)
    await j.beatOnce(state.replacingOccurrences(of: "\"runsPlan\":true", with: "\"runsPlan\":false"))
    let figures = FoodFigures(unit: "g", basis: 100, nutrients: ["kcal": 360])
    #expect(try await run(FoodSave.self, .init(name: "Oats", figures: figures), j).outcome == .applied)
    let copy = try #require(await j.copy)
    #expect(copy.rev == 5 && !copy.state.runsPlan)
    #expect(copy.state.foods.map(\.name) == ["Skyr", "Rice", "Oats"])
}

@Test func savingAgainReplacesAndKeepsWhatItCountsAs() async throws {
    let j = FoodJournal(state: state)
    let figures = FoodFigures(unit: "g", basis: 150, nutrients: ["kcal": 96, "proteinG": 16.5])
    #expect(try await run(FoodSave.self, .init(name: "skyr", figures: figures), j).outcome == .applied)
    let foods = try #require(await j.copy).state.foods
    #expect(foods.count == 2 && foods.last?.counts?.size == 150 && foods.last?.per100.values[.proteinG] == 11)
}

@Test func figuresThatCannotBeRightAreRefused() async throws {
    let j = FoodJournal(state: state)
    let wrong = FoodFigures(unit: "g", basis: 30, nutrients: ["proteinG": 40])
    #expect(try await run(FoodSave.self, .init(name: "Bar", figures: wrong), j).outcome == .refused([.amount]))
    let energy = FoodFigures(unit: "g", basis: 100, nutrients: ["kcal": 600, "proteinG": 10, "carbG": 10, "fatG": 10])
    #expect(try await run(FoodSave.self, .init(name: "Bar", figures: energy), j).outcome == .refused([.changed]))
    #expect(await j.writes == 0)
}

@Test func aStateFromALaterBuildIsNotWritten() async throws {
    let j = FoodJournal(state: state.replacingOccurrences(of: "\"v\":6", with: "\"v\":7"))
    let figures = FoodFigures(unit: "g", basis: 100, nutrients: [:])
    #expect(try await run(FoodSave.self, .init(name: "Oats", figures: figures), j).outcome == .refused([.locked]))
}

@Test func theListKeepsTheFrozenLimits() {
    let foods = (0..<205).compactMap {
        FoodRules.food(name: "Food \($0)", brand: nil, unit: "g", per100: [:], serving: nil, pack: nil, source: "label", at: World.now)
    }
    let kept = FoodRules.fitting(foods)
    #expect(kept.count == 200 && kept.first?.name == "Food 5" && kept.last?.name == "Food 204")
}

@Test func undoOfASaveOverANamePutsTheOldFoodBack() async throws {
    let j = FoodJournal(state: state)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    let old = try #require(await j.copy).state
    let figures = FoodFigures(unit: "g", basis: 100, nutrients: ["kcal": 70, "proteinG": 12])
    let r = try await runner.run(FoodSave.self, .init(name: "skyr", figures: figures), ctx: World.ctx(), confirmed: true)
    let token = try #require(r.undo)
    #expect(token.expires == World.now.addingTimeInterval(ApplyPolicy.week))
    #expect(try await runner.undo(token, ctx: World.ctx()).outcome == .applied)
    let s = try #require(await j.copy).state
    #expect(s.foods == old.foods && s.usuals == old.usuals)
    #expect(s.runsPlan && s.intake.answers.count == 1)
}

@Test func undoOfARenameCarriesTheUsualBack() async throws {
    let j = FoodJournal(state: state)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    var input = FoodEdit.Input(food: "Rice")
    input.name = "Basmati"
    let r = try await runner.run(FoodEdit.self, input, ctx: World.ctx(), confirmed: true)
    #expect(try await runner.undo(try #require(r.undo), ctx: World.ctx()).outcome == .applied)
    let s = try #require(await j.copy).state
    #expect(s.foods.map(\.name) == ["Skyr", "Rice"] && s.usuals.first?.usual.food == "Rice")
}

@Test func undoOfADeleteKeepsAnUnrelatedChangeMadeSince() async throws {
    let j = FoodJournal(state: state)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    let r = try await runner.run(FoodDelete.self, .init(food: "Skyr"), ctx: World.ctx(), confirmed: true)
    let token = try #require(r.undo)
    try await CoachSetRunsPlan.apply(.init(on: false), in: j, ctx: World.ctx(), sealer: World.sealer)
    #expect(try await runner.undo(token, ctx: World.ctx()).outcome == .applied)
    let s = try #require(await j.copy).state
    #expect(s.foods.map(\.name) == ["Skyr", "Rice"] && s.foods.first?.photo == "f3" && !s.runsPlan)
}

@Test func undoIsRefusedOnceTheFoodsChangedSince() async throws {
    let j = FoodJournal(state: state)
    let runner = ActionRunner(journal: j, sealer: World.sealer)
    let figures = FoodFigures(unit: "g", basis: 100, nutrients: ["kcal": 360])
    let r = try await runner.run(FoodSave.self, .init(name: "Oats", figures: figures), ctx: World.ctx(), confirmed: true)
    let token = try #require(r.undo)
    _ = try await runner.run(FoodDelete.self, .init(food: "Skyr"), ctx: World.ctx(), confirmed: true)
    #expect(try await runner.undo(token, ctx: World.ctx()).outcome == .refused([.changed]))
    #expect(try #require(await j.copy).state.foods.map(\.name) == ["Rice", "Oats"])
}
