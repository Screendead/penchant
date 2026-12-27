import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Mood, logging and editing in one flow. `entryID` ties a new mood to the entry it was asked after; `editing` opens an
/// existing mood on the same pages, with Delete.
struct MoodFlow: View {
    let entryID: String?
    let editing: String?
    let start: MoodPages.Start
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal

    init(entryID: String? = nil, start: MoodPages.Start = .init()) {
        self.entryID = entryID
        editing = nil
        self.start = start
    }

    init(editing id: String) {
        entryID = nil
        editing = id
        start = .init()
    }

    var body: some View {
        let ask = entryID.flatMap { id in MoodAsks.waiting(journal) { $0.entryID == id } }
        MoodPages(
            editing.map(MoodPages.Purpose.edit) ?? .log(via: entryID == nil || ask != nil ? .wheel : .entrySheet, entryID: entryID, at: nil),
            ask: ask, about: (ask?.habitID ?? entryID.flatMap { journal.entry($0)?.viceID }).map { [MoodAbout.habit($0)] } ?? [], start: start,
            leave: "Close", done: { navigator.endFlow() })
    }
}

/// A mood while its pages are open.
struct MoodDraft: Equatable {
    /// A family, perhaps how strongly, perhaps a word for it.
    struct Feeling: Equatable {
        var family: String
        var word: String?
        var strength: Int?
    }

    var feelings: [Feeling] = []
    var cantSay = false
    var span = MoodSpan.now
    var about: [String] = []
    var note = ""

    var answered: Bool { cantSay || !feelings.isEmpty }
    fileprivate var also: MoodAlso? {
        feelings.dropFirst().first.map { MoodAlso(family: $0.family, word: $0.word, strength: $0.strength.map(Int64.init)) }
    }
}

/// How strong a feeling is, in words, 1 first.
enum MoodStrength {
    static let words = ["A little", "Somewhat", "Quite", "Very", "Extremely"]
    static func word(_ n: Int?) -> String? { n.flatMap { words.indices.contains($0 - 1) ? words[$0 - 1] : nil } }

    /// "Fear, very", "Anxious", "Can't say".
    @MainActor static func says(_ f: MoodDraft.Feeling) -> String {
        [MoodVocabulary.shared.label(word: f.word, family: f.family), word(f.strength)?.lowercased()].compactMap { $0 }.joined(separator: ", ")
    }

    @MainActor static func says(_ log: MoodLog) -> [String] {
        log.cantSay || log.feelings.isEmpty
            ? ["Can\u{2019}t say"] : log.feelings.map { says(.init(family: $0.family, word: $0.word, strength: $0.strength.map(Int.init))) }
    }
}

/// The mood pages, for any flow that asks how someone feels. One touch on the wheel says the feeling and how strong, and
/// lifting saves it; the word, a second feeling, what it was about and a note are there for whoever wants them.
struct MoodPages: View {
    enum Purpose {
        case log(via: MoodVia, entryID: String?, at: Date?)
        case edit(String)
        /// Nothing is written: whoever opened the pages keeps the answer. Nil takes it off.
        case draft(MoodDraft?, keep: (MoodDraft?) -> Void)
    }

    /// Where the pages open, for renders.
    struct Start {
        var draft: MoodDraft?
        var step = Step.wheel(0)
        var find = ""
    }

    enum Step: Hashable { case wheel(Int), word(Int), more }

    let purpose: Purpose
    /// The prompt this answers, if one asked.
    let ask: MoodAsk?
    let leaveTitle: String
    let eyebrow: String?
    let outerBack: (() -> Void)?
    let page: Int
    let pages: Int
    let done: () -> Void

    @State private var step: Step
    @State private var draft: MoodDraft
    @State private var find: String
    /// As last written.
    @State private var kept: MoodDraft?
    /// The mood once it is written, and what takes it back.
    @State private var written: ActionReceipt?
    @State private var saving: Task<Void, Never>?
    @State private var asked = false
    /// The mood opened to be changed; nil until it is read.
    @State private var stored: Mood?
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    private let vocabulary = MoodVocabulary.shared
    static let maxAbout = 12

