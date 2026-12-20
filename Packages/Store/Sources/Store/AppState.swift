import Foundation

/// `appState/{uid}`: what only this app keeps for the person, apart from the frozen app's `coachState`. File
/// envelope under the journal key; the document's `rev` is the one the rules check.
public struct AppState: Equatable, Sendable {
    /// The content version this build writes; a state with a higher one is shown but never written.
    public static let version: Int64 = 1
    public static let maxBytes = 240 * 1024

    public var v: Int64 = AppState.version
    /// The intake answers under the frozen app's question ids, with the same `answers`, `history` and `stale`.
    public var intake = CoachState.Intake()
    /// The areas whose places the person chose for the bar; nil until they ever chose, empty when they chose none.
    public var areas: Set<String>?
    /// A person alone's dinner time, minutes after midnight; a household keeps its own (`DinnerSettings`).
    public var dinnerMinute: Int?
    /// What a person with no training profile shares with their household, the words version they agreed to and
    /// the name the household calls them; with a profile these stay on it, where the frozen app reads them.
    public var householdShares: [HouseholdShare] = []
    public var householdShareSeen: Int64 = 0
    public var householdName: String?
    /// Whether the frozen app's intake answers were copied in (`copyIntake`), which happens once per account.
    public var intakeCopied = false

    public init() {}

    public var writable: Bool { v <= Self.version }

    /// Never throws: bytes that will not read read as a blank state.
    public static func decode(_ bytes: Data) -> AppState {
        guard let value = try? JSON.decode(bytes) else { return AppState() }
        return read(value)
    }

    public static func read(_ value: JSONValue) -> AppState {
        let m = CoachRead.map(value)
        var s = AppState()
        s.v = CoachRead.int(m["v"], 1, 1 << 20) ?? version
        s.intake = CoachState.Intake.read(m["intake"])
        if let list = m["areas"]?.array { s.areas = Set(list.compactMap(\.string)) }
        s.dinnerMinute = CoachRead.int(m["dinnerMinute"], 0, 1439).map(Int.init)
        if let h = m["household"]?.object {
            s.householdShares = (h["shares"]?.array ?? []).compactMap { $0.string.flatMap(HouseholdShare.init(rawValue:)) }
            s.householdShareSeen = CoachRead.int(h["seen"], 0, 100) ?? 0
            s.householdName = h["name"]?.string
        }
        s.intakeCopied = m["intakeCopiedAt"] != nil
        return s
    }

    public enum Refusal: Error, Sendable {
        /// Written by a later build.
        case readOnly
        case full
    }

    /// `stored` with `change` applied to its JSON, so keys this build does not know survive.
    public static func rewrite(_ stored: Data?, _ change: (inout JSONObject) -> Void) throws(Refusal) -> Data {
        var doc = stored.flatMap { (try? JSON.decode($0))?.object } ?? JSONObject()
        guard (CoachRead.int(doc["v"], 1, 1 << 20) ?? version) <= version else { throw .readOnly }
        change(&doc)
        doc["v"] = .int(version)
        let bytes = JSON.encode(.object(doc))
        guard bytes.count <= maxBytes else { throw .full }
        return bytes
    }

    /// The frozen app's intake (`coachState.intake`) merged into a stored app state as it was answered, times and
    /// earlier answers included, and the copy marked; with no old state, only the mark. An answer this app already
    /// holds is kept over the old one.
    public static func copyIntake(_ old: CoachState.Intake?, into doc: inout JSONObject, atMs: Int64) {
        doc["intakeCopiedAt"] = .int(atMs)
        guard var merged = old?.json else { return }
        for (key, mine) in doc["intake"]?.object ?? JSONObject() {
            if let theirs = merged[key]?.object, let ours = mine.object, ["answers", "history", "stale"].contains(key) {
                var both = theirs
                for (id, value) in ours { both[id] = value }
                merged[key] = .object(both)
            } else {
                merged[key] = mine
            }
        }
        doc["intake"] = .object(merged)
    }

    /// The `areas` value as stored: sorted names.
    public static func areasJSON(_ areas: Set<String>) -> JSONValue { .array(areas.sorted().map(JSONValue.string)) }
}
