import Foundation
import Testing

@testable import Store

/// Vectors 18 and 19: each typed reader, handed the recorded text, gives the Dart reader's model case for case
/// (`parsed`, written back with the model's own encoder; null where Dart refuses the whole document).
@Suite struct ReaderVectors {
    static let london = TimeZone(identifier: "Europe/London")!

    /// The readers ported so far, by the vector's `reader` name.
    static let readers: [String: @Sendable (JSONValue) -> JSONObject?] = [
        "trainingProfile": { v in v.object.flatMap { TrainingProfile.read($0, zone: london)?.json } },
        "coachMessage": { CoachMessage.read($0)?.json },
        "shoppingTicks": { ShoppingTicks.read($0)?.json },
        "householdSummary": { HouseholdSummary.read($0)?.json },
        "meal": { Meal.read($0)?.json },
    ]

    @Test(arguments: ["trainingProfile", "coachMessage", "shoppingTicks", "householdSummary", "meal"])
    func readerTolerance(_ reader: String) throws {
        let read = try #require(Self.readers[reader])
        let cases = try Fixtures.cases("18-reader-tolerance.json").filter { $0["reader"]?.string == reader }
        #expect(!cases.isEmpty)
        for c in cases {
            let input = try JSON.decode(Data(try c.text("inputJson").utf8))
            let got = read(input)
            #expect((got.map(JSONValue.object) ?? .null) == c["parsed"], "\(c.name)")
        }
    }

    @Test func deviceFilePayloads() throws {
        for c in try Fixtures.cases("19-device-file-payloads.json") {
            let payload: Data? =
                if let text = c["payloadJson"]?.string { Data(text.utf8) } else if c["payloadB64"] != nil {
                    try c.bytes("payloadB64")
                } else { nil }
            let got: JSONValue
            switch try c.text("file") {
            case "chapter-names":
                got = .object(JSONObject(entries: ChapterNames.read(payload, zone: Self.london).map { ($0.day, .string($0.name)) }))
            case "call-it":
                got = .array(
                    CallItFile.read(payload, zone: Self.london).map { w in
                        let local = DartDateTime.fields(w.madeAtMicros, isUtc: false, zone: Self.london)
                        return .object(
                            JSONObject([
                                "weekStart": .string(w.weekStart),
                                "madeAtLocal": .string(
                                    DartDateTime.dayKey(local) + String(format: "T%02d:%02d", local.hour!, local.minute!)),
                                "madeAtUtc": .string(DartDateTime.iso(w.madeAtMicros, zone: Self.london)),
                                "items": .array(w.items.map { .object($0.json) }),
                            ]))
                    })
            case "letters": got = .array(LettersFile.read(payload).map { .object($0.json) })
            default: Issue.record("\(c.name): unknown file"); continue
            }
            #expect(got == c["parsed"], "\(c.name)")
        }
    }

    /// Vector 22 pins the money fields: read as Dart reads them, written back normalised, never kept raw in `rest`.
    @Test func moneyFieldsAreNormalisedNotKeptInRest() {
        let profile = JSONObject([
            "startedOn": .string("2026-11-02"), "birthYear": .int(1990), "buying": .string("few"),
            "foodBudget": .object(JSONObject(["amount": .int(60)])), "supermarket": .string("tesco"), "future": .bool(true),
        ])
        let p = TrainingProfile.read(profile, zone: Self.london)
        #expect(p?.rest.keys == ["future"])
        #expect(p?.json["buying"] == .string("few") && p?.json["supermarket"] == .string("tesco"))
        #expect(p?.json["foodBudget"] == nil)
    }
}
