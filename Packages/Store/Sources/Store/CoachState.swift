import Foundation

// `coachState/{uid}`, ported from lib/train/coach/coach_state.dart, intake.dart, rewards.dart, album.dart, block.dart
// and store.dart's `encodeState` and `decodeState`. File envelope under the journal key.
//
// Record types whose Dart readers live in code not yet ported (a session's spec, a purchase's suggestion, a saved
// food, a usual, the block, an undo's meals and entries) are carried as stored once the fields Dart refuses them
// without are present. A state holding any of them is read-only in this build (`carried`): writing it back could
// keep what Dart drops, or reorder what Dart normalises.

public struct CoachState: Equatable, Sendable {
    /// The content version this build writes; a state with a higher one is shown but never written.
    public static let version: Int64 = 6
    /// `maxStateBytes`: the state's JSON past this is refused (`state_full`).
    public static let maxBytes = 240 * 1024

    static let maxAuthoredWeeks = 3, maxMemory = 80, maxLedger = 2000, maxMedals = 500, maxVerdicts = 520
    static let maxCommendations = 520, maxMeals = 60, maxPurchases = 30, maxCheckIns = 3, maxMoves = 60
    static let maxWorkouts = 120, maxCommitments = 20, maxUndos = 24, maxRetestResults = 200, maxFoods = 200
    static let maxAlbum = 300, maxNotice = 120, standingLevels = 8

    public var v: Int64 = CoachState.version
    public var rev: Int64 = 0
    public var runsPlan = false
    public var seesHabits = false
    public var habitsWords: Int64 = 0
    public var seesCalendar = false
    public var seesMood = false
    public var moodWords: Int64 = 0
    public var weeks: [AuthoredWeek] = []
    public var memory: [MemoryNote] = []
    public var nextMemory: Int64 = 1
    public var intake = Intake()
    public var ledger: [LedgerEntry] = []
    public var closedThrough: String?
    public var medals: [MedalAward] = []
    public var verdicts: [VerdictRecord] = []
    public var commendations: [CommendationRecord] = []
    public var longestStreak: Int64 = 0
    public var bestLevel: Int64 = 0
    public var meals: [MealRecord] = []
    public var purchases: [JSONObject] = []
    public var nextPurchase: Int64 = 1
    public var checkIns: [PendingCheckIn] = []
    public var moves: [MoveRecord] = []
    public var lastContactAtMs: Int64?
    public var takenOverAtMs: Int64?
    public var quietNotice: String?
    public var undos: [JSONObject] = []
    public var nextUndo: Int64 = 1
    public var workouts: [WorkoutRecord] = []
    public var nextWorkout: Int64 = 1
    public var commitments: [Commitment] = []
    public var nextCommitment: Int64 = 1
    public var block: JSONObject?
    public var retestResults: [RetestResult] = []
    public var nextRetest: Int64 = 1
    public var foods: [JSONObject] = []
    public var album: [AlbumPhoto] = []
    public var nextPhoto: Int64 = 1
    public var usuals = JSONObject()
    /// In the order read; written sorted.
    public var unshared: [String] = []

    public init() {}

    /// Dart's `writable`: this build may write back what it read.
    public var writable: Bool { v <= Self.version }

    /// Top-level keys holding records this build carries without reading them as Dart does.
    public var carried: [String] {
        var out = [String]()
        if weeks.contains(where: { !$0.sessions.isEmpty }) { out.append("weeks") }
        if ledger.contains(where: { $0.snapshot != nil }) { out.append("ledger") }
        if !purchases.isEmpty { out.append("purchases") }
        if !undos.isEmpty { out.append("undos") }
        if block != nil { out.append("block") }
        if !foods.isEmpty { out.append("foods") }
        if !usuals.isEmpty { out.append("usuals") }
        return out
    }

    public enum Refusal: String, Error, Sendable {
        /// Written by a later build.
        case readOnly = "read_only"
        /// The JSON is past `maxBytes`.
        case stateFull = "state_full"
        /// Holds records this build carries but does not yet read (`carried`).
        case unported
    }

    // MARK: Bytes

    /// `decodeState`: never throws; bytes that are not UTF-8 or not JSON read as a blank state. Dart's UTF-8
    /// decoder discards a leading byte order mark.
    public static func decode(_ bytes: Data) -> CoachState {
        let bytes = bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(bytes.dropFirst(3)) : bytes
        guard String(validating: bytes, as: UTF8.self) != nil, let value = try? JSON.decode(bytes) else {
            return CoachState()
        }
        return read(value)
    }

    /// `encodeState`.
    public func encode() throws(Refusal) -> Data {
        let bytes = JSON.encode(json)
        guard bytes.count <= Self.maxBytes else { throw .stateFull }
        return bytes
    }

