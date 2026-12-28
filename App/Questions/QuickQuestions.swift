import CoachPhone
import Engine
import Foundation
import Kit
import Store
import SwiftUI

// Owner 6. `ask`: quick questions about the journal. Claude writes read-only queries; the phone runs them and
// draws every figure from the cells, so no row leaves the device.

@MainActor struct QuickQuestions: AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea> { [.habits] }

    /// `run_queries` input: `{queries: [{id, sql}]}`, at most three. Output: per query its row count and column
    /// names, or its refusal code (`QueryRun.refused`); the whole call `bad_input` or `no_database`. The rows stay
    /// here for the reply's blocks.
    func tool(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult {
        guard call.tool == "run_queries" else { return ToolResult(id: call.id, tool: call.tool, refused: "unknown_tool") }
        guard let list = call.input.fields?["queries"]?.array, !list.isEmpty else {
            return ToolResult(id: call.id, tool: call.tool, refused: "bad_input")
        }
        let session = AskSession.shared
        guard let db = await session.database(context.journal) else {
            return ToolResult(id: call.id, tool: call.tool, refused: "no_database")
        }
        var results: [WireValue] = []
        var read: Set<CoachArea> = []
        for query in list.prefix(AskSession.queriesPerCall) {
            guard let id = query.fields?["id"]?.string, let sql = query.fields?["sql"]?.string else {
                results.append(.object(["id": .string(query.fields?["id"]?.string ?? ""), "refused": .string("bad_input")]))
                continue
            }
            let run = await db.run(sql, areas: areas)
            read.formUnion(run.areas)
            guard let table = run.table else {
                session.forget(id)
                results.append(.object(["id": .string(id), "refused": .string(run.refused ?? "syntax")]))
                continue
            }
            session.keep(table, sql: sql, as: id)
            results.append(
                .object([
                    "id": .string(id), "rows": .number(Double(table.rows.count)),
                    "columns": .array(table.columns.map { .string($0) }), "more": .bool(table.more),
                ]))
        }
        return ToolResult(
            id: call.id, tool: call.tool, output: .object(["results": .array(results)]),
            areas: CoachArea.allCases.filter(read.contains))
    }

    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        await stamped(blocks(outcome.reply, ask: ask, context: context), context: context)
    }

    /// Each chart with the figures it showed when the reply was made, read as the card reads them.
    func stamped(_ blocks: [CoachBlock], context: PhoneTierContext) async -> [CoachBlock] {
        var out = blocks
        for i in out.indices {
            guard case .chart(var spec) = out[i].kind else { continue }
            let units = context.settings.units
            let history = await context.journal.chartHistory(spec, units: units)
            spec.snapshot = context.journal.chartFigures(spec, history: history, units: units).snapshot(at: Date())
            out[i].kind = .chart(spec)
        }
        return out
    }

    /// The reply drawn from the rows this turn's queries kept; they are dropped once drawn.
    func blocks(_ reply: Reply?, ask: CoachAsk? = nil, context: PhoneTierContext) -> [CoachBlock] {
        let session = AskSession.shared
        defer { session.clear() }
        guard let reply else { return [] }
        let cells = AnswerCells(journal: context.journal)
        var blocks: [CoachBlock] = []
        var shown: [QueryTable] = []
        for block in reply.blocks {
            let fields = block.fields.fields ?? [:]
            let table = fields["query"]?.string.flatMap(session.kept)
            let sql = fields["query"]?.string.flatMap(session.sql)
            switch block.type {
            case "table", "chart" where fields["spec"] == nil:
                guard let table else {
                    blocks.append(CoachBlock(.notice("Penchant couldn't count that."), id: block.id))
                    continue
                }
                shown.append(table)
                let limit = min(max(Int(fields["maxRows"]?.number ?? 20), 1), 20)
                let names = fields["columns"]?.array?.compactMap(\.string)
                var answer = cells.table(table, limit: limit, names: names)
                answer.chart = AnswerChart.of(table, named: block.type == "chart")
                blocks.append(CoachBlock(.table(answer), id: block.id, query: sql))
                if answer.chart != nil {
                    if table.more { blocks.append(CoachBlock(.text("Showing the first \(table.rows.count) rows."))) }
                } else if table.rows.count > limit {
                    let of = table.more ? "over \(table.rows.count)" : "\(table.rows.count)"
                    blocks.append(CoachBlock(.text("Showing \(limit) of \(of).")))
                }
            case "chart":
                if let spec = Self.chartSpec(fields["spec"], habits: context.journal.habits.map(\.id)) {
                    blocks.append(CoachBlock(.chart(spec), id: block.id))
                } else if !block.alt.isEmpty {
                    blocks.append(CoachBlock(.text(block.alt), id: block.id))
                }
            case "stat":
                guard let table else {
                    blocks.append(CoachBlock(.notice("Penchant couldn't count that."), id: block.id))
                    continue
                }
                guard let (first, column) = Self.figure(table), first != .null else {
                    blocks.append(CoachBlock(.text("Your journal has nothing for that."), id: block.id))
                    continue
                }
                shown.append(table)
                let label = fields["label"]?.string ?? ""
                let value = cells.words(first, column: column)
                // "2 coffees this week", but "Last drink: Wed 9 Dec, 21:00".
                let when = if case .text(let text) = first { DayKey(parsing: String(text.prefix(10))) != nil } else { false }
                let words = label.isEmpty ? value
                    : when ? "\(label.capitalizedFirst): \(value)" : "\(value) \(value == "1" ? Self.one(label) : label)"
                blocks.append(CoachBlock(.stat(words), id: block.id, query: sql))
            default:
                if !block.alt.isEmpty { blocks.append(CoachBlock(.text(block.alt), id: block.id)) }
            }
        }
        if reply.actions.contains(where: { $0.tool == "escalate" }), let ask {
            blocks.append(CoachBlock(.pattern(.lookOffer(question: ask.text, messageID: ask.messageID ?? ""))))
        }
        let prose = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prose.isEmpty else { return blocks }
        // One source of figures (coach-brain.md 5.3): prose may repeat only numbers the phone counted.
        if cells.numbersCheck(prose, against: shown) { return [CoachBlock(.text(prose))] + blocks }
        return blocks.isEmpty ? [CoachBlock(.notice("That answer didn't match what this phone counted."))] : blocks
    }

    /// "day since your last drink": the server words a label for many.
    static func one(_ label: String) -> String {
        let words = label.split(separator: " ", maxSplits: 1).map(String.init)
        guard let many = words.first, many.count > 3, many.hasSuffix("s") else { return label }
        let one = many.hasSuffix("ies") ? many.dropLast(3) + "y" : many.hasSuffix("sses") ? many.dropLast(2) : many.dropLast()
        return ([String(one)] + words.dropFirst()).joined(separator: " ")
    }

    /// The cell a figure shows, with its column: the only one, or the one after the day it was counted for.
    private static func figure(_ table: QueryTable) -> (QueryCell, String)? {
        guard let row = table.rows.first, let first = row.first else { return nil }
        if row.count > 1, case .text(let text) = first, DayKey(parsing: text) != nil { return (row[1], table.columns[1]) }
        return (first, table.columns.first ?? "")
    }

    /// The server names a habit by its number on the card (`n`, 1 up over `journal.habits`); the spec holds its id.
    static func chartSpec(_ value: WireValue?, habits: [String]) -> ChartSpec? {
        guard let value else { return nil }
        func resolved(_ series: WireValue) -> WireValue? {
            guard case .object(var o) = series, let raw = o["habit"] else { return series }
            let n = raw.number.map { Int($0) } ?? raw.string.flatMap { Int($0) }
            guard let n, habits.indices.contains(n - 1) else { return nil }
            o["habit"] = .string(habits[n - 1])
            return .object(o)
        }
        guard case .object(var spec) = value else { return nil }
        if let list = spec["series"]?.array {
            let mapped = list.compactMap(resolved)
            guard mapped.count == list.count else { return nil }
            spec["series"] = .array(mapped)
        }
        if let compare = spec["compare"], case .object = compare {
            guard let mapped = resolved(compare) else { return nil }
            spec["compare"] = mapped
        }
        guard let data = try? JSONEncoder().encode(WireValue.object(spec)) else { return nil }
        return try? JSONDecoder().decode(ChartSpec.self, from: data)
    }
}

