import Foundation

// The small reading helpers the Flutter readers share (lib/train/coach/read.dart, String.trim, RegExp `\s`), with
// Dart's exact character sets, so every typed reader below refuses and keeps what Dart does.

enum DartText {
    /// Dart's `String.trim` whitespace: Unicode White_Space plus U+FEFF.
    static func isTrimSpace(_ u: Unicode.Scalar) -> Bool {
        switch u.value {
        case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default: false
        }
    }

    /// RegExp `\s` in Dart (JavaScript's set): as `trim`'s, less U+0085.
    static func isRegexSpace(_ u: Unicode.Scalar) -> Bool { u.value != 0x85 && isTrimSpace(u) }

    static func trim(_ s: String) -> String {
        let scalars = Array(s.unicodeScalars)
        guard let first = scalars.firstIndex(where: { !isTrimSpace($0) }) else { return "" }
        let last = scalars.lastIndex(where: { !isTrimSpace($0) })!
        var out = String.UnicodeScalarView()
        out.append(contentsOf: scalars[first...last])
        return String(out)
    }

    /// `trim().replaceAll(RegExp(r'\s+'), ' ')`.
    static func collapse(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        var inSpace = false
        for u in trim(s).unicodeScalars {
            if isRegexSpace(u) {
                if !inSpace { out.append(" ") }
                inSpace = true
            } else {
                out.append(u)
                inSpace = false
            }
        }
        return String(out)
    }

    /// Dart's `length`: UTF-16 code units.
    static func length(_ s: String) -> Int { s.utf16.count }

    /// Dart's `substring(0, n)` on UTF-16 units; a split surrogate becomes U+FFFD, as a JSON round trip makes it.
    static func prefix(_ s: String, _ n: Int) -> String { String(decoding: Array(s.utf16.prefix(n)), as: UTF16.self) }

    static func hasControlOrFormat(_ s: String) -> Bool {
        s.unicodeScalars.contains { $0.properties.generalCategory == .control || $0.properties.generalCategory == .format }
    }
}

enum CoachRead {
    /// `textIn`: trimmed, 1 to `max` UTF-16 units, no control or format character (newlines allowed when asked).
    static func text(_ v: JSONValue?, _ max: Int, allowNewlines: Bool = false) -> String? {
        guard let s = v?.string else { return nil }
        let t = DartText.trim(s)
        guard !t.isEmpty, DartText.length(t) <= max else { return nil }
        let checked = allowNewlines ? t.replacingOccurrences(of: "\n", with: "") : t
        return DartText.hasControlOrFormat(checked) ? nil : t
    }

    static func int(_ v: JSONValue?, _ lo: Int64, _ hi: Int64) -> Int64? {
        guard case .int(let i)? = v, i >= lo, i <= hi else { return nil }
        return i
    }

    /// `instantIn`: epoch milliseconds, an integer at least 0.
    static func instant(_ v: JSONValue?) -> Int64? {
        guard case .int(let i)? = v, i >= 0 else { return nil }
        return i
    }

    static func day(_ v: JSONValue?) -> String? { validDayKey(v) }

    /// `mapIn`: the object, or empty for anything else.
    static func map(_ v: JSONValue?) -> JSONObject { v?.object ?? JSONObject() }

    static func list(_ v: JSONValue?) -> [JSONValue] { v?.array ?? [] }

    static func listOf<T>(_ v: JSONValue?, max: Int? = nil, _ read: (JSONValue) -> T?) -> [T] {
        var out = [T]()
        for x in list(v) {
            if let t = read(x) { out.append(t) }
            if let max, out.count == max { break }
        }
        return out
    }

    static func named<E: RawRepresentable>(_ v: JSONValue?) -> E? where E.RawValue == String { Read.named(v) }
}

/// The keys of `o` outside `known`, in their order: what a reseal writes back beside the known fields.
func unknownKeys(_ o: JSONObject, _ known: Set<String>) -> JSONObject { without(o, known) }

/// `kitchenName`: collapsed, 1 to 60 UTF-16 units, no C0 control or DEL.
func kitchenName(_ v: JSONValue?) -> String? {
    guard let s = v?.string else { return nil }
    let n = DartText.collapse(s)
    guard !n.isEmpty, DartText.length(n) <= 60,
        !n.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F })
    else { return nil }
    return n
}

/// `kitchenAmount`: a finite number above 0 to `max`.
func kitchenAmount(_ v: JSONValue?, max: Double = 100_000) -> Double? {
    guard let n = v?.number, n.isFinite, n > 0, n <= max else { return nil }
    return n
}

/// Dart's `String.compareTo`: by UTF-16 code units.
func dartLess(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }
