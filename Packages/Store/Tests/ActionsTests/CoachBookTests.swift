import Foundation
import Store
import Testing

@testable import Actions

// The coach's own book: each record once, inside the older coach's limits, and one Undo that takes back only that.

private struct Coach {
    let j: MemoryJournal
    let run: ActionRunner

    init(_ state: CoachState = CoachState()) async throws {
        j = MemoryJournal(sealer: World.sealer, now: World.now)
        run = ActionRunner(journal: j, sealer: World.sealer)
        if state != CoachState() {
            _ = try await CoachBook.run(CoachRemember.id, in: j, ctx: World.ctx(), sealer: World.sealer) { s throws(PlanRefusal) in s = state }
        }
    }

    func did<A: Action>(_ a: A.Type, _ i: A.Input, at now: Date = World.now) async throws -> ActionReceipt {
        try await run.run(a, i, ctx: World.ctx(now, via: .coach), confirmed: true)
    }

    func undo(_ r: ActionReceipt) async throws -> Outcome {
        try await run.run(UndoAction.self, .init(token: #require(r.undo?.id)), ctx: World.ctx(via: .coach)).outcome
    }

    var state: CoachState { get async throws { try await PlanRules.state(in: j) } }
}

@Test func aNoteIsKeptOnceAndForgottenWithUndo() async throws {
    let c = try await Coach()
    let kept = try await c.did(CoachRemember.self, .init(note: " Hates running ", topic: "preference"))
    #expect(kept.words == "Noted: Hates running")
    #expect(try await c.did(CoachRemember.self, .init(note: "hates running", topic: "other")).outcome == .refused([.same]))
    let second = try await c.did(CoachRemember.self, .init(note: "Shifts on Wednesdays", topic: "schedule"))
    #expect(second.outcome == .applied)

    let forgot = try await c.did(CoachForget.self, .init(noteId: "m1"))
    #expect(forgot.words == "Forgot: Hates running")
    #expect(try await c.state.memory.map(\.note) == ["Shifts on Wednesdays"])
    #expect(try await c.undo(forgot) == .applied)
    #expect(try await Set(c.state.memory.map(\.id)) == ["m1", "m2"])
    #expect(try await c.undo(second) == .applied)
    #expect(try await c.state.memory.map(\.note) == ["Hates running"])
}

@Test func aFullBookTakesNoMoreNotes() async throws {
    var s = CoachState()
    s.memory = (1...80).map { .new(id: "m\($0)", note: "Note \($0)", topic: .other, atMs: 1) }
    s.nextMemory = 81
    let c = try await Coach(s)
    #expect(try await c.did(CoachRemember.self, .init(note: "One more", topic: "other")).outcome == .refused([.full]))
}

@Test func aWeekHasOneGradeAndOnePieceOfPraise() async throws {
    let c = try await Coach()
    let graded = try await c.did(CoachGradeWeek.self, .init(week: "2026-12-07", grade: "B", text: "Two of three."))
    #expect(graded.outcome == .applied)
    #expect(try await c.did(CoachGradeWeek.self, .init(week: "2026-12-07", grade: "A", text: "Three.")).outcome == .refused([.alreadyGiven]))
    #expect(try await c.did(CoachCommend.self, .init(title: "Twelve in a row", text: "Hard.")).outcome == .applied)
    #expect(try await c.did(CoachCommend.self, .init(title: "Thirteen", text: "Harder.")).outcome == .refused([.alreadyGiven]))
    #expect(try await c.state.verdicts.map(\.grade) == [.b])
    #expect(try await c.undo(graded) == .applied)
    #expect(try await c.state.verdicts.isEmpty)
    #expect(try await c.state.commendations.count == 1)
}

@Test func fiveThingsAtMostAreHeldTo() async throws {
    let c = try await Coach()
    for n in 1...5 {
        #expect(try await c.did(CommitmentMake.self, .init(what: "\(n) walks", by: "2026-12-20", measure: "workouts", target: Int64(n))).outcome == .applied)
    }
    #expect(try await c.did(CommitmentMake.self, .init(what: "6 walks", by: "2026-12-20", measure: "workouts", target: 6)).outcome == .refused([.full]))
    #expect(try await c.did(CommitmentDrop.self, .init(commitmentId: "k2")).words == "Let go of: 2 walks")
    #expect(try await c.did(CommitmentMake.self, .init(what: "6 walks", by: "2027-01-20", measure: "workouts", target: 6)).outcome == .refused([.tooFar]))
    #expect(try await c.state.commitments.map(\.id) == ["k1", "k3", "k4", "k5"])
}

@Test func theCoachChecksInOnceADayInWordsForALockScreen() async throws {
    let c = try await Coach()
    let at = World.now.addingTimeInterval(6 * 3600)
    #expect(try await c.did(CoachCheckInSet.self, .init(at: at, topic: "session", text: "How did the walk go?")).outcome == .applied)
    #expect(
        try await c.did(CoachCheckInSet.self, .init(at: at.addingTimeInterval(3600), topic: "food", text: "Eaten?")).outcome == .refused([.perDay]))
    for words in ["Two pints, or 3?", "Read https://example.com", "See example.com", "One line\nthen another"] {
        #expect(CoachCheckInSet.refusal(words, habits: []) == .noticeWords, "\(words)")
    }
    #expect(CoachCheckInSet.refusal("Any wine tonight?", habits: ["Wine"]) == .noticeWords)
    #expect(CoachCheckInSet.refusal("How was the twine?", habits: ["Wine"]) == nil)
    let ms = PlanRules.ms(at)
    #expect(try await c.did(CoachCheckInDrop.self, .init(at: ms)).outcome == .applied)
    #expect(try await c.state.checkIns.isEmpty)
}

@Test func twoSuggestionsAWeekEachBoughtOrNot() async throws {
    let c = try await Coach()
    func suggest(_ item: String) -> CoachSuggestPurchase.Input {
        .init(item: item, why: "More load.", basis: "Four sessions", costLow: 40, costHigh: 60, currency: "GBP")
    }
    #expect(try await c.did(CoachSuggestPurchase.self, suggest("24 kg dumbbell")).outcome == .applied)
    #expect(try await c.did(CoachSuggestPurchase.self, suggest("24 KG dumbbell")).outcome == .refused([.already]))
    #expect(try await c.did(CoachSuggestPurchase.self, suggest("A mat")).outcome == .applied)
    #expect(try await c.did(CoachSuggestPurchase.self, suggest("A bench")).outcome == .refused([.full]))
    let bought = try await c.did(PurchaseMark.self, .init(purchaseId: "p1", bought: true))
    #expect(bought.words == "Bought: 24 kg dumbbell")
    #expect(try await c.undo(bought) == .applied)
    #expect(try await c.state.purchases.map(\.status) == [.open, .open])
}

@Test func anOwedSessionIsLetGoAndAWorkoutCountedOnce() async throws {
    var s = CoachState()
    let owed = SessionRef(day: "2026-12-14", ordinal: 1), excused = SessionRef(day: "2026-12-15", ordinal: 1)
    s.ledger = [LedgerEntry(ref: owed, snapshot: nil, closedAtMs: 1, skip: .owed), LedgerEntry(ref: excused, snapshot: nil, closedAtMs: 1, skip: .excused)]
    let start = PlanRules.ms(World.now.addingTimeInterval(-2 * 86400))
    let runs = ["w1", "w2"].map { id -> JSONValue in
        .object(JSONObject(["id": .string(id), "start": .int(start), "minutes": .int(42), "activity": .string("Run"), "km": .double(6)]))
    }
    s.workouts = CoachState.read(.object(JSONObject(["workouts": .array(runs)]))).workouts
    let c = try await Coach(s)
    #expect(try await c.did(OwedWriteOff.self, .init(owed: "\(excused)", why: "Ill")).outcome == .refused([.notOwed]))
    let counted = try await c.did(WorkoutCount.self, .init(workoutId: "w1", session: "\(owed)", why: "Same effort"))
    #expect(counted.outcome == .applied)
    #expect(try await c.did(WorkoutCount.self, .init(workoutId: "w2", session: "\(owed)", why: "Again")).outcome == .refused([.already]))
    #expect(try await c.undo(counted) == .applied)
    #expect(try await c.did(OwedWriteOff.self, .init(owed: "\(owed)", why: "Ill all week")).outcome == .applied)
    #expect(try await c.state.ledger.first?.writeOffWhy == "Ill all week")
    #expect(try await c.did(WorkoutCount.self, .init(workoutId: "w1", session: "\(owed)", why: "Late")).outcome == .refused([.notOwed]))
}

@Test func aQuestionOfItsOwnIsAskedOnce() async throws {
    let c = try await Coach()
    #expect(try await c.did(CoachAskQuestion.self, .init(section: "goals", kind: "yesNo", text: "Is the race still on?")).outcome == .applied)
    #expect(try await c.did(CoachAskQuestion.self, .init(section: "goals", kind: "yesNo", text: "is the race still on?")).outcome == .refused([.same]))
    #expect(try await CoachAskQuestion.intake(in: c.j).coachQuestions.map(\.id) == ["c1"])
    #expect(
        try await c.did(IntakeAnswerSave.self, .init(id: "c1", yes: true)).outcome == .applied, "its answer is kept as any other's is")
}

