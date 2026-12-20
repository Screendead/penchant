import Foundation
import Store

/// Cells as the frozen app's export writes them (`lib/account/export.dart`), so a sheet built on its files reads ours.
public enum ExportCells {
    /// Dart's `DateTime.toUtc().toIso8601String()`: milliseconds always, microseconds when there are any.
    public static func iso(_ t: Timestamp) -> String { iso(seconds: t.seconds, micros: t.nanoseconds / 1000) }

    public static func iso(ms: Int64) -> String {
        let (s, r) = ms.quotientAndRemainder(dividingBy: 1000)
        return r < 0 ? iso(seconds: s - 1, micros: (r + 1000) * 1000) : iso(seconds: s, micros: r * 1000)
    }

    static func iso(seconds: Int64, micros: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(seconds))
        let c = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let head = String(
            format: "%04d-%02d-%02dT%02d:%02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0,
            c.second ?? 0)
        let fraction = micros % 1000 == 0 ? String(format: "%03lld", micros / 1000) : String(format: "%06lld", micros)
        return head + "." + fraction + "Z"
    }

    /// Dart's `toIso8601String().substring(0, 16)` of a local time: `2026-12-20T09:05`.
    public static func local16(ms: Int64, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let date = Date(timeIntervalSince1970: Double(ms) / 1000)
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d-%02d-%02dT%02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }

    /// Dart's `'$value'` of a double: `2.0`, `0.5`.
    public static func dart(_ d: Double?) -> String? { d.map(JSON.dartDouble) }

    /// `numberOut`: a whole double as an integer, `2` not `2.0`.
    public static func number(_ d: Double?) -> String? {
        guard let d else { return nil }
        return d == d.rounded() && abs(d) < 9.2e18 ? String(Int64(d)) : JSON.dartDouble(d)
    }

    public static func int(_ i: Int64?) -> String? { i.map { String($0) } }
    public static func int(_ i: Int?) -> String? { i.map { String($0) } }
    public static func bool(_ b: Bool?) -> String? { b.map { $0 ? "true" : "false" } }

    /// A plaintext field as a cell: what `'$value'` gives for a number, the ISO time for a timestamp.
    public static func stored(_ v: StoredValue?) -> String? {
        switch v {
        case .none, .null?: nil
        case .bool(let b)?: bool(b)
        case .int(let i)?: String(i)
        case .double(let d)?: JSON.dartDouble(d)
        case .string(let s)?: s
        case .timestamp(let s, let n)?: iso(seconds: s, micros: n / 1000)
        default: nil
        }
    }

    /// Dart's `_plain`: a stored value as JSON, times as ISO strings and bytes as base64.
    public static func plain(_ v: StoredValue) -> JSONValue {
        switch v {
        case .null: .null
        case .bool(let b): .bool(b)
        case .int(let i): .int(i)
        case .double(let d): .double(d)
        case .string(let s): .string(s)
        case .timestamp(let s, let n): .string(iso(seconds: s, micros: n / 1000))
        case .bytes(let b): .string(b.base64EncodedString())
        case .array(let a): .array(a.map(plain))
        case .map(let m): .object(JSONObject(entries: m.map { ($0.key, plain($0.value)) }))
        }
    }

    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
}
