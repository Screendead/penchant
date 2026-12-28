import Actions
import CoachPhone
import Engine
import Foundation
import Store
import SwiftUI

// The system services M2's screens reach, each behind a protocol with a fake for previews and renders. Screens read
// them from the environment (`\.notifier`, `\.dictation`) and never import the framework behind.

// MARK: Notifications

enum NotifyPermission: Sendable { case notAsked, allowed, denied }

/// One local notification. The words never name a habit or an amount.
struct PlannedNotification: Equatable, Sendable, Identifiable {
    enum Kind: String, Sendable {
        case checkIn, stillThere
        /// "Your reply is ready": names no habit and no content.
        case replyReady
        /// A session is due: names its length, never what it is.
        case sessionDue
        /// A step changed while the phone is locked and no Watch cued it.
        case sessionStep
        /// "How do you feel today?", the morning after a session.
        case morningCheck
        /// The coach asking after the person at a time it picked, in one line of its own.
        case coachCheckIn
        /// The week's weigh-in, at the day and time in Reminders.
        case weighIn
        /// What only the older app sent: a tap on one still shown opens its place.
        case training, week, dayNote, log
    }

    /// The prompt id for a check-in, the urge id for "Still there?".
    let id: String
    let kind: Kind
    let fireAt: Date
    let title: String
    let body: String
}

/// A tap on a delivered notification, or on one of its Lock Screen actions.
struct NotificationTap: Equatable, Sendable {
    let id: String
    let kind: PlannedNotification.Kind
    /// A check-in answered from the Lock Screen: 0 to 5.
    var answer: Int? = nil
    /// "Still there?" answered from the Lock Screen.
    var outcome: UrgeOutcome? = nil
    /// When a check-in was asked.
    var askedAt: Date? = nil
}

/// The day's ceiling on notifications (`today-and-needs.md`, Caps: 6 a day, Jack, 2026-12-18). Check-ins and
/// "Still there?" draw from the same count: those pending for the local day plus those already delivered on it.
enum NotificationBudget {
    static let perDay = 6

    /// How many more may fire on the local day holding `date`.
    static func room(on date: Date, pending: [PlannedNotification], delivered: [PlannedNotification], days: DayModel)
        -> Int
    {
        let day = days.day(containing: date)
        let today = (pending + delivered).filter { days.day(containing: $0.fireAt) == day }
        let checkIns = Set(today.filter { $0.kind == .checkIn }.map(\.id)).count, rest = Set(today.filter { $0.kind != .checkIn }.map(\.id)).count
        // An hourly pace must not silence a session or a weigh-in: check-ins never count for more than half.
        return max(0, perDay - min(checkIns, perDay / 2) - rest)
    }
}

protocol Notifying: Sendable {
    func permission() async -> NotifyPermission
    /// Asks once; false when refused.
    func ask() async -> Bool
    /// Replaces any pending notification with the same id.
    func schedule(_ notification: PlannedNotification) async
    func cancel(ids: [String]) async
    func cancelAll(of kind: PlannedNotification.Kind) async
    func pending() async -> [PlannedNotification]
    /// Notifications still shown in Notification Centre, `fireAt` being when each was delivered.
    func delivered() async -> [PlannedNotification]
    /// Taps, each delivered once; the shell opens the flow for it.
    func taps() -> AsyncStream<NotificationTap>
}

extension Notifying {
    func delivered() async -> [PlannedNotification] { [] }

    /// Room left under the daily ceiling on the local day holding `date`.
    func room(on date: Date, days: DayModel) async -> Int {
        NotificationBudget.room(on: date, pending: await pending(), delivered: await delivered(), days: days)
    }

    /// Schedules `notification` only while its day has room; a notification already pending under its id is
    /// replaced without counting twice. False when the day is full.
    @discardableResult
    func scheduleWithinBudget(_ notification: PlannedNotification, days: DayModel) async -> Bool {
        let pending = await pending()
        let others = pending.filter { $0.id != notification.id }
        let room = NotificationBudget.room(on: notification.fireAt, pending: others, delivered: await delivered(), days: days)
        guard room > 0 else { return false }
        await schedule(notification)
        return true
    }
}

