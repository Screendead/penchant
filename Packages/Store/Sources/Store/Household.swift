import Foundation

// The household as a member's phone opens it (lib/household/household_service.dart `resolve`), its food settings
// (lib/household/household_food.dart) and the member's own summary as their phone writes it
// (lib/household/household_summary.dart and household_summary_providers.dart). This build writes only the summary;
// every other shelf is read and left as the frozen app wrote it.

/// `households/{hid}`: the plaintext membership.
public struct HouseholdRecord: Equatable, Sendable {
    public var hid: String
    public var members: [String]
    public var createdBy: String
    public var keyID: String
    public var createdAtMs: Int64?

    public init(hid: String, members: [String], createdBy: String, keyID: String, createdAtMs: Int64?) {
        self.hid = hid
        self.members = members
        self.createdBy = createdBy
        self.keyID = keyID
        self.createdAtMs = createdAtMs
    }

    /// `FirestoreHouseholdRemote._record`: nil without a members list, a creator and a key id.
    public static func read(_ d: StoredDocument) -> HouseholdRecord? {
        guard case .array(let list)? = d["members"], let createdBy = d["createdBy"]?.string, let keyID = d["keyID"]?.string
        else { return nil }
        var ms: Int64?
        if case .timestamp(let s, let n)? = d["createdAt"] { ms = s * 1000 + n / 1_000_000 }
        return HouseholdRecord(
            hid: d.id, members: list.compactMap(\.string), createdBy: createdBy, keyID: keyID, createdAtMs: ms)
    }
}

/// The shelves under `households/{hid}`, as `HouseholdShelf` names them on master.
public enum HouseholdShelfName: String, CaseIterable, Sendable {
    case kitchenItems, mealPlans, dependents, batches, settings
}

extension HouseholdShelfName {
    /// Every collection under `households/{hid}` but the keys and summaries: the frozen app's five, then the two only
    /// the Swift app writes. Dissolve and the move to a fresh key cover all of them; `allCases` stays the backup's
    /// shelves, which the frozen app's restore reads.
    public static let everyShelf: [String] = allCases.map(\.rawValue) + [FoodShelf.mealExtras.rawValue, FoodShelf.eveningSpans.rawValue]
}

/// An open household: its record and the key its shelves are sealed with.
public struct HouseholdOpened: Equatable, Sendable {
    public var record: HouseholdRecord
    public var key: HouseholdKey

    public init(record: HouseholdRecord, key: HouseholdKey) {
        self.record = record
        self.key = key
    }

    public var hid: String { record.hid }

    /// A shelf document's sealed body, opened and parsed; nil when it will not open or read.
    public func open(_ sealed: Data, shelf: HouseholdShelfName, id: String) -> JSONValue? {
        guard let bytes = try? key.sealer.openFile(sealed, context: SealContext.householdDocument(hid: hid, shelf: shelf.rawValue, id: id))
        else { return nil }
        return try? JSON.decode(bytes)
    }

    public func openSummary(_ sealed: Data, uid: String) -> HouseholdSummary? {
        guard let bytes = try? key.sealer.openFile(sealed, context: SealContext.householdSummary(hid: hid, uid: uid)),
            let value = try? JSON.decode(bytes)
        else { return nil }
        return HouseholdSummary.read(value)
    }

    /// `sealSummary`: the envelope stored for `uid`, dropping the oldest uses until the plaintext fits.
    public func sealSummary(_ summary: HouseholdSummary, uid: String) -> Data {
        var s = summary
        var bytes = JSON.encode(s.stored)
        while bytes.count > HouseholdSummary.maxBytes && !s.uses.isEmpty {
            s.uses.removeLast()
            bytes = JSON.encode(s.stored)
        }
        return key.sealer.sealFile(bytes, context: SealContext.householdSummary(hid: hid, uid: uid))
    }
}

/// Where the signed-in account stands with a household.
public enum HouseholdStanding: Equatable, Sendable {
    case none
    /// In one whose key this phone cannot open: nothing is read or written.
    case locked(hid: String, reason: String)
    case open(HouseholdOpened)
}

