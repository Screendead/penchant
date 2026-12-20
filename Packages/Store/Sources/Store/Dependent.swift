import Foundation

// `dependents` (and `households/{hid}/dependents`), ported from lib/train/kitchen/dependent.dart. File envelope.
// Strict: any field out of bounds refuses the whole child, except `ladder`, which reads as none.

/// The value unless it is absent or JSON `null`: Dart's `json[key] != null`.
func present(_ v: JSONValue?) -> JSONValue? {
    if v == nil || v == .null { return nil }
    return v
}

/// Dart's `[\u0000-\u001F\u007F\u0080-\u009F]`.
func hasC0C1(_ s: String) -> Bool {
    s.unicodeScalars.contains { $0.value < 0x20 || (0x7F...0x9F).contains($0.value) }
}

public enum AllergyKind: String, Sendable { case ige, nonIge = "non_ige", unknown }
public enum MayContain: String, Sendable { case avoid, allow, ask }
public enum LadderBy: String, Sendable { case dietitian, doctor, parent }
public enum MilkKind: String, Sendable { case breast, formula, plant, cows, none }
public enum PlantDrink: String, Sendable { case oat, soya, pea, coconut, almond, hemp, other }
public enum FoodTexture: String, Sendable { case smooth, mashed, soft, family }

public enum DependentBounds {
    public static let name = 40
    public static let allergies = 12
    public static let allergyName = 40
    public static let aliases = 20
    public static let supplements = 6
    public static let supplement = 40
    public static let formula = 40
    public static let maxMl: Int64 = 1500
    public static let dislikes = 200
    public static let notes = 300
    public static let checked = 30
    public static let checkedName = 60
    public static let maxLadderStep: Int64 = 6
    public static let maxSnacks: Int64 = 2
    /// The coach plans for at most this many children (`c1` to `c4`).
    public static let children = 4
}

/// The dependent's `_text`: collapsed, 1 to `max` UTF-16 units, no C0, DEL or C1 control.
func dependentText(_ v: JSONValue?, _ max: Int) -> String? {
    guard let s = v?.string else { return nil }
    let t = DartText.collapse(s)
    guard !t.isEmpty, DartText.length(t) <= max, !hasC0C1(t) else { return nil }
    return t
}

public struct ChildAllergyEntry: Equatable, Sendable {
    public var name: String
    public var kind: AllergyKind
    public var aliases: [String]

    public init(name: String, kind: AllergyKind, aliases: [String] = []) {
        self.name = name
        self.kind = kind
        self.aliases = aliases
    }

    static func read(_ v: JSONValue?) -> ChildAllergyEntry? {
        guard let o = v?.object, let name = dependentText(o["name"], DependentBounds.allergyName),
            let kind: AllergyKind = Read.named(o["kind"])
        else { return nil }
        var aliases = [String]()
        if let raw = present(o["aliases"]) {
            guard let list = raw.array, list.count <= DependentBounds.aliases else { return nil }
            for a in list {
                guard let t = dependentText(a, DependentBounds.allergyName) else { return nil }
                aliases.append(t)
            }
        }
        return ChildAllergyEntry(name: name, kind: kind, aliases: aliases)
    }

    public var json: JSONObject {
        var o = JSONObject(["name": .string(name), "kind": .string(kind.rawValue)])
        if !aliases.isEmpty { o["aliases"] = .array(aliases.map(JSONValue.string)) }
        return o
    }
}

/// Which chart of the ladder table a step was confirmed against: `ladder.chart` in the sealed document.
public struct LadderChartRef: Equatable, Sendable {
    public var id: String
    public var version: Int64

    public init(id: String, version: Int64) {
        self.id = id
        self.version = version
    }

    /// Nil for anything malformed, which makes the step act as 0.
    static func read(_ v: JSONValue?) -> LadderChartRef? {
        guard let o = v?.object, let id = dependentText(o["id"], 40), case .int(let version)? = o["version"], version >= 1
        else { return nil }
        return LadderChartRef(id: id, version: version)
    }