    /// What `FirestoreCoachStore.update` writes over `stored`: `change` applied, `rev` raised by one and `v` set to
    /// this build's; refused when this build may not write it.
    public static func rewrite(_ stored: Data, _ change: (inout CoachState) -> Void = { _ in }) throws(Refusal) -> Data {
        var state = decode(stored)
        guard state.writable else { throw .readOnly }
        guard state.carried.isEmpty else { throw .unported }
        let rev = state.rev
        change(&state)
        state.rev = rev + 1
        state.v = version
        return try state.encode()
    }

    // MARK: Reading

    /// `CoachState.fromJson`: never fails; whatever will not read reads as empty.
    public static func read(_ value: JSONValue) -> CoachState {
        let m = CoachRead.map(value)
        var s = CoachState()
        s.v = CoachRead.int(m["v"], 1, 1 << 20) ?? version
        s.rev = CoachRead.int(m["rev"], 0, 1 << 40) ?? 0
        s.runsPlan = m["runsPlan"] == .bool(true)
        s.seesHabits = m["seesHabits"] == .bool(true)
        s.habitsWords = CoachRead.int(m["habitsWords"], 0, 1000) ?? 0
        s.seesCalendar = m["seesCalendar"] == .bool(true)
        s.seesMood = m["seesMood"] == .bool(true)
        s.moodWords = CoachRead.int(m["moodWords"], 0, 1000) ?? 0
        s.weeks = CoachRead.listOf(m["weeks"], max: maxAuthoredWeeks, AuthoredWeek.read)
        s.memory = CoachRead.listOf(m["memory"], max: maxMemory, MemoryNote.read)
        s.nextMemory = CoachRead.int(m["nextMemory"], 1, 999_999) ?? 1
        s.intake = Intake.read(m["intake"])
        s.ledger = CoachRead.listOf(m["ledger"], max: maxLedger, LedgerEntry.read)
        s.closedThrough = CoachRead.day(m["closedThrough"])
        s.medals = CoachRead.listOf(m["medals"], max: maxMedals, MedalAward.read)
        s.verdicts = CoachRead.listOf(m["verdicts"], max: maxVerdicts, VerdictRecord.read)
        s.commendations = CoachRead.listOf(m["commendations"], max: maxCommendations, CommendationRecord.read)
        s.longestStreak = CoachRead.int(m["longestStreak"], 0, 10000) ?? 0
        s.bestLevel = CoachRead.int(m["bestLevel"], 0, Int64(standingLevels - 1)) ?? 0
        s.meals = CoachRead.listOf(m["meals"], max: maxMeals, MealRecord.read)
        s.purchases = CoachRead.listOf(m["purchases"], max: maxPurchases, Carried.purchase)
        s.nextPurchase = CoachRead.int(m["nextPurchase"], 1, 999_999) ?? 1
        s.checkIns = CoachRead.listOf(m["checkIns"], max: maxCheckIns, PendingCheckIn.read)
        s.moves = CoachRead.listOf(m["moves"], max: maxMoves, MoveRecord.read)
        s.lastContactAtMs = CoachRead.instant(m["lastContactAt"])
        s.takenOverAtMs = CoachRead.instant(m["takenOverAt"])
        s.quietNotice = CoachRead.text(m["quietNotice"], maxNotice)
        s.undos = CoachRead.listOf(m["undos"], max: maxUndos, Carried.undo)
        s.nextUndo = CoachRead.int(m["nextUndo"], 1, 999_999) ?? 1
        s.workouts = CoachRead.listOf(m["workouts"], max: maxWorkouts, WorkoutRecord.read)
        s.nextWorkout = CoachRead.int(m["nextWorkout"], 1, 999_999) ?? 1
        s.commitments = CoachRead.listOf(m["commitments"], max: maxCommitments, Commitment.read)
        s.nextCommitment = CoachRead.int(m["nextCommitment"], 1, 999_999) ?? 1
        s.block = Carried.block(m["block"] ?? .null)
        s.retestResults = CoachRead.listOf(m["retestResults"], max: maxRetestResults, RetestResult.read)
        s.nextRetest = CoachRead.int(m["nextRetest"], 1, 999_999) ?? 1
        s.foods = CoachRead.listOf(m["foods"], max: maxFoods, Carried.food)
        s.album = CoachRead.listOf(m["album"], max: maxAlbum, AlbumPhoto.read)
        s.nextPhoto = CoachRead.int(m["nextPhoto"], 1, 999_999) ?? 1
        for (k, v) in CoachRead.map(m["usuals"]) {
            if let u = Carried.usual(v) { s.usuals[k] = .object(u) }
        }
        var seen = Set<String>()
        for id in CoachRead.listOf(m["unshared"], { CoachRead.text($0, 128) }) where seen.insert(id).inserted {
            s.unshared.append(id)
        }
        return s
    }

