import CoachPhone
import Engine
import Foundation
import Store

/// What the coach is sent of training, in the frozen coach's shapes (`lib/train/coach/turn.dart`
/// `coachTurnRequest`), each under the Training tick: the client drops a part whose area is not ticked. The server's
/// checks read `plan.days[].sessions[].spec`, `plan.live` and `intake` (functions/coach_turn/variants.js `checkView`).
@MainActor enum TrainingParts {
    /// The frozen request's `planAheadDays`: today and the 13 after it.
    static let planAheadDays = 13
    static let sessionsPerDay = 4
    static let logDays = 28
    static let maxLogs = 60
    static let maxLedger = 200
    static let maxSetResults = 30
    static let maxLogBreaches = 8

    static func part(_ name: String, journal: JournalModel) -> AttachedPart? {
        switch name {
        case "plan": plan(journal)
        case "logs": logs(journal)
        case "ledger": ledger(journal)
        case "intake": intake(journal)
        case "medals": medals(journal)
        default: nil
        }
    }

    // MARK: At a glance

    static let nextSessions = 4

    /// Whether training is set up, and if so when, with what, who runs the plan and what comes next.
    static func now(_ journal: JournalModel) -> AttachedPart? {
        guard let profile = journal.trainingProfile else {
            return AttachedPart(.training, .object(["setUp": .bool(false)]), count: "no training set up")
        }
        let at = Int(profile.trainAtMinute)
        let next = journal.scheduled(count: nextSessions).map { s -> WireValue in
            .object([
                "ref": .string(s.ref ?? ""), "title": .string(cut(s.plan.title, 60)),
                "day": .string(journal.days.day(containing: s.at).text), "minutes": .number(Double(s.plan.minutes)),
            ])
        }
        // The logs on the phone reach back eight weeks; an owed session older than this might only be missing its log.
        let from = journal.today.adding(days: -logDays).text
        let owed = journal.record(journal.sessionLogs).owed.filter { $0.ref.day >= from }.count
        var value: [String: WireValue] = [
            "setUp": .bool(true), "weekdays": .array(profile.weekdays.map { .number(Double($0)) }),
            "trainAt": .string(String(format: "%02d:%02d", at / 60, at % 60)),
            "equipment": .array(profile.equipment.map { .string($0.rawValue) }), "runsPlan": .bool(journal.coachState.runsPlan),
            "next": .array(next), "owed": .number(Double(owed)),
        ]
        // Only while the morning-after question is open: `session.morningCheck` answers this log and no other.
        if let asked = journal.needs.needs.first(where: { $0.kind == .nextMorningCheck })?.subjects.first {
            value["morningCheck"] = .object([
                "logID": .string(asked), "title": .string(cut(journal.sessionLogs.first { $0.id == asked }?.served?.spec.title ?? "a session", 60)),
            ])
        }
        return AttachedPart(.training, .object(value), count: "your training at a glance")
    }

    // MARK: plan

