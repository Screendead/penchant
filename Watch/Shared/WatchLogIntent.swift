import AppIntents
import Foundation
import Wire

/// A habit as the Watch's control and complications know it, from the phone's last context.
struct WatchHabitEntity: AppEntity, Identifiable, Hashable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Habit"
    static let defaultQuery = WatchHabitQuery()

    let id: String
    let name: String
    let slot: Int32
    let style: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(id: String, name: String, slot: Int32, style: String) {
        self.id = id
        self.name = name
        self.slot = slot
        self.style = style
    }

    init(_ habit: WatchContext.Habit) {
        self.init(id: habit.id, name: habit.name, slot: habit.slot, style: habit.style)
    }

    static func all() -> [WatchHabitEntity] { (WatchFiles.load().context?.habits ?? []).map(WatchHabitEntity.init) }
}

struct WatchHabitQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WatchHabitEntity] {
        WatchHabitEntity.all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WatchHabitEntity] { WatchHabitEntity.all() }
}

/// The Watch Log control's tap: one of a habit, asked of the phone exactly as a row tap asks. The Watch app logs
/// it through `WatchModel`, so it gets the row's Undo and waiting mark. Run outside the app, it leaves the habit in
/// the App Group for the app, which the system opens.
struct WatchLogIntent: AppIntent {
    static let title: LocalizedStringResource = "Log one"
    static let openAppWhenRun = true

    @Parameter(title: "Habit") var habit: WatchHabitEntity?

    init() {}

    init(habit: WatchHabitEntity) { self.habit = habit }

    /// Set by the Watch app while it runs; logs a habit id there.
    @MainActor static var log: (@MainActor (String) -> Void)?

    func perform() async throws -> some IntentResult {
        guard let id = habit?.id else { return .result() }
        await Self.ask(id)
        return .result()
    }

    @MainActor private static func ask(_ id: String) {
        if let log { log(id) } else { WatchLogInbox.add(id) }
    }
}

/// Habit ids the control tapped while the Watch app was not running, for the app to log when it starts. Ids and
/// times only.
enum WatchLogInbox {
    private static let key = "watch.control.inbox"
    /// A control tap older than this is not logged late.
    static let patience: TimeInterval = 600

    private static var defaults: UserDefaults? { UserDefaults(suiteName: AppGroup.id) }

    static func add(_ habitID: String, at: Date = Date()) {
        var taps = defaults?.array(forKey: key) as? [[String: Any]] ?? []
        taps.append(["id": habitID, "at": at.timeIntervalSince1970])
        defaults?.set(Array(taps.suffix(20)), forKey: key)
    }

    /// The fresh taps, oldest first, emptying the inbox.
    static func drain(now: Date = Date()) -> [String] {
        let taps = defaults?.array(forKey: key) as? [[String: Any]] ?? []
        defaults?.removeObject(forKey: key)
        return taps.compactMap { tap in
            guard let id = tap["id"] as? String, let at = tap["at"] as? Double,
                now.timeIntervalSince1970 - at < patience
            else { return nil }
            return id
        }
    }
}