public enum HouseholdResolve {
    /// `HouseholdService.resolve`: the household a move went to when this account's journal key names one, else the
    /// newest; opened with this member's wrap, refused unless the key's id is the record's.
    public static func resolve(_ records: [HouseholdRecord], uid: String, journalKey: JournalKey, wrap: (String) async throws -> Data?)
        async rethrows -> HouseholdStanding
    {
        guard let (target, _) = targets(records, journalKey: journalKey) else { return .none }
        return try await open(target, uid: uid, journalKey: journalKey, wrap: wrap).standing
    }

    /// `ServiceAccountHouseholds.stored`'s households: the resolved one, then while a move is unfinished the one it
    /// moved from, each with this member's wrap. Empty unless the resolved one opens; the one moved from is left out
    /// when it does not.
    public static func backedUp(_ records: [HouseholdRecord], uid: String, journalKey: JournalKey, wrap: (String) async throws -> Data?)
        async rethrows -> [(opened: HouseholdOpened, wrapped: Data)]
    {
        guard let (target, from) = targets(records, journalKey: journalKey) else { return [] }
        let fresh = try await open(target, uid: uid, journalKey: journalKey, wrap: wrap)
        guard case .open(let opened) = fresh.standing, let wrapped = fresh.wrapped else { return [] }
        var out = [(opened, wrapped)]
        if let from {
            let old = try await open(from, uid: uid, journalKey: journalKey, wrap: wrap)
            if case .open(let o) = old.standing, let w = old.wrapped { out.append((o, w)) }
        }
        return out
    }

    /// The household a move went to when this account's journal key names one, with the one it moved from; else the
    /// newest.
    static func targets(_ records: [HouseholdRecord], journalKey: JournalKey) -> (target: HouseholdRecord, from: HouseholdRecord?)? {
        guard var target = records.first else { return nil }
        for r in records.dropFirst() where (r.createdAtMs ?? .max) > (target.createdAtMs ?? .max) { target = r }
        for a in records {
            let moved = HouseholdIDs.moved(journalKey: journalKey, oldHid: a.hid)
            if let b = records.first(where: { $0.hid == moved }) { return (b, a) }
        }
        return (target, nil)
    }

    static func open(_ target: HouseholdRecord, uid: String, journalKey: JournalKey, wrap: (String) async throws -> Data?)
        async rethrows -> (standing: HouseholdStanding, wrapped: Data?)
    {
        guard let wrapped = try await wrap(target.hid) else { return (.locked(hid: target.hid, reason: "no_wrap"), nil) }
        guard let key = try? HouseholdKey.unwrap(wrapped, journalKey: journalKey, hid: target.hid, uid: uid) else {
            return (.locked(hid: target.hid, reason: "wrap_wont_open"), wrapped)
        }
        guard key.keyID == target.keyID else { return (.locked(hid: target.hid, reason: "key_mismatch"), wrapped) }
        return (.open(HouseholdOpened(record: target, key: key)), wrapped)
    }
}

extension HouseholdBackup {
    /// `ServiceAccountHouseholds.stored`: every shelf in `HouseholdShelf` order, empty ones included, each document as
    /// `SealedRecord` reads it (none without an int `rev` and a bytes `sealed`) and writes it back: `rev`, `sealed`,
    /// then `createdAt` through a Dart `DateTime`, so to the microsecond. Nothing else of a document is carried.
    public static func stored(
        _ opened: HouseholdOpened, wrapped: Data, summary: Data?, shelves: [HouseholdShelfName: [StoredDocument]]
    ) -> HouseholdBackup {
        HouseholdBackup(
            hid: opened.hid, keyID: opened.record.keyID, wrapped: wrapped, summary: summary,
            shelves: HouseholdShelfName.allCases.map { shelf in
                (shelf.rawValue, (shelves[shelf] ?? []).compactMap { d -> StoredDocument? in
                    guard case .int(let rev)? = d["rev"], case .bytes(let sealed)? = d["sealed"] else { return nil }
                    var data: StoredFields = [("rev", .int(rev)), ("sealed", .bytes(sealed))]
                    if case .timestamp(let s, let n)? = d["createdAt"] {
                        data.append(("createdAt", .timestamp(seconds: s, nanoseconds: n / 1000 * 1000)))
                    }
                    return StoredDocument(id: d.id, data: data)
                })
            })
    }

