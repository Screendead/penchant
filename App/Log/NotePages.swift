import Actions
import Engine
import Kit
import Store
import SwiftUI

/// What the note pages hold until they are saved.
struct NoteDraft: Equatable {
    var note = ""
    var tags: [String] = []
    var urge: Int64?
}

/// A note about an entry or a day, asked a question a page as the old app asked it: the person's own words, the tags
/// read from them (or picked by hand), one question back about something in them, then, for an entry, how strong the
/// urge was. Each page can save what is there so far.
struct NotePages: View {
    enum Step: Hashable { case note, tags, area(String), question, urge }

    static let maxTags = 10

    let title: String
    var eyebrow: String?
    var prompt = "In your own words"
    /// The longest note, in UTF-16 units.
    let limit: Int
    /// The entry or the day the note is about, for what is sent to be read.
    var entryID: String?
    var day: DayKey?
    var usualFor: String?
    var usual: [String] = []
    var own: [String] = []
    var asksUrge = false
    let opened: NoteDraft
    /// The question answered the last time.
    var answered: Store.FollowUp?
    var delete: (() -> Void)?
    var back: (() -> Void)?
    let leave: () -> Void
    let save: (NoteDraft, NoteFollowUp.Input?) async -> Void

    /// The entry's time, near which a calendar event may have ended.
    let at: Date?

    @State private var step: Step
    @State private var draft: NoteDraft
    @State private var meeting = false
    @State private var query = ""
    @State private var answer = ""
    @State private var saving = false
    @State private var reader = NoteReader()
    @State private var places = FlightPlaces()
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @Environment(PatternsModel.self) private var patterns: PatternsModel?
    @Environment(CoachCenter.self) private var coach: CoachCenter?
    @Environment(\.look) private var look

    init(
        _ title: String, eyebrow: String? = nil, prompt: String = "In your own words", limit: Int, entryID: String? = nil,
        day: DayKey? = nil, usualFor: String? = nil, usual: [String] = [], own: [String] = [], asksUrge: Bool = false,
        opened: NoteDraft, answered: Store.FollowUp? = nil, start: Step = .note, reader: NoteReader = NoteReader(), at: Date? = nil,
        delete: (() -> Void)? = nil, back: (() -> Void)? = nil, leave: @escaping () -> Void,
        save: @escaping (NoteDraft, NoteFollowUp.Input?) async -> Void
    ) {
        self.title = title
        self.eyebrow = eyebrow
        self.prompt = prompt
        self.limit = limit
        self.entryID = entryID
        self.day = day
        self.usualFor = usualFor
        self.usual = usual
        self.own = own
        self.asksUrge = asksUrge
        self.opened = opened
        self.answered = answered
        self.at = at
        self.delete = delete
        self.back = back
        self.leave = leave
        self.save = save
        _step = State(initialValue: start)
        _draft = State(initialValue: opened)
        _reader = State(initialValue: reader)
    }

    // MARK: Pages

