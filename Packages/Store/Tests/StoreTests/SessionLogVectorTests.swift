import Foundation
import Testing

@testable import Store

/// The training session reader against vectors 13 and 18, its snapshot against every table session in 14 and every
/// ledger entry in 17, then hand cases for the parts no vector reads whole (derived from the Dart, not recorded).
@Suite struct SessionLogVectors {
    static func object(_ text: String) throws -> JSONObject { try #require(try JSON.decode(Data(text.utf8)).object) }

    static func written(_ text: String) throws -> String? {
        SessionLog.read(id: "session-1", try object(text)).map { String(decoding: JSON.encode($0.json), as: UTF8.self) }
    }

    @Test func readerTolerance() throws {
        let cases = try Fixtures.cases("18-reader-tolerance.json").filter { $0["reader"]?.string == "trainingSession" }
        #expect(cases.count == 66)
        for c in cases {
            let input = try JSON.decode(Data(try c.text("inputJson").utf8))
            let got = input.object.flatMap { SessionLog.read(id: "session-1", $0)?.json }
            #expect((got.map(JSONValue.object) ?? .null) == c["parsed"], "\(c.name)")
        }
    }

    @Test func storedDocument() throws {
        let c = try #require(try Fixtures.cases("13-more-stored-documents.json").first { $0.name == "trainingSessions-sealed" })
        let e = try EnvelopeCase(c)
        try e.check()
        let plaintext = JSON.encode(try e.openFields())
        #expect(plaintext == (try c.bytes("jsonB64")))
        let opened = try #require(try JSON.decode(plaintext).object)
        let log = try #require(SessionLog.read(id: "session-1", opened))
        #expect(log.json == c["parsed"]?.object)
        #expect(JSON.encode(log.json) == plaintext, "written back byte for byte")
    }

    @Test func tableSnapshots() throws {
        var n = 0
        for c in try Fixtures.cases("14-training-programme.json") {
            for s in c["sessions"]?.array ?? [] {
                let snapshot = try #require(s.object?["snapshot"]?.object, "\(c.name)")
                #expect(SessionSnapshot.read(.object(snapshot))?.json == snapshot, "\(c.name) \(s.object?["key"] ?? .null)")
                n += 1
            }
        }
        #expect(n > 100)
    }

    @Test func ledgerEntries() throws {
        var n = 0
        for c in try Fixtures.cases("17-training-ledger.json") {
            for e in c["ledger"]?.array ?? [] {
                var stored = try #require(e.object)
                stored["status"] = nil  // the generator's, not the entry's
                #expect(LedgerEntry.read(.object(stored))?.json == stored, "\(c.name)")
                n += 1
            }
        }
        #expect(n > 10)
    }

    /// Every part present, as Dart writes it; the served step's bounds are the plan's, so the log drops them.
    static let full =
        #"{"sessionKey":"c-20261210-1","plannedFor":"2026-12-10","outcome":"partial","loggedAt":1797000000000,"effort":14,"feltAfter":"fine","note":"Knee niggle.","zone":"Europe/London","served":{"key":"c-20261210-1","minutes":30,"spec":{"kind":"strength","title":"Strength A","warmup":[{"variant":"mobility","seconds":300,"moves":[{"id":"cat-cow","seconds":150},{"id":"hip-circles","seconds":150}]}],"groups":[{"rounds":3,"steps":[{"variant":"goblet-squat","name":"Goblet squat","sets":3,"reps":"8–12","restSec":90,"zone":{"type":"rir","low":1,"high":3},"cue":"Chest up.","kg":12.5BOUNDS}]}],"cooldown":[{"variant":"walk-easy","seconds":300}],"why":"Legs today.","hrStop":95}},"ref":"2026-12-10/1","makesUp":"2026-12-08/2","results":[{"step":1,"reps":10,"kg":12.5},{"step":1,"reps":9,"kg":20.0},{"step":0,"seconds":300}],"hr":{"m":32,"a":121,"x":164,"b":2,"i":20,"o":3},"fb":{"e":4,"l":"right","s":[[1,"hard"]],"p":["knee"],"b":["time"],"n":"same"},"br":[{"kind":"hr_high","step":1,"value":171,"verdict":"rest","by":"device"},{"kind":"kg_low","step":1,"value":9.5,"verdict":"carry_on","by":"coach"}],"t0":1796998000000,"tl":[0,0,1,300,101,345,2,1500]}"#
    static let bounds = #","bounds":{"kg":{"low":10,"high":15.25},"reps":{"low":6,"high":14}}"#

    @Test func fullLogRoundTrips() throws {
        let expected = Self.full.replacingOccurrences(of: "BOUNDS", with: "")
        #expect(try Self.written(expected) == expected)
        #expect(try Self.written(Self.full.replacingOccurrences(of: "BOUNDS", with: Self.bounds)) == expected)
        let log = try #require(SessionLog.read(id: "s", try Self.object(Self.full.replacingOccurrences(of: "BOUNDS", with: Self.bounds))))
        #expect(log.served?.spec.groups[0].steps[0].bounds?.kg == BoundsRange(low: 10, high: 15.25))
        #expect(log.served?.spec.steps.count == 3)
    }

    /// Unknown keys stay on the model for a reseal; Dart's `toMap` drops them.
    @Test func unknownKeysKeptOffTheWrite() throws {
        let log = try #require(
            SessionLog.read(id: "s", try Self.object(#"{"sessionKey":"k","plannedFor":"2026-12-10","outcome":"done","zz":1}"#)))
        #expect(log.rest.keys == ["zz"])
        #expect(log.json["zz"] == nil)
    }

    @Test func partsDartRefusesOrTrims() throws {
        let base = #"{"sessionKey":"k","plannedFor":"2026-12-10","outcome":"done""#
        func check(_ extra: String, _ want: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            #expect(try Self.written(base + extra + "}") == base + want + "}", sourceLocation: sourceLocation)
        }
        // A ref with a trailing newline does not match Dart's `$`; a two-digit ordinal is kept as stored.
        try check(#","ref":"2026-12-10/1\n","makesUp":"2026-12-08/02""#, #","makesUp":"2026-12-08/02""#)
        try check(#","ref":"2026-02-30/1""#, "")
        // A variant id with a trailing newline refuses its step, and so the snapshot.
        try check(
            #","served":{"key":"k","minutes":5,"spec":{"kind":"walk","title":"W","groups":[{"steps":[{"variant":"walk\n","seconds":300}]}]}}"#,
            "")
        try check(
            #","served":{"key":"k","minutes":5,"spec":{"kind":"snack","title":"W","groups":[{"steps":[{"variant":"walk","seconds":300}]}]}}"#,
            "")
        // Reps with a trailing newline refuse the step; a bad why is absent; rounds null reads as 1; a padded title
        // and key are trimmed.
        try check(
            #","served":{"key":"k","minutes":5,"spec":{"kind":"strength","title":"S","groups":[{"steps":[{"variant":"squat","sets":3,"reps":"10\n"}]}]}}"#,
            "")
        try check(
            #","served":{"key":" k ","minutes":5,"spec":{"kind":"walk","title":" W ","groups":[{"rounds":null,"steps":[{"variant":"walk","seconds":300,"bounds":{"hr":{"low":60.0}}}]}],"why":7}}"#,
            #","served":{"key":"k","minutes":5,"spec":{"kind":"walk","title":"W","groups":[{"rounds":1,"steps":[{"variant":"walk","seconds":300}]}]}}"#)
        // Results and breaches take the first 24 and 8 before dropping what will not read.
        let bad = Array(repeating: #"{"step":99,"reps":1}"#, count: 24).joined(separator: ",")
        try check(#","results":[\#(bad),{"step":0,"reps":5}]"#, "")
        try check(#","results":[{"step":0,"reps":0,"kg":-1},{"step":0},{"step":19,"seconds":3600,"kg":7}]"#,
            #","results":[{"step":0,"reps":0},{"step":19,"kg":7.0,"seconds":3600}]"#)
        // Feedback: repeats dropped on write, a step exactly a pair, an empty form absent.
        try check(#","fb":{"s":[[1,"hard",0],[2,"easy"]],"p":["knee","knee","hip"]}"#, #","fb":{"s":[[2,"easy"]],"p":["knee","hip"]}"#)
        try check(#","fb":{"e":6,"l":"meh"}"#, "")
        // Heart: no targeted minutes written when none; refused when max is under avg or targeted passes minutes.
        try check(#","hr":{"m":30,"a":120,"x":150,"b":0}"#, #","hr":{"m":30,"a":120,"x":150}"#)
        try check(#","hr":{"m":30,"a":120,"x":110}"#, "")
        try check(#","hr":{"m":30,"a":120,"x":150,"b":20,"i":11}"#, "")
        // Breaches: a value rounded to two places, written as an int when whole.
        try check(#","br":[{"kind":"kg_high","step":2,"value":9.999,"verdict":"ease","by":"coach"},{"kind":"hr_low","step":2,"value":1001,"verdict":"ease","by":"coach"}]"#,
            #","br":[{"kind":"kg_high","step":2,"value":10,"verdict":"ease","by":"coach"}]"#)
        // Timeline: a bad pair is skipped and still takes its two places.
        try check(#","tl":[0,0,5,"x",120,10,101,20,7]"#, #","tl":[0,0,101,20]"#)
        // Note: kept untrimmed unless blank in Dart's trim.
        try check(#","note":" hi ","zone":" ""#, #","note":" hi ","zone":" ""#)
        try check(#","note":"\u00a0\ufeff""#, "")
        // An instant outside Dart's DateTime range reads as absent, the lowest Int64 included.
        try check(#","loggedAt":-9223372036854775808,"t0":8640000000000001"#, "")
    }

    @Test func ledgerEntryNormalisesItsRef() throws {
        let snapshot = #"{"key":"c-1","minutes":20,"spec":{"kind":"strength","title":"S","groups":[{"rounds":1,"steps":[{"variant":"squat","sets":3,"reps":"10","kg":20.0,"bounds":{"kg":{"low":17.5,"high":22.5}}}]}]}}"#
        let entry = try Self.object(#"{"ref":"2026-12-10/01","snapshot":\#(snapshot),"closedAt":5,"skip":"owed","writeOffWhy":"x","miss":"full"}"#)
        let written = try #require(LedgerEntry.read(.object(entry))?.json)
        #expect(String(decoding: JSON.encode(written), as: UTF8.self) == #"{"ref":"2026-12-10/1","snapshot":\#(snapshot),"closedAt":5,"skip":"owed"}"#)
    }

    /// Past 4000 bytes the timeline and breaches go, then the note is cut on a character boundary.
    @Test func oversizeLogIsFitted() throws {
        for unit in ["a", "é", "💪"] {
            let note = String(repeating: unit, count: 5000 / unit.utf8.count)
            let text = #"{"sessionKey":"k","plannedFor":"2026-12-10","outcome":"done","note":"\#(note)","br":[{"kind":"hr_high","step":1,"value":171,"verdict":"rest","by":"device"}],"t0":1,"tl":[0,0]}"#
            let json = try #require(SessionLog.read(id: "s", try Self.object(text))?.json)
            let size = JSON.encode(json).count
            #expect(size <= SessionLog.maxContentBytes && size > SessionLog.maxContentBytes - unit.utf8.count, "\(unit)")
            #expect(json.keys == ["sessionKey", "plannedFor", "outcome", "note"], "\(unit)")
            let cut = try #require(json["note"]?.string)
            #expect(note.hasPrefix(cut) && cut.count == cut.utf8.count / unit.utf8.count, "\(unit)")
        }
        // The served snapshot loses cues, names and why before the note is touched.
        let steps = (0..<8).map { _ in #"{"variant":"walk","name":"\#(String(repeating: "n", count: 60))","seconds":300,"cue":"\#(String(repeating: "c", count: 120))"}"# }
        let served = #"{"key":"k","minutes":5,"spec":{"kind":"walk","title":"W","groups":[{"rounds":1,"steps":[\#(steps.joined(separator: ","))]}],"why":"\#(String(repeating: "w", count: 300))"}}"#
        let text = #"{"sessionKey":"k","plannedFor":"2026-12-10","outcome":"done","note":"\#(String(repeating: "x", count: 3400))","served":\#(served)}"#
        let json = try #require(SessionLog.read(id: "s", try Self.object(text))?.json)
        #expect(JSON.encode(json).count <= SessionLog.maxContentBytes)
        #expect(json["note"]?.string?.count == 3400)
        let step = json["served"]?.object?["spec"]?.object?["groups"]?.array?[0].object?["steps"]?.array?[0].object
        #expect(step?.keys == ["variant", "seconds"])
        #expect(json["served"]?.object?["spec"]?.object?["why"] == nil)
    }
}