    public var documentCount: Int { shelves.reduce(0) { $0 + $1.documents.count } }
}

/// The household as this member's phone sees it: where they stand, every member's summary, the food settings and the
/// plans the summary's energy target comes from. Every shelf is read as the frozen app wrote it; only the member's
/// own summary is ever written (`putHouseholdSummary`).
public struct HouseholdView: Equatable, Sendable {
    public var standing: HouseholdStanding
    /// By uid; one that will not open is left out.
    public var summaries: [String: HouseholdSummary] = [:]
    /// Whether this member's own summary document exists, opened or not: the frozen app's create or update.
    public var ownSummaryExists = false
    /// `settings/food`; nil when the household has none or it will not open.
    public var food: HouseholdFood?
    /// The plans from the week the listen started at, any that will not open left out.
    public var plans: [MealPlan] = []
    /// Every listen behind this view has heard from the server, so an absence is real.
    public var fromServer = false
    /// The server is refusing one of those listens with this code; it is being asked again and what it last said stays.
    public var fault: Int?

    public init(standing: HouseholdStanding) { self.standing = standing }

    public var opened: HouseholdOpened? { if case .open(let o) = standing { o } else { nil } }
}

/// `households/{hid}/settings/food`: the household's buying level and weekly budget. Read and kept; this build shows
/// neither and never writes it.
public struct HouseholdFood: Equatable, Sendable {
    public static let doc = "food"
    static let keys: Set<String> = ["v", "buying", "budget", "seeded", "edited"]

    public var buying: BuyingLevel?
    public var budget: FoodBudget?
    /// The members whose own settings were offered to the household.
    public var seeded: [String]
    /// Which of `buying` and `budget` a member set here.
    public var edited: [String]
    public var rest: JSONObject

    /// `HouseholdFood.fromJson`: nil unless an object; a part that will not read is left out.
    public static func read(_ v: JSONValue) -> HouseholdFood? {
        guard let o = v.object else { return nil }
        func strings(_ list: JSONValue?) -> [String] {
            var out = [String]()
            for s in (list?.array ?? []).prefix(2) {
                if let s = s.string, !s.isEmpty, DartText.length(s) <= 128, !out.contains(s) { out.append(s) }
            }
            return out
        }
        return HouseholdFood(
            buying: Read.named(o["buying"]), budget: FoodBudget.read(o["budget"]), seeded: strings(o["seeded"]),
            edited: strings(o["edited"]).filter { $0 == "buying" || $0 == "budget" }, rest: unknownKeys(o, keys))
    }

    public var json: JSONObject {
        var o = JSONObject(["v": .int(1)])
        if let buying { o["buying"] = .string(buying.rawValue) }
        if let budget { o["budget"] = .object(budget.json) }
        o["seeded"] = .array(seeded.map(JSONValue.string))
        o["edited"] = .array(edited.map(JSONValue.string))
        return o
    }
}

// MARK: The member's own summary

extension HouseholdSummary {
    /// How long a take from the kitchen stays in the summary.
    public static let recentUsesMs: Int64 = 48 * 3600 * 1000
    public static let maxUses = 16
    /// The file envelope's 4096 bytes less its length prefix.
    public static let maxBytes = 4096 - 4
    /// `householdShareWords`: the version of the switches' words a member must have agreed to before anything shares.
    public static let shareWords: Int64 = 1

    /// What is sealed: the frozen app's fields with any key it does not know kept after them.
    public var stored: JSONObject {
        var o = json
        for (k, v) in rest where o[k] == nil { o[k] = v }
        return o
    }

    /// `sameAs`: whether `other` says the same, whenever it was written.
    public func sameAs(_ other: HouseholdSummary) -> Bool {
        var a = json
        var b = other.json
        a["at"] = nil
        b["at"] = nil
        return JSON.encode(a) == JSON.encode(b)
    }

