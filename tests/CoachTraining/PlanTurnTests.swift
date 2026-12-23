import Actions
import CoachPhone
import Store
import XCTest

@testable import Penchant

@MainActor final class PlanTurnTests: XCTestCase {
    /// A week that was asked for and did not come is said once, launches included, and its button asks again.
    func testAWeekThatDidNotComeIsSaidOnce() async throws {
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

        PlanTurn.attach(conversation, coach)
        for _ in 0..<80 where said() == 0 { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(said(), 1)
        PlanTurn.attach(conversation, coach)
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(said(), 1)

        await PlanTurn.retry(conversation)
        XCTAssertEqual(said(), 2)
        XCTAssertNil(conversation.working)
    }
}
