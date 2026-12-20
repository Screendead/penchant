import Foundation
import Store

/// Export my data over any `ExportReading` (`data-sync-and-sealing.md` section 10): counts first, so the progress
/// knows its files; then each file written into `folder` as it is produced, every collection read once from the
/// server and fed to its CSV and the JSON together; photos one at a time. Any failure, a cancel included, removes
/// the folder, so an opened journal is never left half written on the phone.
public struct ExportRun: Sendable {
    let reader: any ExportReading
    let folder: URL
    let exportedAt: Date
    let zone: TimeZone
    let feelings: @Sendable (MoodLog) -> String

    public init(
        reader: any ExportReading, folder: URL, exportedAt: Date, zone: TimeZone,
        feelings: @escaping @Sendable (MoodLog) -> String
    ) {
        self.reader = reader
        self.folder = folder
        self.exportedAt = exportedAt
        self.zone = zone
        self.feelings = feelings
    }

    /// Ends after `.ready` or `.failed`; ending the stream early cancels the run and removes the folder.
    public func run() -> AsyncStream<ExportEvent> {
        let run = self
        return AsyncStream { out in
            let task = Task {
                let writing = ExportWriting(run, out)
                do {
                    let urls = try await writing.write()
                    out.yield(.ready(urls))
                } catch {
                    try? FileManager.default.removeItem(at: run.folder)
                    if !(error is CancellationError) { out.yield(.failed(error as? ExportFailure ?? .disk)) }
                }
                out.finish()
            }
            out.onTermination = { _ in task.cancel() }
        }
    }
}

final class ExportWriting {
    let run: ExportRun
    let out: AsyncStream<ExportEvent>.Continuation
    var counts: [String: Int] = [:]
    var household: ExportHousehold?
    var urls: [URL] = []
    var file = 0
    var total = 0
    var documents = 0
    var photos = 0
    var jsonDone: Set<String> = []
    var habits: [Habit] = []
    var meals: [ExportMeal] = []
    var rows: ExportRows?

    init(_ run: ExportRun, _ out: AsyncStream<ExportEvent>.Continuation) {
        self.run = run
        self.out = out
    }

    var reader: any ExportReading { run.reader }

    func write() async throws -> [URL] {
        let fm = FileManager.default
        try? fm.removeItem(at: run.folder)
        try fm.createDirectory(at: run.folder, withIntermediateDirectories: true)
        for c in ExportTable.read {
            try Task.checkCancellation()
            counts[c] = try await reader.count(c)
        }
        household = try await reader.household()
        let planned = ExportTable.files.filter(has)
        total = planned.count + 1 + (counts["coachPhotos"] ?? 0)

        let note = run.folder.appending(path: ExportNames.noteFile)
        try Data(ExportNames.note.utf8).write(to: note)
        urls.append(note)
        file = 1

        let jsonFile = ExportTable.json
        let json = try ExportJSONWriter(url: url(jsonFile))
        try json.key("exportedAt", .string(ExportCells.iso(ms: Int64((run.exportedAt.timeIntervalSince1970 * 1000).rounded(.down)))))
        try json.key("note", .string(ExportNames.note))

        for f in planned where f != jsonFile && f.collection != "household" {
            try await csv(f, json)
        }

        step("json")
        for c in ExportTable.read where !jsonDone.contains(c) {
            try await read(c, json) { d in
                guard c == "coachPhotos", let jpeg = d.photo else { return }
                try self.photo(d, jpeg)
            }
        }
        if let h = household, !h.settings.isEmpty || !h.mealExtras.isEmpty {
            var o = JSONObject()
            if !h.settings.isEmpty { o["settings"] = .object(JSONObject(entries: h.settings.map { ($0.id, $0.value) })) }
            if !h.mealExtras.isEmpty { o["mealExtras"] = .object(JSONObject(entries: h.mealExtras.map { ($0.id, $0.value) })) }
            try json.key("household", .object(o))
        }
        try json.close()
        urls.insert(url(jsonFile), at: 1)

        for f in planned where f.collection == "household" { try householdFile(f) }
        return urls
    }

    func has(_ f: ExportFile) -> Bool {
        let h = household
        switch f.stem {
        case ExportTable.entries.stem, ExportTable.json.stem: return true
        case ExportTable.householdKitchen.stem: return !(h?.kitchen.isEmpty ?? true)
        case ExportTable.householdMealPlans.stem: return !(h?.plans.isEmpty ?? true)
        case ExportTable.householdChildren.stem: return !(h?.children.isEmpty ?? true)
        case ExportTable.householdBatches.stem: return !(h?.batches.isEmpty ?? true)
        case ExportTable.householdSummary.stem: return h?.summary != nil
        default: return (f.collection.flatMap { counts[$0] } ?? 0) > 0
        }
    }

    func url(_ f: ExportFile) -> URL { run.folder.appending(path: f.name(exportedAt: run.exportedAt)) }

    func step(_ collection: String) {
        file += 1
        out.yield(.writing(collection: collection, file: file, of: total, documents: documents, photos: photos))
    }

