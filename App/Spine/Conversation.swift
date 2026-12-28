import Actions
import CoachPhone
import Engine
import Foundation
import Observation
import Store

// The conversation's data: messages made of blocks (`coach-kit-and-actions.md` 5.2). The thread is held in memory;
// the phone answers what it can and Claude the rest (`coach-brain.md`). `ThreadStore` keeps it in `coachThread`.

/// Where a `link` or `flow` block goes.
enum BlockTarget: Equatable, Sendable {
    /// The conversation itself: the guide's "Coach" entry and the wire route `coach`.
    case coach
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
        case meal(MealLog.Input)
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

/// A catalogue action whose policy is confirm, proposed in a reply: the card's button runs it, confirmed.
struct ActionProposal: Equatable, Sendable {
    let action: ProposedAction
    /// "Remove New job, 12 Nov?"
    let line: String
    /// "Remove".
    let button: String
}

/// What a confirm card's tap does.
enum Proposal: Equatable, Sendable {
    case settings(SettingProposal)
    case action(ActionProposal)

    var line: String {
        switch self {
        case .settings(let p): p.line
        case .action(let p): p.line
        }
    }
}

struct CoachBlock: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case text(String)
        /// A change made: its line, and Undo while `undo` names a live token. `refused`: quiet style, no Undo.
        case receipt(words: String, undo: String?, refused: Bool)
        /// What was read when a phrase was not read whole: editable, then saved.
        case review(heard: String, items: [ReviewItem])
        /// A number said for mood: the wheel, starting near that number's side, until a word is picked.
        case moodWheel(said: Int, outOf: Int)
        /// A change that waits for a tap: a setting by talk, or a catalogue action whose policy is confirm.
        case confirm(Proposal)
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
        /// The consent card, shown where a request first needs Claude.
        case consent
        /// A gate or a failure with its own words and way forward.
        case gate(GateNotice)
        /// The router's "Did you mean": each option sends the message again as that ability, uncharged.
        case clarify(question: String, options: [Ability], messageID: String)
        /// The Trends chart of a spec, drawn from the engine's figures. No tap target until Trends exists.
        case chart(ChartSpec)
        /// Rows from a query the phone ran.
        case table(AnswerTable)
        /// A quote of a note with its day.
        case note(NoteRef)
        /// The one follow-up question about a note.
        case question(FollowUp)
        /// A logged meal: its items, energy and protein, and Edit.
        case meal(id: String)
        /// The protein aim, with Why.
        case aim
        /// The week starting on `weekStart` as the plan page shows it.
        case planPreview(weekStart: DayKey)
        /// One session before it starts, with Start. `ref` is a `SessionRef`'s text.
        case sessionPreview(ref: String)
        /// Week streaks, medals and owed sessions.
        case progress
        /// A medal this phone stored, with its detail (a personal best's lift); opens Progress.
        case medal(id: String, detail: String?)
        /// M6's blocks: a finding or reading, a description, a letter, a week or year card.
        case pattern(PatternBlock)
    }

    let id: String
    var kind: Kind
    /// A receipt's "Change": where the change it reports can be edited.
    var change: BlockTarget?
    /// A receipt's action: its mark in the card, and what is made again when a later one is taken back around it.
    var did: ProposedAction?
    /// A week card's marks.
    var plan: PlanChange?
    /// The query a counted answer came from.
    var query: String?

    init(
        _ kind: Kind, id: String = UUID().uuidString, change: BlockTarget? = nil, did: ProposedAction? = nil, plan: PlanChange? = nil,
        query: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.change = change
        self.did = did
        self.plan = plan
        self.query = query
    }
}

/// Why Claude did not answer, for the card that says so. `messageID`: the person's message it is about.
enum GateNotice: Equatable, Sendable {
    case verify
    case area(Set<CoachArea>, messageID: String)
    case spent(returns: Date?, messageID: String)
    case failed(Reason, messageID: String)
}

struct AnswerTable: Equatable, Sendable {
    var columns: [String]
    var rows: [[String]]
    /// The note or entry a row opens, by row; nil where a row opens nothing.
    var opens: [BlockTarget?] = []
    /// Drawn in the rows' place, where they are a value for each of a run of times.
    var chart: AnswerChart?
}

