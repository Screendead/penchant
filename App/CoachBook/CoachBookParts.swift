import CoachPhone
import Engine
import Foundation
import Store

/// What the coach keeps of its own, given back to it with every talk turn (the frozen request's `memory`, `commitments`,
/// `checkIns`, purchases and verdicts), under the Training tick.
@MainActor enum CoachBookParts {
    /// How far back a settled commitment and training outside the plan are still told.
    static let settledDays = 7, workoutDays = 28

    private static func day(_ ms: Int64, _ journal: JournalModel) -> WireValue {
        .string(journal.days.day(containing: Date(timeIntervalSince1970: Double(ms) / 1000)).text)
    }

    /// Its notes, newest first. One about food goes only with Food ticked too.
    static func remembered(_ journal: JournalModel) -> AttachedPart? {
        let notes = Array(journal.coachState.memory.reversed())
        guard !notes.isEmpty else { return nil }
        let rows = notes.map { n in
            WireValue.object(["id": .string(n.id), "topic": .string(n.topic.rawValue), "note": .string(n.note), "day": day(n.atMs, journal)])
        }
        return AttachedPart(
            .training, .array(rows), count: TalkParts.counted(rows.count, "thing it remembers", "things it remembers"),
            rows: .init(
                areas: notes.map { $0.topic == .food ? [.training, .food] : [.training] }, one: "thing it remembers", many: "things it remembers"))
    }

    /// What it has said and set: commitments as they stand, check-ins, suggestions, its last grades and praise, the week it
    /// has still to grade. A commitment's count is the app's own, workouts outside the plan among it.
    static func book(_ journal: JournalModel) -> AttachedPart? {
        let state = journal.coachState, days = journal.days, today = journal.today
        let now = journal.clock(), nowMs = Int64(now.timeIntervalSince1970 * 1000)
        let logs = journal.sessionLogs.filter { !$0.isSnack }.map { logFact($0, days: days, today: today) }
        let workouts = unloggedWorkouts(state, logs)
        let done = logs + creditFacts(state, days: days)
        var o: [String: WireValue] = [:]
        let lately = today.adding(days: -settledDays).text
        o["commitments"] = rows(state.commitments.filter { $0.status == .open || ($0.settledOn ?? $0.by) >= lately }) { c in
            let stands = commitmentStatus(c, done, workouts, now: now, days: days)
            return [
                "id": .string(c.id), "what": .string(c.what), "by": .string(c.by), "measure": .string(c.measure.rawValue),
                "target": .number(Double(c.target)), "have": .number(Double(stands.have)), "status": .string(stands.status.rawValue),
            ]
        }
        o["checkIns"] = rows(state.checkIns) { c in
            var row: [String: WireValue] = [
                "at": TalkParts.local(Date(timeIntervalSince1970: Double(c.atMs) / 1000), journal), "ms": .number(Double(c.atMs)),
                "topic": .string(c.topic.rawValue), "due": .bool(c.atMs <= nowMs),
            ]
            row["text"] = c.text.map(WireValue.string)
            return row
        }
        let monday = days.start(of: today.monday)
        o["purchases"] = rows(state.purchases.suffix(8)) { p in
            [
                "id": .string(p.id), "item": .string(p.suggestion.item), "status": .string(p.status.rawValue), "day": day(p.atMs, journal),
                "thisWeek": .bool(Date(timeIntervalSince1970: Double(p.atMs) / 1000) >= monday),
            ]
        }
        o["grades"] = rows(state.verdicts.suffix(6)) { ["week": .string($0.week), "grade": .string($0.grade.rawValue)] }
        o["praise"] = rows(state.commendations.suffix(4)) { ["week": .string($0.week), "title": .string($0.title)] }
        o["weekToGrade"] = CoachOpens.weekToGrade(journal).map { .string($0.text) }
        guard !o.isEmpty else { return nil }
        return AttachedPart(.training, .object(o), count: "what your coach keeps")
    }

    /// Training outside the plan, which Health recorded, so under its tick.
    static func outsideTraining(_ journal: JournalModel) -> AttachedPart? {
        let logs = journal.sessionLogs.filter { !$0.isSnack }.map { logFact($0, days: journal.days, today: journal.today) }
        let since = journal.today.adding(days: -workoutDays)
        let recent = outsideWorkouts(journal.coachState, logs)
            .filter { journal.days.day(containing: Date(timeIntervalSince1970: Double($0.startMs) / 1000)) >= since }
        let value = rows(recent) { w in
            var row: [String: WireValue] = [
                "id": .string(w.id), "day": day(w.startMs, journal), "activity": .string(w.activity), "minutes": .number(Double(w.minutes)),
            ]
            row["km"] = w.km.map(WireValue.number)
            row["credit"] = w.credit.map { .string($0.rawValue) }
            return row
        }
        return value.map { AttachedPart(.health, $0, count: TalkParts.counted(recent.count, "workout", "workouts")) }
    }

    private static func rows<T>(_ all: some Collection<T>, _ row: (T) -> [String: WireValue]) -> WireValue? {
        all.isEmpty ? nil : .array(all.map { .object(row($0)) })
    }
}
