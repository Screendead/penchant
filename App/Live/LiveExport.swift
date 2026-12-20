import Engine
import Foundation
import Store
import StoreFirebase

extension LiveSource {
    var exports: (any ExportSource)? {
        LiveExports(reader: FirestoreExport(db: firestore, uid: uid, sealer: sealer, journalKey: journalKey))
    }
}

/// Export my data from the server's copy into one fixed temporary folder, emptied at the start of each export and
/// when the share sheet answers, so a quit mid-export leaves an opened journal on the phone only until the next.
struct LiveExports: ExportSource {
    let reader: any ExportReading

    static var folder: URL { FileManager.default.temporaryDirectory.appending(path: "penchant-export") }

    func export() -> AsyncStream<ExportEvent> {
        ExportRun(reader: reader, folder: Self.folder, exportedAt: Date(), zone: .current, feelings: Self.feelings).run()
    }

    func discard(_ files: [URL]) async { try? FileManager.default.removeItem(at: Self.folder) }

    /// "Anxious, quite and Tired", as the frozen app's export words a mood log.
    @Sendable static func feelings(_ log: MoodLog) -> String {
        guard !log.cantSay, !log.feelings.isEmpty else { return "Can\u{2019}t say" }
        let vocabulary = MoodVocabulary.shared
        return log.feelings.map { f in
            let label = vocabulary.label(word: f.word, family: f.family)
            guard let s = f.strength, s >= 1, s <= Int64(strengthWords.count) else { return label }
            return label + ", " + strengthWords[Int(s) - 1].lowercased()
        }.joined(separator: " and ")
    }

    static let strengthWords = ["A little", "Somewhat", "Quite", "Very", "Extremely"]
}
