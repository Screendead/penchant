import Foundation
import SQLite3

/// The journal as `ask`'s database holds it: plain values the app copies out of the opened store.
public struct QueryJournal: Sendable {
    public struct Habit: Sendable {
        /// The habit's number on the coach's card, 1 up, oldest first.
        public var n: Int
        public var name: String
        public var unit: String
        public var unitOne: String
        public var archived: Bool
        public var category: String

        public init(n: Int, name: String, unit: String, unitOne: String, archived: Bool, category: String) {
            self.n = n
            self.name = name
            self.unit = unit
            self.unitOne = unitOne
            self.archived = archived
            self.category = category
        }
    }

    public struct Entry: Sendable {
        public var habit: Int
        public var at: Date
        /// In the habit's unit.
        public var amount: Double
        public var urge: Int?
        public var note: String?
        public var tags: [String]

        public init(habit: Int, at: Date, amount: Double, urge: Int? = nil, note: String? = nil, tags: [String] = []) {
            self.habit = habit
            self.at = at
            self.amount = amount
            self.urge = urge
            self.note = note
            self.tags = tags
        }
    }

    public struct DayNote: Sendable {
        /// yyyy-mm-dd.
        public var day: String
        public var text: String
        public var tags: [String]

        public init(day: String, text: String, tags: [String] = []) {
            self.day = day
            self.text = text
            self.tags = tags
        }
    }

    public struct Mood: Sendable {
        public var at: Date
        public var family: String
        public var strength: Int?
        public var word: String?

        public init(at: Date, family: String, strength: Int? = nil, word: String? = nil) {
            self.at = at
            self.family = family
            self.strength = strength
            self.word = word
        }
    }

    public var habits: [Habit]
    public var entries: [Entry]
    public var dayNotes: [DayNote]
    public var moods: [Mood]
    public var timeZone: TimeZone
    public var now: Date

    public init(
        habits: [Habit], entries: [Entry], dayNotes: [DayNote] = [], moods: [Mood] = [], timeZone: TimeZone, now: Date
    ) {
        self.habits = habits
        self.entries = entries
        self.dayNotes = dayNotes
        self.moods = moods
        self.timeZone = timeZone
        self.now = now
    }
}

public enum QueryCell: Equatable, Sendable {
    case null
    case int(Int64)
    case real(Double)
    case text(String)
}

public struct QueryTable: Equatable, Sendable {
    public var columns: [String]
    public var rows: [[QueryCell]]
    /// Rows past the kept 500 were dropped.
    public var more: Bool

    public init(columns: [String], rows: [[QueryCell]], more: Bool = false) {
        self.columns = columns
        self.rows = rows
        self.more = more
    }
}

public struct QueryRun: Equatable, Sendable {
    public var table: QueryTable?
    /// "not_read_only", "area", "no_such_table", "no_such_column", "function", "too_slow", "too_big", "syntax":
    /// a code only, never SQLite's message, so nothing of the journal rides on it.
    public var refused: String?
    /// The areas whose columns the statement read.
    public var areas: Set<CoachArea>
}

