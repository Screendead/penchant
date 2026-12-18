import Foundation

/// A JSON document read without a schema, for the readers that must take each field on its own terms (a refused
/// field drops one value, not the document) and for the tests. Numbers keep whether they were written whole.
public enum WireJSON: Equatable, Sendable, Decodable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([WireJSON])
    case object([String: WireJSON])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let i = try? c.decode(Int64.self) { self = .int(i) }
        else if let d = try? c.decode(Double.self) { self = .double(d) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([WireJSON].self) { self = .array(a) }
        else { self = .object(try c.decode([String: WireJSON].self)) }
    }

    /// Nil when `data` is not one JSON document.
    public static func parse(_ data: Data) -> WireJSON? {
        try? JSONDecoder().decode(WireJSON.self, from: data)
    }

    public subscript(key: String) -> WireJSON? {
        if case .object(let o) = self { return o[key] }
        return nil
    }

    public var string: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    public var bool: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }

    /// Any number, as Dart's `num`; never a bool.
    public var number: Double? {
        switch self {
        case .int(let i): Double(i)
        case .double(let d): d
        default: nil
        }
    }
}

/// Dart's `double.round()` as a fixed-width integer, or nil where it would not fit: a wire reader never traps.
func roundedInt64(_ value: Double) -> Int64? {
    let r = value.rounded(.toNearestOrAwayFromZero)
    guard r.isFinite, r >= -9.2e18, r <= 9.2e18 else { return nil }
    return Int64(r)
}

func roundedInt32(_ value: Double) -> Int32? {
    let r = value.rounded(.toNearestOrAwayFromZero)
    guard r.isFinite, r >= Double(Int32.min), r <= Double(Int32.max) else { return nil }
    return Int32(r)
}

public enum WireText {
    /// The longest title sent: today's sessions ride in an application context kept under 4 KiB.
    public static let titleMax = 80

    /// A title over 80 UTF-16 units as its first 79 and an ellipsis, as the frozen app counts. The cut falls on a
    /// scalar boundary, one unit shorter where the frozen app kept half a surrogate pair, which Foundation's
    /// JSONDecoder refuses (fixtures/known-answers/README.md, "Half a surrogate pair").
    public static func title(_ title: String) -> String {
        guard title.utf16.count > titleMax else { return title }
        var units = 0
        var kept = String.UnicodeScalarView()
        for scalar in title.unicodeScalars {
            let width = scalar.utf16.count
            if units + width > titleMax - 1 { break }
            units += width
            kept.append(scalar)
        }
        return String(kept) + "\u{2026}"
    }
}