    /// `{lighterWeek, runsPlan, weekStarts, authored, kit, loads, programmeWeek, block, days}`, and `live` during a session. Nil without a profile, as
    /// the frozen request leaves `plan` out for a person who never set training up.
    static func plan(_ journal: JournalModel, live: WireValue? = nil) -> AttachedPart? {
        guard let profile = journal.trainingProfile else { return nil }
        let state = journal.coachState
        let today = journal.today
        let monday = today.adding(days: -journal.days.weekday(today) + 1)
        let next = monday.adding(days: 7)
        let logs = journal.sessionLogs
        let table = upcoming(profile: profile, logs: logs, now: journal.clock(), count: planAheadDays + 1, days: journal.days)
        let train = trainState(profile: profile, logs: logs, now: journal.clock(), days: journal.days)

        var days: [WireValue] = [], told: [(ref: String, spec: WireValue)] = []
        for i in 0...planAheadDays {
            let day = today.adding(days: i)
            let sessions = served(day, state: state, table: table).prefix(sessionsPerDay).map { once($0, "ref", &told) }
            days.append(
                .object([
                    "date": .string(day.text), "weekday": .string(weekdayName(day, journal: journal)),
                    "sessions": .array(Array(sessions)),
                ]))
        }
        var o: [String: WireValue] = [
            "lighterWeek": .bool(train.lighterWeek),
            "runsPlan": .bool(state.runsPlan),
            // The level alone: what it was read from is Health's to share.
            "readiness": .string(journal.readiness.level.rawValue),
            "weekStarts": .array([.string(monday.text), .string(next.text)]),
            "authored": .object([
                "thisWeek": .bool(state.weeks.contains { $0.weekStart == monday.text }),
                "nextWeek": .bool(state.weeks.contains { $0.weekStart == next.text }),
            ]),
            "days": .array(days),
        ]
        if let live = live ?? journal.live?() { o["live"] = live }
        o["kit"] = .array(profile.equipment.map { .string($0.rawValue) })
        let loads = coachLoads(profile.kit)
        if !loads.isEmpty { o["loads"] = .object(loads) }
        if let week = journal.trainingHeadline?.programmeWeek { o["programmeWeek"] = .number(Double(week)) }
        if let b = state.block {
            o["block"] = .object([
                "start": .string(b.start), "weeks": .number(Double(b.weeks)), "goal": .string(b.goal),
                "phases": .array(b.phases.map {
                    .object(["weeks": .number(Double($0.weeks)), "name": .string($0.name), "focus": .string($0.focus)])
                }),
                "week": .number(Double(week(of: b, today: today))),
                "retests": .array(b.retests.map { t in
                    var r: [String: WireValue] = [
                        "id": .string(t.id), "day": .string(t.day), "title": .string(t.title), "measure": .string(t.measure.rawValue),
                        "placed": .bool(days.contains { d in
                            d["date"]?.string == t.day && (d["sessions"]?.array ?? []).contains { same($0["title"]?.string, t.title) }
                        }),
                    ]
                    if let result = state.retestResults.first(where: { $0.retest == t.id }) { r["result"] = .number(Double(result.value)) }
                    return .object(r)
                }),
            ])
        }
        if !state.retestResults.isEmpty {
            o["retestResults"] = .array(state.retestResults.suffix(30).map {
                .object(["title": .string($0.title), "measure": .string($0.measure.rawValue), "day": .string($0.day), "value": .number(Double($0.value))])
            })
        }
        let planned = days.reduce(0) { n, d in n + (d["sessions"]?.arrayCount ?? 0) }
        return AttachedPart(.training, .object(o), count: planned == 1 ? "1 planned session" : "\(planned) planned sessions")
    }

    /// A session whose steps are those of one already told names that one in `sameAs` instead of saying them again.
    static func once(_ session: WireValue, _ id: String, _ told: inout [(ref: String, spec: WireValue)]) -> WireValue {
        guard case .object(var o) = session, let spec = o["spec"], let own = o[id]?.string else { return session }
        guard let same = told.first(where: { $0.spec == spec }) else {
            told.append((own, spec))
            return session
        }
        o["spec"] = nil
        o["sameAs"] = .string(same.ref)
        return .object(o)
    }

    /// The loads a plan may set, by how the weight is held; a kind the person never set up takes any load.
    static func coachLoads(_ kit: JSONObject?) -> [String: WireValue] {
        Dictionary(uniqueKeysWithValues: kitLoads(kit).map { kind, loads in
            (kind.rawValue, .array(loads.filter { (0.5...200).contains($0) }.prefix(40).map { .number($0) }))
        })
    }

