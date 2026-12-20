import Foundation
import Store

extension ActionArea {
    /// Marked dates (`dateMarkers`): History › Look back and Patterns.
    static var markers: ActionArea {
        ActionArea(
            actions: [MarkerAdd.self, MarkerRemove.self],
            what: [(MarkerAdd.id, "A marked date"), (MarkerRemove.id, "Removing a marked date")])
    }
}

/// `marker.add`: a day and a name, optionally about one habit. Run again with the same id it renames or moves that
/// marker.
public enum MarkerAdd: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var day: String
        public var name: String
        public var habitId: String?
        public init(day: String, name: String, habitId: String? = nil) {
            self.day = day
            self.name = name
            self.habitId = habitId
        }
    }

    public static let id = ActionID("marker.add")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("history.markDate"), .route("history.lookBack"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("day", RecordRules.day), ("name", .string(maxUTF16: DateMarker.nameLimit, refusal: .long)),
            ("habitId", RecordRules.id),
        ],
        required: ["day", "name"])
    public static let codes: [RefusalCode] = [.shape, .long, .unknownHabit, .locked]

    static func name(_ i: Input) -> String { i.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard DayKey(parsing: i.day) != nil, !name(i).isEmpty else { return [.shape] }
        if name(i).utf16.count > DateMarker.nameLimit { return [.long] }
        if let habit = i.habitId, try await !journal.habits().contains(where: { $0.id == habit }) { return [.unknownHabit] }
        if try await journal.record(.dateMarkers, id: ctx.newID())?.locked == true { return [.locked] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let day = DayKey(parsing: i.day) else { throw UndoGone() }
        let id = ctx.newID()
        let ref = RecordRef(.dateMarkers, id)
        let content = DateMarker(id: id, day: day, name: name(i), habitID: i.habitId).content
        if let old = try await journal.record(.dateMarkers, id: id) {
            let write = try Writes.updateRecord(.dateMarkers, id: id, content: content, sealer: sealer)
            return Change(writes: [write], refs: [ref], undo: [.restoreRecord(old, exists: true)])
        }
        let write = try Writes.createRecord(
            .dateMarkers, id: id, ownerID: ctx.person, createdAt: ctx.now, content: content, sealer: sealer)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Marked \(name(i))."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .long: "That name is too long. Keep it under \(DateMarker.nameLimit) characters."
        default: RecordRules.words(code, thing: "date")
        }
    }
}

/// `marker.remove`: waits for a tap, since it deletes what the person made (Jack, 2026-12-18); Undo puts it back as
/// it was.
public enum MarkerRemove: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var markerId: String
        public init(markerId: String) { self.markerId = markerId }
    }

    public static let id = ActionID("marker.remove")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("history.lookBack"), .route("history.patterns"), .coach]
    public static let schema = Schema.object(properties: [("markerId", RecordRules.id)], required: ["markerId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await RecordRules.existing(.dateMarkers, i.markerId, in: journal).1
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.record(.dateMarkers, id: i.markerId) else { throw UndoGone() }
        let ref = RecordRef(.dateMarkers, i.markerId)
        return Change(
            writes: [Writes.delete(.dateMarkers, id: i.markerId)], refs: [ref], undo: [.restoreRecord(old, exists: false)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let name = try await journal.record(.dateMarkers, id: i.markerId)?.dateMarker?.name
        return name.map { "Removed \($0)." } ?? "Removed the date."
    }

    public static func words(_ code: RefusalCode) -> String? { RecordRules.words(code, thing: "date") }
}