extension WireValue {
    fileprivate var fields: [String: WireValue]? { if case .object(let o) = self { o } else { nil } }
}

/// The database and the turn's results, shared because each step of a turn gets a fresh `QuickQuestions`.
@MainActor final class AskSession {
    static let shared = AskSession()
    static let queriesPerCall = 3
    /// Results older than this belong to a turn that never finished.
    static let keptFor: TimeInterval = 5 * 60

    private var built: (journal: ObjectIdentifier, signature: [Int], db: JournalQueryDB)?
    private var results: [String: (table: QueryTable, sql: String, at: Date)] = [:]

    /// The journal's database, rebuilt off the main thread when the journal has changed since the last build.
    func database(_ journal: JournalModel) async -> JournalQueryDB? {
        let signature = Self.signature(journal)
        if let built, built.journal == ObjectIdentifier(journal), built.signature == signature { return built.db }
        let rows = await Self.rows(journal)
        guard let db = await Task.detached(operation: { try? JournalQueryDB(rows) }).value else { return nil }
        built = (ObjectIdentifier(journal), signature, db)
        return db
    }

    func keep(_ table: QueryTable, sql: String = "", as id: String) { results[id] = (table, sql, Date()) }
    func forget(_ id: String) { results[id] = nil }
    func kept(_ id: String) -> QueryTable? {
        guard let result = results[id], Date().timeIntervalSince(result.at) < Self.keptFor else { return nil }
        return result.table
    }
    func sql(_ id: String) -> String? { kept(id) == nil ? nil : results[id].flatMap { $0.sql.isEmpty ? nil : $0.sql } }
    func clear() { results = [:] }

