import Foundation
import Testing

@testable import Store

/// The coach state's nested records (a planned session's and a ledger entry's snapshot, purchases, undos, the
/// block, foods and usuals). Vectors 18 and 21 hold none of them populated, so apart from vector 17's snapshots
/// these are hand cases, each expected text derived from the Dart `toJson` on master, line by line.
@Suite struct CoachStateNestedRecords {
    private func encoded(_ v: JSONValue?) -> String { String(decoding: JSON.encode(v ?? .null), as: UTF8.self) }
    private func value(_ text: String) throws -> JSONValue { try JSON.decode(Data(text.utf8)) }

    /// Every nested record, written as Dart's `toJson` writes it, reads and writes back byte for byte, and the
    /// rewrite changes only `rev`.
    @Test func canonicalStateRoundTrips() throws {
        let text = #"""
            {"v":6,"rev":9,"runsPlan":true,"seesHabits":false,"weeks":[],"memory":[],"nextMemory":1,\#
            "intake":{"answers":{},"coachQuestions":[],"nextCoachQuestion":1},"ledger":[],"medals":[],"verdicts":[],\#
            "commendations":[],"longestStreak":0,"bestLevel":0,"meals":[],\#
            "purchases":[{"item":"Foam roller","why":"Tight calves after runs","basis":"Three notes about calf pain",\#
            "costLow":15,"costHigh":30,"currency":"GBP","url":"https://shop.example.com/roller?id=7","price":19.5,\#
            "id":"p1","at":1793655600000,"status":"bought"},\#
            {"item":"Running socks","why":"Blisters twice this month","basis":"Two notes about blisters","costLow":5,\#
            "costHigh":12,"currency":"EUR","id":"p2","at":1793655600001,"status":"open"}],"nextPurchase":3,\#
            "checkIns":[],"moves":[],\#
            "undos":[{"id":"u1","at":1793655600000,"until":1793742000000,"summary":"Logged porridge",\#
            "changes":{"nextPurchase":{"was":1,"now":2}},\#
            "meal":{"doc":"meal-1","createdAt":1793655600000,"was":{"v":1,"day":"2026-11-02","time":"08:30",\#
            "text":"Porridge","items":[{"name":"Oats","amount":40,"unit":"g","est":true,\#
            "nutrients":{"kcal":150,"proteinG":5.5}}],"at":1793655600000},"now":"bWFyaw",\#
            "entries":[{"was":{"id":"e1","habit":"vice-1","quantity":1,"amount":1.5,"at":1793655600000,\#
            "content":{"triggers":["tired"],"urge":3,"note":"Late"}}}]},\#
            "logged":{"entries":[{"now":{"id":"e2","habit":"vice-1","quantity":2,"at":1793655600000}}],\#
            "taps":[{"doc":"meal-2","createdAt":1793655600000,"was":{"v":1,"day":"2026-11-02","text":"Coffee",\#
            "items":[],"at":1793655600000,"via":"tap"}}]},"took":["e3","e4"]},\#
            {"id":"u2","at":1,"until":2,"summary":"Moved Strength A to Thursday",\#
            "changes":{"moves":{"add":[{"from":"2026-11-03/1","to":"2026-11-05/1","at":1}],"drop":[]}}}],\#
            "nextUndo":3,"workouts":[],"nextWorkout":1,"commitments":[],"nextCommitment":1,\#
            "block":{"start":"2026-11-02","weeks":8,"goal":"Run 5 km without stopping",\#
            "phases":[{"weeks":4,"name":"Base","focus":"Easy walk-runs"},{"weeks":4,"name":"Build","focus":"Longer runs"}],\#
            "retests":[{"id":"t1","day":"2026-11-30","title":"Timed 5 km walk-run","measure":"minutes"},\#
            {"day":"2026-12-28","title":"Goblet squat 5-rep max","measure":"kg"}],"setAt":1793655600000},\#
            "foods":[{"name":"Oats","brand":"Acme","unit":"g","per100":{"kcal":380,"proteinG":13.5},"serving":40,\#
            "pack":1000,"source":"label","at":1793655600000,"photo":"f1",\#
            "counts":{"size":40,"habits":[{"habit":"vice-1","amount":0.5}]}},\#
            {"name":"Chilli","unit":"g","per100":{"kcal":120},"source":"estimate","at":1793655600001,\#
            "batch":{"items":[{"name":"Beef mince","amount":500,"unit":"g"},{"name":"Kidney beans","amount":1,\#
            "unit":"pack"}],"madeG":1450.5,"servings":6}}],\#
            "usuals":{"vice-1":{"food":"Oats","amount":40,"unit":"g","at":1793655600000},\#
            "vice-2":{"food":"Chilli","amount":1.5,"unit":"serving","at":1793655600000}}}
            """#
        let bytes = Data(text.utf8)
        let state = CoachState.decode(bytes)
        #expect(state.purchases.count == 2 && state.undos.count == 2 && state.foods.count == 2)
        #expect(state.usuals.map(\.habit) == ["vice-1", "vice-2"])
        #expect(String(decoding: try state.encode(), as: UTF8.self) == text)
        let rewritten = String(decoding: try CoachState.rewrite(bytes), as: UTF8.self)
        #expect(rewritten == text.replacingOccurrences(of: #""rev":9"#, with: #""rev":10"#))
    }

    /// Vector 17's planned sessions and ledger entries, each Dart's own `toJson`: each reads and writes back byte
    /// for byte, and a state holding them rewrites with only `rev` changed.
    @Test func vector17SnapshotsRoundTrip() throws {
        let cases = try Fixtures.cases("17-training-ledger.json")
        var planned = [JSONValue]()
        for (_, day) in try #require(cases.first(where: { $0.name == "planned" })?["planned"]?.object) {
            planned += day.array ?? []
        }
        #expect(planned.count > 10)
        for p in planned {
            #expect(encoded(CoachState.PlannedSession.read(p).map { .object($0.json) }) == encoded(p))
        }
        var ledger = [JSONValue]()
        for c in cases { ledger += c["ledger"]?.array ?? [] }
        #expect(ledger.contains { $0.object?["snapshot"] != nil })
        for e in ledger {
            // `status` is the case's `entryStatus` beside the entry, not a field of it.
            let entry = JSONValue.object(without(try #require(e.object), ["status"]))
            #expect(encoded(CoachState.LedgerEntry.read(e).map { .object($0.json) }) == encoded(entry), "\(refOf(e))")
        }
        var state = JSONObject()
        state["v"] = .int(6)
        state["rev"] = .int(1)
        state["weeks"] = .array([
            .object(JSONObject(["weekStart": .string("2026-01-05"), "sessions": .array(Array(planned.prefix(14))),
                                "setAt": .int(1)]))
        ])
        state["ledger"] = .array(ledger)
        let bytes = JSON.encode(.object(CoachState.decode(JSON.encode(.object(state))).json))
        let once = try CoachState.rewrite(bytes)
        #expect(CoachState.decode(once).weeks.first?.sessions.count == 14)
        #expect(CoachState.decode(once).ledger.count == ledger.count)
        #expect(
            String(decoding: once, as: UTF8.self)
                == String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: #""rev":1,"#, with: #""rev":2,"#))
    }

    private func refOf(_ e: JSONValue) -> String { e.object?["ref"]?.string ?? "?" }

    @Test func snapshotsNormalise() throws {
        let fixture = try Fixtures.cases("17-training-ledger.json")
        let planned = try #require(fixture.first(where: { $0.name == "planned" })?["planned"]?.object)
        let day = try #require(Array(planned).first?.value.array)
        let first = try #require(day.first?.object?["snapshot"]?.object)
        var bad = first
        var spec = try #require(bad["spec"]?.object)
        var groups = try #require(spec["groups"]?.array)
        var group = try #require(groups[0].object)
        var steps = try #require(group["steps"]?.array)
        var step = try #require(steps[0].object)
        step["kg"] = .string("heavy")
        steps[0] = .object(step)
        group["steps"] = .array(steps)
        groups[0] = .object(group)
        spec["groups"] = .array(groups)
        bad["spec"] = .object(spec)
        bad["extra"] = .bool(true)
        let noSpec = JSONObject(["key": .string("k"), "minutes": .int(10)])
        var input = JSONObject()
        input["weeks"] = .array([
            .object(JSONObject([
                "weekStart": .string("2026-11-02"), "setAt": .int(1),
                "sessions": .array([
                    .object(JSONObject(["ref": .string("2026-11-03/1"), "snapshot": .object(bad)])),
                    .object(JSONObject(["ref": .string("2026-11-04/1"), "snapshot": .object(noSpec)])),
                ]),
            ]))
        ])
        input["ledger"] = .array([
            .object(JSONObject(["ref": .string("2026-11-03/1"), "snapshot": .object(noSpec), "closedAt": .int(5)]))
        ])
        let o = CoachState.decode(JSON.encode(.object(input))).json
        let sessions = o["weeks"]?.array?.first?.object?["sessions"]?.array ?? []
        #expect(sessions.count == 1, "a snapshot without a spec drops the planned session")
        #expect(
            encoded(sessions.first?.object?["snapshot"]) == encoded(.object(first)),
            "a load that does not read is dropped, the step kept; an unknown key is dropped")
        #expect(encoded(o["ledger"]) == #"[{"ref":"2026-11-03/1","closedAt":5}]"#, "a ledger entry keeps no unread snapshot")
    }

    @Test func purchasesNormalise() throws {
        let base = JSONObject([
            "item": .string("Foam roller"), "why": .string("Tight calves"), "basis": .string("Calf notes"),
            "costLow": .int(15), "costHigh": .int(30), "currency": .string("GBP"), "at": .int(5),
        ])
        func p(_ id: String, _ extra: [String: JSONValue] = [:]) -> JSONValue {
            var o = base
            o["id"] = .string(id)
            for (k, v) in extra.sorted(by: { $0.key < $1.key }) { o[k] = v }
            return .object(o)
        }
        let input: [JSONValue] = [
            p("p1", ["type": .string("notify"), "price": .int(12), "url": .null, "extra": .bool(true)]),
            p("p2", ["why": .string("See WWW.example.com")]),
            p("p3", ["url": .string("http://a.example.com")]),
            p("p4", ["url": .string("https://example")]),
            p("p5", ["url": .string("https://a/b.c")]),
            p("p6", ["url": .string("https://a.b\u{00A0}c")]),
            p("p7", ["url": .string("https://a.b\u{2028}c")]),
            p("p8", ["costLow": .int(31)]),
            p("p9", ["currency": .string("gbp")]),
            p("p10", ["price": .int(-1)]),
            p("p11", ["price": .string("12")]),
            p("p12", ["item": .string("HTTPS://x.y")]),
            p("p13", ["url": .string("https://.x")]),
            p("p1\u{0661}"),
            p("p14", ["price": .null, "status": .string("declined"), "url": .string("https://a..")]),
            p("p15", ["status": .string("lost"), "url": .string("https://a.b/c d")]),
            p("p16", ["status": .string("lost"), "url": .string("https://a.b/c.d?e=f")]),
        ]
        let o = CoachState.decode(JSON.encode(.object(JSONObject(["purchases": .array(input)])))).json
        let head = #"{"item":"Foam roller","why":"Tight calves","basis":"Calf notes","costLow":15,"costHigh":30,"currency":"GBP""#
        let expected =
            "[\(head),\"price\":12.0,\"id\":\"p1\",\"at\":5,\"status\":\"open\"},"
            + "\(head),\"url\":\"https://a..\",\"id\":\"p14\",\"at\":5,\"status\":\"declined\"},"
            + "\(head),\"url\":\"https://a.b/c.d?e=f\",\"id\":\"p16\",\"at\":5,\"status\":\"open\"}]"
        #expect(encoded(o["purchases"]) == expected)
    }

    @Test func undosNormalise() throws {
        let took = (1...14).map { "\"e\($0)\"" }.joined(separator: ",")
        let text = #"""
            {"undos":[\#
            {"id":"u1","at":1,"until":2,"summary":"Logged a coffee","changes":{},"took":[\#(took)]},\#
            {"id":"u2","at":1,"until":2,"summary":"Nothing","changes":{}},\#
            {"id":"u3","at":1,"until":2,"summary":"Bad meal","changes":{"a":1},"meal":{"createdAt":1}},\#
            {"id":"u4","at":1,"until":2,"summary":"Null meal","changes":{"a":1},"meal":null,"logged":null},\#
            {"id":"u5","at":1,"until":2,"summary":"Bad was","changes":{"a":1},\#
            "meal":{"doc":"m1","createdAt":1,"was":{"day":"2026-11-02","at":1}}},\#
            {"id":"u6","at":1,"until":2,"summary":"Changes a list","changes":[],"took":["e1"]},\#
            {"id":"u7","at":1,"until":2,"summary":"Logged two","changes":{},\#
            "meal":{"doc":"m1","createdAt":1,"was":null,"now":"mark","taps":[]},\#
            "logged":{"entries":[{"was":{"id":"e1","habit":"h","quantity":1,"at":1,"content":{"note":"x","secret":"y"}},\#
            "now":{"id":"e1","habit":"h","quantity":2,"amount":2.0,"at":1,"content":{"note":"x"}}},{"was":{"id":"e9"}}],\#
            "taps":[{"doc":"t1","createdAt":1}],"extra":1}},\#
            {"id":"u8","at":1,"until":2,"summary":" Took a tap ","changes":{},\#
            "logged":{"taps":[{"doc":"t1","createdAt":1,"was":{"day":"2026-11-02","text":"Tea","at":1,"items":"x"}}]}}\#
            ]}
            """#
        let o = CoachState.decode(Data(text.utf8)).json
        let kept = (1...12).map { "\"e\($0)\"" }.joined(separator: ",")
        let expected = #"""
            [{"id":"u1","at":1,"until":2,"summary":"Logged a coffee","changes":{},"took":[\#(kept)]},\#
            {"id":"u4","at":1,"until":2,"summary":"Null meal","changes":{"a":1}},\#
            {"id":"u7","at":1,"until":2,"summary":"Logged two","changes":{},\#
            "meal":{"doc":"m1","createdAt":1,"now":"mark"},\#
            "logged":{"entries":[{"was":{"id":"e1","habit":"h","quantity":1,"at":1,"content":{"triggers":[],"note":"x"}},\#
            "now":{"id":"e1","habit":"h","quantity":2,"amount":2,"at":1}}]}},\#
            {"id":"u8","at":1,"until":2,"summary":"Took a tap","changes":{},\#
            "logged":{"taps":[{"doc":"t1","createdAt":1,"was":{"v":1,"day":"2026-11-02","text":"Tea","items":[],"at":1}}]}}]
            """#
        #expect(encoded(o["undos"]) == expected)
    }

    @Test func blockNormalises() throws {
        let phases = (0...7).map { #"{"weeks":\#($0),"name":"P\#($0)","focus":"F"}"# }.joined(separator: ",")
        let text = #"""
            {"block":{"start":"2026-11-02","weeks":8,"goal":"Five k","phases":[\#(phases)],"retests":[\#
            {"id":"x1","day":"2026-11-30","title":"A","measure":"km"},\#
            {"id":null,"day":"2026-11-30","title":"B","measure":"km"},\#
            {"id":"t2","day":"2026-11-30","title":"C","measure":"reps"},\#
            {"day":"2026-11-30","title":"D","measure":"miles"}],"setAt":1,"extra":1}}
            """#
        let o = CoachState.decode(Data(text.utf8)).json
        let kept = (1...6).map { #"{"weeks":\#($0),"name":"P\#($0)","focus":"F"}"# }.joined(separator: ",")
        #expect(
            encoded(o["block"])
                == #"{"start":"2026-11-02","weeks":8,"goal":"Five k","phases":[\#(kept)],"retests":["#
                + #"{"day":"2026-11-30","title":"B","measure":"km"},{"id":"t2","day":"2026-11-30","title":"C","measure":"reps"}],"#
                + #""setAt":1}"#)
        let long = CoachState.decode(Data(#"{"block":{"start":"2026-11-02","weeks":13,"goal":"Five k","setAt":1}}"#.utf8))
        #expect(long.block == nil && long.json["block"] == nil)
    }

    @Test func foodsAndUsualsNormalise() throws {
        let text = #"""
            {"foods":[{"name":" Oats ","unit":"g","per100":{"kcal":380.0,"bogus":1},"serving":40.0,"pack":0,"at":1,\#
            "photo":"g1","counts":{"size":40,"habits":[{"habit":"a","amount":0.004},{"habit":"a","amount":2},\#
            {"habit":"b","amount":1.234},{"habit":"c","amount":1},{"habit":"d","amount":1},{"habit":"e","amount":1}]},\#
            "batch":{"items":[{"name":"x","amount":1,"unit":"g"}]}},\#
            {"name":"Chilli","unit":"kg","at":1},\#
            {"name":"Stew","unit":"ml","at":2,"source":"label","counts":{"size":1,"habits":"a"},\#
            "batch":{"servings":4,"items":"no"}}],\#
            "usuals":{"vice-1":{"food":"Oats","amount":40.0,"unit":"g","at":1},\#
            "vice-2":{"food":"Oats","amount":0,"unit":"g","at":1},\#
            "vice-3":{"food":"Oats","amount":1,"unit":"bowl","at":1},\#
            "vice-4":{"food":"Oats","amount":5000,"unit":"pack","at":1}}}
            """#
        let o = CoachState.decode(Data(text.utf8)).json
        let foods = #"""
            [{"name":"Oats","unit":"g","per100":{"kcal":380},"serving":40,"source":"estimate","at":1,\#
            "counts":{"size":40,"habits":[{"habit":"a","amount":0.01},{"habit":"b","amount":1.23},\#
            {"habit":"c","amount":1},{"habit":"d","amount":1}]}},\#
            {"name":"Stew","unit":"ml","per100":{},"source":"label","at":2,"batch":{"items":[],"servings":4}}]
            """#
        #expect(encoded(o["foods"]) == foods)
        #expect(
            encoded(o["usuals"])
                == #"{"vice-1":{"food":"Oats","amount":40,"unit":"g","at":1},"#
                + #""vice-4":{"food":"Oats","amount":5000,"unit":"pack","at":1}}"#)
    }

    /// An undo's entry carries the entry's whole sealed content, read by `ActivityContent.read` and written by
    /// `toMap`; the `now` side is written without it.
    @Test func entryContentInUndos() throws {
        let text = #"""
            {"undos":[{"id":"u1","at":1,"until":2,"summary":"Logged a beer","changes":{},"logged":{"entries":[\#
            {"was":{"id":"e1","habit":"h","quantity":1,"at":1,"content":{"triggers":["bored",3],"urge":9,"note":"",\#
            "zone":"Europe/London","writtenAt":1793655600000,"loggedVia":"coach","followUpQuestion":"Why?",\#
            "followUpQuote":"","followUpAnswer":"Tired","abv":5,"caffeineMg":0,"x":1}},\#
            "now":{"id":"e1","habit":"h","quantity":1,"at":1,"content":{"note":"kept off"}}},\#
            {"was":{"id":"e2","habit":"h","quantity":1,"at":1,"content":{"triggers":[],"urge":2,"note":"n",\#
            "zone":"Europe/London","writtenAt":1,"loggedVia":"food","followUpQuestion":"Q","followUpQuote":"q",\#
            "followUpAnswer":"A","abv":4.5,"caffeineMg":80}}}]}}]}
            """#
        let o = CoachState.decode(Data(text.utf8)).json
        let expected = #"""
            [{"id":"u1","at":1,"until":2,"summary":"Logged a beer","changes":{},"logged":{"entries":[\#
            {"was":{"id":"e1","habit":"h","quantity":1,"at":1,"content":{"triggers":["bored"],\#
            "zone":"Europe/London","writtenAt":1793655600000,"loggedVia":"coach","followUpQuestion":"Why?",\#
            "followUpAnswer":"Tired","abv":5.0}},"now":{"id":"e1","habit":"h","quantity":1,"at":1}},\#
            {"was":{"id":"e2","habit":"h","quantity":1,"at":1,"content":{"triggers":[],"urge":2,"note":"n",\#
            "zone":"Europe/London","writtenAt":1,"loggedVia":"food","followUpQuestion":"Q","followUpQuote":"q",\#
            "followUpAnswer":"A","abv":4.5,"caffeineMg":80.0}}}]}}]
            """#
        #expect(encoded(o["undos"]) == expected)
    }

    /// A state holding only unreadable nested records writes none of them back, and the rewrite is no longer
    /// refused for holding them.
    @Test func unreadableNestedRecordsRewrite() throws {
        let text = #"""
            {"v":6,"rev":1,"foods":[{"name":"Oats","unit":"g","at":1,"per100":{"kcal":380}}],\#
            "usuals":{"vice-1":{"food":"Oats","amount":40,"unit":"g","at":1},"vice-2":{"food":"Oats"}}}
            """#
        let out = try CoachState.decode(CoachState.rewrite(Data(text.utf8)))
        #expect(out.rev == 2)
        #expect(out.usuals.map(\.habit) == ["vice-1"])
        #expect(encoded(.object(out.foods[0].json)) == #"{"name":"Oats","unit":"g","per100":{"kcal":380},"source":"estimate","at":1}"#)
    }
}
