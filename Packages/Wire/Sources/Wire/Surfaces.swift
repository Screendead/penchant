import Foundation

public enum AppGroup {
    public static let id = "group.com.screendead.penchant"
}

/// What a widget, control, Siri or the Watch asks the iPhone app to do. Ids, an amount and a time only: a line may
/// wait in the plaintext handoff file, so the type has no free text and no check-in, mood or urge field.
public struct ActionRequest: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        case log = "entry.log"
        /// Takes back the entry whose id is `requestId`.
        case undo
    }

    public enum Via: String, Codable, Sendable, CaseIterable { case widget, watch, siri, control }

    public var kind: Kind
    /// The entry's document id, minted at the tap, so a request that arrives twice writes once.
    public var requestId: String
    public var habitId: String
    public var quantity: Double
    /// Seconds since 1970, at the tap.
    public var madeAt: Double
    public var via: Via

    public var id: String { "\(kind.rawValue):\(requestId)" }

    public init(kind: Kind, requestId: String, habitId: String, quantity: Double = 1, madeAt: Double, via: Via) {
        self.kind = kind
        self.requestId = requestId
        self.habitId = habitId
        self.quantity = quantity
        self.madeAt = madeAt
        self.via = via
    }

    public static func log(habitId: String, quantity: Double = 1, at: Date = Date(), via: Via) -> ActionRequest {
        ActionRequest(
            kind: .log, requestId: mintID(), habitId: habitId, quantity: quantity, madeAt: at.timeIntervalSince1970,
            via: via)
    }

    public func undone(at: Date = Date()) -> ActionRequest {
        ActionRequest(
            kind: .undo, requestId: requestId, habitId: habitId, quantity: quantity, madeAt: at.timeIntervalSince1970,
            via: via)
    }

    public var isValid: Bool {
        WatchMessage.validID(requestId) && !habitId.isEmpty && habitId.utf16.count <= 128 && quantity.isFinite
            && quantity > 0 && quantity <= 1000 && madeAt.isFinite && madeAt > 0
    }

    static let idAlphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")

    /// A 20-character document id in Firestore's alphabet.
    public static func mintID() -> String {
        var generator = SystemRandomNumberGenerator()
        return String((0..<20).map { _ in idAlphabet.randomElement(using: &generator)! })
    }
}

/// The one check-in while it can still be answered. An answer is 0 to 5.
public struct DueCheckIn: Codable, Equatable, Sendable {
    public static let answers: ClosedRange<Int32> = 0...5

    public var id: String
    /// Seconds since 1970.
    public var promptedAt: Double
    public var closesAt: Double

    public init(id: String, promptedAt: Double, closesAt: Double) {
        self.id = id
        self.promptedAt = promptedAt
        self.closesAt = closesAt
    }

    public func open(at now: Date) -> Bool { now.timeIntervalSince1970 < closesAt }
}

/// The top of Today's list in words the Lock Screen may show: never a habit, an amount, a mood or a note.
public struct NextNeed: Codable, Equatable, Sendable {
    /// The engine's `NeedKind` name.
    public var kind: String
    public var words: String
    /// How many more wait behind it.
    public var more: Int32
    /// The record the Need is about (`NeedID.subject`): an id, never a name.
    public var subject: String?
    /// The local day the Need is for, `yyyy-MM-dd`.
    public var day: String?
    /// The catalogue action that resolves the Need in one tap from the widget (Mark done:
    /// `session.logWithoutPlayer`), nil when it needs the app.
    public var tap: String?

    public init(kind: String, words: String, more: Int32 = 0, subject: String? = nil, day: String? = nil, tap: String? = nil) {
        self.kind = kind
        self.words = words
        self.more = more
        self.subject = subject
        self.day = day
        self.tap = tap
    }
}

/// A log made from outside the app, for the widget's Undo and "What was going on?" windows.
public struct LastLog: Codable, Equatable, Sendable {
    public static let undoSeconds: Double = 5
    public static let noteSeconds: Double = 300

    public var requestId: String
    public var habitId: String
    public var at: Double

    public init(requestId: String, habitId: String, at: Double) {
        self.requestId = requestId
        self.habitId = habitId
        self.at = at
    }

    public func canUndo(at now: Date) -> Bool { now.timeIntervalSince1970 - at < Self.undoSeconds }
    public func canAddNote(at now: Date) -> Bool { now.timeIntervalSince1970 - at < Self.noteSeconds }
}

/// What widgets and controls read beside `WidgetSnapshot`: the theme's id and what is next. Plaintext in the App
/// Group, so it holds only what the Lock Screen may show.
public struct SurfaceState: Codable, Equatable, Sendable {
    public static let supportedVersion: Int32 = 1

    public var version: Int32
    public var theme: String
    public var next: NextNeed?
    public var checkIn: DueCheckIn?
    public var lastLog: LastLog?
    /// Weeks in a row with every planned session done or logged, for the medium Next widget. Nil: no plan.
    public var weekStreak: Int32?
    /// Sessions this week still owed.
    public var owed: Int32?

    public init(
        theme: String = "paper", next: NextNeed? = nil, checkIn: DueCheckIn? = nil, lastLog: LastLog? = nil,
        weekStreak: Int32? = nil, owed: Int32? = nil
    ) {
        version = Self.supportedVersion
        self.theme = theme
        self.next = next
        self.checkIn = checkIn
        self.lastLog = lastLog
        self.weekStreak = weekStreak
        self.owed = owed
    }
}

