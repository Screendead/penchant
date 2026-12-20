@preconcurrency import FirebaseFirestore
import Foundation
import Testing
import Actions
import ActionsFirebase
import Store
import StoreFirebase

// M1's actions end to end: ActionRunner over FirestoreJournal over the real store, on the Auth and Firestore
// emulators under master's firestore.rules (tools/store-emulator-tests.sh). Every write must be acknowledged; a
// refusal from the rules is a failure.

private let london = TimeZone(identifier: "Europe/London")!

/// A document as the server holds it, read past the cache.
private struct OnServer: Sendable {
    let quantity: Int64?
    let archived: Bool?
}

private struct Rig {
    let h: FirebaseHandles
    let uid: String
    let store: FirestoreStore
    let journal: FirestoreJournal
    let runner: ActionRunner
    let sealer: Sealer

    static func make(_ label: String) async throws -> Rig {
        try await Emulators.warmUp()
        let h = try Emulators.app(label, persistent: true)
        let uid = try await Emulators.signUp(h)
        let sealer = JournalKey.generate().sealer
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("journal-outbox-\(UUID().uuidString)")
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: dir)
        let journal = FirestoreJournal(store)
        return Rig(
            h: h, uid: uid, store: store, journal: journal, runner: ActionRunner(journal: journal, sealer: sealer),
            sealer: sealer)
    }

    func ctx() -> ActionContext { ActionContext(person: uid, timeZone: london, now: Date(), via: .sheet) }

    /// Runs `a`, expects it applied and, unless `wait` is false, every write acknowledged by the server.
    @discardableResult
    func run<A: Action>(_ a: A.Type, _ input: A.Input, wait: Bool = true, sourceLocation: SourceLocation = #_sourceLocation)
        async throws -> ActionReceipt
    {
        let r = try await runner.run(a, input, ctx: ctx(), confirmed: true)
        #expect(r.outcome == .applied, "\(A.id): \(r.words)", sourceLocation: sourceLocation)
        if wait { try await landed(sourceLocation) }
        return r
    }

    @discardableResult
    func undo(_ r: ActionReceipt, wait: Bool = true, sourceLocation: SourceLocation = #_sourceLocation) async throws
        -> ActionReceipt
    {
        guard let token = r.undo else {
            Issue.record("\(r.action) kept no undo", sourceLocation: sourceLocation)
            return r
        }
        let back = try await runner.undo(token, ctx: ctx())
        #expect(back.outcome == .applied, "undo \(r.action): \(back.words)", sourceLocation: sourceLocation)
        if wait { try await landed(sourceLocation) }
        return back
    }

    /// Waits until no write is in flight; records any the server refused.
    func landed(_ sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            switch await store.state {
            case .idle: return
            case .waiting: try await Task.sleep(for: .milliseconds(50))
            case .refused(let refusals):
                Issue.record(
                    "refused: \(refusals.map { "\($0.line.action) \($0.line.collection.rawValue) \($0.code)" })",
                    sourceLocation: sourceLocation)
                for r in refusals { await store.dismiss(r) }
                return
            }
        }
        Issue.record("writes still waiting after 10 s", sourceLocation: sourceLocation)
    }

    func onServer(_ c: StoreCollection, _ id: String) async throws -> OnServer? {
        let q = h.firestore.collection(c.rawValue).whereField("ownerID", isEqualTo: uid)
            .order(by: FieldPath.documentID()).start(at: [id]).end(at: [id])
        guard let data = try await q.getDocuments(source: .server).documents.first?.data() else { return nil }
        return OnServer(quantity: (data["quantity"] as? NSNumber)?.int64Value, archived: data["archived"] as? Bool)
    }
}

