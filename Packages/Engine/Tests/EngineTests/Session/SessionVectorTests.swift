import Foundation
import Testing

// Store has a `StepBounds` of its own (the stored shape); these tests mean the engine's.
import enum Store.BreachKind
import enum Store.CardioActivity
import enum Store.JSONValue
import struct Store.JSONObject
import enum Store.SessionKind

@testable import Engine

// fixtures/known-answers/30-session-engine.json, made by the frozen app (README, "Session engine and foods").

private let cases: [JSONObject] = ((try? TrainingVectors.load("30-session-engine")) ?? []).compactMap(\.object)

private func part(_ name: String) -> [JSONObject] { cases.filter { $0["part"]?.string == name } }

private func block(_ v: JSONValue?) throws -> (Block, StepBounds?) {
    let o = try #require(v?.object)
    let t = try #require(o["target"]?.object)
    let type: TargetType =
        switch t["type"]?.string {
        case "hrPctMax": .hrPctMax
        case "rpe": .rpe
        case "rir": .rir
        default: .none
        }
    var b = Block(name: o["name"]?.string ?? "")
    b.seconds = o["seconds"]?.int.map(Int.init)
    b.sets = o["sets"]?.int.map(Int.init)
    b.reps = o["reps"]?.string
    b.restSeconds = o["restSeconds"]?.int.map(Int.init)
    b.kg = o["kg"]?.number
    b.variant = o["variant"]?.string
    b.target = Target(type, t["low"]?.number ?? 0, t["high"]?.number ?? 0)
    return (b, try o["bounds"].map(stepBounds))
}

private func range(_ v: JSONValue?) -> BoundRange? {
    guard let o = v?.object else { return nil }
    return BoundRange(low: o["low"]?.number, high: o["high"]?.number)
}

private func stepBounds(_ v: JSONValue) throws -> StepBounds {
    let o = try #require(v.object)
    return StepBounds(hr: range(o["hr"]), kg: range(o["kg"]), reps: range(o["reps"]))
}

