import Foundation
import Store
import Testing

@testable import Actions

func applied(_ r: ActionReceipt, _ note: Comment? = nil) {
    #expect(r.outcome == .applied, note ?? "\(r.action): \(r.words)")
}

// MARK: Habits

@Test func habitCreateWaitsForConfirmThenAppliesAndUndoes() async throws {
    let (j, run) = try await World.journal()
    let input = HabitCreate.Input(
        name: "  Tea ", unit: "item", unitLabel: "cups", unitSingular: "cup", category: "caffeine",
        strength: StrengthInput(unit: "mg", caffeineMg: 40))
    let wait = try await run.run(HabitCreate.self, input, ctx: World.ctx())
    #expect(wait.outcome == .needsConfirm)
    #expect(try await j.habits().count == 3)

    let r = try await run.run(HabitCreate.self, input, ctx: World.ctx(), confirmed: true)
    applied(r)
    #expect(r.words == "Added a habit: Tea.")
    let tea = try #require(try await j.habits().first { $0.name == "Tea" })
    #expect(tea.unitLabel == "cups" && tea.unitSingular == "cup" && tea.category == .caffeine)
    #expect(tea.strength == HabitStrength(unit: .mg, caffeineMg: 40))
    #expect(try await j.habits().last?.id == tea.id, "a new habit takes the next colour")

    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    #expect(try await j.habit(id: tea.id) == nil)
}

@Test func habitCreateUndoRefusedOnceItHasEntries() async throws {
    let (_, run) = try await World.journal()
    let r = try await run.run(HabitCreate.self, .init(name: "Tea"), ctx: World.ctx(), confirmed: true)
    let id = try #require(r.refs.first?.id)
    applied(try await run.run(EntryLog.self, .init(habitId: id, quantity: 1), ctx: World.ctx()))
    let u = try await run.undo(try #require(r.undo), ctx: World.ctx())
    #expect(u.outcome == .refused([.hasEntries]))
    #expect(u.words == UndoAction.words(.hasEntries))
}

@Test func habitCreateFillsBuiltInOtherNamesUnlessGiven() async throws {
    let (j, run) = try await World.journal()
    let coffee = try await run.run(HabitCreate.self, .init(name: " coffee "), ctx: World.ctx(), confirmed: true)
    applied(coffee)
    let coffeeID = try #require(coffee.refs.first?.id)
    let stored = try #require(try await j.habit(id: coffeeID))
    #expect(stored.aliases?.contains("flat white") == true && stored.aliases?.contains("espresso") == true)

    let caffeine = try await run.run(HabitCreate.self, .init(name: "Caffeine"), ctx: World.ctx(), confirmed: true)
    let caffeineID = try #require(caffeine.refs.first?.id)
    let c = try #require(try await j.habit(id: caffeineID))
    #expect(c.aliases?.contains("coffee") == false, "another habit's name is not taken as an other name")
    #expect(c.aliases?.contains("espresso") == false, "nor another habit's other name")
    #expect(c.aliases?.contains("tea") == true)

    let tea = try await run.run(HabitCreate.self, .init(name: "Tea", aliases: [" Tea ", "char", "CHAR"]), ctx: World.ctx(), confirmed: true)
    let teaID = try #require(tea.refs.first?.id)
    #expect(try await j.habit(id: teaID)?.aliases == ["char"])

    let gumless = try await run.run(HabitCreate.self, .init(name: "Kombucha"), ctx: World.ctx(), confirmed: true)
    let kombuchaID = try #require(gumless.refs.first?.id)
    #expect(try await j.habit(id: kombuchaID)?.aliases == nil, "nothing known stays unfilled")

    #expect(
        try await run.run(
            HabitCreate.self, .init(name: "Beer", aliases: (0...10).map { "b\($0)" }), ctx: World.ctx(), confirmed: true
        ).outcome == .refused([.tooManyTags]))
}

