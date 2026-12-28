import Foundation
import Store
import Testing

@testable import Actions

// A habit's usual drink, with the figures, ids and documents the older app's own tests expect (`test/one_event_test.dart` on
// `master`): a person may tap in one app and read it in the other.

private let energy = "energyDrinks", junk = "junkFoods"
private let noon = World.now

private func food(_ name: String, _ unit: CoachState.FoodUnit, _ per100: [String: Double], serving: Double? = nil, pack: Double? = nil, counts: CoachState.FoodCounts? = nil)
    -> CoachState.Food
{
    var f = FoodRules.food(name: name, brand: nil, unit: unit.rawValue, per100: per100, serving: serving, pack: pack, source: "label", at: noon.addingTimeInterval(-86400 * 10))!
    f.counts = counts
    return f
}

private func counts(_ size: Double, _ of: [String: Double]) -> CoachState.FoodCounts {
    CoachState.FoodCounts(size: size, habits: of.sorted { $0.key < $1.key }.map { CoachState.HabitAmount(habit: $0.key, amount: $0.value) })
}

private let zing = food("Zing", .ml, ["kcal": 47, "caffeineMg": 32], pack: 500, counts: counts(500, [energy: 1, junk: 1]))
private let crisps = food("Crisps", .g, ["kcal": 520], serving: 30, counts: counts(30, [junk: 1]))

/// A phone: its own view of the journal, over documents two of them share.
private struct Phone {
    let j: MemoryJournal
    let run: ActionRunner

    init(foods: [CoachState.Food] = [zing, crisps], usual: CoachState.Usual? = CoachState.Usual(food: "Zing", amount: 1, unit: .pack, atMs: EntryRules.ms(noon) - 86_400_000 * 7)) async throws {
        j = MemoryJournal(sealer: World.sealer, now: noon.addingTimeInterval(-86400 * 30))
        for (id, category) in [(energy, HabitCategory.caffeine), (junk, .food)] {
            var h = Habit(id: id, ownerID: World.person, name: id, unit: .item, category: category)
            if id == energy { h.strength = HabitStrength(unit: .mg) }
            try await j.apply(try Writes.createHabit(h, sealer: World.sealer), action: "seed")
            await j.tick(1)
        }
        run = ActionRunner(journal: j, sealer: World.sealer)
        var s = CoachState()
        s.foods = foods
        if let usual { s.usuals = [CoachState.HabitUsual(habit: energy, usual: usual)] }
        try await j.apply(try Writes.coachState(uid: World.person, plaintext: s.encode(), rev: 1, createdAt: noon, sealer: World.sealer), action: "seed")
    }

    func ctx(via: LoggedVia = .oneTap) async throws -> ActionContext {
        var c = World.ctx(via: via)
        c.newID = { World.counter.next().replacing("-", with: "") }
        let entries = await j.entries(), meals = try await meals()
        c.events = EventSource(
            state: try await state(), entries: { a, b in entries.filter { $0.createdAt.date >= a && $0.createdAt.date <= b } },
            logged: { name in meals.filter { $0.meal.items.contains { $0.name == name } }.map(\.id) })
        return c
    }