    init(
        _ purpose: Purpose, ask: MoodAsk? = nil, about: [String] = [], start: Start = .init(), leave: String = "Close", page: Int = 0,
        of pages: Int = 1, eyebrow: String? = nil, back: (() -> Void)? = nil, done: @escaping () -> Void
    ) {
        self.purpose = purpose
        self.ask = ask
        leaveTitle = leave
        self.eyebrow = eyebrow
        outerBack = back
        self.page = page
        self.pages = pages
        self.done = done
        var first = start.draft ?? MoodDraft(about: about)
        if case .draft(let held?, _) = purpose { first = held }
        _draft = State(initialValue: first)
        _find = State(initialValue: start.find)
        let opens: Step =
            switch purpose {
            case .edit: .more
            case .draft(let held, _): held == nil ? .wheel(0) : .more
            case .log: start.step
            }
        _step = State(initialValue: opens)
    }

    private var editing: String? { if case .edit(let id) = purpose { id } else { nil } }
    private var drafting: Bool { if case .draft = purpose { true } else { false } }
    private var leave: FlowAction { FlowAction(leaveTitle, action: finish) }
    private var exists: Bool? { editing.map { journal.mood($0) != nil } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .wheel(let slot): wheelPage(slot)
            case .word(let slot): wordPage(slot)
            case .more: morePage
            }
        }
        .onAppear {
            vocabulary.install(on: journal)
            load(editing.flatMap(journal.mood))
            guard let ask, !asked else { return }
            asked = true
            MoodAsks.opened(ask, journal)
        }
        .onDisappear {
            guard let ask else { return }
            let answered = saving, journal = journal
            Task {
                await answered?.value
                await MoodAsks.closed(ask, journal)
            }
        }
        .task(id: editing) {
            guard let editing, journal.mood(editing) == nil else { return }
            load(await journal.record(.moods, byID: editing)?.mood)
        }
        .onChange(of: exists) { was, now in
            // Undo on the bar took the mood back.
            if was == true, now == false { done() }
        }
    }

    // MARK: Pages

    private func wheelPage(_ slot: Int) -> some View {
        let first = slot == 0
        let title = !first ? "What else?" : ask?.kind == .checkIn ? "And how do you feel?" : "How do you feel?"
        let back: (() -> Void)? = !first || editing != nil || draft.answered ? { step = draft.feelings.isEmpty ? .more : .word(0) } : outerBack
        return FlowPage(
            title, eyebrow: eyebrow, page: page, of: pages, back: back, leave: leave,
            secondary: first ? FlowAction("Can\u{2019}t say") { cantSay() } : nil
        ) {
            VStack(spacing: Space.xl) {
                MoodTouchWheel(feelings: draft.feelings, slot: slot) { family, strength in pick(family, strength, slot) }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, -Space.s)
                if first, written == nil, editing == nil, !drafting { SpanChoice(span: $draft.span) }
                if first { KitField("Find a word", text: $find).autocorrectionDisabled().textInputAutocapitalization(.never) }
                if first, !typed.isEmpty { words(vocabulary.find(find), slot: slot) }
            }
        }
    }

    private var typed: String { find.trimmingCharacters(in: .whitespaces) }

    private func wordPage(_ slot: Int) -> some View {
        let feeling = draft.feelings.indices.contains(slot) ? draft.feelings[slot] : nil
        let family = feeling?.family ?? ""
        let all = ranked(family), yours = shortlist(family)
        return FlowPage(
            "A word for it?", eyebrow: eyebrow, page: page, of: pages, back: { step = .wheel(slot) }, leave: leave,
            primary: FlowAction(drafting || editing != nil ? "Next" : "Done") { drafting || editing != nil ? step = .more : finish() },
            secondary: FlowAction("What was it about?") { step = .more }
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                feelings
                if !yours.isEmpty { words(yours, slot: slot) }
                VStack(alignment: .leading, spacing: Space.m) {
                    ForEach(all, id: \.word.id) { row in words([row.word] + row.finer, slot: slot) }
                }
            }
        }
    }

    private var morePage: some View {
        let changed = kept != nil && draft != kept
        let primary =
            editing == nil
            ? FlowAction("Done", enabled: draft.answered) { finish() }
            : FlowAction("Save", enabled: changed && draft.answered && noteFits) { Task { await save() } }
        let secondary: FlowAction? =
            editing != nil
            ? FlowAction("Delete", ink: .danger) { Task { await delete() } }
            : drafting ? FlowAction("Take it off", ink: .danger) { takeOff() } : nil
        return FlowPage(
            "What\u{2019}s it about?", eyebrow: eyebrow ?? stored.map { journal.timeWords($0.createdAt.date) }, page: page, of: pages,
            back: editing != nil || draft.feelings.isEmpty ? nil : { step = .word(0) }, leave: leave, primary: primary, secondary: secondary
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                feelings
                VStack(alignment: .leading, spacing: Space.s) {
                    WordFlow(spacing: Space.xs) { ForEach(MoodAbout.fixed, id: \.self) { about($0, Self.aboutWords($0, journal) ?? $0) } }
                    WordFlow(spacing: Space.xs) {
                        ForEach(journal.activeHabits, id: \.id) { about(MoodAbout.habit($0.id), $0.name) }
                    }
                }
                WordsField(prompt: "What was going on? For you to read later.", text: $draft.note, lines: 3, types: false)
                if !noteFits { Text("\(draft.note.utf16.count - TextBound.note.limit) too many").type(TypeScale.bodyS, .danger) }
            }
        }
    }

    /// Each feeling so far, its word and how strong; a tap says it again, the cross takes it off.
    private var feelings: some View {
        WordFlow(spacing: Space.xs) {
            if draft.cantSay { WordChip("Can\u{2019}t say", selected: true, says: "Change it") { step = .wheel(0) } }
            ForEach(Array(draft.feelings.enumerated()), id: \.offset) { i, f in
                FeelingChip(
                    words: MoodStrength.says(f), hue: look.palette.mood.family(f.family), open: { step = .wheel(i) },
                    remove: draft.feelings.count > 1 ? { change { $0.feelings.remove(at: i) } } : nil)
            }
            if draft.feelings.count == 1 { WordChip("+ Mixed", selected: false) { step = .wheel(1) } }
        }
    }

    private func words(_ list: [MoodVocabulary.Word], slot: Int) -> some View {
        WordFlow(spacing: Space.xs) {
            ForEach(list) { w in
                let on = draft.feelings.indices.contains(slot) && draft.feelings[slot].word == w.id
                WordChip(w.label, selected: on) { name(w, slot) }
            }
        }
    }

    private func about(_ tag: String, _ title: String) -> some View {
        let on = draft.about.contains(tag)
        return WordChip(title, selected: on) {
            change { d in
                if on { d.about.removeAll { $0 == tag } } else { d.about.append(tag) }
            }
        }
        .disabled(!on && draft.about.count >= Self.maxAbout)
    }

    /// "Work", "Wine"; nil for a habit that is gone or a tag this build does not know.
    static func aboutWords(_ tag: String, _ journal: JournalModel) -> String? {
        if let id = MoodAbout.habitID(tag) { return journal.habit(id)?.name }
        return MoodAbout.fixed.contains(tag) ? tag.prefix(1).uppercased() + tag.dropFirst() : nil
    }

    // MARK: The person's own words

    /// How often each word was picked in the live window, this mood left out so a word picked here never moves its own chip.
    private var uses: [String: Int] {
        var uses: [String: Int] = [:]
        for mood in journal.moods where mood.id != editing && mood.id != moodID {
            guard case .log(let log)? = mood.content else { continue }
            for word in log.feelings.compactMap(\.word) { uses[word, default: 0] += 1 }
        }
        return uses
    }

    private func shortlist(_ family: String) -> [MoodVocabulary.Word] {
        let uses = uses
        return Array(
            vocabulary.words(in: family).enumerated().filter { uses[$0.element.id, default: 0] > 0 }
                .sorted { (-uses[$0.element.id, default: 0], $0.offset) < (-uses[$1.element.id, default: 0], $1.offset) }
                .prefix(3).map(\.element))
    }

    /// The family's everyday words with their finer ones, most used first.
    private func ranked(_ family: String) -> [(word: MoodVocabulary.Word, finer: [MoodVocabulary.Word])] {
        let uses = uses
        let rows = vocabulary.feelings(in: family).map { ($0, Array(vocabulary.words(under: $0.id).dropFirst())) }
        func use(_ row: (MoodVocabulary.Word, [MoodVocabulary.Word])) -> Int { ([row.0] + row.1).reduce(0) { $0 + uses[$1.id, default: 0] } }
        return rows.enumerated().sorted { (-use($0.element), $0.offset) < (-use($1.element), $1.offset) }.map { ($0.element.0, $0.element.1) }
    }

    // MARK: Answers

    private func pick(_ family: String, _ strength: Int?, _ slot: Int) {
        change { d in
            d.cantSay = false
            let was = d.feelings.indices.contains(slot) ? d.feelings[slot] : nil
            let next = MoodDraft.Feeling(family: family, word: was?.family == family ? was?.word : nil, strength: strength)
            if was == nil { d.feelings.append(next) } else { d.feelings[slot] = next }
        }
        step = .word(min(slot, draft.feelings.count - 1))
    }

    private func name(_ w: MoodVocabulary.Word, _ slot: Int) {
        find = ""
        change { d in
            d.cantSay = false
            guard d.feelings.indices.contains(slot) else { return d.feelings.append(.init(family: w.family, word: w.id)) }
            let was = d.feelings[slot]
            d.feelings[slot] = .init(family: w.family, word: was.word == w.id ? nil : w.id, strength: was.family == w.family ? was.strength : nil)
        }
        if case .wheel = step { step = .word(slot) }
    }

    private func cantSay() {
        change { d in
            d.cantSay = true
            d.feelings = []
        }
        if editing == nil, !drafting { finish() } else { step = .more }
    }

    /// Every answer to a new mood is written as it is given, so closing at any point keeps what was said.
    private func change(_ edit: (inout MoodDraft) -> Void) {
        edit(&draft)
        if editing == nil, !drafting, draft.answered { write() }
    }

    private var noteFits: Bool { draft.note.utf16.count <= TextBound.note.limit }
    private var moodID: String? { written?.refs.first?.id }

    // MARK: Writes

    private func load(_ mood: Mood?) {
        guard kept == nil, let mood, case .log(let log)? = mood.content else { return }
        stored = mood
        draft = MoodDraft(log)
        kept = draft
    }

    private func write() {
        let previous = saving
        saving = Task {
            await previous?.value
            guard draft != kept else { return }
            let now = draft
            if let moodID {
                if await journal.quietly(MoodEdit.self, Self.edit(moodID, now)) != nil { kept = now }
                return
            }
            guard case .log(let via, let entryID, let at) = purpose else { return }
            let input = MoodNew.Input(
                now, entryID: entryID, via: via, at: at,
                prompt: ask.map { MoodPrompted(kind: $0.kind == .checkIn ? .checkIn : .entry, at: $0.promptedAt, odds: $0.odds) })
            guard let made = await journal.quietly(MoodNew.self, input, id: ask?.id) else { return }
            written = made
            kept = now
        }
    }

    private static func edit(_ id: String, _ d: MoodDraft) -> MoodEdit.Input {
        let first = d.feelings.first
        return MoodEdit.Input(
            moodId: id, family: first?.family, word: first?.word.map { .set($0) } ?? .clear,
            strength: first?.strength.map { .set(Int64($0)) } ?? .clear, about: d.about, note: d.note.isEmpty ? .clear : .set(d.note),
            also: d.also.map { .set($0) } ?? .clear, cantSay: d.cantSay)
    }

    private func finish() {
        if case .draft(let was, let keep) = purpose {
            if draft != was, draft.answered, noteFits { keep(draft) }
            return done()
        }
        guard editing == nil, draft.answered, noteFits else { return done() }
        write()
        let last = saving, journal = journal
        Task {
            await last?.value
            if let written { journal.show(written) }
            done()
        }
    }

    private func takeOff() {
        if case .draft(_, let keep) = purpose { keep(nil) }
        done()
    }

    private func save() async {
        guard let editing, await journal.run(MoodEdit.self, Self.edit(editing, draft), confirmed: true)?.outcome == .applied else { return }
        done()
    }

    private func delete() async {
        guard let editing, await journal.run(MoodDelete.self, .init(moodId: editing), confirmed: true)?.outcome == .applied else { return }
        done()
    }
}

