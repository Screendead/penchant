import Foundation

// M6's two synced collections (`data-sync-and-sealing.md` section 8): born sealed with the common set (`sealed`,
// `ownerID`, `createdAt`), a field envelope, no plaintext beside it. They join `StoreCollection`, the sweep, backup
// and export in the change that brings their rules from master; until then the app keeps them in memory.

/// A life-event marker (`dateMarkers/{autoId}`): a day and a name, optionally about one habit.
public struct DateMarker: Hashable, Sendable, Identifiable {
    public static let collection = "dateMarkers"
    public static let nameLimit = 60

    public var id: String
    public var day: String
    public var name: String
    public var habitID: String?

    public init(id: String, day: DayKey, name: String, habitID: String? = nil) {
        self.id = id
        self.day = day.text
        self.name = name
        self.habitID = habitID
    }

    public init?(id: String, content c: JSONObject) {
        guard let day = c["day"]?.string, isDayKey(day), let name = c["name"]?.string, !name.isEmpty else { return nil }
        self.id = id
        self.day = day
        self.name = name
        habitID = c["habit"]?.string
    }

    public var content: JSONObject {
        var o = JSONObject(["v": .int(1), "day": .string(day), "name": .string(name)])
        if let habitID { o["habit"] = .string(habitID) }
        return o
    }

    public var dayKey: DayKey? { DayKey(parsing: day) }
}

/// One habit's guess for a week: a range in whole units, and the day it was made or last changed.
public struct CallGuess: Hashable, Sendable {
    public var habitID: String
    public var low: Int
    public var high: Int
    public var madeOn: String

    public init(habitID: String, low: Int, high: Int, madeOn: DayKey) {
        self.habitID = habitID
        self.low = low
        self.high = high
        self.madeOn = madeOn.text
    }

    init?(_ v: JSONValue) {
        guard let o = v.object, let habit = o["habit"]?.string, case .int(let low)? = o["low"], case .int(let high)? = o["high"],
              let made = o["madeOn"]?.string, isDayKey(made), low >= 0, high >= low
        else { return nil }
        habitID = habit
        self.low = Int(low)
        self.high = Int(high)
        madeOn = made
    }

    var json: JSONValue {
        .object(JSONObject(["habit": .string(habitID), "low": .int(Int64(low)), "high": .int(Int64(high)), "madeOn": .string(madeOn)]))
    }
}

/// A week's calls (`calls/{uid}_{the week's Monday}`): one document a week, a guess a habit.
public struct WeekCalls: Hashable, Sendable {
    public static let collection = "calls"

    /// The week's Monday.
    public var week: String
    public var guesses: [CallGuess]

    public init(week: DayKey, guesses: [CallGuess]) {
        self.week = week.text
        self.guesses = guesses
    }

    public init?(content c: JSONObject) {
        guard let week = c["week"]?.string, isDayKey(week), let guesses = c["guesses"]?.array else { return nil }
        self.week = week
        self.guesses = guesses.compactMap(CallGuess.init)
    }

    public var content: JSONObject {
        JSONObject(["v": .int(1), "week": .string(week), "guesses": .array(guesses.map(\.json))])
    }

    /// The rules require the id to start with the uid.
    public static func id(ownerID: String, week: DayKey) -> String { "\(ownerID)_\(week.text)" }

    /// The week with `guess` made or replaced for its habit.
    public func setting(_ guess: CallGuess) -> WeekCalls {
        var next = self
        next.guesses.removeAll { $0.habitID == guess.habitID }
        next.guesses.append(guess)
        return next
    }
}
