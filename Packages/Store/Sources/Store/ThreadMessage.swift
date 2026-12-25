import Foundation

/// One `coachThread` message's plaintext (`coach-kit-and-actions.md` 5.1), sealed whole in the file envelope. The
/// frozen app never reads `coachThread`, so this reader is the only guard of what is inside: it drops what it cannot
/// read and keeps keys it does not know.
public struct ThreadMessage: Equatable, Sendable {
    public enum Role: String, Sendable { case person, coach }

    /// `type`, `id` and `alt`, where `alt` is the one sentence any reader that does not know `type` shows instead.
    public struct Block: Equatable, Sendable {
        public var type: String
        public var id: String
        public var alt: String
        /// Everything beside `type`, `id` and `alt`.
        public var fields: JSONObject

        public init(type: String, id: String, alt: String, fields: JSONObject = JSONObject()) {
            self.type = type
            self.id = id
            self.alt = alt
            self.fields = fields
        }

        static func read(_ v: JSONValue) -> Block? {
            guard let o = v.object, let type = o["type"]?.string, !type.isEmpty, let id = o["id"]?.string, !id.isEmpty
            else { return nil }
            var fields = o
            for k in ["type", "id", "alt"] { fields[k] = nil }
            return Block(type: type, id: id, alt: o["alt"]?.string ?? "", fields: fields)
        }

        var json: JSONValue {
            var o = JSONObject(["type": .string(type), "id": .string(id), "alt": .string(alt)])
            for (k, v) in fields { o[k] = v }
            return .object(o)
        }
    }

    public static let version: Int64 = 1
    public static let maxBlocks = 12
    public static let maxText = 1500
    /// `StoreCollection.coachThread.fileCap`: the plaintext bound.
    public static let maxBytes = 16384

    public var role: Role
    /// Reads alone: what VoiceOver, the Watch and a spoken reply say for the whole message.
    public var text: String
    /// `phone` or `claude`.
    public var answeredBy: String
    /// The Claude ability that answered, when one did.
    public var ability: String?
    /// The "what I read" line, stored so it survives a relaunch (`coach-brain.md` 9).
    public var read: JSONValue?
    public var blocks: [Block]
    public var actions: [JSONValue]
    public var spoken: Bool
    /// The person's message a reply answers.
    public var answers: String?
    /// The `coachPhotos` documents a person's message was sent with, at most six.
    public var photos: [String]
    /// Keys this build does not know, written back as they came.
    public var rest: JSONObject

    public init(
        role: Role, text: String, answeredBy: String = "phone", ability: String? = nil, read: JSONValue? = nil,
        blocks: [Block] = [], actions: [JSONValue] = [], spoken: Bool = false, answers: String? = nil,
        photos: [String] = [], rest: JSONObject = JSONObject()
    ) {
        self.role = role
        self.text = text
        self.answeredBy = answeredBy
        self.ability = ability
        self.read = read
        self.blocks = blocks
        self.actions = actions
        self.spoken = spoken
        self.answers = answers
        self.photos = photos
        self.rest = rest
    }

    static let keys: Set<String> = ["v", "role", "text", "answeredBy", "ability", "read", "blocks", "actions", "spoken", "answers", "photos"]

    /// Nil for a message this build cannot show: no role it knows, or a newer version.
    public static func read(_ o: JSONObject) -> ThreadMessage? {
        guard let v = o["v"]?.int, v >= 1, v <= version, let role = o["role"]?.string.flatMap(Role.init(rawValue:))
        else { return nil }
        var rest = JSONObject()
        for (k, value) in o where !keys.contains(k) { rest[k] = value }
        return ThreadMessage(
            role: role, text: String((o["text"]?.string ?? "").prefix(maxText)),
            answeredBy: o["answeredBy"]?.string == "claude" ? "claude" : "phone", ability: o["ability"]?.string,
            read: o["read"].flatMap { $0.isNull ? nil : $0 },
            blocks: Array((o["blocks"]?.array ?? []).compactMap(Block.read).prefix(maxBlocks)),
            actions: o["actions"]?.array ?? [], spoken: o["spoken"]?.bool ?? false, answers: o["answers"]?.string,
            photos: Array((o["photos"]?.array ?? []).compactMap { CoachRead.text($0, 128) }.prefix(6)), rest: rest)
    }

    public var json: JSONObject {
        var o = JSONObject([
            "v": .int(Self.version), "role": .string(role.rawValue), "text": .string(String(text.prefix(Self.maxText))),
            "answeredBy": .string(answeredBy),
        ])
        if let ability { o["ability"] = .string(ability) }
        if let read { o["read"] = read }
        o["blocks"] = .array(blocks.prefix(Self.maxBlocks).map(\.json))
        if !actions.isEmpty { o["actions"] = .array(actions) }
        if spoken { o["spoken"] = .bool(true) }
        if let answers { o["answers"] = .string(answers) }
        if !photos.isEmpty { o["photos"] = .array(photos.map(JSONValue.string)) }
        for (k, v) in rest where o[k] == nil { o[k] = v }
        return o
    }

    /// Inside `maxBytes`: chart snapshots go first (a chart redraws from its spec), then the actions, then blocks
    /// from the end, each leaving its `alt` in `text`. Nil only if the text alone is over the bound.
    public func fitted() -> ThreadMessage? {
        var m = self
        m.blocks = Array(m.blocks.prefix(Self.maxBlocks))
        func fits(_ m: ThreadMessage) -> Bool { JSON.encode(m.json).count <= Self.maxBytes }
        if fits(m) { return m }
        for i in m.blocks.indices { m.blocks[i].fields["snapshot"] = nil }
        if fits(m) { return m }
        m.actions = []
        while !fits(m), let last = m.blocks.popLast() {
            if !last.alt.isEmpty, !m.text.contains(last.alt) {
                m.text = String((m.text.isEmpty ? last.alt : m.text + " " + last.alt).prefix(Self.maxText))
            }
        }
        return fits(m) ? m : nil
    }
}
