import Foundation

// The habits half of the iPhone-Watch contract. Swift on both sides today, so no Dart vector pins it: the shape is
// the frozen app's (ios/PenchantWatch/WatchModel.swift on master), and its version never changes, since a Watch app
// lagging its phone drops any other version and would go blank. New things go under new keys, gated by `caps`.

/// The iPhone's view of today, replaced whole by each application context, under the key `context`.
public struct WatchContext: Codable, Equatable, Sendable {
    public static let supportedVersion: Int32 = 1
    public static let key = "context"

    public var version: Int32 = supportedVersion
    /// Nil while nobody is signed in on the iPhone: the Watch then shows nothing.
    public var uid: String?
    /// The iPhone's local day that the totals are for, `yyyy-MM-dd`.
    public var day: String
    public var habits: [Habit]
    /// The Watch's logs that the totals count, so the Watch stops adding them.
    public var received: [String]

    public struct Habit: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var unitOne: String
        public var unitOther: String
        public var slot: Int32
        /// filled, ring or dotted.
        public var style: String
        public var today: Double

        public init(
            id: String, name: String, unitOne: String, unitOther: String, slot: Int32, style: String, today: Double
        ) {
            self.id = id
            self.name = name
            self.unitOne = unitOne
            self.unitOther = unitOther
            self.slot = slot
            self.style = style
            self.today = today
        }

        public func unit(_ count: Double) -> String { count == 1 ? unitOne : unitOther }
    }

    public init(uid: String?, day: String, habits: [Habit], received: [String]) {
        self.uid = uid
        self.day = day
        self.habits = habits
        self.received = received
    }

    public static func signedOut(day: String) -> WatchContext {
        WatchContext(uid: nil, day: day, habits: [], received: [])
    }

    public var dictionary: [String: Any] {
        [Self.key: (try? JSONEncoder().encode(self)) ?? Data()]
    }

    public init?(dictionary: [String: Any]) {
        guard let data = dictionary[Self.key] as? Data,
            let context = try? JSONDecoder().decode(WatchContext.self, from: data),
            context.version == Self.supportedVersion
        else { return nil }
        self = context
    }
}

/// One `transferUserInfo` from the Watch: a log, or the Undo of one. A dictionary, not JSON; anything malformed is
/// refused whole.
public struct WatchMessage: Equatable, Sendable {
    public enum Op: String, Sendable { case log, undo }

    public var op: Op
    /// The entry's document id, made on the Watch, so a second delivery names the same entry.
    public var id: String
    /// The account the Watch showed when the log was made: the iPhone writes it for that account or not at all.
    public var uid: String
    public var viceID: String
    /// The tap, in seconds since 1970. On the wire it travels as whole milliseconds, as the frozen Watch app sends
    /// it and reads it; `dictionary` and `init?(dictionary:)` convert.
    public var at: Double

    public init(op: Op, id: String, uid: String, viceID: String, at: Double) {
        self.op = op
        self.id = id
        self.uid = uid
        self.viceID = viceID
        self.at = at
    }

    public var date: Date { Date(timeIntervalSince1970: at) }

    public var dictionary: [String: Any] {
        ["op": op.rawValue, "id": id, "uid": uid, "viceID": viceID, "at": (at * 1000).rounded()]
    }

    public init?(dictionary: [String: Any]) {
        guard let op = (dictionary["op"] as? String).flatMap(Op.init),
            let id = dictionary["id"] as? String, Self.validID(id),
            let uid = dictionary["uid"] as? String, (1...128).contains(uid.count),
            let viceID = dictionary["viceID"] as? String, (1...128).contains(viceID.count), !viceID.contains("/"),
            let ms = dictionary["at"] as? Double, ms.isFinite, ms > 0
        else { return nil }
        self.init(op: op, id: id, uid: uid, viceID: viceID, at: ms / 1000)
    }

    /// Firestore's auto-id alphabet and length.
    public static func validID(_ id: String) -> Bool {
        id.utf8.count == 20
            && id.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) }
    }
}
