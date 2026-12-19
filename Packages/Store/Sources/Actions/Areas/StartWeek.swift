import Foundation
import Store

extension ActionArea {
    /// `training.setStartWeek`, listed into `ActionArea.plan` by that list's owner.
    static var startWeek: ActionArea {
        ActionArea(actions: [TrainingSetStartWeek.self], what: [(TrainingSetStartWeek.id, "A start week")])
    }
}

/// `training.setStartWeek`: the plan starts afresh at `week` from now, as the frozen app's `movedToWeek`. It restamps
/// `screenedAt` and keeps every log: the replay reads the logs before it as history. A `startedOn` still ahead
/// becomes today.
public enum TrainingSetStartWeek: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// The programme week, 1 to 16: the levels are 1, 3, 5 and 7.
        public var week: Int64
        public init(week: Int64) { self.week = week }
    }

    public static let id = ActionID("training.setStartWeek")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.startWeek"), .coach]
    public static let schema = Schema.object(
        properties: [("week", .integer(minimum: 1, maximum: TrainingProfile.programmeWeeks, refusal: .amount))],
        required: ["week"])
    public static let codes: [RefusalCode] = [.shape, .amount, .gone, .locked]

    /// Nil without a profile; a profile that will not open or read is `.locked` or `.gone` in `check`.
    static func stored(in journal: Journal, ctx: ActionContext) async throws -> (SealedRecord, TrainingProfile?)? {
        guard let record = try await journal.record(.trainingProfiles, id: ctx.person) else { return nil }
        return (record, record.opened.flatMap { TrainingProfile.read($0, zone: ctx.timeZone) })
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard (1...TrainingProfile.programmeWeeks).contains(i.week) else { return [.amount] }
        guard let (record, profile) = try await stored(in: journal, ctx: ctx) else { return [.gone] }
        if record.locked { return [.locked] }
        return profile == nil ? [.gone] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let (record, profile) = try await stored(in: journal, ctx: ctx), let old = profile else { throw UndoGone() }
        let content = moved(old, to: i.week, ctx: ctx)
        let write = try Writes.updateRecord(.trainingProfiles, id: ctx.person, content: content, sealer: sealer)
        return Change(
            writes: [write], refs: [RecordRef(.trainingProfiles, ctx.person)], undo: [.restoreRecord(record, exists: true)])
    }

    /// The profile's own keys in `trainingProfileContent`'s order, then any key this build does not know.
    static func moved(_ p: TrainingProfile, to week: Int64, ctx: ActionContext) -> JSONObject {
        var next = p
        next.startWeek = min(max(week, 1), TrainingProfile.programmeWeeks)
        next.weekSetAtMs = Int64((ctx.now.timeIntervalSince1970 * 1000).rounded())
        if let started = DayKey(parsing: p.startedOn), started > ctx.today { next.startedOn = ctx.today.text }
        var o = next.json
        for (k, v) in p.rest where o[k] == nil { o[k] = v }
        return o
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Your plan starts afresh at programme week \(i.week)."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .amount: "Pick a week from 1 to \(TrainingProfile.programmeWeeks)."
        case .gone: "Set up training first."
        case .locked: "Your training details won't open on this phone yet."
        case .long: "That's too long to save."
        case .shape: "That isn't a programme week."
        default: nil
        }
    }
}