    /// The Flutter `toJson`'s keys, conditions and order.
    public var json: JSONObject {
        var o = JSONObject()
        o["v"] = .int(v)
        o["rev"] = .int(rev)
        o["runsPlan"] = .bool(runsPlan)
        o["seesHabits"] = .bool(seesHabits)
        if habitsWords > 0 { o["habitsWords"] = .int(habitsWords) }
        if seesCalendar { o["seesCalendar"] = .bool(true) }
        if seesMood { o["seesMood"] = .bool(true) }
        if moodWords > 0 { o["moodWords"] = .int(moodWords) }
        o["weeks"] = .array(weeks.map { .object($0.json) })
        o["memory"] = .array(memory.map { .object($0.json) })
        o["nextMemory"] = .int(nextMemory)
        o["intake"] = .object(intake.json)
        o["ledger"] = .array(ledger.map { .object($0.json) })
        if let closedThrough { o["closedThrough"] = .string(closedThrough) }
        o["medals"] = .array(medals.map { .object($0.json) })
        o["verdicts"] = .array(verdicts.map { .object($0.json) })
        o["commendations"] = .array(commendations.map { .object($0.json) })
        o["longestStreak"] = .int(longestStreak)
        o["bestLevel"] = .int(bestLevel)
        o["meals"] = .array(meals.map { .object($0.json) })
        o["purchases"] = .array(purchases.map(JSONValue.object))
        o["nextPurchase"] = .int(nextPurchase)
        o["checkIns"] = .array(checkIns.map { .object($0.json) })
        o["moves"] = .array(moves.map { .object($0.json) })
        if let lastContactAtMs { o["lastContactAt"] = .int(lastContactAtMs) }
        if let takenOverAtMs { o["takenOverAt"] = .int(takenOverAtMs) }
        if let quietNotice { o["quietNotice"] = .string(quietNotice) }
        if !undos.isEmpty { o["undos"] = .array(undos.map(JSONValue.object)) }
        o["nextUndo"] = .int(nextUndo)
        o["workouts"] = .array(workouts.map { .object($0.json) })
        o["nextWorkout"] = .int(nextWorkout)
        o["commitments"] = .array(commitments.map { .object($0.json) })
        o["nextCommitment"] = .int(nextCommitment)
        if let block { o["block"] = .object(block) }
        if !retestResults.isEmpty { o["retestResults"] = .array(retestResults.map { .object($0.json) }) }
        if nextRetest > 1 { o["nextRetest"] = .int(nextRetest) }
        if !foods.isEmpty { o["foods"] = .array(foods.map(JSONValue.object)) }
        if !album.isEmpty { o["album"] = .array(album.map { .object($0.json) }) }
        if nextPhoto > 1 { o["nextPhoto"] = .int(nextPhoto) }
        if !usuals.isEmpty { o["usuals"] = .object(usuals) }
        if !unshared.isEmpty { o["unshared"] = .array(unshared.sorted(by: dartLess).map(JSONValue.string)) }
        return o
    }
}

/// Dart's `String.compareTo`: by UTF-16 code units.
func dartLess(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }

/// A Dart `RegExp` without the unicode flag, whole-string: its `\d` is ASCII, so patterns here spell `[0-9]`.
private func matches(_ v: JSONValue?, _ pattern: Regex<Substring>) -> String? {
    guard let s = v?.string, s.wholeMatch(of: pattern.matchingSemantics(.unicodeScalar)) != nil else { return nil }
    return s
}

// MARK: - Records

extension CoachState {
    /// `SessionRef`: "2026-12-10/1", the day and an ordinal of one or two digits.
    public struct SessionRef: Hashable, Sendable, CustomStringConvertible {
        public var day: String
        public var ordinal: Int

        static func parse(_ v: JSONValue?) -> SessionRef? {
            guard let s = v?.string, let m = s.wholeMatch(of: /([0-9]{4}-[0-9]{2}-[0-9]{2})\/([0-9]{1,2})/.matchingSemantics(.unicodeScalar)),
                let day = CoachRead.day(.string(String(m.1)))
            else { return nil }
            return SessionRef(day: day, ordinal: Int(m.2)!)
        }

        public var description: String { "\(day)/\(ordinal)" }
    }

    public struct PlannedSession: Equatable, Sendable {
        public var ref: SessionRef
        /// A `SessionSnapshot`, carried.
        public var snapshot: JSONObject

        static func read(_ v: JSONValue) -> PlannedSession? {
            let m = CoachRead.map(v)
            guard let ref = SessionRef.parse(m["ref"]), let s = Carried.snapshot(m["snapshot"] ?? .null) else { return nil }
            return PlannedSession(ref: ref, snapshot: s)
        }

        var json: JSONObject { JSONObject(["ref": .string("\(ref)"), "snapshot": .object(snapshot)]) }
    }

    public struct AuthoredWeek: Equatable, Sendable {
        public var weekStart: String
        public var sessions: [PlannedSession]
        public var setAtMs: Int64
        public var why: String?