/// Keeps what was scheduled and delivers nothing.
actor PreviewNotifier: Notifying {
    private var planned: [PlannedNotification]
    private let allowed: Bool

    init(planned: [PlannedNotification] = [], allowed: Bool = true) {
        self.planned = planned
        self.allowed = allowed
    }

    func permission() -> NotifyPermission { allowed ? .allowed : .denied }
    func ask() -> Bool { allowed }
    func schedule(_ notification: PlannedNotification) {
        planned.removeAll { $0.id == notification.id }
        planned.append(notification)
    }
    func cancel(ids: [String]) { planned.removeAll { ids.contains($0.id) } }
    func cancelAll(of kind: PlannedNotification.Kind) { planned.removeAll { $0.kind == kind } }
    func pending() -> [PlannedNotification] { planned }
    nonisolated func taps() -> AsyncStream<NotificationTap> { AsyncStream { $0.finish() } }
}

// MARK: Speech

enum DictationEvent: Equatable, Sendable {
    /// The words heard so far; each replaces the last.
    case heard(String)
    case finished(String)
    case failed(DictationFailure)
}

enum DictationFailure: Equatable, Sendable { case denied, unavailable, nothingHeard }

/// On-device speech to text for "type or say it". Nothing heard leaves the phone.
protocol Dictating: Sendable {
    /// False where on-device recognition is missing for `locale`: the bar then shows no microphone.
    func available(for locale: Locale) -> Bool
    /// Starts listening; the stream ends after `.finished` or `.failed`. Asks for permission on first use.
    func listen(locale: Locale) -> AsyncStream<DictationEvent>
    func stop() async
}

/// Says a fixed phrase, a word at a time.
struct PreviewDictation: Dictating {
    var phrase = "two coffees and a 7 for mood"

    func available(for locale: Locale) -> Bool { true }
    func listen(locale: Locale) -> AsyncStream<DictationEvent> {
        AsyncStream { continuation in
            var said: [Substring] = []
            for word in phrase.split(separator: " ") {
                said.append(word)
                continuation.yield(.heard(said.joined(separator: " ")))
            }
            continuation.yield(.finished(phrase))
            continuation.finish()
        }
    }
    func stop() async {}
}

// MARK: Label reading

/// What Vision read from a label, each value only when the label showed it.
struct LabelFields: Equatable, Hashable, Sendable {
    /// Alcohol by volume, percent.
    var abv: Double?
    /// The container's volume in millilitres.
    var volumeMl: Double?
    var caffeineMg: Double?
    var nicotineMg: Double?
    /// The product's name as printed, when one line stood out.
    var name: String?

    /// A nutrition panel's figures by `Nutrient` raw value, per 100 g or ml and per serving; only what was read.
    var per100: [String: Double] = [:]
    var perServing: [String: Double] = [:]
    /// The serving the panel states, in grams or millilitres.
    var servingAmount: Double?

    private static let caffeine = Nutrient.caffeineMg.rawValue

    /// Caffeine printed for 100 ml, "30 mg/100 ml", with the size that says how much is in all of it out of sight.
    var unsized: Bool { caffeineMg == nil && volumeMl == nil && per100[Self.caffeine] != nil }
    var hasCaffeine: Bool { caffeineMg != nil || per100[Self.caffeine] != nil }

    /// Holding `ml`: a figure printed for 100 ml comes to this much in all of it.
    func holding(_ ml: Double?) -> LabelFields {
        var out = self
        out.volumeMl = ml ?? volumeMl
        if let of = out.volumeMl, caffeineMg == nil, let mg = per100[Self.caffeine] { out.caffeineMg = Nutrients.figure(mg * of / 100) }
        return out
    }

    /// What `ml` of it holds: its panel's figures, and its alcohol by its strength.
    func nutrients(in ml: Double) -> [String: Double] {
        var all = per100.mapValues { Nutrients.figure($0 * ml / 100) }
        if let abv, abv > 0 { all[Nutrient.alcoholG.rawValue] = Nutrients.figure(abv / 100 * ml * 0.789) }
        return all
    }

    /// A can or bottle read whole: its figures per 100 ml over its volume, with the caffeine and alcohol it prints for all of
    /// it. Nil without a volume, or for a volume nobody drinks at once.
    var whole: (ml: Double, nutrients: [String: Double])? {
        guard let ml = volumeMl, ml > 0, ml <= 600, !per100.isEmpty || caffeineMg != nil else { return nil }
        var all = nutrients(in: ml)
        if let caffeineMg { all[Self.caffeine] = caffeineMg }
        return (ml, all)
    }

