import Foundation
import Store
import Testing

@testable import Actions

/// `fixtures/coach/` holds the schema the server reads and the cases both sides run. SwiftPM resources cannot
/// sit outside the package, so the tests find it from this file's path.
enum ActionFixtures {
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // StoreTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // Actions
        .deletingLastPathComponent()  // Packages
        .deletingLastPathComponent()  // repository
        .appendingPathComponent("fixtures/coach")
}

extension Store.RefusalCode {
    static let every: [Store.RefusalCode] = [.refusedByServer, .missing, .notLanded, .conflict]
}

// MARK: The registry

/// What only the coach writes, with no page to do it from (`docs/rebuild/plan/coach-kit-and-actions.md` 3.4).
let coachOnly: Set<ActionID> = [
    CoachRemember.id, CoachAskQuestion.id, CoachCommend.id, CoachGradeWeek.id, CoachSuggestPurchase.id, CoachCheckInSet.id,
    CommitmentMake.id, PhotoNote.id,
]

@Test func everyActionHasAnEntryPointAndIsACoachTool() {
    #expect(Set(Catalogue.infos.map(\.id)).count == Catalogue.infos.count, "ids are unique")
    for a in Catalogue.infos {
        let ui = a.entryPoints.contains {
            if case .route = $0 { true } else if case .need = $0 { true } else { false }
        }
        #expect(ui != coachOnly.contains(a.id), "\(a.id) has no route or Need")
        #expect(a.entryPoints.contains(.coach) != (a.policy == .uiOnly), "\(a.id): a coach tool exactly when not UI-only")
    }
}

@Test func everyRefusalCodeHasItsOwnWords() {
    for a in Catalogue.infos {
        for code in a.codes {
            let w = a.words(code)
            #expect(w != nil && w != Catalogue.missingWords, "\(a.id) has no words for \(code.rawValue)")
        }
        #expect(a.codes.contains(.shape), "\(a.id): the schema can always refuse a shape")
        for code: Actions.RefusalCode in [.long, .locked, .amount, .shape] {
            #expect(a.words(code) != nil, "\(a.id) has no words for \(code.rawValue), which a store refusal maps to")
        }
        for code in codes(in: a.schema) {
            #expect(a.codes.contains(code), "\(a.id)'s schema refuses \(code.rawValue), which it does not list")
        }
    }
}

func codes(in s: Schema) -> Set<Actions.RefusalCode> {
    switch s {
    case .object(let p, _, let r): p.reduce(Set(r.map { [$0] } ?? [])) { $0.union(codes(in: $1.1)) }
    case .string(_, _, _, _, _, let r), .number(_, _, let r), .integer(_, _, let r): Set(r.map { [$0] } ?? [])
    case .boolean: []
    case .array(let items, _, let r): codes(in: items).union(r.map { [$0] } ?? [])
    case .nullable(let inner): codes(in: inner)
    }
}

@Test func everyWriteTheServerRefusesIsNamed() {
    for a in Catalogue.infos {
        for code in Store.RefusalCode.every {
            #expect(Catalogue.refusedWords(action: a.id.rawValue, code: code) != nil, "\(a.id) × \(code)")
        }
    }
    #expect(Catalogue.refusedWords(action: "seed", code: .missing) == nil)
}

// MARK: actions.schema.json

func pretty(_ v: JSONValue, _ indent: String = "") -> String {
    let inner = indent + "  "
    switch v {
    case .object(let o) where !o.isEmpty:
        let body = o.map { inner + String(decoding: JSON.encode(.string($0.key)), as: UTF8.self) + ": " + pretty($0.value, inner) }
        return "{\n" + body.joined(separator: ",\n") + "\n" + indent + "}"
    case .array(let a) where !a.isEmpty && a.contains(where: { $0.object != nil || $0.array != nil }):
        return "[\n" + a.map { inner + pretty($0, inner) }.joined(separator: ",\n") + "\n" + indent + "]"
    default:
        return String(decoding: JSON.encode(v), as: UTF8.self)
    }
}