    private var pages: Int { 2 + (reader.question == nil ? 0 : 1) + (asksUrge ? 1 : 0) }
    private var left: Int { limit - words.utf16.count }
    /// One line, as an entry's note is stored; a day's keeps its lines.
    private var words: String {
        let text = entryID == nil ? draft.note : draft.note.replacing("\n", with: " ")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var changed: Bool { words != opened.note || draft.tags != opened.tags || draft.urge != opened.urge || given != nil }
    /// A day's note needs words: without any it is no note, and Delete is what clears one.
    private var savable: Bool { !saving && left >= 0 && (entryID != nil || !words.isEmpty) }
    private var close: FlowAction { FlowAction("Close", action: leave) }
    private var saveNow: FlowAction? {
        changed && savable ? FlowAction("Save", enabled: !saving) { Task { await finish() } } : nil
    }
    private func next(_ to: Step?) -> FlowAction {
        guard let to else { return FlowAction(changed ? "Save" : "Done", enabled: !changed || savable) { Task { await finish() } } }
        return FlowAction("Next", enabled: savable) { step = to }
    }
    private var afterTags: Step? { reader.question != nil ? .question : asksUrge ? .urge : nil }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .note: notePage
            case .tags: tagsPage
            case .area(let id): areaPage(id)
            case .question: questionPage
            case .urge: urgePage
            }
        }
        .onChange(of: step, initial: true) { was, now in
            if now == .tags { read() } else if was == .tags, now == .note { reader.stop() }
        }
        .onChange(of: reader.arrived) { _, tags in arrive(tags) }
        .onDisappear { reader.stop() }
        .task(id: at) { if let at { meeting = await patterns?.calendar.meetingEnded(before: at) ?? false } }
    }

    private var notePage: some View {
        FlowPage(
            title, eyebrow: eyebrow, page: 0, of: pages, back: back, leave: close, primary: next(.tags),
            secondary: saveNow ?? delete.map { FlowAction("Delete note", enabled: !saving, ink: .danger, action: $0) }
        ) {
            VStack(alignment: .trailing, spacing: Space.s) {
                WordsField(prompt: prompt, text: $draft.note, lines: entryID == nil ? 6 : 3)
                if left < max(50, limit / 10) {
                    Text(left >= 0 ? "\(left) left" : "\(-left) too many").type(TypeScale.bodyS, left >= 0 ? .muted : .danger)
                }
                if let answered, words == opened.note {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(answered.question).type(TypeScale.bodyS, .muted)
                        Text(answered.answer).type(TypeScale.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Space.l)
                    .card()
                }
            }
        }
    }

    private var tagsPage: some View {
        FlowPage(
            reader.echoes ? "Does this look right?" : "Tap any that fit", eyebrow: eyebrow, page: 1, of: pages,
            back: { step = .note }, leave: close, primary: next(afterTags), secondary: saveNow
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                if reader.echoes, let note = reader.note {
                    NoteEcho(text: note, lit: reader.lit?.quote, sweeping: reader.state == .reading, places: places)
                        .padding(Space.l)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                }
                if !reader.tags.isEmpty {
                    WordFlow(spacing: Space.xs) {
                        ForEach(reader.tags, id: \.path) { tag in
                            chip(tag.path)
                                .opacity(reader.shown.contains(tag.path) ? 1 : 0)
                                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(FlightPlaces.space)) }) {
                                    places.chips[tag.path] = $0
                                }
                        }
                    }
                }
                if let line = reader.line { Text(line).type(TypeScale.monoS, .muted) }
                TagChoices(
                    tags: $draft.tags, query: $query, usualFor: usualFor, usual: usual, own: own, meeting: meeting,
                    shownAbove: Set(reader.tags.map(\.path)), most: Self.maxTags
                ) { step = .area($0) }
            }
            .coordinateSpace(.named(FlightPlaces.space))
            .overlay(alignment: .topLeading) {
                if let flying = reader.flying { FlyingTag(words: TriggerTree.short(flying.path), places: places, path: flying.path) }
            }
        }
    }

    private func areaPage(_ id: String) -> some View {
        let area = TriggerTree.roots.first { $0.id == id }
        return FlowPage(
            area?.label ?? "", eyebrow: eyebrow, page: 1, of: pages, back: { step = .tags }, leave: close,
            primary: FlowAction("Done") { step = .tags }
        ) {
            WordFlow(spacing: Space.xs) {
                ForEach(area?.children ?? [], id: \.id) { tag in chip("\(id)\(TriggerTree.separator)\(tag.id)") }
            }
        }
        // Opening an area says it was that, until a tag inside says which.
        .onAppear {
            if !draft.tags.contains(where: { TriggerTree.area($0) == id }) {
                draft.tags = TriggerTree.toggled(id, in: draft.tags, most: Self.maxTags)
            }
        }
    }

    @ViewBuilder private var questionPage: some View {
        if let question = reader.question {
            FlowPage(
                question.question, titleStyle: TypeScale.displayL.scaled(question.question.count > 60 ? 0.77 : 1), eyebrow: "One more, if you like", page: 2, of: pages, back: { step = .tags }, leave: close,
                primary: typedAnswer.isEmpty && asksUrge ? FlowAction("Skip") { step = .urge } : next(asksUrge ? .urge : nil),
                secondary: asksUrge ? saveNow : nil
            ) {
                VStack(alignment: .leading, spacing: Space.m) {
                    NoteEcho(text: NoteEcho.near(question.quote, in: reader.note ?? words), lit: question.quote, sweeping: false, places: nil)
                        .padding(Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    WordsField(prompt: "Your answer", text: $answer, lines: 2)
                }
            }
        }
    }

    private var urgePage: some View {
        FlowPage(
            "How strong was the urge?", eyebrow: eyebrow, page: pages - 1, of: pages,
            back: { step = reader.question != nil ? .question : .tags }, leave: close, primary: next(nil)
        ) {
            UrgeScale(from: Int(Limits.minUrge), chosen: draft.urge.map(Int.init)) { n in
                draft.urge = draft.urge == Int64(n) ? nil : Int64(n)
            }
        }
    }

    private func chip(_ path: String) -> some View {
        let on = draft.tags.contains(path)
        return WordChip(TriggerTree.short(path), selected: on) {
            draft.tags = TriggerTree.toggled(path, in: draft.tags, most: Self.maxTags)
        }
        .disabled(!on && draft.tags.count >= Self.maxTags)
    }

    // MARK: Reading

    private func read() {
        guard let coach, let settings else { return }
        // What the last reading put on goes before the words are read again.
        let gone = reader.unread(words)
        draft.tags.removeAll { gone.contains($0) && !opened.tags.contains($0) }
        reader.read(
            NoteTarget(entryID: entryID, day: day, text: words, tags: draft.tags), coach: coach,
            context: PhoneTierContext(journal: journal, settings: settings, navigator: navigator), still: look.reduceMotion)
    }

    private func arrive(_ tags: [CheckedTag]) {
        for tag in tags where !draft.tags.contains(tag.path) && draft.tags.count < Self.maxTags { draft.tags.append(tag.path) }
    }

    // MARK: Saving

    private var typedAnswer: String { answer.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The question answered, while the note still holds the words it asked about.
    private var given: NoteFollowUp.Input? {
        guard let question = reader.question, reader.note == words, !typedAnswer.isEmpty else { return nil }
        return NoteFollowUp.Input(
            entryId: entryID, day: entryID == nil ? day?.text : nil, question: question.question, quote: question.quote,
            answer: String(typedAnswer.prefix(NoteFollowUp.maxAnswer)))
    }

    private func finish() async {
        guard changed else { return leave() }
        saving = true
        defer { saving = false }
        reader.stop()
        var whole = draft
        whole.note = words
        await save(whole, given)
    }
}

// MARK: Pieces

/// Words typed over a few lines.
struct WordsField: View {
    let prompt: String
    @Binding var text: String
    let lines: Int
    /// Opens with the keyboard up.
    var types = true
    @Environment(\.look) private var look

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
        TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(look.palette.muted.color), axis: .vertical)
            .font(look.font(TypeScale.bodyL))
            .lineLimit(lines...max(lines, 8))
            .modifier(TypesAtOnce(on: types))
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)
            .fieldGround(look.palette.surface.color, in: shape)
            .overlay { if !look.skin.drawsEdge(.field) { shape.strokeBorder(look.palette.outline.color, lineWidth: 1) } }
            .skinned(.field)
    }
}

