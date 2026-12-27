import Foundation
import Store

// Closing days into the coach's ledger and reading each entry's status. Port of the frozen app's
// `lib/train/rewards/ledger_engine.dart` and `missCostFor` from `lib/train/coach/rewards.dart`; `MissCost` and
// `LedgerEntry` are Store's. fixtures/known-answers/17 pins closing and status. The record (weeks kept, owed, medals)
// is ported without standing: no points, levels or `bestLevel` (training.md section 8).

/// One intake answer, as far as the miss cost reads it.
public struct IntakeAnswer: Equatable, Sendable {
    public var choices: [String]?
    public var yes: Bool?
    public var skipped: Bool

    public init(choices: [String]? = nil, yes: Bool? = nil, skipped: Bool = false) {
        self.choices = choices
        self.yes = yes
        self.skipped = skipped
    }
}

/// `style.skip`'s two ends and `style.excuses`'s hard one, as the frozen intake bank words them.
public let skipLetGo = "Let it go, and help me get back to it"
public let skipOwe = "Make me owe it"
public let excusesCallOut = "Tell me it’s an excuse"

/// The cost the intake asks for. `style.skip` is the question about exactly this, so its two ends decide; then a
/// yes to `push.noExcuses`, or wanting excuses called out, asks to be held hard; anything else, no answer included,
/// is `light`. None of the three questions depends on another answer, so each always applies.
public func missCostFor(_ answers: [String: IntakeAnswer]) -> MissCost {
    func given(_ id: String) -> IntakeAnswer? { answers[id].flatMap { $0.skipped ? nil : $0 } }
    switch given("style.skip")?.choices?.first {
    case skipOwe: return .full
    case skipLetGo: return .none
    default: break
    }
    if given("push.noExcuses")?.yes == true { return .full }
    if given("style.excuses")?.choices?.first == excusesCallOut { return .full }
    return .light
}

/// One session the plan placed, with the handle the request names it by.
public struct PlannedSession: Equatable, Sendable {
    public var ref: SessionRef
    public var snapshot: SessionSnapshot

    public init(ref: SessionRef, snapshot: SessionSnapshot) {
        self.ref = ref
        self.snapshot = snapshot
    }

    public var json: JSONObject {
        JSONObject(["ref": .string(ref.description), "snapshot": .object(snapshot.json)])
    }
}

/// One set as logged, named by the variant of the step it was logged against: what personal bests read.
public struct SetResult: Equatable, Sendable {
    public var variant: String
    public var reps: Int?
    public var kg: Double?
    public var seconds: Int?

    public init(variant: String, reps: Int? = nil, kg: Double? = nil, seconds: Int? = nil) {
        self.variant = variant
        self.reps = reps
        self.kg = kg
        self.seconds = seconds
    }
}

/// The facts of one session log that closing, status and the record read.
public struct LogFact: Equatable, Sendable {
    /// The day it was trained: the planned day, or for a make-up the day it was made up.
    public var day: DayKey
    /// The served plan's key.
    public var key: String
    public var outcome: SessionOutcome
    public var ref: SessionRef?
    public var makesUp: SessionRef?
    /// The served snapshot's minutes; 0 when unknown.
    public var minutes: Int
    public var sets: [SetResult]
    /// When it was logged: an outside workout that ends near it is this session, not training outside the plan.
    public var loggedAtMs: Int64?

    public init(
        day: DayKey, key: String, outcome: SessionOutcome, ref: SessionRef? = nil, makesUp: SessionRef? = nil,
        minutes: Int = 0, sets: [SetResult] = [], loggedAtMs: Int64? = nil
    ) {
        self.day = day
        self.key = key
        self.outcome = outcome
        self.ref = ref
        self.makesUp = makesUp
        self.minutes = minutes
        self.sets = sets
        self.loggedAtMs = loggedAtMs
    }

    public var trained: Bool { outcome != .skipped }
}