extension MoodNew.Input {
    init(_ d: MoodDraft, entryID: String?, via: MoodVia, at: Date?, prompt: MoodPrompted? = nil) {
        let first = d.feelings.first
        self.init(
            family: first?.family, word: first?.word, strength: first?.strength.map(Int64.init), span: d.span, about: d.about,
            note: d.note, entryId: entryID, via: via, at: at, also: d.also, prompt: prompt)
    }
}

extension MoodDraft {
    init(_ log: MoodLog) {
        feelings = log.feelings.map { .init(family: $0.family, word: $0.word, strength: $0.strength.map(Int.init)) }
        cantSay = log.cantSay
        span = log.span
        about = log.about
        note = log.note ?? ""
    }
}

extension JournalModel {
    /// Runs an action with nothing in the Undo bar; its page shows the receipt when it is done with it. Nil when it was
    /// refused or could not be saved, which does show.
    func quietly<A: Action>(_ action: A.Type, _ input: A.Input, id: String? = nil) async -> ActionReceipt? {
        var ctx = context(via: .sheet)
        if let id { ctx.newID = { id } }
        guard let receipt = try? await runner.run(action, input, ctx: ctx, confirmed: true) else {
            say("That wasn't saved. Try it again.")
            return nil
        }
        guard receipt.outcome == .applied else {
            say(receipt.words)
            return nil
        }
        refreshWhole(receipt.refs)
        return receipt
    }

