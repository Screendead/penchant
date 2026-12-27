import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

// Owner 7. `notes` and `tags`: built-in tags suggested for a note with a quote from it, the one follow-up
// question, older notes as a background batch, and tidying the person's own tags.

/// The note a `notes` turn reads: an entry's note or a day note, as it is now.
struct NoteTarget: Equatable, Sendable {
    var entryID: String?
    var day: DayKey?
    var text: String
    var tags: [String]

    var ref: NoteRef { NoteRef(day: day, entryID: entryID, quote: text) }

    init(entry: Entry, day: DayKey) {
        entryID = entry.id
        self.day = day
        text = entry.content.note ?? ""
        tags = entry.content.triggers
    }

    init(dayNote: DayNote) {
        day = DayKey(parsing: dayNote.day)
        text = dayNote.text
        tags = dayNote.triggers
    }

    init(entryID: String?, day: DayKey?, text: String, tags: [String] = []) {
        self.entryID = entryID
        self.day = day
        self.text = text
        self.tags = tags
    }
}

@MainActor struct NoteTags: AbilityHandling {
    /// Nil when the router chose `notes` for a message: then the reply is drawn as prose.
    var target: NoteTarget?

    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea> { [.notes] }

    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        guard let target, let text = NoteChecks.sendable(target.text) else { return [:] }
        return ["note": AttachedPart(.notes, .object(["text": .string(text)]), count: "1 note")]
    }

    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        guard let target else { return ReplyBlocks.plain(outcome.reply) }
        guard let reply = outcome.reply else { return [] }
        let tags = NoteChecks.tags(reply.actions, note: target.text, has: target.tags)
        let question = ask.trigger == .note ? NoteChecks.question(reply, note: target.text) : nil
        var blocks: [CoachBlock] = []
        if !tags.isEmpty {
            NoteSuggestions.shared.offer(tags, for: target)
            blocks.append(CoachBlock(.note(target.ref)))
        }
        if let question {
            let quoted = NoteRef(day: target.day, entryID: target.entryID, quote: question.quote)
            blocks.append(CoachBlock(.question(FollowUp(note: quoted, question: question.question, answer: nil))))
        }
        return blocks
    }
}

@MainActor struct TagTidy: AbilityHandling {
    /// The own-words labels to send, most used first. Empty when the router chose `tags` for a message.
    var labels: [String] = []

    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea> { [.notes] }

    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        guard !labels.isEmpty else { return [:] }
        let count = labels.count == 1 ? "1 tag of your own" : "\(labels.count) tags of your own"
        return ["labels": AttachedPart(.notes, .array(labels.map(WireValue.string)), count: count)]
    }

    /// Asked in words, the tidy opens as its flow, which shows every label before anything is sent.
    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        [CoachBlock(.flow(label: "Merge tags that mean the same thing.", route: .tagTidy))]
    }
}

// MARK: Turns with no message

/// A turn the person did not type: a note just saved, older notes, the tidy. The same gates, consent filter and
/// "what I read" ledger as a message; nothing from the thread rides along.
@MainActor enum BackgroundTurn {
    static func run(
        _ handler: some AbilityHandling, ability: Ability, trigger: Trigger, coach: CoachCenter, context: PhoneTierContext
    ) async -> (Gate, TurnOutcome?) {
        let ask = CoachAsk(messageID: nil, text: "", trigger: trigger)
        let gate = await coach.gate(needs: handler.needs(ask, context: context))
        guard gate == .open, let consent = coach.consent.record else { return (gate, nil) }
        let parts = await handler.parts(ask, attach: [], context: context)
        guard !parts.isEmpty else { return (gate, nil) }
        var card = coach.card(hint: nil, thread: [], context: context)
        card.habits = nil
        let input = TurnInput(ability: ability, trigger: trigger, text: nil, card: card, parts: parts)
        var outcome: TurnOutcome?
        for await update in coach.client.run(input, consent: consent) {
            if case .finished(let done) = update { outcome = done }
        }
        guard let outcome, outcome.reason != .stopped else { return (gate, nil) }
        coach.allowance.band = outcome.band
        if outcome.reason == .ok { coach.recordRead(outcome.read, at: context.journal.clock()) }
        return (gate, outcome)
    }
}

/// Reading notes for tags: one being written (with the one question), and older ones in a batch.
@MainActor enum NoteReading {
    enum Findings: Sendable {
        /// Nothing was sent: a gate is shut, and the person asked for nothing, so nothing is said.
        case closed
        case failed
        case found([CheckedTag], CheckedQuestion?)
    }

