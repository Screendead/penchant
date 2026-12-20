import Foundation

/// The export's names (`history-and-settings.md` section 6.3). The Swift export says "habit" wherever the frozen
/// app's says "vice"; stored field names, backup files and the frozen app's own export keep "vice".
public enum ExportNames {
    /// Old name to new, for CSV headers and JSON keys alike. The note file and the JSON's `note` key print this
    /// table, so a name renamed anywhere in the export is listed here.
    public static let renamed: [(old: String, new: String)] = [
        ("vice", "habit"), ("vice_id", "habit_id"), ("vices", "habits"), ("viceID", "habitID"),
    ]

    /// A frozen-export column or key as this export names it.
    public static func name(_ old: String) -> String { renamed.first { $0.old == old }?.new ?? old }

    public static let noteLine =
        "Columns named vice in exports from older versions of Penchant are named habit here; the data is the same."

    /// `about-this-export.txt`, and the text under the JSON export's top-level `note` key.
    public static var note: String {
        ([noteLine, ""] + renamed.map { "\($0.old) -> \($0.new)" }).joined(separator: "\n") + "\n"
    }

    public static let noteFile = "about-this-export.txt"
}

/// One file of the export. `stem` becomes `penchant-<stem>-<yyyy-MM-dd>.<ext>`, the day in UTC, as the frozen app
/// names them.
public struct ExportFile: Equatable, Sendable {
    public let stem: String
    /// Nil for the JSON file and the note.
    public let header: [String]?
    /// The collection its rows are read from, for the progress line; nil where it has none of its own.
    public let collection: String?

    public init(stem: String, header: [String]?, collection: String?) {
        self.stem = stem
        self.header = header
        self.collection = collection
    }

    public func name(exportedAt: Date) -> String {
        "penchant-\(stem)-\(ExportTable.stamp(exportedAt)).\(header == nil ? "json" : "csv")"
    }
}

/// Every file the export writes, in the order it writes them. One clean header row each; a column added later goes
/// last so older columns keep their places.
public enum ExportTable {
    public static let entries = ExportFile(
        stem: "entries",
        header: [
            "time", "vice", "quantity", "amount", "unit", "vice_id", "entry_id", "triggers", "urge", "note", "time_zone",
            "written_at", "logged_via", "follow_up_question", "follow_up_quote", "follow_up_answer", "own_abv",
            "own_caffeine_mg", "strength_total", "strength_unit", "food", "food_amount", "food_unit", "food_kcal",
            "food_is_usual", "meal_id",
        ].map(ExportNames.name), collection: "activities")

    public static let json = ExportFile(stem: "export", header: nil, collection: nil)

    public static let dayNotes = ExportFile(
        stem: "day-notes",
        header: ["day", "text", "triggers", "follow_up_question", "follow_up_quote", "follow_up_answer"],
        collection: "dayNotes")

    public static let urges = ExportFile(
        stem: "urges",
        header: ["time", "vice", "vice_id", "urge_id", "strength", "outcome", "outcome_at", "time_zone"].map(ExportNames.name),
        collection: "urges")

    public static let checkIns = ExportFile(
        stem: "check-ins", header: ["time", "check_in_id", "strength", "prompted_at", "answered_via", "time_zone"],
        collection: "checkIns")

    public static let moods = ExportFile(
        stem: "moods",
        header: [
            "time", "mood_id", "kind", "feelings", "family_1", "word_1", "strength_1", "touch_x_1", "touch_y_1", "family_2",
            "word_2", "strength_2", "touch_x_2", "touch_y_2", "cant_say", "span", "day", "about", "via", "prompted",
            "prompt_kind", "prompted_at", "odds", "entry_id", "vocabulary", "time_zone", "note",
        ], collection: "moods")

    public static let training = ExportFile(
        stem: "training",
        header: [
            "time", "session_id", "session", "planned_for", "outcome", "logged_at", "effort", "felt_after", "felt_next_day",
            "felt_next_day_at", "note", "time_zone",
        ], collection: "trainingSessions")

    public static let food = ExportFile(
        stem: "food",
        header: [
            "day", "time", "meal", "food", "amount", "unit", "estimate", "is_usual", "counts_as", "entry_ids", "logged_via",
            "logged_at", "meal_id",
        ] + Nutrient.allCases.map(\.rawValue), collection: "meals")

    public static let weighIns = ExportFile(
        stem: "weigh-ins", header: ["weighed_at", "kg", "waist_cm", "neck_cm", "hips_cm", "logged_via", "weigh_in_id"],
        collection: "weighIns")