struct NoteRef: Equatable, Sendable {
    /// The day note's day, or the entry the note is on.
    var day: DayKey?
    var entryID: String?
    var quote: String
}

struct FollowUp: Equatable, Sendable {
    var note: NoteRef
    var question: String
    var answer: String?
}

/// The Claude turn in flight, with what has arrived of its reply; dropped if the turn fails.
struct WorkingTurn: Equatable, Sendable {
    let messageID: String
    var prose = ""
    var blocks: [CoachBlock] = []
}

/// What the phone tier made of a message. `handOff` set: the request is not routine, and `blocks` is what the
/// phone shows if Claude cannot be asked (a review card of what it did read, or nothing).
struct PhoneReply: Sendable {
    struct HandOff: Sendable {
        var hint: ParseHint?
        var whole: ReadWhole?
    }

    var blocks: [CoachBlock]
    var handOff: HandOff?

    init(_ blocks: [CoachBlock], handOff: HandOff? = nil) {
        self.blocks = blocks
        self.handOff = handOff
    }

    /// The answer with no Claude to ask.
    @MainActor func byPhone() async -> [CoachBlock] {
        if let whole = handOff?.whole { await whole.alone() } else { blocks }
    }
}

/// A message the phone read word for word, which waits on Claude only for the food in it.
struct ReadWhole: Sendable {
    var read: WordsResult
    var spoken: Bool
    /// The phone's own doing of it, food left out: for when Claude cannot be asked, so a drink is always logged.
    var alone: @MainActor @Sendable () async -> [CoachBlock]
}

struct CoachMessage: Equatable, Identifiable, Sendable {
    enum Speaker: Sendable { case person, coach }
    enum Answerer: Equatable, Sendable { case phone, claude(Ability?) }

    let id: String
    let from: Speaker
    let at: Date
    var blocks: [CoachBlock]
    /// Typed or said, for a person's message.
    var spoken = false
    var answeredBy: Answerer = .phone
    /// A Claude reply's "what I read" line; nil on a phone reply, which has no footer.
    var read: ReadLine?
    /// A person's message kept for a connection, since when.
    var waitingSince: Date?
    /// The person's message a reply answers.
    var answers: String?
    /// A message kept for the allowance: when it sends. Nil while it waits for a connection, or is not kept.
    var keptUntil: Date?
    /// When the message was first kept. A failed automatic send keeps it, so the ten-minute rule counts from here.
    var keptSince: Date?
    /// The `coachPhotos` documents sent with a person's message.
    var photos: [String] = []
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
    func answer(_ text: String, spoken: Bool, context: PhoneTierContext) async -> PhoneReply
}

/// The conversation as its screen reads it.
@MainActor @Observable final class ConversationModel {
    private(set) var messages: [CoachMessage] = []
    /// True while the phone tier is answering.
    var answering: Bool { answers > 0 }
    private var answers = 0
    /// The Claude turn in flight; nil when none is.
    private(set) var working: WorkingTurn?
    /// The coach is about to speak of something by itself.
    var opening = false
    /// A Claude reply landed while the conversation was not on screen; Today shows a strip line until it is seen.
    var unseenReply = false
    /// How that reply begins, for Today's message bar.
    var unseenWords: String? { unseenReply ? lastWords : nil }

    /// How the coach's last message begins.
    var lastWords: String? {
        messages.last { $0.from == .coach }.flatMap(Self.words)
    }

    /// How a message begins.
    static func words(of message: CoachMessage) -> String? {
        let said = message.blocks.compactMap { block -> String? in
            // The receipt's own words name the week first, and the bar has no room to reach the grade.
            if block.did?.tool == CoachGradeWeek.id.rawValue, let grade = block.did?.input["grade"]?.string { return "Your week: \(grade)" }
            return switch block.kind {
            case .text(let words): words
            case .receipt(let words, _, false): words
            default: nil
            }
        }
        return said.first?.split(whereSeparator: \.isNewline).first.map(String.init)
    }
    /// What is typed or being heard in the input bar.
    var draft = ""
    /// The photos waiting to go with it.
    var attached: [CoachPhoto] = []
    /// More are being read from the camera or the library.
    var attaching = false
    @ObservationIgnored var attachTask: Task<Void, Never>?
    /// The words waiting for their photos: Send tapped again meanwhile is the same message.
    @ObservationIgnored private var sending: String?