/// `missed`: a closed day with nothing logged, on an entry whose `MissCost.none` means nothing is owed.
public enum EntryStatus: String, CaseIterable, Sendable { case kept, partial, excused, madeUp, writtenOff, owed, missed }

/// A key without readiness's `~easy` or `~rest` mark.
public func baseKey(_ key: String) -> String {
    key.firstIndex(of: "~").map { String(key[..<$0]) } ?? key
}

/// The logs, indexed once for status lookups.
public struct LogIndex: Sendable {
    private var byRef: [SessionRef: SessionOutcome] = [:]
    private var byDayKey: [String: SessionOutcome] = [:]
    private var makeUps: [SessionRef: LogFact] = [:]

    public init(_ logs: [LogFact]) {
        func better(_ had: SessionOutcome?, _ now: SessionOutcome) -> SessionOutcome { had == .done ? .done : now }
        for l in logs where l.trained {
            if let up = l.makesUp {
                if let had = makeUps[up], !(l.day < had.day) { continue }
                makeUps[up] = l
                continue
            }
            if let ref = l.ref {
                byRef[ref] = better(byRef[ref], l.outcome)
            } else {
                let k = "\(l.day.text)|\(baseKey(l.key))"
                byDayKey[k] = better(byDayKey[k], l.outcome)
            }
        }
    }

    /// The best trained outcome for `e`: by ref, or by day and key for logs written before refs.
    public func outcome(for e: LedgerEntry) -> SessionOutcome? {
        if let o = byRef[e.ref] { return o }
        guard let s = e.snapshot else { return nil }
        return byDayKey["\(e.ref.day)|\(baseKey(s.key))"]
    }

    /// The first done or partial log that makes `ref` up.
    public func makeUp(of ref: SessionRef) -> LogFact? { makeUps[ref] }
}

public func entryStatus(_ e: LedgerEntry, _ logs: LogIndex) -> EntryStatus {
    switch logs.outcome(for: e) {
    case .done: return .kept
    case .partial: return .partial
    case .skipped, nil: break
    }
    if e.skip == .excused { return .excused }
    if logs.makeUp(of: e.ref) != nil { return .madeUp }
    if e.writtenOffAtMs != nil { return .writtenOff }
    // A skip the coach chose to keep owed stays owed, at no cost.
    if e.miss == MissCost.none && e.skip != .owed { return .missed }
    return .owed
}

/// Closes every day from the one after `closedThrough` (or from `createdAt`, the first time) to yesterday: each
/// session `planFor` gives for a closing day that has no entry yet becomes one. Entries already in the ledger, and
/// days already closed, are never touched again, so a later edit to the plan cannot rewrite what was scheduled.
/// Each new entry carries `miss`, the cost the intake asks for now (`missCostFor`).
public func closeDays(
    ledger: [LedgerEntry], closedThrough: DayKey?, miss: MissCost, planFor: (DayKey) -> [PlannedSession], now: Date,
    createdAt: DayKey, days: DayModel
) -> (ledger: [LedgerEntry], closedThrough: DayKey?) {
    let yesterday = days.day(containing: now).adding(days: -1)
    var day = closedThrough.map { $0.adding(days: 1) } ?? createdAt
    if day > yesterday { return (ledger, closedThrough) }
    let closedAtMs = Int64((now.timeIntervalSince1970 * 1000).rounded(.down))
    var known = Set(ledger.map(\.ref))
    var out = ledger
    while !(day > yesterday) {
        let planned = planFor(day).enumerated()
            .sorted { ($0.element.ref.ordinal, $0.offset) < ($1.element.ref.ordinal, $1.offset) }.map(\.element)
        for p in planned where known.insert(p.ref).inserted {
            out.append(LedgerEntry(ref: p.ref, snapshot: p.snapshot, closedAtMs: closedAtMs, miss: miss))
        }
        day = day.adding(days: 1)
    }
    return (out, yesterday)
}

// MARK: The record