    /// What a note still being written gives, for the pages that show it there and then.
    static func findings(_ target: NoteTarget, coach: CoachCenter, context: PhoneTierContext) async -> Findings {
        let (gate, outcome) = await BackgroundTurn.run(
            NoteTags(target: target), ability: .notes, trigger: .note, coach: coach, context: context)
        guard gate == .open else { return .closed }
        guard let outcome, outcome.reason == .ok, let reply = outcome.reply else { return .failed }
        return .found(
            NoteChecks.tags(reply.actions, note: target.text, has: target.tags), NoteChecks.question(reply, note: target.text))
    }

    /// Up to `OlderNotes.batch` unread entry notes, newest first, one call each. Returns how many were read.
    @discardableResult
    static func readOlder(coach: CoachCenter, conversation: ConversationModel, context: PhoneTierContext) async -> Int {
        let journal = context.journal
        var progress = OlderNotes.progress(journal)
        var read = 0
        for target in await OlderNotes.next(journal, progress: progress) {
            guard !Task.isCancelled else { break }
            guard await post(target, trigger: .olderNotes, coach: coach, conversation: conversation, context: context)
            else { break }
            if let id = target.entryID { progress.read.insert(id) }
            progress.count(on: journal.today)
            OlderNotes.save(progress, journal)
            read += 1
        }
        return read
    }

    /// False when nothing went: a gate, a failure or Stop.
    @discardableResult
    private static func post(
        _ target: NoteTarget, trigger: Trigger, coach: CoachCenter, conversation: ConversationModel,
        context: PhoneTierContext
    ) async -> Bool {
        let handler = NoteTags(target: target)
        let (_, outcome) = await BackgroundTurn.run(handler, ability: .notes, trigger: trigger, coach: coach, context: context)
        guard let outcome, outcome.reason == .ok else { return false }
        let blocks = await handler.blocks(outcome, ask: CoachAsk(text: "", trigger: trigger), context: context)
        if !blocks.isEmpty {
            conversation.append(.coach, blocks, answeredBy: .claude(.notes), read: outcome.read)
        }
        return true
    }
}

/// The older-notes batch, held outside any screen so it keeps going when the person leaves for the conversation.
@MainActor @Observable final class OlderNotesBatch {
    static let shared = OlderNotesBatch()
    private(set) var running = false
    private(set) var lastRead: Int?
    @ObservationIgnored private var task: Task<Void, Never>?

    func start(coach: CoachCenter, conversation: ConversationModel, context: PhoneTierContext) {
        guard !running else { return }
        running = true
        task = Task {
            let read = await NoteReading.readOlder(coach: coach, conversation: conversation, context: context)
            lastRead = read
            running = false
            task = nil
        }
    }

    func stop() { task?.cancel() }
}

/// Starts or stops the older-notes batch. For Settings > Privacy or the guide.
struct OlderNotesRow: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(Navigator.self) private var navigator
    private var batch: OlderNotesBatch { .shared }

    var body: some View {
        LinkRow(
            batch.running ? "Stop tagging older notes" : "Tag older notes",
            value: batch.running ? nil : batch.lastRead.map { $0 == 1 ? "1 read" : "\($0) read" }, chevron: false
        ) {
            if batch.running {
                batch.stop()
            } else {
                batch.start(
                    coach: coach, conversation: conversation,
                    context: PhoneTierContext(journal: journal, settings: settings, navigator: navigator))
            }
        }
    }
}

/// Which older notes were read, kept sealed on the phone since it names entries.
struct OlderNotesProgress: Codable, Equatable, Sendable {
    var read: Set<String> = []
    var day = ""
    var today = 0

    mutating func count(on day: DayKey) {
        if self.day != day.description {
            self.day = day.description
            today = 0
        }
        today += 1
    }

    func countToday(_ day: DayKey) -> Int { self.day == day.description ? today : 0 }
}

@MainActor enum OlderNotes {
    static let batch = 20
    /// A day's reads on this phone, under the server's allowance so new notes are still read.
    static let dailyCap = 40

    static func progress(_ journal: JournalModel) -> OlderNotesProgress {
        journal.deviceFile(.olderNotes)?.read(OlderNotesProgress.self) ?? OlderNotesProgress()
    }

    static func save(_ progress: OlderNotesProgress, _ journal: JournalModel) {
        journal.deviceFile(.olderNotes)?.write(progress)
    }

