import CoachPhone
import Engine
import Foundation
import UIKit

// Owner 3. What happens around a turn when the person is not looking at it.

/// "Your reply is ready": a local notification when a reply lands while the app is in the background, inside the
/// time iOS grants (about 24 s from leaving the screen); a later reply waits as `conversation.unseenReply`, which
/// Today shows as a strip line.
@MainActor enum ReplyReady {
    static let notificationID = "reply-ready"
    static let title = "Your reply is ready"

    static func attach(
        _ conversation: ConversationModel, notifier: any Notifying, clock: @escaping @Sendable () -> Date = Date.init,
        timeZone: TimeZone = .current
    ) {
        let watch = ReplyWatch(conversation, notifier: notifier, clock: clock, days: DayModel(timeZone: timeZone))
        conversation.replyLanded = { [weak watch] in watch?.landed($0) }
        watch.observe()
    }
}

@MainActor final class ReplyWatch {
    private weak var conversation: ConversationModel?
    private let notifier: any Notifying
    private let clock: @Sendable () -> Date
    private let days: DayModel
    private(set) var inBackground = false
    /// The person's message whose turn outran the background time; its reply, when it lands, waits as a strip line.
    private(set) var outlived: String?
    private var task = UIBackgroundTaskIdentifier.invalid

    /// After a turn ends, how long to keep the background time for its reply to be appended.
    static let grace: Duration = .seconds(3)

    init(_ conversation: ConversationModel, notifier: any Notifying, clock: @escaping @Sendable () -> Date, days: DayModel) {
        self.conversation = conversation
        self.notifier = notifier
        self.clock = clock
        self.days = days
    }

    func observe() {
        let center = NotificationCenter.default
        Task { [weak self] in
            for await _ in center.notifications(named: UIApplication.didEnterBackgroundNotification) {
                guard let self else { return }
                self.left()
            }
        }
        Task { [weak self] in
            for await _ in center.notifications(named: UIApplication.willEnterForegroundNotification) {
                guard let self else { return }
                self.returned()
            }
        }
    }

    func left() {
        guard let conversation else { return }
        inBackground = true
        guard conversation.working != nil, task == .invalid else { return }
        task = UIApplication.shared.beginBackgroundTask(withName: "coach-reply") { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let running = self.conversation?.working { self.outlived = running.messageID }
                self.end()
            }
        }
        watchTurnEnd()
    }

    func returned() {
        inBackground = false
        end()
        let notifier = notifier
        Task { await notifier.cancel(ids: [ReplyReady.notificationID]) }
    }

    func landed(_ message: CoachMessage) {
        let late = message.answers != nil && message.answers == outlived
        guard let conversation, inBackground || late else { return }
        conversation.unseenReply = true
        if late { outlived = nil }
        guard inBackground, task != .invalid else { return }
        let note = PlannedNotification(
            id: ReplyReady.notificationID, kind: .replyReady, fireAt: clock().addingTimeInterval(2), title: ReplyReady.title,
            body: "")
        let notifier = notifier, days = days
        Task { [weak self] in
            await notifier.scheduleWithinBudget(note, days: days)
            self?.end()
        }
    }

    /// A turn that ends with no reply (stopped, failed) gives the background time back.
    private func watchTurnEnd() {
        withObservationTracking {
            _ = conversation?.working
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.task != .invalid else { return }
                if self.conversation?.working != nil { return self.watchTurnEnd() }
                try? await Task.sleep(for: Self.grace)
                self.end()
            }
        }
    }

    private func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

/// Sends kept messages when the connection returns: by itself under ten minutes old, else on "Send now".
@MainActor enum WaitingSends {
    static func attach(_ conversation: ConversationModel, _ coach: CoachCenter) {
        // The thread lives in memory, so what was kept when the app last closed is put back here.
        if conversation.messages.isEmpty {
            for kept in coach.kept {
                conversation.append(.person, [CoachBlock(.text(kept.text))], waitingSince: kept.since)
            }
        }
        let reach = coach.reach
        Task { [weak conversation, weak coach] in
            for await online in reach.changes() {
                guard let conversation, let coach else { return }
                guard online else { continue }
                await sendDue(conversation, coach)
            }
        }
    }

    static func sendDue(_ conversation: ConversationModel, _ coach: CoachCenter) async {
        for message in conversation.waiting {
            guard let since = message.waitingSince, coach.sendsAlone(since) else { continue }
            await conversation.sendWaiting(message.id)
        }
    }
}