    /// Reads `collection` a page at a time into the JSON, handing each document on.
    func read(_ collection: String, _ json: ExportJSONWriter, _ each: (ExportDocument) throws -> Void) async throws {
        jsonDone.insert(collection)
        try json.beginArray(ExportNames.name(collection))
        defer { try? json.endArray() }
        guard (counts[collection] ?? 0) > 0 else { return }
        let limit = ExportTable.pageSize(collection)
        var cursor: String?
        while true {
            try Task.checkCancellation()
            let page = try await reader.page(of: collection, after: cursor, limit: limit)
            for d in page {
                try json.element(.object(element(collection, d)))
                try each(d)
                documents += 1
            }
            guard page.count == limit, let last = page.last else { return }
            cursor = last.id
        }
    }

    func element(_ collection: String, _ d: ExportDocument) -> JSONObject {
        var o = d.exportJSON
        if collection == "activities", let f = rows?.foods[d.id] {
            var food = JSONObject(["meal": .string(f.meal), "name": .string(f.item.name)])
            let amount = f.item.amount
            food["amount"] = amount == amount.rounded() && abs(amount) < 9.2e18 ? .int(Int64(amount)) : .double(amount)
            food["unit"] = .string(f.item.unit.rawValue)
            if f.item.guess { food["guess"] = .bool(true) }
            o["food"] = .object(food)
        }
        return o
    }

    func csv(_ f: ExportFile, _ json: ExportJSONWriter) async throws {
        step(f.collection ?? f.stem)
        if rows == nil {
            try await read("vices", json) { d in self.habits.append(Habit(id: d.id, document: d.document, opened: d.opened)) }
            try await read("meals", json) { d in
                if let m = d.opened.flatMap({ Meal.read(.object($0)) }) { self.meals.append(ExportMeal(id: d.id, meal: m)) }
            }
            rows = ExportRows(habits: habits, meals: meals, zone: run.zone, feelings: run.feelings)
        }
        guard let rows, let header = f.header else { return }
        var out: [ExportRow] = []
        switch f.stem {
        case ExportTable.food.stem:
            out = meals.flatMap(rows.food)
        default:
            let make: (ExportDocument) -> [ExportRow] = switch f.stem {
            case ExportTable.entries.stem: { [rows.entry($0)] }
            case ExportTable.dayNotes.stem: { [rows.dayNote($0)] }
            case ExportTable.urges.stem: { [rows.urge($0)] }
            case ExportTable.checkIns.stem: { [rows.checkIn($0)] }
            case ExportTable.moods.stem: { [rows.mood($0)] }
            case ExportTable.training.stem: { [rows.session($0)] }
            case ExportTable.weighIns.stem: { rows.weighIn($0).map { [$0] } ?? [] }
            case ExportTable.kitchen.stem: { d in
                d.opened.flatMap(KitchenItem.read).map { [rows.kitchen(id: d.id, $0)] } ?? []
            }
            case ExportTable.foodSpend.stem: { rows.foodSpend($0).map { [$0] } ?? [] }
            case ExportTable.mealPlans.stem: { d in d.opened.flatMap { MealPlan.read(.object($0)) }.map(rows.mealPlan) ?? [] }
            case ExportTable.cleanDays.stem: { rows.cleanDay($0).map { [$0] } ?? [] }
            case ExportTable.markedDates.stem: { [rows.markedDate($0)] }
            default: { _ in [] }
            }
            if let c = f.collection { try await read(c, json) { out += make($0) } }
        }
        try writeCSV(url(f), header, out)
    }

    func writeCSV(_ url: URL, _ header: [String], _ rows: [ExportRow]) throws {
        let sorted = rows.enumerated().sorted { a, b in a.element.key == b.element.key ? a.offset < b.offset : a.element.key < b.element.key }
        let writer = try CSVFileWriter(url: url, header: header)
        for r in sorted { try writer.write(r.element.cells) }
        try writer.close()
        urls.append(url)
    }

    func photo(_ d: ExportDocument, _ jpeg: Data) throws {
        step("coachPhotos")
        var day: String?
        if case .timestamp(let s, _)? = d.document["createdAt"] {
            day = String(ExportCells.local16(ms: s * 1000, zone: run.zone).prefix(10))
        }
        let url = run.folder.appending(path: ExportTable.photoName(id: d.id, day: day))
        try jpeg.write(to: url)
        urls.append(url)
        photos += 1
    }

    func householdFile(_ f: ExportFile) throws {
        guard let h = household else { return }
        step("household")
        let rows = rows ?? ExportRows(habits: habits, meals: meals, zone: run.zone, feelings: run.feelings)
        switch f.stem {
        case ExportTable.householdKitchen.stem:
            try writeCSV(url(f), f.header ?? [], h.kitchen.map { rows.kitchen(id: $0.id, $0.item) })
        case ExportTable.householdMealPlans.stem:
            try writeCSV(url(f), f.header ?? [], h.plans.flatMap { rows.mealPlan($0.plan) })
        case ExportTable.householdChildren.stem:
            try writeData(f, ExportJSONWriter.lines(h.children))
        case ExportTable.householdBatches.stem:
            try writeData(f, ExportJSONWriter.lines(h.batches))
        case ExportTable.householdSummary.stem:
            guard let summary = h.summary else { return }
            try writeData(f, Data((ExportJSONWriter.text(summary) + "\n").utf8))
        default: return
        }
    }

    func writeData(_ f: ExportFile, _ data: Data) throws {
        try data.write(to: url(f))
        urls.append(url(f))
    }
}