private func kind(_ v: JSONValue?) throws -> StepKind { try #require(StepKind(rawValue: v?.string ?? "")) }

private func live(_ v: JSONValue?) throws -> LiveBounds {
    let o = try #require(v?.object)
    return LiveBounds(kind: try kind(o["kind"]), hr: range(o["hr"]), kg: range(o["kg"]), reps: range(o["reps"]))
}

private func rangeJSON(_ r: BoundRange?) -> JSONValue? {
    guard let r else { return nil }
    var o = JSONObject()
    if let l = r.low { o["low"] = .double(l) }
    if let h = r.high { o["high"] = .double(h) }
    return .object(o)
}

private func boundsJSON(_ b: StepBounds?) -> JSONValue {
    guard let b else { return .null }
    var o = JSONObject()
    if let r = rangeJSON(b.hr) { o["hr"] = r }
    if let r = rangeJSON(b.kg) { o["kg"] = r }
    if let r = rangeJSON(b.reps) { o["reps"] = r }
    return .object(o)
}

private func liveJSON(_ b: LiveBounds) -> JSONValue {
    var o = JSONObject(["kind": .string(b.kind.rawValue)])
    if let r = rangeJSON(b.hr) { o["hr"] = r }
    if let r = rangeJSON(b.kg) { o["kg"] = r }
    if let r = rangeJSON(b.reps) { o["reps"] = r }
    return .object(o)
}

/// As `firstDifference`, with numbers compared by value: Dart writes a whole double as an integer.
func numericDifference(_ got: JSONValue, _ want: JSONValue, _ path: String = "") -> String? {
    switch (got, want) {
    case (.object(let g), .object(let w)):
        if Set(g.keys) != Set(w.keys) { return "\(path): keys \(g.keys) != \(w.keys)" }
        for k in w.keys {
            if let d = numericDifference(g[k]!, w[k]!, "\(path)/\(k)") { return d }
        }
        return nil
    case (.array(let g), .array(let w)):
        if g.count != w.count { return "\(path): \(g.count) items != \(w.count)" }
        for i in w.indices {
            if let d = numericDifference(g[i], w[i], "\(path)/\(i)") { return d }
        }
        return nil
    default:
        if let g = got.number, let w = want.number { return g == w ? nil : "\(path): \(g) != \(w)" }
        return got == want ? nil : "\(path): \(got) != \(want)"
    }
}

@Test func stepKindsMatchTheFrozenApp() throws {
    let all = part("stepKind")
    #expect(all.count == 143)
    for c in all {
        let (b, _) = try block(c["block"])
        let session = try #require(SessionKind(rawValue: c["session"]!.string!))
        let place = try #require(StepPlace(rawValue: c["place"]!.string!))
        let got = Bounds.stepKind(session: session, place: place, block: b, first: c["first"]!.bool!)
        #expect(got.rawValue == c["kind"]!.string!, "\(c["name"]!.string!)")
    }
}

@Test func defaultBoundsMatchTheFrozenApp() throws {
    let all = part("defaultBounds")
    #expect(all.count == 55)
    for c in all {
        let (b, _) = try block(c["block"])
        let got = Bounds.defaultBounds(
            b, try kind(c["kind"]), cardio: c["cardio"]!.bool!, pregnant: c["pregnant"]!.bool!,
            hrMeds: c["hrMeds"]!.bool!)
        let diff = numericDifference(boundsJSON(got), c["bounds"]!)
        #expect(diff == nil, "\(c["name"]!.string!)\(diff ?? "")")
    }
}

@Test func liveBoundsMatchTheFrozenApp() throws {
    let all = part("liveBounds")
    #expect(all.count == 41)
    for c in all {
        let (b, coach) = try block(c["block"])
        let got = Bounds.live(
            b, try kind(c["kind"]), coach: coach, hrMax: c["hrMax"]?.int.map(Int.init), cardio: c["cardio"]!.bool!,
            pregnant: c["pregnant"]!.bool!, hrMeds: c["hrMeds"]!.bool!)
        let diff = numericDifference(liveJSON(got), c["live"]!)
        #expect(diff == nil, "\(c["name"]!.string!)\(diff ?? "")")
    }
}

@Test func stopCeilingMatchesTheFrozenApp() throws {
    let all = part("stop")
    #expect(all.count == 41)
    for c in all {
        let name = c["name"]!.string!
        let hrMax = Int(c["hrMax"]!.int!)
        if let pregnant = c["pregnant"]?.bool {
            let hrMeds = c["hrMeds"]!.bool!
            let coach = c["hrStop"]?.int.map(Int.init)
            var plan = SessionPlan(key: "stop", kind: .easy, title: "Stop", minutes: 20)
            plan.hrStop = coach
            #expect(Bounds.hrStopPct(coach, pregnant: pregnant, hrMeds: hrMeds) == c["pct"]?.int.map(Int.init), "\(name)")
            #expect(
                Bounds.stopBpm(plan, hrMax: hrMax, pregnant: pregnant, hrMeds: hrMeds) == c["bpm"]?.int.map(Int.init),
                "\(name)")
        } else {
            #expect(Bounds.bpmOfPct(c["pct"]!.number!, hrMax) == Int(c["bpm"]!.int!), "\(name)")
        }
    }
}

@Test func playerStepsMatchTheFrozenApp() throws {
    let all = part("playerSteps")
    #expect(!all.isEmpty)
    for c in all {
        let name = c["name"]!.string!
        let cardio = try #require(CardioActivity(rawValue: c["cardio"]!.string!))
        let plans = weekSessions(Int(c["week"]!.int!), equipment: try equipment(c["equipment"]), cardio: cardio)
        let plan = try #require(plans.first { $0.key == c["key"]!.string! }, "\(name)")
        let hrMax = Int(c["hrMax"]!.int!)
        #expect(Bounds.stopBpm(plan, hrMax: hrMax) == c["stopBpm"]?.int.map(Int.init), "\(name)")
        let got = JSONValue.array(
            PlayerSteps.of(plan).map { s in
                var o = JSONObject([
                    "kind": .string(s.kind.rawValue), "section": .string(s.section),
                ])
                if let v = s.seconds { o["seconds"] = .int(Int64(v)) }
                if let v = s.set { o["set"] = .int(Int64(v)) }
                if let v = s.sets { o["sets"] = .int(Int64(v)) }
                if let v = s.side { o["side"] = .int(Int64(v)) }
                if let v = s.stepIndex { o["stepIndex"] = .int(Int64(v)) }
                o["slot"] = .int(Int64(s.slot))
                o["part"] = .int(Int64(s.part))
                o["round"] = .int(Int64(s.round))
                o["place"] = .string(s.place.rawValue)
                o["boundsKind"] = .string(s.boundsKind.rawValue)
                o["cardio"] = .bool(s.cardio)
                o["live"] = liveJSON(Bounds.live(s.block, s.boundsKind, hrMax: hrMax, cardio: s.cardio))
                return .object(o)
            })
        let diff = numericDifference(got, c["steps"]!)
        #expect(diff == nil, "\(name)\(diff ?? "")")
    }
}

