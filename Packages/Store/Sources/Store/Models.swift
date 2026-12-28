import Foundation

// Tolerant readers: a stored document never fails to parse. A bad field reads as absent and a legacy shape reads
// as the Flutter app reads it (lib/data/json_fields.dart and each model's fromJson).

public struct Timestamp: Equatable, Sendable {
    public var seconds: Int64
    public var nanoseconds: Int64
    public static let epoch = Timestamp(seconds: 0, nanoseconds: 0)

    package init(seconds: Int64, nanoseconds: Int64) {
        self.seconds = seconds
        self.nanoseconds = nanoseconds
    }
}

public enum Read {
    public static func string(_ v: JSONValue?) -> String { v?.string ?? "" }

    public static func bool(_ v: JSONValue?, fallback: Bool) -> Bool { v?.bool ?? fallback }

    /// An int as is, a finite double rounded half away from zero, a numeric string parsed and rounded; else 0.
    public static func int(_ v: JSONValue?) -> Int64 {
        switch v {
        case .int(let i)?: return i
        case .double(let d)? where d.isFinite: return clamped(d.rounded())
        case .string(let s)?:
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if let i = dartIntParse(t) { return i }
            if let d = Double(t), d.isFinite, !t.lowercased().contains("x") { return clamped(d.rounded()) }
            return 0
        default: return 0
        }
    }

    // Dart's int.tryParse: an optional sign, decimal or 0x hex.
    static func dartIntParse(_ t: String) -> Int64? {
        var body = Substring(t)
        var negative = false
        if let first = body.first, first == "+" || first == "-" {
            negative = first == "-"
            body = body.dropFirst()
        }
        let value: Int64?
        if body.lowercased().hasPrefix("0x") {
            value = Int64(body.dropFirst(2), radix: 16)
        } else {
            value = body.allSatisfy(\.isASCII) && !body.isEmpty ? Int64(body) : nil
        }
        return value.map { negative ? -$0 : $0 }
    }

    static func clamped(_ d: Double) -> Int64 {
        d >= 9.2e18 ? .max : d <= -9.2e18 ? .min : Int64(d)
    }

    /// A positive finite number at most `most`, as a double; else absent.
    public static func within(_ v: JSONValue?, _ most: Double) -> Double? {
        guard let d = v?.number, d.isFinite, d > 0, d <= most else { return nil }
        return d
    }

    /// An entry's optional decimal amount: absent when missing, mistyped or not above zero.
    public static func amount(_ v: JSONValue?) -> Double? {
        guard let d = v?.number, d.isFinite, d > 0 else { return nil }
        return d
    }

    public static func timestamp(_ v: StoredValue?) -> Timestamp {
        if case .timestamp(let s, let n)? = v { return Timestamp(seconds: s, nanoseconds: n) }
        return .epoch
    }

    /// A habit's own unit label or singular: absent when blank or longer than 20 UTF-16 units.
    public static func unitLabel(_ v: JSONValue?) -> String? {
        guard let s = v?.string else { return nil }
        let label = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return label.isEmpty || label.utf16.count > Limits.maxUnitLabelLength ? nil : label
    }

    public static func currency(_ v: JSONValue?) -> String? {
        guard let s = v?.string, s.utf8.count == 3, s.utf8.allSatisfy({ $0 >= 65 && $0 <= 90 }) else { return nil }
        return s
    }

    /// A missing or mistyped list reads as none; a non-string entry is dropped.
    public static func triggers(_ v: JSONValue?) -> [String] { v?.array?.compactMap(\.string) ?? [] }

    /// A habit's other names: nil when never stored (or not a list). Trimmed, blanks, repeats ignoring case and
    /// names over `TextBound.alias` dropped, the first `Limits.maxAliases` kept.
    public static func aliases(_ v: JSONValue?) -> [String]? {
        guard let list = v?.array else { return nil }
        var seen = Set<String>()
        var out: [String] = []
        for item in list {
            guard let t = item.string?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty,
                TextBound.alias.accepts(t), seen.insert(t.lowercased()).inserted
            else { continue }
            out.append(t)
            if out.count == Limits.maxAliases { break }
        }
        return out
    }

