import Foundation
import Store

/// `day.note`: the note about one local day. Empty text clears it, which deletes the note, as the Flutter app's
/// Delete does.
public enum DayNoteSet: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var day: String
        public var text: String
        /// Stored as the note's `triggers`, as the frozen app does. Nil keeps the note's tags.
        public var tags: [String]?
        public init(day: String, text: String, tags: [String]? = nil) {
            self.day = day
            self.text = text
            self.tags = tags
        }
    }

    public static let maxLength = 2000

    public static let id = ActionID("day.note")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("day.note"), .route("log.somethingElse.note"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("day", .string(pattern: Schema.dayPattern)),
            ("text", .string(maxUTF16: maxLength, refusal: .long)), ("tags", EntryRules.tags),
        ], required: ["day", "text"])
    public static let codes: [RefusalCode] = [.shape, .future, .long, .locked, .gone, .tooManyTags]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let day = DayKey(parsing: i.day) else { return [.shape] }
        if day > ctx.today { return [.future] }
        let note = try await journal.dayNote(id: DayNote.id(ownerID: ctx.person, day: day))
        if note?.locked == true { return [.locked] }
        if i.text.isEmpty && note == nil { return [.gone] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let day = DayKey(parsing: i.day) else { throw UndoGone() }
        let id = DayNote.id(ownerID: ctx.person, day: day)
        let ref = RecordRef(.dayNotes, id)
        let old = try await journal.dayNote(id: id)
        if i.text.isEmpty, let old {
            return Change(writes: [Writes.delete(.dayNotes, id: id)], refs: [ref], undo: [.restoreDayNote(old, exists: false)])
        }
        // A replacement keeps the follow-up and the keys this build does not know, and the tags unless given.
        var content = old?.content ?? DayNote.content(text: i.text)
        content["text"] = .string(i.text)
        if let tags = i.tags { content["triggers"] = .array(tags.map(JSONValue.string)) }
        let write = try Writes.setDayNote(
            ownerID: ctx.person, day: day, content: content, replacing: old != nil, sealer: sealer)
        let undo: UndoStep = old.map { .restoreDayNote($0, exists: true) } ?? .deleteDayNote(id: id)
        return Change(writes: [write], refs: [ref], undo: [undo])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let day = DayKey(parsing: i.day).map { Wording.day($0, ctx: ctx) } ?? i.day
        return i.text.isEmpty ? "Cleared the note for \(day)." : "Saved the note for \(day)."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That note didn't name a day."
        case .future: "That day hasn't come yet. Notes are for today or earlier."
        case .long: "Keep a day's note to 2,000 characters or fewer, and each tag to 60."
        case .tooManyTags: "Pick 10 tags or fewer."
        case .locked: "That day's note can't be opened on this phone yet, so it can't be changed here. Enter your recovery key first."
        case .gone: "There's no note on that day to clear."
        case .amount: "That note didn't come through whole."
        default: nil
        }
    }
}