    func state() async throws -> CoachState { try #require(try await j.coachState()).state }

    @discardableResult func did<A: Action>(_ a: A.Type, _ i: A.Input, via: LoggedVia = .oneTap) async throws -> ActionReceipt {
        let r = try await run.run(a, i, ctx: try await ctx(via: via), confirmed: true)
        applied(r)
        return r
    }

    func undo(_ r: ActionReceipt) async throws { applied(try await run.undo(try #require(r.undo), ctx: World.ctx())) }

    func tap(_ n: Double = 1, at: Date = noon, caffeineMg: Double? = nil) async throws -> (id: String, receipt: ActionReceipt) {
        let r = try await did(EntryLog.self, .init(habitId: energy, quantity: n, at: at, caffeineMg: caffeineMg))
        return (try #require(r.refs.first).id, r)
    }

    func meals() async throws -> [(id: String, meal: Meal)] {
        var out: [(id: String, meal: Meal)] = []
        for id in await (j.docs[.meals] ?? [:]).keys.sorted() {
            if let m = try await j.record(.meals, id: id)?.opened.flatMap({ Meal.read(.object($0)) }) { out.append((id, m)) }
        }
        return out
    }

    func amounts(_ habit: String) async -> [Double] { await j.entries().filter { $0.viceID == habit }.map(OneEvent.value) }
    func caffeine(_ id: String) async throws -> Double? { try await j.entry(id: id)?.content.caffeineMg }

    /// An entry this phone heard of, logged somewhere else.
    func heard(_ id: String, _ habit: String = energy, at: Date = noon, via: LoggedVia = .widget) async throws {
        var c = EntryContent(JSONObject(), keepRest: false)
        c.loggedVia = via
        try await j.apply(
            try Writes.createEntry(
                id: id, ownerID: World.person, viceID: habit, measure: .init(quantity: 1, amount: nil), at: Timestamp(seconds: Int64(at.timeIntervalSince1970), nanoseconds: 123_456_000),
                content: c, sealer: World.sealer), action: "seed")
    }

    func finish() async throws {
        let entries = await j.entries(), meals = try await meals()
        try await did(TapFinish.self, .init(
            taps: TapFinish.unfinished(entries, meals, try await state(), now: noon).map(\.id), lost: TapFinish.strays(meals, entries)))
    }
}

@Test func oneTapIsTheEntryItsDrinkAndTheOtherHabit() async throws {
    let p = try await Phone()
    let (id, receipt) = try await p.tap()
    #expect(await p.j.entries().map(\.id) == [id, "\(id)-junkFood"])
    #expect(try await p.caffeine(id) == 160)
    let (mealID, meal) = try #require(try await p.meals().first)
    #expect(mealID == id && meal.via == .tap && meal.time == "12:00" && meal.text == "Zing")
    let item = try #require(meal.items.first)
    #expect(item.guess && item.unit == .pack && item.amount == 1 && item.nutrients.values[.kcal] == 235)
    #expect(item.counts == [ItemCount(habit: energy, amount: 1, entry: id), ItemCount(habit: junk, amount: 1, entry: "\(id)-junkFood")])
    let record = try await p.j.record(.meals, id: id), entry = try await p.j.entry(id: id)
    #expect(record?.createdAt == entry?.createdAt)
    try await p.undo(receipt)
    #expect(await p.j.entries().isEmpty)
    #expect(try await p.meals().isEmpty)
}

@Test func twoIsTwoOfIt() async throws {
    let p = try await Phone()
    let (id, _) = try await p.tap(2)
    #expect(await p.amounts(junk) == [2])
    #expect(try await p.meals().first?.meal.items.first?.amount == 2)
    #expect(try await p.caffeine(id) == 160)
}

@Test func aGuessNeverReplacesATypedStrengthAndAFoodSaidDoes() async throws {
    let p = try await Phone()
    let (id, _) = try await p.tap(caffeineMg: 300)
    #expect(try await p.caffeine(id) == 300)
    try await p.did(EntryFood.self, .init(entryId: id, food: "Zing", amount: 1, unit: .pack))
    #expect(try await p.caffeine(id) == 160)
}

@Test func theCoachsEntryIsWholeAsItIs() async throws {
    let p = try await Phone()
    try await p.did(EntryLog.self, .init(habitId: energy, quantity: 1), via: .coach)
    #expect(try await p.meals().isEmpty)
    try await p.finish()
    #expect(try await p.meals().isEmpty)
}

@Test func onlyADueTapIsFinishedAndOnce() async throws {
    let p = try await Phone()
    try await p.heard("widget")
    try await p.heard("before", at: noon.addingTimeInterval(-86400 * 7 - 60))
    try await p.heard("none", junk)
    try await p.finish()
    #expect(try await p.meals().map(\.id) == ["widget"])
    #expect(try await p.caffeine("widget") == 160)
    #expect(try await p.j.entry(id: "widget-junkFood")?.content.loggedVia == .widget)
    // The rules refuse a second write of a document whose time differs, so it is the entry's to the microsecond.
    let record = try await p.j.record(.meals, id: "widget"), entry = try await p.j.entry(id: "widget")
    #expect(record?.createdAt == entry?.createdAt && record?.createdAt.nanoseconds == 123_456_000)

    try await p.did(EntryFood.self, .init(entryId: "widget"))
    #expect(try await p.meals().first?.meal.items.isEmpty == true)
    #expect(try await p.caffeine("widget") == nil)
    #expect(try await p.j.entry(id: "widget-junkFood") == nil)
    try await p.finish()
    #expect(try await p.meals().first?.meal.items.isEmpty == true)
}

@Test func twoDevicesFinishingOneWriteTheSame() async throws {
    let a = try await Phone(), b = try await Phone()
    for p in [a, b] {
        try await p.heard("t")
        try await p.finish()
    }
    #expect(try await a.meals().map(\.meal) == b.meals().map(\.meal))
    #expect(await a.j.entries().map(\.id) == ["t", "t-junkFood"])
    #expect(await a.j.entries() == b.j.entries())
}

@Test func aGuessWhoseTapIsGoneGoesAndAFoodSaidStays() async throws {
    let p = try await Phone()
    let (id, _) = try await p.tap()
    try await p.j.apply(Writes.delete(.activities, id: id), action: "elsewhere")
    try await p.finish()
    #expect(try await p.meals().isEmpty)
    #expect(await p.j.entries().isEmpty)
    let (said, _) = try await p.tap()
    try await p.did(EntryFood.self, .init(entryId: said, food: "Crisps", amount: 1, unit: .serving))
    try await p.j.apply(Writes.delete(.activities, id: said), action: "elsewhere")
    try await p.finish()
    #expect(try await p.meals().count == 1)
}

@Test func anotherFoodTakesTheEntriesOnlyItCountsAs() async throws {
    let cola = food("Cola", .ml, ["kcal": 42, "caffeineMg": 32], counts: counts(330, [:]))
    let p = try await Phone(foods: [zing, cola])
    let (id, _) = try await p.tap()
    let r = try await p.did(EntryFood.self, .init(entryId: id, food: "Cola", amount: 330, unit: .ml))
    #expect(r.words == "Changed to Cola, 330 ml.")
    #expect(await p.j.entries().map(\.id) == [id])
    let meal = try #require(try await p.meals().first?.meal)
    #expect(meal.text == "Cola" && meal.items.first?.guess == false)
    #expect(try await p.caffeine(id) == 105.6)
    try await p.undo(r)
    #expect(await p.amounts(junk) == [1])
    #expect(try await p.caffeine(id) == 160)
    #expect(try await p.meals().first?.meal.items.first?.guess == true)
}

@Test func theEntrysAmountAndTimeTakeItsFoodAlong() async throws {
    let p = try await Phone()
    let (id, _) = try await p.tap()
    let before = try await p.j.record(.meals, id: id)?.createdAt
    try await p.did(EntryEdit.self, .init(entryId: id, quantity: 3, at: noon.addingTimeInterval(-3600)))
    let meal = try #require(try await p.meals().first?.meal), item = try #require(meal.items.first)
    #expect(item.amount == 3 && item.nutrients.values[.kcal] == 705 && item.guess && meal.time == "11:00")
    #expect(await p.amounts(junk) == [3])
    #expect(try await p.j.entry(id: "\(id)-junkFood")?.createdAt.date == noon.addingTimeInterval(-3600))
    #expect(try await p.j.record(.meals, id: id)?.createdAt == before)
}

@Test func aMealsOwnAmountTakesItsEntriesByThePackAndNotByTheMillilitre() async throws {
    let p = try await Phone()
    let (id, _) = try await p.tap()
    var item = MealItemInput(try #require(try await p.meals().first?.meal.items.first))
    item.amount = 2
    item.nutrients = item.nutrients?.mapValues { $0 * 2 }
    try await p.did(MealFix.self, .init(mealId: id, items: [item]))
    #expect(await p.amounts(energy) == [2])
    #expect(await p.amounts(junk) == [2])
    #expect(try await p.caffeine(id) == 160)
    #expect(try await p.meals().first?.meal.items.first?.guess == false)
    item.unit = "ml"
    item.amount = 330
    try await p.did(MealFix.self, .init(mealId: id, items: [item]))
    #expect(await p.amounts(energy) == [2])
}

@Test func deletingAnyOfThemTakesTheEventAndUndoPutsItBack() async throws {
    let p = try await Phone()
    let (id, _) = try await p.tap()
    let entries = await p.j.entries(), meal = try await p.meals().first?.meal
    for gone in [id, "\(id)-junkFood"] {
        let r = try await p.did(EntryDelete.self, .init(entryId: gone))
        #expect(await p.j.entries().isEmpty)
        #expect(try await p.meals().isEmpty)
        try await p.undo(r)
        #expect(await p.j.entries() == entries)
        #expect(try await p.meals().first?.meal == meal)
    }
}

/// A drink tapped and then told to the coach is one drink: the coach's meal takes the tap, and the guess goes.
@Test func toldAfterATapItIsOneDrink() async throws {
    let p = try await Phone()
    let (id, _) = try await p.tap()
    let told = MealItemInput(
        name: "Zing", amount: 1, unit: "pack", est: false, nutrients: ["kcal": 235, "caffeineMg": 160], food: true,
        counts: [MealCountInput(habitId: energy, quantity: 1, entry: id), MealCountInput(habitId: junk, quantity: 1)])
    let r = try await p.did(MealLog.self, .init(day: "2026-12-18", time: "11:30", text: "a zing", items: [told]), via: .coach)
    let all = try await p.meals()
    #expect(all.count == 1 && all[0].id != id && all[0].meal.via == nil)
    #expect(await p.amounts(energy) == [1])
    #expect(await p.j.entries().map(\.id) == [id, "\(id)-junkFood"])
    try await p.undo(r)
    #expect(try await p.meals().map(\.id) == [id])
}

@Test func theAnswerIsKeptAndCountsWhatWasLogged() async throws {
    var plain = zing
    plain.counts = nil
    let p = try await Phone(foods: [plain], usual: nil)
    try await p.heard("t")
    let told = MealItemInput(name: "Zing", amount: 1, unit: "pack", est: false, nutrients: ["kcal": 235, "caffeineMg": 160], food: true)
    let meal = try await p.did(MealLog.self, .init(day: "2026-12-18", time: "11:30", text: "a zing", items: [told]), via: .coach)
    let fit = FoodCounting.ticked(plain, try await p.j.habits())
    #expect(fit.habits == [energy])
    var answer = CountsAnswer(try await p.state(), plain, fit: fit)
    #expect(answer.size == 500 && answer.usual.isEmpty)
    answer.habits.append(.init(habit: junk, amount: 1))
    answer.usual = [energy]
    answer.unshared = [junk]
    try await p.did(FoodCountsAs.self, .init(food: "Zing", answer, mealId: meal.refs.first { $0.collection == .meals }?.id))
    #expect(await p.amounts(energy) == [1])
    #expect(await p.amounts(junk) == [1])
    #expect(try await p.caffeine("t") == 160)
    let s = try await p.state()
    #expect(s.foods.first?.counts?.habits.count == 2 && s.unshared == [junk])
    #expect(s.usuals.first?.usual.unit == .pack && s.usuals.first?.usual.amount == 1)
    let (id, _) = try await p.tap()
    #expect(try await p.j.entry(id: "\(id)-junkFood") != nil)
}

@Test func theUsualIsSetFromTheHabitAndTakenOff() async throws {
    let water = food("Fizz", .ml, ["kcal": 0, "caffeineMg": 10], serving: 250)
    let p = try await Phone(foods: [zing, water], usual: nil)
    let r = try await p.did(FoodUsual.self, .init(habitId: energy, food: "Fizz", amount: 2, unit: .serving))
    var s = try await p.state()
    #expect(s.usuals.map(\.habit) == [energy] && s.usuals.first?.usual.amount == 2 && s.usuals.first?.usual.unit == .serving)
    #expect(s.food(named: "Fizz")?.counts == counts(500, [energy: 1]))
    let (id, _) = try await p.tap()
    #expect(try await p.caffeine(id) == 50)
    try await p.did(FoodUsual.self, .init(habitId: energy))
    s = try await p.state()
    #expect(s.usuals.isEmpty && s.food(named: "Fizz")?.counts != nil)
    #expect(r.undo != nil)
}

/// The first answer counts the meals told in the last week. A tap they take gives up the guess that came with it, and one whose
/// food was said is left alone.
@Test func aFirstAnswerTakesATapsGuessWithIt() async throws {
    let fizz = food("Fizz", .ml, ["kcal": 47, "caffeineMg": 32], pack: 500)
    let p = try await Phone(foods: [zing, crisps, fizz])
    let (guessed, _) = try await p.tap(at: noon.addingTimeInterval(-600))
    let (said, _) = try await p.tap(at: noon.addingTimeInterval(-60))
    try await p.did(EntryFood.self, .init(entryId: said, food: "Crisps", amount: 1, unit: .serving))
    let told = { (amount: Double, unit: String) in
        MealItemInput(name: "Fizz", amount: amount, unit: unit, est: false, nutrients: ["kcal": 1, "caffeineMg": 80], food: true)
    }
    for item in [told(1, "pack"), told(250, "ml")] {
        try await p.did(MealLog.self, .init(day: "2026-12-18", time: "11:55", text: "a fizz", items: [item]), via: .coach)
    }
    var answer = CountsAnswer(try await p.state(), fizz)
    answer.habits = [.init(habit: energy, amount: 1), .init(habit: junk, amount: 1)]
    try await p.did(FoodCountsAs.self, .init(food: "Fizz", answer))
    let meals = try await p.meals()
    #expect(!meals.contains { $0.id == guessed })
    #expect(meals.first { $0.id == said }?.meal.items.first?.name == "Crisps")
    // The tap is one of the two told, and the other has an entry of its own; so has the junk of each.
    let counted = meals.filter { $0.meal.via == nil }.flatMap { $0.meal.items.flatMap { $0.counts ?? [] } }
    #expect(counted.filter { $0.habit == energy }.map(\.amount).sorted() == [0.5, 1])
    #expect(counted.filter { $0.habit == junk }.map(\.amount).sorted() == [0.5, 1])
    #expect(Set(counted.map(\.entry)).count == 4 && counted.contains { $0.entry == guessed })
    #expect(await p.amounts(energy).sorted() == [0.5, 1, 1])
    #expect(await p.amounts(junk).sorted() == [0.5, 1, 1])
}