    /// Advances when a receipt's Undo window closes, so `canUndo` is read again.
    private var undoTick = 0
    /// Confirm cards whose action is running, so a second tap does not run it again.
    private(set) var confirming: Set<String> = []

    @ObservationIgnored let context: PhoneTierContext
    @ObservationIgnored var tier: any PhoneAnswering
    /// Consent, allowance, the client and the abilities; nil only before a journal is open.
    @ObservationIgnored var coach: CoachCenter?
    /// Called when a Claude reply lands, for the "Your reply is ready" notification.
    @ObservationIgnored var replyLanded: (@MainActor (CoachMessage) -> Void)?
    @ObservationIgnored private var turn: Task<TurnOutcome?, Never>?

    /// A message for Claude, held while an earlier one is answered.
    private struct Asked {
        let messageID: String
        let ability: Ability?
        let trigger: Trigger
        let hint: ParseHint?
        let fallback: [CoachBlock]
        let whole: ReadWhole?
    }
    /// How long a message the phone could log by itself waits for its food.
    static let foodWait: Duration = .seconds(10)
    /// The message whose food took longer than that.
    @ObservationIgnored private var late: String?
    @ObservationIgnored private var next: [Asked] = []
    @ObservationIgnored private var asking = false

    init(journal: JournalModel, settings: SettingsModel, navigator: Navigator, tier: (any PhoneAnswering)? = nil) {
        context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
        self.tier = tier ?? PhoneTier()
        MealPlanning.open(journal)
    }

