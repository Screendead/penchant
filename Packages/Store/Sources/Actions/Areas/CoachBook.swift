import Foundation
import Store

extension ActionArea {
    /// The coach's own book: what it was told to remember, its praise and grades, what the person said they would do,
    /// its check-ins, questions and suggestions to buy, an owed session let go and a workout counted.
    static var coachBook: ActionArea {
        ActionArea(
            actions: [
                CoachRemember.self, CoachForget.self, CoachCommend.self, CoachGradeWeek.self, CommitmentMake.self,
                CommitmentDrop.self, CoachCheckInSet.self, CoachCheckInDrop.self, CoachAskQuestion.self,
                CoachSuggestPurchase.self, PurchaseMark.self, OwedWriteOff.self, WorkoutCount.self,
            ],
            what: [
                (CoachRemember.id, "A note your coach keeps"), (CoachForget.id, "Forgetting a note"),
                (CoachCommend.id, "Your coach's praise"), (CoachGradeWeek.id, "A week's grade"),
                (CommitmentMake.id, "What you said you'd do"), (CommitmentDrop.id, "Letting go of what you said"),
                (CoachCheckInSet.id, "A check-in from your coach"), (CoachCheckInDrop.id, "Cancelling a check-in"),
                (CoachAskQuestion.id, "A question from your coach"), (CoachSuggestPurchase.id, "Something to buy"),
                (PurchaseMark.id, "Whether you bought it"), (OwedWriteOff.id, "Letting go of an owed session"),
                (WorkoutCount.id, "Counting a workout"),
            ])
    }
}

/// A change to the coach state's lists, checked on what is stored and written over the `rev` read.
enum CoachBook {
    static func refusals(in journal: Journal, _ change: (inout CoachState) throws(PlanRefusal) -> Void) async throws -> [RefusalCode] {
        let refused = try await PlanRules.dryRun(in: journal, change)
        guard refused.isEmpty else { return refused }
        // A record the store's reader would drop is never written.
        var s = try await PlanRules.state(in: journal)
        do { try change(&s) } catch { return [error.code] }
        return BookUndo(before: s, after: CoachState.read(.object(s.json))).rows.isEmpty ? [] : [.shape]
    }

    static func run(
        _ action: ActionID, in journal: Journal, ctx: ActionContext, sealer: Sealer,
        _ change: (inout CoachState) throws(PlanRefusal) -> Void
    ) async throws -> Change {
        let (before, after) = try await PlanRules.rewrite(action, in: journal, ctx: ctx, sealer: sealer, change)
        return Change(
            writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: [.restoreBook(BookUndo(before: before, after: after))])
    }

    static func line(_ most: Int) -> Schema { .string(minUTF16: 1, maxUTF16: most, refusal: .long) }
    static let day = Schema.string(pattern: Schema.dayPattern)
    static let why = line(200)

    static func tidy(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    static func same(_ a: String, _ b: String) -> Bool { tidy(a).lowercased() == tidy(b).lowercased() }

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That can't be saved as it is."
        case .long: "That's too long to save."
        case .amount: "That number is out of range."
        case .locked: "A newer version of Penchant wrote what your coach keeps. Update Penchant to change it."
        default: nil
        }
    }
}

/// What an action changed in the coach state's lists, record by record, to take back only that.
public struct BookUndo: Equatable, Sendable {
    struct Row: Equatable, Sendable {
        var list: String
        var key: String
        var was: JSONValue?
        var now: JSONValue?
    }

    let rows: [Row]

    /// Each list, and the field that names its records.
    static let lists = [
        ("memory", "id"), ("commendations", "week"), ("verdicts", "week"), ("commitments", "id"), ("checkIns", "at"),
        ("purchases", "id"), ("ledger", "ref"), ("workouts", "id"),
    ]

    init(before: CoachState, after: CoachState) {
        let (old, new) = (before.json, after.json)
        rows = Self.lists.flatMap { list, field in
            let (was, now) = (Self.records(old[list], field), Self.records(new[list], field))
            return Set(was.keys).union(now.keys).sorted().compactMap { key in
                was[key] == now[key] ? nil : Row(list: list, key: key, was: was[key], now: now[key])
            }
        }
    }

