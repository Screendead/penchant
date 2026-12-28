import Actions
import Engine
import Foundation
import Store
import SwiftUI

/// The check-in's moments: when the next comes, inside the window and the day's budget from Settings
/// (`checkInPace`, `checkInWindowStart`, `checkInWindowEnd`, `bedtime`). It schedules each as a `.checkIn`
/// notification through `Notifying` and publishes the day's moments as `journal.checkInFacts` for the Needs.
@MainActor struct CheckInSchedule {
    let journal: JournalModel
    let settings: SettingsModel
    let notifier: any Notifying

    /// Check-ins waiting at most, of the 64 notifications iOS keeps for the whole app. An hourly pace has fewer days drawn
    /// ahead for it, though never under two, and at most half of these a day.
    static let mostWaiting = 32
    static let mostPerDay = mostWaiting / 2
    static func daysAhead(_ plan: Plan) -> Int { min(max(mostWaiting / max(plan.perDay, 1), 2), 7) }
    /// How long the question stands on Today, the widget and the Watch. Its notification can be answered whenever it is
    /// read.
    static let counts: TimeInterval = 60 * 60
    /// This app's prompts; the older app's ids are random letters.
    static let idPrefix = "ci-"
    /// An answer is taken however late, so a write never finds its check-in closed.
    static func open(_ journal: JournalModel) -> Date { journal.clock().addingTimeInterval(counts) }
    /// The chance a prompt came in the minute it did: each block of the window holds one, drawn evenly.
    static func odds(_ plan: Plan) -> Double { min(1, max(Double(plan.perDay), 1) / Double(max(plan.end - plan.start, 1))) }
    /// The shortest window Settings allows, in minutes.
    static let shortestWindow = 180

    /// Never a habit, an amount or a feeling.
    static let title = "Check-in"
    static let body = "Any urge right now?"

    /// Brings notifications and `journal.checkInFacts` into line with the settings. Call on launch and whenever
    /// `settings.revision` changes.
    func refresh() async {
        let now = journal.clock()
        let days = journal.days
        let today = journal.today
        var file = load()
        let plan = Plan(settings)

        // Only a new pace or window redraws: a moment redrawn on app open would no longer be a fair sample.
        if file.plan != plan {
            for i in file.moments.indices where file.moments[i].at > now { file.moments[i].withdrawn = true }
            file.plan = plan
            file.drawn = []
        }
        file.moments.removeAll { $0.at < days.start(of: today.adding(days: -2)) }
        if plan.perDay > 0 {
            for offset in 0..<Self.daysAhead(plan) {
                let day = today.adding(days: offset)
                guard !file.drawn.contains(day.text) else { continue }
                file.moments += Self.draw(day: day, plan: plan, days: days).filter { $0.at > now }
                file.drawn.insert(day.text)
            }
        }
        if journal.tracksMood {
            let coming = file.moments.filter { !$0.withdrawn && $0.at > now }
            MoodAsks.match(coming, odds: Self.odds(plan), journal)
        }
        file.drawn = file.drawn.filter { (DayKey(parsing: $0) ?? today) >= today }
        save(file)

        let answered = Set(journal.checkIns.map { CheckInAnswer.promptID(ofRecord: $0.id, person: journal.uid) })
        let due = file.moments.filter { !$0.withdrawn && !answered.contains($0.id) && $0.at > now }
        let allowed = await notifier.permission() == .allowed
        let wanted = allowed ? Set(due.map(\.id)) : []
        let stale = await notifier.pending().filter { $0.kind == .checkIn && !wanted.contains($0.id) }.map(\.id)
        if !stale.isEmpty { await notifier.cancel(ids: stale) }
        if allowed {
            for moment in due {
                let note = PlannedNotification(id: moment.id, kind: .checkIn, fireAt: moment.at, title: Self.title, body: Self.body)
                // Every hour is past the day's budget by the person's own choice. Otherwise one over it goes unsent; its Need
                // still shows when the app opens.
                if settings.checkInPace == .hourly { await notifier.schedule(note) } else { await notifier.scheduleWithinBudget(note, days: days) }
            }
        }

        journal.checkInFacts =
            plan.perDay == 0
            ? nil
            : CheckInFacts(
                windowStart: plan.start, windowEnd: plan.end,
                moments: file.moments.map {
                    CheckInMoment(id: $0.id, at: $0.at, answered: answered.contains($0.id), withdrawn: $0.withdrawn)
                })
    }

