import Foundation
import Store
import Testing

@testable import Engine

func sessionLog(_ v: JSONValue) throws -> SessionLog {
    let o = try #require(v.object)
    let day = try #require(DayKey(parsing: o["plannedFor"]!.string!))
    let key = o["sessionKey"]!.string!
    return SessionLog(
        id: "\(key)@\(day.text)", sessionKey: key, plannedFor: day.text,
        outcome: try #require(SessionOutcome(rawValue: o["outcome"]!.string!)),
        loggedAtMs: try o["loggedAt"]?.string.map { Int64((try localTime($0).timeIntervalSince1970 * 1000).rounded()) },
        feltAfter: o["feltAfter"]?.string.flatMap(Felt.init(rawValue:)),
        feltNextDay: o["feltNextDay"]?.string.flatMap(Felt.init(rawValue:)))
}

func logJSON(_ l: SessionLog) -> JSONValue {
    .object(
        JSONObject([
            "sessionKey": .string(l.sessionKey), "plannedFor": .string(l.plannedFor),
            "outcome": .string(l.outcome.rawValue), "loggedAt": l.loggedAt.map { .string(localText($0)) } ?? .null,
            "feltAfter": l.feltAfter.map { .string($0.rawValue) } ?? .null,
            "feltNextDay": l.feltNextDay.map { .string($0.rawValue) } ?? .null,
        ]))
}

@Test func replayMatchesTheFrozenApp() throws {
    let cases = try TrainingVectors.load("15-training-replay")
    #expect(cases.count == 17)
    for c in cases {
        let o = try #require(c.object)
        let name = o["name"]!.string!
        let p = try profile(o["profile"])
        let logs = try o["logs"]!.array!.map(sessionLog)
        let now = try localTime(o["now"]!.string!)
        let state = trainState(profile: p, logs: logs, now: now, days: london)
        #expect(state.week == Int(o["week"]!.int!), "\(name): week")
        #expect(state.lighterWeek == o["lighterWeek"]!.bool!, "\(name): lighter")
        #expect(logs.map { checkInVerdict($0).rawValue } == o["verdicts"]!.array!.map { $0.string! }, "\(name): verdicts")
        let awaiting = awaitingNextDayCheck(logs, now: now, days: london).map(logJSON) ?? .null
        #expect(firstDifference(awaiting, o["awaitingNextDayCheck"]!) == nil, "\(name): awaiting")
        let served = JSONValue.array(
            upcoming(profile: p, logs: logs, now: now, days: london).map { s in
                .object(
                    JSONObject([
                        "ref": s.ref.map { .string($0) } ?? .null, "at": .string(localText(s.at)),
                        "key": .string(s.plan.key), "swappedFrom": s.swappedFrom.map { .string($0.key) } ?? .null,
                    ]))
            })
        let diff = firstDifference(served, o["upcoming"]!)
        #expect(diff == nil, "\(name): upcoming\(diff ?? "")")
    }
}