/// `ask`'s on-device database (`insights-and-models.md` 2a): SQLite in memory, and every Claude-written statement
/// run in today's layers (`ask-and-analyst.md`): at most 4000 characters starting SELECT or WITH, one statement that
/// SQLite reports read-only and not EXPLAIN, no virtual tables, an authorizer allowing only the ticked areas' columns
/// and the listed functions, `query_only`, tight limits, 250 ms, 500 rows kept, 256 KB.
public actor JournalQueryDB {
    /// Which area each table's columns belong to. `days` holds only the calendar.
    static let columns: [String: [String: CoachArea?]] = [
        "habits": ["n": .habits, "name": .habits, "unit": .habits, "unit_one": .habits, "archived": .habits,
                   "category": .habits],
        "entries": ["id": .habits, "habit": .habits, "at": .habits, "day": .habits, "hour": .habits,
                    "weekday": .habits, "week": .habits, "month": .habits, "year": .habits, "amount": .habits,
                    "urge": .habits, "note": .notes],
        "entry_tags": ["entry": .notes, "tag": .notes],
        "day_notes": ["day": .notes, "text": .notes],
        "day_note_tags": ["day": .notes, "tag": .notes],
        "moods": ["at": .mood, "day": .mood, "hour": .mood, "weekday": .mood, "family": .mood, "strength": .mood,
                  "word": .mood],
        "days": ["day": nil, "weekday": nil, "week": nil, "month": nil, "year": nil],
    ]

    static let functions: Set<String> = [
        "count", "sum", "total", "avg", "min", "max", "group_concat", "string_agg", "round", "abs", "coalesce",
        "ifnull", "nullif", "iif", "length", "lower", "upper", "substr", "substring", "trim", "ltrim", "rtrim",
        "replace", "instr", "like", "glob", "date", "time", "datetime", "julianday", "strftime", "unixepoch",
        "typeof", "cast", "printf", "format", "row_number", "rank", "dense_rank", "percent_rank", "cume_dist",
        "ntile", "lag", "lead", "first_value", "last_value", "nth_value",
    ]

    static let maxSQL = 4000
    static let maxRows = 500
    static let maxBytes = 256 * 1024
    static let budget: TimeInterval = 0.25

    private let handle: Handle
    private let guardBox = Guard()
    private var db: OpaquePointer { handle.db }

    public init(_ journal: QueryJournal) throws {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_MEMORY | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(":memory:", &handle, flags, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw QueryDBError.open
        }
        self.handle = Handle(handle)
        try Self.fill(handle, journal)
        Self.lockDown(handle, guardBox)
    }

    public func run(_ sql: String, areas: Set<CoachArea>) -> QueryRun {
        let text = sql.trimmingCharacters(in: .whitespacesAndNewlines)
        let head = text.prefix(6).uppercased()
        guard text.utf16.count <= Self.maxSQL, head.hasPrefix("SELECT") || head.hasPrefix("WITH") else {
            return QueryRun(refused: "not_read_only", areas: [])
        }
        guardBox.begin(areas: areas, deadline: Date().addingTimeInterval(Self.budget))
        defer { guardBox.end() }

        let (prepared, statement, oneStatement) = Self.prepare(db, text)
        defer { sqlite3_finalize(statement) }
        guard prepared == SQLITE_OK, let statement else {
            return QueryRun(refused: Self.code(db, guardBox), areas: [])
        }
        guard oneStatement else { return QueryRun(refused: "not_read_only", areas: []) }
        guard sqlite3_stmt_readonly(statement) != 0, sqlite3_stmt_isexplain(statement) == 0 else {
            return QueryRun(refused: "not_read_only", areas: [])
        }
        let read = guardBox.touched

        let count = Int(sqlite3_column_count(statement))
        let columns = (0..<count).map { String(cString: sqlite3_column_name(statement, Int32($0))) }
        var rows: [[QueryCell]] = []
        var bytes = 0
        var more = false
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else {
                return QueryRun(refused: step == SQLITE_INTERRUPT ? "too_slow" : "syntax", areas: read)
            }
            if rows.count == Self.maxRows {
                more = true
                break
            }
            var row: [QueryCell] = []
            for i in 0..<Int32(count) {
                switch sqlite3_column_type(statement, i) {
                case SQLITE_INTEGER:
                    row.append(.int(sqlite3_column_int64(statement, i)))
                    bytes += 8
                case SQLITE_FLOAT:
                    row.append(.real(sqlite3_column_double(statement, i)))
                    bytes += 8
                case SQLITE_NULL:
                    row.append(.null)
                    bytes += 1
                default:
                    let value = sqlite3_column_text(statement, i).map { String(cString: $0) } ?? ""
                    row.append(.text(value))
                    bytes += value.utf8.count
                }
            }
            guard bytes <= Self.maxBytes else { return QueryRun(refused: "too_big", areas: read) }
            rows.append(row)
        }
        return QueryRun(table: QueryTable(columns: columns, rows: rows, more: more), areas: read)
    }

    /// Why a statement failed to prepare. The authorizer's own denials first, then SQLite's message read for its
    /// kind alone.
    private static func code(_ db: OpaquePointer, _ guardBox: Guard) -> String {
        if guardBox.areaDenied { return "area" }
        if guardBox.functionDenied { return "function" }
        let message = String(cString: sqlite3_errmsg(db)).lowercased()
        if message.hasPrefix("no such table") { return "no_such_table" }
        if message.hasPrefix("no such column") { return "no_such_column" }
        if message.hasPrefix("no such function") || message.contains("wrong number of arguments") { return "function" }
        return "syntax"
    }

    // MARK: Building

    private static let prepareNoVTab: UInt32 = 0x04

    /// Prepares the first statement of `text`; `oneStatement` is false when anything but white space follows it.
    private static func prepare(_ db: OpaquePointer, _ text: String) -> (Int32, OpaquePointer?, Bool) {
        var bytes = Array(text.utf8CString)
        return bytes.withUnsafeMutableBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return (SQLITE_MISUSE, nil, false) }
            var statement: OpaquePointer?
            var tail: UnsafePointer<CChar>?
            let code = sqlite3_prepare_v3(db, base, -1, prepareNoVTab, &statement, &tail)
            let rest = tail.map { String(cString: $0) } ?? ""
            return (code, statement, rest.allSatisfy(\.isWhitespace))
        }
    }

    private static func fill(_ db: OpaquePointer, _ journal: QueryJournal) throws {
        try exec(db, """
            PRAGMA temp_store = MEMORY;
            CREATE TABLE habits (n INTEGER PRIMARY KEY, name TEXT, unit TEXT, unit_one TEXT, archived INTEGER,
              category TEXT);
            CREATE TABLE entries (id INTEGER PRIMARY KEY, habit INTEGER, at TEXT, day TEXT, hour INTEGER,
              weekday INTEGER, week TEXT, month TEXT, year INTEGER, amount REAL, urge INTEGER, note TEXT);
            CREATE TABLE entry_tags (entry INTEGER, tag TEXT);
            CREATE TABLE day_notes (day TEXT, text TEXT);
            CREATE TABLE day_note_tags (day TEXT, tag TEXT);
            CREATE TABLE moods (at TEXT, day TEXT, hour INTEGER, weekday INTEGER, family TEXT, strength INTEGER,
              word TEXT);
            CREATE TABLE days (day TEXT PRIMARY KEY, weekday INTEGER, week TEXT, month TEXT, year INTEGER);
            BEGIN;
            """)
        let clock = LocalClock(journal.timeZone)
        try insert(db, "INSERT INTO habits VALUES (?,?,?,?,?,?)", journal.habits) { h in
            [.int(Int64(h.n)), .text(h.name), .text(h.unit), .text(h.unitOne), .int(h.archived ? 1 : 0), .text(h.category)]
        }
        let entries = journal.entries.sorted { $0.at < $1.at }
        try insert(db, "INSERT INTO entries VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", Array(entries.enumerated())) { i, e in
            let t = clock.parts(e.at)
            return [.int(Int64(i + 1)), .int(Int64(e.habit)), .text(t.at), .text(t.day), .int(Int64(t.hour)),
                    .int(Int64(t.weekday)), .text(t.week), .text(t.month), .int(Int64(t.year)), .real(e.amount),
                    e.urge.map { .int(Int64($0)) } ?? .null, e.note.map(QueryCell.text) ?? .null]
        }
        let tags = entries.enumerated().flatMap { i, e in e.tags.map { (i + 1, $0) } }
        try insert(db, "INSERT INTO entry_tags VALUES (?,?)", tags) { [.int(Int64($0.0)), .text($0.1)] }
        try insert(db, "INSERT INTO day_notes VALUES (?,?)", journal.dayNotes) { [.text($0.day), .text($0.text)] }
        let noteTags = journal.dayNotes.flatMap { n in n.tags.map { (n.day, $0) } }
        try insert(db, "INSERT INTO day_note_tags VALUES (?,?)", noteTags) { [.text($0.0), .text($0.1)] }
        try insert(db, "INSERT INTO moods VALUES (?,?,?,?,?,?,?)", journal.moods) { m in
            let t = clock.parts(m.at)
            return [.text(t.at), .text(t.day), .int(Int64(t.hour)), .int(Int64(t.weekday)), .text(m.family),
                    m.strength.map { .int(Int64($0)) } ?? .null, m.word.map(QueryCell.text) ?? .null]
        }
        let first = ([entries.first?.at, journal.moods.map(\.at).min()].compactMap { $0 }.min()) ?? journal.now
        try insert(db, "INSERT OR IGNORE INTO days VALUES (?,?,?,?,?)", clock.days(from: first, to: journal.now)) { t in
            [.text(t.day), .int(Int64(t.weekday)), .text(t.week), .text(t.month), .int(Int64(t.year))]
        }
        try exec(db, """
            COMMIT;
            CREATE INDEX entries_day ON entries (day);
            CREATE INDEX entries_habit_day ON entries (habit, day);
            CREATE INDEX entry_tags_entry ON entry_tags (entry);
            CREATE INDEX moods_day ON moods (day);
            CREATE INDEX day_notes_day ON day_notes (day);
            """)
    }

    private static func lockDown(_ db: OpaquePointer, _ guardBox: Guard) {
        _ = try? exec(db, "PRAGMA trusted_schema = OFF; PRAGMA query_only = 1;")
        sqlite3_limit(db, SQLITE_LIMIT_LENGTH, 1_000_000)
        sqlite3_limit(db, SQLITE_LIMIT_SQL_LENGTH, Int32(maxSQL * 4))
        sqlite3_limit(db, SQLITE_LIMIT_EXPR_DEPTH, 100)
        sqlite3_limit(db, SQLITE_LIMIT_COMPOUND_SELECT, 20)
        sqlite3_limit(db, SQLITE_LIMIT_LIKE_PATTERN_LENGTH, 100)
        sqlite3_limit(db, SQLITE_LIMIT_VARIABLE_NUMBER, 0)
        sqlite3_limit(db, SQLITE_LIMIT_ATTACHED, 0)
        sqlite3_limit(db, SQLITE_LIMIT_TRIGGER_DEPTH, 0)
        let context = Unmanaged.passUnretained(guardBox).toOpaque()
        sqlite3_set_authorizer(db, { context, action, a, b, _, _ in
            guard let context else { return SQLITE_DENY }
            let box = Unmanaged<Guard>.fromOpaque(context).takeUnretainedValue()
            return box.authorize(action, a.map { String(cString: $0) }, b.map { String(cString: $0) })
        }, context)
        sqlite3_progress_handler(db, 1000, { context in
            guard let context else { return 1 }
            return Unmanaged<Guard>.fromOpaque(context).takeUnretainedValue().late ? 1 : 0
        }, context)
    }

    private static func exec(_ db: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw QueryDBError.build }
    }

    private static func insert<T>(_ db: OpaquePointer, _ sql: String, _ rows: [T], _ values: (T) -> [QueryCell]) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw QueryDBError.build }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for row in rows {
            sqlite3_reset(statement)
            for (i, cell) in values(row).enumerated() {
                let at = Int32(i + 1)
                switch cell {
                case .null: sqlite3_bind_null(statement, at)
                case .int(let v): sqlite3_bind_int64(statement, at, v)
                case .real(let v): sqlite3_bind_double(statement, at, v)
                case .text(let v): sqlite3_bind_text(statement, at, v, -1, transient)
                }
            }
            guard sqlite3_step(statement) == SQLITE_DONE else { throw QueryDBError.build }
        }
    }
}

