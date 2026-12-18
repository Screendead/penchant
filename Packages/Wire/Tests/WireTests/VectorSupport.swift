import Foundation
import Testing
import Wire

// fixtures/known-answers/23 to 26, made by the frozen Flutter app's own code. Each written case is compared as a
// JSON tree (keys present, strings exact, numbers by value); bytes are not, since Dart writes a whole double as `2.0`
// and orders keys as built, and no reader depends on either.

let london: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/London")!
    return c
}()

func vectors(_ name: String) throws -> [WireJSON] {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("fixtures/known-answers/\(name)")
    let top = try #require(WireJSON.parse(try Data(contentsOf: url)))
    #expect(top["zone"]?.string?.hasPrefix("Europe/London") == true)
    guard case .array(let cases)? = top["cases"] else { throw VectorError.shape(name) }
    return cases
}

enum VectorError: Error { case shape(String) }

/// A local wall-clock `yyyy-MM-ddTHH:mm:ss` in Europe/London.
func local(_ text: String?) throws -> Date {
    let text = try #require(text)
    let n = text.split(whereSeparator: { "-T:".contains($0) }).map { Int($0)! }
    return try #require(london.date(from: DateComponents(
        year: n[0], month: n[1], day: n[2], hour: n[3], minute: n[4], second: n.count > 5 ? n[5] : 0)))
}

func tree<T: Encodable>(_ value: T) throws -> WireJSON {
    try #require(WireJSON.parse(try JSONEncoder().encode(value)))
}

func text(_ json: WireJSON?) throws -> Data {
    Data(try #require(json?.string).utf8)
}

/// Equal as JSON: the same keys, the same strings and bools, numbers equal by value.
func same(_ a: WireJSON?, _ b: WireJSON?) -> Bool {
    switch (a, b) {
    case (nil, nil): return true
    case (.object(let x)?, .object(let y)?):
        return Set(x.keys) == Set(y.keys) && x.keys.allSatisfy { same(x[$0], y[$0]) }
    case (.array(let x)?, .array(let y)?):
        return x.count == y.count && zip(x, y).allSatisfy { same($0, $1) }
    case (let x?, let y?):
        if let p = x.number, let q = y.number { return p == q }
        return x == y
    default: return false
    }
}

extension WireJSON {
    var int32: Int32? { number.map { Int32($0) } }
    var int64: Int64? { number.map { Int64($0) } }
    var list: [WireJSON] {
        if case .array(let a) = self { return a }
        return []
    }
    var isNull: Bool { self == .null }
}