    public static func nonEmpty(_ v: JSONValue?) -> String? {
        guard let s = v?.string, !s.isEmpty else { return nil }
        return s
    }

    static func named<E: RawRepresentable>(_ v: JSONValue?) -> E? where E.RawValue == String {
        v?.string.flatMap(E.init(rawValue:))
    }
}

public enum Limits {
    public static let maxUnitLabelLength = 20
    public static let maxCostPerUnit = 100_000.0
    public static let maxLineAmount = 100_000.0
    public static let maxServingMl = 5000.0
    public static let maxAbv = 100.0
    public static let maxDrinkGrams = 100.0
    public static let maxCaffeineMg = 2000.0
    public static let minUrge: Int64 = 1
    public static let maxUrge: Int64 = 5
    public static let maxAliases = 10
}

/// A stored document's content: the opened envelope when sealed, the document itself when plaintext (legacy),
/// nothing when the envelope would not open.
public struct DocumentContent {
    public let fields: JSONObject
    public let locked: Bool

    public init(document: StoredDocument, opened: JSONObject?) {
        if document["sealed"] != nil {
            fields = opened ?? JSONObject()
            locked = opened == nil
        } else {
            fields = BackupTags.encode(document.data)
            locked = false
        }
    }

    /// Opens a personal document's field envelope at `{collection}/{id}`; nil (locked) when it will not open.
    public static func open(_ document: StoredDocument, collection: String, sealer: Sealer) -> JSONObject? {
        guard let envelope = document["sealed"]?.bytes else { return nil }
        return try? sealer.openFields(envelope, context: SealContext.document(collection, document.id))
    }

    public subscript(key: String) -> JSONValue? { fields[key] }
}

// MARK: Habits

public enum HabitUnit: String, CaseIterable, Sendable { case item, time, puff, drink, minute, hour }

public enum HabitCategory: String, CaseIterable, Sendable {
    case alcohol, caffeine, nicotine, cannabis, food, gambling, other
}

public enum LinePeriod: String, Sendable { case day, week }

public struct HabitLine: Equatable, Sendable {
    public var amount: Double
    public var period: LinePeriod

    public init(amount: Double, period: LinePeriod) {
        self.amount = amount
        self.period = period
    }

    /// A missing, mistyped or out-of-range half reads as no line.
    public static func read(_ amount: JSONValue?, _ period: JSONValue?) -> HabitLine? {
        guard let per: LinePeriod = Read.named(period), let a = Read.within(amount, Limits.maxLineAmount) else {
            return nil
        }
        return HabitLine(amount: a, period: per)
    }

    public var content: JSONObject { JSONObject(["lineAmount": .double(amount), "linePeriod": .string(period.rawValue)]) }
}

public enum StrengthUnit: String, Sendable {
    case ukUnit, grams, standardDrink, mg
    var alcohol: Bool { self != .mg }
}

public struct HabitStrength: Equatable, Sendable {
    public var unit: StrengthUnit
    public var servingMl: Double?
    public var abv: Double?
    public var drinkGrams: Double?
    public var caffeineMg: Double?

    public init(
        unit: StrengthUnit, servingMl: Double? = nil, abv: Double? = nil, drinkGrams: Double? = nil, caffeineMg: Double? = nil
    ) {
        self.unit = unit
        self.servingMl = servingMl
        self.abv = abv
        self.drinkGrams = drinkGrams
        self.caffeineMg = caffeineMg
    }

    /// An alcohol definition without its serving size, or a standard drink without its size, reads as none.
    public static func read(_ c: JSONObject) -> HabitStrength? {
        guard let unit: StrengthUnit = Read.named(c["strengthUnit"]) else { return nil }
        guard unit.alcohol else {
            return HabitStrength(unit: .mg, caffeineMg: Read.within(c["caffeineMg"], Limits.maxCaffeineMg))
        }
        let grams = Read.within(c["drinkGrams"], Limits.maxDrinkGrams)
        guard let serving = Read.within(c["servingMl"], Limits.maxServingMl), unit != .standardDrink || grams != nil
        else { return nil }
        return HabitStrength(
            unit: unit, servingMl: serving, abv: Read.within(c["abv"], Limits.maxAbv),
            drinkGrams: unit == .standardDrink ? grams : nil)
    }