private func breachJSON(_ b: Breach?) -> JSONValue {
    guard let b else { return .null }
    return .object(JSONObject([
        "kind": .string(b.kind.rawValue), "step": .int(Int64(b.step)), "value": .double(b.value),
        "low": b.low.map { .double($0) } ?? .null, "high": b.high.map { .double($0) } ?? .null,
        "count": .int(Int64(b.count)), "outsideMs": b.outsideMs.map { .int($0) } ?? .null,
    ]))
}

@Test func boundsWatchMatchesTheFrozenApp() throws {
    let all = part("watch")
    #expect(all.count == 19)
    for c in all {
        let name = c["name"]!.string!
        var w = BoundsWatch(stopBpm: c["stopBpm"]?.int.map(Int.init))
        var made: [Breach] = []
        // The rebuild's planned change (watch-and-system.md, "Live heart-rate bounds"): over a recovery step's high
        // end holds the rest on instead of breaking the range.
        let recoveryGate = name == "recovery-over-its-high-end"
        for (i, ev) in (c["events"]!.array!).enumerated() {
            let e = try #require(ev.object)
            let at = e["atMs"]!.int!
            var b: Breach?
            switch e["op"]!.string! {
            case "enter":
                w.enter(
                    Int(e["step"]!.int!), try live(e["bounds"]), round: Int(e["round"]!.int!),
                    leadIn: e["leadIn"]!.bool!, atMs: at)
            case "began": w.began(atMs: at)
            case "pause": w.pause(atMs: at)
            case "resume": w.resume(atMs: at)
            case "rangeMoved": w.rangeMoved(try live(e["bounds"]))
            case "reading": b = w.reading(bpm: Int(e["bpm"]!.int!), atMs: at)
            case "setDone": b = w.setDone(reps: e["reps"]?.int.map(Int.init), kg: e["kg"]?.number)
            case "setDoneAt":
                b = w.setDone(
                    at: Int(e["step"]!.int!), try live(e["bounds"]), reps: e["reps"]?.int.map(Int.init),
                    kg: e["kg"]?.number)
            case "loosen": w.loosen(made[Int(e["of"]!.int!)])
            case "retract": w.retract(made[Int(e["of"]!.int!)])
            case "watchStop": b = w.watchStop(bpm: Int(e["bpm"]!.int!), atMs: e["firedAtMs"]?.int)
            default: Issue.record("\(name): unknown op")
            }
            if let b { made.append(b) }
            if recoveryGate {
                #expect(b == nil, "\(name) event \(i)")
                continue
            }
            let diff = numericDifference(breachJSON(b), e["breach"]!)
            #expect(diff == nil, "\(name) event \(i)\(diff ?? "")")
            #expect(w.count == Int(e["count"]!.int!), "\(name) event \(i): count")
        }
        if !recoveryGate {
            let end: JSONValue = w.bounds.map(liveJSON) ?? .null
            let diff = numericDifference(end, c["boundsAtEnd"]!)
            #expect(diff == nil, "\(name) bounds at end\(diff ?? "")")
        }
    }
}

@Test func deviceAnswersMatchTheFrozenApp() throws {
    let all = part("deviceAnswers")
    #expect(all.count == 4)
    let start = Date(timeIntervalSince1970: 1_767_636_000)
    var plan = SessionPlan(key: "answers", kind: .easy, title: "Answers", minutes: 30)
    plan.groups = [BlockGroup(blocks: [Block(name: "Easy", seconds: 1800)])]
    for c in all {
        let name = c["name"]!.string!
        let kinds = try c["kinds"]!.array!.map { try #require(BreachKind(rawValue: $0.string ?? "")) }
        for (i, want) in c["answers"]!.array!.enumerated() {
            let w = try #require(want.object)
            // The device's counts are per kind, and a log keeps 8 breaches: each answer is read from a fresh run
            // given only the earlier breaches of its own kind.
            var run = SessionRun(id: "s", ref: nil, plan: plan, startedAt: start)
            let earlier = kinds[..<i].filter { $0 == kinds[i] }
            for k in earlier + [kinds[i]] {
                run.breach = HeldBreach(Breach(kind: k, step: 0, value: 150, count: 1), .asking, set: nil)
                run.deviceAnswer(.unreachable, start)
            }
            #expect(run.breaches.last?.verdict.rawValue == w["verdict"]!.string!, "\(name) answer \(i)")
            #expect(run.breaches.last?.by == .device, "\(name) answer \(i)")
            let rest = run.breach?.restUntil.map { Int($0.timeIntervalSince(start)) }
            #expect(rest == w["restSec"]?.int.map(Int.init), "\(name) answer \(i): rest")
        }
    }
}