    /// Unlocked entries with a note, not read yet and with room for a tag, newest first. Day notes are never
    /// offered.
    static func next(_ journal: JournalModel, progress: OlderNotesProgress) async -> [NoteTarget] {
        let room = min(batch, dailyCap - progress.countToday(journal.today))
        guard room > 0 else { return [] }
        let days = journal.days
        return await journal.allEntries()
            .filter { entry in
                !entry.locked && !progress.read.contains(entry.id)
                    && entry.content.triggers.count < NoteChecks.maxTags
                    && NoteChecks.sendable(entry.content.note ?? "") != nil
            }
            .sorted { $0.createdAt.date > $1.createdAt.date }
            .prefix(room)
            .map { NoteTarget(entry: $0, day: days.day(containing: $0.createdAt.date)) }
    }
}

// MARK: Checks on what came back

struct CheckedTag: Equatable, Sendable {
    var path: String
    var quote: String
}

struct CheckedQuestion: Equatable, Sendable {
    var question: String
    var quote: String
}

/// The phone's own checks on a reply; the server runs the same ones before sending it.
enum NoteChecks {
    static let maxNote = DayNoteSet.maxLength
    static let maxTags = 10
    static let maxSuggested = 4
    static let maxQuestion = 140
    static let maxQuote = 120
    static let maxAnswer = 500
    static let maxLabels = 200
    static let maxLabel = 60

    /// The note as sent: 1 to 2000 UTF-16 units with something besides white space.
    static func sendable(_ note: String) -> String? {
        guard note.utf16.count <= maxNote, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return note
    }

    /// Tags from `tags.apply`: a path in the tree, quoted from the note as it is now, not already on it, and no more
    /// than the note has room for. The server sends `tags: [{path, quote}]`; the catalogue's shape is `tags: [path]`
    /// with `quotes` beside it, index for index. `targets` is not read: a turn carries one note.
    static func tags(_ actions: [ProposedAction], note: String, has: [String]) -> [CheckedTag] {
        var out: [CheckedTag] = []
        let room = max(0, min(maxSuggested, maxTags - has.count))
        for action in actions where action.tool == "tags.apply" || action.tool == "note.tag" {
            let shared = action.input["quote"]?.string
            let quotes = action.input["quotes"]?.array ?? []
            for (i, tag) in (action.input["tags"]?.array ?? []).enumerated() {
                let parallel = i < quotes.count ? quotes[i].string : nil
                guard let path = tag.string ?? tag["path"]?.string, let quote = tag["quote"]?.string ?? parallel ?? shared
                else { continue }
                let trimmed = quote.trimmingCharacters(in: .whitespacesAndNewlines)
                guard TriggerTree.labels(path) != nil, !has.contains(path), !out.contains(where: { $0.path == path }),
                    !trimmed.isEmpty, trimmed.utf16.count <= maxQuote, note.contains(trimmed)
                else { continue }
                out.append(CheckedTag(path: path, quote: trimmed))
            }
        }
        return Array(out.prefix(room))
    }

    /// The one question, from a `question` block or an `ask_follow_up` action: short, one line, one `?` at its end,
    /// no digit, none of the denied words, and its quote in the note.
    static func question(_ reply: Reply, note: String) -> CheckedQuestion? {
        let fields =
            reply.blocks.first(where: { $0.type == "question" })?.fields
            ?? reply.actions.first(where: { $0.tool == "ask_follow_up" })?.input
        guard let raw = fields?["question"]?.string, let quote = fields?["quote"]?.string else { return nil }
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, q.utf16.count <= maxQuestion, !q.contains(where: \.isNewline), q.hasSuffix("?"),
            q.filter({ $0 == "?" }).count == 1, !q.unicodeScalars.contains(where: { ("0"..."9").contains($0) }), !denied(q),
            !quote.trimmingCharacters(in: .whitespaces).isEmpty, quote.utf16.count <= maxQuote, note.contains(quote)
        else { return nil }
        return CheckedQuestion(question: q, quote: quote)
    }

    static func denied(_ text: String) -> Bool {
        let lower = text.lowercased()
        return deniedTerms.contains { term in
            var from = lower.startIndex
            while let found = lower.range(of: term, range: from..<lower.endIndex) {
                let before = found.lowerBound == lower.startIndex ? nil : lower[lower.index(before: found.lowerBound)]
                let after = found.upperBound == lower.endIndex ? nil : lower[found.upperBound]
                if !isWordPart(before) && !isWordPart(after) { return true }
                from = lower.index(after: found.lowerBound)
            }
            return false
        }
    }

    private static func isWordPart(_ c: Character?) -> Bool {
        guard let c else { return false }
        return ("a"..."z").contains(c) || c == "'"
    }

