import Foundation
import Testing
import Wire

// 26-live-to-watch.json: today's sessions, a start and cues. Each case's text must be read by the Watch's model as
// the recorded value, and the model built from the case's input must encode to that value.

private func planned(_ s: WireJSON, stop: Int32?) throws -> TrainToday.Planned {
    let at = try local(s["at"]?.string)
    // ScheduledSession.id: the session's day and its plan key.
    let key = try #require(s["key"]?.string)
    let id = s["id"]?.string ?? "\(wireDayKey(at, london))_\(key)"
    return TrainToday.Planned(
        id: id, title: try #require(s["title"]?.string), kind: try #require(s["kind"]?.string),
        minutes: try #require(s["minutes"]?.int32), at: at, stop: stop)
}

private func steps(_ json: WireJSON?) throws -> [TrainStep] {
    try (json?.list ?? []).map { s in
        TrainStep(
            s: try #require(s["step"]?.string), title: try #require(s["title"]?.string), label: s["label"]?.string,
            secs: s["seconds"]?.int32, lead: s["lead"]?.int32 ?? 0, set: s["set"]?.int32, sets: s["sets"]?.int32,
            soon: s["saySoon"]?.string, now: s["sayNow"]?.string)
    }
}

@Test func liveToWatchVectors() throws {
    let cases = try vectors("26-live-to-watch.json")
    #expect(cases.count == 14)
    for c in cases {
        let name = c["name"]?.string ?? "?"
        let input = try #require(c["input"])
        let wire = try #require(c["wire"])
        let value = wire["value"]
        switch c["kind"]?.string {
        case "today":
            let stop = input["stopBpm"]?.int32
            let built = TrainToday.build(
                try (input["sessions"]?.list ?? []).map { try planned($0, stop: stop) },
                now: try local(input["now"]?.string), cardio: try #require(input["cardio"]?.string),
                hrMax: input["hrMax"]?.int32, calendar: london)
            #expect(built.data.count <= TrainToday.maxBytes, "\(name)")
            if wire["loneSurrogate"] == .bool(true) {
                // The frozen app kept half a surrogate pair; the Watch refuses the whole list. The rebuild cuts one
                // unit earlier, and is otherwise the frozen text.
                #expect(TrainToday(data: try text(wire["text"])) == nil, "\(name)")
                let healed = try #require(wire["text"]?.string).replacingOccurrences(of: "\\ud83d", with: "")
                #expect(TrainToday(data: Data(healed.utf8)) == built, "\(name)")
                continue
            }
            let read = try #require(TrainToday(data: try text(wire["text"])), "\(name)")
            #expect(read == built, "\(name)")
            #expect(same(try tree(read), value), "\(name)")
            #expect(same(try tree(built), value), "\(name)")
        case "begin":
            let s = try planned(try #require(input["session"]), stop: nil)
            let built = LiveMessage.begin(
                id: s.id, title: s.title, kind: s.kind, ceiling: input["stopBpm"]?.int32, max: input["hrMax"]?.int32)
            let read = try #require(LiveMessage(data: try text(wire["text"])), "\(name)")
            #expect(read == built, "\(name)")
            #expect(same(try tree(built), value), "\(name)")
        case "cue":
            let q = try #require(input["cue"])
            let built = LiveMessage.cue(TrainCue.make(
                n: try #require(input["n"]?.int64), title: try #require(q["title"]?.string), label: q["label"]?.string,
                endsAtMs: q["endsAtMs"]?.int64, secondsLeft: q["secondsLeft"]?.int32,
                totalSeconds: q["totalSeconds"]?.int32, set: q["set"]?.int32, sets: q["sets"]?.int32,
                bpmLow: q["bpmLow"]?.int32, bpmHigh: q["bpmHigh"]?.int32, next: q["next"]?.string,
                paused: q["paused"]?.bool ?? false, step: q["step"]?.string, sayNow: q["sayNow"]?.string,
                ahead: try steps(q["ahead"]), more: q["more"]?.bool ?? false, taps: q["taps"]?.bool ?? true))
            let read = try #require(LiveMessage(data: try text(wire["text"])), "\(name)")
            #expect(read == built, "\(name)")
            #expect(same(try tree(built), value), "\(name)")
        default:
            Issue.record("unknown kind in \(name)")
        }
    }
}