    public var content: JSONObject {
        var o = JSONObject(["strengthUnit": .string(unit.rawValue)])
        if let servingMl { o["servingMl"] = .double(servingMl) }
        if let abv { o["abv"] = .double(abv) }
        if let drinkGrams { o["drinkGrams"] = .double(drinkGrams) }
        if let caffeineMg { o["caffeineMg"] = .double(caffeineMg) }
        return o
    }
}

/// An amount of a habit in words: "2 glasses of Wine"; "3 vapes" where the unit already names the habit; and for a unit
/// that says nothing about it, "Cannabis" once and "Cannabis 3 times" or "Coffee, 3" after.
public func amountPhrase(_ number: String, unit: String, name: String) -> String {
    let word = unit.lowercased(), bare = name.lowercased()
    switch word {
    case "time", "times": return number == "1" ? name : "\(name) \(number) \(unit)"
    case "item", "items": return number == "1" ? name : "\(name), \(number)"
    default:
        let named = !bare.isEmpty && !word.isEmpty && (word.contains(bare) || bare.contains(word))
        return named ? "\(number) \(unit)" : "\(number) \(unit) of \(name)"
    }
}

/// A habit (`vices`).
public struct Habit: Equatable, Sendable {
    public static let lockedName = "Locked habit"
    static let contentKeys: Set<String> = [
        "name", "unit", "category", "unitLabel", "unitSingular", "costPerUnit", "currency", "lineAmount",
        "linePeriod", "strengthUnit", "servingMl", "abv", "drinkGrams", "caffeineMg", "aliases",
    ]

    public var id: String
    public var name: String
    public var unit: HabitUnit
    public var ownerID: String
    public var createdAt: Timestamp
    public var archived: Bool
    /// Sealed content this device could not open: name, unit and category are placeholders, never written back.
    public var locked: Bool
    public var category: HabitCategory
    /// False for a document written before the field. An unknown name counts as stored: a later build wrote it.
    public var categoryStored: Bool
    public var unitLabel: String?
    public var unitSingular: String?
    public var costPerUnit: Double?
    public var currency: String?
    public var line: HabitLine?
    public var strength: HabitStrength?
    /// Other names typed and spoken logs match ("cigs" for Cigarettes). Nil: never filled, so the built-in list
    /// may fill it; `[]` stays empty.
    public var aliases: [String]?
    /// Sealed keys this build does not know, kept on reseal.
    public var rest: JSONObject

    public init(id: String, document: StoredDocument, opened: JSONObject?) {
        let c = DocumentContent(document: document, opened: opened)
        self.id = id
        locked = c.locked
        name = c.locked ? Self.lockedName : Read.string(c["name"])
        unit = Read.named(c["unit"]) ?? .item
        ownerID = Read.string(BackupTags.encode(document["ownerID"] ?? .null))
        createdAt = Read.timestamp(document["createdAt"])
        archived = Read.bool(document["archived"].map(BackupTags.encode), fallback: false)
        category = Read.named(c["category"]) ?? .other
        categoryStored = c.locked || c["category"]?.string != nil
        unitLabel = Read.unitLabel(c["unitLabel"])
        unitSingular = Read.unitLabel(c["unitSingular"])
        costPerUnit = Read.within(c["costPerUnit"], Limits.maxCostPerUnit)
        currency = Read.currency(c["currency"])
        line = HabitLine.read(c["lineAmount"], c["linePeriod"])
        strength = HabitStrength.read(c.fields)
        aliases = c.locked ? nil : Read.aliases(c["aliases"])
        rest = opened.map { JSONObject(entries: $0.filter { !Self.contentKeys.contains($0.key) }.map { ($0.key, $0.value) }) }
            ?? JSONObject()
    }
}

// MARK: Entries

public enum LoggedVia: String, Sendable { case oneTap, sheet, widget, spoken, caughtUp, watch, coach, food }

public struct FollowUp: Equatable, Sendable {
    public var question: String
    public var quote: String?
    public var answer: String

    public init(question: String, quote: String?, answer: String) {
        self.question = question
        self.quote = quote
        self.answer = answer
    }