    /// `functions/note_reader.js` `DENIED_TERMS`, unchanged.
    static let deniedTerms = [
        "how much", "how many", "amount", "amounts", "quantity", "number of", "count", "counted", "units", "more than",
        "less than", "fewer", "should", "shouldn't", "need to", "needs to", "have to", "must", "try", "consider",
        "maybe you", "might want", "recommend", "suggest", "advice", "help", "support", "encourage", "good", "bad",
        "better", "worse", "wrong", "okay", "ok", "alright", "fine", "normal", "proud", "well done", "great",
        "congratulations", "guilt", "guilty", "shame", "ashamed", "regret", "mistake", "excuse", "problem", "problems",
        "issue", "addict", "addicted", "addiction", "addictive", "dependence", "dependent", "dependency", "alcoholic",
        "alcoholism", "abuse", "habit-forming", "disorder", "relapse", "relapsed", "recovery", "sober", "sobriety",
        "clean", "craving", "cravings", "healthy", "unhealthy", "health", "risk", "risky", "harm", "harmful", "damage",
        "danger", "dangerous", "worry", "worried", "worrying", "concern", "concerned", "concerning", "too much",
        "too many", "excessive", "binge", "therapy", "therapist", "doctor", "treatment", "will you", "would you",
        "going to", "next time", "tomorrow", "future", "from now on", "plan to", "stop", "stopping", "quit", "quitting",
        "cut down", "cut back", "cutting", "reduce", "avoid", "change", "goal", "goals", "instead", "why", "ai",
        "claude", "assistant", "chatbot", "language model", "as a model", "anthropic",
    ]

    /// An own-words label that may be sent: 1 to 60 units, one line.
    static func sendableLabel(_ label: String) -> Bool {
        let n = label.utf16.count
        return n >= 1 && n <= maxLabel && !label.contains(where: \.isNewline)
            && !label.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Merges (labels into one of them) and mappings (labels onto a path in the tree) from `tags.merge`, whose target
    /// is `to` (a label or a path) or `toTag` (a path). Every
    /// label was sent, each sits in one suggestion at most, and a suggestion changes something.
    static func tidy(_ actions: [ProposedAction], sent: [String]) -> [TidySuggestion] {
        let sentSet = Set(sent)
        var used: Set<String> = []
        var out: [TidySuggestion] = []
        for action in actions where action.tool == "tags.merge" {
            let input = action.input
            guard let into = input["toTag"]?.string ?? input["to"]?.string ?? input["into"]?.string else { continue }
            let rawFrom = input["from"]?.array?.compactMap(\.string) ?? input["from"]?.string.map { [$0] } ?? []
            var from: [String] = []
            for label in rawFrom where label != into && !from.contains(label) { from.append(label) }
            let intoOK = sentSet.contains(into) || TriggerTree.labels(into) != nil
            guard intoOK, !from.isEmpty, from.allSatisfy(sentSet.contains), used.isDisjoint(with: from + [into]) else {
                continue
            }
            used.formUnion(from)
            if sentSet.contains(into) { used.insert(into) }
            out.append(TidySuggestion(from: from, into: into))
        }
        return out
    }
}

// MARK: Tag suggestions on a note

/// Suggested tags waiting on the person, by note. The `note` block carries only its quote, so the tags it offers
/// are held here.
@MainActor @Observable final class NoteSuggestions {
    struct Offer: Equatable {
        var target: NoteTarget
        var tags: [CheckedTag]
        var picked: Set<String>
        /// The tags saved, once they are.
        var saved: [String]?
    }

    static let shared = NoteSuggestions()
    private(set) var offers: [NoteRef: Offer] = [:]

    func offer(_ tags: [CheckedTag], for target: NoteTarget) {
        offers[target.ref] = Offer(target: target, tags: tags, picked: Set(tags.map(\.path)), saved: nil)
    }

    func toggle(_ path: String, on note: NoteRef) {
        guard var offer = offers[note] else { return }
        if offer.picked.contains(path) { offer.picked.remove(path) } else { offer.picked.insert(path) }
        offers[note] = offer
    }

    /// The saved state without a write, for renders.
    func markSaved(_ note: NoteRef) {
        guard let offer = offers[note] else { return }
        offers[note]?.saved = offer.tags.map(\.path).filter(offer.picked.contains)
    }