    static let kitchenHeader = ["place", "name", "amount", "unit", "opened", "use_by", "set_at", "set_by", "item_id"]
    static let mealPlansHeader = [
        "week_start", "day", "slot", "time", "name", "servings", "kcal", "protein_g", "carbs_g", "fat_g", "fibre_g", "minutes",
        "leftover_of", "ingredients", "day_kcal_target",
    ]

    public static let kitchen = ExportFile(stem: "kitchen", header: kitchenHeader, collection: "kitchenItems")

    public static let foodSpend = ExportFile(
        stem: "food-spend", header: ["shopped_at", "total", "currency", "shop", "note", "entered_by", "shop_id"],
        collection: "foodSpend")

    public static let mealPlans = ExportFile(stem: "meal-plans", header: mealPlansHeader, collection: "mealPlans")

    /// Saved clean days (`dayStates`), which only this app writes.
    public static let cleanDays = ExportFile(
        stem: "clean-days", header: ["day", "habits", "habit_ids", "logged_via"], collection: "dayStates")

    /// Marked dates (`dateMarkers`), which only this app writes. A week's calls go in the JSON alone.
    public static let markedDates = ExportFile(
        stem: "marked-dates", header: ["day", "name", "habit", "habit_id"], collection: "dateMarkers")

    public static let householdKitchen = ExportFile(stem: "household-kitchen", header: kitchenHeader, collection: "household")
    public static let householdMealPlans = ExportFile(
        stem: "household-meal-plans", header: mealPlansHeader, collection: "household")
    public static let householdChildren = ExportFile(stem: "household-children", header: nil, collection: "household")
    public static let householdBatches = ExportFile(stem: "household-batches", header: nil, collection: "household")
    public static let householdSummary = ExportFile(stem: "household-summary", header: nil, collection: "household")

    /// The frozen app's order, then this app's own. A file whose source is empty is not written, except the entries
    /// and the JSON, which everyone gets.
    public static var files: [ExportFile] {
        [
            entries, json, dayNotes, urges, checkIns, moods, training, food, weighIns, kitchen, foodSpend, mealPlans,
            cleanDays, markedDates, householdKitchen, householdMealPlans, householdChildren, householdBatches, householdSummary,
        ]
    }

    /// Every owned collection the export reads, in reading order: habits and meals first, since the entries join
    /// both. Each lands in the JSON; the CSVs read from the same pass.
    public static let read: [String] = [
        "vices", "meals", "activities", "dayNotes", "urges", "checkIns", "moods", "trainingSessions", "weighIns",
        "kitchenItems", "foodSpend", "mealPlans", "dayStates", "dateMarkers", "calls", "trainingProfiles", "coachState", "coachMessages",
        "coachThread", "dependents", "shoppingLists", "mealExtras", "screenDays", "appState", "accountState", "coachPhotos",
    ]

    /// A page of documents. A coach photo's document is half a megabyte, so a page of them is small.
    public static func pageSize(_ collection: String) -> Int { collection == "coachPhotos" ? 10 : 500 }

    /// `penchant-photo-<day>-<id>.jpg`, the day the photo was sent, as the frozen app names it.
    public static func photoName(id: String, day: String?) -> String { "penchant-photo-\(day ?? "undated")-\(id).jpg" }

