import Foundation
import Testing

@testable import Store

/// The coach state: vector 18's 199 reader cases, vector 21's frozen rewrite and vector 13's sealed document.
@Suite struct CoachStateVectors {
    @Test func readerTolerance() throws {
        let cases = try Fixtures.cases("18-reader-tolerance.json").filter { $0["reader"]?.string == "coachState" }
        #expect(cases.count == 199)
        for c in cases {
            let input = Data(try c.text("inputJson").utf8)
            let got = CoachState.decode(input).json
            #expect(.object(got) == c["parsed"], "\(c.name)")
            if let parsed = c["parsed"]?.object {
                #expect(JSON.encode(got) == JSON.encode(parsed), "\(c.name): written byte for byte")
            }
        }
    }

    @Test func frozenRewrite() throws {
        for c in try Fixtures.cases("21-coach-state-round-trip.json") {
            let input = Data(try c.text("inputJson").utf8)
            #expect(CoachState.decode(input).writable == (c["writable"] == .bool(true)), "\(c.name): writable")
            if let refused = c["refused"]?.string {
                #expect(throws: CoachState.Refusal(rawValue: refused)!, "\(c.name)") { try CoachState.rewrite(input) }
                continue
            }
            let once = try CoachState.rewrite(input)
            #expect(String(decoding: once, as: UTF8.self) == (try c.text("rewrittenJson")), "\(c.name): first rewrite")
            let twice = try CoachState.rewrite(once)
            #expect(String(decoding: twice, as: UTF8.self) == (try c.text("rewrittenAgainJson")), "\(c.name): second rewrite")
        }
    }

    @Test func sealedDocument() throws {
        let c = try #require(try Fixtures.cases("13-more-stored-documents.json").first { $0.name == "coachState-sealed" })
        let payload = try EnvelopeCase(c).openFile()
        #expect(payload == (try c.bytes("payloadB64")))
        let state = CoachState.decode(payload)
        #expect(.object(state.json) == c["parsed"])
        #expect(try state.encode() == payload)
    }

    @Test func notUTF8ReadsBlank() {
        #expect(CoachState.decode(Data([0x7B, 0xFF, 0x7D])) == CoachState())
        #expect(CoachState.decode(Data([0xEF, 0xBB, 0xBF] + Array("{\"rev\":3}".utf8))).rev == 3, "a leading BOM is dropped")
    }

