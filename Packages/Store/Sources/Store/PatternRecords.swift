import Foundation

// M6's two synced collections (`data-sync-and-sealing.md` section 8): born sealed with the common set (`sealed`,
// `ownerID`, `createdAt`), a field envelope, no plaintext beside it. Written only by `marker.add`, `marker.remove` and
// `callIt.guess`; swept, backed up under `more`, restored with their habit ids renamed and exported.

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

/// One habit's guess for a week, or the training sessions': a range in whole units with the best guess in it, and the day
/// it was made or last changed.
public struct CallGuess: Hashable, Sendable {
    /// Stands where a habit's id does for the training sessions done.
    public static let sessions = "sessions"

    public var habitID: String
    public var low: Int
    public var high: Int
    /// Nil on a guess made before there was one to make.
    public var mid: Int?
    public var madeOn: String

    public init(habitID: String, low: Int, high: Int, mid: Int? = nil, madeOn: DayKey) {
        self.habitID = habitID
        self.low = low
        self.high = high
        self.mid = mid
        self.madeOn = madeOn.text
    }

    init?(_ v: JSONValue) {
        guard let o = v.object, let habit = o["habit"]?.string, case .int(let low)? = o["low"], case .int(let high)? = o["high"],
              let made = o["madeOn"]?.string, isDayKey(made), low >= 0, high >= low
        else { return nil }
        habitID = habit
        self.low = Int(low)
        self.high = Int(high)
        if case .int(let mid)? = o["mid"], mid >= low, mid <= high { self.mid = Int(mid) }
        madeOn = made
    }

    var json: JSONValue {
        var o = JSONObject(["habit": .string(habitID), "low": .int(Int64(low)), "high": .int(Int64(high)), "madeOn": .string(madeOn)])
        if let mid { o["mid"] = .int(Int64(mid)) }
        return .object(o)
    }

    /// The best guess, or the range's middle where none was made.
    public var best: Double { mid.map(Double.init) ?? Double(low + high) / 2 }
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