    init?(json: JSONValue) {
        guard let rows = json.array?.compactMap({ v -> Row? in
            guard let o = v.object, let list = o["list"]?.string, let key = o["key"]?.string else { return nil }
            func record(_ name: String) -> JSONValue? { o[name].flatMap { $0 == .null ? nil : $0 } }
            return Row(list: list, key: key, was: record("was"), now: record("now"))
        }), !rows.isEmpty else { return nil }
        self.rows = rows
    }

    var json: JSONValue {
        .array(rows.map { .object(JSONObject(["list": .string($0.list), "key": .string($0.key), "was": $0.was ?? .null, "now": $0.now ?? .null])) })
    }

    private static func key(_ v: JSONValue, _ field: String) -> String? {
        let named = v.object?[field]
        return named?.string ?? named?.int.map(String.init)
    }

    private static func records(_ v: JSONValue?, _ field: String) -> [String: JSONValue] {
        Dictionary((v?.array ?? []).compactMap { row in key(row, field).map { ($0, row) } }) { a, _ in a }
    }

    private static func field(_ list: String) -> String { lists.first { $0.0 == list }?.1 ?? "id" }

    func stillAsLeft(in journal: Journal) async throws -> Bool {
        let now = try await PlanRules.state(in: journal).json
        return rows.allSatisfy { Self.records(now[$0.list], Self.field($0.list))[$0.key] == $0.now }
    }

    func restore(in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws {
        _ = try await PlanRules.rewrite(UndoAction.id, in: journal, ctx: ctx, sealer: sealer) { s in
            var doc = s.json
            for row in rows {
                var list = doc[row.list]?.array ?? []
                let at = list.firstIndex { Self.key($0, Self.field(row.list)) == row.key }
                switch (at, row.was) {
                case (let at?, let was?): list[at] = was
                case (let at?, nil): list.remove(at: at)
                case (nil, let was?): list.append(was)
                case (nil, nil): break
                }
                doc[row.list] = .array(list)
            }
            s = CoachState.read(.object(doc))
        }
    }
}

// MARK: - Notes

/// `coach.remember`: a note the coach keeps about the person and is given back in every later turn.
public enum CoachRemember: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var note: String
        /// A `CoachState.MemoryTopic`.
        public var topic: String
        public init(note: String, topic: String) {
            self.note = note
            self.topic = topic
        }
    }

    public static let id = ActionID("coach.remember")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.coach]
    public static let schema = Schema.object(
        properties: [
            ("note", CoachBook.line(200)), ("topic", .string(values: CoachState.MemoryTopic.allCases.map(\.rawValue))),
        ], required: ["note", "topic"])
    public static let codes: [RefusalCode] = [.shape, .long, .same, .full, .locked]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        let note = CoachBook.tidy(i.note)
        guard !note.isEmpty, let topic = CoachState.MemoryTopic(rawValue: i.topic) else { throw PlanRefusal(code: .shape) }
        if s.memory.contains(where: { CoachBook.same($0.note, note) }) { throw PlanRefusal(code: .same) }
        if s.memory.count >= CoachState.maxMemory { throw PlanRefusal(code: .full) }
        s.memory.append(.new(id: "m\(s.nextMemory)", note: note, topic: topic, atMs: PlanRules.ms(ctx.now)))
        s.nextMemory += 1
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Noted: \(CoachBook.tidy(i.note))"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .same: "Your coach has that noted already."
        case .full: "Your coach's notes are full. Take one away first."
        default: CoachBook.words(code)
        }
    }
}

