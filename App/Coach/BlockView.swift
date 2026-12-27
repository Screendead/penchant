import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// One block of a message. A case per `CoachBlock.Kind`; taps go through `ConversationModel` (`undo`, `confirm`,
/// `open`, `send`).
struct BlockView: View {
    let block: CoachBlock
    @Environment(ConversationModel.self) private var conversation
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        switch block.kind {
        case .meal(let id): MealCard(mealID: id)
        case .aim: AimCard()
        case .planPreview(let weekStart): WeekCard(start: weekStart, change: block.plan)
        case .sessionPreview(let ref): SessionPreviewCard(ref: ref)
        case .progress: ProgressCard()
        case .medal(let id, let detail): MedalCard(id: id, detail: detail)
        case .pattern(let kind): PatternBlockView(block: kind, blockID: block.id)
        case .text(let words):
            TranscriptLine(words, role: .coach)
        case .receipt(let words, _, let refused):
            if refused {
                Text(words).type(TypeScale.bodyL, .muted)
            } else if BookCard.draws(block) {
                BookCard(block: block)
            } else if QuestionsCard.draws(block) {
                QuestionsCard(texts: [block.did?.input["text"]?.string].compactMap(\.self))
            } else {
                ChangesCard(rows: ChangeRow.rows([block]))
            }
        case .review(_, let items) where OneToSave.fits(items):
            OneToSave(item: items[0]) { row in Task { await conversation.saveReview(block, [row]) } }
        case .review(let heard, let items):
            ReviewCard(
                heard: heard, items: items,
                pick: { rows, word, id in conversation.repick(heard, rows, word: word, habitID: id) },
                save: { rows in Task { await conversation.saveReview(block, rows) } })
        case .moodWheel(let said, let outOf):
            MoodWheelCard(near: MoodVocabulary.Side(said: said, outOf: outOf)) { word in
                await conversation.pickMood(block, word)
            }
        case .confirm(let proposal):
            confirm(proposal)
        case .link(_, .flow(.planDay(let id)), _) where MealPlanning.isDay(id): PlanDayCard(id: id)
        case .link(let label, let target, let button):
            if button {
                Pill(label, filled: false, wide: true) { conversation.open(target) }
            } else {
                LinkRow(label) { conversation.open(target) }
            }
        case .stat(let words):
            CoachCard { split(words) }
        case .replies(let options):
            AdaptiveRow(spacing: Space.l) {
                if let first = options.first {
                    Pill(first, filled: false) {
                        Task { first == PlanTurn.again ? await PlanTurn.retry(conversation) : await conversation.send(first) }
                    }
                }
                if options.count > 1 {
                    QuietButton(options[1]) { Task { await conversation.send(options[1]) } }
                }
            }
        case .flow(let label, let route):
            CoachCard {
                Text(label).type(TypeScale.rowTitle)
                Pill("Start", filled: true) { conversation.open(.flow(route)) }
            }
        case .checkIn(let promptID, let closesAt):
            checkIn(promptID, closesAt: closesAt)
        case .day(let day):
            Button {
                conversation.open(.day(day))
            } label: {
                CoachCard {
                    Text(journal.dayWords(day)).type(TypeScale.rowTitle)
                    DayDial(beads: journal.beads(on: day), diameter: 180).frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(journal.dayWords(day))")
        case .needs:
            if journal.walkThrough.isEmpty {
                Text(journal.needs.statusLine).type(TypeScale.bodyL, .muted)
            } else {
                NeedsCard()
            }
        case .guide(let title, let body, let target):
            CoachCard {
                Text(title).type(TypeScale.rowTitle)
                Text(body).type(TypeScale.bodyL, .muted)
                if let target { Pill("Open", filled: false) { conversation.open(target) } }
            }
        case .notice(let words):
            Text(words).type(TypeScale.bodyL)
        case .consent:
            ConsentCard()
        case .gate(let notice):
            switch notice {
            case .verify: VerifyCard(block: block)
            case .area(let areas, let messageID): AreaGateCard(areas: areas, messageID: messageID)
            case .spent(let returns, let messageID): AllowanceCard(returns: returns, messageID: messageID)
            case .failed(let reason, let messageID): FailureCard(reason: reason, messageID: messageID)
            }
        case .chart(let spec):
            ChartBlock(spec: spec)
        case .table(let table):
            AnswerTableView(table: table)
        case .note(let note):
            NoteQuote(note: note)
        case .question(let followUp):
            FollowUpCard(block: block, followUp: followUp)
        }
    }

    @ViewBuilder private func confirm(_ proposal: Proposal) -> some View {
        let busy = conversation.confirming.contains(block.id)
        let run: () -> Void = { Task { await conversation.confirm(block) } }
        if case .action(let p) = proposal, let week = TalkReply.week(p.action) {
            WeekCard(start: week.start, proposed: week.sessions, busy: busy, use: run)
        } else if case .action(let p) = proposal, p.action.tool == PlanSetBlock.id.rawValue,
            let input = FoodCoach.decode(PlanSetBlock.Input.self, p.action.input)
        {
            BlockPlanCard(input: input, busy: busy, use: run)
        } else if case .action(let p) = proposal, p.button == ActionProposal.another {
            AdaptiveRow(spacing: Space.m) {
                Text(p.line).type(TypeScale.bodyS, .muted)
                QuietButton(p.button, action: run).disabled(busy)
            }
        } else {
            asked(proposal, busy: busy)
        }
    }

    private func asked(_ proposal: Proposal, busy: Bool) -> some View {
        CoachCard {
            if case .action(let p) = proposal, let slot = slot(p.action) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    HabitDot(slot: slot)
                    VStack(alignment: .leading, spacing: Space.xxs) { split(proposal.line) }
                }
            } else if case .action(let p) = proposal, let photo = photo(p.action) {
                HStack(alignment: .top, spacing: Space.m) {
                    PhotoTile(doc: photo.doc, among: [], side: 72, says: photo.note ?? "Photo")
                    VStack(alignment: .leading, spacing: Space.xxs) { split(proposal.line) }
                }
            } else {
                split(proposal.line)
            }
            switch proposal {
            case .settings(let p):
                AdaptiveRow(spacing: Space.l) {
                    Pill("Save", filled: true) { Task { await conversation.confirm(block) } }
                    QuietButton("Change") { conversation.open(.route(p.key.route)) }
                }
            case .action(let p):
                Pill(p.button, filled: true) { Task { await conversation.confirm(block) } }.disabled(busy)
            }
        }
    }

    /// The photo a change is to.
    private func photo(_ action: ProposedAction) -> CoachState.AlbumPhoto? {
        action.input["photo"]?.string.flatMap { id in journal.coachState.album.first { $0.id == id } }
    }

    /// The colour of the habit a change is to, or whose entry it is to.
    private func slot(_ action: ProposedAction) -> Int? {
        let habit = action.input["habitId"]?.string
            ?? action.input["entryId"]?.string.flatMap { id in journal.entries.first { $0.id == id }?.viceID }
        return habit.flatMap(journal.habit).map { journal.slot(of: $0.id) }
    }

    @ViewBuilder private func checkIn(_ promptID: String, closesAt: Date) -> some View {
        CoachCard {
            if journal.clock() < closesAt {
                Text("Check-in").type(TypeScale.rowTitle)
                Text("Open until \(journal.timeWords(closesAt))").type(TypeScale.bodyL, .muted)
                Pill("Start", filled: true) { conversation.open(.flow(.checkIn(promptID: promptID))) }
            } else {
                Text("This check-in has closed").type(TypeScale.rowTitle)
                Pill("Log a mood", filled: false) { conversation.open(.flow(.mood(entryID: nil))) }
            }
        }
    }

    /// The first line bold, the rest under it in muted ink: "Coffee · 2 cups · 09:12" over "Today: 2 → 4 cups".
    @ViewBuilder private func split(_ words: String) -> some View {
        let lines = words.split(separator: "\n", maxSplits: 1).map(String.init)
        Text(lines.first ?? "").type(TypeScale.rowTitle)
        if lines.count > 1 { Text(lines[1]).type(TypeScale.bodyL, .muted) }
    }
}

