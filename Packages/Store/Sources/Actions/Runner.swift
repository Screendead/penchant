import Foundation
import Store

/// Runs actions: the stateless checks (the schema), the stateful checks, the confirm rule, the writes through the
/// store and the receipt. Typed calls from screens and tool calls from the coach take the same path, since a
/// typed input is encoded and checked against the same schema the server uses.
public actor ActionRunner {
    public let journal: Journal
    let sealer: Sealer
    public nonisolated let shelf = UndoShelf()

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

    func checked<A: Action>(_ a: A.Type, _ input: A.Input, ctx base: ActionContext, confirmed: Bool) async throws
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
        if let steps = change.undo, let window = A.policy.undoWindow, window > 0 {
            var expect: [RecordRef: String?] = [:]
            for ref in change.refs { expect.updateValue(try await Fingerprint.current(ref, in: journal), forKey: ref) }
            let t = UndoToken(
                id: ctx.newID(), action: A.id,
                expires: min(ctx.now.addingTimeInterval(window), change.undoUntil ?? .distantFuture), summary: summary,
                steps: steps, expect: expect, made: ctx.now)
            shelf.put(t)
            token = t
        }
        return ActionReceipt(
            id: ctx.newID(), action: A.id, outcome: .applied, refs: change.refs, words: summary, undo: token)
    }

    /// All together, so that a change never lands in part. A document written twice (an answer replaced: delete, then
    /// create) goes one write at a time.
    func write(_ writes: [DocumentWrite], action: String) async throws {
        guard !writes.isEmpty else { return }
        if Set(writes.map { RecordRef($0.collection, $0.id) }).count == writes.count {
            try await journal.apply(writes, action: action)
        } else {
            for w in writes { try await journal.apply(w, action: action) }
        }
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
