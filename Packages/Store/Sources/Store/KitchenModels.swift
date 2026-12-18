import Foundation

// Readers for file-envelope payloads (vector 13), ported from lib/train/body/weigh_in.dart,
// lib/train/kitchen/kitchen_item.dart and lib/household/household_bring_in.dart. Each returns nil where the
// Flutter reader returns null, and writes back with the Flutter `toJson`'s keys and order.

/// A real calendar day as `yyyy-MM-dd` (Dart's `parseDayKey`: `2026-02-30` is refused).
func validDayKey(_ v: JSONValue?) -> String? {
    guard let s = v?.string, isDayKey(s) else { return nil }
    let u = Array(s.utf8).map { Int($0) - 48 }
    let y = u[0] * 1000 + u[1] * 100 + u[2] * 10 + u[3]
    let m = u[5] * 10 + u[6]
    let d = u[8] * 10 + u[9]
    var c = DateComponents(calendar: Calendar(identifier: .gregorian), year: y, month: m, day: d)
    c.timeZone = TimeZone(identifier: "UTC")
    return m >= 1 && m <= 12 && d >= 1 && c.isValidDate ? s : nil
}

func roundedTo(_ v: Double, _ places: Double) -> Double { (v * places).rounded() / places }

public enum WeighInVia: String, Sendable { case sheet, settings, coach }

public struct WeighIn: Equatable, Sendable {
    public var atMs: Int64
    public var kg: Double
    public var waistCm: Double?
    public var neckCm: Double?
    public var hipsCm: Double?
    public var via: WeighInVia

    static func tape(_ v: JSONValue?, _ lo: Double, _ hi: Double) -> Double? {
        guard let n = v?.number, n.isFinite else { return nil }
        let r = roundedTo(n, 10)
        return r >= lo && r <= hi ? r : nil
    }

    public static func read(_ o: JSONObject) -> WeighIn? {
        guard case .int(let at)? = o["at"], let n = o["kg"]?.number, n.isFinite else { return nil }
        let kg = roundedTo(n, 100)
        guard kg >= 20, kg <= 400 else { return nil }
        return WeighIn(
            atMs: at, kg: kg, waistCm: tape(o["waistCm"], 40, 250), neckCm: tape(o["neckCm"], 20, 80),
            hipsCm: tape(o["hipsCm"], 50, 250), via: Read.named(o["via"]) ?? .sheet)
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "at": .int(atMs), "kg": .double(kg)])
        if let waistCm { o["waistCm"] = .double(waistCm) }
        if let neckCm { o["neckCm"] = .double(neckCm) }
        if let hipsCm { o["hipsCm"] = .double(hipsCm) }
        o["via"] = .string(via.rawValue)
        return o
    }
}

public enum KitchenPlace: String, Sendable { case fridge, freezer, cupboard }
public enum KitchenUnit: String, Sendable { case g, ml, item }
public enum KitchenVia: String, Sendable { case coach, person }

public struct KitchenItem: Equatable, Sendable {
    public var name: String
    public var place: KitchenPlace
    /// With `unit`, or neither.
    public var amount: Double?
    public var unit: KitchenUnit?
    public var opened: Bool
    public var useBy: String?
    public var atMs: Int64
    public var via: KitchenVia

    /// Trimmed, runs of whitespace made one space, 1 to 60 UTF-16 units, no control characters.
    static func name(_ v: JSONValue?) -> String? {
        guard let s = v?.string else { return nil }
        let n = s.trimmingCharacters(in: .whitespacesAndNewlines).replacing(/\s+/, with: " ")
        guard !n.isEmpty, n.utf16.count <= 60,
            !n.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F })
        else { return nil }
        return n
    }

    public static func read(_ o: JSONObject) -> KitchenItem? {
        guard let name = name(o["name"]), let place: KitchenPlace = Read.named(o["place"]), case .int(let at)? = o["at"]
        else { return nil }
        let amount = o["amount"]?.number.flatMap { $0.isFinite && $0 > 0 && $0 <= 100_000 ? $0 : nil }
        let unit: KitchenUnit? = Read.named(o["unit"])
        let measured = amount != nil && unit != nil
        return KitchenItem(
            name: name, place: place, amount: measured ? amount : nil, unit: measured ? unit : nil,
            opened: o["opened"] == .bool(true), useBy: validDayKey(o["useBy"]), atMs: at, via: Read.named(o["via"]) ?? .coach)
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "name": .string(name), "place": .string(place.rawValue)])
        if let amount { o["amount"] = .double(amount) }
        if let unit { o["unit"] = .string(unit.rawValue) }
        if opened { o["opened"] = .bool(true) }
        if let useBy { o["useBy"] = .string(useBy) }
        o["at"] = .int(atMs)
        o["via"] = .string(via.rawValue)
        return o
    }
}

/// The household's `settings/broughtIn`: the members whose own shelves were brought in (at most 16 kept).
public struct HouseholdBroughtIn: Equatable, Sendable {
    public var members: [String]

    public static func read(_ o: JSONObject?) -> HouseholdBroughtIn {
        var seen = [String]()
        for v in (o?["members"]?.array ?? []).prefix(16) {
            if let s = v.string, !s.isEmpty, s.utf16.count <= 128, !seen.contains(s) { seen.append(s) }
        }
        return HouseholdBroughtIn(members: seen)
    }

    public var json: JSONObject { JSONObject(["v": .int(1), "members": .array(members.map(JSONValue.string))]) }
}