/// Regenerates the schema from the Swift types and fails on any difference from the committed file. To write it:
/// `WRITE_ACTIONS_SCHEMA=1 swift test --filter schemaFileMatchesTheTypes`.
@Test func schemaFileMatchesTheTypes() throws {
    let url = ActionFixtures.directory.appendingPathComponent("actions.schema.json")
    let generated = pretty(Catalogue.schemaFile) + "\n"
    if ProcessInfo.processInfo.environment["WRITE_ACTIONS_SCHEMA"] == "1" {
        try Data(generated.utf8).write(to: url)
    }
    let committed = try String(contentsOf: url, encoding: .utf8)
    #expect(committed == generated, "actions.schema.json is stale: regenerate it")
    let tools = try #require(try JSON.decode(Data(committed.utf8)).object?["actions"]?.object).keys
    #expect(Set(tools) == Set(Catalogue.infos.filter { $0.entryPoints.contains(.coach) }.map(\.id.rawValue)))
}

// MARK: actions.fixture.json

@Test func fixtureCasesAgreeWithTheChecks() async throws {
    let data = try Data(contentsOf: ActionFixtures.directory.appendingPathComponent("actions.fixture.json"))
    let root = try #require(try JSON.decode(data).object)
    let cases = try #require(root["cases"]?.array).compactMap(\.object)
    let journal = try #require(root["journal"]?.object)
    #expect(journal["now"]?.string == Schema.text(World.now).replacingOccurrences(of: ".000", with: ""))
    var tools = Set<String>()
    for c in cases {
        let name = c["name"]?.string ?? "?"
        let tool = try #require(c["tool"]?.string)
        tools.insert(tool)
        let a = try #require(Catalogue.info(ActionID(tool)), "\(name): unknown tool")
        let input = JSON.encode(try #require(c["input"]))
        let stateless = a.stateless(input)?.rawValue
        #expect(stateless == c["stateless"]?.string, "\(name): stateless")

        let (_, run) = try await seeded(journal)
        let r = try await run.run(tool: tool, input: input, ctx: World.ctx(), confirmed: true)
        let got: String =
            switch r.outcome {
            case .applied: "applied"
            case .needsConfirm: "needsConfirm"
            case .refused(let codes): codes.first?.rawValue ?? "?"
            }
        #expect(got == c["expect"]?.string, "\(name): \(r.words)")
    }
    for a in Catalogue.infos where a.entryPoints.contains(.coach) {
        #expect(tools.contains(a.id.rawValue), "no fixture case for \(a.id)")
    }
}

/// The fixture's journal, written through the store's own writes.
func seeded(_ j: JSONObject) async throws -> (MemoryJournal, ActionRunner) {
    let person = try #require(j["person"]?.string)
    #expect(person == World.person)
    #expect(j["timeZone"]?.string == World.london.identifier)
    let m = MemoryJournal(sealer: World.sealer, now: World.now.addingTimeInterval(-86400 * 30))
    for h in j["habits"]?.array?.compactMap(\.object) ?? [] {
        try await m.seedHabit(
            id: try #require(h["id"]?.string), name: try #require(h["name"]?.string), owner: person,
            unit: h["unit"]?.string.flatMap(HabitUnit.init(rawValue:)) ?? .item, archived: h["archived"]?.bool == true,
            sealer: h["locked"]?.bool == true ? World.otherKey : nil)
    }
    for e in j["entries"]?.array?.compactMap(\.object) ?? [] {
        try await m.seedEntry(
            id: try #require(e["id"]?.string), habit: try #require(e["habitId"]?.string), owner: person,
            quantity: try #require(e["quantity"]?.number), at: try #require(Schema.date(e["at"]?.string ?? "")),
            tags: e["tags"]?.array?.compactMap(\.string) ?? [], note: e["note"]?.string)
    }
    for n in j["dayNotes"]?.array?.compactMap(\.object) ?? [] {
        try await m.seedNote(
            owner: person, day: try #require(n["day"]?.string), text: try #require(n["text"]?.string),
            triggers: n["tags"]?.array?.compactMap(\.string) ?? [])
    }
    return (m, ActionRunner(journal: m, sealer: World.sealer))
}