    public var json: JSONObject { JSONObject(["id": .string(id), "version": .int(version)]) }
}

/// The milk-ladder step the parent reports; the coach never sets it. `chart` and `confirmedAt` are the Swift app's
/// (`food-and-household.md` 11a): the frozen app drops them on a re-save, and a malformed one reads as absent rather
/// than refusing the child, since a child who fails to read is checked by nothing.
public struct LadderStep: Equatable, Sendable {
    public var step: Int64
    public var at: String?
    public var by: LadderBy?
    public var chart: LadderChartRef?
    /// The day the parent confirmed the step on this app's confirm page.
    public var confirmedAt: String?

    public init(step: Int64, at: String? = nil, by: LadderBy? = nil, chart: LadderChartRef? = nil, confirmedAt: String? = nil) {
        self.step = step
        self.at = at
        self.by = by
        self.chart = chart
        self.confirmedAt = confirmedAt
    }

    static func read(_ v: JSONValue?) -> LadderStep? {
        guard let o = v?.object, case .int(let step)? = o["step"], step >= 0, step <= DependentBounds.maxLadderStep
        else { return nil }
        let at = validDayKey(o["at"])
        if present(o["at"]) != nil && at == nil { return nil }
        let by: LadderBy? = Read.named(o["by"])
        if present(o["by"]) != nil && by == nil { return nil }
        return LadderStep(
            step: step, at: at, by: by, chart: LadderChartRef.read(o["chart"]), confirmedAt: validDayKey(o["confirmedAt"]))
    }

    /// Every key, the two Swift-only ones included.
    public var json: JSONObject {
        var o = JSONObject(["step": .int(step)])
        if let at { o["at"] = .string(at) }
        if let by { o["by"] = .string(by.rawValue) }
        if let chart { o["chart"] = .object(chart.json) }
        if let confirmedAt { o["confirmedAt"] = .string(confirmedAt) }
        return o
    }
}

public struct MainMilk: Equatable, Sendable {
    public var kind: MilkKind
    public var formula: String?
    public var ml: Int64?
    public var plant: PlantDrink?

    static func read(_ v: JSONValue?) -> MainMilk? {
        guard let o = v?.object, let kind: MilkKind = Read.named(o["kind"]) else { return nil }
        let formula = dependentText(o["formula"], DependentBounds.formula)
        if present(o["formula"]) != nil && formula == nil { return nil }
        var ml: Int64?
        if let raw = present(o["ml"]) {
            guard case .int(let n) = raw, n >= 0, n <= DependentBounds.maxMl else { return nil }
            ml = n
        }
        let plant: PlantDrink? = Read.named(o["plant"])
        if present(o["plant"]) != nil && plant == nil { return nil }
        return MainMilk(kind: kind, formula: formula, ml: ml, plant: plant)
    }

    var json: JSONObject {
        var o = JSONObject(["kind": .string(kind.rawValue)])
        if let formula { o["formula"] = .string(formula) }
        if let ml { o["ml"] = .int(ml) }
        if let plant { o["plant"] = .string(plant.rawValue) }
        return o
    }
}

public struct Dependent: Equatable, Sendable {
    public var name: String
    public var born: String
    public var allergies: [ChildAllergyEntry]
    public var mayContain: MayContain?
    public var soya: Bool?
    public var bakedMilk: Bool?
    public var ladder: LadderStep?
    public var mainMilk: MainMilk?
    public var supplements: [String]
    public var texture: FoodTexture?
    public var dislikes: String?
    public var notes: String?
    public var checked: [String]
    public var eats: Bool
    /// 0 to 2; nil follows the default by age.
    public var snacks: Int64?
    public var nameToCoach: Bool
    public var atMs: Int64

