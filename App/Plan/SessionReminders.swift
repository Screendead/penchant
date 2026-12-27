import Engine
import Store
import SwiftUI

/// A notification at each planned session's time, at 09:00 "How do you feel today?" the morning after one was done, and at
/// each time the coach said it would ask after them. They name no exercise: a Lock Screen is read by others.
@MainActor struct SessionReminders {
    let journal: JournalModel
    let settings: SettingsModel
    let notifier: any Notifying

    static let morning = 9 * 60

    func refresh() async {
        let wanted = planned()
        // The coach has just said it will ask after them, so this is when a notification is first owed.
        if wanted.contains(where: { $0.kind == .coachCheckIn }), await notifier.permission() == .notAsked { _ = await notifier.ask() }
        guard await notifier.permission() == .allowed else { return }
        let ids = Set(wanted.map(\.id))
        let stale = await notifier.pending().filter { [.sessionDue, .morningCheck, .coachCheckIn].contains($0.kind) && !ids.contains($0.id) }
        if !stale.isEmpty { await notifier.cancel(ids: stale.map(\.id)) }
        for notification in wanted { await notifier.scheduleWithinBudget(notification, days: journal.days) }
    }

    func planned() -> [PlannedNotification] {
        let now = journal.clock()
        var out: [PlannedNotification] = []
        if !settings.allRemindersOff {
            for c in journal.coachState.checkIns where c.at > now {
                guard let text = c.text else { continue }
                out.append(PlannedNotification(id: "coach-\(c.atMs)", kind: .coachCheckIn, fireAt: c.at, title: "Your coach", body: text))
            }
        }
        guard let profile = journal.trainingProfile else { return out }
        if settings.isOn(.sessionReminders) {
            let coming = journal.scheduled().filter { $0.at > now && $0.plan.kind != .snack && $0.ref != nil }
            // Two sessions at one time are one reminder.
            for (at, sessions) in Dictionary(grouping: coming, by: \.at) {
                let minutes = sessions.reduce(0) { $0 + $1.plan.minutes }
                out.append(
                    PlannedNotification(
                        id: sessions[0].ref!, kind: .sessionDue, fireAt: at, title: "Training",
                        body: (sessions.count > 1 ? "\(sessions.count) sessions, " : "") + "\(minutes) minutes"))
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
        // In one order, so the same reminders compare equal.
        return out.sorted { $0.fireAt < $1.fireAt }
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
            OldApp.takeTrainingNotices(journal, settings)
            await reminders.refresh()
        }
    }
}