private struct TypesAtOnce: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { if on { content.startsTyping() } else { content } }
}

/// The tags picked by hand, a search over the tree, the habit's usual tags, the person's own words, and the areas.
private struct TagChoices: View {
    @Binding var tags: [String]
    @Binding var query: String
    let usualFor: String?
    let usual: [String]
    let own: [String]
    /// A calendar event ended in the hour before.
    let meeting: Bool
    /// Shown as read from the note, so not again here.
    let shownAbove: Set<String>
    let most: Int
    let open: (String) -> Void
    @Environment(\.look) private var look

    static let meetingTag = "work/meeting"

    private var typed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Feelings are the mood wheel's, though an entry's own stay on it.
    private var roots: [TriggerTree.Node] { TriggerTree.roots.filter { $0.id != TriggerTree.feelings } }

    var body: some View {
        let suggested = meeting && !shownAbove.contains(Self.meetingTag) && !usual.contains(Self.meetingTag) ? [Self.meetingTag] : []
        let offered = suggested + usual.filter { !shownAbove.contains($0) }
        let mine = own.filter { !shownAbove.contains($0) && !offered.contains($0) }
        let hand = tags.filter { !shownAbove.contains($0) && !offered.contains($0) && !mine.contains($0) }
        VStack(alignment: .leading, spacing: Space.xl) {
            if !hand.isEmpty { chips(hand) }
            KitField("Search, or add your own", text: $query).submitLabel(.done).onSubmit(submit)
            if typed.isEmpty {
                if !offered.isEmpty { group("Usual for \(usualFor ?? "you")") { chips(offered) } }
                if !mine.isEmpty { group("Your own") { chips(mine) } }
                areas
            } else {
                found
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .changes(on: tags)
    }

    private var found: some View {
        let paths = TriggerTree.search(typed, in: roots)
        return WordFlow(spacing: Space.xs) {
            ForEach(paths, id: \.self) { chip($0) }
            if !paths.contains(where: { TriggerTree.names(TriggerTree.short($0), typed) }) {
                WordChip("Add \u{201C}\(typed)\u{201D}", selected: false) { add(typed) }.disabled(tags.count >= most)
            }
        }
    }

    private var areas: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Space.xs), GridItem(.flexible())], spacing: Space.xs) {
            ForEach(roots, id: \.id) { area in
                let picked = tags.filter { TriggerTree.area($0) == area.id }.count
                Button { open(area.id) } label: {
                    HStack(spacing: Space.xs) {
                        Text(area.label).type(TypeScale.label).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if picked > 0 { Text("\(picked)").type(TypeScale.monoS, .accent) }
                    }
                    .padding(.horizontal, Space.m)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SkinPress(.card))
                .card(.tile)
                .accessibilityValue(picked == 0 ? "" : "\(picked) picked")
            }
        }
    }

    private func group(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            SectionHeading(title)
            content()
        }
    }

    private func chips(_ paths: [String]) -> some View {
        WordFlow(spacing: Space.xs) { ForEach(paths, id: \.self) { chip($0) } }
    }

    private func chip(_ path: String) -> some View {
        let on = tags.contains(path)
        return WordChip(TriggerTree.short(path), selected: on) { tags = TriggerTree.toggled(path, in: tags, most: most) }
            .disabled(!on && tags.count >= most)
    }

    /// Words that name one tag pick it; words that name none are added as they are.
    private func submit() {
        let named = TriggerTree.search(typed, in: roots).filter { TriggerTree.names(TriggerTree.short($0), typed) }
        guard !typed.isEmpty, named.count < 2 else { return }
        add(named.first ?? typed)
    }

    private func add(_ tag: String) {
        let tag = String(tag.prefix(TextBound.trigger.limit))
        if !tags.contains(tag) { tags = TriggerTree.toggled(tag, in: tags, most: most) }
        query = ""
    }
}
