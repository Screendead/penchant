import Foundation

/// One document of a born-sealed collection (`StoreCollection.bornSealed`) with its envelope opened: the one shape
/// the point read, the listener and Undo share for urges, check-ins, moods, weigh-ins, sessions and day states.
public struct SealedRecord: Equatable, Sendable, Identifiable {
    public let collection: StoreCollection
    public let document: StoredDocument
    /// Nil when the envelope will not open on this phone.
    public let opened: JSONObject?

    public init(_ collection: StoreCollection, document: StoredDocument, sealer: Sealer) {
        self.collection = collection
        self.document = document
        opened = Self.open(collection, document, sealer)
    }

    static func open(_ c: StoreCollection, _ d: StoredDocument, _ sealer: Sealer) -> JSONObject? {
        let context = SealContext.document(c.rawValue, d.id)
        guard c.fileEnvelope else { return DocumentContent.open(d, collection: c.rawValue, sealer: sealer) }
        guard let envelope = d["sealed"]?.bytes, let bytes = try? sealer.openFile(envelope, context: context) else {
            return nil
        }
        return (try? JSON.decode(bytes))?.object
    }

    public var id: String { document.id }
    public var locked: Bool { opened == nil }
    public var ownerID: String { Read.string(plain(document, "ownerID")) }
    public var createdAt: Timestamp { Read.timestamp(document["createdAt"]) }

    public var urge: Urge? { collection == .urges ? Urge(id: id, document: document, opened: opened) : nil }
    public var mood: Mood? { collection == .moods ? Mood(id: id, document: document, opened: opened) : nil }
    public var checkIn: CheckInContent? { collection == .checkIns ? opened.map(CheckInContent.init) : nil }
    public var weighIn: WeighIn? { collection == .weighIns ? opened.flatMap(WeighIn.read) : nil }
    public var sessionLog: SessionLog? {
        collection == .trainingSessions ? opened.flatMap { SessionLog.read(id: id, $0) } : nil
    }
    public var dayState: DayState? { collection == .dayStates ? opened.flatMap { DayState(document: document, $0) } : nil }
    public var dateMarker: DateMarker? { collection == .dateMarkers ? opened.flatMap { DateMarker(id: id, content: $0) } : nil }
    public var weekCalls: WeekCalls? { collection == .calls ? opened.flatMap(WeekCalls.init(content:)) : nil }
}

/// A saved clean day (`dayStates/{uid}_{day}`): the habits the person said had nothing that day.
public struct DayState: Equatable, Sendable {
    public var day: String
    /// Nil: every habit.
    public var clean: [String]?
    public var via: String?
    public var rest: JSONObject

    static let keys: Set<String> = ["v", "clean", "via"]

    init?(document: StoredDocument, _ c: JSONObject) {
        guard let day = plain(document, "day")?.string, isDayKey(day) else { return nil }
        self.day = day
        clean = c["clean"]?.array?.compactMap(\.string)
        via = Read.nonEmpty(c["via"])
        rest = without(c, Self.keys)
    }

    public static func content(clean: [String]?, via: String) -> JSONObject {
        JSONObject(["v": .int(1), "clean": clean.map { .array($0.map(JSONValue.string)) } ?? .string("all"), "via": .string(via)])
    }

    /// `{uid}_{day}`, as day notes.
    public static func id(ownerID: String, day: DayKey) -> String { "\(ownerID)_\(day.text)" }

    public func covers(_ habitID: String) -> Bool { clean?.contains(habitID) ?? true }
}