    /// The food it is, with every figure the label printed: per 100 where the panel gave that, the can whole as its serving, else
    /// per serving. `figures.unit` is empty where the serving is not weighed, so nothing says how much 100 of it is.
    func food(name: String) -> FoodSave.Input {
        let name = String(name.prefix(60)), ml = volumeMl != nil
        if let whole {
            let per100 = whole.nutrients.mapValues { Nutrients.figure($0 * 100 / whole.ml) }
            return FoodSave.Input(name: name, figures: FoodFigures(unit: "ml", basis: 100, nutrients: per100), serving: whole.ml, source: "label")
        }
        // A bottle of wine: its strength, and its panel where it has one.
        if let abv, abv > 0 {
            return FoodSave.Input(
                name: name, figures: FoodFigures(unit: "ml", basis: 100, nutrients: nutrients(in: 100)), serving: servingAmount, pack: volumeMl, source: "label")
        }
        if !per100.isEmpty {
            var figures = per100
            // Printed for the whole of it, else for a serving.
            if figures[Nutrient.caffeineMg.rawValue] == nil, let mg = caffeineMg, let of = volumeMl ?? servingAmount, of > 0 {
                figures[Nutrient.caffeineMg.rawValue] = Nutrients.figure(mg * 100 / of)
            }
            return FoodSave.Input(name: name, figures: FoodFigures(unit: ml ? "ml" : "g", basis: 100, nutrients: figures), serving: servingAmount, source: "label")
        }
        var figures = perServing
        if let caffeineMg { figures[Nutrient.caffeineMg.rawValue] = figures[Nutrient.caffeineMg.rawValue] ?? caffeineMg }
        return FoodSave.Input(
            name: name, figures: FoodFigures(unit: servingAmount == nil ? "" : ml ? "ml" : "g", basis: servingAmount ?? 1, nutrients: figures),
            serving: servingAmount, source: "label")
    }

    var isEmpty: Bool {
        abv == nil && volumeMl == nil && caffeineMg == nil && nicotineMg == nil && per100.isEmpty && perServing.isEmpty
    }
}

// MARK: Environment

extension EnvironmentValues {
    @Entry var notifier: any Notifying = PreviewNotifier()
    @Entry var dictation: any Dictating = PreviewDictation()
}

/// The live services, made once in `PenchantApp`. Renders and previews keep the environment's fakes.
struct Services: Sendable {
    var notifier: any Notifying
    var dictation: any Dictating
    var crash: any CrashReporting
    var health: any HealthReading = PreviewHealth()
    var healthWriter: any HealthWriting = PreviewHealthWriter()
    var watch: any WatchLinking = PreviewWatchLink()
    /// The coach's callables. The default plays a script: previews, renders and tests never reach Claude.
    var coach: any CoachTransport = ScriptedCoachTransport()
    var reach: any Reaching = FixedReach()
    var workouts: any WorkoutRunning = PreviewWorkouts()
    var watchWorkouts: any WatchWorkoutLinking = PreviewWatchWorkouts()
    var screenTime: any ScreenTimeWatching = PreviewScreenTime()
    var deviceOwner: any DeviceOwnerAuthing = PreviewDeviceOwnerAuth()
    var diagnostics: any DiagnosticsLogging = PreviewDiagnostics()
    /// App lock's switch on this phone. The default keeps it in memory, off.
    var appLockStore: any AppLockStoring = MemoryAppLockStore()

    static let preview = Services(
        notifier: PreviewNotifier(), dictation: PreviewDictation(), crash: NoCrashReports())
}

extension View {
    func services(_ s: Services) -> some View {
        environment(\.notifier, s.notifier).environment(\.dictation, s.dictation)
            .environment(\.health, s.health).environment(\.watchLink, s.watch)
            .environment(\.workouts, s.workouts).environment(\.watchWorkouts, s.watchWorkouts)
            .environment(\.screenTime, s.screenTime).environment(\.diagnostics, s.diagnostics)
    }
}

// MARK: Crash reporting

/// Crash reports carry the error's type and where it happened, never what the person typed.
protocol CrashReporting: Sendable {
    /// Follows Settings: off sends nothing.
    func setEnabled(_ on: Bool)
    /// A fixed code and numbers only.
    func record(_ code: String, _ values: [String: Int])
}

struct NoCrashReports: CrashReporting {
    func setEnabled(_ on: Bool) {}
    func record(_ code: String, _ values: [String: Int]) {}
}