    private static func signature(_ journal: JournalModel) -> [Int] {
        let moods = journal.records[.moods] ?? []
        return [
            journal.meals.reduce(0) { sum, m in m.meal.items.reduce(sum &+ m.id.hashValue) { $0 &+ Int($1.amount) } },
            journal.sessionLogs.count, journal.weighIns.count, journal.habits.count, journal.entries.count, journal.dayNotes.count, moods.count,
            journal.habits.filter(\.archived).count,
            journal.entries.reduce(0) { $0 &+ $1.id.hashValue &+ Int($1.quantity) },
            journal.dayNotes.reduce(0) { $0 &+ $1.text.hashValue },
            journal.habits.reduce(0) { $0 &+ $1.name.hashValue &+ $1.costPerUnit.hashValue },
        ]
    }

    private static func rows(_ journal: JournalModel) async -> QueryJournal {
        let numbers = Dictionary(journal.habits.enumerated().map { ($1.id, $0 + 1) }, uniquingKeysWith: { a, _ in a })
        let habits = journal.habits.enumerated().map { index, habit in
            QueryJournal.Habit(
                n: index + 1, name: habit.name, unit: habit.unitLabel ?? habit.unit.rawValue + "s",
                unitOne: habit.unitLabel.map { habit.unitSingular ?? $0 } ?? habit.unit.rawValue,
                archived: habit.archived, category: habit.category.rawValue, price: habit.costPerUnit, currency: habit.currency)
        }
        let entries = await journal.allEntries().compactMap { entry -> QueryJournal.Entry? in
            guard let n = numbers[entry.viceID] else { return nil }
            let content = entry.locked ? nil : entry.content
            return QueryJournal.Entry(
                habit: n, at: entry.createdAt.date, amount: journal.amount(of: entry),
                urge: content?.urge.map { Int($0) }, note: content?.note, tags: content?.triggers ?? [])
        }
        let notes = journal.dayNotes.filter { !$0.locked }.map {
            QueryJournal.DayNote(day: $0.day, text: $0.text, tags: $0.triggers)
        }
        let moods = await journal.allRecords(.moods).compactMap(\.mood).flatMap { mood -> [QueryJournal.Mood] in
            guard case .log(let log)? = mood.content else { return [] }
            return log.feelings.map {
                QueryJournal.Mood(
                    at: mood.createdAt.date, family: $0.family, strength: $0.strength.map { Int($0) }, word: $0.word)
            }
        }
        var rows = QueryJournal(
            habits: habits, entries: entries, dayNotes: notes, moods: moods, timeZone: journal.timeZone,
            now: journal.clock())
        /// A record kept by its day alone counts from noon, clear of any clock change.
        func moment(_ day: DayKey, _ time: String?) -> Date {
            let at = (time ?? "12:00").split(separator: ":").compactMap { Int($0) }
            let minutes = at.count == 2 ? at[0] * 60 + at[1] : 720
            return journal.days.start(of: day).addingTimeInterval(TimeInterval(minutes * 60))
        }
        rows.meals = journal.meals.compactMap { m in
            guard let day = DayKey(parsing: m.meal.day) else { return nil }
            return QueryJournal.Meal(
                at: moment(day, m.meal.time), text: m.meal.text,
                items: m.meal.items.map { i in
                    QueryJournal.Meal.Item(
                        name: i.name, amount: i.amount, unit: i.unit.rawValue,
                        figures: Dictionary(uniqueKeysWithValues: i.nutrients.values.map { ($0.key.rawValue, $0.value) }))
                })
        }
        rows.sessions = await journal.everySessionLog().compactMap { log in
            guard log.sessionKey != "snack", let day = DayKey(parsing: log.plannedFor) else { return nil }
            let steps = log.served?.spec.steps ?? []
            return QueryJournal.Session(
                at: moment(day, nil), title: log.served?.spec.title ?? "Session", kind: log.served?.spec.kind.rawValue,
                outcome: log.outcome.rawValue, minutes: log.served?.minutes, effort: log.effort,
                sets: log.results.map { s in
                    let step = steps.indices.contains(s.step) ? steps[s.step] : nil
                    return QueryJournal.Session.Set(
                        exercise: step.map { $0.name ?? menuName($0.variant) ?? $0.variant } ?? "", reps: s.reps, kg: s.kg, seconds: s.seconds)
                })
        }
        rows.weights = journal.weighIns.map(\.weighIn).map {
            QueryJournal.Weight(at: Date(timeIntervalSince1970: Double($0.atMs) / 1000), kg: $0.kg, waistCm: $0.waistCm)
        }
        return rows
    }
}

