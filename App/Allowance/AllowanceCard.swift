import CoachPhone
import Foundation
import Kit
import SwiftUI

// Owner 2. The allowance's three states: nothing, the quiet line above the composer, and the spent card; and the
// line on Settings › Privacy. The server sends a band, never a count, so no number can be shown here.

/// Spent: the message waits for the allowance only if the person keeps it.
struct AllowanceCard: View {
    let returns: Date?
    let messageID: String
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        let keeper = AllowanceKeeper.of(conversation)
        let back = AllowanceKeeper.back(returns, now: journal.clock())
        CoachCard {
            Text("That's today's Claude time.").type(TypeScale.rowTitle)
            switch keeper.state(messageID) {
            case nil:
                Text("It's back at \(journal.timeWords(back)).").type(TypeScale.bodyL, .muted)
                AdaptiveRow(spacing: Space.l) {
                    Pill("Keep it for tomorrow", filled: false) { keeper.keep(messageID, until: back) }
                    QuietButton("Discard") { discard(keeper) }
                }
            case .kept(let until):
                Text("Kept. It sends at \(journal.timeWords(until)).").type(TypeScale.bodyL, .muted)
                QuietButton("Discard") { discard(keeper) }
            case .sent:
                Text("Sent.").type(TypeScale.bodyL, .muted)
            case .discarded:
                Text("Not sent.").type(TypeScale.bodyL, .muted)
            }
        }
    }

    private func discard(_ keeper: AllowanceKeeper) {
        keeper.discard(messageID)
        conversation.discardWaiting(messageID)
    }
}

/// Under a fifth left: one line above the composer. Also where kept messages are sent once the allowance is back,
/// because the spine mounts this view for as long as the conversation is on screen.
struct AllowanceLine: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        let keeper = AllowanceKeeper.of(conversation)
        VStack(spacing: 0) {
            // A `.task` on a branch that is not drawn never runs; this keeps one view in every band.
            Color.clear.frame(height: 0)
            if AllowanceKeeper.level(coach.allowance.band, now: journal.clock()) == .low {
                Text("Claude is nearly done for today.")
                    .type(TypeScale.bodyS, .muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Space.gutter)
                    .padding(.top, Space.xs)
            }
        }
        .task(id: keeper.next) {
            guard let due = keeper.next else { return }
            let wait = due.timeIntervalSince(journal.clock())
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            await keeper.sendDue(conversation, now: journal.clock())
        }
    }
}

/// Settings › Privacy › Claude today, in words.
struct ClaudeTodayRow: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal

    var body: some View {
        HStack {
            Text("Claude today").type(TypeScale.rowTitle)
            Spacer()
            Text(words).type(TypeScale.body, .muted)
        }
        .frame(minHeight: Sizes.hitTarget)
        .accessibilityElement(children: .combine)
    }

    private var words: String {
        let band = coach.allowance.band
        let now = journal.clock()
        switch AllowanceKeeper.level(band, now: now) {
        case .plenty: return "Plenty left"
        case .low: return "Under a fifth left"
        case .spent: return "Back at \(journal.timeWords(AllowanceKeeper.back(band.returns, now: now)))"
        }
    }
}

/// Messages the person kept on a spent card, until the allowance is back. One per conversation, held in memory
/// as the thread is.
@MainActor @Observable final class AllowanceKeeper {
    enum State: Equatable {
        case kept(until: Date)
        case sent
        case discarded
    }

    private(set) var states: [String: State] = [:]

    func state(_ messageID: String) -> State? { states[messageID] }

    func keep(_ messageID: String, until: Date) { states[messageID] = .kept(until: until) }

    func discard(_ messageID: String) { states[messageID] = .discarded }

    /// When the earliest kept message is due.
    var next: Date? {
        states.values.compactMap { if case .kept(let until) = $0 { until } else { nil } }.min()
    }

    /// Sends every kept message that is due, earliest first, one turn at a time.
    func sendDue(_ conversation: ConversationModel, now: Date) async {
        let due = states.compactMap { id, state -> (String, Date)? in
            if case .kept(let until) = state, until <= now { (id, until) } else { nil }
        }
        for (id, _) in due.sorted(by: { $0.1 < $1.1 }) {
            // Marking one sent moves `next`, which restarts the caller's task; that task sends the rest.
            if Task.isCancelled { return }
            guard conversation.words(of: id) != nil else {
                states[id] = nil
                continue
            }
            // askClaude does nothing while another turn runs.
            while conversation.working != nil {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            guard case .kept = states[id] else { continue }
            states[id] = .sent
            await conversation.askClaude(id, trigger: .retry)
            // Still spent (the server's day had not turned): the new card offers Keep again.
            if let last = conversation.messages.last(where: { $0.answers == id }),
                last.blocks.contains(where: { if case .gate(.spent) = $0.kind { true } else { false } })
            {
                states[id] = nil
            }
        }
    }

    /// The band as it stands now: a spent band whose return time has passed is no longer spent, though the server
    /// has not said so yet.
    static func level(_ band: AllowanceBand, now: Date) -> AllowanceBand.Level {
        guard band.level == .spent, let returns = band.returns, returns <= now else { return band.level }
        return .plenty
    }

    /// When the allowance is back: the server's time, else the next UTC midnight, when the server's day turns.
    static func back(_ returns: Date?, now: Date) -> Date {
        if let returns { return returns }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0), matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(24 * 3600)
    }

    private static let all = NSMapTable<ConversationModel, AllowanceKeeper>.weakToStrongObjects()

    static func of(_ conversation: ConversationModel) -> AllowanceKeeper {
        if let keeper = all.object(forKey: conversation) { return keeper }
        let keeper = AllowanceKeeper()
        all.setObject(keeper, forKey: conversation)
        return keeper
    }
}
