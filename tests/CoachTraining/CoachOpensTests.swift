import Actions
import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

/// When the coach speaks first, and that it does so once.
@MainActor final class CoachOpensTests: XCTestCase {
    private var suite = ""
    private var defaults = UserDefaults.standard

    override func setUp() async throws {
        suite = "CoachOpensTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    private func opened(_ transport: ScriptedCoachTransport) async -> (JournalModel, ConversationModel, CoachCenter) {
        let journal = await PreviewJournal.model(.switchBuild)
        let coach = CoachCenter(journal: journal, transport: transport, consent: DeviceConsentStore(uid: "t", defaults: nil))
        coach.consent.enable()
        let conversation = ConversationModel(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        conversation.coach = coach
        return (journal, conversation, coach)
    }

    /// A check-in the coach set two hours ago for ten minutes ago.
    private func dueCheckIn(_ journal: JournalModel) async throws -> Int64 {
        var earlier = journal.context(via: .coach)
        earlier.now = journal.clock().addingTimeInterval(-7200)
        let at = Date(timeIntervalSince1970: (journal.clock().timeIntervalSince1970 - 600).rounded(.down))
        let set = try await journal.runner.run(CoachCheckInSet.self, .init(at: at, topic: "session", text: "How did the walk go?"), ctx: earlier, confirmed: true)
        XCTAssertEqual(set.outcome, .applied, set.words)
        try await until { !journal.coachState.checkIns.isEmpty }
        return Int64(at.timeIntervalSince1970 * 1000)
    }

    private func until(_ done: () -> Bool) async throws {
        for _ in 0..<100 where !done() { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(done())
    }

    func testACheckInThatCameDueIsSpokenOfOnce() async throws {
        let transport = ScriptedCoachTransport(scripts: [.talk: { _ in [.done(TurnDone(reply: Reply(text: "How was the hill?"), ability: .talk))] }])
        let (journal, conversation, coach) = await opened(transport)
        let at = try await dueCheckIn(journal)
        XCTAssertEqual(CoachOpens.due(journal, said: []), .checkIn(atMs: at))

        await CoachOpens.open(conversation, coach, defaults: defaults)
        XCTAssertEqual(conversation.messages.map(\.blocks).last?.map(\.kind), [.text("How was the hill?")])
        XCTAssertTrue(conversation.unseenReply)
        XCTAssertEqual(transport.requests.map(\.trigger), [.checkInDue])
        XCTAssertNotNil(transport.requests[0].parts["coachBook"])
        try await until { journal.coachState.checkIns.isEmpty }
        await CoachOpens.open(conversation, coach, defaults: defaults)
        XCTAssertEqual(transport.requests.count, 1)
        // A week's grade would wait until they had answered.
        XCTAssertTrue(CoachOpens.waitsForAnAnswer(conversation))
        conversation.append(.person, [CoachBlock(.text("Steep"))])
        XCTAssertFalse(CoachOpens.waitsForAnAnswer(conversation))
    }

    func testATurnThatFailsSaysNothingAndIsTriedAgain() async throws {
        let transport = ScriptedCoachTransport(
            scripts: [.talk: { _ in [.done(TurnDone(reply: Reply(text: "How was the hill?"), ability: .talk))] }], failures: [.broken, .broken])
        let (journal, conversation, coach) = await opened(transport)
        _ = try await dueCheckIn(journal)
        await CoachOpens.open(conversation, coach, defaults: defaults)
        XCTAssertTrue(conversation.messages.isEmpty)
        XCTAssertFalse(journal.coachState.checkIns.isEmpty)
        await CoachOpens.open(conversation, coach, defaults: defaults)
        await CoachOpens.open(conversation, coach, defaults: defaults)
        XCTAssertEqual(conversation.messages.count, 1)
    }

    /// The verdict waits for Sunday at five, and then for however late the app is opened.
    func testWhichWeekIsGraded() throws {
        let days = DayModel(timeZone: try XCTUnwrap(TimeZone(identifier: "Europe/London")))
        let monday = try XCTUnwrap(DayKey(parsing: "2026-12-14")), last = monday.adding(days: -7)
        func week(_ day: Int, _ minute: Int, _ state: CoachState = CoachState(), planned: Bool = true) -> DayKey? {
            CoachOpens.weekToGrade(state, now: days.instant(monday.adding(days: day), minute: minute), days: days) { _ in planned }
        }
        XCTAssertEqual([week(0, 540), week(5, 1200), week(6, 1019)], [last, last, last])
        XCTAssertEqual(week(6, 1020), monday)
        XCTAssertEqual(week(9, 540), monday)
        XCTAssertNil(week(9, 540, planned: false))
        var state = CoachState()
        state.verdicts = [.new(week: monday.text, grade: .b, atMs: 0)]
        XCTAssertNil(week(9, 540, state))
        state = CoachState()
        state.takenOverAtMs = Int64(days.instant(monday.adding(days: 8), minute: 0).timeIntervalSince1970 * 1000)
        XCTAssertNil(week(9, 540, state), "a week from before the coach ran the plan")
    }

    func testANoteOnFoodNeedsFoodTicked() async throws {
        let (journal, _, _) = await opened(ScriptedCoachTransport())
        XCTAssertNil(CoachBookParts.remembered(journal))
        await journal.run(CoachRemember.self, .init(note: "Works nights", topic: "schedule"), via: .coach)
        await journal.run(CoachRemember.self, .init(note: "No red meat", topic: "food"), via: .coach)
        try await until { journal.coachState.memory.count == 2 }
        let part = try XCTUnwrap(CoachBookParts.remembered(journal))
        XCTAssertEqual(part.sendable(under: [.training, .food])?.value.array?.count, 2)
        XCTAssertEqual(part.sendable(under: [.training])?.value.array?.count, 1)
        XCTAssertNil(part.sendable(under: [.food]))
    }

    func testTrainingOutsideThePlanCountsOnceAndIsToldOnlyWithHealthTicked() async throws {
        let (journal, _, _) = await opened(ScriptedCoachTransport())
        let start = journal.clock().addingTimeInterval(-7200)
        journal.healthWorkouts = { _ in
            [
                HealthWorkout(start: start, end: start.addingTimeInterval(1800), activity: "running", km: 5.2),
                HealthWorkout(start: start.addingTimeInterval(-86400), end: start.addingTimeInterval(-84000), activity: "strength training", own: true),
            ]
        }
        await journal.run(CommitmentMake.self, .init(what: "Run 10 km", by: journal.today.adding(days: 3).text, measure: "km", target: 10), via: .coach)
        try await until { !journal.coachState.commitments.isEmpty }
        await RecordKeeper.keep(journal, nil)
        try await until { !journal.coachState.workouts.isEmpty }
        await RecordKeeper.keep(journal, nil)
        XCTAssertEqual(journal.coachState.workouts.map(\.activity), ["running"], "a session of the plan is not training outside it")
        XCTAssertEqual(journal.commitmentsSaid.map(\.stands).first?.hasPrefix("5 of 10 km"), true)

        let outside = try XCTUnwrap(CoachBookParts.outsideTraining(journal))
        XCTAssertEqual(outside.value.array?.first?["km"]?.number, 5.2)
        XCTAssertNil(outside.sendable(under: Set(CoachArea.allCases).subtracting([.health])))
        XCTAssertEqual(CoachBookParts.book(journal)?.value["commitments"]?.array?.first?["have"]?.number, 5, "the app's own count, as the older app told it")
    }
}
