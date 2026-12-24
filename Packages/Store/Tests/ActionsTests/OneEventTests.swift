import Foundation
import Store
import Testing

@testable import Actions

// A drink that is food and a habit's entry is one event: whichever of the two is logged, changed, moved or deleted, the
// other follows, and one Undo takes both back.

private let spicedWine = MealItemInput(
    name: "Spiced wine", amount: 250, unit: "ml", nutrients: ["kcal": 230, "carbG": 22, "alcoholG": 20, "proteinG": 0, "fatG": 0],
    counts: [MealCountInput(habitId: "h-wine", quantity: 1, tags: ["christmas"], note: "at the market")])
private let biscuits = MealItemInput(
    name: "Ginger biscuits", amount: 5, unit: "serving", nutrients: ["kcal": 400, "carbG": 70, "proteinG": 6, "fatG": 10])

private func meal(_ j: MemoryJournal, _ id: String) async throws -> Meal? {
    try await j.record(.meals, id: id)?.opened.flatMap { Meal.read(.object($0)) }
}

private struct Told {
    let j: MemoryJournal
    let run: ActionRunner
    /// The meal's id, which is its entry's.
    let id: String
    let receipt: ActionReceipt

    init(_ items: [MealItemInput], time: String? = "11:30") async throws {
        (j, run) = try await World.journal()
        receipt = try await run.run(
            MealLog.self, .init(day: "2026-12-18", time: time, text: items.map(\.name).joined(separator: ", "), items: items),
            ctx: World.ctx(via: .coach))
        applied(receipt)
        id = try #require(receipt.refs.first { $0.collection == .meals }?.id)
    }

    func entry() async throws -> Entry? { try await j.entry(id: id) }
    func quantity() async throws -> Double? { try await entry().map(OneEvent.value) }

    @discardableResult func did<A: Action>(_ a: A.Type, _ i: A.Input) async throws -> ActionReceipt {
        let r = try await run.run(a, i, ctx: World.ctx(), confirmed: true)
        applied(r)
        return r
    }