/// `coach.forget`: takes one of the coach's notes away.
public enum CoachForget: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var noteId: String
        public init(noteId: String) { self.noteId = noteId }
    }

    public static let id = ActionID("coach.forget")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("coach.notes"), .coach]
    public static let schema = Schema.object(
        properties: [("noteId", .string(pattern: "^m[0-9]{1,6}$", refusal: .gone))], required: ["noteId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked]

    static func change(_ i: Input, _ s: inout CoachState) throws(PlanRefusal) {
        guard let at = s.memory.firstIndex(where: { $0.id == i.noteId }) else { throw PlanRefusal(code: .gone) }
        s.memory.remove(at: at)
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let note = try await PlanRules.state(in: journal).memory.first { $0.id == i.noteId }?.note
        return note.map { "Forgot: \($0)" } ?? "Forgot a note"
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .gone ? "That note isn't there any more." : CoachBook.words(code)
    }
}

// MARK: - The week's grade, and praise

/// `coach.commend`: praise for something hard, once a week.
public enum CoachCommend: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var title: String
        public var text: String
        public init(title: String, text: String) {
            self.title = title
            self.text = text
        }
    }

    public static let id = ActionID("coach.commend")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.coach]
    public static let schema = Schema.object(
        properties: [("title", CoachBook.line(60)), ("text", CoachBook.line(400))], required: ["title", "text"])
    public static let codes: [RefusalCode] = [.shape, .long, .alreadyGiven, .locked]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        let title = CoachBook.tidy(i.title)
        guard !title.isEmpty, !CoachBook.tidy(i.text).isEmpty else { throw PlanRefusal(code: .shape) }
        let week = PlanRules.monday(of: ctx.today).text
        if s.commendations.contains(where: { $0.week == week }) { throw PlanRefusal(code: .alreadyGiven) }
        s.commendations.append(.new(week: week, title: title, atMs: PlanRules.ms(ctx.now)))
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Commended: \(CoachBook.tidy(i.title))"
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .alreadyGiven ? "Your coach has already commended you this week." : CoachBook.words(code)
    }
}

/// `coach.weeklyVerdict`: one letter for a week that is over, once.
public enum CoachGradeWeek: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// The week's Monday.
        public var week: String
        /// `Grade` raw value.
        public var grade: String
        public var text: String
        public init(week: String, grade: String, text: String) {
            self.week = week
            self.grade = grade
            self.text = text
        }
    }

    public static let id = ActionID("coach.weeklyVerdict")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.coach]
    public static let schema = Schema.object(
        properties: [
            ("week", .string(pattern: Schema.dayPattern, refusal: .weekStart)),
            ("grade", .string(values: Grade.allCases.map(\.rawValue))), ("text", CoachBook.line(1500)),
        ], required: ["week", "grade", "text"])
    public static let codes: [RefusalCode] = [.shape, .long, .weekStart, .future, .alreadyGiven, .locked]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        guard let grade = Grade(rawValue: i.grade), !CoachBook.tidy(i.text).isEmpty else { throw PlanRefusal(code: .shape) }
        guard let week = DayKey(parsing: i.week), PlanRules.weekdayIndex(week) == 0 else { throw PlanRefusal(code: .weekStart) }
        // Its Sunday is today or gone.
        if week.adding(days: 6) > ctx.today { throw PlanRefusal(code: .future) }
        if s.verdicts.contains(where: { $0.week == week.text }) { throw PlanRefusal(code: .alreadyGiven) }
        s.verdicts.append(.new(week: week.text, grade: grade, atMs: PlanRules.ms(ctx.now)))
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Week of \(DayKey(parsing: i.week).map { Wording.day($0, ctx: ctx) } ?? i.week): \(i.grade)"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .weekStart: "A grade is for a week, from its Monday."
        case .future: "That week isn't over yet."
        case .alreadyGiven: "That week already has its grade."
        default: CoachBook.words(code)
        }
    }
}

// MARK: - What they said they would do

