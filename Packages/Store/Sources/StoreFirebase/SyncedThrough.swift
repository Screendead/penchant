import Foundation
import Store

/// The earliest `createdAt` from which this phone's Firestore cache holds the owner's entries whole: the activities
/// `ownerID, createdAt` shape, which also covers one habit's history (`viceID, ownerID, createdAt`), a subset of it.
/// It moves back only when a server-confirmed snapshot of a range reaches the present, or joins a range that does,
/// and it never moves forward. Kept in a sealed device file, so sign-out, which deletes those and clears the cache,
/// takes it too.
///
/// Entries another device wrote after the last confirmation are not in the cache; offline, a range the mark covers
/// reads complete without them (`data-sync-and-sealing.md` section 3).
public final class SyncedThrough: @unchecked Sendable {
    private let lock = NSLock()
    private let file: URL?
    private let context: String
    private let sealer: Sealer
    private var through: Date?
    /// Confirmed this launch but not yet joined to the present, so not yet whole.
    private var islands: [(from: Date, to: Date)] = []

    static let fileName = "synced-through"

    /// `directory` nil keeps the mark in memory only.
    public init(directory: URL?, uid: String, sealer: Sealer) {
        file = directory?.appending(path: Self.fileName)
        context = SealContext.deviceFile(uid: uid, name: Self.fileName)
        self.sealer = sealer
        through = Self.read(file, context: context, sealer: sealer)
    }

    /// Nil until some range reaching the present has been confirmed by the server on this phone.
    public var entries: Date? { lock.withLock { through } }

    /// A snapshot of `from <= createdAt < to` arrived from the server. `to` at or past `now` reaches the present.
    public func confirmed(from: Date, to: Date, now: Date = Date()) {
        let changed: Date? = lock.withLock {
            let before = through
            if to >= now {
                through = min(through ?? from, from)
            } else if let mark = through, to >= mark {
                through = min(mark, from)
            } else {
                islands.append((from, to))
                return nil
            }
            var joined = true
            while joined {
                joined = false
                if let i = islands.firstIndex(where: { $0.to >= through! }) {
                    through = min(through!, islands[i].from)
                    islands.remove(at: i)
                    joined = true
                }
            }
            return through == before ? nil : through
        }
        if let changed { write(changed) }
    }

    private func write(_ mark: Date) {
        guard let file else { return }
        let manager = FileManager.default
        try? manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let body = Data(String(mark.timeIntervalSinceReferenceDate).utf8)
        try? sealer.sealFile(body, context: context).write(to: file, options: [.atomic, .completeFileProtection])
    }

    private static func read(_ file: URL?, context: String, sealer: Sealer) -> Date? {
        guard let file, let envelope = try? Data(contentsOf: file),
            let body = try? sealer.openFile(envelope, context: context),
            let seconds = Double(String(decoding: body, as: UTF8.self))
        else { return nil }
        return Date(timeIntervalSinceReferenceDate: seconds)
    }
}