    func undo(_ r: ActionReceipt) async throws { applied(try await run.undo(try #require(r.undo), ctx: World.ctx())) }
}

@Test func aDrinkToldOnceIsFoodAndAnEntry() async throws {
    let told = try await Told([spicedWine])
    let entry = try #require(try await told.entry())
    #expect(entry.viceID == "h-wine" && OneEvent.value(entry) == 1)
    #expect(entry.content.note == "at the market" && entry.content.triggers == ["christmas"] && entry.content.loggedVia == .coach)
    #expect(entry.createdAt.date == Schema.date("2026-12-18T11:30:00Z"))
    let item = try #require(try await meal(told.j, told.id)?.items.first)
    #expect(item.counts == [ItemCount(habit: "h-wine", amount: 1, entry: told.id)])
    #expect(item.nutrients.values[.kcal] == 230 && item.nutrients.values[.alcoholG] == 20)
    try await told.undo(told.receipt)
    #expect(try await told.entry() == nil)
    #expect(try await meal(told.j, told.id) == nil)
}

@Test func deletingEitherDeletesBoth() async throws {
    let told = try await Told([spicedWine])
    let whole = try await meal(told.j, told.id)
    let gone = try await told.did(MealDelete.self, .init(mealId: told.id))
    #expect(gone.words == "Deleted Spiced wine and its Wine entry.")
    #expect(try await told.entry() == nil)
    try await told.undo(gone)
    #expect(told.receipt.words == "Logged: Spiced wine. 1 drink of Wine.")
    #expect(try await told.quantity() == 1)
    #expect(try await meal(told.j, told.id) == whole)

    let entryGone = try await told.did(EntryDelete.self, .init(entryId: told.id))
    #expect(try await meal(told.j, told.id) == nil)
    try await told.undo(entryGone)
    #expect(try await meal(told.j, told.id) == whole)
}

@Test func theRestOfAMealStaysWhenItsDrinkGoes() async throws {
    let told = try await Told([spicedWine, biscuits])
    let whole = try await meal(told.j, told.id)
    let r = try await told.did(EntryDelete.self, .init(entryId: told.id))
    #expect(try await meal(told.j, told.id)?.items.map(\.name) == ["Ginger biscuits"])
    try await told.undo(r)
    #expect(try await meal(told.j, told.id) == whole)
}

@Test func moreOfADrinkIsMoreFoodAndItMovesWithItsEntry() async throws {
    let told = try await Told([spicedWine])
    let r = try await told.did(EntryEdit.self, .init(entryId: told.id, quantity: 2, at: Schema.date("2026-12-17T21:15:00Z")))
    let after = try #require(try await meal(told.j, told.id))
    #expect(after.items.first?.amount == 500 && after.items.first?.nutrients.values[.kcal] == 460)
    #expect(after.items.first?.counts?.first?.amount == 2)
    #expect(after.day == "2026-12-17" && after.time == "21:15")
    try await told.undo(r)
    let back = try #require(try await meal(told.j, told.id))
    #expect(back.items.first?.amount == 250 && back.day == "2026-12-18" && back.time == "11:30")
    #expect(try await told.quantity() == 1)
}

@Test func changingTheFoodChangesItsEntry() async throws {
    let cans = MealItemInput(
        name: "Lager", amount: 1, unit: "serving", nutrients: ["kcal": 150, "alcoholG": 14],
        counts: [MealCountInput(habitId: "h-wine", quantity: 1)])
    let told = try await Told([cans, biscuits])
    var two = cans
    two.amount = 2
    let more = try await told.did(MealFix.self, .init(mealId: told.id, time: "10:00", items: [two, biscuits]))
    #expect(try await told.quantity() == 2)
    #expect(try await told.entry()?.createdAt.date == Schema.date("2026-12-18T10:00:00Z"))
    #expect(try await meal(told.j, told.id)?.items.first?.counts?.first?.amount == 2)
    try await told.undo(more)
    #expect(try await told.quantity() == 1)

    let without = try await told.did(MealFix.self, .init(mealId: told.id, items: [biscuits]))
    #expect(try await told.entry() == nil)
    try await told.undo(without)
    #expect(try await told.quantity() == 1)

    let added = try await told.did(MealFix.self, .init(mealId: told.id, items: [cans, biscuits, spicedWine]))
    let new = try #require(try await meal(told.j, told.id)?.items.last?.counts?.first)
    #expect(try await told.j.entry(id: new.entry)?.viceID == "h-wine")
    try await told.undo(added)
    #expect(try await told.j.entry(id: new.entry) == nil)
}

@Test func aDrinkOfTwoHabitsKeepsItsFoodWhileOneCountsIt() async throws {
    var irish = spicedWine
    irish.counts = [MealCountInput(habitId: "h-wine", quantity: 1), MealCountInput(habitId: "h-wine", quantity: 1)]
    let told = try await Told([irish])
    let counts = try #require(try await meal(told.j, told.id)?.items.first?.counts)
    #expect(counts.count == 2 && counts[0].entry == told.id)
    try await told.did(EntryDelete.self, .init(entryId: told.id))
    #expect(try await meal(told.j, told.id)?.items.first?.counts == [counts[1]])
}

@Test func anEntryIsAsStrongAsItsDrink() async throws {
    let (j, _) = try await World.journal()
    var wine = try #require(try await j.habit(id: "h-wine"))
    #expect(OneEvent.strength(spicedWine, 1, wine).abv == nil)
    wine.strength = HabitStrength(unit: .ukUnit, servingMl: 175, abv: 12)
    // 20 g is 25.3 ml of alcohol: 14.5% of the habit's 175 ml.
    #expect(OneEvent.strength(spicedWine, 1, wine).abv == 14.5)
    #expect(OneEvent.strength(biscuits, 1, wine).abv == nil)
    var coffee = wine
    coffee.strength = HabitStrength(unit: .mg, caffeineMg: 80)
    let flatWhite = MealItemInput(name: "Flat white", amount: 2, unit: "serving", nutrients: ["caffeineMg": 260])
    #expect(OneEvent.strength(flatWhite, 2, coffee).caffeineMg == 130)
}

@Test func aHabitThatCannotBeLoggedRefusesTheMeal() async throws {
    let (_, run) = try await World.journal()
    for (id, code) in [("h-none", RefusalCode.unknownHabit), ("h-gum", .archived), ("h-locked", .locked)] {
        var drink = spicedWine
        drink.counts = [MealCountInput(habitId: id, quantity: 1)]
        let r = try await run.run(MealLog.self, .init(day: "2026-12-18", text: "Spiced wine", items: [drink]), ctx: World.ctx(via: .coach))
        #expect(r.outcome == .refused([code]))
    }
}