/// `commitment.make`: something countable the person said they would do by a day. The record keeper settles it: kept as
/// soon as it is met, broken the day after if it was not.
public enum CommitmentMake: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var what: String
        public var by: String
        /// A `CoachState.CommitMeasure`.
        public var measure: String
        public var target: Int64
        public init(what: String, by: String, measure: String, target: Int64) {
            self.what = what
            self.by = by
            self.measure = measure
            self.target = target
        }
    }

    /// turn.dart `maxOpenCommitments`, and coach_talk.js `COMMIT_TARGETS`.
    static let mostOpen = 5
    static let targets: [CoachState.CommitMeasure: ClosedRange<Int64>] = [
        .sessions: 1...14, .workouts: 1...14, .minutes: 10...1500, .km: 1...500,
    ]
    static let mostDays = 28

    public static let id = ActionID("commitment.make")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.coach]
    public static let schema = Schema.object(
        properties: [
            ("what", CoachBook.line(200)), ("by", CoachBook.day),
            ("measure", .string(values: CoachState.CommitMeasure.allCases.map(\.rawValue))),
            ("target", .integer(minimum: 1, maximum: 1500, refusal: .amount)),
        ], required: ["what", "by", "measure", "target"])
    public static let codes: [RefusalCode] = [.shape, .long, .amount, .past, .tooFar, .full, .locked]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        let what = CoachBook.tidy(i.what)
        guard !what.isEmpty, let by = DayKey(parsing: i.by), let measure = CoachState.CommitMeasure(rawValue: i.measure) else {
            throw PlanRefusal(code: .shape)
        }
        guard targets[measure]?.contains(i.target) == true else { throw PlanRefusal(code: .amount) }
        if by < ctx.today { throw PlanRefusal(code: .past) }
        if ctx.today.days(to: by) > mostDays { throw PlanRefusal(code: .tooFar) }
        if s.commitments.filter({ $0.status == .open }).count >= mostOpen { throw PlanRefusal(code: .full) }
        s.commitments.append(
            .new(id: "k\(s.nextCommitment)", what: what, madeMs: PlanRules.ms(ctx.now), by: by.text, measure: measure, target: i.target))
        s.nextCommitment += 1
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let what = CoachBook.tidy(i.what)
        // Their own words may end with the day.
        if what.range(of: #"\bby\s+\S+(\s+\S+){0,2}$"#, options: [.regularExpression, .caseInsensitive]) != nil { return "Holding you to: \(what)" }
        return "Holding you to: \(what), by \(DayKey(parsing: i.by).map { Wording.day($0, ctx: ctx) } ?? i.by)"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .amount: "That number is out of range."
        case .past: "That day has gone."
        case .tooFar: "That's more than four weeks away."
        case .full: "Your coach is already holding you to five things."
        default: CoachBook.words(code)
        }
    }
}

/// `commitment.drop`: lets the person off something still open.
public enum CommitmentDrop: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var commitmentId: String
        public init(commitmentId: String) { self.commitmentId = commitmentId }
    }

    public static let id = ActionID("commitment.drop")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.plan"), .coach]
    public static let schema = Schema.object(
        properties: [("commitmentId", .string(pattern: "^k[0-9]{1,6}$", refusal: .gone))], required: ["commitmentId"])
    public static let codes: [RefusalCode] = [.shape, .gone, .closed, .locked]

    static func change(_ i: Input, _ s: inout CoachState) throws(PlanRefusal) {
        guard let at = s.commitments.firstIndex(where: { $0.id == i.commitmentId }) else { throw PlanRefusal(code: .gone) }
        guard s.commitments[at].status == .open else { throw PlanRefusal(code: .closed) }
        s.commitments.remove(at: at)
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let what = try await PlanRules.state(in: journal).commitments.first { $0.id == i.commitmentId }?.what
        return what.map { "Let go of: \($0)" } ?? "Let go of what you said"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .gone: "That isn't something you're being held to any more."
        case .closed: "That one is already settled."
        default: CoachBook.words(code)
        }
    }
}

// MARK: - Check-ins

