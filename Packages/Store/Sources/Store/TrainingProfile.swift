import Foundation

// `trainingProfiles/{uid}`, ported from readTrainingProfile and trainingProfileContent in lib/data/training.dart.
// Field envelope under the journal key.

public enum Equipment: String, CaseIterable, Sendable { case pullUpBar, dumbbells, kettlebell, band, bench, gym }
public enum CardioActivity: String, CaseIterable, Sendable { case walking, running, cycling, elliptical, rowing, stairs }
public enum HouseholdShare: String, CaseIterable, Sendable { case diet, targets, cooking }
/// The shop a meal plan's list links to (lib/train/kitchen/supermarket.dart), by its Dart name.
public enum Supermarket: String, CaseIterable, Sendable {
    case tesco, sainsburys, asda, morrisons, ocado, waitrose, aldi, lidl, iceland, marksAndSpencer
}

/// Local midnight of `day` (`yyyy-MM-dd`) in `zone`, as UTC epoch milliseconds.
func midnightMs(_ day: String, _ zone: TimeZone) -> Int64 {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = zone
    let p = day.split(separator: "-").map { Int($0)! }
    let date = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))!
    return Int64((date.timeIntervalSince1970 * 1000).rounded())
}

public struct TrainingProfile: Equatable, Sendable {
    /// The programme's length; `startWeek` clamps into 1 to this.
    public static let programmeWeeks: Int64 = 16
    public static let householdNameMax = 40
    static let keys: Set<String> = [
        "gate", "screenedAt", "startedOn", "startWeek", "birthYear", "restingHr", "bodyKg", "trainAtMinute", "weekdays",
        "equipment", "cardio", "notify", "coachSeesHealth", "coachHealthSeen", "liftsInPounds", "kit", "householdName",
        "buying", "foodBudget", "supermarket", "householdShareOff", "householdShareSeen", "pacingFrom", "pacingSeen",
    ]

    /// When the start week was last chosen (`screenedAt`), UTC epoch milliseconds.
    public var weekSetAtMs: Int64
    public var startedOn: String
    public var birthYear: Int64
    public var startWeek: Int64?
    public var restingHr: Int64?
    public var bodyKg: Double?
    public var trainAtMinute: Int64
    /// 1 (Monday) to 7, ascending.
    public var weekdays: [Int64]
    public var equipment: [Equipment]
    public var cardio: CardioActivity
    public var notify: Bool
    public var coachSeesHealth: Bool
    public var coachHealthSeen: Int64
    public var liftsInPounds: Bool
    /// The loads the person owns (`KitLoads`), as stored: its `Rack` reader is not ported and no vector pins it.
    public var kit: JSONObject?
    public var householdName: String?
    /// An unknown level, a budget out of bounds or an unknown shop reads as absent, and a write leaves it out.
    public var buying: BuyingLevel?
    public var foodBudget: FoodBudget?
    public var supermarket: Supermarket?
    public var householdShares: [HouseholdShare]
    public var householdShareSeen: Int64
    /// Unknown keys, kept on reseal.
    public var rest: JSONObject