    /// `Dependent.fromJson`: nil when any field is out of bounds.
    public static func read(_ v: JSONValue) -> Dependent? {
        guard let o = v.object, let ver = o["v"]?.number, ver == 1,
            let name = dependentText(o["name"], DependentBounds.name), let born = validDayKey(o["born"]),
            case .int(let at)? = o["at"]
        else { return nil }
        func texts(_ raw: JSONValue?, _ count: Int, _ max: Int) -> [String]? {
            guard let raw = present(raw) else { return [] }
            guard let list = raw.array, list.count <= count else { return nil }
            var out = [String]()
            for x in list {
                guard let t = dependentText(x, max) else { return nil }
                out.append(t)
            }
            return out
        }
        var allergies = [ChildAllergyEntry]()
        if let raw = present(o["allergies"]) {
            guard let list = raw.array, list.count <= DependentBounds.allergies else { return nil }
            for x in list {
                guard let a = ChildAllergyEntry.read(x) else { return nil }
                allergies.append(a)
            }
        }
        let mayContain: MayContain? = Read.named(o["mayContain"])
        // A ladder out of bounds reads as none (step 0, strictly milk-free) rather than refusing the child, whose
        // allergies would then be checked by nothing. Master refuses the child.
        let ladder = LadderStep.read(o["ladder"])
        let milk = MainMilk.read(o["mainMilk"])
        let texture: FoodTexture? = Read.named(o["texture"])
        let dislikes = dependentText(o["dislikes"], DependentBounds.dislikes)
        let notes = dependentText(o["notes"], DependentBounds.notes)
        func bad(_ key: String, _ read: Any?) -> Bool { present(o[key]) != nil && read == nil }
        func optionalBool(_ key: String) -> (ok: Bool, value: Bool?) {
            guard let raw = present(o[key]) else { return (true, nil) }
            return raw.bool.map { (true, $0) } ?? (false, nil)
        }
        let soya = optionalBool("soya")
        let bakedMilk = optionalBool("bakedMilk")
        var snacks: Int64?
        if let raw = present(o["snacks"]) {
            guard case .int(let n) = raw, n >= 0, n <= DependentBounds.maxSnacks else { return nil }
            snacks = n
        }
        guard let supplements = texts(o["supplements"], DependentBounds.supplements, DependentBounds.supplement),
            let checked = texts(o["checked"], DependentBounds.checked, DependentBounds.checkedName),
            !bad("mayContain", mayContain), !bad("mainMilk", milk), !bad("texture", texture),
            !bad("dislikes", dislikes), !bad("notes", notes), soya.ok, bakedMilk.ok,
            let eats = o["eats"]?.bool, let nameToCoach = o["nameToCoach"]?.bool
        else { return nil }
        return Dependent(
            name: name, born: born, allergies: allergies, mayContain: mayContain, soya: soya.value,
            bakedMilk: bakedMilk.value, ladder: ladder, mainMilk: milk, supplements: supplements, texture: texture,
            dislikes: dislikes, notes: notes, checked: checked, eats: eats, snacks: snacks, nameToCoach: nameToCoach,
            atMs: at)
    }

    /// `Dependent.toJson`'s keys and order.
    public var json: JSONObject {
        var o = JSONObject(["v": .int(1), "name": .string(name), "born": .string(born)])
        if !allergies.isEmpty { o["allergies"] = .array(allergies.map { .object($0.json) }) }
        if let mayContain { o["mayContain"] = .string(mayContain.rawValue) }
        if let soya { o["soya"] = .bool(soya) }
        if let bakedMilk { o["bakedMilk"] = .bool(bakedMilk) }
        if let ladder { o["ladder"] = .object(ladder.json) }
        if let mainMilk { o["mainMilk"] = .object(mainMilk.json) }
        if !supplements.isEmpty { o["supplements"] = .array(supplements.map(JSONValue.string)) }
        if let texture { o["texture"] = .string(texture.rawValue) }
        if let dislikes { o["dislikes"] = .string(dislikes) }
        if let notes { o["notes"] = .string(notes) }
        if !checked.isEmpty { o["checked"] = .array(checked.map(JSONValue.string)) }
        o["eats"] = .bool(eats)
        if let snacks { o["snacks"] = .int(snacks) }
        o["nameToCoach"] = .bool(nameToCoach)
        o["at"] = .int(atMs)
        return o
    }
}