    /// A question without an answer, or an answer without a question, reads as none.
    public static func read(_ c: JSONObject) -> FollowUp? {
        guard let q = c["followUpQuestion"]?.string, !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            let a = c["followUpAnswer"]?.string, !a.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return FollowUp(question: q, quote: Read.nonEmpty(c["followUpQuote"]), answer: a)
    }

    public var content: JSONObject {
        var o = JSONObject(["followUpQuestion": .string(question)])
        if let quote { o["followUpQuote"] = .string(quote) }
        o["followUpAnswer"] = .string(answer)
        return o
    }
}

/// An entry's sealed content.
public struct EntryContent: Equatable, Sendable {
    static let keys: Set<String> = [
        "triggers", "urge", "note", "zone", "writtenAt", "loggedVia", "followUpQuestion", "followUpQuote",
        "followUpAnswer", "abv", "caffeineMg",
    ]

    public var triggers: [String]
    public var urge: Int64?
    public var note: String?
    public var zone: String?
    /// Milliseconds since the epoch, UTC.
    public var writtenAtMs: Int64?
    public var loggedVia: LoggedVia?
    public var followUp: FollowUp?
    public var abv: Double?
    public var caffeineMg: Double?
    public var rest: JSONObject

    public init(_ c: JSONObject, keepRest: Bool) {
        triggers = Read.triggers(c["triggers"])
        if case .int(let u)? = c["urge"], u >= Limits.minUrge, u <= Limits.maxUrge { urge = u } else { urge = nil }
        note = Read.nonEmpty(c["note"])
        zone = Read.nonEmpty(c["zone"])
        writtenAtMs = c["writtenAt"]?.int
        loggedVia = Read.named(c["loggedVia"])
        followUp = FollowUp.read(c)
        abv = Read.within(c["abv"], Limits.maxAbv)
        caffeineMg = Read.within(c["caffeineMg"], Limits.maxCaffeineMg)
        rest = keepRest ? JSONObject(entries: c.filter { !Self.keys.contains($0.key) }.map { ($0.key, $0.value) }) : JSONObject()
    }

    /// The sealed fields in the Flutter app's order, as `ActivityContent.toMap`.
    public var content: JSONObject {
        var o = JSONObject(["triggers": .array(triggers.map(JSONValue.string))])
        if let urge { o["urge"] = .int(urge) }
        if let note { o["note"] = .string(note) }
        if let zone { o["zone"] = .string(zone) }
        if let writtenAtMs { o["writtenAt"] = .int(writtenAtMs) }
        if let loggedVia { o["loggedVia"] = .string(loggedVia.rawValue) }
        if let followUp { for (k, v) in followUp.content { o[k] = v } }
        if let abv { o["abv"] = .double(abv) }
        if let caffeineMg { o["caffeineMg"] = .double(caffeineMg) }
        for (k, v) in rest { o[k] = v }
        return o
    }
}

/// An entry (`activities`). `quantity` and `amount` stay plaintext.
public struct Entry: Equatable, Sendable {
    public var id: String
    public var viceID: String
    public var quantity: Int64
    public var amount: Double?
    public var ownerID: String
    public var createdAt: Timestamp
    public var locked: Bool
    public var content: EntryContent

    /// One not written yet.
    package init(id: String, viceID: String, measure: StoredMeasure, ownerID: String, createdAt: Timestamp, content: EntryContent) {
        self.id = id
        self.viceID = viceID
        quantity = Int64(measure.quantity)
        amount = measure.amount
        self.ownerID = ownerID
        self.createdAt = createdAt
        locked = false
        self.content = content
    }

    public init(id: String, document: StoredDocument, opened: JSONObject?) {
        let c = DocumentContent(document: document, opened: opened)
        let plain = { (k: String) in document[k].map(BackupTags.encode) }
        self.id = id
        viceID = Read.string(plain("viceID"))
        quantity = Read.int(plain("quantity"))
        amount = Read.amount(plain("amount"))
        ownerID = Read.string(plain("ownerID"))
        createdAt = Read.timestamp(document["createdAt"])
        locked = c.locked
        content = EntryContent(c.fields, keepRest: opened != nil)
    }
}
