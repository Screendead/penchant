import CoachPhone
import Store

extension WireValue {
    /// A stored record's JSON as the wire carries it.
    init(_ value: JSONValue) {
        self = switch value {
        case .null: .null
        case .bool(let b): .bool(b)
        case .int(let i): .number(Double(i))
        case .double(let d): .number(d)
        case .string(let s): .string(s)
        case .array(let a): .array(a.map(WireValue.init))
        case .object(let o): .object(Dictionary(o.map { ($0.key, WireValue($0.value)) }, uniquingKeysWith: { $1 }))
        }
    }
}
