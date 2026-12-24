import Foundation

/// A backup file made from the server's copy and opened again with this phone's key before it is offered.
public struct BackupDraft: Equatable, Sendable {
    public let file: Data
    public let createdAt: Date
    /// "Penchant backup 2026-12-19.penchant"
    public let fileName: String
    /// How many documents each collection holds, for the page that says what is in it.
    public let counts: [BackupCount]

    public init(file: Data, createdAt: Date, fileName: String, counts: [BackupCount]) {
        self.file = file
        self.createdAt = createdAt
        self.fileName = fileName
        self.counts = counts
    }
}

public struct BackupCount: Equatable, Sendable, Identifiable {
    public let collection: String
    public let documents: Int
    public var id: String { collection }

    public init(collection: String, documents: Int) {
        self.collection = collection
        self.documents = documents
    }
}

public enum BackupProblem: Error, Equatable, Sendable {
    case offline
    /// This many changes have not reached the server yet.
    case unsynced(Int)
    case noRecoveryKey
    case failed
}

public enum RestoreEvent: Equatable, Sendable {
    case progress(done: Int, total: Int)
    /// Documents restored, and how many were skipped for each reason, in words.
    case finished(restored: Int, skipped: [String: Int])
    case failed(BackupProblem)

    /// The `skipped` key a restore reports trimmed documents under; they were restored, not left out.
    public static let trimmedKey = "trimmed"
}