    /// A week the coach wrote serves its own sessions; any other day serves the table's.
    static func served(_ day: DayKey, state: CoachState, table: [ScheduledSession]) -> [WireValue] {
        if let week = state.weeks.first(where: { w in
            guard let start = DayKey(parsing: w.weekStart) else { return false }
            let offset = start.days(to: day)
            return offset >= 0 && offset < 7
        }) {
            return week.sessions.filter { $0.ref.day == day.text }.map { p in
                session(ref: "\(p.ref)", key: p.snapshot.key, spec: p.snapshot.spec, minutes: p.snapshot.minutes)
            }
        }
        return table.filter { $0.ref?.hasPrefix(day.text + "/") ?? false }.map { s in
            let snapshot = snapshotOf(s.plan)
            var o: [String: WireValue] = [
                "ref": .string(s.ref ?? ""), "key": .string(cut(s.plan.key, 60)), "title": .string(cut(s.plan.title, 60)),
                "kind": .string(s.plan.kind.rawValue), "minutes": .number(Double(min(max(s.plan.minutes, 0), 600))),
            ]
            if let snapshot { o["spec"] = WireValue(.object(snapshot.spec.json)) }
            return .object(o)
        }
    }

    static func session(ref: String, key: String, spec: SessionSpec, minutes: Int) -> WireValue {
        .object([
            "ref": .string(ref), "key": .string(cut(key, 60)), "title": .string(cut(spec.title, 60)),
            "kind": .string(spec.kind.rawValue), "minutes": .number(Double(min(max(minutes, 0), 600))),
            "spec": WireValue(.object(spec.json)),
        ])
    }

    /// The session under way, as a breach or in-session turn sends it: the frozen `liveJson`'s ref, step and spec.
    static func live(ref: String, step: Int, spec: SessionSpec?, on: String? = nil, next: String? = nil) -> WireValue {
        var o: [String: WireValue] = ["ref": .string(ref), "step": .number(Double(step))]
        o["on"] = on.map(WireValue.string)
        o["next"] = next.map(WireValue.string)
        if let spec { o["spec"] = WireValue(.object(spec.json)) }
        return .object(o)
    }

    // MARK: logs

    /// The last four weeks' sessions, newest sixty, without movement snacks. A heart-rate breach keeps its value
    /// only with the Health tick, which a turn carrying this part may not hold; the value is left out here.
    /// The parts of a turn about one session, which its log says: it need not be the newest.
    static func debriefing(_ logID: String, _ parts: [String: AttachedPart]) -> [String: AttachedPart] {
        guard var logs = parts["logs"], case .array(let rows) = logs.value else { return parts }
        logs.value = .array(rows.map { row in
            guard case .object(var o) = row, o["id"]?.string == logID else { return row }
            o["debrief"] = .bool(true)
            return .object(o)
        })
        return parts.merging(["logs": logs]) { $1 }
    }

