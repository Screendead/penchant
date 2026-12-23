import Actions
import Engine
import Store
import XCTest

@testable import Penchant

/// Everything one draw of Today, its bar and its cards reads from the journal, timed over three years of entries.
@MainActor final class JournalSpeedTests: XCTestCase {
    func testADrawOfTodayReadsTheJournalForNearlyNothing() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let journal = await PreviewJournal.model(.switchBuild) { inner in
            var inner = inner
            inner.deviceFiles = dir
            return LongSource(inner: inner)
        }
        defer { journal.close() }
        var health = HealthDaily()
        for back in 0..<730 {
            health.days[journal.today.adding(days: -back).text] = [
                "heartRateVariabilitySDNN": 48 + Double(back % 9), "restingHeartRate": 55 + Double(back % 5),
                "sleepAsleep": 420, "sleepOnset": 660, "stepCount": 8000, "activeEnergyBurned": 500,
            ]
        }
        journal.healthFiles.daily?.write(health)
        let patterns = PatternsModel()
        journal.patterns = patterns
        try await Task.sleep(for: .milliseconds(300))

        let window = measure(journal, patterns, draws: 20)
        // A change as small as it gets, putting a Need away, and as large, a habit renamed: what the draw after costs.
        journal.needState.setUpClosedAt = journal.clock()
        let small = measure(journal, patterns, draws: 1).first
        _ = await journal.run(HabitEdit.self, { var i = HabitEdit.Input(habitId: journal.habits[0].id); i.name = "Tea"; return i }(), confirmed: true)
        for _ in 0..<200 where journal.habits[0].name != "Tea" { try await Task.sleep(for: .milliseconds(10)) }
        let large = measure(journal, patterns, draws: 1).first
        print("SPEED after a Need put away \(small) ms, after a habit renamed \(large) ms")
        // Paged back to the first year, the window holds every entry.
        journal.day = journal.today.adding(days: -1080)
        for _ in 0..<400 where journal.entries.count < 9000 { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertGreaterThan(journal.entries.count, 9000)
        journal.day = journal.today
        let whole = measure(journal, patterns, draws: 5)
        print("SPEED window: first \(window.first) ms, next \(window.next) ms; 3 years held: first \(whole.first) ms, next \(whole.next) ms")
        // Before the journal held what it works out, a draw took 70 ms on an M2 Max and 350 ms with the three years held.
        XCTAssertLessThan(window.next, 5)
        XCTAssertLessThan(whole.next, 5)
    }

    /// History on All over 10,000 entries: the book and everything drawn from it.
    func testHistoryOverThreeYearsIsWorkedOutInAFewFrames() async throws {
        let journal = await PreviewJournal.model(.switchBuild) { LongSource(inner: $0) }
        defer { journal.close() }
        let entries = await journal.allEntries()
        XCTAssertGreaterThan(entries.count, 9000)
        let clock = ContinuousClock()
        for bucket in [ChartSpec.Bucket.week, .day] {
            let selection = TrendsSelection(
                subject: ChartSpec.Series(.habit, id: journal.habits[0].id), range: .all, bucket: bucket)
            var book: FigureBook?
            let made = clock.measure { book = journal.figureBook(history: ChartHistory(entries: entries, moods: [], weights: [])) }
            let drawn = clock.measure { _ = TrendsDrawing.make(selection, book: book!, locale: journal.locale) }
            print("SPEED history all, \(bucket): book \(made), drawing \(drawn)")
            XCTAssertLessThan(made + drawn, .seconds(1), "60 ms in a debug build on an M2 Max; past a second, something counts every entry over again")
        }
    }

    private func measure(_ journal: JournalModel, _ patterns: PatternsModel, draws: Int) -> (first: Double, next: Double) {
        let clock = ContinuousClock()
        func ms(_ d: Duration) -> Double { (d / .microseconds(1)).rounded() / 1000 }
        let first = clock.measure { readToday(journal, patterns) }
        let next = clock.measure { for _ in 0..<draws { readToday(journal, patterns) } }
        return (ms(first), ms(next / draws))
    }

    private func readToday(_ journal: JournalModel, _ patterns: PatternsModel) {
        // The bar, TodayScreen, NeedsCard, DayHeader's line, the strip, the dial, the hub, the rows and the tiles.
        _ = journal.chosen
        _ = journal.walkThrough
        _ = journal.walkThrough
        _ = journal.dayLine
        _ = StripLine.choose(journal, journal.modelOutputs(patterns))
        _ = journal.beads(on: journal.day)
        _ = journal.rimMarks(on: journal.day)
        _ = journal.entries(on: journal.day).count
        for habit in journal.activeHabits { _ = journal.count(of: habit.id, on: journal.day) }
        _ = journal.chosen
        _ = TodaySession.find(journal)
        _ = journal.foodDay(journal.today)
    }
}

/// The preview journal with 10,000 entries over three years in place of its own.
private struct LongSource: JournalSource {
    let inner: PreviewSource

    var uid: String { inner.uid }
    var journal: any Journal { inner.journal }
    var sealer: Sealer { inner.sealer }
    var deviceFiles: URL? { inner.deviceFiles }
    func habits() -> AsyncStream<Snapshot<Habit>> { inner.habits() }
    func records(_ collection: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>> {
        inner.records(collection, from: from)
    }
    func habitEntries(habitID: String, through: Timestamp?, limit: Int) async -> Snapshot<Entry> { Snapshot(rows: []) }
    func refusedChanges() -> AsyncStream<[RefusedChange]> { inner.refusedChanges() }
    func dismiss(_ change: RefusedChange) async {}
    func recoveryKey() -> AsyncStream<RecoveryKeyFacts> { inner.recoveryKey() }
    func markRecoveryKeySaved() async -> Bool { true }

    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>> {
        let (stream, continuation) = AsyncStream<Snapshot<Entry>>.makeStream()
        let store = inner.store
        Task {
            let habits = ((try? await store.habits()) ?? []).map(\.id)
            let start = PreviewJournal.now.addingTimeInterval(-1095 * 86400)
            let rows = (0..<10_000).map { i in
                let at = start.addingTimeInterval(Double(i) * 1095 * 86400 / 10_000)
                return Entry(
                    id: "long-\(i)",
                    document: StoredDocument(
                        id: "long-\(i)",
                        data: [
                            ("createdAt", .timestamp(seconds: Int64(at.timeIntervalSince1970), nanoseconds: 0)),
                            ("ownerID", .string(PreviewJournal.uid)), ("quantity", .int(1)),
                            ("viceID", .string(habits[i % habits.count])),
                        ]), opened: nil)
            }
            continuation.yield(Snapshot(rows: rows.filter { $0.createdAt.date >= from && $0.createdAt.date < to }))
        }
        return stream
    }
}