/// `reminder.coachCheckIn`: the coach asks after the person at a time it picks, with one line of its own on the lock
/// screen. The line names no habit and holds no figure or link.
public enum CoachCheckInSet: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var at: Date
        /// A `CoachState.CheckInTopic`.
        public var topic: String
        public var text: String
        public init(at: Date, topic: String, text: String) {
            self.at = at
            self.topic = topic
            self.text = text
        }
    }

    static let soonest: TimeInterval = 15 * 60
    static let mostDays = 14
    /// From 07:00 to 21:59, as on master.
    static let hours = 7..<22

    public static let id = ActionID("reminder.coachCheckIn")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.coach]
    public static let schema = Schema.object(
        properties: [
            ("at", EntryRules.at), ("topic", .string(values: CoachState.CheckInTopic.allCases.map(\.rawValue))),
            ("text", CoachBook.line(CoachState.maxNotice)),
        ], required: ["at", "topic", "text"])
    public static let codes: [RefusalCode] = [.shape, .long, .past, .tooFar, .hour, .perDay, .noticeWords, .full, .locked]

    /// Why the words may not show on a lock screen, or nil (coach_talk.js `noticeRefusal`).
    static func refusal(_ text: String, habits: [String]) -> RefusalCode? {
        if text.contains(where: { $0.isNewline || $0.isNumber }) { return .noticeWords }
        if text.range(of: #"https?://|www\.|\b[a-z0-9-]+\.(com|co|org|net|io|uk)\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return .noticeWords
        }
        let named = habits.map(CoachBook.tidy).filter { $0.count > 1 }.contains { name in
            text.range(
                of: #"(?<![\p{L}\p{N}])\#(NSRegularExpression.escapedPattern(for: name))(?![\p{L}\p{N}])"#,
                options: [.regularExpression, .caseInsensitive]) != nil
        }
        return named ? .noticeWords : nil
    }

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        let text = CoachBook.tidy(i.text)
        guard !text.isEmpty, let topic = CoachState.CheckInTopic(rawValue: i.topic) else { throw PlanRefusal(code: .shape) }
        if i.at.timeIntervalSince(ctx.now) < soonest { throw PlanRefusal(code: .past) }
        let day = ctx.day(of: i.at)
        if ctx.today.days(to: day) > mostDays { throw PlanRefusal(code: .tooFar) }
        guard hours.contains(ctx.calendar.component(.hour, from: i.at)) else { throw PlanRefusal(code: .hour) }
        let at = PlanRules.ms(i.at), now = PlanRules.ms(ctx.now)
        let waiting = s.checkIns.filter { $0.atMs > now }
        if waiting.contains(where: { $0.atMs != at && ctx.day(of: Date(timeIntervalSince1970: Double($0.atMs) / 1000)) == day }) {
            throw PlanRefusal(code: .perDay)
        }
        if waiting.filter({ $0.atMs != at }).count >= CoachState.maxCheckIns { throw PlanRefusal(code: .full) }
        // One that came due stays until the coach has spoken about it.
        s.checkIns.removeAll { $0.atMs == at }
        s.checkIns.append(.new(atMs: at, topic: topic, text: text))
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if let code = refusal(CoachBook.tidy(i.text), habits: try await journal.habits().map(\.name)) { return [code] }
        return try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Checking in \(Wording.day(ctx.day(of: i.at), ctx: ctx)) at \(MealRules.clock(i.at, ctx: ctx))"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .past: "That time is too soon."
        case .tooFar: "That's more than two weeks away."
        case .hour: "Check-ins come between 7 in the morning and 10 at night."
        case .perDay: "Your coach is already checking in that day."
        case .noticeWords: "Those words can't show on a lock screen."
        case .full: "Your coach has three check-ins waiting already."
        default: CoachBook.words(code)
        }
    }
}

/// `reminder.dropCoachCheckIn`: takes away a check-in that has not come, or one the coach has now spoken about.
public enum CoachCheckInDrop: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// When it was for, in milliseconds since 1970, as `parts.memory` gives it.
        public var at: Int64
        public init(at: Int64) { self.at = at }
    }

    public static let id = ActionID("reminder.dropCoachCheckIn")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("coach.notes"), .coach]
    public static let schema = Schema.object(properties: [("at", .integer(minimum: 0))], required: ["at"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked]

    static func change(_ i: Input, _ s: inout CoachState) throws(PlanRefusal) {
        guard s.checkIns.contains(where: { $0.atMs == i.at }) else { throw PlanRefusal(code: .gone) }
        s.checkIns.removeAll { $0.atMs == i.at }
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let at = Date(timeIntervalSince1970: Double(i.at) / 1000)
        return "No check-in \(Wording.day(ctx.day(of: at), ctx: ctx)) at \(MealRules.clock(at, ctx: ctx))"
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .gone ? "That check-in isn't set any more." : CoachBook.words(code)
    }
}

// MARK: - The coach's own questions

