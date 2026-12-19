import Foundation
import Store

/// `note.followUp`: the person's answer to the coach's question about one note, stored with the question and the
/// quoted words as the note's `followUpQuestion`, `followUpQuote` and `followUpAnswer`, the fields the frozen app's
/// follow-up writes. Names either an entry or a day's note, never both.
public enum NoteFollowUp: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var entryId: String?
        public var day: String?
        public var question: String
        public var quote: String
        public var answer: String

        public init(entryId: String? = nil, day: String? = nil, question: String, quote: String, answer: String) {
            self.entryId = entryId
            self.day = day
            self.question = question
            self.quote = quote
            self.answer = answer
        }
    }

    public static let maxQuestion = 140
    public static let maxQuote = 120
    public static let maxAnswer = 500

    public static let id = ActionID("note.followUp")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("coach.followUp"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("entryId", HabitRules.idSchema), ("day", .string(pattern: Schema.dayPattern)),
            ("question", .string(maxUTF16: maxQuestion, refusal: .long)),
            ("quote", .string(maxUTF16: maxQuote, refusal: .long)),
            ("answer", .string(maxUTF16: maxAnswer, refusal: .long)),
        ], required: ["question", "quote", "answer"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked, .long]

    static func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        // A blank question or answer would read back as no follow-up at all (`FollowUp.read`).
        if blank(i.question) || blank(i.answer) { return [.shape] }
        switch (i.entryId, i.day) {
        case (let id?, nil):
            guard let e = try await journal.entry(id: id) else { return [.gone] }
            return e.locked ? [.locked] : []
        case (nil, let d?):
            guard let day = DayKey(parsing: d) else { return [.shape] }
            guard let n = try await journal.dayNote(id: DayNote.id(ownerID: ctx.person, day: day)) else { return [.gone] }
            return n.locked ? [.locked] : []
        default:
            return [.shape]
        }
    }

    static func followUp(_ i: Input) -> FollowUp {
        FollowUp(question: i.question, quote: i.quote.isEmpty ? nil : i.quote, answer: i.answer)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        if let id = i.entryId {
            guard let old = try await journal.entry(id: id) else { throw UndoGone() }
            var content = old.content
            content.followUp = followUp(i)
            let write = try Writes.updateEntry(id: old.id, content: content, sealer: sealer)
            return Change(
                writes: [write], refs: [RecordRef(.activities, old.id)],
                undo: [.restoreEntry(previous: old, measure: false, time: false, content: true)])
        }
        guard let d = i.day, let day = DayKey(parsing: d) else { throw UndoGone() }
        let id = DayNote.id(ownerID: ctx.person, day: day)
        guard let old = try await journal.dayNote(id: id) else { throw UndoGone() }
        var note = old
        note.followUp = followUp(i)
        let write = try Writes.setDayNote(
            ownerID: ctx.person, day: day, content: note.content, replacing: true, sealer: sealer)
        return Change(writes: [write], refs: [RecordRef(.dayNotes, id)], undo: [.restoreDayNote(old, exists: true)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        guard i.entryId == nil, let day = i.day.flatMap(DayKey.init(parsing:)) else { return "Saved your answer with the entry." }
        return "Saved your answer with the note for \(Wording.day(day, ctx: ctx))."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That answer didn't come through whole. Try it again."
        case .gone: "That note isn't there any more."
        case .locked: "That note can't be opened on this phone yet, so the answer can't be saved here. Enter your recovery key first."
        case .long: "Keep the answer to 500 characters or fewer, and the question to 140."
        case .amount: "That answer didn't come through whole."
        default: nil
        }
    }
}
