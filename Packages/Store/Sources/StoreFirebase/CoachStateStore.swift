@preconcurrency import FirebaseFirestore
import Foundation
import Store

/// What became of a coach state write.
package enum CoachStateLanding: Sendable, Equatable {
    /// On the server.
    case landed
    /// Another write moved the stored `rev` first.
    case stale
    /// Durable here; it lands when the server can be reached.
    case waiting
    /// The rules refused it for another reason than the `rev`.
    case refused
}

/// The coach state's plaintext as stored and the `rev` it was read at.
package struct CoachStateRead: Sendable, Equatable {
    package let plaintext: Data
    package let rev: Int64
    package init(plaintext: Data, rev: Int64) {
        self.plaintext = plaintext
        self.rev = rev
    }
}

/// Whichever of the drain and the caller's deadline claims an intent first decides who reports it.
final class Claim: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<CoachStateLanding, Never>?
    init(_ c: CheckedContinuation<CoachStateLanding, Never>) { continuation = c }
    /// False when the other side already answered.
    @discardableResult
    func resume(_ value: CoachStateLanding) -> Bool {
        let c = lock.withLock { () -> CheckedContinuation<CoachStateLanding, Never>? in
            defer { continuation = nil }
            return continuation
        }
        c?.resume(returning: value)
        return c != nil
    }
}

final class DrainOutcome: @unchecked Sendable {
    var value: DrainStep = .unreachable
}

enum DrainStep: Sendable {
    case landed, already, conflict, refused, unreachable
}

/// The first of a transaction's answer and a deadline: a transaction offline may retry for a long time.
final class FirstStep: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<DrainStep, Never>?
    init(_ c: CheckedContinuation<DrainStep, Never>) { continuation = c }
    func resume(_ value: DrainStep) {
        let c = lock.withLock { () -> CheckedContinuation<DrainStep, Never>? in
            defer { continuation = nil }
            return continuation
        }
        c?.resume(returning: value)
    }
}

/// `coachState/{uid}` and `appState/{uid}`: read by id, written only in a transaction that checks the stored `rev`,
/// as `FirestoreCoachStore.update` does on master. Every write is first an intent in the outbox, so a kill or a lost
/// connection keeps it; intents drain one at a time, in order, each based on the one before it of its collection. A
/// transaction never touches the local cache, so while intents wait the newest of them is the state.
extension FirestoreStore {
    /// How long a caller waits for its transaction before it returns with the intent durable.
    static let coachStateWait: Duration = .seconds(1)
    /// How long one transaction may take before the drain stops and waits for the next reconnect. A transaction
    /// that commits after this is found on the server by the next drain and dropped.
    static let transactionWait: Duration = .seconds(20)

    /// The coach state and app state writes waiting to land, oldest first.
    public nonisolated func outboxIntents() -> [CoachStateIntent] { outbox.intents() }

    nonisolated func revDoc(_ c: StoreCollection) -> DocumentReference { db.collection(c.rawValue).document(uid) }

    nonisolated func intents(_ c: StoreCollection) -> [CoachStateIntent] { outbox.intents().filter { $0.collection == c } }

    package func coachState() async throws -> CoachStateRead? { try await revState(.coachState) }

    package func appState() async throws -> CoachStateRead? { try await revState(.appState) }

    /// The newest waiting intent's state, else the stored document's: this phone's copy while an open listen keeps it
    /// current, else the server's when it can answer, so a caller told `stale` reads what beat it. Nil when there is none; throws `WriteRefusal.locked` for a document
    /// this key cannot open, so nothing ever writes over another key's state.
    package func revState(_ c: StoreCollection) async throws -> CoachStateRead? {
        guard !streams.isClosed, auth.currentUser?.uid == uid else { throw StoreClosed() }
        let context = SealContext.document(c.rawValue, uid)
        if let tip = intents(c).last {
            guard let plaintext = try? sealer.openFile(tip.sealed, context: context) else { throw WriteRefusal.locked }
            return CoachStateRead(plaintext: plaintext, rev: tip.rev)
        }
        let read: CoachStateRead?
        let landed = landedLast[c]
        do {
            var here: DocumentSnapshot?
            if shown.isCurrent(c) { here = try? await revDoc(c).getDocument(source: .cache) }
            let snapshot = if let here { here } else { try await Self.latest(revDoc(c)) }
            read = snapshot.exists ? try Self.open(FirestoreCoding.document(snapshot), c, uid: uid, sealer: sealer) : nil
        } catch let refusal as WriteRefusal {
            throw refusal
        } catch {
            // Offline with nothing cached: what this store last landed, if anything.
            guard let landed else { throw error }
            read = landed
        }
        guard auth.currentUser?.uid == uid else { throw StoreClosed() }
        // A cached copy can be older than a transaction this store committed.
        if let landed, landed.rev > read?.rev ?? 0 { return landed }
        return read
    }

