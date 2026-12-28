import Actions
import CoachPhone
import HealthKit
import Store
import XCTest

@testable import Penchant

@MainActor final class HabitHealthTests: XCTestCase {
    /// Records what Health was asked, in order.
    private final class Recorder: HealthWriting, @unchecked Sendable {
        private let lock = NSLock()
        private var calls: [String] = []
        var said: [String] { lock.withLock { calls } }
        private func add(_ s: String) { lock.withLock { calls.append(s) } }

        let available = true
        @concurrent func permission(_ kind: HealthWriteKind) async -> HealthWritePermission { .allowed }
        func request(_ kind: HealthWriteKind) async -> Bool { true }
        func write(_ sample: HealthSample, entry id: String, version: Int64) async -> Bool {
            add("write \(id) \(sample.value)")
            return true
        }
        func delete(entry id: String) async -> Bool {
            add("delete \(id)")
            return true
        }
        func delete(habit id: String) async -> Bool {
            add("delete habit")
            return true
        }
    }

    private func defaults(_ name: String) throws -> UserDefaults {
        let d = try XCTUnwrap(UserDefaults(suiteName: name))
        d.removePersistentDomain(forName: name)
        return d
    }

    private func until(_ done: () -> Bool) async {
        for _ in 0..<300 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    /// The choice made in the older app holds; a delete and its Undo are followed; a stopped keeper, as during an
    /// erase, takes nothing out.
    func testTheOlderChoiceIsFollowedAndAStoppedKeeperLeavesHealthAlone() async throws {
        let journal = await PreviewJournal.model()
        let coffee = try XCTUnwrap(journal.habits.first { $0.name == "Coffee" })
        var input = HabitEdit.Input(habitId: coffee.id)
        input.strength = .set(StrengthInput(unit: "mg", servingMl: nil, abv: nil, caffeineMg: 95))
        await journal.run(HabitEdit.self, input, confirmed: true)

        let kept = try defaults("health-test")
        kept.set([coffee.id], forKey: "flutter.healthWrite.\(journal.uid)")
        let health = Recorder()
        let keeper = HabitHealth(journal: journal, writer: health, defaults: kept)
        journal.habitHealth = keeper
        XCTAssertEqual(keeper.chosen, [coffee.id])
        keeper.start()
        await until { health.said.count >= 2 }
        XCTAssertTrue(health.said.allSatisfy { $0.hasPrefix("write ") && $0.hasSuffix("95.0") })

        // The coach is told how the switch stands, for a habit that has one.
        let sent = try XCTUnwrap(TalkParts.habits(days: 7, journal)?.value["habits"]?.array)
        let plain = try XCTUnwrap(journal.habits.first { HealthWriteKind($0.strength) == nil })
        func stands(_ habit: Habit) -> WireValue? { sent.first { $0["id"]?.string == habit.id }?["writtenToAppleHealth"] }
        XCTAssertEqual(stands(coffee), .bool(true))
        XCTAssertNil(stands(plain))

        let written = health.said.count
        let receipt = await journal.logOne(coffee)
        let id = try XCTUnwrap(receipt?.refs.first?.id)
        await until { health.said.count > written }
        XCTAssertEqual(health.said.last, "write \(id) 95.0")

        await journal.takeBack()
        await until { health.said.last == "delete \(id)" }
        XCTAssertEqual(health.said.last, "delete \(id)")

        keeper.stop()
        let stopped = health.said.count
        await journal.run(EntryDelete.self, .init(entryId: try XCTUnwrap(journal.entries.last?.id)), confirmed: true)
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(health.said.count, stopped)
    }

    /// Penchant's drinks and caffeine are never read back as something that happened to the person.
    func testNeitherWrittenTypeIsEverRead() {
        let written = Set(HealthWriteKind.allCases.map { HealthWriter.type($0).type as HKObjectType })
        for topic in HealthTopic.allCases {
            XCTAssertTrue(HealthSource.types(topic).isDisjoint(with: written), topic.rawValue)
        }
    }
}