@Test func habitEditSetsOtherNamesAndSaysSoPlainly() async throws {
    let (j, run) = try await World.journal()
    var add = HabitEdit.Input(habitId: "h-wine")
    add.aliases = .set(["vino"])
    let r = try await run.run(HabitEdit.self, add, ctx: World.ctx(), confirmed: true)
    applied(r)
    #expect(r.words == "“vino” now logs Wine.")
    #expect(try await j.habit(id: "h-wine")?.aliases == ["vino"])

    var remove = HabitEdit.Input(habitId: "h-wine")
    remove.aliases = .set([])
    let gone = try await run.run(HabitEdit.self, remove, ctx: World.ctx(), confirmed: true)
    #expect(gone.words == "Removed “vino” from Wine.")
    #expect(try await j.habit(id: "h-wine")?.aliases == [], "emptied is kept, so the built-in list never refills it")

    applied(try await run.undo(try #require(gone.undo), ctx: World.ctx()))
    #expect(try await j.habit(id: "h-wine")?.aliases == ["vino"])

    let decoded = try JSONDecoder().decode(HabitEdit.Input.self, from: Data(#"{"habitId":"h-wine","aliases":null}"#.utf8))
    #expect(decoded.aliases == .clear)
}

/// "It's 14%": what was not said of a strength stays, and so does what its drinks are counted in.
@Test func aStrengthSaidInPartKeepsTheRest() throws {
    let older = HabitStrength(unit: .standardDrink, servingMl: 330, abv: 5, drinkGrams: 14)
    #expect(StrengthInput(unit: "ukUnit", abv: 4.5).over(older) == HabitStrength(unit: .standardDrink, servingMl: 330, abv: 4.5, drinkGrams: 14))
    #expect(StrengthInput(unit: "ukUnit", servingMl: 440).over(older) == HabitStrength(unit: .standardDrink, servingMl: 440, abv: 5, drinkGrams: 14))
    #expect(StrengthInput(unit: "grams").over(older) == HabitStrength(unit: .grams, servingMl: 330, abv: 5))
    #expect(StrengthInput(unit: "standardDrink", servingMl: 175, abv: 13).over(nil) == HabitStrength(unit: .ukUnit, servingMl: 175, abv: 13))
    #expect(StrengthInput(unit: "ukUnit", abv: 13).over(nil) == nil)
    #expect(StrengthInput(unit: "mg", caffeineMg: 95).over(older) == HabitStrength(unit: .mg, caffeineMg: 95))
}

@Test func habitCreateRefusals() async throws {
    let (j, run) = try await World.journal()
    func code(_ i: HabitCreate.Input) async throws -> Outcome {
        try await run.run(HabitCreate.self, i, ctx: World.ctx(), confirmed: true).outcome
    }
    #expect(try await code(.init(name: " gum ")) == .refused([.sameName]), "an archived habit's name is taken")
    #expect(try await code(.init(name: "WINE")) == .refused([.sameName]))
    #expect(try await code(.init(name: "   ")) == .refused([.name]))
    #expect(try await code(.init(name: String(repeating: "a", count: 61))) == .refused([.name]))
    #expect(try await code(.init(name: String(repeating: "😀", count: 31))) == .refused([.name]), "UTF-16 units")
    #expect(try await code(.init(name: "Beer", strength: StrengthInput(unit: "ukUnit"))) == .refused([.strength]))
    #expect(try await code(.init(name: "Beer", costPerUnit: 3)) == .refused([.cost]))
    #expect(try await code(.init(name: "Beer", currency: "gbp")) == .refused([.cost]))
    #expect(try await code(.init(name: "Beer", unit: "spoonful")) == .refused([.unit]))
    #expect(try await j.habits().count == 3)
}

@Test func habitEditRestoresAndRefusesAChangedRecord() async throws {
    let (j, run) = try await World.journal()
    var rename = HabitEdit.Input(habitId: "h-wine")
    rename.name = "Red wine"
    rename.costPerUnit = .set(6)
    rename.currency = .set("GBP")
    let r = try await run.run(HabitEdit.self, rename, ctx: World.ctx(), confirmed: true)
    applied(r)
    #expect(r.words == "Renamed Wine to Red wine.")
    let h = try #require(try await j.habit(id: "h-wine"))
    #expect(h.name == "Red wine" && h.costPerUnit == 6 && h.currency == "GBP" && h.unit == .drink)

    var again = HabitEdit.Input(habitId: "h-wine")
    again.costPerUnit = .clear
    again.currency = .clear
    applied(try await run.run(HabitEdit.self, again, ctx: World.ctx(), confirmed: true))
    #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .refused([.changed]))

    var taken = HabitEdit.Input(habitId: "h-wine")
    taken.name = "gum"
    #expect(try await run.run(HabitEdit.self, taken, ctx: World.ctx(), confirmed: true).outcome == .refused([.sameName]))
    #expect(
        try await run.run(HabitEdit.self, .init(habitId: "h-locked"), ctx: World.ctx(), confirmed: true).outcome
            == .refused([.locked]))
    #expect(
        try await run.run(HabitEdit.self, .init(habitId: "nope"), ctx: World.ctx(), confirmed: true).outcome
            == .refused([.gone]))
}

@Test func habitEditUndoRestoresTheWholeDefinition() async throws {
    let (j, run) = try await World.journal()
    let before = try #require(try await j.habit(id: "h-wine"))
    var e = HabitEdit.Input(habitId: "h-wine")
    e.unitLabel = .set("glasses")
    e.strength = .set(StrengthInput(unit: "ukUnit", servingMl: 175, abv: 13))
    let r = try await run.run(HabitEdit.self, e, ctx: World.ctx(), confirmed: true)
    applied(r)
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    let after = try #require(try await j.habit(id: "h-wine"))
    #expect(after.content == before.content && after.createdAt == before.createdAt)
}

@Test func archiveAndUnarchiveKeepColourOrder() async throws {
    let (j, run) = try await World.journal()
    let order = try await j.habits().map(\.id)
    let r = try await run.run(HabitArchive.self, .init(habitId: "h-wine"), ctx: World.ctx(), confirmed: true)
    applied(r)
    #expect(r.words == "Archived Wine. Its entries stay.")
    #expect(try await j.habit(id: "h-wine")?.archived == true)
    #expect(try await j.habits().map(\.id) == order)
    #expect(
        try await run.run(HabitArchive.self, .init(habitId: "h-wine"), ctx: World.ctx(), confirmed: true).outcome
            == .refused([.already]))
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    #expect(try await j.habit(id: "h-wine")?.archived == false)

    let u = try await run.run(HabitUnarchive.self, .init(habitId: "h-gum"), ctx: World.ctx(), confirmed: true)
    applied(u)
    #expect(try await j.habits().map(\.id) == order)
    #expect(
        try await run.run(HabitUnarchive.self, .init(habitId: "h-gum"), ctx: World.ctx(), confirmed: true).outcome
            == .refused([.already]))
    applied(try await run.undo(try #require(u.undo), ctx: World.ctx()))
    #expect(try await j.habit(id: "h-gum")?.archived == true)
    #expect(
        try await run.run(HabitArchive.self, .init(habitId: "nope"), ctx: World.ctx(), confirmed: true).outcome
            == .refused([.gone]))
}

@Test func setLineSetsClearsAndUndoes() async throws {
    let (j, run) = try await World.journal()
    let r = try await run.run(
        HabitSetLine.self, .init(habitId: "h-wine", amount: 14, period: "week"), ctx: World.ctx(), confirmed: true)
    applied(r)
    #expect(r.words == "Set the line for Wine: 14 drinks a week.")
    #expect(try await j.habit(id: "h-wine")?.line == HabitLine(amount: 14, period: .week))
    let c = try await run.run(HabitSetLine.self, .init(habitId: "h-wine", amount: nil), ctx: World.ctx(), confirmed: true)
    applied(c)
    #expect(try await j.habit(id: "h-wine")?.line == nil)
    applied(try await run.undo(try #require(c.undo), ctx: World.ctx()))
    #expect(try await j.habit(id: "h-wine")?.line == HabitLine(amount: 14, period: .week))
    #expect(
        try await run.run(HabitSetLine.self, .init(habitId: "h-wine", amount: 0, period: "day"), ctx: World.ctx())
            .outcome == .refused([.amount]))
    #expect(
        try await run.run(HabitSetLine.self, .init(habitId: "h-wine", amount: 3), ctx: World.ctx()).outcome
            == .refused([.amount]))
}

// MARK: Entries

@Test func entryLogAppliesAtOnceWithItsWordsAndUndo() async throws {
    let (j, run) = try await World.journal()
    let at = Schema.date("2026-12-17T21:40:00Z")!
    let r = try await run.run(
        EntryLog.self, .init(habitId: "h-wine", quantity: 2, at: at, tags: ["friends"]), ctx: World.ctx(via: .oneTap))
    applied(r)
    #expect(r.words == "Logged 2 drinks of Wine yesterday at 21:40.")
    let eid = try #require(r.refs.first?.id)
    let e = try #require(try await j.entry(id: eid))
    #expect(e.quantity == 2 && e.amount == nil && e.viceID == "h-wine" && e.ownerID == World.person)
    #expect(e.content.loggedVia == .oneTap && e.content.triggers == ["friends"])
    #expect(e.content.zone == "Europe/London" && e.content.writtenAtMs != nil, "as TrackerWrites.recordActivity (vector 10)")
    #expect(e.createdAt.date == at)
    #expect(try await j.written.last?.1 == "entry.log", "the ledger names the action")

    let fine = try await run.run(EntryLog.self, .init(habitId: "h-wine", quantity: 1.5), ctx: World.ctx())
    let fid = try #require(fine.refs.first?.id)
    let f = try #require(try await j.entry(id: fid))
    #expect(f.quantity == 2 && f.amount == 1.5)
    #expect(fine.words == "Logged 1.5 drinks of Wine.", "now needs no time")

    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    #expect(try await j.entry(id: e.id) == nil)
    #expect(try await run.undo(try #require(r.undo), ctx: World.ctx()).outcome == .refused([.gone]))
}

@Test func entryLogFarAboveUsualWaitsForATap() async throws {
    let (j, run) = try await World.journal()
    let ctx = World.ctx(far: { _, amount in amount >= 10 })
    let r = try await run.run(EntryLog.self, .init(habitId: "h-wine", quantity: 12), ctx: ctx)
    #expect(r.outcome == .needsConfirm && r.undo == nil)
    #expect(try await j.entries().count == 1)
    applied(try await run.run(EntryLog.self, .init(habitId: "h-wine", quantity: 12), ctx: ctx, confirmed: true))
    #expect(try await j.entries().count == 2)
}

@Test func entryLogRefusals() async throws {
    let (j, run) = try await World.journal()
    func code(_ i: EntryLog.Input, via: LoggedVia = .sheet) async throws -> Outcome {
        try await run.run(EntryLog.self, i, ctx: World.ctx(via: via)).outcome
    }
    #expect(try await code(.init(habitId: "nope", quantity: 1)) == .refused([.unknownHabit]))
    #expect(try await code(.init(habitId: "h-gum", quantity: 1)) == .refused([.archived]))
    #expect(try await code(.init(habitId: "h-locked", quantity: 1)) == .refused([.locked]))
    #expect(try await code(.init(habitId: "h-wine", quantity: 0)) == .refused([.amount]))
    #expect(try await code(.init(habitId: "h-wine", quantity: -2)) == .refused([.amount]))
    #expect(try await code(.init(habitId: "h-wine", quantity: 1, at: World.now.addingTimeInterval(60))) == .refused([.future]))
    #expect(try await code(.init(habitId: "h-wine", quantity: 1, tags: (0...10).map { "t\($0)" })) == .refused([.tooManyTags]))
    #expect(try await code(.init(habitId: "h-wine", quantity: 1, note: "two\nlines")) == .refused([.long]))
    #expect(try await code(.init(habitId: "h-wine", quantity: 1, note: String(repeating: "x", count: 501))) == .refused([.long]))
    #expect(try await code(.init(habitId: "h-wine", quantity: 1, urge: 6)) == .refused([.shape]))
    #expect(try await code(.init(habitId: "h-wine", quantity: 1), via: .food) == .refused([.shape]), "food is never written")
    #expect(try await j.entries().count == 1)
}

@Test func entryEditUndoKeepsTheAmountRule() async throws {
    let (j, run) = try await World.journal()
    let r = try await run.run(EntryEdit.self, .init(entryId: "e-1", quantity: 1.5), ctx: World.ctx(), confirmed: true)
    applied(r)
    #expect(r.words == "Changed Wine to 1.5 drinks at 09:00.")
    var e = try #require(try await j.entry(id: "e-1"))
    #expect(e.quantity == 2 && e.amount == 1.5)
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    e = try #require(try await j.entry(id: "e-1"))
    // The amount is never removed once written, so the whole 2 comes back as quantity 2 with amount 2.
    #expect(Measure(quantity: Int(e.quantity), amount: e.amount) == .fine(2))
    #expect(Measure(quantity: Int(e.quantity), amount: e.amount).value == 2)
    #expect(e.content.note == "After the meeting", "an edit of the amount leaves the envelope")

    let t = Schema.date("2026-12-18T08:00:00Z")!
    let moved = try await run.run(EntryEdit.self, .init(entryId: "e-1", at: t), ctx: World.ctx(), confirmed: true)
    applied(moved)
    #expect(try await j.entry(id: "e-1")?.createdAt.date == t)
    applied(try await run.undo(try #require(moved.undo), ctx: World.ctx()))
    #expect(try await j.entry(id: "e-1")?.createdAt.date == Schema.date("2026-12-18T09:00:00Z")!)
    #expect(
        try await run.run(EntryEdit.self, .init(entryId: "e-1", at: World.now.addingTimeInterval(1)), ctx: World.ctx())
            .outcome == .refused([.future]))
    #expect(try await run.run(EntryEdit.self, .init(entryId: "nope", quantity: 1), ctx: World.ctx()).outcome == .refused([.gone]))
}

@Test func entryDeleteUndoMakesItAgainWhole() async throws {
    let (j, run) = try await World.journal()
    let before = try #require(try await j.entry(id: "e-1"))
    let r = try await run.run(EntryDelete.self, .init(entryId: "e-1"), ctx: World.ctx(), confirmed: true)
    applied(r)
    #expect(r.words == "Deleted 2 drinks of Wine at 09:00.")
    #expect(try await j.entry(id: "e-1") == nil)
    #expect(
        try await run.run(EntryDelete.self, .init(entryId: "e-1"), ctx: World.ctx(), confirmed: true).outcome
            == .refused([.gone]))
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    let after = try #require(try await j.entry(id: "e-1"))
    #expect(after.content == before.content && after.quantity == 2 && after.createdAt == before.createdAt)
}

@Test func whatWasGoingOnReplacesTagsAndKeepsTheRest() async throws {
    let (j, run) = try await World.journal()
    let r = try await run.run(
        EntrySetContext.self, .init(entryId: "e-1", tags: ["friends", "home"], urge: .set(3)), ctx: World.ctx())
    applied(r)
    #expect(r.words == "Saved: friends, home.")
    var e = try #require(try await j.entry(id: "e-1"))
    #expect(e.content.triggers == ["friends", "home"] && e.content.urge == 3 && e.content.note == "After the meeting")
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    e = try #require(try await j.entry(id: "e-1"))
    #expect(e.content.triggers == ["work"] && e.content.urge == nil)

    let none = try await run.run(EntrySetContext.self, .init(entryId: "e-1", tags: []), ctx: World.ctx())
    #expect(none.words == "Saved: nothing to add.")
    #expect(
        try await run.run(EntrySetContext.self, .init(entryId: "e-1", tags: (0...10).map { "t\($0)" }), ctx: World.ctx())
            .outcome == .refused([.tooManyTags]))
    #expect(try await run.run(EntrySetContext.self, .init(entryId: "nope"), ctx: World.ctx()).outcome == .refused([.gone]))
}

