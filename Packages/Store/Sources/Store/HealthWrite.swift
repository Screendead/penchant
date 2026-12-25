import Foundation

// Which habit entries go into Apple Health, and as what. The older app wrote these samples, so the identifiers, the
// types and the figures are its own: a sample of ours must replace one of its, never sit beside it.

/// What a habit with a strength is in Health.
public enum HealthWriteKind: String, Codable, CaseIterable, Sendable {
    /// Alcoholic drinks: one per serving whatever its strength.
    case alcohol
    /// Dietary caffeine, in mg.
    case caffeine

    public init?(_ strength: HabitStrength?) {
        guard let strength else { return nil }
        self = strength.unit.alcohol ? .alcohol : .caffeine
    }
}

/// One entry's sample.
public struct HealthSample: Codable, Equatable, Sendable {
    public var habitID: String
    public var kind: HealthWriteKind
    public var value: Double
    /// Milliseconds since the epoch.
    public var atMs: Int64

    public init(habitID: String, kind: HealthWriteKind, value: Double, atMs: Int64) {
        self.habitID = habitID
        self.kind = kind
        self.value = value
        self.atMs = atMs
    }

    public var at: Date { Date(timeIntervalSince1970: Double(atMs) / 1000) }
}

/// What was last put into Health for each entry: kept on this phone, so a delete made while the app was closed is
/// followed and nothing unchanged is written again.
public struct HealthWritten: Codable, Equatable, Sendable {
    public struct Row: Codable, Equatable, Sendable {
        public var sample: HealthSample
        /// Taken out again; kept so that an Undo of the delete can put it back.
        public var gone: Bool

        public init(sample: HealthSample, gone: Bool = false) {
            self.sample = sample
            self.gone = gone
        }
    }

    /// By entry id.
    public var rows: [String: Row]

    public init(rows: [String: Row] = [:]) { self.rows = rows }
}

public enum HealthStep: Equatable, Sendable {
    case write(entryID: String, HealthSample)
    case delete(entryID: String)
}

public enum HealthWrite {
    /// How far back an entry never written before is written.
    public static let days = 30

    public static func syncID(entry id: String) -> String { "penchant.entry.\(id)" }
    public static func habitTag(_ id: String) -> String { "penchant.habit.\(id)" }
    public static let habitKey = "PenchantHabit"

    /// Health replaces a sample by one with the same sync identifier and a higher version.
    public static func version(_ now: Date) -> Int64 { Int64((now.timeIntervalSince1970 * 1000).rounded(.down)) }

    /// What one entry puts in Health: its servings for alcohol; for caffeine its mg at its own strength, else the
    /// habit's. Nil writes nothing.
    public static func value(_ strength: HabitStrength, _ entry: Entry) -> Double? {
        let servings = Measure(quantity: Int(entry.quantity), amount: entry.amount).value
        let value: Double =
            switch HealthWriteKind(strength) {
            case .alcohol: servings
            default: (entry.content.caffeineMg ?? strength.caffeineMg ?? 0) * servings
            }
        return value > 0 ? value : nil
    }

    /// What Health needs done so that it matches the entries of the chosen habits.
    ///
    /// - `entries`: the entries this device holds from `held` on.
    /// - `deleted`: ids an action on this device deleted and `entries` may still hold.
    /// - `restored`: ids an Undo made again that `entries` may not hold yet, or ever (an old one).
    /// - `since`: an entry never written before is written only from here on.
    /// - `confirmed`: the server has answered for `entries`; until then only an entry seen earlier and now gone counts
    ///   as deleted.
    public static func steps(
        habits: [Habit], entries: [Entry], chosen: Set<String>, written: HealthWritten, deleted: Set<String>,
        restored: Set<String>, seen: Set<String>, since: Date, held: Date, confirmed: Bool
    ) -> [HealthStep] {
        let kept = Dictionary(habits.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var steps: [HealthStep] = []
        var present = Set<String>()
        for entry in entries {
            present.insert(entry.id)
            guard !deleted.contains(entry.id), !entry.locked, chosen.contains(entry.viceID),
                let habit = kept[entry.viceID], !habit.locked, let strength = habit.strength,
                let kind = HealthWriteKind(strength)
            else { continue }
            let row = written.rows[entry.id]
            let live = row.flatMap { $0.gone ? nil : $0.sample }
            guard let value = value(strength, entry) else {
                if live != nil { steps.append(.delete(entryID: entry.id)) }
                continue
            }
            let sample = HealthSample(habitID: habit.id, kind: kind, value: value, atMs: version(entry.createdAt.date))
            if live == sample { continue }
            if row == nil, entry.createdAt.date < since { continue }
            // Health replaces within one type only.
            if let live, live.kind != kind { steps.append(.delete(entryID: entry.id)) }
            steps.append(.write(entryID: entry.id, sample))
        }
        for (id, row) in written.rows.sorted(by: { $0.key < $1.key }) where !present.contains(id) && !deleted.contains(id) {
            if restored.contains(id) {
                if row.gone, chosen.contains(row.sample.habitID) { steps.append(.write(entryID: id, row.sample)) }
                continue
            }
            // A habit that went with its entries is an account or a journal going, which leaves Health as it is.
            guard !row.gone, chosen.contains(row.sample.habitID), kept[row.sample.habitID] != nil,
                row.sample.at >= held, confirmed || seen.contains(id)
            else { continue }
            steps.append(.delete(entryID: id))
        }
        return steps
    }
}
