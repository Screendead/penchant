import Actions
import Foundation
import Observation
import Store

/// The conversation kept in `coachThread`: each message sealed as it is said, the last days read back at launch.
/// Reads through `JournalModel.thread(from:)`; writes through `thread.add` and `thread.change`.
@MainActor enum ThreadStore {
    /// How far back a launch reads the thread.
    static let days = 14
    /// Writing starts here even if the thread never answers (offline on a phone with no cache).
    static let waitForRead: Duration = .seconds(5)

    static func attach(_ conversation: ConversationModel, _ journal: JournalModel) {
        let keeper = ThreadKeeper(conversation, journal)
        keeper.restoreKept()
        keeper.watch()
        let from = journal.clock().addingTimeInterval(-TimeInterval(days) * 24 * 60 * 60)
        Task { [weak keeper] in
            try? await Task.sleep(for: waitForRead)
            keeper?.start()
        }
        Task { [weak keeper, weak journal] in
            guard let stream = journal?.thread(from: from) else { return }
            for await snapshot in stream {
                guard let keeper else { return }
                keeper.load(snapshot.rows)
            }
        }
        current = keeper
    }

    /// The open journal's; replaced when another opens.
    private static var current: ThreadKeeper?
}

@MainActor final class ThreadKeeper {
    private weak var conversation: ConversationModel?
    private weak var journal: JournalModel?
    /// Each message's envelope as last written or read, by id.
    private var saved: [String: String] = [:]
    private var started = false
    private var writing: Task<Void, Never>?

    init(_ conversation: ConversationModel, _ journal: JournalModel) {
        self.conversation = conversation
        self.journal = journal
    }

    /// Messages kept for a connection or the allowance when the app last closed; already in the thread, so not
    /// written again.
    func restoreKept() {
        guard let conversation, let kept = conversation.coach?.kept, !kept.isEmpty else { return }
        let messages = kept.map { k in
            CoachMessage(
                id: k.id, from: .person, at: k.since, blocks: k.text.isEmpty ? [] : [CoachBlock(.text(k.text))], waitingSince: k.since,
                keptUntil: k.until, keptSince: k.since, photos: k.photos ?? [])
        }
        for m in messages { saved[m.id] = ThreadCoding.text(of: m) }
        conversation.restore(messages)
    }

    func load(_ rows: [SealedRecord]) {
        let messages = rows.compactMap(ThreadCoding.message)
        for m in messages where saved[m.id] == nil { saved[m.id] = ThreadCoding.text(of: m) }
        conversation?.restore(messages)
        start()
    }

    func start() {
        guard !started else { return }
        started = true
        write()
    }

    func watch() {
        follow { [weak self] in
            guard let self, let conversation else { return false }
            _ = conversation.messages
            return true
        } then: { [weak self] in
            self?.write()
        }
    }

    private func write() {
        guard started, let conversation, let journal else { return }
        var adds: [ThreadAdd.Input] = []
        var changes: [ThreadChange.Input] = []
        for m in conversation.messages {
            guard let text = ThreadCoding.text(of: m), saved[m.id] != text else { continue }
            if saved[m.id] == nil {
                adds.append(.init(id: m.id, at: m.at, message: text))
            } else {
                changes.append(.init(id: m.id, message: text))
            }
            saved[m.id] = text
        }
        guard !adds.isEmpty || !changes.isEmpty else { return }
        let previous = writing
        // In order, so a message's change never reaches the store before its create.
        writing = Task { [adds, changes, weak journal] in
            await previous?.value
            guard let journal else { return }
            for i in adds { _ = try? await journal.runner.run(ThreadAdd.self, i, ctx: journal.context(via: .coach)) }
            for i in changes { _ = try? await journal.runner.run(ThreadChange.self, i, ctx: journal.context(via: .coach)) }
        }
    }
}