        static func read(_ v: JSONValue) -> AuthoredWeek? {
            let m = CoachRead.map(v)
            guard let start = CoachRead.day(m["weekStart"]), let setAt = CoachRead.instant(m["setAt"]) else { return nil }
            return AuthoredWeek(
                weekStart: start, sessions: CoachRead.listOf(m["sessions"], max: 14, PlannedSession.read), setAtMs: setAt,
                why: CoachRead.text(m["why"], 400))
        }

        var json: JSONObject {
            var o = JSONObject()
            o["weekStart"] = .string(weekStart)
            o["sessions"] = .array(sessions.map { .object($0.json) })
            o["setAt"] = .int(setAtMs)
            if let why { o["why"] = .string(why) }
            return o
        }
    }

    public enum MemoryTopic: String, Sendable {
        case health, injury, body, food, schedule, preference, life, goal, other
    }

    public struct MemoryNote: Equatable, Sendable {
        public var id: String
        public var note: String
        public var topic: MemoryTopic
        public var atMs: Int64

        static func read(_ v: JSONValue) -> MemoryNote? {
            let m = CoachRead.map(v)
            guard let id = matches(m["id"], /m[0-9]{1,6}/), let note = CoachRead.text(m["note"], 200),
                let topic: MemoryTopic = CoachRead.named(m["topic"]), let at = CoachRead.instant(m["at"])
            else { return nil }
            return MemoryNote(id: id, note: note, topic: topic, atMs: at)
        }

        var json: JSONObject {
            JSONObject(["id": .string(id), "note": .string(note), "topic": .string(topic.rawValue), "at": .int(atMs)])
        }
    }

    /// A meal an older build logged; nothing writes these now.
    public struct MealRecord: Equatable, Sendable {
        public var day: String
        public var time: String?
        public var text: String
        public var proteinG: Int64?
        public var kcal: Int64?
        public var atMs: Int64

        static func read(_ v: JSONValue) -> MealRecord? {
            let m = CoachRead.map(v)
            guard let day = CoachRead.day(m["day"]), let text = CoachRead.text(m["text"], 300),
                let at = CoachRead.instant(m["at"])
            else { return nil }
            return MealRecord(
                day: day, time: matches(m["time"], /(?:[01][0-9]|2[0-3]):[0-5][0-9]/), text: text,
                proteinG: CoachRead.int(m["proteinG"], 0, 400), kcal: CoachRead.int(m["kcal"], 0, 8000), atMs: at)
        }

        var json: JSONObject {
            var o = JSONObject()
            o["day"] = .string(day)
            if let time { o["time"] = .string(time) }
            o["text"] = .string(text)
            if let proteinG { o["proteinG"] = .int(proteinG) }
            if let kcal { o["kcal"] = .int(kcal) }
            o["at"] = .int(atMs)
            return o
        }
    }

    public enum CheckInTopic: String, Sendable { case session, week, food, general }

    public struct PendingCheckIn: Equatable, Sendable {
        public var atMs: Int64
        public var topic: CheckInTopic
        public var text: String?

        static func read(_ v: JSONValue) -> PendingCheckIn? {
            let m = CoachRead.map(v)
            guard let at = CoachRead.instant(m["at"]), let topic: CheckInTopic = CoachRead.named(m["topic"]) else {
                return nil
            }
            return PendingCheckIn(atMs: at, topic: topic, text: CoachRead.text(m["text"], CoachState.maxNotice))
        }

        var json: JSONObject {
            var o = JSONObject(["at": .int(atMs), "topic": .string(topic.rawValue)])
            if let text { o["text"] = .string(text) }
            return o
        }
    }

    public struct MoveRecord: Equatable, Sendable {
        public var from: SessionRef
        public var to: SessionRef
        public var atMs: Int64

        static func read(_ v: JSONValue) -> MoveRecord? {
            let m = CoachRead.map(v)
            guard let from = SessionRef.parse(m["from"]), let to = SessionRef.parse(m["to"]),
                let at = CoachRead.instant(m["at"])
            else { return nil }
            return MoveRecord(from: from, to: to, atMs: at)
        }

        var json: JSONObject { JSONObject(["from": .string("\(from)"), "to": .string("\(to)"), "at": .int(atMs)]) }
    }

    public enum WorkoutCredit: String, Sendable { case counts, bonus }

    /// A workout Health recorded, outside the plan.
    public struct WorkoutRecord: Equatable, Sendable {
        public var id: String
        public var startMs: Int64
        public var minutes: Int64
        public var activity: String
        public var km: Double?
        public var avgHr: Int64?
        public var credit: WorkoutCredit?
        public var creditRef: SessionRef?