    /// Every ported record type, written as Dart's `toJson` writes it, reads and writes back byte for byte.
    @Test func populatedStateRoundTrips() throws {
        let text = """
            {"v":6,"rev":9,"runsPlan":true,"seesHabits":true,"habitsWords":2,"seesCalendar":true,"seesMood":true,\
            "moodWords":1,"weeks":[{"weekStart":"2026-11-02","sessions":[],"setAt":1793655600000,"why":"Lighter week"}],\
            "memory":[{"id":"m1","note":"Knee niggle","topic":"injury","at":1793655600000}],"nextMemory":2,\
            "intake":{"answers":{"goals.main":{"at":1793655600000,"text":"Run a 5k"},\
            "body.weight":{"at":1793655600000,"number":72.0},"c1":{"at":1793655600000,"yes":false},\
            "kit.gymKit":{"at":1793655600000,"skipped":true}},\
            "history":{"now.energy":[{"at":1793655600000,"number":3}],"now.sleep":[]},\
            "coachQuestions":[{"id":"c1","section":"health","kind":"yesNo","text":"Any pain?"},\
            {"id":"c2","section":"now","kind":"scale","text":"Energy?","low":1,"high":5,"lowWord":"Flat","highWord":"Wired"},\
            {"id":"c3","section":"diet","kind":"choice","text":"Breakfast?","choices":["Yes","No"]},\
            {"id":"c4","section":"body","kind":"number","text":"Waist?","low":40,"high":200,"unit":"cm"}],\
            "nextCoachQuestion":5,"finishedAt":1793655600000,"reaskedAt":1793655600001,\
            "stale":{"goals.main":1793655600002}},\
            "ledger":[{"ref":"2026-11-03/1","closedAt":1793655600000,"skip":"excused","skipWhy":"Ill",\
            "writtenOffAt":1793655600001,"writeOffWhy":"Let go","miss":"light"},\
            {"ref":"2026-11-04/12","closedAt":1793655600000}],"closedThrough":"2026-11-04",\
            "medals":[{"id":"streak-4","at":1793655600000,"detail":"Four weeks"},{"id":"pb-squat","at":1793655600000}],\
            "verdicts":[{"week":"2026-11-02","grade":"B","at":1793655600000,"messageId":"msg-1"}],\
            "commendations":[{"week":"2026-11-02","title":"Iron will","at":1793655600000}],\
            "longestStreak":5,"bestLevel":7,\
            "meals":[{"day":"2026-11-02","time":"08:30","text":"Porridge","proteinG":12,"kcal":350,"at":1793655600000}],\
            "purchases":[],"nextPurchase":1,\
            "checkIns":[{"at":1793655600000,"topic":"week","text":"How was it?"},{"at":1793655600001,"topic":"food"}],\
            "moves":[{"from":"2026-11-03/1","to":"2026-11-05/2","at":1793655600000}],\
            "lastContactAt":1793655600000,"takenOverAt":1793655500000,"quietNotice":"Back on Monday.","nextUndo":3,\
            "workouts":[{"id":"w1","start":1793655600000,"minutes":45,"activity":"swimming","km":1.25,"avgHr":130,\
            "credit":"counts","creditRef":"2026-11-03/1"},{"id":"w2","start":1793655600000,"minutes":20,"activity":"walking"}],\
            "nextWorkout":3,"commitments":[{"id":"k1","what":"Three runs","made":1793655600000,"by":"2026-11-08",\
            "measure":"sessions","target":3,"status":"kept","have":3,"settledOn":"2026-11-07"}],"nextCommitment":2,\
            "retestResults":[{"retest":"t1","title":"5k time","measure":"minutes","day":"2026-11-06","value":31.5,\
            "at":1793655600000}],"nextRetest":2,\
            "album":[{"id":"f1","doc":"photo-1","at":1793655600000,"kind":"label","note":"Oat label"}],"nextPhoto":2,\
            "unshared":["Vice-1","vice-2"]}
            """
        let bytes = Data(text.utf8)
        let state = CoachState.decode(bytes)
        #expect(state.carried.isEmpty)
        #expect(try state.encode() == bytes)
    }

    @Test func dartNormalisesOnRead() throws {
        let text = """
            {"workouts":[{"id":"w1","start":1,"minutes":5,"activity":"run","km":2.346},\
            {"id":"w2","start":1,"minutes":5,"activity":"run","km":3}],\
            "moves":[{"from":"2026-11-03/01","to":"2026-11-05/2","at":0}],\
            "retestResults":[{"retest":"t1","title":"Reps","measure":"reps","day":"2026-11-06","value":12,"at":1}],\
            "memory":[{"id":"m١","note":"x","topic":"body","at":1}],\
            "unshared":["b","a","b"]}
            """
        let o = CoachState.decode(Data(text.utf8)).json
        #expect(o["workouts"] == .array([
            .object(JSONObject(["id": .string("w1"), "start": .int(1), "minutes": .int(5), "activity": .string("run"), "km": .double(2.35)])),
            .object(JSONObject(["id": .string("w2"), "start": .int(1), "minutes": .int(5), "activity": .string("run"), "km": .double(3)])),
        ]))
        #expect(o["moves"]?.array?.first?.object?["from"] == .string("2026-11-03/1"))
        #expect(o["retestResults"]?.array?.first?.object?["value"] == .double(12))
        #expect(o["memory"] == .array([]), "an Arabic-Indic digit is not Dart's \\d")
        #expect(o["unshared"] == .array([.string("a"), .string("b")]))
    }

    /// Records this build does not read as Dart does are shown but never written back.
    @Test func carriedRecordsRefuseTheRewrite() throws {
        let text = """
            {"v":6,"rev":1,"foods":[{"name":"Oats","unit":"g","at":1,"per100":{"kcal":380}}],\
            "usuals":{"vice-1":{"food":"Oats","amount":40,"unit":"g","at":1},"vice-2":{"food":"Oats"}}}
            """
        let state = CoachState.decode(Data(text.utf8))
        #expect(state.carried == ["foods", "usuals"])
        #expect(state.usuals.keys == ["vice-1"])
        #expect(throws: CoachState.Refusal.unported) { try CoachState.rewrite(Data(text.utf8)) }
    }
}