    /// Puts a change already made in the Undo bar.
    func show(_ receipt: ActionReceipt) {
        show(UndoOffer(id: receipt.id, words: receipt.words, token: receipt.undo, refused: false))
    }
}

/// One feeling so far: its family's colour, its words, and a cross where it can be taken off.
private struct FeelingChip: View {
    let words: String
    let hue: MoodHue
    let open: () -> Void
    let remove: (() -> Void)?
    @Environment(\.look) private var look

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        HStack(spacing: 0) {
            Button(action: open) {
                HStack(spacing: Space.xs) {
                    Circle().fill(hue.fill.color).frame(width: Space.m, height: Space.m)
                    Text(words).type(TypeScale.label)
                }
                .padding(.leading, Space.m)
                .padding(.trailing, remove == nil ? Space.m : Space.xs)
                .frame(minHeight: Sizes.hitTarget)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Change it")
            if let remove {
                Button(action: remove) {
                    Image(systemName: "xmark").type(TypeScale.bodyS, .muted).frame(width: Sizes.hitTarget, height: Sizes.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Take off \(words)")
            }
        }
        .buttonStyle(.plain)
        .background(hue.wash.color, in: shape)
        .overlay(shape.strokeBorder(hue.fill.color, lineWidth: 1.5))
    }
}

// MARK: The wheel to touch

/// The seven families round a hub, as wide as the page. The angle a finger is at says the feeling and how far out it is
/// says how strong, both named in the hub while it moves; lifting picks them, and lifting in the hub or off the wheel
/// changes nothing.
struct MoodTouchWheel: View {
    let feelings: [MoodDraft.Feeling]
    /// The feeling a touch changes; one past the last adds one.
    let slot: Int
    let pick: (_ family: String, _ strength: Int?) -> Void
    @State private var touch: Touch?
    @Environment(\.look) private var look

    private enum Touch: Equatable {
        case at(family: String, strength: Int)
        case off
    }

    private let vocabulary = MoodVocabulary.shared
    /// In a 300-unit box.
    private static let box: CGFloat = 300, hub: CGFloat = 52, rim: CGFloat = 149
    static let most: CGFloat = 380

    var body: some View {
        GeometryReader { space in
            let side = space.size.width
            ZStack {
                wedges
                hub
            }
            .frame(width: Self.box, height: Self.box)
            .scaleEffect(side / Self.box)
            .frame(width: side, height: side)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { touch = at($0.location, side) }
                    .onEnded { end in
                        if case .at(let family, let strength) = at(end.location, side) { pick(family, strength) }
                        touch = nil
                    })
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: Self.most)
        .dynamicTypeSize(.large)
        .haptic(.pageTurn, trigger: touch)
        .accessibilityRepresentation {
            VStack {
                ForEach(vocabulary.families) { f in
                    Button(f.label) { pick(f.id, nil) }
                        .accessibilityHint("Picks this feeling, with no strength")
                        .accessibilityActions {
                            ForEach(1...5, id: \.self) { n in Button(MoodStrength.words[n - 1]) { pick(f.id, n) } }
                        }
                }
            }
        }
    }

    private func at(_ p: CGPoint, _ side: CGFloat) -> Touch {
        let k = Self.box / max(side, 1)
        let x = p.x * k - Self.box / 2, y = p.y * k - Self.box / 2
        let r = hypot(x, y)
        guard r >= Self.hub, r <= Self.rim + 16 else { return .off }
        let n = CGFloat(max(vocabulary.families.count, 1))
        let turn = (atan2(x, -y) * 180 / .pi + 360 + 180 / n).truncatingRemainder(dividingBy: 360)
        let family = vocabulary.families[min(Int(turn / (360 / n)), vocabulary.families.count - 1)]
        let strength = Int((r - Self.hub) / (Self.rim - Self.hub) * 5) + 1
        return .at(family: family.id, strength: min(strength, 5))
    }

    /// How strongly each family is lit: the finger's, else what is picked.
    private func lit(_ family: String) -> Int? {
        if case .at(let f, let n)? = touch { return f == family ? n : other(family) }
        return feelings.first { $0.family == family }.map { $0.strength ?? 5 }
    }

    private func other(_ family: String) -> Int? {
        feelings.enumerated().first { $0.offset != slot && $0.element.family == family }.map { $0.element.strength ?? 5 }
    }

    private var wedges: some View {
        let families = vocabulary.families, n = CGFloat(max(families.count, 1))
        let step = (Self.rim - Self.hub) / 5
        return ForEach(Array(families.enumerated()), id: \.element.id) { i, f in
            let hue = look.palette.mood.family(f.id), mid = CGFloat(i) * 360 / n
            let strong = lit(f.id) ?? 0
            let a = mid * .pi / 180, r = Self.hub + (Self.rim - Self.hub) * 0.56
            ZStack {
                ForEach(1...5, id: \.self) { k in
                    RingSegment(
                        inner: Self.hub + CGFloat(k - 1) * step + 0.75, outer: Self.hub + CGFloat(k) * step - 0.75, start: mid - 180 / n + 0.8,
                        end: mid + 180 / n - 0.8
                    )
                    .fill(k <= strong ? hue.fill.color : hue.wash.color)
                }
                Text(f.label).font(look.font(TypeScale.rowTitle)).foregroundStyle((strong >= 3 ? look.palette.bg : look.palette.text).color)
                    .shadow(color: strong > 0 && strong < 3 ? hue.wash.color : .clear, radius: 2)
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 84)
                    .offset(x: r * sin(a), y: -r * cos(a))
            }
        }
        .animation(look.change(milliseconds: 90), value: touch)
    }