enum QueryDBError: Error { case open, build }

/// Owns the connection; used only from the actor.
private final class Handle: @unchecked Sendable {
    let db: OpaquePointer
    init(_ db: OpaquePointer) { self.db = db }
    deinit { sqlite3_close(db) }
}

/// The authorizer's and progress handler's state for the statement being run. Touched only from the actor.
private final class Guard: @unchecked Sendable {
    private var areas: Set<CoachArea> = []
    private var deadline = Date.distantFuture
    private var running = false
    private(set) var areaDenied = false
    private(set) var functionDenied = false
    private(set) var touched: Set<CoachArea> = []

    func begin(areas: Set<CoachArea>, deadline: Date) {
        self.areas = areas
        self.deadline = deadline
        running = true
        areaDenied = false
        functionDenied = false
        touched = []
    }

    func end() { running = false }

    var late: Bool { running && Date() > deadline }

    func authorize(_ action: Int32, _ a: String?, _ b: String?) -> Int32 {
        // Before the first run the database is being built by the actor itself.
        guard running else { return SQLITE_OK }
        switch action {
        case SQLITE_SELECT, SQLITE_RECURSIVE: return SQLITE_OK
        case SQLITE_FUNCTION:
            if JournalQueryDB.functions.contains((b ?? "").lowercased()) { return SQLITE_OK }
            functionDenied = true
            return SQLITE_DENY
        case SQLITE_READ:
            guard let table = a else { return SQLITE_DENY }
            // Every real table is listed, so any other name is a CTE's; SQLite's own tables stay closed.
            guard let columns = JournalQueryDB.columns[table] else {
                return table.lowercased().hasPrefix("sqlite_") ? SQLITE_DENY : SQLITE_OK
            }
            guard let column = b, !column.isEmpty else {
                // A read of a whole table, as count(*) does: allowed only when one of its columns is.
                let owners = Set(columns.values)
                if owners.contains(nil) { return SQLITE_OK }
                let ticked = owners.compactMap { $0 }.filter(areas.contains)
                guard let area = ticked.first else {
                    areaDenied = true
                    return SQLITE_DENY
                }
                touched.insert(area)
                return SQLITE_OK
            }
            guard let owner = columns[column] else { return SQLITE_DENY }
            guard let area = owner else { return SQLITE_OK }
            guard areas.contains(area) else {
                areaDenied = true
                return SQLITE_DENY
            }
            touched.insert(area)
            return SQLITE_OK
        default: return SQLITE_DENY
        }
    }
}

