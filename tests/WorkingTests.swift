import CoachPhone
import Engine
import XCTest

@testable import Penchant

@MainActor final class WorkingTests: XCTestCase {
    func testEveryKnownReasonHasItsOwnWords() {
        let silent: Set<Reason> = [.ok, .clarify, .stopped, .other]
        for reason in Reason.allCases where !silent.contains(reason) {
            XCTAssertFalse(WorkingWords.failure(reason).isEmpty, "\(reason)")
            XCTAssertNotEqual(WorkingWords.failure(reason), WorkingWords.failure(.other), "\(reason)")
        }
    }

    func testAReplyLandingInTheBackgroundSaysItIsReady() async throws {
        let journal = await PreviewJournal.model()
        let app = AppModel(preview: .ready, journal: journal)
        let conversation = try XCTUnwrap(app.conversation)
        let notifier = PreviewNotifier()
        let watch = ReplyWatch(conversation, notifier: notifier, clock: journal.clock, days: journal.days)
        let asked = conversation.append(.person, [CoachBlock(.text("why are my Thursdays so heavy?"))])
        conversation.hold(WorkingTurn(messageID: asked, startedAt: journal.clock()))

        watch.left()
        conversation.hold(nil)
        let reply = conversation.append(.coach, [CoachBlock(.text("Work drinks."))], answers: asked)
        watch.landed(try XCTUnwrap(conversation.messages.first { $0.id == reply }))

        XCTAssertTrue(conversation.unseenReply)
        var pending: [PlannedNotification] = []
        for _ in 0..<50 where pending.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
            pending = await notifier.pending()
        }
        XCTAssertEqual(pending.map(\.kind), [.replyReady])
        XCTAssertEqual(pending.first?.title, "Your reply is ready")
        XCTAssertEqual(pending.first?.body, "")
    }

    func testAReplyOnScreenSaysNothing() async throws {
        let journal = await PreviewJournal.model()
        let app = AppModel(preview: .ready, journal: journal)
        let conversation = try XCTUnwrap(app.conversation)
        let notifier = PreviewNotifier()
        let watch = ReplyWatch(conversation, notifier: notifier, clock: journal.clock, days: journal.days)
        let reply = conversation.append(.coach, [CoachBlock(.text("Work drinks."))])

        watch.landed(try XCTUnwrap(conversation.messages.first { $0.id == reply }))

        XCTAssertFalse(conversation.unseenReply)
        let pending = await notifier.pending()
        XCTAssertTrue(pending.isEmpty)
    }

    func testOnlyAMessageUnderTenMinutesOldSendsByItself() async throws {
        let journal = await PreviewJournal.model()
        let app = AppModel(preview: .ready, journal: journal)
        let conversation = try XCTUnwrap(app.conversation)
        let coach = try XCTUnwrap(app.coach)
        coach.consent.enable()
        let now = journal.clock()
        let fresh = conversation.append(
            .person, [CoachBlock(.text("what should I eat now?"))], waitingSince: now.addingTimeInterval(-9 * 60))
        let stale = conversation.append(
            .person, [CoachBlock(.text("why are my Thursdays so heavy?"))], waitingSince: now.addingTimeInterval(-11 * 60))

        await WaitingSends.sendDue(conversation, coach)

        XCTAssertEqual(conversation.waiting.map(\.id), [stale])
        XCTAssertTrue(conversation.messages.contains { $0.answers == fresh })
        XCTAssertFalse(conversation.messages.contains { $0.answers == stale })
    }

    func testAMessageKeptForTheAllowanceWaitsForItsTime() async throws {
        let journal = await PreviewJournal.model()
        let app = AppModel(preview: .ready, journal: journal)
        let conversation = try XCTUnwrap(app.conversation)
        let coach = try XCTUnwrap(app.coach)
        coach.consent.enable()
        let now = journal.clock()
        let kept = conversation.append(.person, [CoachBlock(.text("what should I eat now?"))])
        conversation.keep(kept, until: now.addingTimeInterval(3600))

        await WaitingSends.sendDue(conversation, coach)

        XCTAssertEqual(conversation.waiting.map(\.id), [kept])
        XCTAssertFalse(conversation.messages.contains { $0.answers == kept })
    }
}
