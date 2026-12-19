import Foundation
import Store

extension ActionArea {
    /// The stored conversation writes `coachThread` through `Writes.createRecord(.coachThread, …)`; it has no coach tool.
    static var thread: ActionArea {
        ActionArea(
            actions: [ThreadAdd.self, ThreadChange.self],
            what: [(ThreadAdd.id, "A message in Coach"), (ThreadChange.id, "A change to a message in Coach")])
    }
}

enum ThreadRules {
    static let id = Schema.string(minUTF16: 1, maxUTF16: 128, pattern: "^[A-Za-z0-9_-]+$")
    static let message = Schema.string(minUTF16: 2)
    static let codes: [RefusalCode] = [.shape, .long]

    static func read(_ text: String) -> ThreadMessage? {
        (try? JSON.decode(Data(text.utf8)))?.object.flatMap(ThreadMessage.read)
    }

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .long: "That message is too long to keep."
        default: RecordRules.words(code, thing: "message")
        }
    }
}

/// `thread.add`: a message said in Coach, kept under the id it has on screen. Quiet: no receipt, no Undo.
public enum ThreadAdd: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var id: String
        public var at: Date
        /// A `ThreadMessage`'s JSON.
        public var message: String
        public init(id: String, at: Date, message: String) {
            self.id = id
            self.at = at
            self.message = message
        }
    }

    public static let id = ActionID("thread.add")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("coach")]
    public static let schema = Schema.object(
        properties: [("id", ThreadRules.id), ("at", RecordRules.at), ("message", ThreadRules.message)],
        required: ["id", "at", "message"])
    public static let codes = ThreadRules.codes

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        ThreadRules.read(i.message) == nil ? [.shape] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        guard let m = ThreadRules.read(i.message)?.fitted() else { throw WriteRefusal.tooLarge }
        let write = try Writes.createRecord(
            .coachThread, id: i.id, ownerID: ctx.person, createdAt: i.at, content: m.json, sealer: sealer)
        return Change(writes: [write], refs: [RecordRef(.coachThread, i.id)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "" }
    public static func words(_ code: RefusalCode) -> String? { ThreadRules.words(code) }
}

/// `thread.change`: a kept message whose blocks changed (an Undo used, a review saved), sealed again whole.
public enum ThreadChange: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var id: String
        public var message: String
        public init(id: String, message: String) {
            self.id = id
            self.message = message
        }
    }

    public static let id = ActionID("thread.change")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("coach")]
    public static let schema = Schema.object(
        properties: [("id", ThreadRules.id), ("message", ThreadRules.message)], required: ["id", "message"])
    public static let codes = ThreadRules.codes

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        ThreadRules.read(i.message) == nil ? [.shape] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        guard let m = ThreadRules.read(i.message)?.fitted() else { throw WriteRefusal.tooLarge }
        let write = try Writes.updateRecord(.coachThread, id: i.id, content: m.json, sealer: sealer)
        return Change(writes: [write], refs: [RecordRef(.coachThread, i.id)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "" }
    public static func words(_ code: RefusalCode) -> String? { ThreadRules.words(code) }
}