    /// `recentUses`: `uses` then `had`, newest first, those within 48 hours of `nowMs`, at most 16.
    public static func recentUses(_ uses: [KitchenTaken], _ had: [KitchenTaken], nowMs: Int64) -> [KitchenTaken] {
        let since = nowMs - recentUsesMs
        let all = (uses + had).enumerated().sorted { ($0.element.atMs, $1.offset) > ($1.element.atMs, $0.offset) }
        return Array(all.map(\.element).filter { $0.atMs > since }.prefix(maxUses))
    }

    /// `summaryOf`: what the profile's switches let the other member's coach see, from the intake's diet answers and
    /// the meal guide's `targets` with the last household plan's `kcal`, made on `day`, keeping `uses`. `dairyFree`
    /// is `intakeDairyFree`, which the food answers already work out.
    public static func of(
        profile: TrainingProfile, intake: CoachState.Intake, targets: MealTargets, dairyFree: Bool, day: String,
        kcal: Int64? = nil, uses: [KitchenTaken] = []
    ) -> HouseholdSummary {
        let given = Dictionary(intake.answers.map { ($0.id, $0.answer) }, uniquingKeysWith: { a, _ in a })
        func answer(_ id: String, _ max: Int) -> String? {
            guard let a = given[id], !a.skipped else { return nil }
            let words = a.text ?? (a.choices.flatMap { $0.isEmpty ? nil : $0.joined(separator: ", ") })
            return words.flatMap { SummaryText.read(.string($0), max) }
        }
        func number(_ id: String, _ low: Double, _ high: Double) -> Int64? {
            guard let a = given[id], !a.skipped, let n = a.number?.number, n >= low, n <= high else { return nil }
            return Int64(n.rounded())
        }
        func shares(_ part: HouseholdShare) -> Bool {
            profile.householdShareSeen >= shareWords && profile.householdShares.contains(part)
        }
        let kit = given["diet.kit"].flatMap { $0.skipped ? nil : $0.choices } ?? []
        return HouseholdSummary(
            at: day, name: profile.householdName.flatMap { SummaryText.read(.string($0), 40) },
            diet: shares(.diet)
                ? SummaryDiet(
                    way: answer("diet.way", 40), pattern: answer("diet.pattern", 80), meals: number("diet.meals", 1, 8),
                    avoid: answer("diet.avoid", 300), dairyFree: dairyFree)
                : nil,
            targets: shares(.targets) ? SummaryTargets(targets: targets, kcal: kcal) : nil,
            cooking: shares(.cooking)
                ? SummaryCooking(
                    share: number("diet.cook", 1, 5), skill: answer("diet.skill", 80), weekday: answer("diet.weekday", 40),
                    weekend: answer("diet.weekend", 40), kit: Array(kit.compactMap { SummaryText.read(.string($0), 40) }.prefix(8)),
                    leftovers: answer("diet.leftovers", 80))
                : nil,
            uses: uses, words: profile.householdShareSeen, rest: JSONObject())
    }

    /// `planKcalOf`: the daily energy target the newest of `plans` (one a week, the later set) holds for `uid`.
    public static func planKcal(_ plans: [MealPlan], uid: String) -> Int64? {
        var byWeek: [String: MealPlan] = [:]
        for p in plans {
            if let had = byWeek[p.weekStart], had.atMs >= p.atMs { continue }
            byWeek[p.weekStart] = p
        }
        for week in byWeek.keys.sorted(by: >) {
            if let kcal = byWeek[week]?.kcals.first(where: { $0.uid == uid })?.kcal { return kcal }
        }
        return nil
    }
}

extension MealTargets {
    /// The meal guide's figures: its protein floor, protein aim and fat range, with the intake's meals a day.
    public init(floor: Int64, aimLow: Int64, aimHigh: Int64, fatLow: Int64, fatHigh: Int64, meals: Int64?) {
        self.init(proteinLowG: floor, proteinAimLowG: aimLow, proteinAimHighG: aimHigh, fatLowG: fatLow, fatHighG: fatHigh, meals: meals)
    }
}
