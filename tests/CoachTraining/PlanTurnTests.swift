import Actions
import CoachPhone
import Store
import XCTest

@testable import Penchant

@MainActor final class PlanTurnTests: XCTestCase {
    /// A week is asked for once, launches included, whatever came of it, and the button under one that did not come asks
    /// again.
    func testAWeekIsAskedForOnce() async throws {
        let suite = "PlanTurnTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let journal = await PreviewJournal.model(.switchBuild)
        await journal.run(CoachSetRunsPlan.self, .init(on: true), confirmed: true)
        for _ in 0..<40 where PlanTurn.due(journal) == nil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertNotNil(PlanTurn.due(journal))
        let transport = ScriptedCoachTransport(scripts: [.talk: { _ in [.done(TurnDone(reply: Reply(text: "Rest."), ability: .talk))] }])
        let coach = CoachCenter(journal: journal, transport: transport, consent: DeviceConsentStore(uid: "t", defaults: nil))
        coach.consent.enable()
        let conversation = ConversationModel(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        conversation.coach = coach
        let said = { conversation.messages.flatMap(\.blocks).filter { $0.kind == .replies([PlanTurn.again]) }.count }

        PlanTurn.attach(conversation, coach, defaults: defaults)
        for _ in 0..<80 where said() == 0 { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(said(), 1)
        PlanTurn.attach(conversation, coach, defaults: defaults)
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(said(), 1)

        await PlanTurn.retry(conversation)
        XCTAssertEqual(said(), 2)
        XCTAssertNil(conversation.working)
    }

    /// A session skipped by hand copies the programme's week: still the coach's to write. One it wrote for next week will do.
    func testACopiedWeekIsStillDueAndNextWeekWillDo() async throws {
        let journal = await PreviewJournal.model(.switchBuild)
        await journal.run(CoachSetRunsPlan.self, .init(on: true), confirmed: true)
        for _ in 0..<40 where PlanTurn.due(journal) == nil { try await Task.sleep(for: .milliseconds(50)) }
        var state = journal.coachState
        let monday = journal.today.monday
        func week(_ start: DayKey, _ at: Int64) -> CoachState.AuthoredWeek {
            .new(weekStart: start.text, sessions: [], setAtMs: at)
        }
        state.weeks = [week(monday, 0)]
        XCTAssertEqual(PlanTurn.due(state, today: journal.today), monday)
        state.weeks = [week(monday, 0), week(monday.adding(days: 7), 1)]
        XCTAssertNil(PlanTurn.due(state, today: journal.today))
        state.weeks = [week(monday.adding(days: -7), 1)]
        XCTAssertEqual(PlanTurn.due(state, today: journal.today), monday)
    }
}