    /// Adds the ticked tags to the note through its action; the Undo bar takes it back.
    func save(_ note: NoteRef, journal: JournalModel) async {
        guard let offer = offers[note] else { return }
        let added = offer.tags.map(\.path).filter(offer.picked.contains)
        guard !added.isEmpty else { return }
        let tags = offer.target.tags + added.filter { !offer.target.tags.contains($0) }
        let receipt: ActionReceipt?
        if let id = offer.target.entryID {
            receipt = await journal.run(EntrySetContext.self, .init(entryId: id, tags: tags), via: .coach)
        } else if let day = offer.target.day {
            receipt = await journal.run(
                DayNoteSet.self, .init(day: day.description, text: offer.target.text, tags: tags), via: .coach)
        } else {
            return
        }
        guard receipt?.outcome == .applied else { return }
        offers[note]?.saved = added
        offers[note]?.target.tags = tags
    }
}

extension NoteRef: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(day)
        hasher.combine(entryID)
        hasher.combine(quote)
    }
}

struct NoteQuote: View {
    let note: NoteRef
    @Environment(JournalModel.self) private var journal
    @State private var saving = false

    private var offer: NoteSuggestions.Offer? { NoteSuggestions.shared.offers[note] }

    var body: some View {
        CoachCard {
            Text("\u{201C}\(note.quote)\u{201D}").type(TypeScale.bodyL)
            if let day = note.day { Text(journal.dayWords(day)).type(TypeScale.bodyS, .muted) }
            if let offer {
                if let saved = offer.saved {
                    Text("Tagged " + saved.map(Self.label).joined(separator: ", ")).type(TypeScale.body, .muted)
                } else {
                    suggestions(offer)
                }
            }
        }
    }

    @ViewBuilder private func suggestions(_ offer: NoteSuggestions.Offer) -> some View {
        VStack(alignment: .leading, spacing: ChoiceRow.gap) {
            ForEach(offer.tags, id: \.path) { tag in
                ChoiceRow(Self.label(tag.path), selected: offer.picked.contains(tag.path)) {
                    NoteSuggestions.shared.toggle(tag.path, on: note)
                }
                .accessibilityHint("From \u{201C}\(tag.quote)\u{201D}")
            }
        }
        Pill(offer.picked.count == 1 ? "Add tag" : "Add tags", filled: true, wide: true) {
            guard !saving else { return }
            saving = true
            Task {
                await NoteSuggestions.shared.save(note, journal: journal)
                saving = false
            }
        }
        .disabled(offer.picked.isEmpty)
        .opacity(offer.picked.isEmpty ? 0.4 : 1)
    }

    /// The leaf's own label: "Stressed", not "How I felt › Stressed".
    static func label(_ path: String) -> String { TriggerTree.labels(path)?.last ?? path }
}

// MARK: The one question

/// The one follow-up question about a note. The answer is stored on the note (`followUpAnswer`).
struct FollowUpCard: View {
    let block: CoachBlock
    let followUp: FollowUp
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @State private var draft = ""
    @State private var skipped = false
    @State private var saving = false

    var body: some View {
        CoachCard {
            Text(followUp.question).type(TypeScale.rowTitle)
            if let answer = followUp.answer {
                Text(answer).type(TypeScale.bodyL, .muted)
            } else if skipped {
                Text("Skipped").type(TypeScale.body, .muted)
            } else {
                KitField("Your answer", text: $draft)
                    .onChange(of: draft) { _, new in
                        if new.utf16.count > NoteChecks.maxAnswer {
                            draft = String(new.utf16.prefix(NoteChecks.maxAnswer)) ?? draft
                        }
                    }
                HStack(spacing: Space.m) {
                    Pill("Save", filled: true) { save() }
                        .disabled(trimmed.isEmpty || saving)
                        .opacity(trimmed.isEmpty ? 0.4 : 1)
                    QuietButton("Skip") { skipped = true }
                }
            }
        }
    }

    private var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() {
        let answer = trimmed
        guard !answer.isEmpty, !saving else { return }
        saving = true
        Task {
            let saved = await FollowUpSave.save(followUp, answer: answer, journal: journal)
            saving = false
            if saved {
                var answered = followUp
                answered.answer = answer
                conversation.replace(block.id, with: .question(answered))
            }
        }
    }
}

/// Stores a typed answer with its question and quote as the note's `followUpQuestion`, `followUpQuote` and
/// `followUpAnswer`. A refusal's words show in the Undo bar.
@MainActor enum FollowUpSave {
    static func save(_ followUp: FollowUp, answer: String, journal: JournalModel) async -> Bool {
        let entryID = followUp.note.entryID
        let input = NoteFollowUp.Input(
            entryId: entryID, day: entryID == nil ? followUp.note.day?.description : nil, question: followUp.question,
            quote: followUp.note.quote, answer: answer)
        return await journal.run(NoteFollowUp.self, input, via: .coach)?.outcome == .applied
    }
}