/// Cells in the person's words: days as "Tue 3 Dec", months as "Dec 2025", hours as "21:00", numbers in their locale.
@MainActor struct AnswerCells {
    let journal: JournalModel

    func table(_ table: QueryTable, limit: Int, names: [String]?) -> AnswerTable {
        let columns = names?.count == table.columns.count ? names ?? [] : table.columns.map(Self.heading)
        let rows = Array(table.rows.prefix(limit))
        return AnswerTable(
            columns: columns,
            rows: rows.map { row in zip(row, table.columns).map { words($0, column: $1) } },
            opens: rows.map { row in
                row.lazy.compactMap { cell -> BlockTarget? in
                    if case .text(let text) = cell, let day = DayKey(parsing: text) { return .day(day) }
                    return nil
                }.first
            })
    }

    func words(_ cell: QueryCell, column: String) -> String {
        let name = column.lowercased()
        switch cell {
        case .null: return "–"
        case .int(let v):
            if name.hasSuffix("weekday"), (1...7).contains(v) { return Self.weekdays[Int(v) - 1] }
            if name.hasSuffix("hour"), (0...23).contains(v) { return String(format: "%02d:00", v) }
            return journal.number(Double(v))
        case .real(let v): return journal.number((v * 100).rounded() / 100)
        case .text(let text):
            if let day = DayKey(parsing: text) { return dayWords(day) }
            if text.count == 16, let day = DayKey(parsing: String(text.prefix(10))) {
                return "\(dayWords(day)), \(text.suffix(5))"
            }
            if text.count == 7, let day = DayKey(parsing: text + "-01") {
                return "\(Self.months[day.month - 1]) \(day.year)"
            }
            // "13:00:00", as SQLite's time() writes it.
            if text.wholeMatch(of: /\d\d:\d\d:\d\d/) != nil { return String(text.prefix(5)) }
            // "710.0 kcal", as it joins a figure to its unit.
            return text.replacing(/(\d)\.0(?!\d)/) { String($0.1) }
        }
    }