    nonisolated static func open(_ d: StoredDocument, _ c: StoreCollection = .coachState, uid: String, sealer: Sealer)
        throws -> CoachStateRead
    {
        let context = SealContext.document(c.rawValue, uid)
        guard let envelope = d["sealed"]?.bytes, let plaintext = try? sealer.openFile(envelope, context: context)
        else { throw WriteRefusal.locked }
        // The document's `rev` is the one the rules check; the copy inside the envelope can lag it.
        let rev: Int64 =
            if case .int(let r)? = d["rev"] { r } else { c == .coachState ? CoachState.decode(plaintext).rev : 0 }
        return CoachStateRead(plaintext: plaintext, rev: rev)
    }

    package func applyCoachState(_ write: DocumentWrite, basedOn: Int64?, action: String, input: Data? = nil)
        async throws -> CoachStateLanding
    {
        guard write.collection == .coachState else { throw WriteRefusal.badShape }
        return try await applyRevState(write, basedOn: basedOn, action: action, input: input)
    }

    /// Writes `write` (`Writes.coachState` or `.appState`) only while the stored `rev` is still `basedOn`. Returns
    /// `.landed` once on the server, `.waiting` once the intent is durable and the server cannot be reached in time,
    /// `.stale` when the `rev` moved: nothing is then written and the caller reads again.
    package func applyRevState(_ write: DocumentWrite, basedOn: Int64?, action: String, input: Data? = nil)
        async throws -> CoachStateLanding
    {
        guard !streams.isClosed else { throw StoreClosed() }
        guard write.collection.revChecked, write.id == uid, CollectionTable.violations(write).isEmpty,
            owned(write), case .value(.int(let rev))? = write["rev"], rev == (basedOn ?? 0) + 1,
            (write.op == .create) == (basedOn == nil)
        else { throw WriteRefusal.badShape }
        // While intents wait, the newest is the state; otherwise the transaction checks the server.
        if let tip = intents(write.collection).last, tip.rev != basedOn { return .stale }
        let intent = try outbox.appendIntent(write, basedOn: basedOn, action: action, input: input)
        ownStates.changed(write.collection)
        guard !drainHeld else { return .waiting }
        // Another still waits, so the server is not answering; this one lands after it.
        guard outbox.intents().first?.sequence == intent.sequence else {
            kickDrain()
            return .waiting
        }
        let outcome = await withCheckedContinuation { (c: CheckedContinuation<CoachStateLanding, Never>) in
            let claim = Claim(c)
            callers[intent.sequence] = claim
            Task {
                try? await Task.sleep(for: Self.coachStateWait)
                self.giveUp(intent.sequence, claim)
            }
            kickDrain()
        }
        return outcome
    }

    /// A restore's app state, written over whatever this account holds at the next `rev`: every account writes its
    /// own at launch, so a restore never finds none.
    public func replaceAppState(_ plaintext: Data) async throws {
        for attempt in 0..<2 {
            let current = try await revState(.appState)
            let write = try Writes.appState(
                uid: uid, plaintext: plaintext, rev: (current?.rev ?? 0) + 1, createdAt: Date(), sealer: sealer)
            switch try await applyRevState(write, basedOn: current?.rev, action: "restore") {
            case .landed, .waiting: return
            case .stale where attempt == 0: continue
            case .stale, .refused: throw WriteRefusal.badShape
            }
        }
    }

    func giveUp(_ sequence: Int64, _ claim: Claim) {
        if callers[sequence] === claim { callers[sequence] = nil }
        claim.resume(.waiting)
    }

    func kickDrain() {
        guard drain == nil, !drainHeld else { return }
        drain = Task { await self.runDrain() }
    }

    /// Tests only: holds the drain, since a transaction may still reach the emulator after `disableNetwork()`.
    package func holdCoachStateDrain(_ held: Bool) { drainHeld = held }