/// `coach.askQuestion`: a question of the coach's own, kept with the setup questions under "From your coach".
public enum CoachAskQuestion: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// `CoachState.IntakeSection` and `CoachState.IntakeKind`.
        public var section: String
        public var kind: String
        public var text: String
        public var choices: [String]?
        public var low: Int64?
        public var high: Int64?
        public var lowWord: String?
        public var highWord: String?
        public var unit: String?
        public init(
            section: String, kind: String, text: String, choices: [String]? = nil, low: Int64? = nil, high: Int64? = nil,
            lowWord: String? = nil, highWord: String? = nil, unit: String? = nil
        ) {
            self.section = section
            self.kind = kind
            self.text = text
            self.choices = choices
            self.low = low
            self.high = high
            self.lowWord = lowWord
            self.highWord = highWord
            self.unit = unit
        }
    }

    /// intake.dart `maxOpenCoachQuestions`.
    static let mostOpen = 10

    public static let id = ActionID("coach.askQuestion")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.coach]
    public static let schema = Schema.object(
        properties: [
            ("section", .string(values: CoachState.IntakeSection.allCases.map(\.rawValue))),
            ("kind", .string(values: CoachState.IntakeKind.allCases.map(\.rawValue))), ("text", CoachBook.line(200)),
            ("choices", .array(items: CoachBook.line(60), maxItems: 8)),
            ("low", .integer(minimum: -100_000, maximum: 100_000)), ("high", .integer(minimum: -100_000, maximum: 100_000)),
            ("lowWord", CoachBook.line(40)), ("highWord", CoachBook.line(40)), ("unit", CoachBook.line(20)),
        ], required: ["section", "kind", "text"])
    public static let codes: [RefusalCode] = [.shape, .long, .same, .full, .locked]

    /// The question as the setup pages hold it, under the next `c<n>`; nil when they could not show it.
    static func question(_ i: Input, id: String) -> CoachState.IntakeQuestion? {
        var o = JSONObject([
            "id": .string(id), "section": .string(i.section), "kind": .string(i.kind), "text": .string(CoachBook.tidy(i.text)),
        ])
        if let choices = i.choices { o["choices"] = .array(choices.map { .string(CoachBook.tidy($0)) }) }
        if let low = i.low { o["low"] = .int(low) }
        if let high = i.high { o["high"] = .int(high) }
        if let word = i.lowWord { o["lowWord"] = .string(word) }
        if let word = i.highWord { o["highWord"] = .string(word) }
        if let unit = i.unit { o["unit"] = .string(unit) }
        return CoachState.IntakeQuestion.asked(.object(o))
    }

    static func intake(in journal: Journal) async throws -> CoachState.Intake {
        let doc = try await journal.appState().flatMap { (try? JSON.decode($0.plaintext))?.object }
        return CoachState.Intake.read(doc?["intake"])
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard question(i, id: "c1") != nil else { return [.shape] }
        let intake = try await intake(in: journal)
        if intake.coachQuestions.contains(where: { CoachBook.same($0.text, i.text) }) { return [.same] }
        let open = intake.coachQuestions.filter { asked in !intake.answers.contains { $0.id == asked.id } }.count
        return open >= mostOpen || intake.coachQuestions.count >= CoachState.Intake.maxCoachQuestions ? [.full] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await AppStateEdit.write(
            { doc in
                var intake = CoachStateEdit.object(doc["intake"])
                let n = max(intake["nextCoachQuestion"]?.int ?? 1, 1)
                guard let asked = question(i, id: "c\(n)") else { return }
                intake["coachQuestions"] = .array((intake["coachQuestions"]?.array ?? []) + [.object(asked.stored)])
                intake["nextCoachQuestion"] = .int(n + 1)
                doc["intake"] = .object(intake)
            }, action: id, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: [], refs: [RecordRef(.appState, ctx.person)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Asked: \(CoachBook.tidy(i.text))"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .same: "Your coach has already asked that."
        case .full: "Your coach has ten questions waiting already."
        default: CoachBook.words(code)
        }
    }
}

// MARK: - Something to buy

