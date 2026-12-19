import Foundation
import Store

/// Five weeks of strength sessions on Monday, Wednesday and Friday, with the coach state's ledger, medals, two
/// weekly grades and a block, in the frozen app's stored shapes: what the Progress renders draw. The logs are
/// applied; the coach state's first write is returned for the caller's store to apply.
public enum SessionRecordSeed {
    public static func seed(_ runner: ActionRunner, uid: String, today: DayKey, now: Date, timeZone: TimeZone) async
        -> DocumentWrite?
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        func at(_ day: DayKey, _ minute: Int) -> Date {
            calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: minute / 60, minute: minute % 60))!
        }
        func ms(_ d: Date) -> Int64 { Int64(d.timeIntervalSince1970 * 1000) }
        let steps = [
            StepSpec(variant: "goblet-squat", name: "Goblet squat", sets: 3, reps: "8-12", restSec: 90),
            StepSpec(variant: "db-row", name: "Dumbbell row", sets: 3, reps: "8-12", restSec: 90),
            StepSpec(variant: "push-up", name: "Push-up", sets: 3, reps: "6-12", restSec: 60),
            StepSpec(variant: "plank", name: "Plank", sets: 2, restSec: 45, seconds: 40),
        ]
        let spec = SessionSpec(kind: .strength, title: "Strength A", groups: [GroupSpec(steps: steps)])
        // Monday of the week five weeks back.
        let weekday = (DayKey(year: 1970, month: 1, day: 1)!.days(to: today) + 3) % 7
        let start = today.adding(days: -weekday - 35)
        var ledger: [JSONValue] = []
        var n = 0
        var day = start
        while day < today {
            let dow = (DayKey(year: 1970, month: 1, day: 1)!.days(to: day) + 3) % 7
            if [0, 2, 4].contains(dow) {
                let ref = SessionRef(day: day.text, ordinal: 1)
                let snapshot = SessionSnapshot(key: "w\(n / 3 + 5)-str-a", spec: spec, minutes: 38)
                ledger.append(.object(LedgerEntry(ref: ref, snapshot: n == 10 ? snapshot : nil, closedAtMs: ms(at(day.adding(days: 1), 6 * 60))).json))
                // One Wednesday missed, and owed.
                if n != 10 {
                    let squat = SetLog(step: 0, reps: 10 + n % 3, kg: Double(12 + (n / 3) * 2))
                    let row = SetLog(step: 1, reps: 10, kg: Double(10 + (n / 4) * 2))
                    let push = SetLog(step: 2, reps: 8 + n / 3)
                    let plank = SetLog(step: 3, seconds: 30 + n * 2)
                    var results: [SetLog] = Array(repeating: squat, count: 3)
                    results += Array(repeating: row, count: 3)
                    results += Array(repeating: push, count: 3)
                    results += [plank, plank]
                    let t0 = at(day, 7 * 60 + 5)
                    let log = SessionLog(
                        id: "seed-session-\(n)", sessionKey: snapshot.key, plannedFor: day.text, outcome: n == 7 ? .partial : .done,
                        loggedAtMs: ms(t0.addingTimeInterval(41 * 60)), effort: 13, feltAfter: .good, zone: timeZone.identifier,
                        served: snapshot, ref: ref.description, results: results,
                        heart: SessionHeart(minutes: 41, avgBpm: 128, maxBpm: 161, below: 6, within: 30, above: 5),
                        feedback: SessionFeedback(enjoy: 4, load: .right), startedAtMs: ms(t0),
                        timeline: [StepMark(step: 0, atSec: 0), StepMark(step: 1, atSec: 660), StepMark(step: 2, atSec: 1320), StepMark(step: 3, atSec: 1980)])
                    if let write = try? Writes.createRecord(
                        .trainingSessions, id: log.id, ownerID: uid, createdAt: t0, content: log.json, sealer: runner.sealer)
                    {
                        try? await runner.journal.apply(write, action: "seed")
                    }
                }
                n += 1
            }
            day = day.adding(days: 1)
        }
        let first = ms(at(start, 8 * 60))
        let lastMonday = today.adding(days: -weekday - 7)
        let state = CoachState.read(
            .object(
                JSONObject([
                    "v": .int(CoachState.version), "ledger": .array(ledger), "closedThrough": .string(today.adding(days: -1).text),
                    "longestStreak": .int(2),
                    "medals": .array([
                        .object(JSONObject(["id": .string("first-session"), "at": .int(first)])),
                        .object(JSONObject(["id": .string("first-full-week"), "at": .int(first + 7 * 86_400_000)])),
                        .object(JSONObject(["id": .string("sessions-10"), "at": .int(first + 22 * 86_400_000)])),
                    ]),
                    "verdicts": .array([
                        .object(JSONObject(["week": .string(lastMonday.adding(days: -7).text), "grade": .string("A"), "at": .int(first + 14 * 86_400_000)])),
                        .object(JSONObject(["week": .string(lastMonday.text), "grade": .string("B"), "at": .int(first + 21 * 86_400_000)])),
                    ]),
                    "block": .object(JSONObject([
                        "start": .string(start.text), "weeks": .int(8), "goal": .string("Squat 20 kg for 12 by the re-test"),
                        "phases": .array([]), "retests": .array([]), "setAt": .int(first),
                    ])),
                ])))
        guard let plaintext = try? state.encode() else { return nil }
        return try? Writes.coachState(uid: uid, plaintext: plaintext, rev: 1, createdAt: now, sealer: runner.sealer)
    }
}