/// The day a log was done on: its planned day, or for a make-up the day it was logged. Never after `today`.
public func doneDay(_ log: SessionLog, days: DayModel, today: DayKey) -> DayKey {
    let planned = DayKey(parsing: log.plannedFor) ?? today
    var day = planned
    if log.makesUp != nil, let ms = log.loggedAtMs {
        day = days.day(containing: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
    return min(day, today)
}

/// What the record reads of `log`. Each set names its variant through the served snapshot; one whose step the
/// snapshot no longer has is dropped.
public func logFact(_ log: SessionLog, days: DayModel, today: DayKey) -> LogFact {
    let steps = log.served?.spec.steps ?? []
    return LogFact(
        day: doneDay(log, days: days, today: today), key: log.served?.key ?? log.sessionKey, outcome: log.outcome,
        ref: SessionRef.parse(log.ref.map(JSONValue.string)), makesUp: SessionRef.parse(log.makesUp.map(JSONValue.string)),
        minutes: log.served?.minutes ?? 0,
        sets: log.results.compactMap { r in
            r.step < steps.count
                ? SetResult(variant: steps[r.step].variant, reps: r.reps, kg: r.kg, seconds: r.seconds) : nil
        },
        loggedAtMs: log.loggedAtMs)
}

/// A workout the coach counted as a session is that session's log: its own day's, or a make-up after it.
public func creditFacts(_ state: CoachState, days: DayModel) -> [LogFact] {
    state.workouts.compactMap { w in
        guard w.credit == .counts, let ref = w.creditRef else { return nil }
        let day = days.day(containing: Date(timeIntervalSince1970: Double(w.startMs) / 1000))
        let late = DayKey(parsing: ref.day).map { day > $0 } ?? false
        return LogFact(
            day: day, key: "outside-\(w.id)", outcome: .done, ref: late ? nil : ref, makesUp: late ? ref : nil,
            minutes: Int(w.minutes))
    }
}

/// A session's length for the totals: as it went where that is known, else as planned; nothing for a skipped one.
public func countedMinutes(_ log: SessionLog) -> Int {
    if log.outcome == .skipped { return 0 }
    if let h = log.heart { return h.minutes }
    if let start = log.startedAtMs, let end = log.loggedAtMs, end > start {
        let m = Int((Double(end - start) / 60_000).rounded())
        if m <= 600 { return max(m, 1) }
    }
    return log.served?.minutes ?? 0
}

/// Kilograms lifted: load times reps over every set that has both, so 3 sets of 15 at 20 kg is 900.
public func kgLifted(_ sets: [SetLog]) -> Double {
    sets.reduce(0) { sum, s in
        guard let kg = s.kg, let reps = s.reps, kg > 0, reps > 0 else { return sum }
        return sum + kg * Double(reps)
    }
}

/// The Epley estimate of the most that could be lifted once: kg × (1 + reps / 30). Nil with no load or no reps.
public func estimatedMax(kg: Double, reps: Int) -> Double? {
    kg <= 0 || reps < 1 ? nil : kg * (1 + Double(reps) / 30)
}

/// One medal: its id prefix, its title and its rule in words, as the frozen app's `medalRules` say them.
public struct MedalRule: Equatable, Sendable {
    public var id: String
    public var title: String
    public var rule: String
}

public let medalRules: [MedalRule] = [
    MedalRule(id: "first-session", title: "First session", rule: "Finish your first session."),
    MedalRule(id: "first-full-week", title: "First full week", rule: "Keep every session of a week."),
    MedalRule(id: "streak-4", title: "Four weeks", rule: "Keep four weeks in a row."),
    MedalRule(id: "streak-12", title: "Twelve weeks", rule: "Keep twelve weeks in a row."),
    MedalRule(id: "streak-26", title: "Half a year", rule: "Keep twenty-six weeks in a row."),
    MedalRule(id: "streak-52", title: "A year", rule: "Keep fifty-two weeks in a row."),
    MedalRule(id: "sessions-10", title: "Ten sessions", rule: "Finish ten sessions."),
    MedalRule(id: "sessions-50", title: "Fifty sessions", rule: "Finish fifty sessions."),
    MedalRule(id: "sessions-100", title: "A hundred sessions", rule: "Finish a hundred sessions."),
    MedalRule(id: "hours-10", title: "Ten hours", rule: "Train for ten hours in all."),
    MedalRule(id: "hours-25", title: "Twenty-five hours", rule: "Train for twenty-five hours."),
    MedalRule(id: "hours-50", title: "Fifty hours", rule: "Train for fifty hours."),
    MedalRule(id: "hours-100", title: "A hundred hours", rule: "Train for a hundred hours."),
    MedalRule(id: "km-50", title: "Fifty kilometres", rule: "Cover fifty km in workouts."),
    MedalRule(id: "km-100", title: "A hundred kilometres", rule: "Cover a hundred km."),
    MedalRule(id: "km-250", title: "Two hundred and fifty km", rule: "Cover two hundred and fifty km."),
    MedalRule(id: "km-500", title: "Five hundred kilometres", rule: "Cover five hundred km."),
    MedalRule(id: "block-", title: "Block finished", rule: "Finish a four-week block."),
    MedalRule(id: "pb-", title: "Personal best", rule: "Beat your best at an exercise."),
    MedalRule(id: "made-good", title: "Made good", rule: "Make up five owed sessions."),
]

public func medalRule(_ id: String) -> MedalRule? {
    medalRules.first { $0.id.hasSuffix("-") ? id.hasPrefix($0.id) : $0.id == id }
}

private let sessionSteps = [10, 50, 100], hourSteps = [10, 25, 50, 100], kmSteps = [50, 100, 250, 500]
private let streakSteps = [4, 12, 26, 52]
private let madeGood = 5, blockDays = 28
private let blockShare = 0.75

/// How far along a medal still to earn is.
public struct MedalProgress: Equatable, Sendable {
    public var id: String
    public var have: Double
    public var need: Double
    /// "sessions", "hours", "km", "weeks", "made up".
    public var unit: String
    public var share: Double { need <= 0 ? 0 : min(1, have / need) }
}

/// The record at one open: every entry's status, what is owed, the weeks kept and the medals earned.
public struct RecordReport: Equatable, Sendable {
    public var statuses: [(entry: LedgerEntry, status: EntryStatus)]
    /// Open owed entries, oldest first.
    public var owed: [LedgerEntry]
    /// Weeks kept in a row, up to the last closed week.
    public var streak: Int
    /// Never below what the state holds.
    public var longestStreak: Int
    /// The Mondays of weeks kept, oldest first.
    public var keptWeeks: [DayKey]
    /// Earned and not yet in `CoachState.medals`, to store and announce.
    public var newMedals: [EarnedMedal]
    public var doneSessions: Int
    public var hours: Double
    /// The nearest of each kind still to earn, the closest first.
    public var nextMedals: [MedalProgress] = []

    public static func == (a: RecordReport, b: RecordReport) -> Bool {
        a.statuses.map(\.entry) == b.statuses.map(\.entry) && a.statuses.map(\.status) == b.statuses.map(\.status)
            && a.owed == b.owed && a.streak == b.streak && a.longestStreak == b.longestStreak
            && a.keptWeeks == b.keptWeeks && a.newMedals == b.newMedals && a.doneSessions == b.doneSessions
            && a.hours == b.hours
    }
}

/// A medal as `CoachState.medals` stores it (`id`, `at`, `detail`).
public struct EarnedMedal: Equatable, Sendable {
    public var id: String
    public var atMs: Int64
    public var detail: String?
}

private enum WeekJudgement { case kept, broken, neutral }

/// Derives the record from `state` and `logs` (the whole history, with `creditFacts` added: an entry whose log
/// is missing reads as owed). `workoutKm` nil leaves the distance medals alone; `nameOf` names a variant.
public func recordReport(
    state: CoachState, logs: [LogFact], now: Date, days: DayModel, workoutKm: Double? = nil,
    nameOf: (String) -> String = { $0 }
) -> RecordReport {
    let index = LogIndex(logs)
    let statuses = state.ledger.map { (entry: $0, status: entryStatus($0, index)) }
    func refDay(_ e: LedgerEntry) -> DayKey? { DayKey(parsing: e.ref.day) }
    let owed = statuses.filter { $0.status == .owed }.map(\.entry)
        .sorted { ($0.ref.day, $0.ref.ordinal) < ($1.ref.day, $1.ref.ordinal) }

    let through = state.closedThrough.flatMap { DayKey(parsing: $0) }
    var byWeek: [DayKey: [(entry: LedgerEntry, status: EntryStatus)]] = [:]
    for es in statuses {
        guard let d = refDay(es.entry) else { continue }
        byWeek[d.monday, default: []].append(es)
    }
    let lastClosedWeek = through.map { $0.weekdayIndex == 6 ? $0.monday : $0.monday.adding(days: -7) }

    func judge(_ monday: DayKey) -> WeekJudgement {
        let sunday = monday.adding(days: 6)
        var any = false
        // A miss that costs nothing never breaks the run, nor lets the week count as kept.
        var short = false
        for (e, s) in byWeek[monday] ?? [] {
            switch s {
            case .excused: continue
            case .missed: short = true
            case .kept, .partial: any = true
            case .madeUp:
                if let up = index.makeUp(of: e.ref), !(up.day > sunday) {
                    any = true
                } else if e.miss == MissCost.none {
                    short = true
                } else {
                    return .broken
                }
            case .writtenOff, .owed:
                if e.miss != MissCost.none { return .broken }
                short = true
            }
        }
        return any && !short ? .kept : .neutral
    }

    var keptWeeks: [DayKey] = []
    var run = 0
    var longest = 0
    if let lastClosedWeek, var monday = byWeek.keys.min() {
        while !(monday > lastClosedWeek) {
            switch judge(monday) {
            case .kept:
                run += 1
                keptWeeks.append(monday)
                longest = max(longest, run)
            case .broken: run = 0
            case .neutral: break
            }
            monday = monday.adding(days: 7)
        }
    }

    var doneLogs = 0
    var minutes = 0.0
    for l in logs {
        switch l.outcome {
        case .done:
            doneLogs += 1
            minutes += Double(l.minutes)
        case .partial: minutes += Double(l.minutes) / 2
        case .skipped: break
        }
    }
    let hours = minutes / 60
    let madeUp = statuses.filter { $0.status == .madeUp }.count

    var held = Set(state.medals.map(\.id))
    var fresh: [EarnedMedal] = []
    let atMs = Int64((now.timeIntervalSince1970 * 1000).rounded(.down))
    func award(_ id: String, _ detail: String? = nil) {
        if held.insert(id).inserted { fresh.append(EarnedMedal(id: id, atMs: atMs, detail: detail)) }
    }
    if doneLogs >= 1 { award("first-session") }
    if !keptWeeks.isEmpty { award("first-full-week") }
    for n in streakSteps where longest >= n { award("streak-\(n)") }
    for n in sessionSteps where doneLogs >= n { award("sessions-\(n)") }
    for n in hourSteps where hours >= Double(n) { award("hours-\(n)") }
    if let workoutKm { for n in kmSteps where workoutKm >= Double(n) { award("km-\(n)") } }
    if madeUp >= madeGood { award("made-good") }
    if let takenOver = state.takenOverAtMs, let through {
        let start = days.day(containing: Date(timeIntervalSince1970: Double(takenOver) / 1000))
        var n = 1
        while true {
            let first = start.adding(days: blockDays * (n - 1))
            let last = first.adding(days: blockDays - 1)
            if last > through { break }
            var counted = 0
            var done = 0
            for (e, s) in statuses {
                guard let d = refDay(e), !(d < first), !(d > last), s != .excused else { continue }
                counted += 1
                if s == .kept || s == .partial { done += 1 }
            }
            if counted > 0 && Double(done) >= Double(counted) * blockShare { award("block-\(n)", "Block \(n)") }
            n += 1
        }
    }
    var next: [MedalProgress] = []
    func nextOf(_ steps: [Int], _ prefix: String, _ have: Double, _ unit: String) {
        guard let n = steps.first(where: { !held.contains("\(prefix)\($0)") }) else { return }
        next.append(MedalProgress(id: "\(prefix)\(n)", have: have, need: Double(n), unit: unit))
    }
    nextOf(sessionSteps, "sessions-", Double(doneLogs), "sessions")
    nextOf(hourSteps, "hours-", hours, "hours")
    if let workoutKm { nextOf(kmSteps, "km-", workoutKm, "km") }
    nextOf(streakSteps, "streak-", Double(run), "weeks")
    if !held.contains("made-good"), madeUp > 0 { next.append(MedalProgress(id: "made-good", have: Double(madeUp), need: Double(madeGood), unit: "made up")) }
    for pb in personalBests(logs) {
        let id = "pb-\(pb.variant)"
        guard Medals.known(id) else { continue }
        award(id, "\(nameOf(pb.variant)), \(pb.detail)")
    }

    return RecordReport(
        statuses: statuses, owed: owed, streak: run, longestStreak: max(Int(state.longestStreak), longest),
        keptWeeks: keptWeeks, newMedals: fresh, doneSessions: doneLogs, hours: hours,
        nextMedals: next.sorted { $0.share > $1.share })
}

/// Each variant's first personal best: the first session whose best set beats every earlier one, after at least
/// two earlier sessions of it. A rep set beats the best so far with more reps at the same or more kg, or more kg at
/// the same or more reps; a hold beats it by lasting longer.
public func personalBests(_ logs: [LogFact]) -> [(variant: String, detail: String)] {
    typealias Best = (kg: Double, reps: Int, seconds: Int)
    // Dart's List.sort is not stable either way; ties keep input order here.
    let ordered = logs.enumerated().filter { $0.element.trained && !$0.element.sets.isEmpty }
        .sorted { ($0.element.day, $0.offset) < ($1.element.day, $1.offset) }.map(\.element)
    var best: [String: Best] = [:]
    var sessions: [String: Int] = [:]
    var done: Set<String> = []
    var out: [(variant: String, detail: String)] = []
    func beats(_ s: Best, _ b: Best) -> Bool {
        s.seconds > 0 || b.seconds > 0
            ? s.seconds > b.seconds : (s.kg >= b.kg && s.reps > b.reps) || (s.kg > b.kg && s.reps >= b.reps)
    }
    func higher(_ a: Best, _ b: Best) -> Best {
        if a.seconds != b.seconds { return a.seconds > b.seconds ? a : b }
        if a.kg != b.kg { return a.kg > b.kg ? a : b }
        return a.reps >= b.reps ? a : b
    }
    for l in ordered {
        var top: [(String, Best)] = []
        for s in l.sets {
            let v: Best = (s.kg ?? 0, s.reps ?? 0, s.seconds ?? 0)
            if v.reps == 0 && v.seconds == 0 { continue }
            if let i = top.firstIndex(where: { $0.0 == s.variant }) {
                top[i].1 = higher(top[i].1, v)
            } else {
                top.append((s.variant, v))
            }
        }
        for (variant, v) in top {
            let had = best[variant]
            let before = sessions[variant] ?? 0
            if let had, before >= 2, !done.contains(variant), beats(v, had) {
                done.insert(variant)
                out.append((variant, setWords(v)))
            }
            best[variant] = had.map { higher($0, v) } ?? v
            sessions[variant] = before + 1
        }
    }
    return out
}

func setWords(_ s: (kg: Double, reps: Int, seconds: Int)) -> String {
    if s.seconds > 0 { return "\(s.seconds) s hold" }
    if s.kg <= 0 { return "\(s.reps) reps" }
    let kg = s.kg == s.kg.rounded() ? String(format: "%.0f", s.kg) : String(format: "%.1f", s.kg)
    return "\(s.reps) reps at \(kg) kg"
}