        static func read(_ v: JSONValue) -> WorkoutRecord? {
            let m = CoachRead.map(v)
            guard let id = matches(m["id"], /w[0-9]{1,6}/), let start = CoachRead.instant(m["start"]),
                let minutes = CoachRead.int(m["minutes"], 1, 1440), let activity = CoachRead.text(m["activity"], 30)
            else { return nil }
            let km = m["km"]?.number.flatMap { $0.isFinite && $0 >= 0 && $0 <= 1000 ? $0 : nil }
            return WorkoutRecord(
                id: id, startMs: start, minutes: minutes, activity: activity, km: km,
                avgHr: CoachRead.int(m["avgHr"], 30, 250), credit: CoachRead.named(m["credit"]),
                creditRef: SessionRef.parse(m["creditRef"]))
        }

        var json: JSONObject {
            var o = JSONObject()
            o["id"] = .string(id)
            o["start"] = .int(startMs)
            o["minutes"] = .int(minutes)
            o["activity"] = .string(activity)
            // `(k * 100).round() / 100`: half away from zero, then a double.
            if let km { o["km"] = .double((km * 100).rounded() / 100) }
            if let avgHr { o["avgHr"] = .int(avgHr) }
            if let credit { o["credit"] = .string(credit.rawValue) }
            if let creditRef { o["creditRef"] = .string("\(creditRef)") }
            return o
        }
    }

    public enum CommitMeasure: String, Sendable { case sessions, workouts, minutes, km }
    public enum CommitStatus: String, Sendable { case open, kept, broken }

    public struct Commitment: Equatable, Sendable {
        public var id: String
        public var what: String
        public var madeMs: Int64
        public var by: String
        public var measure: CommitMeasure
        public var target: Int64
        public var status: CommitStatus
        public var have: Int64?
        public var settledOn: String?

        static func read(_ v: JSONValue) -> Commitment? {
            let m = CoachRead.map(v)
            guard let id = matches(m["id"], /k[0-9]{1,6}/), let what = CoachRead.text(m["what"], 200),
                let made = CoachRead.instant(m["made"]), let by = CoachRead.day(m["by"]),
                let measure: CommitMeasure = CoachRead.named(m["measure"]),
                let target = CoachRead.int(m["target"], 1, 100_000)
            else { return nil }
            return Commitment(
                id: id, what: what, madeMs: made, by: by, measure: measure, target: target,
                status: CoachRead.named(m["status"]) ?? .open, have: CoachRead.int(m["have"], 0, 1_000_000),
                settledOn: CoachRead.day(m["settledOn"]))
        }

        var json: JSONObject {
            var o = JSONObject()
            o["id"] = .string(id)
            o["what"] = .string(what)
            o["made"] = .int(madeMs)
            o["by"] = .string(by)
            o["measure"] = .string(measure.rawValue)
            o["target"] = .int(target)
            o["status"] = .string(status.rawValue)
            if let have { o["have"] = .int(have) }
            if let settledOn { o["settledOn"] = .string(settledOn) }
            return o
        }
    }

    public enum SkipKind: String, Sendable { case owed, excused }
    public enum MissCost: String, Sendable { case full, light, none }

    /// One scheduled session, frozen when its day closed or it was skipped.
    public struct LedgerEntry: Equatable, Sendable {
        public var ref: SessionRef
        /// A `SessionSnapshot`, carried.
        public var snapshot: JSONObject?
        public var closedAtMs: Int64
        public var skip: SkipKind?
        public var skipWhy: String?
        public var writtenOffAtMs: Int64?
        public var writeOffWhy: String?
        public var miss: MissCost

        static func read(_ v: JSONValue) -> LedgerEntry? {
            let m = CoachRead.map(v)
            guard let ref = SessionRef.parse(m["ref"]), let closedAt = CoachRead.instant(m["closedAt"]) else { return nil }
            let off = CoachRead.instant(m["writtenOffAt"])
            return LedgerEntry(
                ref: ref, snapshot: Carried.snapshot(m["snapshot"] ?? .null), closedAtMs: closedAt,
                skip: CoachRead.named(m["skip"]), skipWhy: CoachRead.text(m["skipWhy"], 200), writtenOffAtMs: off,
                writeOffWhy: off == nil ? nil : CoachRead.text(m["writeOffWhy"], 200),
                miss: CoachRead.named(m["miss"]) ?? .full)
        }

        var json: JSONObject {
            var o = JSONObject()
            o["ref"] = .string("\(ref)")
            if let snapshot { o["snapshot"] = .object(snapshot) }
            o["closedAt"] = .int(closedAtMs)
            if let skip { o["skip"] = .string(skip.rawValue) }
            if let skipWhy { o["skipWhy"] = .string(skipWhy) }
            if let writtenOffAtMs { o["writtenOffAt"] = .int(writtenOffAtMs) }
            if let writeOffWhy { o["writeOffWhy"] = .string(writeOffWhy) }
            if miss != .full { o["miss"] = .string(miss.rawValue) }
            return o
        }
    }

    public struct MedalAward: Equatable, Sendable {
        public var id: String
        public var atMs: Int64
        public var detail: String?

