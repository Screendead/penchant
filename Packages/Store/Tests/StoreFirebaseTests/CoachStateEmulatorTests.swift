@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
import Actions
import ActionsFirebase
import Foundation
import Store
import Synchronization
import Testing

import StoreFirebase

// `coachState/{uid}` against the emulators under master's firestore.rules: the transaction on `rev`, the intent
// that outlives a kill or a lost connection, and a conflict while offline reported, never written over.

private func outboxDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("coach-outbox-\(UUID().uuidString)")
}

/// The first case of known-answer set 21: a frozen build's stored state and its rewrite.
private func fixture21() throws -> (input: Data, rewritten: Data) {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("fixtures/known-answers/21-coach-state-round-trip.json")
    let root = try #require(try JSON.decode(Data(contentsOf: url)).object)
    let first = try #require(root["cases"]?.array?.first?.object)
    return (
        Data(try #require(first["inputJson"]?.string).utf8), Data(try #require(first["rewrittenJson"]?.string).utf8)
    )
}

private struct Person {
    let email: String
    let uid: String
}

private func signUp(_ h: FirebaseHandles) async throws -> Person {
    let email = "c\(UUID().uuidString.prefix(12).lowercased())@example.test"
    let result = try await h.auth.createUser(withEmail: email, password: Emulators.password)
    return Person(email: email, uid: result.user.uid)
}

/// The stored document as the server holds it, opened.
private func onServer(_ h: FirebaseHandles, _ uid: String, _ sealer: Sealer) async throws -> (plaintext: Data, rev: Int64)? {
    let snap = try await h.firestore.collection("coachState").document(uid).getDocument(source: .server)
    guard snap.exists, let envelope = snap.get("sealed") as? Data, let rev = snap.get("rev") as? Int64 else { return nil }
    return (try sealer.openFile(envelope, context: SealContext.document("coachState", uid)), rev)
}

private func write(_ uid: String, _ plaintext: Data, rev: Int64, _ sealer: Sealer) throws -> DocumentWrite {
    try Writes.coachState(uid: uid, plaintext: plaintext, rev: rev, createdAt: Date(), sealer: sealer)
}

/// What a screen reading the live view would show.
private final class Screen: Sendable {
    private let last = Mutex<SealedRecord?>(nil)

    init(_ stream: AsyncStream<ReadState<SealedRecord>>) {
        Task { [self] in
            for await case .rows(let rows, _) in stream { last.withLock { $0 = rows.first?.value } }
        }
    }

    func shows(_ plaintext: Data, rev: Int64) async throws -> Bool {
        let wanted = try JSON.decode(plaintext).object
        for _ in 0..<100 {
            let now = last.withLock { $0 }
            if case .int(rev)? = now?.document["rev"], now?.opened == wanted { return true }
            try await Task.sleep(for: .milliseconds(50))
        }
        return false
    }
}

@Suite(.enabled(if: Emulators.enabled), .serialized)
struct CoachStateEmulatorTests {
    init() async throws { try await Emulators.warmUp() }

    @Test func aFrozenBuildsStateIsCreatedRewrittenAndReadBackWhole() async throws {
        let (input, rewritten) = try fixture21()
        let h = try Emulators.app("coach")
        let uid = try await signUp(h).uid
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())

        #expect(try await store.coachState() == nil)
        #expect(try await store.applyCoachState(write(uid, input, rev: 1, sealer), basedOn: nil, action: "food.save") == .landed)
        let first = try #require(try await store.coachState())
        #expect(first.plaintext == input, "kept byte for byte, unknown keys included")
        #expect(first.rev == 1)

        let next = try CoachState.rewrite(first.plaintext)
        #expect(next == rewritten, "the frozen build's rewrite (known answers 21)")
        #expect(try await store.applyCoachState(write(uid, next, rev: 2, sealer), basedOn: 1, action: "food.save") == .landed)
        let server = try #require(try await onServer(h, uid, sealer))
        #expect(server.plaintext == rewritten)
        #expect(server.rev == 2)
        #expect(store.outboxIntents().isEmpty)
        #expect(await store.state == .idle)
    }

    @Test func aWriteBasedOnAnOldRevIsStaleAndWritesNothing() async throws {
        let (input, rewritten) = try fixture21()
        let h = try Emulators.app("stale")
        let uid = try await signUp(h).uid
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())
        #expect(try await store.applyCoachState(write(uid, input, rev: 1, sealer), basedOn: nil, action: "food.save") == .landed)
        // Another device's write.
        try await h.firestore.collection("coachState").document(uid)
            .updateData(FirestoreCoding.data(write(uid, rewritten, rev: 2, sealer)))

        #expect(try await store.applyCoachState(write(uid, input, rev: 2, sealer), basedOn: 1, action: "food.edit") == .stale)
        let server = try #require(try await onServer(h, uid, sealer))
        #expect(server.plaintext == rewritten)
        #expect(server.rev == 2)
        #expect(store.outboxIntents().isEmpty)
        #expect(try await store.coachState()?.rev == 2, "a stale caller reads what beat it")
    }

    @Test func offlineEditsSurviveATeardownAndLandInOrder() async throws {
        let (input, _) = try fixture21()
        let name = "coach-kill-\(UUID().uuidString.prefix(8))"
        let h = try FirebaseSetup.configure(Emulators.target, options: Emulators.options(), name: name, persistent: true)
        let uid = try await signUp(h).uid
        let sealer = JournalKey.generate().sealer
        let dir = outboxDir()
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: dir)
        #expect(try await store.applyCoachState(write(uid, input, rev: 1, sealer), basedOn: nil, action: "food.save") == .landed)

        try await h.firestore.disableNetwork()
        await store.holdCoachStateDrain(true)
        let second = try CoachState.rewrite(input)
        let third = try CoachState.rewrite(second)
        #expect(try await store.applyCoachState(write(uid, second, rev: 2, sealer), basedOn: 1, action: "food.save") == .waiting)
        #expect(try await store.coachState() == CoachStateRead(plaintext: second, rev: 2), "the waiting edit reads back")
        #expect(try await store.applyCoachState(write(uid, third, rev: 3, sealer), basedOn: 2, action: "food.edit") == .waiting)
        #expect(try await store.applyCoachState(write(uid, third, rev: 2, sealer), basedOn: 1, action: "food.edit") == .stale)
        try await h.firestore.terminate()

        let reopened = try FirebaseSetup.configure(Emulators.target, options: Emulators.options(), name: name, persistent: true)
        let again = try FirestoreStore(handles: reopened, uid: uid, sealer: sealer, outboxDirectory: dir)
        #expect(again.outboxIntents().map(\.rev) == [2, 3])
        await again.reconcile()
        #expect(again.outboxIntents().isEmpty)
        #expect(await again.state == .idle)
        let server = try #require(try await onServer(reopened, uid, sealer))
        #expect(server.plaintext == third)
        #expect(server.rev == 3)
    }

    @Test func anotherDevicesWriteWhileOfflineMakesTheWaitingEditARefusal() async throws {
        let (input, rewritten) = try fixture21()
        let h = try Emulators.app("phone")
        let person = try await signUp(h)
        let uid = person.uid
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())
        #expect(try await store.applyCoachState(write(uid, input, rev: 1, sealer), basedOn: nil, action: "food.save") == .landed)
        let screen = Screen(store.records(.coachState, from: .distantPast))
        #expect(try await screen.shows(input, rev: 1))

        try await h.firestore.disableNetwork()
        await store.holdCoachStateDrain(true)
        let mine = try CoachState.rewrite(input) { $0.seesHabits = true }
        let mineThen = try CoachState.rewrite(mine)
        #expect(try await store.applyCoachState(write(uid, mine, rev: 2, sealer), basedOn: 1, action: "food.save") == .waiting)
        #expect(try await store.applyCoachState(write(uid, mineThen, rev: 3, sealer), basedOn: 2, action: "food.edit") == .waiting)
        #expect(try await screen.shows(mineThen, rev: 3), "a waiting edit is on the screens")

        let other = try Emulators.app("mac")
        _ = try await other.auth.signIn(withEmail: person.email, password: Emulators.password)
        try await other.firestore.collection("coachState").document(uid)
            .updateData(FirestoreCoding.data(write(uid, rewritten, rev: 2, sealer)))

        await store.holdCoachStateDrain(false)
        try await h.firestore.enableNetwork()
        await store.drainCoachState()
        guard case .refused(let refusals) = await store.state else {
            Issue.record("the conflicting edit was not reported")
            return
        }
        #expect(refusals.map(\.code) == [.conflict, .conflict])
        #expect(refusals.map(\.line.action) == ["food.save", "food.edit"])
        #expect(store.outboxIntents().isEmpty)
        #expect(try await screen.shows(rewritten, rev: 2), "and off them once another device's came first")
        let server = try #require(try await onServer(h, uid, sealer))
        #expect(server.plaintext == rewritten, "the other device's write stays")
        #expect(server.rev == 2)
    }

    @Test func anIntentLeftAfterItsCommitIsDroppedNotWrittenTwice() async throws {
        let (input, rewritten) = try fixture21()
        let h = try Emulators.app("late")
        let uid = try await signUp(h).uid
        let sealer = JournalKey.generate().sealer
        let dir = outboxDir()
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: dir)
        #expect(try await store.applyCoachState(write(uid, input, rev: 1, sealer), basedOn: nil, action: "food.save") == .landed)

        // Killed between the commit and removing the intent.
        let landed = try write(uid, rewritten, rev: 2, sealer)
        try Outbox(directory: dir, uid: uid, sealer: sealer).appendIntent(landed, basedOn: 1, action: "food.save")
        try await h.firestore.collection("coachState").document(uid).updateData(FirestoreCoding.data(landed))

        let again = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: dir)
        await again.reconcile()
        #expect(again.outboxIntents().isEmpty)
        #expect(await again.state == .idle)
        let server = try #require(try await onServer(h, uid, sealer))
        #expect(server.rev == 2)
        #expect(server.plaintext == rewritten)
    }

    @Test func aDocumentAnotherKeySealedIsNeverWrittenOver() async throws {
        let (input, _) = try fixture21()
        let h = try Emulators.app("locked")
        let uid = try await signUp(h).uid
        let theirs = JournalKey.generate().sealer
        try await h.firestore.collection("coachState").document(uid)
            .setData(FirestoreCoding.data(write(uid, input, rev: 1, theirs)))
        let store = try FirestoreStore(
            handles: h, uid: uid, sealer: JournalKey.generate().sealer, outboxDirectory: outboxDir())
        await #expect(throws: WriteRefusal.locked) { try await store.coachState() }
    }

    /// The switch build's one copy of the frozen app's intake (Jack, 2026-12-20): into `appState` under the rules,
    /// an answer the new app already holds kept, the coach state left as the frozen build wrote it, and never twice.
    @Test func theFrozenIntakeIsCopiedIntoTheAppStateOnce() async throws {
        let (input, _) = try fixture21()
        let h = try Emulators.app("intake-copy")
        let uid = try await signUp(h).uid
        let sealer = JournalKey.generate().sealer
        let store = try FirestoreStore(handles: h, uid: uid, sealer: sealer, outboxDirectory: outboxDir())
        let runner = ActionRunner(journal: FirestoreJournal(store), sealer: sealer)
        let ctx = ActionContext(person: uid, timeZone: .gmt, now: Date(), via: .sheet)
        #expect(try await store.applyCoachState(write(uid, input, rev: 1, sealer), basedOn: nil, action: "food.save") == .landed)
        let mine = IntakeAnswerSave.Input(id: "goals.main", text: "Swim a mile")
        #expect(try await runner.run(IntakeAnswerSave.self, mine, ctx: ctx, confirmed: true).outcome == .applied)

        for _ in 0..<2 {
            #expect(try await runner.run(IntakeCopyOnce.self, .init(), ctx: ctx, confirmed: true).outcome == .applied)
        }
        let copy = try #require(try await store.appState())
        #expect(copy.rev == 2, "the second run writes nothing")
        let intake = AppState.decode(copy.plaintext).intake
        let old = CoachState.decode(input).intake
        #expect(AppState.decode(copy.plaintext).intakeCopied)
        #expect(Set(intake.answers.map(\.id)) == Set(old.answers.map(\.id)))
        #expect(intake.answers.first { $0.id == "goals.main" }?.answer.text == "Swim a mile")
        #expect(intake.answers.first { $0.id == "kit.gymKit" }?.answer == old.answers.first { $0.id == "kit.gymKit" }?.answer)
        let server = try #require(try await onServer(h, uid, sealer))
        #expect(server.plaintext == input && server.rev == 1, "the frozen app's document is untouched")

        let fresh = try Emulators.app("intake-none")
        let newcomer = try await signUp(fresh).uid
        let theirs = try FirestoreStore(handles: fresh, uid: newcomer, sealer: sealer, outboxDirectory: outboxDir())
        let theirRunner = ActionRunner(journal: FirestoreJournal(theirs), sealer: sealer)
        let theirCtx = ActionContext(person: newcomer, timeZone: .gmt, now: Date(), via: .sheet)
        #expect(try await theirRunner.run(IntakeCopyOnce.self, .init(), ctx: theirCtx, confirmed: true).outcome == .applied)
        let marked = AppState.decode(try #require(try await theirs.appState()).plaintext)
        #expect(marked.intakeCopied && marked.intake.answers.isEmpty, "with no coach state, only the mark")
        #expect(try await theirs.coachState() == nil)
    }
}