    private var hub: some View {
        let words: (String, String) =
            switch touch {
            case .at(let family, let n)?: (vocabulary.label(word: nil, family: family), MoodStrength.words[n - 1])
            case .off?: ("Let go", "to cancel")
            case nil:
                if feelings.indices.contains(slot) {
                    (vocabulary.label(word: nil, family: feelings[slot].family), MoodStrength.word(feelings[slot].strength) ?? "")
                } else {
                    ("Out is", "stronger")
                }
            }
        return VStack(spacing: 0) {
            Text(words.0).font(look.font(TypeScale.label)).foregroundStyle(look.palette.text.color)
            if !words.1.isEmpty { Text(words.1).font(look.font(TypeScale.bodyS)).foregroundStyle(look.palette.muted.color) }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(width: 2 * Self.hub - 14)
    }
}

// MARK: The wheel of words

/// The three steps on one page: the seven families on a ring; a family opens its feelings around it and lists its
/// words under the wheel; a feeling narrows the list to its own. Typing lists every word whose label or synonym
/// matches, over all three.
struct MoodPicker: View {
    @Binding var family: String?
    @Binding var feeling: String?
    @Binding var find: String
    let chosen: Set<String>
    /// The side the wheel starts near, marked until a family is picked.
    var near: MoodVocabulary.Side? = nil
    /// Off where another field already takes typed words.
    var findField = true
    let choose: (MoodVocabulary.Word) -> Void
    @Environment(\.look) private var look

