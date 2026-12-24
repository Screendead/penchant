import Actions
import Engine
import Foundation
import Store

// What History's pages, the report and the coach's charts read: the figure book, ranges with their coverage, a
// habit's pages of entries, the Journal's items and mood points. Screens read through these and never through the
// store.

/// What a chart reads beyond the live window: entries from the first day its figures need, and mood and weight as
/// one value a day.
struct ChartHistory {
    var entries: [Entry] { didSet { made = MadeBook() } }
    var moods: [DayValue] { didSet { made = MadeBook() } }
    var weights: [DayValue] { didSet { made = MadeBook() } }
    /// The figure book over this read, held with it so a redraw makes nothing again.
    fileprivate var made = MadeBook()

    init(entries: [Entry], moods: [DayValue], weights: [DayValue]) {
        self.entries = entries
        self.moods = moods
        self.weights = weights
    }
}

@MainActor private final class MadeBook {
    private var book: FigureBook?

    nonisolated init() {}

    /// Made again when the day or a habit has changed since.
    func book(habits: [FigureHabit], today: DayKey, _ make: () -> FigureBook) -> FigureBook {
        if let book, book.today == today, book.habits == habits { return book }
        let made = make()
        book = made
        return made
    }
}

extension JournalModel {
    /// From `history` once read, else from the live window alone.
    func chartFigures(_ spec: ChartSpec, history: ChartHistory? = nil, units: MassUnits = .kilograms) -> ChartFigures {
        ChartFigures(spec, book: figureBook(history: history, units: units), locale: locale)
    }

    /// The one book every History page, the report and the coach's charts read. It counts evenings
    /// (`DayCounting.evening`), so a drink at 01:00 is on the same day in each of them; Today's tally does not read it.
    func figureBook(history: ChartHistory? = nil, units: MassUnits = .kilograms) -> FigureBook {
        guard let history else { return derived.windowBook.value[units] }
        let habits = derived.figureHabits.value, today = self.today
        return history.made.book(habits: habits, today: today) {
            FigureBook(
                days: JournalDays(
                    dayModel: days, habits: self.habits.map(HabitInfo.init(habit:)), uses: history.entries.map(HabitUse.init(entry:)),
                    counting: .evening),
                habits: habits, today: today, moods: history.moods, weights: history.weights)
        }
    }

    /// The first day `spec` reads: of the range, the span before it, or the four weeks before that the comparison line
    /// reads. Nil: from the journal's start.
    private func chartStart(_ spec: ChartSpec) -> DayKey? {
        let today = days.day(containing: clock())
        guard let n = spec.rangeDays(today: today) else { return nil }
        let from = today.adding(days: -(max(1, n) - 1 + 28))
        return spec.comparePrevious ? spec.previousRange(today: today).map { min(from, $0.start) } ?? from : from
    }

    /// Whether the live window alone gives `spec`'s figures.
    func windowHolds(_ spec: ChartSpec) -> Bool { chartStart(spec).map { $0 >= windowStart } ?? false }

    /// Everything `spec` reads, the journal before the window included.
    func chartHistory(_ spec: ChartSpec, units: MassUnits) async -> ChartHistory {
        let read = if let from = chartStart(spec) { await entries(from: from) } else { await allEntries() }
        let kinds = Set((spec.series + (spec.compare.map { [$0] } ?? [])).map(\.kind))
        let moods = kinds.contains(.mood) ? moodDays(await allRecords(.moods)) : []
        let weights = kinds.contains(.weight) ? weightDays(await allRecords(.weighIns), units: units) : []
        return ChartHistory(entries: read, moods: moods, weights: weights)
    }

    /// Each day's mean pleasantness, -1 to 1, over its logs: a log's is the mean of its known feelings', a word's
    /// own else its family's. "Can't say", a locked log and an unanswered prompt give none.
    func moodDays(_ records: [SealedRecord]) -> [DayValue] {
        let vocabulary = MoodVocabulary.shared
        var byDay: [DayKey: [Double]] = [:]
        for record in records {
            guard let mood = record.mood, case .log(let log)? = mood.content, !log.cantSay else { continue }
            let points = log.feelings.compactMap { f -> Double? in
                if let word = f.word, let w = MoodValence.words[word], w.family == f.family { return w.valence }
                return vocabulary.family(f.family)?.valence
            }
            guard !points.isEmpty else { continue }
            let described = log.span == .today ? log.day.flatMap(DayKey.init(parsing:)) : nil
            let day = described ?? days.day(containing: mood.createdAt.date)
            byDay[day, default: []].append(points.reduce(0, +) / Double(points.count))
        }
        return byDay.keys.sorted().map { DayValue(day: $0, value: byDay[$0]!.reduce(0, +) / Double(byDay[$0]!.count)) }
    }

