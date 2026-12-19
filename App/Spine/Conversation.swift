import Actions
import Foundation
import Observation
import Store

// The conversation's data: messages made of blocks (`coach-kit-and-actions.md` 5.2). M2 holds the thread in memory
// and answers on the phone; the sealed `coachThread` and Claude join at M3 with the same block types.

/// Where a `link` or `flow` block goes.
enum BlockTarget: Equatable, Sendable {
    case place(Place)
    case route(Route)
    case flow(FlowRoute)
    case day(DayKey)
}

/// One row of a `review` block: something read from the person's words, to tick, change or leave out.
struct ReviewItem: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case entry(EntryLog.Input)
        case mood(MoodNew.Input)
        case urge(UrgeLog.Input)
        case weight(WeightLog.Input)
        case note(DayNoteSet.Input)
        /// Words the parser could not place; shown so the person can type them again. `pick`: the word taken for
        /// a habit it does not know, which the person can say is one of theirs.
        case unread(String, pick: String? = nil)
    }

    let id: String
    var kind: Kind
    var ticked: Bool
    /// "2 cups of Coffee at 08:10".
    var line: String
    /// A word the person said is this entry's habit, added to its other names when the row is saved.
    var learn: String? = nil
}

/// A setting change waiting for its tap (`setting.set` by talk): one key, or several in one card.
struct SettingProposal: Equatable, Sendable {
    /// The first key, whose page the card's Change opens.
    let key: SettingKey
    let value: SettingValue
    /// "Check-ins: once a day → off".
    let line: String
    /// Every key the tap sets, `key` included.
    let changes: [SettingKey: SettingValue]

    init(key: SettingKey, value: SettingValue, line: String) {
        self.key = key
        self.value = value
        self.line = line
        changes = [key: value]
    }

    /// Nil when `changes` is empty. `key` is the first in `SettingKey.allCases` order.
    init?(changes: [SettingKey: SettingValue], line: String) {
        guard let first = SettingKey.allCases.first(where: { changes[$0] != nil }), let value = changes[first] else {
            return nil
        }
        key = first
        self.value = value
        self.line = line
        self.changes = changes
    }
}

struct CoachBlock: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case text(String)
        /// A change made: its line, and Undo while `undo` names a live token. `refused`: quiet style, no Undo.
        case receipt(words: String, undo: String?, refused: Bool)
        /// What was read when a phrase was not read whole: editable, then "Save ticked".
        case review(heard: String, items: [ReviewItem])
        /// A number said for mood: the wheel, starting near that number's side, until a word is picked.
        case moodWheel(said: Int, outOf: Int)
        /// A change that waits for a tap: a setting by talk.
        case confirm(SettingProposal)
        case link(label: String, target: BlockTarget, button: Bool)
        /// One figure in words: "3 vapes today. Usually 4 by now."
        case stat(String)
        /// Up to two quick replies; each sends its text.
        case replies([String])
        /// A sentence and one button that opens a full-window flow.
        case flow(label: String, route: FlowRoute)
        case checkIn(promptID: String, closesAt: Date)
        /// A small Day Dial of that day.
        case day(DayKey)
        /// Today's Needs card: "3 things today" and Start.
        case needs
        /// An answer from the app guide: a title, steps or a paragraph, and where to go.
        case guide(title: String, body: String, target: BlockTarget?)
        /// One plain sentence for a reason the phone could not answer.
        case notice(String)
    }

    let id: String
    var kind: Kind
    /// A receipt's "Change": where the change it reports can be edited.
    var change: BlockTarget?

    init(_ kind: Kind, id: String = UUID().uuidString, change: BlockTarget? = nil) {
        self.id = id
        self.kind = kind
        self.change = change
    }
}

struct CoachMessage: Equatable, Identifiable, Sendable {
    enum Speaker: Sendable { case person, coach }

    let id: String
    let from: Speaker
    let at: Date
    var blocks: [CoachBlock]
    /// Typed or said, for a person's message.
    var spoken = false
}

/// What the phone tier reads to answer. Everything is on the phone; nothing here reaches a server.
@MainActor struct PhoneTierContext {
    let journal: JournalModel
    let settings: SettingsModel
    let navigator: Navigator
}

/// The phone tier (`coach-brain.md` 3.3 and 3.4): answers a message on the phone, with no model. It may run
/// actions through `context.journal.run`; the blocks it returns are the reply.
@MainActor protocol PhoneAnswering {
    func answer(_ text: String, spoken: Bool, context: PhoneTierContext) async -> [CoachBlock]
}

/// The conversation as its screen reads it.
@MainActor @Observable final class ConversationModel {
    private(set) var messages: [CoachMessage] = []
    /// True while the phone tier is answering.
    private(set) var answering = false
    /// What is typed or being heard in the input bar.
    var draft = ""

    /// Advances when a receipt's Undo window closes, so `canUndo` is read again.
    private var undoTick = 0

    @ObservationIgnored private let context: PhoneTierContext
    @ObservationIgnored var tier: any PhoneAnswering

    init(journal: JournalModel, settings: SettingsModel, navigator: Navigator, tier: (any PhoneAnswering)? = nil) {
        context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
        self.tier = tier ?? PhoneTier()
    }

