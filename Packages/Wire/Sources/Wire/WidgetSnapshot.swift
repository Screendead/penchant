import Foundation

/// What the widgets, controls, intents and the Watch's context read: App Group key `widgets.snapshot`, plaintext,
/// since widgets render on the Lock Screen without the key. Names, units and counts only.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public static let supportedVersion: Int32 = 1
    public static let key = "widgets.snapshot"
    public static let weekDays = 7
    public static let topWindowDays = 30
    public static let topCount = 8
    /// HabitMark's colour count; the style moves on each time the slots wrap.
    public static let colourCount = 5

    public var version: Int32
    /// Absent from snapshots written before logging from a widget existed.
    public var uid: String?
    /// The seven local days `week` covers, oldest first, ending today.
    public var days: [String]
    public var habits: [Habit]
    /// Up to 8 habit ids, most logged in 30 days first, ties by creation order.
    public var top: [String]

    public enum Style: String, Codable, Sendable, CaseIterable { case filled, ring, dotted }

    public struct Habit: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var unitOne: String
        public var unitOther: String
        public var slot: Int32
        public var style: Style
        public var week: [Double]
        public var weekEntries: [Int32]
        public var entries30: Int32

        public func unit(_ count: Double) -> String { count == 1 ? unitOne : unitOther }
    }

    /// As the widgets read it: nil if it does not decode or is another version.
    public init?(data: Data) {
        guard let s = try? JSONDecoder().decode(WidgetSnapshot.self, from: data), s.version == Self.supportedVersion
        else { return nil }
        self = s
    }

    public init(version: Int32, uid: String?, days: [String], habits: [Habit], top: [String]) {
        self.version = version
        self.uid = uid
        self.days = days
        self.habits = habits
        self.top = top
    }

    /// The same snapshot always gives the same bytes: the writer tells a change by them.
    public var data: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(self)) ?? Data()
    }

    /// A habit as the snapshot needs it, archived and locked ones included so the marks match the app's.
    public struct Source: Equatable, Sendable {
        public var id: String
        public var name: String
        public var unitOne: String
        public var unitOther: String
        public var createdAt: Date
        public var archived: Bool
        /// A locked habit's name is a placeholder, so it is left out.
        public var locked: Bool

        public init(
            id: String, name: String, unitOne: String, unitOther: String, createdAt: Date, archived: Bool,
            locked: Bool
        ) {
            self.id = id
            self.name = name
            self.unitOne = unitOne
            self.unitOther = unitOther
            self.createdAt = createdAt
            self.archived = archived
            self.locked = locked
        }
    }

    /// One entry: its habit, its measure (the store's `measureOf`) and when it was made.
    public struct Entry: Equatable, Sendable {
        public var viceID: String
        public var measure: Double
        public var at: Date

        public init(viceID: String, measure: Double, at: Date) {
            self.viceID = viceID
            self.measure = measure
            self.at = at
        }
    }

    /// The snapshot for `today` from every habit and at least the 30 days of entries ending today.
    public static func build(uid: String, habits: [Source], entries: [Entry], today: Date, calendar: Calendar)
        -> WidgetSnapshot
    {
        func add(_ date: Date, _ days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: date) ?? date
        }
        let end = add(calendar.startOfDay(for: today), 1)
        let weekStart = add(end, -weekDays)
        let topStart = add(end, -topWindowDays)
        let days = (0..<weekDays).map { wireDayKey(add(weekStart, $0), calendar) }

        let byCreation = habits.sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.id < $1.id }
        var order: [String: Int] = [:]
        for (i, h) in byCreation.enumerated() { order[h.id] = i }
        let shown = byCreation.filter { !$0.archived && !$0.locked }

        var week: [String: [Double]] = [:]
        var weekEntries: [String: [Int32]] = [:]
        var entries30: [String: Int32] = [:]
        for h in shown {
            week[h.id] = Array(repeating: 0, count: weekDays)
            weekEntries[h.id] = Array(repeating: 0, count: weekDays)
            entries30[h.id] = 0
        }
        for e in entries where entries30[e.viceID] != nil {
            guard e.at >= topStart, e.at < end else { continue }
            entries30[e.viceID]! += 1
            guard e.at >= weekStart,
                let index = calendar.dateComponents([.day], from: weekStart, to: calendar.startOfDay(for: e.at)).day,
                (0..<weekDays).contains(index)
            else { continue }
            week[e.viceID]![index] += e.measure
            weekEntries[e.viceID]![index] += 1
        }

        let ranked = shown.sorted { a, b in
            let (x, y) = (entries30[a.id]!, entries30[b.id]!)
            return x != y ? x > y : order[a.id]! < order[b.id]!
        }
        return WidgetSnapshot(
            version: supportedVersion, uid: uid, days: days,
            habits: shown.map { h in
                let i = order[h.id]!
                return Habit(
                    id: h.id, name: h.name, unitOne: h.unitOne, unitOther: h.unitOther,
                    slot: Int32(i % colourCount), style: Style.allCases[(i / colourCount) % Style.allCases.count],
                    week: week[h.id]!, weekEntries: weekEntries[h.id]!, entries30: entries30[h.id]!)
            },
            top: ranked.prefix(topCount).map(\.id))
    }
}

/// The frozen standing widget's snapshot (App Group key `train.standing`). The plan cuts the widget; this reads
/// what the frozen app left, so a pinned shape is not lost.
public struct TrainStanding: Codable, Equatable, Sendable {
    public static let key = "train.standing"

    public var version: Int32
    public var level: String
    public var progress: Double
    public var toNext: String
    public var streak: Int32
    public var owed: Int32
    public var next: Next?

    public struct Next: Codable, Equatable, Sendable {
        public var title: String
        /// Epoch milliseconds.
        public var at: Double
        public var minutes: Int32
    }

    public init?(data: Data) {
        guard let s = try? JSONDecoder().decode(TrainStanding.self, from: data), s.version == 1 else { return nil }
        self = s
    }
}
