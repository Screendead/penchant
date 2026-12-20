import Foundation
import Store

/// One CSV row and the key it is ordered by.
public struct ExportRow: Sendable {
    public let key: String
    public let cells: [String?]

    public init(key: String, cells: [String?]) {
        self.key = key
        self.cells = cells
    }
}

/// A meal read for the export, with the time it is ordered by.
public struct ExportMeal: Sendable {
    public let id: String
    public let meal: Meal
}

/// Each file's rows from opened documents, column for column as `ExportTable`'s headers. A document that will not
/// open keeps what is plaintext (its time, its habit) and leaves the rest blank; the JSON keeps its envelope.
public struct ExportRows: Sendable {
    public let habits: [String: Habit]
    /// The food each entry was, by entry id: the meal and the thing eaten.
    public let foods: [String: (meal: String, item: MealItem)]
    public let zone: TimeZone
    /// A mood log's feelings in words, "Anxious, quite and Tired", from the vocabulary the screens show.
    public let feelings: @Sendable (MoodLog) -> String

    public init(habits: [Habit], meals: [ExportMeal], zone: TimeZone, feelings: @escaping @Sendable (MoodLog) -> String) {
        self.habits = Dictionary(habits.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var foods: [String: (meal: String, item: MealItem)] = [:]
        for m in meals {
            for item in m.meal.items {
                for count in item.counts ?? [] where foods[count.entry] == nil { foods[count.entry] = (m.id, item) }
            }
        }
        self.foods = foods
        self.zone = zone
        self.feelings = feelings
    }

    /// The fields a parser reads: the opened envelope, the document itself when plaintext, nil when it will not open.
    public static func content(_ d: ExportDocument) -> JSONObject? {
        if let opened = d.opened { return opened }
        return d.document["sealed"] == nil ? BackupTags.encode(d.document.data) : nil
    }

    static func created(_ d: ExportDocument) -> String? { ExportCells.stored(d.document["createdAt"]) }

    /// The habit's unit as the screens say it: "cups", not "item".
    public static func unitWord(_ habit: Habit) -> String { habit.unitLabel ?? habit.unit.rawValue + "s" }

    // MARK: Files

    public func entry(_ d: ExportDocument) -> ExportRow {
        let entry = Entry(id: d.id, document: d.document, opened: d.opened)
        let c = entry.content
        let habit: Habit? = habits[entry.viceID]
        let strength: FigureStrength? = habit?.strength.map(FigureStrength.init)
        let total: Double? = strength?.of(HabitUse(entry: entry))
        let food = foods[d.id]
        var cells: [String?] = [Self.created(d), habit?.name]
        cells.append(ExportCells.stored(d.document["quantity"]))
        cells.append(ExportCells.stored(d.document["amount"]))
        cells.append(habit.map(Self.unitWord))
        cells.append(entry.viceID.isEmpty ? nil : entry.viceID)
        cells.append(d.id)
        cells.append(c.triggers.joined(separator: "; "))
        cells.append(ExportCells.int(c.urge))
        cells.append(c.note)
        cells.append(c.zone)
        cells.append(c.writtenAtMs.map(ExportCells.iso(ms:)))
        cells.append(c.loggedVia?.rawValue)
        cells.append(c.followUp?.question)
        cells.append(c.followUp?.quote)
        cells.append(c.followUp?.answer)
        cells.append(ExportCells.dart(c.abv))
        cells.append(ExportCells.dart(c.caffeineMg))
        cells.append(ExportCells.dart(total))
        cells.append(total == nil ? nil : strength?.unit.rawValue)
        cells.append(food?.item.name)
        cells.append(ExportCells.number(food?.item.amount))
        cells.append(food?.item.unit.rawValue)
        cells.append(ExportCells.number(food?.item.nutrients.values[.kcal]))
        cells.append(food.map { ExportCells.bool($0.item.guess) } ?? nil)
        cells.append(food?.meal)
        return ExportRow(key: Self.created(d) ?? "", cells: cells)
    }

    public func dayNote(_ d: ExportDocument) -> ExportRow {
        let note = DayNote(id: d.id, document: d.document, opened: Self.content(d))
        let day = ExportCells.stored(d.document["day"]) ?? ""
        let opened = !note.locked
        var cells: [String?] = [day, opened ? note.text : nil, note.triggers.joined(separator: "; ")]
        cells.append(note.followUp?.question)
        cells.append(note.followUp?.quote)
        cells.append(note.followUp?.answer)
        return ExportRow(key: day, cells: cells)
    }

    public func urge(_ d: ExportDocument) -> ExportRow {
        let urge = Urge(id: d.id, document: d.document, opened: Self.content(d))
        let c = urge.content
        var cells: [String?] = [Self.created(d), habits[urge.viceID]?.name, urge.viceID.isEmpty ? nil : urge.viceID, d.id]
        cells.append(ExportCells.int(c.strength))
        cells.append(c.outcome?.rawValue)
        cells.append(c.outcomeAtMs.map(ExportCells.iso(ms:)))
        cells.append(c.zone)
        return ExportRow(key: Self.created(d) ?? "", cells: cells)
    }

    public func checkIn(_ d: ExportDocument) -> ExportRow {
        let c: CheckInContent? = Self.content(d).map(CheckInContent.init)
        var cells: [String?] = [Self.created(d), d.id, ExportCells.int(c?.strength)]
        cells.append(c?.promptedAtMs.map(ExportCells.iso(ms:)))
        cells.append(c?.via?.rawValue)
        cells.append(c?.zone)
        return ExportRow(key: Self.created(d) ?? "", cells: cells)
    }

    public func mood(_ d: ExportDocument) -> ExportRow {
        let content: MoodContent? = Self.content(d).flatMap(MoodContent.read)
        var log: MoodLog?
        var miss: MoodMiss?
        switch content {
        case .log(let l)?: log = l
        case .miss(let m)?: miss = m
        case nil: break
        }
        func feeling(_ i: Int) -> [String?] {
            guard let log, i < log.feelings.count else { return [nil, nil, nil, nil, nil] }
            let f = log.feelings[i]
            return [f.family, f.word, ExportCells.int(f.strength), ExportCells.dart(f.touch?.x), ExportCells.dart(f.touch?.y)]
        }
        let kind: String? = log != nil ? "log" : miss != nil ? "unanswered" : nil
        var cells: [String?] = [Self.created(d), d.id, kind, log.map(feelings)]
        cells += feeling(0)
        cells += feeling(1)
        cells.append(ExportCells.bool(log?.cantSay))
        cells.append(log?.span.rawValue)
        cells.append(log?.day)
        cells.append(log.map { $0.about.joined(separator: "; ") })
        cells.append(log?.via.rawValue)
        cells.append(ExportCells.bool(log?.prompted))
        cells.append((log?.promptKind ?? miss?.promptKind)?.rawValue)
        cells.append((log?.promptedAtMs ?? miss?.promptedAtMs).map(ExportCells.iso(ms:)))
        cells.append(ExportCells.dart(log?.odds ?? miss?.odds))
        cells.append(log?.activityID)
        cells.append(ExportCells.int(log?.vocab))
        cells.append(log?.zone ?? miss?.zone)
        cells.append(log?.note)
        return ExportRow(key: Self.created(d) ?? "", cells: cells)
    }

    public func session(_ d: ExportDocument) -> ExportRow {
        let log: SessionLog? = Self.content(d).flatMap { SessionLog.read(id: d.id, $0) }
        var cells: [String?] = [Self.created(d), d.id, log?.sessionKey, log?.plannedFor]
        cells.append(log?.outcome.rawValue)
        cells.append(log?.loggedAtMs.map(ExportCells.iso(ms:)))
        cells.append(ExportCells.int(log?.effort))
        cells.append(log?.feltAfter?.rawValue)
        cells.append(log?.feltNextDay?.rawValue)
        cells.append(log?.feltNextDayAtMs.map(ExportCells.iso(ms:)))
        cells.append(log?.note)
        cells.append(log?.zone)
        return ExportRow(key: Self.created(d) ?? "", cells: cells)
    }

    /// One row per thing eaten, by day, with what it counted as ("1 Energy drinks; 1 Junk food").
    public func food(_ m: ExportMeal) -> [ExportRow] {
        let key = m.meal.day + " " + (m.meal.time ?? "~")
        return m.meal.items.map { item in
            let counts = item.counts ?? []
            let countsAs = counts.map { c in (ExportCells.number(c.amount) ?? "") + " " + (habits[c.habit]?.name ?? c.habit) }
            var cells: [String?] = [m.meal.day, m.meal.time, m.meal.text, item.name]
            cells.append(ExportCells.number(item.amount))
            cells.append(item.unit.rawValue)
            cells.append(ExportCells.bool(item.est))
            cells.append(ExportCells.bool(item.guess))
            cells.append(countsAs.joined(separator: "; "))
            cells.append(counts.map(\.entry).joined(separator: "; "))
            cells.append(m.meal.via?.rawValue ?? "coach")
            cells.append(ExportCells.iso(ms: m.meal.atMs))
            cells.append(m.id)
            for n in Nutrient.allCases { cells.append(ExportCells.number(item.nutrients.values[n])) }
            return ExportRow(key: key, cells: cells)
        }
    }

    public func weighIn(_ d: ExportDocument) -> ExportRow? {
        guard let w = d.opened.flatMap(WeighIn.read) else { return nil }
        var cells: [String?] = [ExportCells.local16(ms: w.atMs, zone: zone), ExportCells.number(w.kg)]
        cells.append(ExportCells.number(w.waistCm))
        cells.append(ExportCells.number(w.neckCm))
        cells.append(ExportCells.number(w.hipsCm))
        cells.append(w.via.rawValue)
        cells.append(d.id)
        return ExportRow(key: String(format: "%020lld", w.atMs), cells: cells)
    }

    /// By place, then name.
    public func kitchen(id: String, _ k: KitchenItem) -> ExportRow {
        var cells: [String?] = [k.place.rawValue, k.name, ExportCells.number(k.amount), k.unit?.rawValue ?? ""]
        cells.append(k.opened ? "yes" : "")
        cells.append(k.useBy ?? "")
        cells.append(ExportCells.local16(ms: k.atMs, zone: zone))
        cells.append(k.via.rawValue)
        cells.append(id)
        return ExportRow(key: Self.placeOrder(k.place) + k.name.lowercased(), cells: cells)
    }

    static func placeOrder(_ p: KitchenPlace) -> String {
        switch p {
        case .fridge: "0"
        case .freezer: "1"
        case .cupboard: "2"
        }
    }

    public func foodSpend(_ d: ExportDocument) -> ExportRow? {
        guard let s = d.opened.map({ JSONValue.object($0) }).flatMap(FoodSpend.read) else { return nil }
        var cells: [String?] = [ExportCells.local16(ms: s.atMs, zone: zone), String(format: "%.2f", s.total), s.currency]
        cells.append(s.shop ?? "")
        cells.append(s.note ?? "")
        cells.append(s.via.rawValue)
        cells.append(d.id)
        return ExportRow(key: String(format: "%020lld", s.atMs), cells: cells)
    }

    /// One row per planned meal, by week, day and the plan's order. A leftover's figures are its source's, as the
    /// plan shows them.
    public func mealPlan(_ plan: MealPlan) -> [ExportRow] {
        var rows: [ExportRow] = []
        for (dayIndex, day) in plan.days.enumerated() {
            for (mealIndex, m) in day.meals.enumerated() {
                let per: MealFigures? = PlanCheck.cookedOf(plan, m)?.per
                var cells: [String?] = [plan.weekStart, day.day, m.slot.rawValue, m.time ?? "", m.name]
                cells.append(ExportCells.int(m.servings))
                cells.append(ExportCells.number(per?.kcal))
                cells.append(ExportCells.number(per?.proteinG))
                cells.append(ExportCells.number(per?.carbG))
                cells.append(ExportCells.number(per?.fatG))
                cells.append(ExportCells.number(per?.fibreG))
                cells.append(ExportCells.int(m.minutes))
                cells.append(m.leftover ?? "")
                let ingredients = m.ingredients.map { "\($0.name) \(ExportCells.number($0.amount) ?? "") \($0.unit.rawValue)" }
                cells.append(ingredients.joined(separator: "; "))
                cells.append(String(day.kcal ?? plan.kcal))
                let key = plan.weekStart + String(format: " %03d %03d", dayIndex, mealIndex)
                rows.append(ExportRow(key: key, cells: cells))
            }
        }
        return rows
    }

    /// A saved clean day: the habits it covers by name, or "all".
    public func cleanDay(_ d: ExportDocument) -> ExportRow? {
        let day = ExportCells.stored(d.document["day"]) ?? ""
        guard let c = d.opened else { return ExportRow(key: day, cells: [day, nil, nil, nil]) }
        let ids: [String]? = c["clean"]?.array?.compactMap(\.string)
        let names = ids.map { $0.map { habits[$0]?.name ?? $0 }.joined(separator: "; ") } ?? "all"
        return ExportRow(key: day, cells: [day, names, ids?.joined(separator: "; ") ?? "", Read.nonEmpty(c["via"])])
    }

    /// A marked date: its day, its name and the habit it is about, if any.
    public func markedDate(_ d: ExportDocument) -> ExportRow {
        let marker = d.opened.flatMap { DateMarker(id: d.document.id, content: $0) }
        guard let marker else { return ExportRow(key: d.document.id, cells: [nil, nil, nil, nil]) }
        let habit = marker.habitID.map { habits[$0]?.name ?? $0 }
        return ExportRow(key: marker.day + " " + marker.id, cells: [marker.day, marker.name, habit, marker.habitID])
    }
}