    /// Each day's mean weigh-in in the person's units.
    func weightDays(_ records: [SealedRecord], units: MassUnits) -> [DayValue] {
        var byDay: [DayKey: [Double]] = [:]
        for record in records {
            guard let w = record.weighIn else { continue }
            let at = Date(timeIntervalSince1970: Double(w.atMs) / 1000)
            byDay[days.day(containing: at), default: []].append(units == .pounds ? w.kg / 0.45359237 : w.kg)
        }
        return byDay.keys.sorted().map { DayValue(day: $0, value: byDay[$0]!.reduce(0, +) / Double(byDay[$0]!.count)) }
    }

    func chartDay(_ day: DayKey) -> String {
        var style = Date.FormatStyle(locale: locale, timeZone: timeZone).day().month(.abbreviated)
        style.calendar = Calendar(identifier: .gregorian)
        return days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }
}

/// Each word's pleasantness as `mood-vocabulary.json` holds it; `MoodVocabulary.Word` does not carry it.
enum MoodValence {
    struct Word: Decodable {
        let id: String
        let family: String
        let valence: Double?
        let arousal: Double?
    }
    private struct File: Decodable { let words: [Word] }

    static let words: [String: (family: String, valence: Double, arousal: Double)] = {
        let file = try? JSONDecoder().decode(File.self, from: MoodVocabulary.shared.json)
        return Dictionary(
            (file?.words ?? []).compactMap { w in w.valence.map { (w.id, (w.family, $0, w.arousal ?? 0)) } },
            uniquingKeysWith: { a, _ in a })
    }()
}

/// A range of entries and how much of it this phone can vouch for.
struct RangeRead {
    var history: ChartHistory
    var coverage: Coverage
}

extension JournalModel {
    /// Everything from `day` on (nil: the whole journal) with its coverage. A chart, a figure or a report draws
    /// only from `.complete`: a read the server confirmed, or one the synced-through mark covers. Otherwise it is
    /// `.loading` while the phone is online (a late answer moves `wholeRevision`), and offline `.partial(from:)`
    /// names the first day the mark covers. When the mark covers the range, the whole read gets
    /// `markedRangeGrace` to answer from the server before the range is read from this phone's cache.
    func rangeRead(from day: DayKey?, moods: Bool = false, weights: Bool = false, units: MassUnits = .kilograms) async -> RangeRead {
        let today = self.today
        let start = day ?? Self.floorDay
        let mark = await syncedThroughDay()
        let marked = mark.map { $0 <= start } ?? false
        var rows: [Entry]
        var confirmed: Bool
        if let day, windowHolds(day) {
            let from = days.start(of: day)
            rows = entries.filter { $0.createdAt.date >= from }
            confirmed = windowConfirmed
        } else {
            let from = days.start(of: start)
            let whole = Task { await self.wholeEntries() }
            var read: WholeRead<Entry>?
            if marked, let cache = await cacheCoverage() {
                read = await firstWithin(Self.markedRangeGrace, whole)
                // Only what lies before the window: scanned whole, Firestore's cache still gives entries deleted since.
                if read == nil, let older = await cache.cachedEntries(from: from, to: days.start(of: windowStart)) {
                    let live = entries
                    let ids = Set(live.map(\.id))
                    let copy = WholeRead(rows: older.filter { !ids.contains($0.id) } + live, confirmed: false)
                    read = copy
                    correct(copy, from: from, by: whole)
                }
            }
            let answer: WholeRead<Entry>
            if let read { answer = read } else { answer = await whole.value }
            rows = answer.rows.filter { $0.createdAt.date >= from }
            confirmed = answer.confirmed
        }
        var coverage = Coverage.of(
            from: start, today: today, .init(serverConfirmed: confirmed, syncedThrough: mark, gaveUp: offline))
        #if DEBUG
            if let held = CoverageHold.coverage(self) {
                coverage = held
                if case .partial(let from) = held { rows = rows.filter { days.day(containing: $0.createdAt.date) >= from } }
            }
        #endif
        return RangeRead(
            history: ChartHistory(
                entries: rows, moods: moods ? moodDays(await allRecords(.moods)) : [],
                weights: weights ? weightDays(await allRecords(.weighIns), units: units) : []),
            coverage: coverage)
    }

