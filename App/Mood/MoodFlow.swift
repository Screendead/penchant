import Actions
import Kit
import Store
import SwiftUI

/// Mood, logging and editing in one flow: the wheel (family, feeling, word, or type to find), then strength and
/// "Right now" or "Today overall". `entryID` ties a new mood to the entry it was asked after; `editing` opens an
/// existing mood on the same pages, with Delete.
struct MoodFlow: View {
    let entryID: String?
    let editing: String?
    let start: MoodPages.Start
    @Environment(Navigator.self) private var navigator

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
        MoodPages(
            via: entryID == nil ? .wheel : .entrySheet, entryID: entryID, editing: editing, start: start,
            leave: FlowAction("Close") { navigator.endFlow() }, done: { navigator.endFlow() })
    }
}

/// The mood pages, for any flow that asks how someone feels: the check-in passes `via: .checkIn` and its own
/// page numbers.
struct MoodPages: View {
    /// Where the pages open, for renders.
    struct Start {
        var family: String?
        var feeling: String?
        var find = ""
        var word: String?
        /// A second word, chosen with "+ Mixed".
        var also: String?
        /// Opens on "What else?" after `word`.
        var askAlso = false
    }

    /// A family, perhaps a word: what one feeling of a mood holds.
    struct Pick: Equatable {
        var family: String
        var word: String?
    }

    private enum Step: Hashable { case word, strength, second }

    let via: MoodVia
    let entryID: String?
    let editing: String?
    let start: Start
    let leave: FlowAction
    let eyebrow: String?
    let back: (() -> Void)?
    let page: Int
    let pages: Int
    let done: () -> Void

    @State private var step: Step
    @State private var first: Pick?
    @State private var second: Pick?
    @State private var strength: Int?
    @State private var span: MoodSpan = .now
    @State private var family: String?
    @State private var feeling: String?
    @State private var find: String
    @State private var saved: (first: Pick?, second: Pick?, strength: Int?)?
    /// The stored second feeling's strength, written back while its family stays.
    @State private var secondStrength: Int64?
    @State private var saving = false
    /// A mood older than the live window, read by id.
    @State private var stored: Mood?
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    static let mixedSaves = true

    private let vocabulary = MoodVocabulary.shared

    init(
        via: MoodVia, entryID: String? = nil, editing: String? = nil, start: Start = .init(), leave: FlowAction,
        page: Int = 0, of pages: Int = 2, eyebrow: String? = nil, back: (() -> Void)? = nil,
        done: @escaping () -> Void
    ) {
        self.via = via
        self.entryID = entryID
        self.editing = editing
        self.start = start
        self.leave = leave
        self.eyebrow = eyebrow
        self.back = back
        self.page = page
        self.pages = pages
        self.done = done
        let word = start.word.flatMap { MoodVocabulary.shared.word($0) }
        let also = word == nil ? nil : start.also.flatMap { MoodVocabulary.shared.word($0) }
        _step = State(initialValue: word == nil ? .word : start.askAlso ? .second : .strength)
        _first = State(initialValue: word.map { Pick(family: $0.family, word: $0.id) })
        _second = State(initialValue: also.map { Pick(family: $0.family, word: $0.id) })
        _family = State(initialValue: start.family)
        _feeling = State(initialValue: start.feeling)
        _find = State(initialValue: start.find)
    }

