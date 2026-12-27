import Actions
import Engine
import Kit
import Store
import SwiftUI

/// "What was going on?" after a log, from the bar, the widget or the entry list.
struct EntryNoteFlow: View {
    let entryID: String
    @Environment(Navigator.self) private var navigator

    var body: some View {
        WhatWasGoingOn(entryID: entryID, done: { navigator.endFlow() })
    }
}

/// What an entry carries besides its amount: a note, the tags of what was going on, how strong the urge was, and the
/// answer to the question asked about the note.
struct WhatWasGoingOn: View {
    let entryID: String
    let start: NotePages.Step
    let reader: NoteReader
    let back: (() -> Void)?
    let done: () -> Void
    /// The entry as read by id: one before the live window is not in `journal.entries`.
    @State private var read: Entry?
    @Environment(JournalModel.self) private var journal

    static let title = "What was going on?"

    /// `opened` is the entry as the flow holds it, shown until the read by id answers. `start` and `reader` open on a
    /// later page, for renders.
    init(
        entryID: String, opened: Entry? = nil, start: NotePages.Step = .note, reader: NoteReader = NoteReader(),
        back: (() -> Void)? = nil, done: @escaping () -> Void
    ) {
        self.entryID = entryID
        _read = State(initialValue: opened?.id == entryID ? opened : nil)
        self.start = start
        self.reader = reader
        self.back = back
        self.done = done
    }

    var body: some View {
        Group {
            if let entry = journal.entry(entryID) ?? read, let habit = journal.habit(entry.viceID) {
                let recent = journal.entries.reversed().filter { $0.id != entryID }
                NotePages(
                    Self.title, eyebrow: about(entry, habit), limit: TextBound.note.limit, entryID: entryID,
                    day: journal.days.day(containing: entry.createdAt.date), usualFor: habit.name,
                    usual: TriggerTree.usual(recent.filter { $0.viceID == habit.id }.prefix(50).map(\.content.triggers)),
                    own: TriggerTree.own(recent.map(\.content.triggers)), asksUrge: true,
                    opened: NoteDraft(note: entry.content.note ?? "", tags: entry.content.triggers, urge: entry.content.urge),
                    answered: entry.content.followUp, start: start, reader: reader, back: back, leave: done
                ) { draft, answer in
                    if await journal.saveContext(of: entry, draft, answer) { done() }
                }
            } else {
                FlowPage(Self.title, back: back, leave: FlowAction("Close", action: done))
            }
        }
        .task(id: entryID) {
            if journal.entry(entryID) == nil, let fresh = await journal.entry(byID: entryID) { read = fresh }
        }
    }

    /// "Coffee, 1 cup, 09:12".
    private func about(_ entry: Entry, _ habit: Habit) -> String {
        "\(habit.name), \(journal.amountWords(journal.amount(of: entry), of: habit)), \(journal.timeWords(entry.createdAt.date))"
    }
}

extension JournalModel {
    /// An entry's note, tags and urge, then the answer to the question about them, with one Undo for both.
    func saveContext(of entry: Entry, _ draft: NoteDraft, _ answer: NoteFollowUp.Input?) async -> Bool {
        let was = entry.content
        let input = EntrySetContext.Input(
            entryId: entry.id, tags: draft.tags == was.triggers ? nil : draft.tags,
            note: draft.note == (was.note ?? "") ? nil : draft.note,
            urge: draft.urge == was.urge ? .keep : draft.urge.map { .set($0) } ?? .clear)
        return await save(EntrySetContext.self, input, answer)
    }

    /// `input`, then the answer to the question about the note it holds; Undo takes back both.
    func save<A: Action>(_ action: A.Type, _ input: A.Input, _ answer: NoteFollowUp.Input?) async -> Bool {
        guard let first = await run(action, input), first.outcome == .applied else { return false }
        guard let answer else { return true }
        guard let second = await run(NoteFollowUp.self, answer) else { return true }
        if second.outcome == .applied {
            show(UndoOffer(id: second.id, words: first.words, token: second.undo, refused: false, before: first.undo))
        }
        return true
    }
}