/// The mood owner's wheel in a reply, starting near the number's side. A word saves; the receipt takes its place.
struct MoodWheelCard: View {
    let near: MoodVocabulary.Side
    let pick: (MoodVocabulary.Word) async -> Void
    @State private var family: String?
    @State private var feeling: String?
    @State private var find = ""
    @State private var saving = false

    var body: some View {
        CoachCard {
            Text("How do you feel?").type(TypeScale.rowTitle)
            MoodPicker(
                family: $family, feeling: $feeling, find: $find, chosen: [], near: near, findField: false
            ) { word in
                guard !saving else { return }
                saving = true
                Task {
                    await pick(word)
                    saving = false
                }
            }
            .disabled(saving)
        }
    }
}

/// A reply's card: surface, hairline, the theme's corner.
struct CoachCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) { content }
            .padding(Space.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .accessibilityElement(children: .contain)
    }
}

/// A card's button: filled for the one that moves on (Start, Save), outlined for the rest (Undo, a reply).
struct Pill: View {
    let title: String
    let filled: Bool
    let wide: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: String, filled: Bool, wide: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.filled = filled
        self.wide = wide
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            Text(title)
                .type(TypeScale.rowTitle, filled ? .onAccent : .text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Space.xl)
                .padding(.vertical, Space.s)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: Sizes.hitTarget)
                .background(filled ? look.palette.accent.color : .clear, in: shape)
                .overlay(shape.strokeBorder(filled ? .clear : look.palette.outline.color, lineWidth: 1.5))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}