    public static func stamp(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// A CSV file written a row at a time, so no file is held in memory (`data-sync-and-sealing.md` section 10).
public final class CSVFileWriter {
    private let handle: FileHandle
    public private(set) var rows = 0

    /// Creates the file with its header row.
    public init(url: URL, header: [String]) throws {
        try Data().write(to: url)
        handle = try FileHandle(forWritingTo: url)
        try handle.write(contentsOf: Data(Self.row(header).utf8))
    }

    public func write(_ cells: [String?]) throws {
        try handle.write(contentsOf: Data(Self.row(cells.map { $0 ?? "" }).utf8))
        rows += 1
    }

    public func close() throws { try handle.close() }

    /// RFC 4180: a cell holding a comma, a quote or a line break is quoted, its quotes doubled; rows end CRLF.
    public static func row(_ cells: [String]) -> String {
        cells.map { cell in
            let c = cell
            guard c.unicodeScalars.contains(where: { $0 == "," || $0 == "\"" || $0 == "\r" || $0 == "\n" }) else { return c }
            return "\"" + c.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: ",") + "\r\n"
    }
}

/// One step of an export, for the page's one bar and its words: "Writing entries (2 of 5 files)".
public enum ExportEvent: Equatable, Sendable {
    /// `file` counts from 1. `documents` and `photos` are those written so far.
    case writing(collection: String, file: Int, of: Int, documents: Int, photos: Int)
    /// Every file is on disk; these are handed to the share sheet as URLs.
    case ready([URL])
    case failed(ExportFailure)
}

public enum ExportFailure: Error, Equatable, Sendable {
    /// The server could not be read. An export is never made from the cache, which holds only what screens loaded.
    case offline
    case disk
    case failed
}

/// One owned document as the export reads it from the server.
public struct ExportDocument: Sendable {
    /// As stored, envelope included.
    public let document: StoredDocument
    /// The opened envelope; nil for a plaintext document and for one that will not open, which keeps its envelope.
    public let opened: JSONObject?
    /// A coach photo's JPEG, opened.
    public let photo: Data?

    public init(document: StoredDocument, opened: JSONObject?, photo: Data? = nil) {
        self.document = document
        self.opened = opened
        self.photo = photo
    }

    public var id: String { document.id }

    /// The fields the export shows: the envelope replaced by what it opened to, or kept when it would not open.
    public var fields: [(key: String, value: ExportValue)] {
        let unsealed = opened != nil || photo != nil
        var out: [(key: String, value: ExportValue)] = document.data.compactMap { e in
            unsealed && e.key == "sealed" ? nil : (e.key, .stored(e.value))
        }
        for (k, v) in opened ?? JSONObject() {
            if let at = out.firstIndex(where: { $0.key == k }) { out[at].value = .json(v) } else { out.append((k, .json(v))) }
        }
        return out
    }
}

/// A field as stored on the server, or as it opened from an envelope.
public enum ExportValue: Sendable {
    case stored(StoredValue)
    case json(JSONValue)
}

/// Opens a document read for the export with the journal key: a field or file envelope by collection, as the
/// frozen app's `SealedOpener` does. A coach state's JSON comes back under `state`, so it cannot overwrite the
/// plaintext `rev`; a coach photo comes back as bytes.
public enum ExportOpen {
    static let fileEnvelopes: Set<String> = ["coachPhotos", "accountState"]
    static let underState: Set<String> = ["coachState", "appState", "accountState"]

    public static func open(_ collection: String, _ document: StoredDocument, sealer: Sealer) -> ExportDocument {
        guard let envelope = document["sealed"]?.bytes else { return ExportDocument(document: document, opened: nil) }
        let context = SealContext.document(collection, document.id)
        let file = fileEnvelopes.contains(collection) || StoreCollection(rawValue: collection)?.fileEnvelope == true
        guard file else {
            return ExportDocument(document: document, opened: try? sealer.openFields(envelope, context: context))
        }
        guard let bytes = try? sealer.openFile(envelope, context: context) else {
            return ExportDocument(document: document, opened: nil)
        }
        if collection == "coachPhotos" { return ExportDocument(document: document, opened: nil, photo: bytes) }
        guard let value = try? JSON.decode(bytes) else { return ExportDocument(document: document, opened: nil) }
        if underState.contains(collection) { return ExportDocument(document: document, opened: JSONObject(["state": value])) }
        return ExportDocument(document: document, opened: value.object)
    }
}

/// The household this member can open, as the export writes it: its kitchen, its plans, its children and batches as
/// stored, its settings and meal extras, and this member's own summary. The other member's summary is never read.
public struct ExportHousehold: Sendable {
    public var kitchen: [(id: String, item: KitchenItem)]
    public var plans: [(id: String, plan: MealPlan)]
    public var children: [JSONValue]
    public var batches: [JSONValue]
    public var settings: [(id: String, value: JSONValue)]
    public var mealExtras: [(id: String, value: JSONValue)]
    public var summary: JSONValue?

    public init(
        kitchen: [(id: String, item: KitchenItem)] = [], plans: [(id: String, plan: MealPlan)] = [], children: [JSONValue] = [],
        batches: [JSONValue] = [], settings: [(id: String, value: JSONValue)] = [], mealExtras: [(id: String, value: JSONValue)] = [],
        summary: JSONValue? = nil
    ) {
        self.kitchen = kitchen
        self.plans = plans
        self.children = children
        self.batches = batches
        self.settings = settings
        self.mealExtras = mealExtras
        self.summary = summary
    }
}

/// The server's copy as the export reads it: opened documents, a page at a time, never from the cache.
public protocol ExportReading: Sendable {
    /// How many of the person's documents `collection` holds.
    func count(_ collection: String) async throws(ExportFailure) -> Int
    /// The person's documents in `collection` after `cursor` (a document id; nil from the start), ordered by id.
    func page(of collection: String, after cursor: String?, limit: Int) async throws(ExportFailure) -> [ExportDocument]
    /// Nil when the person is in no household, or in one this phone cannot open.
    func household() async throws(ExportFailure) -> ExportHousehold?
}
