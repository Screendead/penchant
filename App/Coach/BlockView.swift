import Actions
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
        case .text(let words):
            Text(words).type(TypeScale.bodyL)
        case .receipt(let words, let undo, let refused):
            receipt(words, undo: undo, refused: refused)
        case .review(let heard, let items):
            ReviewCard(heard: heard, items: items) { rows in Task { await save(rows) } }
        case .confirm(let proposal):
            CoachCard {
                Text(proposal.line).type(TypeScale.rowTitle)
                AdaptiveRow(spacing: Space.l) {
                    Pill("Save", filled: true) { conversation.confirm(block) }
                    QuietButton("Change") { conversation.open(.route(proposal.key.route)) }
                }
            }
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
                    Pill(first, filled: false) { Task { await conversation.send(first) } }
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
            NeedsCard()
        case .guide(let title, let body, let target):
            CoachCard {
                Text(title).type(TypeScale.rowTitle)
                Text(body).type(TypeScale.bodyL, .muted)
                if let target { Pill("Open", filled: false) { conversation.open(target) } }
            }
        case .notice(let words):
            Text(words).type(TypeScale.bodyL)
        }
    }

    @ViewBuilder private func receipt(_ words: String, undo: String?, refused: Bool) -> some View {
        if refused {
            Text(words).type(TypeScale.bodyL, .muted)
        } else {
            CoachCard {
                split(words)
                if undo != nil {
                    Pill("Undo", filled: false) { Task { await conversation.undo(block) } }
                }
            }
        }
    }

    @ViewBuilder private func checkIn(_ promptID: String, closesAt: Date) -> some View {
        CoachCard {
            if journal.clock() < closesAt {
                Text("Check-in").type(TypeScale.rowTitle)
                Text("Open until \(journal.timeWords(closesAt))").type(TypeScale.bodyL, .muted)
                Pill("Start", filled: true) { conversation.open(.flow(.checkIn(promptID: promptID))) }
            } else {
                Text("This check-in has closed").type(TypeScale.rowTitle)
                Text("You can still log a mood.").type(TypeScale.bodyL, .muted)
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

    /// "Save ticked": each ticked row through its action, then one receipt in the card's place.
    private func save(_ rows: [ReviewItem]) async {
        var saved: [String] = []
        for row in rows where row.ticked {
            let receipt: ActionReceipt?
            switch row.kind {
            case .entry(let input): receipt = await journal.run(EntryLog.self, input, via: .coach)
            case .mood(let input): receipt = await journal.run(MoodNew.self, input, via: .coach)
            case .urge(let input): receipt = await journal.run(UrgeLog.self, input, via: .coach)
            case .weight(let input): receipt = await journal.run(WeightLog.self, input, via: .coach)
            case .note(let input): receipt = await journal.run(DayNoteSet.self, input, via: .coach)
            case .unread: receipt = nil
            }
            if receipt?.outcome == .applied { saved.append(row.line) }
        }
        let words = saved.isEmpty ? "Nothing saved." : "Saved\n" + saved.joined(separator: ", ")
        conversation.replace(block.id, with: .receipt(words: words, undo: nil, refused: saved.isEmpty))
    }
}

/// Today's Needs: "3 things today" and Start, or the one Need's title when there is one.
struct NeedsCard: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let pages = journal.walkThrough
        if pages.isEmpty {
            Text(journal.needs.statusLine).type(TypeScale.bodyL, .muted)
        } else {
            CoachCard {
                Text(journal.needs.cover ?? pages[0].title).type(TypeScale.displayL)
                Pill("Start", filled: true) { navigator.start(.needs) }
            }
        }
    }
}

/// A reply's card: surface, hairline, the theme's corner.
struct CoachCard<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.look) private var look

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
        VStack(alignment: .leading, spacing: Space.m) { content }
            .padding(Space.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(look.palette.surface.color, in: shape)
            .overlay(shape.strokeBorder(look.palette.line.color, lineWidth: 1))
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