    /// The server's answer to a range already read from this phone's copy: what another device changed moves
    /// `wholeRevision`, and the page reads again.
    private func correct(_ copy: WholeRead<Entry>, from: Date, by whole: Task<WholeRead<Entry>, Never>) {
        Task { [weak self] in
            let answer = await whole.value
            // An unconfirmed answer is followed by its own correction (`readOlder`).
            guard let self, answer.confirmed else { return }
            func byID(_ rows: [Entry]) -> [String: Entry] {
                Dictionary(rows.filter { $0.createdAt.date >= from }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            }
            if byID(copy.rows) != byID(answer.rows) { self.wholeRevision += 1 }
        }
    }

    /// The range a Trends selection or a report reads: its days, the span before and the four weeks the comparison
    /// line needs.
    func rangeRead(_ spec: ChartSpec, units: MassUnits = .kilograms) async -> RangeRead {
        let today = self.today
        let kinds = Set((spec.series + (spec.compare.map { [$0] } ?? [])).map(\.kind))
        var from: DayKey?
        if let n = spec.rangeDays(today: today) {
            from = today.adding(days: -(max(1, n) - 1 + 28))
            if spec.comparePrevious, let before = spec.previousRange(today: today) { from = min(from!, before.start) }
        }
        return await rangeRead(from: from, moods: kinds.contains(.mood), weights: kinds.contains(.weight), units: units)
    }

    /// Every mood log reduced to a point on the map, oldest first. "Can't say", a locked log and an unanswered
    /// prompt give none.
    func moodPoints(_ records: [SealedRecord]) -> [MoodPoint] {
        let vocabulary = MoodVocabulary.shared
        return records.compactMap { record in
            guard let mood = record.mood, case .log(let log)? = mood.content, !log.cantSay, let first = log.feelings.first,
                let family = vocabulary.family(first.family)
            else { return nil }
            let word = first.word.flatMap { MoodValence.words[$0] }
            let described = log.span == .today ? log.day.flatMap(DayKey.init(parsing:)) : nil
            return MoodPoint(
                id: mood.id, day: described ?? days.day(containing: mood.createdAt.date), at: mood.createdAt.date,
                pleasantness: word?.valence ?? family.valence, energy: word?.arousal ?? 0, family: family.id,
                name: (first.word.flatMap { vocabulary.word($0)?.label } ?? family.label).lowercased(), about: log.about)
        }
    }

    /// Everything the person wrote, over the whole journal, for the Journal and its search.
    func journalIndex() async -> JournalIndex {
        let vocabulary = MoodVocabulary.shared
        var items: [JournalItem] = []
        var locked = 0
        for entry in await allEntries() {
            if entry.locked { locked += 1 }
            let at = entry.createdAt.date
            let day = days.day(containing: at)
            if let note = entry.content.note, !note.isEmpty {
                items.append(
                    JournalItem(id: entry.id, kind: .entryNote, recordID: entry.id, day: day, at: at, text: note, habitID: entry.viceID))
            }
            if let answer = entry.content.followUp?.answer, !answer.isEmpty {
                items.append(
                    JournalItem(
                        id: entry.id + ".followUp", kind: .followUp, recordID: entry.id, day: day, at: at, text: answer,
                        habitID: entry.viceID))
            }
        }
        for note in dayNotes {
            guard let day = DayKey(parsing: note.day) else { continue }
            if note.locked { locked += 1 }
            // A day note is about its day, not when it was written: the frozen app times it at the day's midnight.
            let at = days.start(of: day)
            if !note.text.isEmpty {
                items.append(JournalItem(id: note.id, kind: .dayNote, recordID: note.id, day: day, at: at, text: note.text))
            }
            if let answer = note.followUp?.answer, !answer.isEmpty {
                items.append(JournalItem(id: note.id + ".followUp", kind: .followUp, recordID: note.id, day: day, at: at, text: answer))
            }
        }
        for record in await allRecords(.moods) {
            if record.locked { locked += 1 }
            guard let mood = record.mood, case .log(let log)? = mood.content, !log.cantSay else { continue }
            let at = mood.createdAt.date
            let words = log.feelings.flatMap { f in
                [f.word.flatMap { vocabulary.word($0)?.label }, vocabulary.family(f.family)?.label].compactMap { $0 }
            }
            items.append(
                JournalItem(
                    id: mood.id, kind: .moodNote, recordID: mood.id, day: days.day(containing: at), at: at, text: log.note ?? "",
                    moodWords: words))
        }
        return JournalIndex(
            items: items, habits: habits.map { JournalIndex.Habit(id: $0.id, name: $0.name, aliases: $0.aliases ?? []) },
            locked: locked)
    }
}