    /// Every numeral in `prose` is one the shown cells hold, in their stored or shown form, or a row count.
    func numbersCheck(_ prose: String, against tables: [QueryTable]) -> Bool {
        let said = Self.numerals(prose)
        guard !said.isEmpty else { return true }
        var allowed: Set<String> = []
        for table in tables {
            allowed.insert(String(table.rows.count))
            for row in table.rows {
                for (cell, column) in zip(row, table.columns) {
                    allowed.formUnion(Self.numerals(words(cell, column: column)))
                    switch cell {
                    case .int(let v): allowed.insert(String(v))
                    case .real(let v): allowed.formUnion(Self.numerals(String(format: "%.2f", v)).map(Self.trimmed))
                    case .text(let t): allowed.formUnion(Self.numerals(t))
                    case .null: break
                    }
                }
            }
        }
        return said.allSatisfy { allowed.contains($0) || allowed.contains(Self.trimmed($0)) }
    }

    private func dayWords(_ day: DayKey) -> String {
        let date = journal.days.start(of: day)
        var style = Date.FormatStyle(timeZone: journal.timeZone).weekday(.abbreviated).day().month(.abbreviated)
        style.locale = journal.locale
        let words = date.formatted(style)
        return day.year == journal.today.year ? words : "\(words) \(day.year)"
    }

    nonisolated static func heading(_ column: String) -> String {
        let words = column.replacingOccurrences(of: "_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    private static func numerals(_ text: String) -> [String] {
        text.matches(of: /\d+(?:[.,]\d+)*/).map { String($0.output).replacingOccurrences(of: ",", with: "") }
    }

    private static func trimmed(_ numeral: String) -> String {
        guard numeral.contains(".") else { return numeral }
        var t = numeral
        while t.hasSuffix("0") { t.removeLast() }
        if t.hasSuffix(".") { t.removeLast() }
        return t
    }

    private static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
}

/// Rows from a query the phone ran: headings, then one line per row; a row naming a day opens it in Today.
struct AnswerTableView: View {
    let table: AnswerTable
    @Environment(\.look) private var look
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        CoachCard {
            if table.rows.isEmpty {
                Text("No matches").type(TypeScale.bodyL, .muted)
            } else {
                Grid(alignment: .leading, horizontalSpacing: Space.m, verticalSpacing: Space.s) {
                    GridRow {
                        ForEach(Array(table.columns.enumerated()), id: \.offset) { index, name in
                            Text(name).type(TypeScale.bodyS, .muted)
                                .gridColumnAlignment(numeric(index) ? .trailing : .leading)
                        }
                        if opens { Color.clear.frame(width: 1, height: 1) }
                    }
                    .accessibilityHidden(true)
                    ForEach(Array(table.rows.enumerated()), id: \.offset) { r, row in
                        Rectangle().fill(look.palette.line.color).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { index, cell in
                                Text(cell).type(numeric(index) ? TypeScale.monoM : TypeScale.body)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: index == 0 ? .infinity : nil, alignment: .leading)
                            }
                            if opens {
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                                    .foregroundStyle(look.palette.muted.color).opacity(target(r) == nil ? 0 : 1)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { if let to = target(r) { conversation.open(to) } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(label(row))
                        .accessibilityAddTraits(target(r) == nil ? [] : .isButton)
                    }
                }
            }
        }
    }

    private var opens: Bool { table.opens.contains { $0 != nil } }

    private func target(_ row: Int) -> BlockTarget? { row < table.opens.count ? table.opens[row] : nil }

    /// A column is drawn as figures when every cell in it reads as a number.
    private func numeric(_ column: Int) -> Bool {
        let cells = table.rows.compactMap { column < $0.count ? $0[column] : nil }.filter { $0 != "–" }
        return !cells.isEmpty && cells.allSatisfy { $0.allSatisfy { $0.isNumber || ".,-−".contains($0) } }
    }

    private func label(_ row: [String]) -> String {
        zip(table.columns, row).map { "\($0): \($1)" }.joined(separator: ", ")
    }
}
