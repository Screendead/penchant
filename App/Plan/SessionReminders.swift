import Engine
import Store
import SwiftUI

/// A notification at each planned session's time, and at 09:00 "How do you feel today?" the morning after one was done.
/// They name no exercise: a Lock Screen is read by others.
@MainActor struct SessionReminders {
    let journal: JournalModel
    let settings: SettingsModel
    let notifier: any Notifying

    static let morning = 9 * 60

    func refresh() async {
        guard await notifier.permission() == .allowed else { return }
        let wanted = planned()
        let ids = Set(wanted.map(\.id))
        let stale = await notifier.pending().filter { [.sessionDue, .morningCheck].contains($0.kind) && !ids.contains($0.id) }
        if !stale.isEmpty { await notifier.cancel(ids: stale.map(\.id)) }
        for notification in wanted { await notifier.scheduleWithinBudget(notification, days: journal.days) }
    }

    func planned() -> [PlannedNotification] {
        guard let profile = journal.trainingProfile else { return [] }
        let now = journal.clock()
        var out: [PlannedNotification] = []
        if settings.isOn(.sessionReminders), profile.notify {
            for session in journal.scheduled() where session.at > now && session.plan.kind != .snack {
                guard let ref = session.ref else { continue }
                out.append(
                    PlannedNotification(
                        id: ref, kind: .sessionDue, fireAt: session.at, title: "Training", body: "\(session.plan.minutes) minutes"))
            }
        }
        if settings.isOn(.morningChecks) {
            for log in journal.sessionLogs where log.outcome != .skipped && log.feltNextDay == nil && log.served?.spec.kind != .snack {
                guard let done = log.loggedAtMs.map({ Date(timeIntervalSince1970: Double($0) / 1000) }) else { continue }
                let at = journal.days.instant(journal.days.day(containing: done).adding(days: 1), minute: Self.morning)
                guard at > now else { continue }
                out.append(
                    PlannedNotification(
                        id: log.id, kind: .morningCheck, fireAt: at, title: "How do you feel today?", body: "After yesterday's session"))
            }
        }
        return out
    }
}

extension View {
    /// Keeps the session notifications in line with the plan, the logs and Settings. Previews and renders keep none.
    func keepsSessionsRemembered() -> some View { modifier(KeepsSessionsRemembered()) }
}

private struct KeepsSessionsRemembered: ViewModifier {
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(\.notifier) private var notifier
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        let reminders = SessionReminders(journal: journal, settings: settings, notifier: notifier)
        content.task(id: phase == .active ? reminders.planned() : []) {
            guard phase == .active, !(notifier is PreviewNotifier) else { return }
            await reminders.refresh()
        }
    }
}