    /// Sends the person's words and appends the phone's answer.
    func send(_ text: String, spoken: Bool = false) async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard sending != words else { return }
        sending = words
        if attaching { await attachTask?.value }
        let photos = attached
        attached = []
        let kept = photos.isEmpty ? true : await keepPhotos(photos)
        sending = nil
        guard kept else { return attached = photos + attached }
        guard !words.isEmpty || !photos.isEmpty else { return }
        draft = ""
        let id = append(.person, words.isEmpty ? [] : [CoachBlock(.text(words))], spoken: spoken, photos: photos.map(\.id))
        if !photos.isEmpty { return await askClaude(id, ability: .talk) }
        answers += 1
        let reply = await tier.answer(words, spoken: spoken, context: context)
        answers -= 1
        guard isShown(id) else { return }
        if let whole = reply.handOff?.whole {
            // With Food not ticked there is only the entry to log, and the words stay here.
            guard coach?.consent.record?.areas.isSuperset(of: [.habits, .food]) == true else { return await alone(whole, id) }
            return await askClaude(id, ability: .log, whole: whole)
        }
        guard let handOff = reply.handOff, coach != nil else {
            append(.coach, reply.blocks.isEmpty ? [CoachBlock(.notice("I didn't follow that."))] : reply.blocks, answers: id)
            return
        }
        await askClaude(id, hint: handOff.hint, fallback: reply.blocks)
    }

    /// Words for the coach alone, never read as something to log: the session player's quick replies.
    func tellCoach(_ words: String) async {
        await askClaude(append(.person, [CoachBlock(.text(words))]), ability: .talk)
    }

    /// The thread as it is shown. A card that asked for something first, or said a turn failed, is over once its
    /// message has been asked again, and so is the consent card once the consent is given: it goes, with the phone's own
    /// reading beside it unless that was saved.
    var shown: [CoachMessage] {
        let given = coach?.consent.given ?? false
        var askedAgain: Set<String> = working.map { [$0.messageID] } ?? []
        var out: [CoachMessage] = []
        for message in messages.reversed() {
            guard message.from == .coach, let asked = message.answers else {
                out.append(message)
                continue
            }
            let over = askedAgain.contains(asked)
            var left = message
            left.blocks.removeAll { block in
                switch block.kind {
                case .consent: over || given
                case .gate, .clarify, .review: over
                default: false
                }
            }
            if !left.blocks.isEmpty || message.blocks.isEmpty { out.append(left) }
            askedAgain.insert(asked)
        }
        return out.reversed()
    }

    // MARK: Claude

    /// Sends a person's message to Claude: the gates, then one turn. `ability` set skips the router ("Ask Claude
    /// instead", a clarify option, "Not what I meant"). `fallback`: what the phone shows when Claude cannot be asked.
    /// One at a time: a message sent while another is being answered goes when that one is done.
    func askClaude(
        _ messageID: String, ability: Ability? = nil, trigger: Trigger = .message, hint: ParseHint? = nil,
        fallback: [CoachBlock] = [], whole: ReadWhole? = nil
    ) async {
        next.removeAll { $0.messageID == messageID }
        next.append(
            Asked(messageID: messageID, ability: ability, trigger: trigger, hint: hint, fallback: fallback, whole: whole))
        guard !asking else { return }
        asking = true
        while !next.isEmpty { await ask(next.removeFirst()) }
        asking = false
    }

    private func ask(_ asked: Asked) async {
        let (messageID, trigger, hint, fallback) = (asked.messageID, asked.trigger, asked.hint, asked.fallback)
        guard let coach, let text = words(of: messageID) else { return }
        var ask = CoachAsk(messageID: messageID, text: text, trigger: trigger, hint: hint, whole: asked.whole)
        let docs = messages.first { $0.id == messageID }?.photos ?? []
        // Listed whatever becomes of the message, so that each can be seen and deleted.
        let listing = Task { await listPhotos(docs) }
        // Only talk can look at a photo.
        let plan = coach.router.plan(ask, ability: docs.isEmpty ? asked.ability : .talk, context: context)
        let ticked = coach.consent.record?.areas ?? Set(CoachArea.allCases)
        let domain = docs.isEmpty ? plan.domain : PhotoWords.domain(text, after: lastSaid(before: messageID), ticked: ticked)
        ask.domain = domain
        ask.photos = docs.count
        let handler = coach.handler(for: plan.ability)
        var needs = plan.needs.union(handler.needs(ask, context: context))
        if !docs.isEmpty { needs.insert(domain == .train ? .training : .food) }
        let gate = await coach.gate(needs: needs)
        guard isShown(messageID) else { return }
        // A gate that answers ends the wait; only offline keeps the message.
        if gate != .open && gate != .offline { forget(messageID) }
        if gate != .open, let whole = asked.whole { return await alone(whole, messageID) }
        switch gate {
        case .verify: return reply([CoachBlock(.gate(.verify))] + fallback, to: messageID)
        case .consent: return reply([CoachBlock(.consent)] + fallback, to: messageID)
        case .area(let missing): return reply([CoachBlock(.gate(.area(missing, messageID: messageID)))] + fallback, to: messageID)
        case .offline:
            wait(messageID)
            if !fallback.isEmpty { reply(fallback, to: messageID) }
            return
        case .spent(let returns):
            return reply([CoachBlock(.gate(.spent(returns: returns, messageID: messageID)))] + fallback, to: messageID)
        case .open: break
        }
        guard let consent = coach.consent.record else { return }
        // `keptSince` stays, so a send that goes offline again keeps the first time the message was kept.
        setWaiting(messageID, nil)
        working = WorkingTurn(messageID: messageID)
        await listing.value
        var photos: [(doc: String, jpeg: Data)] = [], lost = 0
        for doc in docs {
            switch await journal.photos.read(doc) {
            case .jpeg(let bytes): if let jpeg = await CoachPhoto.sendable(bytes) { photos.append((doc, jpeg)) }
            case .unreached:
                working = nil
                return wait(messageID)
            case .gone, .locked: lost += 1
            }
        }
        if lost > 0, photos.isEmpty, text.isEmpty {
            working = nil
            return reply([CoachBlock(.notice(lost == 1 ? "That photo was deleted." : "Those photos were deleted."))], to: messageID)
        }
        await RecordKeeper.beforeTurn(context.journal, self)
        var parts = await handler.parts(ask, attach: plan.parts, context: context)
        if let sent = await PhotoParts.new(photos, for: domain ?? .food, context.journal) { parts[sent.name] = sent.part }
        let input = TurnInput(
            ability: plan.ability, trigger: trigger, text: text, card: coach.card(hint: hint, thread: messages, context: context),
            parts: parts, domain: domain)
        // Cleared while the parts were read: nothing is sent.
        guard working != nil else { return }
        let planned = plan.ability
        let tools = HandlerTools { @MainActor [context] call, areas, routed in
            await coach.handler(for: routed ?? planned).tool(call, areas: areas, context: context)
        }
        let stream = coach.client.run(input, consent: consent, tools: tools)
        let task = Task { [weak self, context] () -> TurnOutcome? in
            for await update in stream {
                switch update {
                case .status: break
                case .block(let wire):
                    if let block = GeneralCoach.block(wire, journal: context.journal) { self?.working?.blocks.append(block) }
                case .text(let prose): self?.working?.prose = prose
                case .finished(let outcome): return outcome
                }
            }
            return nil
        }
        turn = task
        let limit = asked.whole.map { _ in
            Task { [weak self] in
                try? await Task.sleep(for: Self.foodWait)
                guard !Task.isCancelled else { return }
                self?.late = messageID
                task.cancel()
            }
        }
        let outcome = await task.value
        limit?.cancel()
        turn = nil
        if let whole = asked.whole, late == messageID || outcome.map({ $0.reason != .ok && $0.reason != .stopped }) == true {
            (late, working) = (nil, nil)
            if let outcome, outcome.reason != .stopped { coach.allowance.band = outcome.band }
            guard isShown(messageID) else { return }
            return await alone(whole, messageID)
        }
        // Stop: the call is dropped, nothing is applied and nothing is said.
        guard let outcome, outcome.reason != .stopped, isShown(messageID) else {
            working = nil
            return
        }
        // While a reply's changes are being made the row stays; the reply takes its place.
        if outcome.reason != .ok { working = nil }
        coach.allowance.band = outcome.band
        if outcome.reason != .offline { forget(messageID) }
        switch outcome.reason {
        case .ok:
            let answered = coach.handler(for: outcome.ability ?? plan.ability)
            var blocks = await answered.blocks(outcome, ask: ask, context: context)
            if blocks.isEmpty { blocks = await asked.whole?.alone() ?? fallback }
            working = nil
            coach.recordRead(outcome.read, at: context.journal.clock())
            let message = append(
                .coach, blocks, answeredBy: .claude(outcome.ability), read: outcome.read, answers: messageID)
            if let landed = messages.first(where: { $0.id == message }) { replyLanded?(landed) }
        case .clarify:
            let clarify = outcome.clarify ?? Clarify(question: "", options: [])
            reply([CoachBlock(.clarify(question: clarify.question, options: clarify.options, messageID: messageID))], to: messageID)
        case .offline:
            wait(messageID)
            if !fallback.isEmpty { reply(fallback, to: messageID) }
        case .enough:
            reply([CoachBlock(.gate(.spent(returns: outcome.band.returns, messageID: messageID)))] + fallback, to: messageID)
        case .noConsent: reply([CoachBlock(.consent)] + fallback, to: messageID)
        case .unverified, .guest: reply([CoachBlock(.gate(.verify))] + fallback, to: messageID)
        default: reply([CoachBlock(.gate(.failed(outcome.reason, messageID: messageID)))] + fallback, to: messageID)
        }
    }

    /// Stop: cancels the call. A turn that never reached its end is not charged.
    func stop() {
        if turn == nil { working = nil }
        turn?.cancel()
    }

    /// "Send now" on a message kept for a connection, and the automatic send when one returns. A message kept for
    /// the allowance waits for its time.
    func sendWaiting(_ messageID: String) async {
        guard let message = messages.first(where: { $0.id == messageID && $0.waitingSince != nil }) else { return }
        if let until = message.keptUntil, until > context.journal.clock() { return }
        await askClaude(messageID, trigger: .retry)
    }

    /// Messages kept for a connection or the allowance, oldest first.
    var waiting: [CoachMessage] { messages.filter { $0.waitingSince != nil } }

    /// "Keep it for tomorrow" on the spent card: the message sends by itself at `until` (`KeptSends`).
    func keep(_ messageID: String, until: Date) {
        guard let m = messages.firstIndex(where: { $0.id == messageID && $0.from == .person }) else { return }
        let now = context.journal.clock()
        messages[m].waitingSince = now
        messages[m].keptSince = messages[m].keptSince ?? now
        messages[m].keptUntil = until
        coach?.keepWaiting(waiting)
    }

    /// Drops a kept message's wait: "Discard" on the allowance card, or the person gave up on it.
    func discardWaiting(_ messageID: String) { forget(messageID) }

    /// The earliest time a message kept for the allowance sends.
    var nextKept: Date? { messages.compactMap { $0.waitingSince == nil ? nil : $0.keptUntil }.min() }

    /// Whether a message kept for the allowance is due.
    var keptDue: Bool { nextKept.map { $0 <= context.journal.clock() } ?? false }

    /// Sends each message kept for the allowance whose time has come, earliest first.
    func sendKept() async {
        let now = context.journal.clock()
        let due = messages.filter { m in m.waitingSince != nil && m.keptUntil.map { $0 <= now } == true }
            .sorted { ($0.keptUntil ?? now) < ($1.keptUntil ?? now) }
        for message in due {
            while working != nil {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            await askClaude(message.id, trigger: .retry)
        }
    }

    private func wait(_ messageID: String) {
        guard let m = messages.firstIndex(where: { $0.id == messageID }) else { return }
        let since = messages[m].keptSince ?? messages[m].waitingSince ?? context.journal.clock()
        messages[m].keptSince = since
        messages[m].keptUntil = nil
        setWaiting(messageID, since)
    }

    private func setWaiting(_ messageID: String, _ since: Date?) {
        guard let m = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[m].waitingSince = since
        coach?.keepWaiting(waiting)
    }

    /// The message is no longer kept for anything.
    private func forget(_ messageID: String) {
        guard let m = messages.firstIndex(where: { $0.id == messageID }) else { return }
        messages[m].keptSince = nil
        messages[m].keptUntil = nil
        setWaiting(messageID, nil)
    }

    private func reply(_ blocks: [CoachBlock], to messageID: String) {
        append(.coach, blocks, answers: messageID)
    }

    private func alone(_ whole: ReadWhole, _ messageID: String) async { reply(await whole.alone(), to: messageID) }

    /// What the coach last said before a message, which a photo with no words answers.
    private func lastSaid(before messageID: String) -> String? {
        let at = messages.firstIndex { $0.id == messageID } ?? messages.endIndex
        guard let said = messages[..<at].last, said.from == .coach else { return nil }
        return said.blocks.compactMap { if case .text(let words) = $0.kind { words } else { nil } }.joined(separator: " ")
    }

    /// The text of a person's message.
    func words(of messageID: String) -> String? {
        guard let message = messages.first(where: { $0.id == messageID && $0.from == .person }) else { return nil }
        return message.blocks.compactMap { if case .text(let words) = $0.kind { words } else { nil } }.joined(separator: "\n")
    }

    /// What `clear` took away, until something is said or the conversation is closed.
    private(set) var cleared: (messages: [CoachMessage], before: Date?)?

    /// An empty conversation: what was said is not read back, and an answer under way is dropped.
    func clear() {
        cleared = (messages, context.settings.threadClearedAt)
        context.settings.threadClearedAt = context.journal.clock()
        messages = []
        next = []
        working = nil
        turn?.cancel()
        coach?.keepWaiting([])
    }

    func takeBackClear() {
        guard let cleared, messages.isEmpty else { return }
        context.settings.threadClearedAt = cleared.before
        messages = cleared.messages
        self.cleared = nil
    }

    func forgetCleared() { cleared = nil }

    /// False once the message was cleared.
    private func isShown(_ messageID: String) -> Bool { messages.contains { $0.id == messageID } }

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

    /// A review card's Save: logs the ticked rows and puts the receipts in place of the card.
    func saveReview(_ block: CoachBlock, _ rows: [ReviewItem]) async {
        let blocks = await PhoneTier.save(rows, spoken: spoken(before: block), journal: context.journal)
        swap(block, for: blocks, andItsQuestion: true)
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

    /// `andItsQuestion`: with the "Is this right?" that stood over the card, answered by the tap.
    private func swap(_ block: CoachBlock, for blocks: [CoachBlock], andItsQuestion: Bool = false) {
        guard !blocks.isEmpty else { return }
        if let m = messages.firstIndex(where: { $0.blocks.contains { $0.id == block.id } }),
            let b = messages[m].blocks.firstIndex(where: { $0.id == block.id })
        {
            var from = b
            if andItsQuestion, b > 0, case .text(let asked) = messages[m].blocks[b - 1].kind, asked.count < 60, asked.hasSuffix("?") { from = b - 1 }
            var put = blocks
            // "Logged." is for a reply with nothing else in it.
            if andItsQuestion, messages[m].blocks.count > b - from + 1, case .text? = put.first?.kind { put.removeFirst() }
            messages[m].blocks.replaceSubrange(from...b, with: put)
            watchExpiry(put)
        } else {
            append(.coach, blocks)
        }
    }

    /// A confirm card's button: the receipt that takes its place carries its Undo.
    func confirm(_ block: CoachBlock) async {
        guard case .confirm(let proposal) = block.kind, !confirming.contains(block.id) else { return }
        switch proposal {
        case .settings(let p):
            swap(block, for: SettingChanges.make(p.changes, context.settings, confirmed: true))
        case .action(let p):
            confirming.insert(block.id)
            defer { confirming.remove(block.id) }
            swap(block, for: await TalkReply.run(p.action, journal: context.journal, confirmed: true))
        }
    }

    var journal: JournalModel { context.journal }

    /// Opens what a `link` or `flow` block points at.
    func open(_ target: BlockTarget) {
        switch target {
        case .coach: context.navigator.openCoach()
        case .place(let place): context.navigator.show(place)
        case .route(let route):
            context.navigator.show(.today)
            context.navigator.open(route)
        // Once it has been said yes to, the switches themselves.
        case .flow(.consent) where coach?.consent.given == true: open(.route(.settingsLeaves))
        case .flow(let flow): context.navigator.start(flow)
        case .day(let day):
            context.journal.day = day
            context.navigator.show(.today)
        }
    }

    /// Puts a reply in the thread without a question: seeds, renders, a check-in that came due.
    @discardableResult
    func append(
        _ from: CoachMessage.Speaker, _ blocks: [CoachBlock], spoken: Bool = false,
        answeredBy: CoachMessage.Answerer = .phone, read: ReadLine? = nil, waitingSince: Date? = nil, answers: String? = nil,
        keptUntil: Date? = nil, photos: [String] = [], id: String = UUID().uuidString
    ) -> String {
        cleared = nil
        messages.append(
            CoachMessage(
                id: id, from: from, at: context.journal.clock(), blocks: blocks, spoken: spoken, answeredBy: answeredBy,
                read: read, waitingSince: waitingSince, answers: answers, keptUntil: keptUntil,
                keptSince: waitingSince, photos: photos))
        watchExpiry(blocks)
        return id
    }

    /// Messages read back from `coachThread` or kept from the last launch, put in time order among those already
    /// here. An id already shown keeps its place and state.
    func restore(_ stored: [CoachMessage]) {
        let have = Set(messages.map(\.id))
        let cleared = context.settings.threadClearedAt
        let new = stored.filter { m in !have.contains(m.id) && cleared.map { m.at > $0 } ?? true }
        guard !new.isEmpty else { return }
        // A phone reply can land in the same millisecond as the message it answers, and a reload brings records in
        // the store's order, so at a tie the person's message goes first, then a reply after the one it answers.
        messages = (messages + new).enumerated().sorted { a, b in
            guard a.element.at == b.element.at else { return a.element.at < b.element.at }
            if b.element.answers == a.element.id { return true }
            if a.element.answers == b.element.id { return false }
            if a.element.from != b.element.from { return a.element.from == .person }
            return a.offset < b.offset
        }.map(\.element)
        for message in new { watchExpiry(message.blocks) }
    }

    /// The working row for a turn run outside `askClaude` (`PlanTurn.retry`), and in renders.
    func hold(_ turn: WorkingTurn?) { working = turn }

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

    func replace(_ blockID: String, with kind: CoachBlock.Kind, did: ProposedAction? = nil) {
        for m in messages.indices {
            for b in messages[m].blocks.indices where messages[m].blocks[b].id == blockID {
                messages[m].blocks[b].kind = kind
                if let did { messages[m].blocks[b].did = did }
            }
        }
    }
}

/// Sends messages kept for the allowance once their time comes, whether or not Coach is on screen.
@MainActor enum KeptSends {
    /// The allowance returns at a day's turn, so a check this often is on time enough.
    static let every: Duration = .seconds(15)

    static func attach(_ conversation: ConversationModel) {
        Task { [weak conversation] in
            while !Task.isCancelled {
                try? await Task.sleep(for: every)
                guard let model = conversation else { return }
                if model.keptDue { await model.sendKept() }
            }
        }
    }
}