@Suite(.enabled(if: Emulators.enabled), .serialized, .timeLimit(.minutes(1))) struct JournalEmulator {
    @Test func everyM1ActionLandsUnderTheRules() async throws {
        let r = try await Rig.make("actions")
        let habit = try await r.run(HabitCreate.self, .init(name: "Coffee", unit: "drink", category: "caffeine")).refs[0].id
        var edit = HabitEdit.Input(habitId: habit)
        edit.name = "Coffee beans"
        edit.costPerUnit = .set(3.5)
        edit.currency = .set("GBP")
        try await r.run(HabitEdit.self, edit)
        try await r.run(HabitSetLine.self, .init(habitId: habit, amount: 3, period: "day"))
        try await r.run(HabitArchive.self, .init(habitId: habit))
        try await r.run(HabitUnarchive.self, .init(habitId: habit))

        let whole = try await r.run(
            EntryLog.self, .init(habitId: habit, quantity: 2, tags: ["work"], note: "after lunch", urge: 3)).refs[0].id
        let fine = try await r.run(
            EntryLog.self, .init(habitId: habit, quantity: 0.5, at: Date().addingTimeInterval(-3600))).refs[0].id
        try await r.run(EntrySetContext.self, .init(entryId: whole, tags: ["home"], note: "", urge: .clear))
        try await r.run(EntryEdit.self, .init(entryId: whole, quantity: 1.5, at: Date().addingTimeInterval(-60)))
        try await r.run(EntryDelete.self, .init(entryId: fine))

        let day = r.ctx().today.text
        try await r.run(DayNoteSet.self, .init(day: day, text: "A long day."))
        try await r.run(DayNoteSet.self, .init(day: day, text: "A longer day."))
        #expect(try await r.journal.dayNote(id: DayNote.id(ownerID: r.uid, day: r.ctx().today))?.text == "A longer day.")
        try await r.run(DayNoteSet.self, .init(day: day, text: ""))

        let h = try await r.journal.habits()
        #expect(h.map(\.name) == ["Coffee beans"])
        #expect(h.first?.line == HabitLine(amount: 3, period: .day))
        #expect(h.first?.currency == "GBP")
        #expect(try await r.onServer(.vices, habit)?.archived == false)
        let e = try await r.journal.entry(id: whole)
        #expect(e?.amount == 1.5)
        #expect(e?.content.triggers == ["home"])
        #expect(e?.content.note == nil)
        #expect(try await r.onServer(.activities, whole) != nil)
        #expect(try await r.onServer(.activities, fine) == nil)
        #expect(try await r.onServer(.dayNotes, DayNote.id(ownerID: r.uid, day: r.ctx().today)) == nil)
    }

    @Test func eachUndoTakesItsChangeBackUnderTheRules() async throws {
        let r = try await Rig.make("undo")
        // Taken back before the server has answered the create.
        let gum = try await r.run(HabitCreate.self, .init(name: "Gum"), wait: false)
        try await r.undo(gum)
        #expect(try await r.onServer(.vices, gum.refs[0].id) == nil)

        let wine = try await r.run(HabitCreate.self, .init(name: "Wine", unit: "drink"))
        let habit = wine.refs[0].id
        let log = try await r.run(EntryLog.self, .init(habitId: habit, quantity: 1, tags: ["friends"]))
        let entry = log.refs[0].id
        let kept = try await r.runner.undo(wine.undo!, ctx: r.ctx())
        #expect(kept.outcome == .refused([.hasEntries]))

        var edit = HabitEdit.Input(habitId: habit)
        edit.name = "Red wine"
        try await r.undo(try await r.run(HabitEdit.self, edit))
        #expect(try await r.journal.habits().map(\.name) == ["Wine"])
        try await r.undo(try await r.run(HabitSetLine.self, .init(habitId: habit, amount: 2, period: "day")))
        #expect(try await r.journal.habits().first?.line == nil)
        try await r.undo(try await r.run(HabitArchive.self, .init(habitId: habit)))
        #expect(try await r.onServer(.vices, habit)?.archived == false)

        try await r.undo(try await r.run(EntryEdit.self, .init(entryId: entry, quantity: 3)))
        #expect(try await r.onServer(.activities, entry)?.quantity == 1)
        try await r.undo(try await r.run(EntrySetContext.self, .init(entryId: entry, tags: ["late"])))
        #expect(try await r.journal.entry(id: entry)?.content.triggers == ["friends"])
        let deleted = try await r.run(EntryDelete.self, .init(entryId: entry))
        #expect(try await r.onServer(.activities, entry) == nil)
        try await r.undo(deleted)
        #expect(try await r.onServer(.activities, entry)?.quantity == 1)
        #expect(try await r.journal.entry(id: entry)?.content.triggers == ["friends"])
        let second = try await r.run(EntryLog.self, .init(habitId: habit, quantity: 2))
        try await r.undo(second)
        #expect(try await r.onServer(.activities, second.refs[0].id) == nil)

        let today = r.ctx().today
        let noteID = DayNote.id(ownerID: r.uid, day: today)
        try await r.undo(try await r.run(DayNoteSet.self, .init(day: today.text, text: "First")))
        #expect(try await r.onServer(.dayNotes, noteID) == nil)
        try await r.run(DayNoteSet.self, .init(day: today.text, text: "First"))
        try await r.undo(try await r.run(DayNoteSet.self, .init(day: today.text, text: "Second")))
        #expect(try await r.journal.dayNote(id: noteID)?.text == "First")
        try await r.undo(try await r.run(DayNoteSet.self, .init(day: today.text, text: "")))
        #expect(try await r.onServer(.dayNotes, noteID) != nil)
        #expect(try await r.journal.dayNote(id: noteID)?.text == "First")
    }

    @Test func offlineActionsReadTheirOwnWritesAndLandOnReconnect() async throws {
        let r = try await Rig.make("offline")
        let tea = try await r.run(HabitCreate.self, .init(name: "Tea"))
        let habit = tea.refs[0].id
        try await r.h.firestore.disableNetwork()
        let log = try await r.run(EntryLog.self, .init(habitId: habit, quantity: 1), wait: false)
        let entry = log.refs[0].id
        #expect(try await r.journal.entry(id: entry)?.quantity == 1)
        try await r.undo(log, wait: false)
        #expect(try await r.journal.entry(id: entry) == nil)
        // A note for a day with none: the check's miss is answered from the cache while offline.
        try await r.run(DayNoteSet.self, .init(day: r.ctx().today.text, text: "On the train"), wait: false)
        // Whether the habit has entries needs the server: offline, Undo of its create fails rather than guess.
        await #expect(throws: (any Error).self) { try await r.runner.undo(tea.undo!, ctx: r.ctx()) }
        try await r.h.firestore.enableNetwork()
        try await r.landed()
        #expect(try await r.onServer(.activities, entry) == nil)
        #expect(try await r.onServer(.dayNotes, DayNote.id(ownerID: r.uid, day: r.ctx().today)) != nil)
        #expect(try await r.onServer(.vices, habit) != nil)
    }

    @Test func theAppStateAndScreenDaysLandUnderTheRules() async throws {
        let rig = try await Rig.make("app-state")
        try await rig.run(IntakeAnswerSave.self, .init(id: "body.height", number: 180))
        let chose = try await rig.run(AreasSet.self, .init(area: .food, on: true))
        try await rig.run(IntakeMarkStale.self, .init(ids: ["body.height"]))
        let stored = try #require(try await rig.journal.appState())
        #expect(stored.rev == 3 && stored.state.areas == ["food"])
        try await rig.undo(chose)
        #expect(try await rig.journal.appState()?.state.areas == nil)
        #expect(try await rig.journal.coachState() == nil, "intake never reaches the coach state")

        let day = DayKey(year: 2026, month: 12, day: 18)!
        try await rig.run(ScreenDayKeep.self, .init(day: day.text, steps: [.init(step: 15, at: 1_766_000_000_000)]))
        try await rig.run(ScreenDayKeep.self, .init(day: day.text, steps: [.init(step: 30, at: 1_766_000_100_000)]))
        let id = ScreenDayKeep.recordID(person: rig.uid, day: day)
        let snap = try await rig.h.firestore.collection("screenDays").document(id).getDocument(source: .server)
        #expect(snap.exists && snap.get("ownerID") as? String == rig.uid)
    }

    @Test func anAppStateWriteFromAnOldRevIsStale() async throws {
        let rig = try await Rig.make("app-stale")
        try await rig.run(AreasSet.self, .init(area: .food, on: true))
        let copy = try #require(try await rig.journal.appState())
        let other = try Writes.appState(
            uid: rig.uid, plaintext: copy.plaintext, rev: copy.rev + 1, createdAt: Date(), sealer: rig.sealer)
        try await rig.h.firestore.collection("appState").document(rig.uid).updateData(FirestoreCoding.data(other))
        let late = try Writes.appState(
            uid: rig.uid, plaintext: copy.plaintext, rev: copy.rev + 1, createdAt: Date(), sealer: rig.sealer)
        #expect(try await rig.store.applyRevState(late, basedOn: copy.rev, action: "areas.set") == .stale)
        #expect(try await rig.store.appState()?.rev == copy.rev + 1, "a stale caller reads what beat it")
    }

    @Test func aRestoredAppStateIsWrittenOverTheOneTheAccountMadeAtLaunch() async throws {
        let rig = try await Rig.make("app-restore")
        try await rig.run(AreasFirstChoice.self, .init(food: false))
        let backup = Data(#"{"v":1,"areas":["food"],"intake":{"answers":{"body.height":{"at":1,"number":170}}}}"#.utf8)
        try await rig.store.replaceAppState(backup)
        let stored = try #require(try await rig.journal.appState())
        #expect(stored.rev == 2 && stored.plaintext == backup)
    }

    /// `dateMarkers` and `calls` (master's rules, firebase.google.com/docs/firestore/security/rules-structure): a
    /// marker made, removed and put back by Undo; a week's guess made and replaced under `{uid}_{the Monday}`.
    @Test func markedDatesAndCallsLandUnderTheRules() async throws {
        let r = try await Rig.make("pattern-records")
        let habit = try await r.run(HabitCreate.self, .init(name: "Wine", unit: "drink")).refs[0].id
        let marked = try await r.run(MarkerAdd.self, .init(day: "2026-07-20", name: "New job", habitId: habit))
        let marker = marked.refs[0].id
        #expect(try await r.journal.record(.dateMarkers, id: marker)?.dateMarker?.name == "New job")
        let removed = try await r.run(MarkerRemove.self, .init(markerId: marker))
        #expect(try await r.onServer(.dateMarkers, marker) == nil)
        try await r.undo(removed)
        #expect(try await r.journal.record(.dateMarkers, id: marker)?.dateMarker?.habitID == habit)

        let today: DayKey = r.ctx().today
        let aMonday = try #require(DayKey(year: 1970, month: 1, day: 5))
        let sinceMonday: Int = ((aMonday.days(to: today) % 7) + 7) % 7
        let monday: DayKey = today.adding(days: -sinceMonday)
        try await r.run(CallItGuess.self, .init(week: monday.text, habitId: habit, low: 6, high: 9))
        try await r.run(CallItGuess.self, .init(week: monday.text, habitId: habit, low: 7, high: 8))
        let week = try #require(try await r.journal.record(.calls, id: WeekCalls.id(ownerID: r.uid, week: monday))?.weekCalls)
        #expect(week.guesses == [CallGuess(habitID: habit, low: 7, high: 8, madeOn: today)])
    }
}