@Test func whatTheCoachAddedKeepsItsUndoOverARestart() async throws {
    let (j, run) = try await World.journal(), saved = Saved()
    run.shelf.keepTokens(nil, now: World.now) { saved.put($0) }
    let coach = World.ctx(via: .coach), wine = EntryLog.Input(habitId: "h-wine", quantity: 1)
    let note = try await run.run(CoachRemember.self, .init(note: "Hates running", topic: "preference"), ctx: coach, confirmed: true)
    let entry = try await run.run(EntryLog.self, wine, ctx: coach, confirmed: true)
    let tapped = try await run.run(EntryLog.self, wine, ctx: World.ctx(), confirmed: true)

    let next = ActionRunner(journal: j, sealer: World.sealer)
    next.shelf.keepTokens(saved.bytes, now: World.now) { saved.put($0) }
    let theirs = try #require(tapped.undo)
    #expect(next.shelf.token(theirs.id) == nil, "a tap leaves no receipt to undo later")
    for made in [note, entry] {
        let token = try #require(made.undo)
        let kept = try #require(next.shelf.token(token.id))
        #expect(kept == token)
        #expect(try await next.undo(kept, ctx: coach).outcome == .applied)
    }
    #expect(try await PlanRules.state(in: j).memory.isEmpty)
}