/// `coach.suggestPurchase`: something the person's own record says would help, with a page to buy it from. The server lets
/// through only a page its search found in the same turn.
public enum CoachSuggestPurchase: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var item: String
        public var why: String
        /// What in the person's record asks for it.
        public var basis: String
        public var costLow: Int64
        public var costHigh: Int64
        /// ISO 4217.
        public var currency: String
        public var url: String?
        public var price: Double?
        public init(
            item: String, why: String, basis: String, costLow: Int64, costHigh: Int64, currency: String, url: String? = nil,
            price: Double? = nil
        ) {
            self.item = item
            self.why = why
            self.basis = basis
            self.costLow = costLow
            self.costHigh = costHigh
            self.currency = currency
            self.url = url
            self.price = price
        }
    }

    /// apply.dart `purchasesPerWeek`.
    static let perWeek = 2

    public static let id = ActionID("coach.suggestPurchase")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.coach]
    public static let schema = Schema.object(
        properties: [
            ("item", CoachBook.line(80)), ("why", CoachBook.line(400)), ("basis", CoachBook.line(200)),
            ("costLow", .integer(minimum: 0, maximum: 100_000, refusal: .cost)),
            ("costHigh", .integer(minimum: 0, maximum: 100_000, refusal: .cost)),
            ("currency", .string(pattern: "^[A-Z]{3}$", refusal: .cost)),
            ("url", .string(maxUTF16: 500, pattern: "^https://[^ /]+\\.[^ ]*$")), ("price", .number(maximum: 100_000, refusal: .cost)),
        ], required: ["item", "why", "basis", "costLow", "costHigh", "currency"])
    public static let codes: [RefusalCode] = [.shape, .long, .cost, .already, .full, .locked]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        guard i.costLow <= i.costHigh else { throw PlanRefusal(code: .cost) }
        let item = CoachBook.tidy(i.item)
        let monday = PlanRules.monday(of: ctx.today)
        let thisWeek = s.purchases.filter { ctx.day(of: Date(timeIntervalSince1970: Double($0.atMs) / 1000)) >= monday }
        if s.purchases.contains(where: { $0.status == .open && CoachBook.same($0.suggestion.item, item) }) {
            throw PlanRefusal(code: .already)
        }
        if thisWeek.count >= perWeek { throw PlanRefusal(code: .full) }
        s.purchases.append(
            .new(
                id: "p\(s.nextPurchase)",
                suggestion: .new(
                    item: item, why: CoachBook.tidy(i.why), basis: CoachBook.tidy(i.basis), costLow: i.costLow, costHigh: i.costHigh,
                    currency: i.currency, url: i.url, price: i.price),
                atMs: PlanRules.ms(ctx.now)))
        s.nextPurchase += 1
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Suggested: \(CoachBook.tidy(i.item))"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .cost: "That price doesn't read."
        case .already: "Your coach has already suggested that."
        case .full: "Your coach has suggested two things this week already."
        default: CoachBook.words(code)
        }
    }
}

/// `purchase.mark`: whether the person bought what the coach suggested.
public enum PurchaseMark: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var purchaseId: String
        public var bought: Bool
        public init(purchaseId: String, bought: Bool) {
            self.purchaseId = purchaseId
            self.bought = bought
        }
    }

    public static let id = ActionID("purchase.mark")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("coach.notes"), .coach]
    public static let schema = Schema.object(
        properties: [("purchaseId", .string(pattern: "^p[0-9]{1,6}$", refusal: .gone)), ("bought", .boolean)],
        required: ["purchaseId", "bought"])
    public static let codes: [RefusalCode] = [.shape, .gone, .same, .locked]

    static func change(_ i: Input, _ s: inout CoachState) throws(PlanRefusal) {
        guard let at = s.purchases.firstIndex(where: { $0.id == i.purchaseId }) else { throw PlanRefusal(code: .gone) }
        let next: CoachState.PurchaseStatus = i.bought ? .bought : .declined
        if s.purchases[at].status == next { throw PlanRefusal(code: .same) }
        s.purchases[at].status = next
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let item = try await PlanRules.state(in: journal).purchases.first { $0.id == i.purchaseId }?.suggestion.item ?? "it"
        return i.bought ? "Bought: \(item)" : "Not buying: \(item)"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .gone: "That suggestion isn't there any more."
        case .same: "That's already what it says."
        default: CoachBook.words(code)
        }
    }
}

// MARK: - The ledger