    /// nil without a real `startedOn` day and a `birthYear` from 1900 to 2100. `zone` places a missing
    /// `screenedAt` at `startedOn`'s local midnight.
    public static func read(_ c: JSONObject, zone: TimeZone = .current) -> TrainingProfile? {
        guard let startedOn = validDayKey(c["startedOn"]), let birthYear = CoachRead.int(c["birthYear"], 1900, 2100)
        else { return nil }
        var weekdays = [Int64]()
        for d in c["weekdays"]?.array ?? [] {
            if let n = CoachRead.int(d, 1, 7), !weekdays.contains(n) { weekdays.append(n) }
        }
        var equipment = [Equipment]()
        for e in c["equipment"]?.array ?? [] {
            if let x: Equipment = Read.named(e), !equipment.contains(x) { equipment.append(x) }
        }
        let off = Set((c["householdShareOff"]?.array ?? []).compactMap { Read.named($0) as HouseholdShare? })
        let startWeek: Int64? = if case .int(let w)? = c["startWeek"] { min(max(w, 1), programmeWeeks) } else { nil }
        let householdName: String? = c["householdName"]?.string.flatMap {
            let t = DartText.trim($0)
            return !t.isEmpty && DartText.length(t) <= householdNameMax ? t : nil
        }
        let bodyKg = c["bodyKg"]?.number.flatMap { $0.isFinite && $0 >= 20 && $0 <= 400 ? $0 : nil }
        let kit = c["kit"]?.object.flatMap { k -> JSONObject? in
            let kept = JSONObject(entries: k.filter { $0.key == "db" || $0.key == "kb" }.map { ($0.key, $0.value) })
            return kept.isEmpty ? nil : kept
        }
        let weekSetAt: Int64 = if case .int(let ms)? = c["screenedAt"] { ms } else { midnightMs(startedOn, zone) }
        return TrainingProfile(
            weekSetAtMs: weekSetAt, startedOn: startedOn, birthYear: birthYear, startWeek: startWeek,
            restingHr: CoachRead.int(c["restingHr"], 25, 150), bodyKg: bodyKg,
            trainAtMinute: CoachRead.int(c["trainAtMinute"], 0, 24 * 60 - 1) ?? 18 * 60,
            weekdays: weekdays.isEmpty ? [1, 3, 5] : weekdays.sorted(), equipment: equipment,
            cardio: Read.named(c["cardio"]) ?? .walking, notify: c["notify"]?.bool ?? true,
            coachSeesHealth: c["coachSeesHealth"] == .bool(true), coachHealthSeen: CoachRead.int(c["coachHealthSeen"], 0, 100) ?? 0,
            liftsInPounds: c["liftsInPounds"] == .bool(true), kit: kit, householdName: householdName,
            buying: Read.named(c["buying"]), foodBudget: FoodBudget.read(c["foodBudget"]), supermarket: Read.named(c["supermarket"]),
            householdShares: HouseholdShare.allCases.filter { !off.contains($0) },
            householdShareSeen: CoachRead.int(c["householdShareSeen"], 0, 100) ?? 0, rest: unknownKeys(c, keys))
    }

    /// `trainingProfileContent`'s keys and order.
    public var json: JSONObject {
        var o = JSONObject([
            "gate": .string("normal"), "screenedAt": .int(weekSetAtMs), "startedOn": .string(startedOn),
        ])
        if let startWeek { o["startWeek"] = .int(startWeek) }
        o["birthYear"] = .int(birthYear)
        if let restingHr { o["restingHr"] = .int(restingHr) }
        if let bodyKg { o["bodyKg"] = .double(bodyKg) }
        o["trainAtMinute"] = .int(trainAtMinute)
        o["weekdays"] = .array(weekdays.map(JSONValue.int))
        o["equipment"] = .array(equipment.map { .string($0.rawValue) })
        o["cardio"] = .string(cardio.rawValue)
        o["notify"] = .bool(notify)
        o["coachSeesHealth"] = .bool(coachSeesHealth)
        if coachHealthSeen > 0 { o["coachHealthSeen"] = .int(coachHealthSeen) }
        if liftsInPounds { o["liftsInPounds"] = .bool(true) }
        if let kit { o["kit"] = .object(kit) }
        if let householdName { o["householdName"] = .string(householdName) }
        if let buying { o["buying"] = .string(buying.rawValue) }
        if let foodBudget { o["foodBudget"] = .object(foodBudget.json) }
        if let supermarket { o["supermarket"] = .string(supermarket.rawValue) }
        let off = HouseholdShare.allCases.filter { !householdShares.contains($0) }
        if !off.isEmpty { o["householdShareOff"] = .array(off.map { .string($0.rawValue) }) }
        if householdShareSeen > 0 { o["householdShareSeen"] = .int(householdShareSeen) }
        return o
    }
}