/// What the iPhone adds to the Watch's application context beside `WatchContext`, under keys an older watch
/// ignores. `WatchContext` itself stays version 1.
public struct WatchExtras: Equatable, Sendable {
    public static let capsKey = "caps"
    public static let checkInKey = "checkin"
    public static let themeKey = "theme"
    /// The phone takes `op: "checkin"`.
    public static let checkInCap = "checkin"

    public var caps: [String]
    public var checkIn: DueCheckIn?
    public var theme: String

    public init(caps: [String] = [], checkIn: DueCheckIn? = nil, theme: String = "paper") {
        self.caps = caps
        self.checkIn = checkIn
        self.theme = theme
    }

    public var dictionary: [String: Any] {
        var out: [String: Any] = [Self.capsKey: caps, Self.themeKey: theme]
        if let checkIn {
            out[Self.checkInKey] = ["id": checkIn.id, "at": checkIn.promptedAt, "closes": checkIn.closesAt]
        }
        return out
    }

    public init(dictionary: [String: Any]) {
        caps = (dictionary[Self.capsKey] as? [String]) ?? []
        theme = (dictionary[Self.themeKey] as? String) ?? "paper"
        if let raw = dictionary[Self.checkInKey] as? [String: Any], let id = raw["id"] as? String, !id.isEmpty,
            let at = raw["at"] as? Double, let closes = raw["closes"] as? Double
        {
            checkIn = DueCheckIn(id: id, promptedAt: at, closesAt: closes)
        }
    }
}

/// The Watch's answer to the due check-in. Sent only to a phone whose `caps` list `checkin`; never queued in a file.
public struct WatchCheckInAnswer: Equatable, Sendable {
    public static let op = "checkin"

    public var id: String
    public var uid: String
    public var answer: Int32
    /// Seconds since 1970, on the watch.
    public var at: Double

    public init(id: String, uid: String, answer: Int32, at: Double) {
        self.id = id
        self.uid = uid
        self.answer = answer
        self.at = at
    }

    public var dictionary: [String: Any] { ["op": Self.op, "id": id, "uid": uid, "answer": Int(answer), "at": at] }

    public init?(dictionary: [String: Any]) {
        guard dictionary["op"] as? String == Self.op, let id = dictionary["id"] as? String, !id.isEmpty,
            id.utf16.count <= 128, let uid = dictionary["uid"] as? String, !uid.isEmpty,
            let raw = dictionary["answer"] as? Int, let answer = Int32(exactly: raw),
            DueCheckIn.answers.contains(answer), let at = dictionary["at"] as? Double, at.isFinite, at > 0
        else { return nil }
        self.init(id: id, uid: uid, answer: answer, at: at)
    }
}

/// The App Group's files: the snapshot and state the app writes for widgets and controls, and the handoff file a
/// surface appends to when it runs outside the app's process. `directory` nil (no App Group in an unsigned test
/// host) reads nothing and writes nowhere.
public struct SurfaceFiles: Sendable {
    public static let snapshotName = "widgets.snapshot.json"
    public static let stateName = "surfaces.state.json"
    public static let handoffName = "handoff.json"

    public let directory: URL?

    public init(directory: URL?) { self.directory = directory }

    public static var appGroup: SurfaceFiles {
        SurfaceFiles(directory: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id))
    }

    public func snapshot() -> WidgetSnapshot? { read(Self.snapshotName).flatMap(WidgetSnapshot.init(data:)) }

    public func state() -> SurfaceState? {
        guard let state = read(Self.stateName).flatMap({ try? JSONDecoder().decode(SurfaceState.self, from: $0) }),
            state.version == SurfaceState.supportedVersion
        else { return nil }
        return state
    }

    /// False when nothing changed, so the caller reloads widgets only on a real change.
    @discardableResult
    public func write(_ snapshot: WidgetSnapshot) -> Bool { write(snapshot.data, to: Self.snapshotName) }

    @discardableResult
    public func write(_ state: SurfaceState) -> Bool {
        // Sorted keys: an unchanged state must encode to the same bytes, or every write counts as a change.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(state) else { return false }
        return write(data, to: Self.stateName)
    }

    /// Sign-out: nothing of the last person stays.
    public func clear() {
        guard let directory else { return }
        for name in [Self.snapshotName, Self.stateName, Self.handoffName] {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    public func handoff() -> [ActionRequest] {
        guard let data = read(Self.handoffName) else { return [] }
        return ((try? JSONDecoder().decode([Lossy].self, from: data)) ?? []).compactMap(\.request).filter(\.isValid)
    }

    public func appendHandoff(_ request: ActionRequest) {
        guard request.isValid else { return }
        var all = handoff().filter { $0.id != request.id }
        all.append(request)
        writeHandoff(all)
    }

    /// The waiting requests, oldest first; the file is emptied.
    public func drainHandoff() -> [ActionRequest] {
        let all = handoff()
        if !all.isEmpty { writeHandoff([]) }
        return all.sorted { $0.madeAt < $1.madeAt }
    }

    private func writeHandoff(_ requests: [ActionRequest]) {
        guard let data = try? JSONEncoder().encode(requests) else { return }
        write(data, to: Self.handoffName)
    }

    private func read(_ name: String) -> Data? {
        directory.flatMap { try? Data(contentsOf: $0.appendingPathComponent(name)) }
    }

    @discardableResult
    private func write(_ data: Data, to name: String) -> Bool {
        guard let directory, read(name) != data else { return false }
        return (try? data.write(to: directory.appendingPathComponent(name), options: .atomic)) != nil
    }

    /// One line a newer build wrote in a shape this one cannot read is dropped, not the whole file.
    private struct Lossy: Decodable {
        let request: ActionRequest?
        init(from decoder: Decoder) throws { request = try? ActionRequest(from: decoder) }
    }
}
