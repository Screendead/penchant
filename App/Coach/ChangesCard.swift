import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// A reply's blocks as the thread draws them: every change that landed on one card, and every question it asked on another,
/// where the first of them stood.
struct ReplyView: View {
    let blocks: [CoachBlock]

    var body: some View {
        let rows = ChangeRow.rows(blocks)
        let held = Set(rows.flatMap { $0.blocks.map(\.id) + $0.under.map(\.id) })
        let first = rows.first?.blocks.first?.id
        let asked = blocks.filter(QuestionsCard.draws)
        ForEach(blocks) { block in
            if block.id == first {
                ChangesCard(rows: rows)
            } else if QuestionsCard.draws(block) {
                if block.id == asked.first?.id { QuestionsCard(texts: asked.compactMap { $0.did?.input["text"]?.string }) }
            } else if !held.contains(block.id) {
                BlockView(block: block)
            }
        }
    }
}

/// One change on the card: a receipt with the figure or meal that followed it, or the same change to several sessions.
struct ChangeRow: Identifiable {
    var blocks: [CoachBlock]
    /// The `stat` and `meal` blocks a reply puts straight after a receipt.
    var under: [CoachBlock] = []

    var id: String { blocks[0].id }
    var did: ProposedAction? { blocks[0].did }

    static func rows(_ blocks: [CoachBlock]) -> [ChangeRow] {
        var rows: [ChangeRow] = []
        var follows = false
        for block in blocks {
            switch block.kind {
            case .receipt(let words, _, false) where !BookCard.draws(block) && !QuestionsCard.draws(block):
                if inPlan(block), let at = rows.firstIndex(where: { inPlan($0.blocks[0]) && $0.words == Self.words(block, words) }) {
                    rows[at].blocks.append(block)
                } else {
                    rows.append(ChangeRow(blocks: [block]))
                }
                follows = true
            case .stat, .meal:
                if follows { rows[rows.count - 1].under.append(block) }
            default: follows = false
            }
        }
        return rows
    }

    static func inPlan(_ block: CoachBlock) -> Bool {
        block.did.map { ($0.tool.hasPrefix("session.") || $0.tool.hasPrefix("plan.")) && !PlanChange.onLog.contains($0.tool) } ?? false
    }

    // MARK: Words

    nonisolated static let undone = "Undone: "
    var isUndone: Bool { if case .receipt(let words, _, _) = blocks[0].kind { words.hasPrefix(Self.undone) } else { false } }

    struct Words: Equatable {
        let title: String
        var detail: String?
        var time: String?
    }

    var words: Words { if case .receipt(let words, _, _) = blocks[0].kind { Self.words(blocks[0], words) } else { Words(title: "") } }

    private static func words(_ block: CoachBlock, _ said: String) -> Words {
        let said = said.hasPrefix(undone) ? String(said.dropFirst(undone.count)) : said
        switch block.did?.tool {
        case SessionSwapExercise.id.rawValue:
            guard let from = block.did?.input["from"]?.string.flatMap(menuName), let to = block.did?.input["to"]?.string.flatMap(menuName) else { break }
            return Words(title: "\(from) → \(to)")
        case IntakeAnswerSave.id.rawValue:
            if let at = said.range(of: ": ") { return Words(title: String(said[..<at.lowerBound]), detail: String(said[at.upperBound...])) }
        case MealLog.id.rawValue:
            // "13:00 Soup and bread · 420 kcal": the meal is the change.
            guard let text = block.did?.input["text"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines), let at = said.range(of: text) else { break }
            let rest = [said[..<at.lowerBound], said[at.upperBound...]].map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ·")) }
            return Words(title: text, detail: rest[1].isEmpty ? nil : rest[1], time: rest[0].isEmpty ? nil : rest[0])
        default: break
        }
        for between in ["\n", " · "] {
            if let at = said.range(of: between) { return Words(title: String(said[..<at.lowerBound]), detail: String(said[at.upperBound...])) }
        }
        return Words(title: said.hasSuffix(".") ? String(said.dropLast()) : said)
    }