    private var exists: Bool? { editing.map { journal.mood($0) != nil } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .word:
                wordPage("How do you feel?", choose: { w in
                    first = Pick(family: w.family, word: w.id)
                    self.step = .strength
                })
            case .second:
                wordPage("What else?", choose: { w in
                    guard w.id != first?.word else { return }
                    second = Pick(family: w.family, word: w.id)
                    self.step = .strength
                })
            case .strength: strengthPage
            }
        }
        // An edit opens where its mood says, with no slide from the wheel.
        .id(editing == nil || saved != nil)
        .onAppear {
            vocabulary.install(on: journal)
            load()
        }
        .task(id: editing) {
            guard let editing, journal.mood(editing) == nil else { return }
            stored = await journal.record(.moods, byID: editing)?.mood
            load()
        }
        .onChange(of: exists) { was, now in
            // Undo on the bar took the mood back.
            if was == true, now == false { done() }
            if now == true { load() }
        }
    }

    // MARK: Pages

    private func wordPage(_ title: String, choose: @escaping (MoodVocabulary.Word) -> Void) -> some View {
        let back: (() -> Void)? =
            step == .second || (editing != nil && first != nil) ? { step = .strength } : self.back
        let secondary: FlowAction? =
            step == .second ? nil
            : editing == nil ? FlowAction("Can\u{2019}t say", enabled: !saving) { Task { await cantSay() } }
            : FlowAction("Delete", enabled: !saving, ink: .danger) { Task { await delete() } }
        return FlowPage(title, eyebrow: eyebrow, page: page, of: pages, back: back, leave: leave, secondary: secondary) {
            MoodPicker(family: $family, feeling: $feeling, find: $find, chosen: chosenIDs, choose: { w in
                find = ""
                choose(w)
            })
        }
    }

    private var strengthPage: some View {
        let new = editing == nil
        let primary: FlowAction? =
            !new && changed && saved != nil ? FlowAction("Save", enabled: !saving) { Task { await save() } } : nil
        let secondary =
            new
            ? FlowAction("Save without strength", enabled: !saving) {
                strength = nil
                Task { await save() }
            }
            : FlowAction("Delete", enabled: !saving, ink: .danger) { Task { await delete() } }
        return FlowPage(
            "How strong?", eyebrow: eyebrow, page: min(page + 1, max(pages - 1, 0)), of: pages, back: { openWheel() },
            leave: leave,
            primary: primary, secondary: secondary
        ) {
            VStack(alignment: .leading, spacing: Space.xxl) {
                WordFlow(spacing: Space.xs) {
                    if let first {
                        WordChip(label(first), selected: true, says: "Change the word") { openWheel() }
                    }
                    if let second {
                        WordChip(label(second), selected: true, says: "Take it off") { self.second = nil }
                    } else if Self.mixedSaves {
                        WordChip("+ Mixed", selected: false) {
                            family = nil
                            feeling = nil
                            step = .second
                        }
                    }
                }
                if new { SpanChoice(span: $span) }
                StrengthTouch(value: $strength, tint: (first.map { look.palette.mood.family($0.family).ink } ?? look.palette.accent).color) {
                    Task { await save() }
                }
                    .disabled(saving)
            }
        }
    }

    // MARK: State

    private var chosenIDs: Set<String> { Set([first?.word, second?.word].compactMap { $0 }) }

    private var changed: Bool {
        guard let saved else { return false }
        return saved.first != first || saved.second != second || saved.strength != strength
    }

    private func label(_ pick: Pick) -> String { vocabulary.label(word: pick.word, family: pick.family) }

    private func openWheel() {
        if let word = first?.word.flatMap(vocabulary.word) {
            family = word.family
            feeling = word.parent == nil ? word.id : topFeeling(of: word)
        }
        step = .word
    }

    private func topFeeling(of word: MoodVocabulary.Word) -> String {
        var w = word
        while let p = w.parent, let up = vocabulary.word(p) { w = up }
        return w.id
    }

    private func load() {
        guard let editing, saved == nil, let mood = journal.mood(editing) ?? stored, case .log(let log)? = mood.content else {
            return
        }
        let feelings = log.feelings.map { Pick(family: $0.family, word: $0.word) }
        first = feelings.first
        second = feelings.dropFirst().first
        strength = log.feelings.first?.strength.map(Int.init)
        secondStrength = log.feelings.dropFirst().first?.strength
        span = log.span
        saved = (first, second, strength)
        step = first == nil ? .word : .strength
    }

    // MARK: Writes

    private func save() async {
        guard let first else { return }
        saving = true
        defer { saving = false }
        let level = strength.map(Int64.init)
        if let editing {
            let input = MoodEdit.Input(
                moodId: editing, family: first.family, word: first.word.map { .set($0) } ?? .clear,
                strength: level.map { .set($0) } ?? .clear, also: alsoPatch)
            guard let r = await journal.run(MoodEdit.self, input, confirmed: true), r.outcome == .applied else { return }
        } else {
            let input = MoodNew.Input(
                family: first.family, word: first.word, strength: level, span: span, entryId: entryID, via: via,
                also: second.map { MoodAlso(family: $0.family, word: $0.word) })
            guard let r = await journal.run(MoodNew.self, input), r.outcome == .applied else { return }
        }
        done()
    }

    /// The one strength touch is the first feeling's; a second keeps the strength stored with it, if any.
    private var alsoPatch: Patch<MoodAlso> {
        let was = saved?.second
        if second == was { return .keep }
        guard let second else { return .clear }
        let kept = was?.family == second.family ? secondStrength : nil
        return .set(MoodAlso(family: second.family, word: second.word, strength: kept))
    }

    private func cantSay() async {
        saving = true
        defer { saving = false }
        let input = MoodNew.Input(span: span, entryId: entryID, via: via)
        guard let r = await journal.run(MoodNew.self, input), r.outcome == .applied else { return }
        done()
    }

    private func delete() async {
        guard let editing else { return }
        saving = true
        defer { saving = false }
        let r = await journal.run(MoodDelete.self, .init(moodId: editing), confirmed: true)
        if r?.outcome == .applied { done() }
    }
}

// MARK: The wheel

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

/// Strength 1 to 5 in one touch: the finger picks, lifting saves.
struct StrengthTouch: View {
    @Binding var value: Int?
    let tint: Color
    let lift: () -> Void
    @Environment(\.look) private var look
    @Environment(\.isEnabled) private var enabled
    @State private var width: CGFloat = 1

    private static let levels = 1...5

    var body: some View {
        VStack(spacing: Space.s) {
            HStack(spacing: 0) {
                ForEach(Array(Self.levels), id: \.self) { n in
                    let on = (value ?? 0) >= n
                    let d = 24 + CGFloat(n) * 6
                    Circle()
                        .fill(on ? tint : look.palette.surface.color)
                        .overlay(
                            Circle().strokeBorder(on ? tint : look.palette.outline.color, lineWidth: 1.5)
                        )
                        .frame(width: d, height: d)
                        .frame(maxWidth: .infinity, minHeight: 64)
                }
            }
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 1) }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in value = level(at: g.location.x) }
                    .onEnded { g in
                        value = level(at: g.location.x)
                        lift()
                    }
            )
            .allowsHitTesting(enabled)
            .haptic(.pageTurn, trigger: value)
            .changes(on: value)
            HStack {
                Text("A little").type(TypeScale.bodyS, .muted)
                Spacer()
                Text("Very").type(TypeScale.bodyS, .muted)
            }
            .accessibilityHidden(true)
        }
        .accessibilityRepresentation {
            HStack {
                ForEach(Array(Self.levels), id: \.self) { n in
                    Button("\(n) of 5") {
                        value = n
                        lift()
                    }
                }
            }
        }
    }

    private func level(at x: CGFloat) -> Int {
        let n = Int((x / width * CGFloat(Self.levels.count)).rounded(.down)) + 1
        return min(max(n, Self.levels.lowerBound), Self.levels.upperBound)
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
