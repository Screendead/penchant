import Engine
import Foundation
import Store

/// What the parser needs of a habit. Built from `Habit`, or directly where a test needs fields the stored
/// reader would refuse (a unit label over 20 units).
public struct WordsHabit: Sendable, Equatable {
    public var id: String
    public var name: String
    public var unit: HabitUnit
    public var unitLabel: String?
    public var unitSingular: String?
    public var createdAtMs: Int64
    public var archived: Bool
    public var locked: Bool
    /// Other names the person uses for it ("flat white" for Coffee). Only the phone tier's grammar reads them.
    public var aliases: [String]

    public init(
        id: String, name: String, unit: HabitUnit = .item, unitLabel: String? = nil, unitSingular: String? = nil,
        createdAtMs: Int64 = 0, archived: Bool = false, locked: Bool = false, aliases: [String] = []
    ) {
        self.id = id
        self.name = name
        self.unit = unit
        self.unitLabel = unitLabel
        self.unitSingular = unitSingular
        self.createdAtMs = createdAtMs
        self.archived = archived
        self.locked = locked
        self.aliases = aliases
    }

    public init(_ h: Habit) {
        self.init(
            id: h.id, name: h.name, unit: h.unit, unitLabel: h.unitLabel, unitSingular: h.unitSingular,
            createdAtMs: h.createdAt.seconds * 1000 + h.createdAt.nanoseconds / 1_000_000, archived: h.archived,
            locked: h.locked, aliases: h.aliases ?? [])
    }

    /// The Flutter app's `units.plural`: the custom label, else the unit's name plus "s".
    public var plural: String { unitLabel ?? unit.rawValue + "s" }
    /// `units.singular`: the custom singular, else the custom label, else the unit's name.
    public var singular: String { unitLabel.map { unitSingular ?? $0 } ?? unit.rawValue }
}

enum LocalTime {
    /// Dart's `DateTime(y, m, d, h, min)` in the calendar's zone: a time that happens twice is its first; a time a
    /// clock change skips is read with the offset before the change, so 01:30 on the spring night is 02:30.
    static func at(_ day: DayKey, _ hour: Int, _ minute: Int, calendar: Calendar) -> Date? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let wall = utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute))
        else { return nil }
        let zone = calendar.timeZone
        let before = zone.secondsFromGMT(for: wall.addingTimeInterval(-86_400))
        let after = zone.secondsFromGMT(for: wall.addingTimeInterval(86_400))
        let real = [before, after].map { wall.addingTimeInterval(TimeInterval(-$0)) }
            .filter { zone.secondsFromGMT(for: $0) == Int(wall.timeIntervalSince($0)) }
        return real.min() ?? wall.addingTimeInterval(TimeInterval(-before))
    }
}