        static func read(_ v: JSONValue) -> MedalAward? {
            let m = CoachRead.map(v)
            guard let id = m["id"]?.string, Medals.known(id), let at = CoachRead.instant(m["at"]) else { return nil }
            return MedalAward(id: id, atMs: at, detail: CoachRead.text(m["detail"], 80))
        }

        var json: JSONObject {
            var o = JSONObject(["id": .string(id), "at": .int(atMs)])
            if let detail { o["detail"] = .string(detail) }
            return o
        }
    }

    /// `id is String && id.length <= 64`, untrimmed.
    static func messageId(_ v: JSONValue?) -> String? {
        guard let s = v?.string, DartText.length(s) <= 64 else { return nil }
        return s
    }

    public struct VerdictRecord: Equatable, Sendable {
        public var week: String
        public var grade: Grade
        public var atMs: Int64
        public var messageId: String?

        static func read(_ v: JSONValue) -> VerdictRecord? {
            let m = CoachRead.map(v)
            guard let week = CoachRead.day(m["week"]), let grade: Grade = CoachRead.named(m["grade"]),
                let at = CoachRead.instant(m["at"])
            else { return nil }
            return VerdictRecord(week: week, grade: grade, atMs: at, messageId: CoachState.messageId(m["messageId"]))
        }

        var json: JSONObject {
            var o = JSONObject(["week": .string(week), "grade": .string(grade.rawValue), "at": .int(atMs)])
            if let messageId { o["messageId"] = .string(messageId) }
            return o
        }
    }

    public struct CommendationRecord: Equatable, Sendable {
        public var week: String
        public var title: String
        public var atMs: Int64
        public var messageId: String?

        static func read(_ v: JSONValue) -> CommendationRecord? {
            let m = CoachRead.map(v)
            guard let week = CoachRead.day(m["week"]), let title = CoachRead.text(m["title"], 60),
                let at = CoachRead.instant(m["at"])
            else { return nil }
            return CommendationRecord(week: week, title: title, atMs: at, messageId: CoachState.messageId(m["messageId"]))
        }

        var json: JSONObject {
            var o = JSONObject(["week": .string(week), "title": .string(title), "at": .int(atMs)])
            if let messageId { o["messageId"] = .string(messageId) }
            return o
        }
    }

    public enum RetestMeasure: String, Sendable { case minutes, reps, kg, km }

    public struct RetestResult: Equatable, Sendable {
        public var retest: String
        public var title: String
        public var measure: RetestMeasure
        public var day: String
        public var value: Double
        public var atMs: Int64

        static func read(_ v: JSONValue) -> RetestResult? {
            let m = CoachRead.map(v)
            guard let id = matches(m["retest"], /t[0-9]{1,6}/), let title = CoachRead.text(m["title"], 40),
                let measure: RetestMeasure = CoachRead.named(m["measure"]), let day = CoachRead.day(m["day"]),
                let value = m["value"]?.number, value.isFinite, let at = CoachRead.instant(m["at"])
            else { return nil }
            return RetestResult(retest: id, title: title, measure: measure, day: day, value: value, atMs: at)
        }

        var json: JSONObject {
            var o = JSONObject()
            o["retest"] = .string(retest)
            o["title"] = .string(title)
            o["measure"] = .string(measure.rawValue)
            o["day"] = .string(day)
            o["value"] = .double(value)
            o["at"] = .int(atMs)
            return o
        }
    }

    public enum PhotoKind: String, Sendable { case label, meal, kit, body, other }

    public struct AlbumPhoto: Equatable, Sendable {
        public var id: String
        public var doc: String
        public var atMs: Int64
        public var kind: PhotoKind?
        public var note: String?

        static func read(_ v: JSONValue) -> AlbumPhoto? {
            let m = CoachRead.map(v)
            guard let id = matches(m["id"], /f[0-9]{1,6}/), let doc = CoachRead.text(m["doc"], 128),
                let at = CoachRead.instant(m["at"])
            else { return nil }
            return AlbumPhoto(id: id, doc: doc, atMs: at, kind: CoachRead.named(m["kind"]), note: CoachRead.text(m["note"], 120))
        }

        var json: JSONObject {
            var o = JSONObject(["id": .string(id), "doc": .string(doc), "at": .int(atMs)])
            if let kind { o["kind"] = .string(kind.rawValue) }
            if let note { o["note"] = .string(note) }
            return o
        }
    }
}

// MARK: - Intake

extension CoachState {
    /// `intakeIdPattern`: bank ids `<section>.<word>`, the coach's `c<n>`.
    static func intakeId(_ s: String) -> Bool {
        s.wholeMatch(of: /[a-z]+\.[a-z][a-zA-Z0-9]{0,30}|c[0-9]{1,4}/.matchingSemantics(.unicodeScalar)) != nil
    }

    public enum IntakeSection: String, Sendable {
        case goals, history, health, body, activity, strength, diet, sleep, habits, schedule, kit, push, style, motivation,
            now
    }