    private let vocabulary = MoodVocabulary.shared

    private var shown: [MoodVocabulary.Word] {
        if !find.trimmingCharacters(in: .whitespaces).isEmpty { return vocabulary.find(find) }
        return feeling.map(vocabulary.words(under:)) ?? family.map(vocabulary.words(in:)) ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            MoodWheel(family: $family, feeling: $feeling, near: near)
                .frame(maxWidth: .infinity)
            if !shown.isEmpty {
                WordFlow(spacing: Space.xs) {
                    ForEach(shown) { w in
                        WordChip(w.label, selected: chosen.contains(w.id)) { choose(w) }
                    }
                }
                .changes(on: shown.map(\.id))
            } else if !find.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("No word like \u{201C}\(find.trimmingCharacters(in: .whitespaces))\u{201D}.")
                    .type(TypeScale.body, .muted)
            }
            if findField {
                KitField("Find a word", text: $find)
                    .autocorrectionDisabled()
                    #if os(iOS)
                        .textInputAutocapitalization(.never)
                    #endif
                    .padding(.top, shown.isEmpty && find.isEmpty ? Space.xxxl : 0)
            }
        }
    }
}

/// Seven families on one ring; the one tapped moves inward and its feelings fill an outer ring. `near` marks the
/// families on one side while none is open.
struct MoodWheel: View {
    @Binding var family: String?
    @Binding var feeling: String?
    var near: MoodVocabulary.Side? = nil
    @Environment(\.look) private var look