/// `owed.writeOff`: an owed session the person no longer has to make up.
public enum OwedWriteOff: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// The session's ref, `2026-12-10/1`.
        public var owed: String
        public var why: String
        public init(owed: String, why: String) {
            self.owed = owed
            self.why = why
        }
    }

    public static let id = ActionID("owed.writeOff")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.progress"), .coach]
    public static let schema = Schema.object(
        properties: [("owed", PlanRules.ref), ("why", CoachBook.why)], required: ["owed", "why"])
    public static let codes: [RefusalCode] = [.shape, .long, .noSession, .notOwed, .locked]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        let (ref, _) = try PlanRules.parse(i.owed)
        guard let at = s.ledger.firstIndex(where: { $0.ref == ref }) else { throw PlanRefusal(code: .noSession) }
        let entry = s.ledger[at]
        if entry.skip == .excused || entry.writtenOffAtMs != nil || ctx.loggedRefs().contains("\(ref)") {
            throw PlanRefusal(code: .notOwed)
        }
        s.ledger[at].writtenOffAtMs = PlanRules.ms(ctx.now)
        s.ledger[at].writeOffWhy = CoachBook.tidy(i.why)
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let entry = try await PlanRules.state(in: journal).ledger.first { "\($0.ref)" == i.owed }
        let day = entry.flatMap { DayKey(parsing: $0.ref.day) }.map { " from \(Wording.day($0, ctx: ctx))" } ?? ""
        return "Let go: \(entry?.snapshot?.spec.title ?? "a session")\(day)"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .noSession: "That session isn't in your record."
        case .notOwed: "You don't owe that session."
        default: CoachBook.words(code)
        }
    }
}

/// `workout.credit`: a workout outside the plan counted as one of its sessions, or on top.
public enum WorkoutCount: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var workoutId: String
        /// The session it counts as; nil: on top of the plan.
        public var session: String?
        public var why: String
        public init(workoutId: String, session: String? = nil, why: String) {
            self.workoutId = workoutId
            self.session = session
            self.why = why
        }
    }

    static let mostDaysApart = 6

    public static let id = ActionID("workout.credit")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.progress"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("workoutId", .string(pattern: "^w[0-9]{1,6}$", refusal: .gone)), ("session", PlanRules.ref), ("why", CoachBook.why),
        ], required: ["workoutId", "why"])
    public static let codes: [RefusalCode] = [.shape, .long, .gone, .already, .tooFar, .noSession, .notOwed, .logged, .locked]

    static func change(_ i: Input, _ s: inout CoachState, ctx: ActionContext) throws(PlanRefusal) {
        guard let at = s.workouts.firstIndex(where: { $0.id == i.workoutId }) else { throw PlanRefusal(code: .gone) }
        if s.workouts[at].credit != nil { throw PlanRefusal(code: .already) }
        guard let session = i.session else {
            s.workouts[at].credit = .bonus
            return
        }
        let (ref, day) = try PlanRules.parse(session)
        let done = ctx.day(of: Date(timeIntervalSince1970: Double(s.workouts[at].startMs) / 1000))
        if abs(day.days(to: done)) > mostDaysApart { throw PlanRefusal(code: .tooFar) }
        if s.workouts.contains(where: { $0.creditRef == ref }) { throw PlanRefusal(code: .already) }
        if ctx.loggedRefs().contains("\(ref)") { throw PlanRefusal(code: .logged) }
        let entry = s.ledger.first { $0.ref == ref }
        if entry == nil {
            var planned = s
            guard day == ctx.today, (try? PlanRules.planned(&planned, ref, day, ctx: ctx)) != nil else { throw PlanRefusal(code: .noSession) }
        }
        if let entry, entry.skip == .excused || entry.writtenOffAtMs != nil { throw PlanRefusal(code: .notOwed) }
        s.workouts[at].credit = .counts
        s.workouts[at].creditRef = ref
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await CoachBook.refusals(in: journal) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachBook.run(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s, ctx: ctx) }
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let state = try await PlanRules.state(in: journal)
        let what = state.workouts.first { $0.id == i.workoutId }.map { "\($0.minutes) min \($0.activity)" } ?? "a workout"
        guard let ref = i.session.flatMap({ SessionRef.parse(.string($0)) }), let day = DayKey(parsing: ref.day) else {
            return "Counted on top of your plan: \(what)"
        }
        let title = state.ledger.first { $0.ref == ref }?.snapshot?.spec.title ?? "the session"
        return "Counted: \(what), for \(title), \(Wording.day(day, ctx: ctx))"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .gone: "That workout isn't in your record."
        case .already: "That's already counted."
        case .tooFar: "Those are more than six days apart."
        case .noSession: "That session isn't in your record."
        case .notOwed: "You don't owe that session."
        case .logged: "You've already done that session."
        default: CoachBook.words(code)
        }
    }
}