    static func logs(_ journal: JournalModel) -> AttachedPart? {
        let from = journal.today.adding(days: -logDays).text
        let shown = journal.sessionLogs.filter { $0.plannedFor >= from && $0.sessionKey != "snack" }
            .sorted { $0.plannedFor > $1.plannedFor }.prefix(maxLogs)
        guard !shown.isEmpty else { return nil }
        var told: [(ref: String, spec: WireValue)] = []
        let rows: [WireValue] = shown.map { l in
            var o: [String: WireValue] = [
                "id": .string(l.id), "day": .string(l.plannedFor), "title": .string(cut(l.served?.spec.title ?? "Session", 60)),
                "outcome": .string(l.outcome.rawValue),
            ]
            if let ref = l.ref { o["ref"] = .string(ref) }
            if let kind = l.served?.spec.kind { o["kind"] = .string(kind.rawValue) }
            if let e = l.effort, (6...20).contains(e) { o["effort"] = .number(Double(e)) }
            if let f = l.feltAfter { o["after"] = .string(f.rawValue) }
            if let f = l.feltNextDay { o["nextDay"] = .string(f.rawValue) }
            if let note = l.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
                o["note"] = .string(cut(note, 500))
            }
            // What it took, and the plan's length beside it where that differs.
            let took = countedMinutes(l)
            if took > 0 { o["minutes"] = .number(Double(took)) }
            if let m = l.served?.minutes, m != took { o["plannedMinutes"] = .number(Double(min(max(m, 0), 600))) }
            if let up = l.makesUp { o["makesUp"] = .string(up) }
            if let spec = l.served?.spec { o["spec"] = WireValue(.object(spec.json)) }
            if !l.results.isEmpty {
                o["results"] = .array(l.results.prefix(maxSetResults).map { WireValue(.object($0.json)) })
            }
            if let f = l.feedback, !f.isEmpty { o["feedback"] = said(f, of: l.served?.spec) }
            if !l.breaches.isEmpty {
                o["breaches"] = .array(
                    l.breaches.prefix(maxLogBreaches).map { b in
                        WireValue(.object(b.json(withValue: !b.kind.isHeart)))
                    })
            }
            return once(.object(o), "id", &told)
        }
        return AttachedPart(.training, .array(rows), count: rows.count == 1 ? "1 session" : "\(rows.count) sessions")
    }

    /// What they said of a session, in words: each exercise by its name (`SessionFeedback.toRequest`).
    static func said(_ f: SessionFeedback, of spec: SessionSpec?) -> WireValue {
        var o: [String: WireValue] = [:]
        if let enjoy = f.enjoy { o["enjoyedOf5"] = .number(Double(enjoy)) }
        if let load = f.load { o["load"] = .string(load.rawValue) }
        if !f.steps.isEmpty {
            o["exercises"] = .array(f.steps.map { s in
                var row: [String: WireValue] = ["step": .number(Double(s.step)), "felt": .string(s.feel.rawValue)]
                if let steps = spec?.steps, steps.indices.contains(s.step) { row["name"] = .string(StepWords.name(steps[s.step])) }
                return .object(row)
            })
        }
        if !f.pain.isEmpty { o["painIn"] = .array(f.pain.map { .string($0.rawValue) }) }
        if !f.blockers.isEmpty { o["gotInTheWay"] = .array(f.blockers.map { .string($0.rawValue) }) }
        if let next = f.next { o["nextTimeWants"] = .string(next.rawValue) }
        return .object(o)
    }

    // MARK: ledger, intake, medals

    static func ledger(_ journal: JournalModel) -> AttachedPart? {
        let from = journal.today.adding(days: -logDays).text
        let shown = journal.coachState.ledger.filter { e in
            e.ref.day >= from || (e.skip == .owed && e.writtenOffAtMs == nil)
        }.prefix(maxLedger)
        guard !shown.isEmpty else { return nil }
        let statuses = journal.ledgerStatus
        let rows: [WireValue] = shown.map { e in
            var o: [String: WireValue] = ["ref": .string("\(e.ref)")]
            if let status = statuses[e.ref] { o["status"] = .string(status.rawValue) }
            if let title = e.snapshot?.spec.title { o["title"] = .string(cut(title, 60)) }
            if let skip = e.skip { o["skip"] = .string(skip.rawValue) }
            if let why = e.skipWhy { o["why"] = .string(cut(why, 200)) }
            if e.writtenOffAtMs != nil { o["writtenOff"] = .bool(true) }
            return .object(o)
        }
        return AttachedPart(.training, .array(rows), count: rows.count == 1 ? "1 planned day" : "\(rows.count) planned days")
    }

    /// Answers whose id names their section (`push.overall`), the coach's own questions, and whether the intake was
    /// finished. A bank question's wording is the server's to know; only the coach's own go with their text.
    static func intake(_ journal: JournalModel) -> AttachedPart? {
        let intake = journal.appState.intake
        guard !intake.answers.isEmpty || !intake.coachQuestions.isEmpty else { return nil }
        let stale = Set(intake.stale.map(\.id))
        let own = Dictionary(intake.coachQuestions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let answers: [WireValue] = intake.answers.map { id, a in
            var o: [String: WireValue] = [
                "id": .string(id), "section": .string(own[id]?.section.rawValue ?? section(of: id)),
                "at": .string(journal.days.day(containing: Date(timeIntervalSince1970: Double(a.atMs) / 1000)).text),
            ]
            if let q = own[id] { o["q"] = .string(cut(q.text, 200)) }
            if a.skipped { o["skipped"] = .bool(true) } else { o["a"] = .string(cut(answerText(a), 1000)) }
            if stale.contains(id) { o["stale"] = .bool(true) }
            return .object(o)
        }
        let asked: [WireValue] = intake.coachQuestions.map { q in
            let state: String
            if let a = intake.answers.first(where: { $0.id == q.id })?.answer { state = a.skipped ? "skipped" : "answered" } else {
                state = "open"
            }
            var o: [String: WireValue] = [
                "id": .string(q.id), "section": .string(q.section.rawValue), "q": .string(cut(q.text, 200)), "kind": .string(q.kind.rawValue),
                "state": .string(state),
            ]
            if !q.choices.isEmpty { o["choices"] = .array(q.choices.map(WireValue.string)) }
            if let low = q.low, let high = q.high { o["low"] = .number(Double(low)); o["high"] = .number(Double(high)) }
            return .object(o)
        }
        let value = WireValue.object([
            "answers": .array(answers), "coachQuestions": .array(asked), "finished": .bool(intake.finishedAtMs != nil),
        ])
        return AttachedPart(.training, value, count: answers.count == 1 ? "1 answer" : "\(answers.count) answers")
    }

    static func medals(_ journal: JournalModel) -> AttachedPart? {
        let state = journal.coachState
        guard !state.medals.isEmpty else { return nil }
        let rows: [WireValue] = state.medals.map { m in
            var o: [String: WireValue] = [
                "id": .string(m.id),
                "at": .string(journal.days.day(containing: Date(timeIntervalSince1970: Double(m.atMs) / 1000)).text),
            ]
            if let d = m.detail { o["detail"] = .string(cut(d, 120)) }
            return .object(o)
        }
        let value = WireValue.object([
            "medals": .array(rows), "longestStreak": .number(Double(state.longestStreak)),
            "bestLevel": .number(Double(state.bestLevel)),
        ])
        return AttachedPart(.training, value, count: rows.count == 1 ? "1 medal" : "\(rows.count) medals")
    }

    // MARK: Helpers

    /// The block's week today is in, 1 to its last.
    static func week(of block: CoachState.TrainingBlock, today: DayKey) -> Int {
        guard let start = DayKey(parsing: block.start) else { return 1 }
        return min(max(start.days(to: today) / 7 + 1, 1), Int(block.weeks))
    }

    private static func same(_ a: String?, _ b: String) -> Bool {
        a?.trimmingCharacters(in: .whitespaces).lowercased() == b.trimmingCharacters(in: .whitespaces).lowercased()
    }

    static func section(of id: String) -> String { String(id.split(separator: ".").first ?? "") }

    /// The frozen `_answerText`: words, choices joined, a number, or Yes and No.
    static func answerText(_ a: CoachState.IntakeAnswer) -> String {
        if let t = a.text { return t }
        if let c = a.choices { return c.joined(separator: ", ") }
        switch a.number {
        case .int(let i)?: return "\(i)"
        case .double(let d)?: return d == d.rounded() ? "\(Int64(d))" : "\(d)"
        default: break
        }
        if let y = a.yes { return y ? "Yes" : "No" }
        return ""
    }

    static func weekdayName(_ day: DayKey, journal: JournalModel) -> String {
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][
            journal.days.weekday(day) - 1]
    }

    static func cut(_ s: String, _ n: Int) -> String { String(s.prefix(n)) }
}

extension WireValue {
    fileprivate var arrayCount: Int { if case .array(let a) = self { a.count } else { 0 } }
}

extension BreachKind {
    /// A breach whose measured value is a heart rate; it leaves the device only with the Health tick.
    var isHeart: Bool { self == .hrHigh || self == .hrLow || self == .hrStop }
}