/// Local calendar text for a moment: `at` "2026-12-03 21:40", weekday 1 Monday to 7 Sunday, `week` its Monday.
private struct LocalClock {
    struct Parts {
        var at: String
        var day: String
        var hour: Int
        var weekday: Int
        var week: String
        var month: String
        var year: Int
    }

    let calendar: Calendar

    init(_ zone: TimeZone) {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        c.firstWeekday = 2
        calendar = c
    }

    func parts(_ date: Date) -> Parts {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: date)
        let (y, m, d) = (c.year ?? 0, c.month ?? 1, c.day ?? 1)
        let weekday = ((c.weekday ?? 1) + 5) % 7 + 1
        let monday = calendar.date(byAdding: .day, value: 1 - weekday, to: calendar.startOfDay(for: date)) ?? date
        let w = calendar.dateComponents([.year, .month, .day], from: monday)
        return Parts(
            at: String(format: "%04d-%02d-%02d %02d:%02d", y, m, d, c.hour ?? 0, c.minute ?? 0),
            day: String(format: "%04d-%02d-%02d", y, m, d), hour: c.hour ?? 0, weekday: weekday,
            week: String(format: "%04d-%02d-%02d", w.year ?? 0, w.month ?? 1, w.day ?? 1),
            month: String(format: "%04d-%02d", y, m), year: y)
    }

    func days(from: Date, to: Date) -> [Parts] {
        var out: [Parts] = []
        var day = calendar.startOfDay(for: from)
        let end = calendar.startOfDay(for: to)
        while day <= end, out.count < 40_000 {
            out.append(parts(day))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return out
    }
}
