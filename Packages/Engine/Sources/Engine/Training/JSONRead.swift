import Foundation
import Store

// Readers for the coach's JSON, as the frozen app's `lib/train/coach/read.dart`: each returns nil for a value it
// will not read and never throws. Dart's `int` is only a whole-number literal, so `.double(3)` is not an int here.

enum CoachRead {
    static func object(_ value: JSONValue?) -> JSONObject { value?.object ?? JSONObject() }

    static func int(_ value: JSONValue?, _ min: Int, _ max: Int) -> Int? {
        guard case .int(let i)? = value, i >= Int64(min), i <= Int64(max) else { return nil }
        return Int(i)
    }

    /// Trimmed text of 1 to `max` UTF-16 units with no control or format character.
    static func text(_ value: JSONValue?, _ max: Int, allowNewlines: Bool = false) -> String? {
        guard case .string(let s)? = value else { return nil }
        let t = dartTrim(s)
        if t.isEmpty || t.utf16.count > max { return nil }
        let checked = allowNewlines ? t.replacingOccurrences(of: "\n", with: "") : t
        for scalar in checked.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control, .format: return nil
            default: continue
            }
        }
        return t
    }

    static func name<T: RawRepresentable>(_ values: [T], _ value: JSONValue?) -> T? where T.RawValue == String {
        guard let s = value?.string else { return nil }
        return values.first { $0.rawValue == s }
    }

    /// Dart's `String.trim`: whitespace as Dart defines it, from both ends.
    static func dartTrim(_ s: String) -> String {
        let scalars = Array(s.unicodeScalars)
        func isSpace(_ u: Unicode.Scalar) -> Bool {
            switch u.value {
            case 0x09...0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000,
                0xFEFF:
                true
            default: false
            }
        }
        var lo = 0
        var hi = scalars.count
        while lo < hi, isSpace(scalars[lo]) { lo += 1 }
        while hi > lo, isSpace(scalars[hi - 1]) { hi -= 1 }
        var out = String.UnicodeScalarView()
        out.append(contentsOf: scalars[lo..<hi])
        return String(out)
    }
}

extension JSONObject {
    /// Sets `key` only when `value` is non-nil, as Dart's `'key': ?value`.
    mutating func put(_ key: String, _ value: JSONValue?) {
        if let value { self[key] = value }
    }
}