    // MARK: Drawing

    /// What a drawn day depends on; a change to any of it withdraws and redraws.
    struct Plan: Codable, Equatable {
        var perDay: Int
        var start: Int
        var end: Int

        @MainActor init(_ settings: SettingsModel) {
            start = settings.number(.checkInWindowStart)
            let last = settings.number(.checkInWindowEnd)
            // Bedtime clips the window while 3 hours are left.
            let bedtime = settings.number(.bedtime)
            end = bedtime >= start + CheckInSchedule.shortestWindow && bedtime < last ? bedtime : last
            perDay =
                switch settings.checkInPace {
                case .off: 0
                case .once: 1
                case .twice: 2
                case .three: 3
                case .hourly: min(max((end - start) / 60, 1), CheckInSchedule.mostPerDay)
                }
        }
    }

    /// One uniform moment in each equal block of the window, from the system's secure random source.
    static func draw(day: DayKey, plan: Plan, days: DayModel) -> [Moment] {
        guard plan.perDay > 0, plan.end > plan.start else { return [] }
        var random = SystemRandomNumberGenerator()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = days.timeZone
        let midnight = days.start(of: day)
        let block = Double(plan.end - plan.start) * 60 / Double(plan.perDay)
        return (0..<plan.perDay).compactMap { i in
            let second = Int(Double(plan.start) * 60 + block * Double(i) + Double.random(in: 0..<block, using: &random))
            // By wall clock, so a day that changes to or from summer time keeps the window.
            guard
                let at = calendar.date(
                    bySettingHour: second / 3600, minute: second / 60 % 60, second: second % 60, of: midnight)
            else { return nil }
            let tag = String(UInt32.random(in: .min ... .max, using: &random), radix: 36)
            return Moment(id: "\(idPrefix)\(day.text.replacingOccurrences(of: "-", with: ""))-\(i)-\(tag)", at: at)
        }
    }

    // MARK: The prompt file

    struct Moment: Codable, Equatable {
        let id: String
        let at: Date
        var withdrawn = false
    }

    struct File: Codable {
        var plan: Plan?
        var moments: [Moment] = []
        /// Days drawn under `plan`, so a day whose moments have all passed is not drawn again.
        var drawn: Set<String> = []
    }

    /// The moments as they stand, drawing nothing: the published facts, else the sealed file, since a process woken
    /// in the background has not refreshed.
    static func moments(_ journal: JournalModel) -> [CheckInMoment] {
        if let facts = journal.checkInFacts { return facts.moments }
        return (journal.deviceFile(.checkInPrompts)?.read(File.self)?.moments ?? []).map {
            CheckInMoment(id: $0.id, at: $0.at, withdrawn: $0.withdrawn)
        }
    }

    private var promptFile: SealedDeviceFile? { journal.deviceFile(.checkInPrompts) }

    private func load() -> File { promptFile?.read(File.self) ?? File() }

    private func save(_ value: File) { promptFile?.write(value) }
}

extension View {
    /// Keeps the check-in's moments and notifications in line with Settings: on launch, on any settings change, after
    /// an answer and whenever the app comes to the front. Previews and renders keep their seed's moments.
    func keepsCheckInsScheduled() -> some View { modifier(KeepsCheckInsScheduled()) }
}

private struct KeepsCheckInsScheduled: ViewModifier {
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(\.notifier) private var notifier
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content.task(id: Key(revision: settings.revision, active: phase == .active, answered: journal.checkIns.count)) {
            guard phase == .active, !(notifier is PreviewNotifier) else { return }
            await CheckInSchedule(journal: journal, settings: settings, notifier: notifier).refresh()
        }
    }

    private struct Key: Equatable {
        let revision: Int
        let active: Bool
        let answered: Int
    }
}
