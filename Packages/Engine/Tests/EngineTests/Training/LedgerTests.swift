import Foundation
import Store
import Testing

@testable import Engine

@Test func ledgerMatchesTheFrozenApp() throws {
    let cases = try TrainingVectors.load("17-training-ledger")
    #expect(cases.count == 6)
    let first = try #require(cases.first?.object)
    #expect(first["name"]?.string == "planned")

    // The plan every case closes is an output too: the table served from week 1 over 14 days.
    let p = try profile(first["profile"])
    var byDay: [(DayKey, [PlannedSession])] = []
    for s in upcoming(profile: p, logs: [], now: try localTime("2026-01-05T00:00"), count: 14, days: london) {
        guard let snap = snapshotOf(s.plan), let ref = SessionRef(parsing: s.ref) else { continue }
        let day = london.day(containing: s.at)
        if byDay.last?.0 == day {
            byDay[byDay.count - 1].1.append(PlannedSession(ref: ref, snapshot: snap))
        } else {
            byDay.append((day, [PlannedSession(ref: ref, snapshot: snap)]))
        }
    }
    let planned = JSONValue.object(JSONObject(entries: byDay.map { ($0.0.text, .array($0.1.map { $0.toJSON() })) }))
    let plannedDiff = firstDifference(planned, first["planned"]!)
    #expect(plannedDiff == nil, "planned\(plannedDiff ?? "")")
    func planFor(_ day: DayKey) -> [PlannedSession] { byDay.first { $0.0 == day }?.1 ?? [] }

    for c in cases.dropFirst() {
        let o = try #require(c.object)
        let name = o["name"]!.string!
        let state = try #require(o["state"]?.object)
        let ledger = try state["ledger"]!.array!.map { try #require(LedgerEntry(json: $0)) }
        let readBack = JSONValue.array(ledger.map { .object($0.toJSON()) })
        #expect(firstDifference(readBack, state["ledger"]!) == nil, "\(name): stored ledger reads back")
        var answers: [String: IntakeAnswer] = [:]
        for (id, choice) in state["intake"]?.object ?? JSONObject() {
            answers[id] = IntakeAnswer(choices: [choice.string!])
        }
        let logs = try o["logs"]!.array!.map { v -> LogFact in
            let l = try #require(v.object)
            return LogFact(
                day: try #require(DayKey(parsing: l["day"]!.string!)), key: l["key"]!.string!,
                outcome: try #require(SessionOutcome(rawValue: l["outcome"]!.string!)),
                ref: SessionRef(parsing: l["ref"]?.string), makesUp: SessionRef(parsing: l["makesUp"]?.string))
        }
        let out = closeDays(
            ledger: ledger, closedThrough: state["closedThrough"]?.string.flatMap(DayKey.init(parsing:)),
            miss: missCostFor(answers), planFor: planFor, now: try localTime(o["now"]!.string!),
            createdAt: try #require(DayKey(parsing: o["createdAt"]!.string!)), days: london)
        #expect((out.closedThrough?.text).map { JSONValue.string($0) } ?? .null == o["closedThrough"]!, "\(name): closedThrough")
        let index = LogIndex(logs)
        let got = JSONValue.array(
            out.ledger.map { e in
                var j = e.toJSON()
                j["status"] = .string(entryStatus(e, index).rawValue)
                return .object(j)
            })
        let diff = firstDifference(got, o["ledger"]!)
        #expect(diff == nil, "\(name): ledger\(diff ?? "")")
    }
}