    public enum IntakeKind: String, Sendable { case text, choice, multi, scale, number, yesNo }

    public struct IntakeQuestion: Equatable, Sendable {
        public var id: String
        public var section: IntakeSection
        public var kind: IntakeKind
        public var text: String
        public var choices: [String]
        public var low, high: Int64?
        public var lowWord, highWord, unit: String?
        public var reask: Bool

        static func read(_ v: JSONValue, coachAdded: Bool) -> IntakeQuestion? {
            let m = CoachRead.map(v)
            guard let id = m["id"]?.string, CoachState.intakeId(id), let section: IntakeSection = CoachRead.named(m["section"]),
                let kind: IntakeKind = CoachRead.named(m["kind"]), let text = CoachRead.text(m["text"], 200)
            else { return nil }
            let choices = CoachRead.listOf(m["choices"]) { CoachRead.text($0, 60) }
            let choosing = kind == .choice || kind == .multi
            if choosing && (choices.count < 2 || choices.count > 8 || choices.count != CoachRead.list(m["choices"]).count) {
                return nil
            }
            let low = CoachRead.int(m["low"], -100_000, 100_000)
            let high = CoachRead.int(m["high"], -100_000, 100_000)
            let ranged = kind == .scale || kind == .number
            if ranged {
                guard let low, let high, low < high else { return nil }
                if kind == .scale && high - low > 10 { return nil }
            }
            return IntakeQuestion(
                id: id, section: section, kind: kind, text: text, choices: choosing ? choices : [],
                low: ranged ? low : nil, high: ranged ? high : nil,
                lowWord: kind == .scale ? CoachRead.text(m["lowWord"], 40) : nil,
                highWord: kind == .scale ? CoachRead.text(m["highWord"], 40) : nil,
                unit: kind == .number ? CoachRead.text(m["unit"], 20) : nil, reask: !coachAdded && m["reask"] == .bool(true))
        }

        var json: JSONObject {
            var o = JSONObject()
            o["id"] = .string(id)
            o["section"] = .string(section.rawValue)
            o["kind"] = .string(kind.rawValue)
            o["text"] = .string(text)
            if !choices.isEmpty { o["choices"] = .array(choices.map(JSONValue.string)) }
            if let low { o["low"] = .int(low) }
            if let high { o["high"] = .int(high) }
            if let lowWord { o["lowWord"] = .string(lowWord) }
            if let highWord { o["highWord"] = .string(highWord) }
            if let unit { o["unit"] = .string(unit) }
            if reask { o["reask"] = .bool(true) }
            return o
        }
    }

    /// One answer: exactly one value unless skipped.
    public struct IntakeAnswer: Equatable, Sendable {
        public var atMs: Int64
        public var text: String?
        /// At most 8: a ninth and after are dropped, here and in builds already installed.
        public var choices: [String]?
        /// As read: `72` and `72.0` write back as they came.
        public var number: JSONValue?
        public var yes: Bool?
        public var skipped = false

        static func read(_ v: JSONValue) -> IntakeAnswer? {
            let m = CoachRead.map(v)
            guard let at = CoachRead.instant(m["at"]) else { return nil }
            if m["skipped"] == .bool(true) { return IntakeAnswer(atMs: at, skipped: true) }
            let text = CoachRead.text(m["text"], 1000, allowNewlines: true)
            let choices = CoachRead.listOf(m["choices"], max: 8) { CoachRead.text($0, 60) }
            let number: JSONValue? = m["number"].flatMap { n in n.number.map { $0.isFinite } == true ? n : nil }
            let yes = m["yes"]?.bool
            let given = [text != nil, !choices.isEmpty, number != nil, yes != nil].filter { $0 }.count
            guard given == 1 else { return nil }
            return IntakeAnswer(atMs: at, text: text, choices: choices.isEmpty ? nil : choices, number: number, yes: yes)
        }

        var json: JSONObject {
            var o = JSONObject(["at": .int(atMs)])
            if let text { o["text"] = .string(text) }
            if let choices { o["choices"] = .array(choices.map(JSONValue.string)) }
            if let number { o["number"] = number }
            if let yes { o["yes"] = .bool(yes) }
            if skipped { o["skipped"] = .bool(true) }
            return o
        }
    }

    public struct Intake: Equatable, Sendable {
        static let maxCoachQuestions = 40

        /// By question id, in the order stored.
        public var answers: [(id: String, answer: IntakeAnswer)] = []
        /// Earlier answers to re-asked questions, oldest first, at most 6 each; an id stays even with none readable.
        public var history: [(id: String, answers: [IntakeAnswer])] = []
        public var coachQuestions: [IntakeQuestion] = []
        public var nextCoachQuestion: Int64 = 1
        public var finishedAtMs: Int64?
        public var reaskedAtMs: Int64?
        public var stale: [(id: String, atMs: Int64)] = []

        public init() {}