    /// Lands the waiting intents once the head intent's document is heard from the server again.
    func watchForReconnect() {
        guard reconnectWatch == nil, let head = outbox.intents().first else { return }
        let registration = revDoc(head.collection).addSnapshotListener(includeMetadataChanges: true) {
            [weak self] snapshot, _ in
            guard let snapshot, !snapshot.metadata.isFromCache else { return }
            Task { await self?.reconnected() }
        }
        reconnectWatch = Registration(registration)
    }

    func reconnected() {
        reconnectWatch?.registration.remove()
        reconnectWatch = nil
        // Heard from the server while a transaction still fails: retry, but not in a tight loop.
        Task {
            try? await Task.sleep(for: .seconds(2))
            self.kickDrain()
        }
    }

    /// At launch and on reconnect: lands each waiting intent in order and stops at the first the server cannot
    /// answer. An intent already on the server (a kill after the commit) is dropped; one whose `rev` moved, or the
    /// rules refused, is a refusal, and so is every intent of its collection after it, since each is based on the
    /// one before.
    public func drainCoachState() async {
        if let running = drain { await running.value }
        kickDrain()
        await drain?.value
    }

    func runDrain() async {
        defer { drain = nil }
        while !streams.isClosed, let head = outbox.intents().first {
            let step = await land(head)
            switch step {
            case .landed, .already:
                if let plaintext = try? sealer.openFile(
                    head.sealed, context: SealContext.document(head.collection.rawValue, uid))
                {
                    landedLast[head.collection] = CoachStateRead(plaintext: plaintext, rev: head.rev)
                }
                ownStates.landed(head)
                outbox.removeIntent(head.sequence)
                settle(head, .landed)
            case .conflict, .refused:
                shown.doubt(head.collection)
                let lost = intents(head.collection)
                for intent in lost { outbox.removeIntent(intent.sequence) }
                ownStates.changed(head.collection)
                for intent in lost { settle(intent, step == .refused && intent == head ? .refused : .stale) }
            case .unreachable:
                watchForReconnect()
                return
            }
        }
    }

    /// Answers a caller still waiting on `intent`; with none, a conflict becomes a refusal.
    func settle(_ intent: CoachStateIntent, _ landing: CoachStateLanding) {
        if let claim = callers.removeValue(forKey: intent.sequence), claim.resume(landing) { return }
        switch landing {
        case .stale: refuse(Refusal(line: intent.line, code: .conflict))
        case .refused: refuse(Refusal(line: intent.line, code: .refusedByServer))
        case .landed, .waiting: return
        }
        publish()
    }

    nonisolated func land(_ intent: CoachStateIntent) async -> DrainStep {
        await withCheckedContinuation { (c: CheckedContinuation<DrainStep, Never>) in
            let first = FirstStep(c)
            Task { first.resume(await self.transact(intent)) }
            Task {
                try? await Task.sleep(for: Self.transactionWait)
                first.resume(.unreachable)
            }
        }
    }

    nonisolated func transact(_ intent: CoachStateIntent) async -> DrainStep {
        let doc = revDoc(intent.collection)
        let uid = uid
        let data = FirestoreCoding.data(intent.write)
        let step = DrainOutcome()
        do {
            _ = try await db.runTransaction { tx, errorPointer -> Any? in
                let snapshot: DocumentSnapshot
                do { snapshot = try tx.getDocument(doc) } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
                let stored = snapshot.exists ? FirestoreCoding.document(snapshot) : nil
                let storedRev: Int64? = stored.map { if case .int(let r)? = $0["rev"] { r } else { 0 } }
                if storedRev == intent.basedOn {
                    if snapshot.exists { tx.updateData(data, forDocument: doc) } else { tx.setData(data, forDocument: doc) }
                    step.value = .landed
                } else if storedRev == intent.rev, stored?["sealed"]?.bytes == intent.sealed,
                    stored?["ownerID"]?.string == uid
                {
                    step.value = .already
                } else {
                    step.value = .conflict
                }
                return nil
            }
            return step.value
        } catch {
            let error = error as NSError
            guard error.domain == FirestoreErrorDomain else { return .unreachable }
            switch error.code {
            case FirestoreErrorCode.permissionDenied.rawValue, FirestoreErrorCode.invalidArgument.rawValue: return .refused
            // Contention past the SDK's retries, or no server: the next drain reads again.
            default: return .unreachable
            }
        }
    }
}
