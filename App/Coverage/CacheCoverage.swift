import Engine
import Foundation
import Store

/// A journal whose store keeps the synced-through mark (`SyncedThrough`) and can read a range from this phone's cache
/// alone. The live journal is one; the preview journal, whose reads are always confirmed, is not.
protocol CacheCoverage: Sendable {
    /// The earliest `createdAt` from which the cache holds the owner's entries whole; nil when nothing says.
    var entriesSyncedThrough: Date? { get }
    /// Nil when the cache cannot be read.
    func cachedEntries(from: Date, to: Date) async -> [Entry]?
}

extension JournalModel {
    /// The first whole day the synced-through mark covers.
    func syncedThroughDay() async -> DayKey? {
        guard let mark = await cacheCoverage()?.entriesSyncedThrough else { return nil }
        let day = days.day(containing: mark)
        return days.start(of: day) < mark ? day.adding(days: 1) : day
    }

    /// What a page of a habit's history (read with `limit`) can vouch for: complete when the server answered it, or
    /// when the mark covers its oldest row; a short page claims the end of the history, so the mark must cover the
    /// whole journal. Else it holds rows only from the mark on. A page the server refused is still loading.
    func pageCoverage(_ page: Snapshot<Entry>, limit: Int) async -> Coverage {
        guard page.fromCache else { return .complete }
        if page.fault != nil { return .loading }
        let oldest = page.rows.last.map { days.day(containing: $0.createdAt.date) } ?? today
        let start = page.rows.count < limit ? Self.floorDay : oldest
        return Coverage.of(
            from: start, today: today,
            .init(serverConfirmed: false, syncedThrough: await syncedThroughDay(), gaveUp: true))
    }

    /// Nil for a journal whose store keeps no mark.
    func cacheCoverage() async -> (any CacheCoverage)? { await runner.journal as? any CacheCoverage }

    /// How long a range the mark covers waits for the server before it is read from the cache.
    static let markedRangeGrace: Duration = .seconds(1)

    /// `journalFloor` as a day: the first day a whole-journal read covers.
    static var floorDay: DayKey {
        DayKey(year: journalFloor.year ?? 2000, month: journalFloor.month ?? 1, day: journalFloor.day ?? 1)!
    }
}

extension Coverage {
    /// The first day a partial range holds; nil when it is complete or loading.
    var heldFrom: DayKey? {
        if case .partial(let from) = self { return from }
        return nil
    }
}

/// `task`'s answer if it comes within `limit`, else nil; `task` runs on either way.
func firstWithin<T: Sendable>(_ limit: Duration, _ task: Task<T, Never>) async -> T? {
    let once = Once<T?>()
    return await withCheckedContinuation { continuation in
        once.start(continuation)
        Task { once.resume(await task.value) }
        Task {
            try? await Task.sleep(for: limit)
            once.resume(nil)
        }
    }
}

private final class Once<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Never>?

    func start(_ c: CheckedContinuation<T, Never>) { lock.withLock { continuation = c } }

    func resume(_ value: T) {
        let c: CheckedContinuation<T, Never>? = lock.withLock {
            defer { continuation = nil }
            return continuation
        }
        c?.resume(returning: value)
    }
}

#if DEBUG
    /// A render's way to hold `rangeRead` at a coverage the preview journal, always confirmed, never reaches.
    @MainActor enum CoverageHold {
        private struct Held {
            weak var journal: JournalModel?
            let coverage: Coverage
        }
        // Weak, so a later render's journal at a reused address never inherits a hold.
        private static var held: [Held] = []

        static func hold(_ journal: JournalModel, at coverage: Coverage) {
            held = held.filter { $0.journal != nil } + [Held(journal: journal, coverage: coverage)]
        }
        static func coverage(_ journal: JournalModel) -> Coverage? { held.first { $0.journal === journal }?.coverage }
    }
#endif
