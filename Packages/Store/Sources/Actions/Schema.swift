import Foundation
import Store

/// A small subset of JSON Schema: what the actions' inputs need, emitted into `actions.schema.json` for the server
/// and run here as the stateless checks. Two keywords are this project's own:
/// - `x-maxUtf16` / `x-minUtf16`: string bounds in UTF-16 units, as the rules and Dart count them (`maxLength`
///   counts code points, so it is never used);
/// - `x-refusal`: the code a broken bound or, on an object, an unknown key refuses with; `shape` when absent. A wrong
///   type or a missing key is always `shape`, as the server's check (functions/coach_turn/catalogue.js) has it.
public indirect enum Schema: Sendable {
    case object(properties: [(String, Schema)], required: [String], refusal: RefusalCode? = nil)
    case string(
        minUTF16: Int? = nil, maxUTF16: Int? = nil, pattern: String? = nil, values: [String]? = nil,
        format: String? = nil, refusal: RefusalCode? = nil)
    case number(exclusiveMinimum: Double? = nil, maximum: Double? = nil, refusal: RefusalCode? = nil)
    case integer(minimum: Int64? = nil, maximum: Int64? = nil, refusal: RefusalCode? = nil)
    case boolean
    case array(items: Schema, maxItems: Int? = nil, refusal: RefusalCode? = nil)
    /// The value, or `null` (which clears it where an action says so).
    case nullable(Schema)

    public static let dayPattern = "^[0-9]{4}-[0-9]{2}-[0-9]{2}$"

    // MARK: Emitting

    public var json: JSONValue {
        var o = JSONObject()
        switch self {
        case .object(let properties, let required, let refusal):
            o["type"] = .string("object")
            o["properties"] = .object(JSONObject(entries: properties.map { ($0.0, $0.1.json) }))
            o["required"] = .array(required.map(JSONValue.string))
            o["additionalProperties"] = .bool(false)
            if let refusal { o["x-refusal"] = .string(refusal.rawValue) }
        case .string(let minU, let maxU, let pattern, let values, let format, let refusal):
            o["type"] = .string("string")
            if let values { o["enum"] = .array(values.map(JSONValue.string)) }
            if let pattern { o["pattern"] = .string(pattern) }
            if let format { o["format"] = .string(format) }
            if let minU { o["x-minUtf16"] = .int(Int64(minU)) }
            if let maxU { o["x-maxUtf16"] = .int(Int64(maxU)) }
            if let refusal { o["x-refusal"] = .string(refusal.rawValue) }
        case .number(let exMin, let max, let refusal):
            o["type"] = .string("number")
            if let exMin { o["exclusiveMinimum"] = .double(exMin) }
            if let max { o["maximum"] = .double(max) }
            if let refusal { o["x-refusal"] = .string(refusal.rawValue) }
        case .integer(let min, let max, let refusal):
            o["type"] = .string("integer")
            if let min { o["minimum"] = .int(min) }
            if let max { o["maximum"] = .int(max) }
            if let refusal { o["x-refusal"] = .string(refusal.rawValue) }
        case .boolean:
            o["type"] = .string("boolean")
        case .array(let items, let maxItems, let refusal):
            o["type"] = .string("array")
            o["items"] = items.json
            if let maxItems { o["maxItems"] = .int(Int64(maxItems)) }
            if let refusal { o["x-refusal"] = .string(refusal.rawValue) }
        case .nullable(let inner):
            o["anyOf"] = .array([inner.json, .object(JSONObject(["type": .string("null")]))])
        }
        return .object(o)
    }

    // MARK: Checking

    /// The first refusal `value` earns, or nil when it fits.
    public func refusal(for value: JSONValue) -> RefusalCode? {
        switch self {
        case .object(let properties, let required, let refusal):
            guard let o = value.object else { return .shape }
            if required.contains(where: { o[$0] == nil }) { return .shape }
            let names = Set(properties.map(\.0))
            if o.keys.contains(where: { !names.contains($0) }) { return refusal ?? .shape }
            for (name, schema) in properties {
                if let v = o[name], let r = schema.refusal(for: v) { return r }
            }
            return nil
        case .string(let minU, let maxU, let pattern, let values, let format, let refusal):
            guard let s = value.string else { return .shape }
            let fail = refusal ?? .shape
            if let values, !values.contains(s) { return fail }
            if let minU, s.utf16.count < minU { return fail }
            if let maxU, s.utf16.count > maxU { return fail }
            if let pattern, s.range(of: pattern, options: .regularExpression) == nil { return fail }
            if format == "date-time", Schema.date(s) == nil { return .shape }
            return nil
        case .number(let exMin, let max, let refusal):
            guard let d = value.number else { return .shape }
            let fail = refusal ?? .shape
            if !d.isFinite { return fail }
            if let exMin, !(d > exMin) { return fail }
            if let max, d > max { return fail }
            return nil
        case .integer(let min, let max, let refusal):
            // A JavaScript server cannot tell 3 from 3.0, so a whole double passes here too.
            let i: Int64
            switch value {
            case .int(let n): i = n
            case .double(let d) where d.isFinite && d.rounded() == d && abs(d) < 9e15: i = Int64(d)
            default: return .shape
            }
            let fail = refusal ?? .shape
            if let min, i < min { return fail }
            if let max, i > max { return fail }
            return nil
        case .boolean:
            return value.bool == nil ? .shape : nil
        case .array(let items, let maxItems, let refusal):
            guard let a = value.array else { return .shape }
            if let maxItems, a.count > maxItems { return refusal ?? .shape }
            for v in a { if let r = items.refusal(for: v) { return r } }
            return nil
        case .nullable(let inner):
            return value.isNull ? nil : inner.refusal(for: value)
        }
    }

    // MARK: Dates

    /// RFC 3339 with an offset, with or without fractional seconds.
    public static func date(_ s: String) -> Date? {
        let whole = ISO8601DateFormatter()
        whole.formatOptions = [.withInternetDateTime]
        let fine = ISO8601DateFormatter()
        fine.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fine.date(from: s) ?? whole.date(from: s)
    }

    public static func text(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: d)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .custom { d, enc in
            var c = enc.singleValueContainer()
            try c.encode(Schema.text(d))
        }
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            let s = try c.decode(String.self)
            guard let date = Schema.date(s) else {
                throw DecodingError.dataCorruptedError(in: c, debugDescription: "not a date-time")
            }
            return date
        }
        return d
    }()
}

/// A field an edit may leave, clear (`null`) or set.
public enum Patch<T: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    case keep
    case clear
    case set(T)

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        self = c.decodeNil() ? .clear : .set(try c.decode(T.self))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .keep: break
        case .clear: try c.encodeNil()
        case .set(let v): try c.encode(v)
        }
    }

    func applied(to old: T?) -> T? {
        switch self {
        case .keep: old
        case .clear: nil
        case .set(let v): v
        }
    }

    var value: T? { if case .set(let v) = self { v } else { nil } }
}

extension KeyedDecodingContainer {
    func patch<T>(_ key: Key) throws -> Patch<T> {
        contains(key) ? try decode(Patch<T>.self, forKey: key) : .keep
    }
}

extension KeyedEncodingContainer {
    mutating func patch<T>(_ p: Patch<T>, _ key: Key) throws {
        if case .keep = p { return }
        try encode(p, forKey: key)
    }
}