    private let vocabulary = MoodVocabulary.shared
    /// The prototype draws the wheel in a 300-unit box at 262 points.
    private static let box: CGFloat = 300
    static let side: CGFloat = 262

    var body: some View {
        let families = vocabulary.families
        let open = family.flatMap { f in families.firstIndex { $0.id == f } }
        let k = CGFloat(max(families.count, 1))
        ZStack {
            if let open, let fam = family {
                let feelings = vocabulary.feelings(in: fam)
                ForEach(Array(feelings.enumerated()), id: \.element.id) { j, w in
                    let n = CGFloat(feelings.count)
                    segment(
                        inner: 104, outer: 148, hue: look.palette.mood.family(fam), mid: CGFloat(open) * 360 / k + CGFloat(j) * 360 / n, span: 360 / n,
                        label: w.label, mark: feeling == w.id ? .on : .plain, rotated: true, size: .small
                    ) {
                        feeling = feeling == w.id ? nil : w.id
                    }
                }
                .transition(look.transition(.scale(scale: 0.86).combined(with: .opacity)))
            }
            ForEach(Array(families.enumerated()), id: \.element.id) { i, f in
                segment(
                    inner: open == nil ? 62 : 46, outer: open == nil ? 148 : 100, hue: look.palette.mood.family(f.id), mid: CGFloat(i) * 360 / k,
                    span: 360 / k, label: f.label, mark: mark(f), rotated: false,
                    size: open == nil ? .large : .medium
                ) {
                    feeling = nil
                    family = family == f.id ? nil : f.id
                }
            }
        }
        .frame(width: Self.box, height: Self.box)
        .scaleEffect(Self.side / Self.box)
        .frame(width: Self.side, height: Self.side)
        .dynamicTypeSize(.large)
        .animation(look.change(), value: family)
        .animation(look.change(), value: feeling)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Feelings")
    }

    private enum LabelSize { case large, medium, small }

    private enum Mark { case on, near, far, plain }

    private func mark(_ f: MoodVocabulary.Family) -> Mark {
        if family == f.id { return .on }
        guard family == nil, let near else { return .plain }
        return f.side == near ? .near : .far
    }