    /// Which sessions a plan change touched: their count, or one's day.
    @MainActor func sessions(_ journal: JournalModel) -> String? {
        guard Self.inPlan(blocks[0]) else { return nil }
        if blocks.count > 1 { return "\(blocks.count) sessions" }
        guard did?.tool == SessionSwapExercise.id.rawValue else { return nil }
        return did?.input["session"]?.string.flatMap { DayKey(parsing: String($0.prefix(10))) }.map { journal.dayWords($0) }
    }
}

/// What a reply changed: a row each with its mark, its words and Undo.
struct ChangesCard: View {
    let rows: [ChangeRow]

    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        let last = rows.last { ($0.meal(journal)?.items ?? []).contains { ($0.nutrients.values[.proteinG] ?? 0) >= 0.5 } }?.id
        VStack(spacing: 0) {
            ForEach(rows) { row in
                ChangeRowView(row: row, showsDay: row.id == last)
                if row.id != rows.last?.id, !look.skin.session { LineRule() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transcriptCard()
        .accessibilityElement(children: .contain)
    }
}

extension ChangeRow {
    fileprivate var mealID: String? { under.compactMap { if case .meal(let id) = $0.kind { id } else { nil } }.first }
    /// The meal it logged, while it is there.
    @MainActor fileprivate func meal(_ journal: JournalModel) -> Meal? { mealID.flatMap { id in journal.meals.first { $0.id == id }?.meal } }
}

private struct ChangeRowView: View {
    let row: ChangeRow
    /// Where the day's protein stands is said once, under the last meal that adds to it.
    let showsDay: Bool
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @State private var busy = false

    var body: some View {
        let words = row.words
        VStack(alignment: .leading, spacing: Space.xs) {
            AdaptiveRow(spacing: Space.s) {
                if let opens {
                    Button { conversation.open(opens) } label: { said(words).contentShape(Rectangle()) }
                        .buttonStyle(SkinPress(.linkRow))
                        .accessibilityHint("Opens it to change")
                } else {
                    said(words)
                }
                if row.isUndone {
                    Text("Undone").type(TypeScale.body, .muted)
                } else if row.blocks.allSatisfy(conversation.canTakeBack) {
                    QuietButton("Undo") {
                        busy = true
                        Task {
                            await conversation.takeBack(row.blocks)
                            busy = false
                        }
                    }
                    .disabled(busy)
                    .accessibilityLabel("Undo \(words.title)")
                    .accessibilityIdentifier("coach.undo.\(words.title.prefix { $0 != " " })")
                }
            }
            if showsDay, let meal, let day = DayKey(parsing: meal.day) {
                ProteinRangeBar(day: ProteinDay(food: journal.foodDay(day), aim: journal.mealGuide.aim))
            }
        }
        .padding(.vertical, Space.s)
        .frame(minHeight: ChoiceRow.height)
    }

    private func said(_ words: ChangeRow.Words) -> some View {
        HStack(spacing: Space.m) {
            StatusMark(row.isUndone ? .warn : .ok) { ChangeMarkView(mark: ChangeMark(row.did, journal)) }
            VStack(alignment: .leading, spacing: 0) {
                // A swap too long for one line breaks after its arrow.
                ViewThatFits(in: .horizontal) {
                    title(words.title).lineLimit(1)
                    title(words.title.replacingOccurrences(of: " → ", with: " →\n"))
                }
                ForEach(Array(details(words).enumerated()), id: \.offset) { _, line in Text(line).type(TypeScale.body, .muted) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func title(_ words: String) -> some View {
        Text(words.capitalizedFirst).strikethrough(row.isUndone).type(TypeScale.rowTitle, row.isUndone ? .muted : .text)
    }

    private func details(_ words: ChangeRow.Words) -> [String] {
        // A meal in the words of its card, as it is now.
        if let input = meal.map(MealLog.Input.init) ?? logged {
            let said = journal.words(input)
            return [said.counts, said.when, said.unbroken.joined(separator: " · ")].compactMap { $0 }.filter { !$0.isEmpty }
        }
        let stats: [String] = row.isUndone ? [] : row.under.compactMap { if case .stat(let s) = $0.kind { s } else { nil } }
        let own: [String] = [words.time, words.detail, row.sessions(journal)].compactMap { $0 }
        return own + stats
    }

    private var meal: Meal? { row.meal(journal) }
    private var logged: MealLog.Input? {
        row.did.flatMap { $0.tool == MealLog.id.rawValue ? FoodCoach.decode(MealLog.Input.self, $0.input) : nil }
    }

    /// Where the change can be changed again.
    private var opens: BlockTarget? {
        if row.isUndone { return nil }
        if let id = row.mealID, meal != nil { return .flow(.mealEdit(id: id)) }
        return row.blocks.first?.change
    }
}

// MARK: Marks

/// The picture a change is known by.
enum ChangeMark: Equatable {
    case habit(slot: Int), mood(family: String), move(String), glyph(AppGlyph)

    @MainActor init(_ did: ProposedAction?, _ journal: JournalModel) {
        let family = did?.tool.prefix { $0 != "." } ?? ""
        let input = did?.input
        switch family {
        case "entry", "habit", "urge", "callIt":
            let id = input?["habitId"]?.string ?? input?["entryId"]?.string.flatMap { id in journal.entries.first { $0.id == id }?.viceID }
            self = id.flatMap(journal.habit).map { .habit(slot: journal.slot(of: $0.id)) } ?? .glyph(.log)
        case "mood":
            var felt = input?["family"]?.string
            if felt == nil, let id = input?["moodId"]?.string, case .log(let log)? = journal.mood(id)?.content { felt = log.feelings.first?.family }
            self = felt.map { .mood(family: $0) } ?? .glyph(.log)
        case "meal", "food", "mealPlan", "kitchen", "shopping", "dinner", "dinners", "child", "spend":
            let counted = (input?["items"]?.array ?? []).compactMap { $0["counts"]?.array?.first?["habitId"]?.string }
            let habit = counted.first.flatMap(journal.habit)
            self = habit.map { .habit(slot: journal.slot(of: $0.id)) } ?? .glyph(.food)
        case "session":
            self = input?["to"]?.string.flatMap { menuName($0) == nil ? nil : .move($0) } ?? .glyph(.training)
        case "plan", "training", "workout", "owed": self = .glyph(.training)
        case "setting": self = .glyph(.settings)
        case "photo": self = .glyph(.camera)
        case "coach", "intake", "commitment", "reminder", "purchase": self = .glyph(.coach)
        default: self = .glyph(.log)
        }
    }
}

struct ChangeMarkView: View {
    let mark: ChangeMark
    @Environment(\.look) private var look
    @ScaledMetric private var dot: CGFloat = 22

    static let side: CGFloat = 40

    var body: some View {
        Group {
            switch mark {
            case .habit(let slot): HabitDot(slot: slot)
            case .mood(let family): Circle().fill(look.palette.mood.family(family).fill.color).frame(width: dot, height: dot)
            case .move(let id): ExerciseFigure(figure: Fig.id(forMove: id), animate: false).frame(width: Self.side, height: Self.side)
            case .glyph(let glyph): AppIcon(glyph).foregroundStyle(look.palette.text.color)
            }
        }
        .frame(width: Self.side)
        .accessibilityHidden(true)
    }
}

extension ReviewItem.Kind {
    /// The action saving this row runs; nil for words not read.
    @MainActor var did: ProposedAction? {
        func made(_ id: ActionID, _ input: some Encodable) -> ProposedAction { ProposedAction(tool: id.rawValue, input: FoodCoach.wire(input) ?? .null) }
        switch self {
        case .entry(let x): return made(EntryLog.id, x)
        case .mood(let x): return made(MoodNew.id, x)
        case .urge(let x): return made(UrgeLog.id, x)
        case .weight(let x): return made(WeightLog.id, x)
        case .meal(let x): return made(MealLog.id, x)
        case .note(let x): return made(DayNoteSet.id, x)
        case .unread: return nil
        }
    }
}

// MARK: One thing read

/// The one thing read from the person's words or photo, as that thing, with Save.
struct OneToSave: View {
    let save: (ReviewItem) -> Void
    @State private var item: ReviewItem
    @State private var saved = false
    @Environment(JournalModel.self) private var journal

    init(item: ReviewItem, save: @escaping (ReviewItem) -> Void) {
        self.save = save
        _item = State(initialValue: item)
    }

    static func fits(_ items: [ReviewItem]) -> Bool { items.count == 1 && items[0].kind.did != nil }

    var body: some View {
        let said = journal.words(item)
        CoachCard {
            HStack(spacing: Space.m) {
                ChangeMarkView(mark: ChangeMark(item.kind.did, journal))
                VStack(alignment: .leading, spacing: 0) {
                    Text(said.title).type(TypeScale.rowTitle)
                    if let detail = said.detail { Text(detail).type(TypeScale.body, .muted) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            CountStepper(row: $item)
            Pill(saved ? "Saved" : "Save", filled: true) {
                saved = true
                var ticked = item
                ticked.ticked = true
                save(ticked)
            }
            .disabled(saved)
        }
    }
}

// MARK: Undo of a row

extension ConversationModel {
    func canTakeBack(_ block: CoachBlock) -> Bool { canUndo(block) || SettingChanges.undo(block, context.settings) != nil }

    /// Takes back every change in a row. A plan change is held against its whole week, so the ones made after it are
    /// taken back first and then made again.
    func takeBack(_ row: [CoachBlock]) async {
        for block in row {
            guard let set = SettingChanges.undo(block, context.settings), case .receipt(let words, _, _) = block.kind else { continue }
            context.settings.set(set.key, set.was)
            replace(block.id, with: .receipt(words: ChangeRow.undone + words, undo: nil, refused: false))
        }
        guard row.contains(where: ChangeRow.inPlan) else {
            for block in row.reversed() { await undo(block) }
            return
        }
        let shelf = journal.runner.shelf
        let mine = Set(row.map(\.id))
        let made = messages.flatMap(\.blocks).filter { ChangeRow.inPlan($0) && canUndo($0) }.compactMap { block -> (CoachBlock, UndoToken)? in
            guard case .receipt(_, let id?, false) = block.kind else { return nil }
            return shelf.token(id).map { (block, $0) }
        }.sorted { $0.1.made < $1.1.made }
        guard let first = made.firstIndex(where: { mine.contains($0.0.id) }) else { return }
        var again: [CoachBlock] = []
        var refusal: String?
        for (block, token) in made[first...].reversed() {
            guard let receipt = await journal.undo(token, via: .coach) else { break }
            guard receipt.outcome == .applied else {
                // Changed since from a page: that one stays as it is.
                if mine.contains(block.id) {
                    refusal = receipt.words
                    break
                }
                continue
            }
            if mine.contains(block.id), case .receipt(let words, _, _) = block.kind {
                replace(block.id, with: .receipt(words: ChangeRow.undone + words, undo: nil, refused: false))
            } else {
                again.append(block)
            }
        }
        for block in again.reversed() {
            guard let did = block.did else { continue }
            replace(block.id, with: await TalkReply.apply(did, journal: journal, confirmed: true).kind)
        }
        if let refusal, let stuck = messages.flatMap(\.blocks).first(where: { mine.contains($0.id) && canUndo($0) }) {
            replace(stuck.id, with: .receipt(words: refusal, undo: nil, refused: true))
        }
    }
}
