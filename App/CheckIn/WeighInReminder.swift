import Engine
import SwiftUI

/// The weekly weigh-in's notification: at its day and time from Reminders, skipping a day already weighed on. It never
/// names a number. Several are kept waiting, so a week without opening the app still leaves the next.
@MainActor struct WeighInReminder {
    let journal: JournalModel
    let settings: SettingsModel
    let notifier: any Notifying

    static let ahead = 4

    /// The day chosen in Settings, 1 for Monday through 7, or 0. Until one is chosen it is Monday for someone who trains
    /// or weighs themselves, and none for anyone else.
    static func day(_ journal: JournalModel, _ settings: SettingsModel) -> Int {
        guard settings.values[.weighInDay] != nil || journal.trainingProfile != nil || !journal.weighIns.isEmpty else { return 0 }
        return settings.number(.weighInDay)
    }

    func planned() -> [PlannedNotification] {
        let day = Self.day(journal, settings), minute = settings.number(.weighInTime), now = journal.clock()
        guard (1...7).contains(day) else { return [] }
        let weighed = Set(journal.weighIns.map { journal.days.day(containing: Date(timeIntervalSince1970: Double($0.weighIn.atMs) / 1000)) })
        let first = journal.today.adding(days: (day - 1 - journal.today.weekdayIndex + 7) % 7)
        return (0...Self.ahead).map { first.adding(days: 7 * $0) }
            .filter { !weighed.contains($0) && journal.days.instant($0, minute: minute) > now }
            .prefix(Self.ahead)
            .map {
                PlannedNotification(
                    id: "weigh-\($0.text)", kind: .weighIn, fireAt: journal.days.instant($0, minute: minute), title: "Weigh-in",
                    body: "Step on the scale and log it.")
            }
    }

    func refresh() async {
        guard await notifier.permission() == .allowed else { return }
        let wanted = planned(), ids = Set(wanted.map(\.id))
        let stale = await notifier.pending().filter { $0.kind == .weighIn && !ids.contains($0.id) }.map(\.id)
        if !stale.isEmpty { await notifier.cancel(ids: stale) }
        for notification in wanted { await notifier.scheduleWithinBudget(notification, days: journal.days) }
    }
}

extension View {
    /// Keeps the weigh-in's notifications in line with Settings and the weights logged.
    func keepsWeighInsRemembered() -> some View { modifier(KeepsWeighInsRemembered()) }
}

private struct KeepsWeighInsRemembered: ViewModifier {
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(\.notifier) private var notifier
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        let reminder = WeighInReminder(journal: journal, settings: settings, notifier: notifier)
        content.task(id: phase == .active ? reminder.planned() : []) {
            guard phase == .active, !(notifier is PreviewNotifier) else { return }
            await reminder.refresh()
        }
    }
}