    private func segment(
        inner: CGFloat, outer: CGFloat, hue: MoodHue, mid: CGFloat, span: CGFloat, label: String, mark: Mark,
        rotated: Bool, size: LabelSize, action: @escaping () -> Void
    ) -> some View {
        let on = mark == .on
        let p = look.palette
        // The ink clears 4.5:1 on the ground, so the ground reads on it.
        let fill = on ? hue.ink : mark == .far ? p.surface : hue.wash
        let edge = mark == .far ? p.line : on ? hue.ink : hue.fill
        let ink = on ? p.bg : mark == .far ? p.muted : p.text
        let shape = RingSegment(inner: inner, outer: outer, start: mid - span / 2 + 1, end: mid + span / 2 - 1)
        let r = (inner + outer) / 2
        let a = mid * .pi / 180
        let at = CGPoint(x: Self.box / 2 + r * sin(a), y: Self.box / 2 - r * cos(a))
        var turn = mid.truncatingRemainder(dividingBy: 360)
        if turn > 90 && turn < 270 { turn += 180 }
        let font: Font =
            switch size {
            case .large: look.font(TypeScale.rowTitle)
            case .medium: look.font(TypeScale.bodyS).weight(.semibold)
            case .small: look.font(TypeScale.bodyS).weight(.semibold)
            }
        return Button(action: action) {
            ZStack {
                shape.fill(fill.color)
                shape.stroke(edge.color, lineWidth: mark == .near ? 2 : 1)
                Text(label)
                    .font(font)
                    .foregroundStyle(ink.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: rotated ? outer - inner - 4 : (outer - inner) * 1.3)
                    .rotationEffect(.degrees(rotated ? turn : 0))
                    .position(at)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
        // Every segment's frame is the whole wheel, whose centre is the empty hub.
        .accessibilityActivationPoint(UnitPoint(x: at.x / Self.box, y: at.y / Self.box))
    }
}

/// A ring sector between `start` and `end` degrees, clockwise from the top, in a 300-unit box.
struct RingSegment: Shape {
    let inner: CGFloat
    let outer: CGFloat
    let start: CGFloat
    let end: CGFloat

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        // Path angles run clockwise from the x axis on screen; the wheel's run from the top.
        let a1 = Angle.degrees(Double(start) - 90)
        let a2 = Angle.degrees(Double(end) - 90)
        var p = Path()
        p.addArc(center: c, radius: outer, startAngle: a1, endAngle: a2, clockwise: false)
        p.addArc(center: c, radius: inner, startAngle: a2, endAngle: a1, clockwise: true)
        p.closeSubpath()
        return p
    }
}

// MARK: Pieces

/// A word to tap: an outlined capsule, filled when chosen.
struct WordChip: View {
    let title: String
    let selected: Bool
    let says: String?
    /// Four on one line in Terminal's wide letters.
    let tight: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: String, selected: Bool, says: String? = nil, tight: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.says = says
        self.tight = tight
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            Text(title)
                .type(TypeScale.label, selected ? .onAccent : .text)
                .padding(.horizontal, tight ? Space.s : Space.m)
                .frame(minHeight: Sizes.hitTarget)
                .background(selected ? look.palette.accent.color : look.palette.surface.color, in: shape)
                .overlay(
                    shape.strokeBorder(
                        selected ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5)
                )
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(says ?? "")
    }
}

/// "Right now" or "Today overall".
struct SpanChoice: View {
    @Binding var span: MoodSpan
    @Environment(\.look) private var look

    var body: some View {
        WordFlow(spacing: Space.xs) {
            WordChip("Right now", selected: span == .now) { span = .now }
            WordChip("Today overall", selected: span == .today) { span = .today }
        }
        .changes(on: span)
    }
}

/// Lays its children left to right, wrapping to a new line when one would pass the edge.
struct WordFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(width: proposal.width ?? .infinity, subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.init(width: bounds.width, height: nil))
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: .init(width: min(size.width, bounds.width), height: size.height))
                x += min(size.width, bounds.width) + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(width: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.init(width: width, height: nil))
            let w = min(size.width, width)
            if !row.items.isEmpty && row.width + spacing + w > width {
                rows.append(row)
                row = Row()
            }
            row.width += (row.items.isEmpty ? 0 : spacing) + w
            row.height = max(row.height, size.height)
            row.items.append(i)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}