    /// Sends the person's words and appends the phone's answer.
    func send(_ text: String, spoken: Bool = false) async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, !answering else { return }
        draft = ""
        append(.person, [CoachBlock(.text(words))], spoken: spoken)
        answering = true
        let blocks = await tier.answer(words, spoken: spoken, context: context)
        answering = false
        if !blocks.isEmpty { append(.coach, blocks) }
    }

    /// The prototype's Clear: an empty thread.
    func clear() { messages = [] }

    /// A receipt's Undo: takes the change back and marks the block.
    func undo(_ block: CoachBlock) async {
        guard case .receipt(let words, let token?, false) = block.kind,
            let held = context.journal.runner.shelf.token(token)
        else { return }
        guard let receipt = await context.journal.undo(held, via: .coach) else { return }
        if receipt.outcome == .applied {
            replace(block.id, with: .receipt(words: "Undone: " + words, undo: nil, refused: false))
        } else {
            replace(block.id, with: .receipt(words: receipt.words, undo: nil, refused: true))
        }
    }

    /// Whether a receipt's Undo still works: its token is held and its window open. Observed, so Undo hides when
    /// the window closes.
    func canUndo(_ block: CoachBlock) -> Bool {
        _ = undoTick
        _ = context.journal.undone
        guard case .receipt(_, let id?, false) = block.kind, let token = context.journal.runner.shelf.token(id) else {
            return false
        }
        return context.journal.clock() < token.expires
    }

    /// The card's rows again once the person says `word` was `habitID`.
    func repick(_ heard: String, _ items: [ReviewItem], word: String, habitID: String) -> [ReviewItem] {
        PhoneTier.repick(heard, items, word: word, habitID: habitID, journal: context.journal, settings: context.settings)
    }

    /// A review card's "Save ticked": logs the ticked rows and puts the receipts in place of the card.
    func saveReview(_ block: CoachBlock, _ rows: [ReviewItem]) async {
        let blocks = await PhoneTier.save(rows, spoken: spoken(before: block), journal: context.journal)
        swap(block, for: blocks)
    }

    /// A word picked on a `moodWheel` block: saves the mood and puts its receipt in place of the wheel.
    func pickMood(_ block: CoachBlock, _ word: MoodVocabulary.Word) async {
        guard case .moodWheel(let said, let outOf) = block.kind else { return }
        let blocks = await PhoneTier.pickMood(
            word, said: said, outOf: outOf, spoken: spoken(before: block), journal: context.journal)
        swap(block, for: blocks)
    }

    /// Whether the person's message that `block` answers was said rather than typed.
    private func spoken(before block: CoachBlock) -> Bool {
        let at = messages.firstIndex { $0.blocks.contains { $0.id == block.id } }
        return at.flatMap { i in messages[..<i].last { $0.from == .person } }?.spoken ?? false
    }

    private func swap(_ block: CoachBlock, for blocks: [CoachBlock]) {
        guard !blocks.isEmpty else { return }
        if let m = messages.firstIndex(where: { $0.blocks.contains { $0.id == block.id } }),
            let b = messages[m].blocks.firstIndex(where: { $0.id == block.id })
        {
            messages[m].blocks.replaceSubrange(b...b, with: blocks)
            watchExpiry(blocks)
        } else {
            append(.coach, blocks)
        }
    }

    /// A confirm card's button. The change also shows in the Undo bar.
    func confirm(_ block: CoachBlock) {
        guard case .confirm(let proposal) = block.kind else { return }
        context.settings.set(proposal.changes, words: proposal.line, offerIn: context.journal)
        replace(block.id, with: .receipt(words: proposal.line, undo: nil, refused: false))
    }

    /// Opens what a `link` or `flow` block points at.
    func open(_ target: BlockTarget) {
        switch target {
        case .place(let place): context.navigator.show(place)
        case .route(let route):
            context.navigator.show(.today)
            context.navigator.open(route)
        case .flow(let flow): context.navigator.start(flow)
        case .day(let day):
            context.journal.day = day
            context.navigator.show(.today)
        }
    }

    /// Puts a reply in the thread without a question: seeds, renders, a check-in that came due.
    func append(_ from: CoachMessage.Speaker, _ blocks: [CoachBlock], spoken: Bool = false) {
        messages.append(
            CoachMessage(id: UUID().uuidString, from: from, at: context.journal.clock(), blocks: blocks, spoken: spoken))
        watchExpiry(blocks)
    }

    private func watchExpiry(_ blocks: [CoachBlock]) {
        let shelf = context.journal.runner.shelf
        let now = context.journal.clock()
        for block in blocks {
            guard case .receipt(_, let id?, false) = block.kind, let token = shelf.token(id), token.expires > now else {
                continue
            }
            let wait = token.expires.timeIntervalSince(now)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                self?.undoTick += 1
            }
        }
    }

    func replace(_ blockID: String, with kind: CoachBlock.Kind) {
        for m in messages.indices {
            for b in messages[m].blocks.indices where messages[m].blocks[b].id == blockID {
                messages[m].blocks[b].kind = kind
            }
        }
    }
}
