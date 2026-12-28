import Foundation
import Store

/// Runs actions: the stateless checks (the schema), the stateful checks, the confirm rule, the writes through the
/// store and the receipt. Typed calls from screens and tool calls from the coach take the same path, since a
/// typed input is encoded and checked against the same schema the server uses.
public actor ActionRunner {
    public let journal: Journal
    let sealer: Sealer
    public nonisolated let shelf = UndoShelf()
    /// Who hears of entries made and deleted, for what keeps a copy of them outside the journal (Apple Health).
    public nonisolated let entryWrites = EntryWrites()
    private var busy: Set<Line> = []
    private var waiting: [Line: [CheckedContinuation<Void, Never>]] = [:]

    public init(journal: Journal, sealer: Sealer) {
        self.journal = journal
        self.sealer = sealer
    }

    public func run<A: Action>(_ a: A.Type, _ input: A.Input, ctx: ActionContext, confirmed: Bool = false)
        async throws -> ActionReceipt
    {
        let data = try Schema.encoder.encode(input)
        if let code = A.stateless(data) { return refused(a, [code]) }
        return try await checked(a, input, ctx: ctx, confirmed: confirmed)
    }

    /// The coach's path: a tool name and its JSON input as the server sends them.
    public func run(tool: String, input: Data, ctx: ActionContext, confirmed: Bool = false) async throws
        -> ActionReceipt
    {
        guard let a = Catalogue.action(ActionID(tool)), a.policy != .uiOnly else {
            return ActionReceipt(
                id: ctx.newID(), action: ActionID(tool), outcome: .refused([.shape]),
                words: "That isn't something Penchant can do.", undo: nil)
        }
        return try await open(a, tool: input, ctx: ctx, confirmed: confirmed)
    }

    func open<A: Action>(_ a: A.Type, tool data: Data, ctx: ActionContext, confirmed: Bool) async throws
        -> ActionReceipt
    {
        if let code = A.stateless(data) { return refused(a, [code]) }
        guard let input = try? Schema.decoder.decode(A.Input.self, from: data) else { return refused(a, [.shape]) }
        return try await checked(a, input, ctx: ctx, confirmed: confirmed)
    }

    /// An action that reads a document and writes it back whole goes one at a time, or two quick ones would each write
    /// what the other had not read (two items typed onto one shopping list). The shelves have a line and the training
    /// state another; a log waits behind neither.
    enum Line { case shelves, state }

    static func line(_ id: ActionID) -> Line? {
        switch id.rawValue.prefix(while: { $0 != "." }) {
        case "child", "dinner", "dinners", "household", "kitchen", "mealPlan", "shopping", "spend": .shelves
        case "areas", "callIt", "coach", "food", "intake", "photo", "plan", "session", "training": .state
        default: nil
        }
    }

    private func enter(_ line: Line) async {
        if busy.insert(line).inserted { return }
        await withCheckedContinuation { waiting[line, default: []].append($0) }
    }

    /// The line stays busy when it passes to the next.
    private func leave(_ line: Line) {
        if waiting[line]?.isEmpty ?? true { busy.remove(line) } else { waiting[line]?.removeFirst().resume() }
    }

    func checked<A: Action>(_ a: A.Type, _ input: A.Input, ctx: ActionContext, confirmed: Bool) async throws
        -> ActionReceipt
    {
        let undoes = (input as? UndoAction.Input).flatMap { shelf.token($0.token)?.action }
        guard let line = Self.line(undoes ?? A.id) else { return try await inTurn(a, input, ctx: ctx, confirmed: confirmed) }
        await enter(line)
        defer { leave(line) }
        return try await inTurn(a, input, ctx: ctx, confirmed: confirmed)
    }

    private func inTurn<A: Action>(_ a: A.Type, _ input: A.Input, ctx base: ActionContext, confirmed: Bool) async throws
        -> ActionReceipt
    {
        var ctx = base
        ctx.shelf = shelf
        let codes = try await A.check(input, in: journal, ctx: ctx)
        if !codes.isEmpty { return refused(a, codes) }
        let waits: Bool
        switch A.policy {
        case .uiOnly: waits = false
        case .confirm: waits = !confirmed
        case .now:
            let far = try await A.needsConfirm(input, in: journal, ctx: ctx)
            waits = far && !confirmed
        }
        let summary = try await A.summary(input, in: journal, ctx: ctx)
        if waits {
            return ActionReceipt(
                id: ctx.newID(), action: A.id, outcome: .needsConfirm, refs: [], words: summary, undo: nil)
        }
        let change: Change
        do {
            change = try await A.apply(input, in: journal, ctx: ctx, sealer: sealer)
        } catch let r as WriteRefusal {
            return refused(a, [Self.code(r)])
        } catch is UndoGone {
            return refused(a, [.gone])
        } catch let r as PlanRefusal {
            return refused(a, [r.code])
        }
        try await write(change.writes, action: A.id.rawValue)
        var token: UndoToken?
        if let steps = change.undo, let window = A.policy.undoWindow ?? change.undoUntil?.timeIntervalSince(ctx.now), window > 0 {
            var expect: [RecordRef: String?] = [:]
            for ref in change.refs { expect.updateValue(try await Fingerprint.current(ref, in: journal), forKey: ref) }
            let t = UndoToken(
                id: ctx.newID(), action: A.id,
                expires: min(ctx.now.addingTimeInterval(window), change.undoUntil ?? .distantFuture), summary: summary,
                steps: steps, expect: expect, made: ctx.now, byCoach: ctx.via == .coach)
            shelf.put(t)
            token = t
        }
        return ActionReceipt(
            id: ctx.newID(), action: A.id, outcome: .applied, refs: change.refs, words: summary, undo: token)
    }

    func write(_ writes: [DocumentWrite], action: String) async throws {
        if writes.isEmpty { return }
        try await journal.apply(writes, action: action)
        entryWrites.heard(writes)
    }

    /// Takes back the change `token` names.
    public func undo(_ token: UndoToken, ctx: ActionContext) async throws -> ActionReceipt {
        try await run(UndoAction.self, .init(token: token.id), ctx: ctx)
    }

    func refused<A: Action>(_ a: A.Type, _ codes: [RefusalCode]) -> ActionReceipt {
        ActionReceipt(
            id: ActionContext.firestoreID(), action: A.id, outcome: .refused(codes), refs: [],
            words: codes.map { A.words($0) ?? Catalogue.missingWords }.joined(separator: " "), undo: nil)
    }

    static func code(_ r: WriteRefusal) -> RefusalCode {
        switch r {
        case .tooLarge: .long
        case .locked: .locked
        case .badQuantity: .amount
        case .badShape: .shape
        }
    }
}

/// The entries each action made and deleted, told once the write is durable on this device.
public final class EntryWrites: @unchecked Sendable {
    private let lock = NSLock()
    private var listener: (@Sendable (_ made: [String], _ deleted: [String]) -> Void)?

    public func listen(_ listener: (@Sendable (_ made: [String], _ deleted: [String]) -> Void)?) {
        lock.withLock { self.listener = listener }
    }

    func heard(_ writes: [DocumentWrite]) {
        let entries = writes.filter { $0.collection == .activities }
        let made = entries.filter { $0.op == .create }.map(\.id)
        let deleted = entries.filter { $0.op == .delete }.map(\.id)
        if made.isEmpty, deleted.isEmpty { return }
        lock.withLock { listener }?(made, deleted)
    }
}

extension ActionReceipt {
    init(id: String, action: ActionID, outcome: Outcome, words: String, undo: UndoToken?) {
        self.init(id: id, action: action, outcome: outcome, refs: [], words: words, undo: undo)
    }
}

extension Action {
    /// The schema's refusal for an encoded input, or nil when it fits.
    static func stateless(_ data: Data) -> RefusalCode? {
        guard let value = try? JSON.decode(data) else { return .shape }
        return schema.refusal(for: value)
    }
}
