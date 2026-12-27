import Foundation
import Store

/// The loads a person's dumbbells and kettlebells can be set to, from `TrainingProfile.kit`: a port of the frozen
/// app's `lib/train/loads.dart` racks. A kind with no entry was never set up, and takes any load.
public func kitLoads(_ kit: JSONObject?) -> [LoadKind: [Double]] {
    var out: [LoadKind: [Double]] = [:]
    for (kind, rack, together) in [(LoadKind.db, "db", 1), (.db2, "db", 2), (.kb, "kb", 1)] {
        guard let r = kit?[rack]?.object, let loads = rackLoads(r, together: together) else { continue }
        out[kind] = loads
    }
    return out
}

/// Nil for a rack that does not read; empty when the person does not own `together` of the implement.
private func rackLoads(_ rack: JSONObject, together: Int) -> [Double]? {
    func centi(_ v: JSONValue?) -> Int? { v?.number.flatMap { $0.isFinite && $0 >= 0 && $0 <= 200 ? Int(($0 * 100).rounded()) : nil } }
    guard let n = rack["n"]?.number, n == 1 || n == 2 else { return nil }
    if together > Int(n) { return [] }
    switch rack["t"]?.string {
    case "list":
        guard let w = rack["w"]?.array else { return nil }
        return Set(w.compactMap(centi)).filter { $0 > 0 }.sorted().map { Double($0) / 100 }
    case "plates":
        guard let handle = centi(rack["h"]), let plates = rack["p"]?.array else { return nil }
        // Plates go on in pairs, one each end; two implements at the same load share the pairs.
        let cap = (20_000 - handle) / 2
        var end: Set<Int> = [0]
        for p in plates.compactMap(\.array) where p.count == 2 {
            guard let w = centi(p[0]), w > 0, let count = p[1].number else { continue }
            for _ in 0..<(Int(count) / (2 * together)) {
                let grown = end.union(end.map { $0 + w }.filter { $0 <= cap })
                if grown == end { break }
                end = grown
            }
        }
        return end.map { handle + 2 * $0 }.filter { $0 > 0 }.sorted().map { Double($0) / 100 }
    default: return nil
    }
}

public let kgPerPound = 0.45359237

/// The load in `loads` nearest `kg`, the lighter of two as near; nil when there are none.
public func nearestLoad(_ loads: [Double], _ kg: Double) -> Double? { loads.min { abs($0 - kg) < abs($1 - kg) } }

/// The loads a set's stepper walks, ascending, in kilograms: the kit's, else every 2.5 kg to 200 (every 5 lb to 440).
/// `kg`, the set's load as it stands, is always among them, so one the kit no longer makes is kept until it is moved off.
public func setLoads(_ kit: [Double], _ kg: Double?, pounds: Bool) -> [Double] {
    var out = !kit.isEmpty ? kit : pounds ? stride(from: 5.0, through: 440, by: 5).map { $0 * kgPerPound } : (1...80).map { Double($0) * 2.5 }
    let shown = { SessionWords.loadNumber($0, pounds: pounds) }
    if let kg, !out.contains(where: { shown($0) == shown(kg) }) { out.append(kg) }
    return out.sorted()
}