@Test func undoExpiresAfterAWeek() async throws {
    let (_, run) = try await World.journal()
    let r = try await run.run(EntryLog.self, .init(habitId: "h-wine", quantity: 1), ctx: World.ctx())
    let late = World.ctx(World.now.addingTimeInterval(ApplyPolicy.week + 1))
    #expect(try await run.undo(try #require(r.undo), ctx: late).outcome == .refused([.expired]))
}

// MARK: Day notes

@Test func dayNoteSetReplaceClearAndUndo() async throws {
    let (j, run) = try await World.journal()
    let id = DayNote.id(ownerID: World.person, day: DayKey(parsing: "2026-12-17")!)

    let r = try await run.run(DayNoteSet.self, .init(day: "2026-12-17", text: "Better by evening."), ctx: World.ctx())
    applied(r)
    #expect(r.words == "Saved the note for yesterday.")
    var n = try #require(try await j.dayNote(id: id))
    #expect(n.text == "Better by evening." && n.triggers == ["work"], "a replacement keeps the tags")
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    #expect(try await j.dayNote(id: id)?.text == "A long day.")

    let c = try await run.run(DayNoteSet.self, .init(day: "2026-12-17", text: ""), ctx: World.ctx())
    applied(c)
    #expect(try await j.dayNote(id: id) == nil)
    applied(try await run.undo(try #require(c.undo), ctx: World.ctx()))
    n = try #require(try await j.dayNote(id: id))
    #expect(n.text == "A long day." && n.triggers == ["work"])

    let today = try await run.run(DayNoteSet.self, .init(day: "2026-12-18", text: "New."), ctx: World.ctx())
    applied(today)
    #expect(today.words == "Saved the note for today.")
    applied(try await run.undo(try #require(today.undo), ctx: World.ctx()))
    #expect(try await j.dayNote(id: DayNote.id(ownerID: World.person, day: DayKey(parsing: "2026-12-18")!)) == nil)

    func code(_ i: DayNoteSet.Input) async throws -> Outcome { try await run.run(DayNoteSet.self, i, ctx: World.ctx()).outcome }
    #expect(try await code(.init(day: "2026-12-19", text: "x")) == .refused([.future]))
    #expect(try await code(.init(day: "2026-12-10", text: "")) == .refused([.gone]))
    #expect(try await code(.init(day: "2026-12-10", text: String(repeating: "x", count: 2001))) == .refused([.long]))
    #expect(try await code(.init(day: "18/12/2026", text: "x")) == .refused([.shape]))
}

// MARK: The coach's path

@Test func aToolCallAndATapMakeTheSameChange() async throws {
    let (tapJournal, tap) = try await World.journal()
    let (toolJournal, tool) = try await World.journal()
    let at = Schema.date("2026-12-18T10:15:00Z")!
    let typed = try await tap.run(EntryLog.self, .init(habitId: "h-wine", quantity: 2, at: at), ctx: World.ctx(ids: Counter()))
    let json = Data(#"{"habitId":"h-wine","quantity":2,"at":"2026-12-18T10:15:00Z"}"#.utf8)
    let called = try await tool.run(tool: "entry.log", input: json, ctx: World.ctx(ids: Counter()))
    #expect(typed.words == called.words && typed.outcome == called.outcome)
    #expect(try await tapJournal.entries() == toolJournal.entries())

    let bad = try await tool.run(tool: "entry.log", input: Data(#"{"habitId":"h-wine","quantity":"2"}"#.utf8), ctx: World.ctx())
    #expect(bad.outcome == .refused([.shape]))
    let unknown = try await tool.run(tool: "entry.explode", input: Data("{}".utf8), ctx: World.ctx())
    #expect(unknown.outcome == .refused([.shape]))
}

// MARK: M2's born-sealed records

@Test func anUrgeIsLoggedResolvedAndUndone() async throws {
    let (j, run) = try await World.journal()
    let logged = try await run.run(UrgeLog.self, .init(habitId: "h-wine", level: 4), ctx: World.ctx())
    let id = try #require(logged.refs.first?.id)
    let urge = try #require(try await j.record(.urges, id: id)?.urge)
    #expect(urge.viceID == "h-wine" && urge.content.strength == 4 && urge.content.zone == "Europe/London")
    let resolved = try await run.run(UrgeResolve.self, .init(urgeId: id, outcome: .passed), ctx: World.ctx())
    #expect(try await j.record(.urges, id: id)?.urge?.content.outcome == .passed)
    _ = try await run.undo(try #require(resolved.undo), ctx: World.ctx())
    #expect(try await j.record(.urges, id: id)?.urge?.content.outcome == nil)
}

@Test func aSecondCheckInAnswerReplacesTheFirstAndUndoPutsItBack() async throws {
    let (j, run) = try await World.journal()
    let at = World.now.addingTimeInterval(-600)
    func answer(_ urge: Int64) async throws -> ActionReceipt {
        try await run.run(
            CheckInAnswer.self, .init(promptId: "p-9", promptedAt: at, closesAt: at.addingTimeInterval(3600), urge: urge),
            ctx: World.ctx())
    }
    _ = try await answer(1)
    let second = try await answer(4)
    #expect(try await j.record(.checkIns, id: "uid-1_p-9")?.checkIn?.strength == 4)
    _ = try await run.undo(try #require(second.undo), ctx: World.ctx())
    #expect(try await j.record(.checkIns, id: "uid-1_p-9")?.checkIn?.strength == 1)
    #expect(CheckInAnswer.promptID(ofRecord: "uid-1_p-9", person: "uid-1") == "p-9")
}

@Test func aMoodIsLoggedEditedDeletedAndRestored() async throws {
    let (j, run) = try await World.journal()
    let logged = try await run.run(MoodNew.self, .init(family: "joy", word: "content", strength: 3), ctx: World.ctx())
    let id = try #require(logged.refs.first?.id)
    _ = try await run.run(MoodEdit.self, .init(moodId: id, strength: .set(5), note: .set("Sun out")), ctx: World.ctx(), confirmed: true)
    guard case .log(let log)? = try await j.record(.moods, id: id)?.mood?.content else {
        Issue.record("no mood")
        return
    }
    #expect(log.feelings.first?.strength == 5 && log.feelings.first?.word == "content" && log.note == "Sun out")
    let deleted = try await run.run(MoodDelete.self, .init(moodId: id), ctx: World.ctx(), confirmed: true)
    #expect(try await j.record(.moods, id: id) == nil)
    _ = try await run.undo(try #require(deleted.undo), ctx: World.ctx())
    #expect(try await j.record(.moods, id: id)?.mood?.content == .log(log))
}

@Test func aCleanDayIsRefusedWhereAnEntryIs() async throws {
    let (j, run) = try await World.journal()
    var ctx = World.ctx()
    ctx.loggedOn = { $0.text == "2026-12-18" ? ["h-wine"] : [] }
    let today = try await run.run(DayMarkClean.self, .init(day: "2026-12-18"), ctx: ctx)
    #expect(today.outcome == .refused([.hasEntries]))
    let yesterday = try await run.run(DayMarkClean.self, .init(day: "2026-12-17"), ctx: ctx)
    #expect(yesterday.outcome == .applied)
    let state = try #require(try await j.record(.dayStates, id: "uid-1_2026-12-17")?.dayState)
    #expect(state.day == "2026-12-17" && state.clean == nil && state.covers("h-wine"))
}

@Test func aWeightAndAWorkoutReadBackThroughTheirReaders() async throws {
    let (j, run) = try await World.journal()
    let w = try await run.run(WeightLog.self, .init(value: 181, unit: .pounds), ctx: World.ctx())
    let weighInID = try #require(w.refs.first?.id)
    #expect(try await j.record(.weighIns, id: weighInID)?.weighIn?.kg == 82.1)
    let s = try await run.run(
        WorkoutLog.self, .init(kind: "run", start: World.now.addingTimeInterval(-3600), minutes: 30), ctx: World.ctx(),
        confirmed: true)
    let sessionID = try #require(s.refs.first?.id)
    let log = try #require(try await j.record(.trainingSessions, id: sessionID)?.sessionLog)
    #expect(log.outcome == .done && log.plannedFor == "2026-12-18" && log.served?.minutes == 30 && log.served?.key == "outside-run")
}

@Test func aWeighInIsCorrectedMovedAndDeletedAndEachComesBack() async throws {
    let (j, run) = try await World.journal()
    let logged = try await run.run(
        WeightLog.self, .init(value: 82.4, unit: .kilograms, waistCm: 90, neckCm: 38, at: World.now.addingTimeInterval(-3600)), ctx: World.ctx())
    let id = try #require(logged.refs.first?.id)
    let before = try await j.record(.weighIns, id: id)?.weighIn
    let earlier = World.now.addingTimeInterval(-9 * 86400)
    // The weight left as it was, read in pounds: the stored figure stays to the hundredth.
    let fix = try await run.run(WeightFix.self, .init(weighInId: id, unit: .pounds, waistCm: 89.5, at: earlier), ctx: World.ctx())
    #expect(fix.outcome == .applied)
    let after = try #require(try await j.record(.weighIns, id: id)?.weighIn)
    #expect(after.kg == 82.4 && after.waistCm == 89.5 && after.neckCm == nil && after.via == .sheet)
    #expect(after.atMs == Int64(earlier.timeIntervalSince1970 * 1000))
    #expect(try await run.run(WeightFix.self, .init(weighInId: id, unit: .kilograms, waistCm: 12, at: earlier), ctx: World.ctx()).outcome == .refused([.amount]))
    #expect(try await run.undo(try #require(fix.undo), ctx: World.ctx()).outcome == .applied)
    #expect(try await j.record(.weighIns, id: id)?.weighIn == before)
    let gone = try await run.run(WeightDelete.self, .init(weighInId: id), ctx: World.ctx())
    #expect(try await j.record(.weighIns, id: id) == nil)
    #expect(try await run.undo(try #require(gone.undo), ctx: World.ctx()).outcome == .applied)
    #expect(try await j.record(.weighIns, id: id)?.weighIn == before)
}

@Test func aCleanDayReadsAnExistingMarkFromTheListenedSet() async throws {
    let (j, run) = try await World.journal()
    _ = try await run.run(DayMarkClean.self, .init(day: "2026-12-17", habitIds: ["h-wine"]), ctx: World.ctx())
    let mark = try #require(try await j.record(.dayStates, id: "uid-1_2026-12-17"))
    var ctx = World.ctx()
    ctx.dayStateOn = { $0.text == "2026-12-17" ? mark : nil }
    let again = try await run.run(DayMarkClean.self, .init(day: "2026-12-17"), ctx: ctx)
    #expect(again.outcome == .applied)
    let state = try #require(try await j.record(.dayStates, id: "uid-1_2026-12-17")?.dayState)
    #expect(state.clean == nil && state.covers("h-wine"))
}

@Test func aMixedMoodStoresTwoFeelingsAndAnEditSetsOrClearsTheSecond() async throws {
    let (j, run) = try await World.journal()
    let logged = try await run.run(
        MoodNew.self, .init(family: "joy", strength: 3, also: MoodAlso(family: "fear", word: "nervous")), ctx: World.ctx())
    let id = try #require(logged.refs.first?.id)
    guard case .log(let log)? = try await j.record(.moods, id: id)?.mood?.content else {
        Issue.record("no mood")
        return
    }
    #expect(log.feelings.map(\.family) == ["joy", "fear"] && log.feelings.last?.word == "nervous")
    _ = try await run.run(MoodEdit.self, .init(moodId: id, also: .clear), ctx: World.ctx(), confirmed: true)
    guard case .log(let cleared)? = try await j.record(.moods, id: id)?.mood?.content else { return }
    #expect(cleared.feelings.map(\.family) == ["joy"])
    _ = try await run.run(
        MoodEdit.self, .init(moodId: id, also: .set(MoodAlso(family: "sadness", strength: 2))), ctx: World.ctx(),
        confirmed: true)
    guard case .log(let set)? = try await j.record(.moods, id: id)?.mood?.content else { return }
    #expect(set.feelings.map(\.family) == ["joy", "sadness"] && set.feelings.last?.strength == 2)
}

@Test func anEntryCarriesItsOwnStrength() async throws {
    let (j, run) = try await World.journal()
    let logged = try await run.run(EntryLog.self, .init(habitId: "h-wine", quantity: 1, abv: 13.5), ctx: World.ctx())
    let id = try #require(logged.refs.first?.id)
    #expect(try await j.entry(id: id)?.content.abv == 13.5)
    let edited = try await run.run(
        EntryEdit.self, .init(entryId: id, abv: .clear, caffeineMg: .set(80)), ctx: World.ctx(), confirmed: true)
    let e = try #require(try await j.entry(id: id))
    #expect(e.content.abv == nil && e.content.caffeineMg == 80)
    _ = try await run.undo(try #require(edited.undo), ctx: World.ctx())
    #expect(try await j.entry(id: id)?.content.abv == 13.5)
}

@Test func aDayNoteSetsItsTagsOrKeepsThem() async throws {
    let (j, run) = try await World.journal()
    _ = try await run.run(DayNoteSet.self, .init(day: "2026-12-17", text: "Longer."), ctx: World.ctx())
    #expect(try await j.dayNote(id: "uid-1_2026-12-17")?.triggers == ["work"])
    _ = try await run.run(DayNoteSet.self, .init(day: "2026-12-17", text: "Longer.", tags: ["friends"]), ctx: World.ctx())
    #expect(try await j.dayNote(id: "uid-1_2026-12-17")?.triggers == ["friends"])
}

// MARK: Follow-ups

@Test func aFollowUpAnswerIsStoredOnTheNoteAndUndone() async throws {
    let (j, run) = try await World.journal()
    let r = try await run.run(
        NoteFollowUp.self,
        .init(entryId: "e-1", question: "What made it hard?", quote: "After the meeting", answer: "The deadline moved."),
        ctx: World.ctx())
    applied(r)
    var e = try #require(try await j.entry(id: "e-1"))
    #expect(e.content.followUp == FollowUp(question: "What made it hard?", quote: "After the meeting", answer: "The deadline moved."))
    #expect(e.content.note == "After the meeting" && e.content.triggers == ["work"], "the rest of the content stays")
    applied(try await run.undo(try #require(r.undo), ctx: World.ctx()))
    e = try #require(try await j.entry(id: "e-1"))
    #expect(e.content.followUp == nil)

    let id = DayNote.id(ownerID: World.person, day: DayKey(parsing: "2026-12-17")!)
    let d = try await run.run(
        NoteFollowUp.self, .init(day: "2026-12-17", question: "Long how?", quote: "", answer: "Up at five."), ctx: World.ctx())
    applied(d)
    #expect(d.words == "Saved your answer with the note for yesterday.")
    var n = try #require(try await j.dayNote(id: id))
    #expect(n.followUp == FollowUp(question: "Long how?", quote: nil, answer: "Up at five."))
    #expect(n.text == "A long day." && n.triggers == ["work"])
    applied(try await run.undo(try #require(d.undo), ctx: World.ctx()))
    n = try #require(try await j.dayNote(id: id))
    #expect(n.followUp == nil && n.text == "A long day.")
}