        public static func == (a: Intake, b: Intake) -> Bool { a.json == b.json }

        static func read(_ v: JSONValue?) -> Intake {
            let m = CoachRead.map(v)
            var s = Intake()
            for (k, v) in CoachRead.map(m["answers"]) where CoachState.intakeId(k) {
                if let a = IntakeAnswer.read(v) { s.answers.append((k, a)) }
            }
            for (k, v) in CoachRead.map(m["history"]) where CoachState.intakeId(k) {
                s.history.append((k, CoachRead.listOf(v, max: 6, IntakeAnswer.read)))
            }
            s.coachQuestions = CoachRead.listOf(m["coachQuestions"], max: maxCoachQuestions) {
                IntakeQuestion.read($0, coachAdded: true)
            }.filter { $0.id.hasPrefix("c") }
            s.nextCoachQuestion = CoachRead.int(m["nextCoachQuestion"], 1, 9999) ?? 1
            s.finishedAtMs = CoachRead.instant(m["finishedAt"])
            s.reaskedAtMs = CoachRead.instant(m["reaskedAt"])
            for (k, v) in CoachRead.map(m["stale"]) where CoachState.intakeId(k) {
                if let at = CoachRead.instant(v) { s.stale.append((k, at)) }
            }
            return s
        }

        var json: JSONObject {
            var o = JSONObject()
            o["answers"] = .object(JSONObject(entries: answers.map { ($0.id, .object($0.answer.json)) }))
            if !history.isEmpty {
                o["history"] = .object(
                    JSONObject(entries: history.map { ($0.id, .array($0.answers.map { .object($0.json) })) }))
            }
            o["coachQuestions"] = .array(coachQuestions.map { .object($0.json) })
            o["nextCoachQuestion"] = .int(nextCoachQuestion)
            if let finishedAtMs { o["finishedAt"] = .int(finishedAtMs) }
            if let reaskedAtMs { o["reaskedAt"] = .int(reaskedAtMs) }
            if !stale.isEmpty { o["stale"] = .object(JSONObject(entries: stale.map { ($0.id, .int($0.atMs)) })) }
            return o
        }
    }
}

// MARK: - Carried records

/// Records whose Dart readers are not ported: kept as stored when the fields Dart cannot read them without are
/// there, so a reader shows what Dart shows for every case the vectors pin.
enum Carried {
    /// `SessionSnapshot`: a key, minutes 0 to 600, and a spec (not checked).
    static func snapshot(_ v: JSONValue) -> JSONObject? {
        let m = CoachRead.map(v)
        guard CoachRead.text(m["key"], 60) != nil, CoachRead.int(m["minutes"], 0, 600) != nil, m["spec"]?.object != nil
        else { return nil }
        return m
    }

    /// `PurchaseRecord`: an id `p<n>` and a time; the suggestion is not checked.
    static func purchase(_ v: JSONValue) -> JSONObject? {
        let m = CoachRead.map(v)
        guard matches(m["id"], /p[0-9]{1,6}/) != nil, CoachRead.instant(m["at"]) != nil else { return nil }
        return m
    }

    /// `UndoRecord`: an id `u<n>`, two times, a summary and a map of changes; its meals and entries are not checked.
    static func undo(_ v: JSONValue) -> JSONObject? {
        let m = CoachRead.map(v)
        guard matches(m["id"], /u[0-9]{1,6}/) != nil, CoachRead.instant(m["at"]) != nil,
            CoachRead.instant(m["until"]) != nil, CoachRead.text(m["summary"], 160) != nil, m["changes"]?.object != nil
        else { return nil }
        return m
    }

    /// `TrainingBlock`: a start day, 8 to 12 weeks, a goal and a time.
    static func block(_ v: JSONValue) -> JSONObject? {
        let m = CoachRead.map(v)
        guard CoachRead.day(m["start"]) != nil, CoachRead.int(m["weeks"], 8, 12) != nil,
            CoachRead.text(m["goal"], 200) != nil, CoachRead.instant(m["setAt"]) != nil
        else { return nil }
        return m
    }

    /// `Food`: a name, `g` or `ml`, and a time.
    static func food(_ v: JSONValue) -> JSONObject? {
        let m = CoachRead.map(v)
        guard CoachRead.text(m["name"], 60) != nil, ["g", "ml"].contains(m["unit"]?.string),
            CoachRead.instant(m["at"]) != nil
        else { return nil }
        return m
    }

    /// `Usual`: a food, an amount above 0 to 5000, a unit and a time.
    static func usual(_ v: JSONValue) -> JSONObject? {
        let m = CoachRead.map(v)
        guard CoachRead.text(m["food"], 60) != nil, let n = m["amount"]?.number, n.isFinite, n > 0, n <= 5000,
            ["g", "ml", "serving", "pack"].contains(m["unit"]?.string), CoachRead.instant(m["at"]) != nil
        else { return nil }
        return m
    }
}
