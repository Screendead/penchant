import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

/// `fixtures/coach/` is what the coach's server is built from, so nothing in it is typed by hand: these files come from
/// this build, and the server's own tests compare its copies with them. To write them after a change here, run this
/// class with TEST_RUNNER_WRITE_CONTRACT=1, then take the files to `master` first.
@MainActor final class CoachContractTests: XCTestCase {
    func testTheAppGuide() throws {
        try check("app-guide.json", AppGuide.export(today: try XCTUnwrap(DayKey(year: 2026, month: 3, day: 1))))
    }

    func testTheCapabilities() throws { try check("caps.json", json(CoachCaps.all)) }

    func testTheMoodVocabulary() throws {
        let vocabulary = MoodVocabulary.shared
        try check("moods.json", json(vocabulary.families.map { f in
            Family(id: f.id, words: vocabulary.words.filter { $0.family == f.id }.map(\.id))
        }))
    }

    func testTheIntakeQuestions() throws {
        try check("intake.json", json(CoachQuestion.all.map { q in
            Question(
                id: q.id, kind: q.kind.rawValue, text: q.text, choices: q.choices.isEmpty ? nil : q.choices, low: q.low, high: q.high,
                page: IntakeItem.all.contains { $0.id == q.id } ? true : nil)
        }))
    }

    func testTheExerciseMenu() throws {
        try check("menu.json", json(wholeMenu().map { m in
            Exercise(
                id: m.exercise.id, name: m.exercise.name,
                class: m.exercise.strength ? "strength" : m.exercise.variantClass,
                group: m.exercise.variantClass, needs: m.needs.map(\.rawValue).sorted(), perSide: m.exercise.perSide ? true : nil,
                load: m.load?.rawValue)
        }))
    }

    private struct Family: Encodable { let id: String; let words: [String] }
    private struct Question: Encodable {
        let id, kind, text: String
        let choices: [String]?
        let low, high: Int64?
        /// The About you page asks it.
        let page: Bool?
    }
    private struct Exercise: Encodable {
        let id, name, `class`, group: String
        let needs: [String]
        let perSide: Bool?
        let load: String?
    }

    private func json(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    private func check(_ name: String, _ data: Data) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appending(path: "fixtures/coach/\(name)")
        if ProcessInfo.processInfo.environment["WRITE_CONTRACT"] == "1" { try data.write(to: file) }
        XCTAssertEqual(try? Data(contentsOf: file), data, "\(name) is stale")
    }
}
