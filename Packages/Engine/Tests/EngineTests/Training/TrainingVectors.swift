import Foundation
import Store
import Testing

@testable import Engine

// The training vectors come from the frozen Flutter app (fixtures/known-answers/README.md, "Training"). Every
// time in them is a local wall-clock time in Europe/London in January, so UTC.

let london = DayModel(timeZone: TimeZone(identifier: "Europe/London")!)

enum TrainingVectors {
    static func load(_ name: String) throws -> [JSONValue] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("fixtures/known-answers/\(name).json")
        let top = try JSON.decode(try Data(contentsOf: url))
        return try #require(top.object?["cases"]?.array)
    }

    /// The 600 KB programme file, read once per run.
    static let programme: [JSONValue] = (try? load("14-training-programme")) ?? []
}

/// The first path where `got` and `want` differ, or nil when they are equal. Key order counts, as it does in the
/// bytes the app writes.
func firstDifference(_ got: JSONValue, _ want: JSONValue, _ path: String = "") -> String? {
    switch (got, want) {
    case (.object(let g), .object(let w)):
        if g.keys != w.keys { return "\(path): keys \(g.keys) != \(w.keys)" }
        for k in w.keys {
            if let d = firstDifference(g[k]!, w[k]!, "\(path)/\(k)") { return d }
        }
        return nil
    case (.array(let g), .array(let w)):
        if g.count != w.count { return "\(path): \(g.count) items != \(w.count)" }
        for i in w.indices {
            if let d = firstDifference(g[i], w[i], "\(path)/\(i)") { return d }
        }
        return nil
    default:
        return got == want ? nil : "\(path): \(got) != \(want)"
    }
}

/// "2026-01-05T18:00" as an instant.
func localTime(_ text: String) throws -> Date {
    let parts = text.split(separator: "T")
    let day = try #require(DayKey(parsing: String(parts[0])))
    let hm = parts[1].split(separator: ":").map { Int($0)! }
    return london.instant(day, minute: hm[0] * 60 + hm[1])
}

func localText(_ date: Date) -> String {
    let day = london.day(containing: date)
    let minute = Int(date.timeIntervalSince(london.start(of: day))) / 60
    return "\(day.text)T\(minute / 60 < 10 ? "0" : "")\(minute / 60):\(minute % 60 < 10 ? "0" : "")\(minute % 60)"
}

func planJSON(_ p: SessionPlan) -> JSONObject {
    var o = JSONObject()
    o["key"] = .string(p.key)
    o["kind"] = .string(p.kind.rawValue)
    o["title"] = .string(p.title)
    o["minutes"] = .int(Int64(p.minutes))
    o["snapshot"] = snapshotOf(p).map { .object($0.json) } ?? .null
    return o
}

func equipment(_ v: JSONValue?) throws -> Set<Equipment> {
    Set(try (v?.array ?? []).map { try #require(Equipment(rawValue: $0.string ?? "")) })
}

/// The vector's profile as stored, read by Store's reader. The engine reads no birth year; any valid one does.
func profile(_ v: JSONValue?) throws -> TrainingProfile {
    let o = try #require(v?.object)
    let weekSetAt = try localTime(try #require(o["weekSetAt"]?.string))
    var stored = JSONObject([
        "screenedAt": .int(Int64((weekSetAt.timeIntervalSince1970 * 1000).rounded())),
        "startedOn": try #require(o["startedOn"]), "birthYear": .int(1990),
    ])
    if let w = o["startWeek"], !w.isNull { stored["startWeek"] = w }
    for k in ["trainAtMinute", "weekdays", "equipment", "cardio"] { stored[k] = try #require(o[k]) }
    return try #require(TrainingProfile.read(stored, zone: london.timeZone))
}
